import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart' hide TextDirection;

import '../../l10n/app_localizations.dart';
import '../../services/meetings/meeting_models.dart';
import '../theme/tokens.dart';
import 'meeting_format.dart';

/// One line of a transcript as the transcript view shows it.
@immutable
class TranscriptLine {
  const TranscriptLine({
    required this.speaker,
    required this.text,
    required this.startMs,
    this.endMs,
    this.track,
    this.partial = false,
  });
  final String speaker;
  final String text;
  final int startMs;
  final int? endMs;

  /// Which recording it is in (on-device meetings), for playback.
  final String? track;

  /// Still being spoken.
  final bool partial;
}

/// Consecutive lines of one speaker.
class _Turn {
  _Turn(this.speaker, this.first);
  final String speaker;
  final int first;
  final lines = <TranscriptLine>[];
}

/// Whose voice a speaker label is, and its colour.
class SpeakerStyle {
  const SpeakerStyle({
    required this.name,
    required this.color,
    required this.isYou,
  });
  final String name;
  final Color color;
  final bool isYou;
}

const _youLight = Color(0xFF7C5CD6), _youDark = Color(0xFFB9A2F5);
const _palette = [
  (Color(0xFFC97A1E), Color(0xFFF2B266)), // orange
  (Color(0xFF1F8A7E), Color(0xFF6CD0C2)), // teal
  (Color(0xFF2F6FCB), Color(0xFF8DB6F2)), // blue
  (Color(0xFFB6416F), Color(0xFFF08DB3)), // pink
  (Color(0xFF4E8A30), Color(0xFF9BD27B)), // green
  (Color(0xFF9A7414), Color(0xFFE6C56B)), // amber
  (Color(0xFF5B6B8C), Color(0xFFAFC0E2)), // slate
];

/// Names and colours for every speaker of a transcript, in order of
/// appearance. [youName] is the signed-in person's name, shown as
/// "Name (You)".
Map<String, SpeakerStyle> speakerStyles(
  BuildContext context, {
  required List<String> labelsInOrder,
  required Map<String, String> names,
  Map<String, DefaultSpeakerName> defaults = const {},
  String? youName,
}) {
  final l = AppLocalizations.of(context);
  final dark = Theme.of(context).brightness == Brightness.dark;
  final out = <String, SpeakerStyle>{};
  var n = 0;
  for (final label in labelsInOrder) {
    if (out.containsKey(label)) continue;
    final isYou = defaults[label]?.kind == SpeakerNameKind.you;
    final renamed = names[label]?.trim();
    final String name;
    if (renamed != null && renamed.isNotEmpty) {
      name = isYou ? l.mnSpeakerYouNamed(renamed) : renamed;
    } else if (isYou) {
      name = (youName?.trim().isNotEmpty ?? false)
          ? l.mnSpeakerYouNamed(youName!.trim())
          : l.mnSpeakerYou;
    } else {
      name = speakerName(l, label, names, defaults);
    }
    final color = isYou
        ? (dark ? _youDark : _youLight)
        : (dark
              ? _palette[n % _palette.length].$2
              : _palette[n % _palette.length].$1);
    if (!isYou) n++;
    out[label] = SpeakerStyle(name: name, color: color, isYou: isYou);
  }
  return out;
}

/// A transcript in turns: who spoke, when, and their lines as bubbles, with
/// a bar on top (speakers, length, search, rename, copy).
class TranscriptView extends StatefulWidget {
  const TranscriptView({
    super.key,
    required this.lines,
    required this.styles,
    this.startedAt,
    this.durationLabel,
    this.live = false,
    this.controller,
    this.padding = EdgeInsets.zero,
    this.onRename,
    this.onPlay,
    this.playing,
    this.empty,
  });

  final List<TranscriptLine> lines;
  final Map<String, SpeakerStyle> styles;

  /// When the recording began (turn times are wall-clock); null shows the
  /// time into the recording.
  final DateTime? startedAt;

  /// Length shown in the bar ("37:53"), or the live timer.
  final String? durationLabel;

  /// While recording: a live dot in the bar and the partial line.
  final bool live;
  final ScrollController? controller;
  final EdgeInsets padding;

  /// Rename a speaker (opened from the speakers menu or a name).
  final void Function(String label)? onRename;

  /// Plays a turn (its first line's start to its last line's end).
  final Future<void> Function(TranscriptLine first, TranscriptLine last)?
  onPlay;

  /// Start time of the turn playing now, from [onPlay]'s player.
  final ValueListenable<Object?>? playing;

  /// Shown when there are no lines.
  final Widget? empty;

  @override
  State<TranscriptView> createState() => _TranscriptViewState();
}

class _TranscriptViewState extends State<TranscriptView> {
  bool _searching = false;
  final _query = TextEditingController();

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  List<_Turn> _turns(List<TranscriptLine> lines) {
    final out = <_Turn>[];
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      if (out.isEmpty || out.last.speaker != line.speaker) {
        out.add(_Turn(line.speaker, i));
      }
      out.last.lines.add(line);
    }
    return out;
  }

  String _time(BuildContext context, int ms) {
    final at = widget.startedAt;
    if (at == null) return formatRecordingTime(Duration(milliseconds: ms));
    return DateFormat.jm(intlLocaleOf(context))
        .format(at.add(Duration(milliseconds: ms)));
  }

  Future<void> _copy(BuildContext context) async {
    final b = StringBuffer();
    for (final t in _turns(widget.lines.where((l) => !l.partial).toList())) {
      b.writeln(
        '${widget.styles[t.speaker]?.name ?? t.speaker} · ${_time(context, t.lines.first.startMs)}',
      );
      for (final line in t.lines) {
        b.writeln(line.text);
      }
      b.writeln();
    }
    await Clipboard.setData(ClipboardData(text: b.toString().trim()));
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppLocalizations.of(context).copied)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = AudarColors.of(context);
    final q = _query.text.trim().toLowerCase();
    final lines = q.isEmpty
        ? widget.lines
        : widget.lines.where((x) => x.text.toLowerCase().contains(q)).toList();
    final turns = _turns(lines);
    final speakers = {for (final x in widget.lines) x.speaker}.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(
            widget.padding.left,
            widget.padding.top,
            widget.padding.right,
            0,
          ),
          child: _bar(context, l, c, speakers),
        ),
        Expanded(
          child: lines.isEmpty
              ? Center(
                  child:
                      widget.empty ??
                      Text(
                        l.mnNoMatchingNotes,
                        style: TextStyle(color: c.muted),
                      ),
                )
              : SelectionArea(
                  child: ListView.builder(
                    controller: widget.controller,
                    padding: EdgeInsets.fromLTRB(
                      widget.padding.left,
                      14,
                      widget.padding.right,
                      widget.padding.bottom,
                    ),
                    itemCount: turns.length,
                    itemBuilder: (context, i) => _turn(context, c, turns[i]),
                  ),
                ),
        ),
      ],
    );
  }

  Widget _bar(
    BuildContext context,
    AppLocalizations l,
    AudarColors c,
    int speakers,
  ) {
    final caps = TextStyle(
      fontSize: AudarTokens.fsSm,
      fontWeight: FontWeight.w600,
      letterSpacing: 1.1,
      color: c.muted,
    );
    return Container(
      key: const Key('transcript-bar'),
      padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
      decoration: BoxDecoration(
        color: c.panel,
        borderRadius: BorderRadius.circular(AudarTokens.radiusButton),
      ),
      child: Row(
        children: [
          if (widget.live)
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(color: c.rec, shape: BoxShape.circle),
            )
          else
            Icon(Icons.schedule_rounded, size: 16, color: c.muted),
          const SizedBox(width: 8),
          if (_searching)
            Expanded(
              child: TextField(
                key: const Key('transcript-search'),
                controller: _query,
                autofocus: true,
                onChanged: (_) => setState(() {}),
                style: TextStyle(fontSize: AudarTokens.fsMd, color: c.ink),
                decoration: InputDecoration(
                  isDense: true,
                  hintText: l.mnSearchTranscript,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  filled: false,
                ),
              ),
            )
          else
            Expanded(
              child: Text(
                [
                  l.mnSpeakerCount(speakers).toUpperCase(),
                  ?widget.durationLabel,
                ].join('  ·  '),
                key: const Key('transcript-summary'),
                style: caps,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          IconButton(
            key: const Key('transcript-search-toggle'),
            tooltip: _searching
                ? MaterialLocalizations.of(context).closeButtonTooltip
                : l.mnSearchTranscript,
            iconSize: 18,
            icon: Icon(
              _searching ? Icons.close_rounded : Icons.search_rounded,
              color: c.ink2,
            ),
            onPressed: () => setState(() {
              _searching = !_searching;
              if (!_searching) _query.clear();
            }),
          ),
          if (widget.onRename != null && widget.styles.isNotEmpty)
            PopupMenuButton<String>(
              key: const Key('transcript-speakers'),
              tooltip: l.mnRenameSpeakers,
              icon: Icon(
                Icons.person_add_alt_1_outlined,
                size: 18,
                color: c.ink2,
              ),
              onSelected: widget.onRename,
              itemBuilder: (context) => [
                for (final e in widget.styles.entries)
                  PopupMenuItem(
                    height: 34,
                    value: e.key,
                    child: Row(
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: e.value.color,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(e.value.name),
                      ],
                    ),
                  ),
              ],
            ),
          IconButton(
            key: const Key('transcript-copy'),
            tooltip: l.copy,
            iconSize: 17,
            icon: Icon(Icons.copy_rounded, color: c.ink2),
            onPressed: widget.lines.isEmpty
                ? null
                : () => unawaited(_copy(context)),
          ),
        ],
      ),
    );
  }

  Widget _turn(BuildContext context, AudarColors c, _Turn t) {
    final style =
        widget.styles[t.speaker] ??
        SpeakerStyle(
          name: AppLocalizations.of(context).mnSpeakerOthers,
          color: c.muted,
          isYou: false,
        );
    final finished = t.lines.where((x) => !x.partial).toList();
    // A transcript without speakers (the cloud preview): bubbles only.
    if (t.speaker.isEmpty) {
      return Padding(
        key: Key('turn-${t.first}'),
        padding: const EdgeInsets.only(bottom: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [for (final line in t.lines) _bubble(c, style, line)],
        ),
      );
    }
    final canPlay = widget.onPlay != null && finished.isNotEmpty;
    return Padding(
      key: Key('turn-${t.first}'),
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                InkWell(
                  borderRadius: BorderRadius.circular(6),
                  onTap: widget.onRename == null
                      ? null
                      : () => widget.onRename!(t.speaker),
                  child: Text(
                    style.name,
                    style: TextStyle(
                      fontSize: AudarTokens.fsMd,
                      fontWeight: FontWeight.w600,
                      color: style.color,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  _time(context, t.lines.first.startMs),
                  style: TextStyle(fontSize: AudarTokens.fsSm, color: c.muted),
                ),
                if (canPlay)
                  ValueListenableBuilder<Object?>(
                    valueListenable:
                        widget.playing ?? ValueNotifier<Object?>(null),
                    builder: (context, playing, _) {
                      final on = playing == finished.first.startMs;
                      return IconButton(
                        key: Key('turn-play-${t.first}'),
                        visualDensity: VisualDensity.compact,
                        iconSize: 18,
                        tooltip: AppLocalizations.of(context).mnPlay,
                        icon: Icon(
                          on ? Icons.stop_rounded : Icons.play_arrow_outlined,
                          color: c.ink2,
                        ),
                        onPressed: () => unawaited(
                          widget.onPlay!(finished.first, finished.last),
                        ),
                      );
                    },
                  ),
              ],
            ),
          ),
          for (final line in t.lines) _bubble(c, style, line),
        ],
      ),
    );
  }

  Widget _bubble(AudarColors c, SpeakerStyle style, TranscriptLine line) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final bg = style.isYou
        ? style.color.withValues(alpha: dark ? 0.22 : 0.13)
        : c.panel;
    final dir = transcriptDirection(line.text);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Align(
        alignment: dir == TextDirection.rtl
            ? AlignmentDirectional.centerEnd
            : AlignmentDirectional.centerStart,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: line.text),
                  if (line.partial)
                    TextSpan(
                      text: ' ••',
                      style: TextStyle(color: c.muted2),
                    ),
                ],
              ),
              key: line.partial ? const Key('live-partial') : null,
              textDirection: dir,
              style: TextStyle(
                fontSize: AudarTokens.fsMd,
                height: 1.5,
                color: line.partial ? c.muted : c.ink,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
