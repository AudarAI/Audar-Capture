import 'dart:async';

import '../../platform/meeting_detect_native.dart';
import '../../platform/subtitle_panel.dart';
import 'live_translate_session.dart';
import 'live_translator.dart';

/// Shows the session's idle end countdown on the floating end card shared
/// with Meeting Notes.
class LtEndPresenter {
  LtEndPresenter({
    required this.platform,
    required this.session,
    required this.texts,
  }) {
    session.addListener(_sync);
    _subs
      ..add(platform.endChoices.listen(_onChoice))
      ..add(
        session.autoStopped.listen((_) => unawaited(platform.showMainWindow())),
      );
  }

  final MeetingDetectPlatform platform;
  final LiveTranslateSession session;
  final MeetingEndTexts Function() texts;
  final List<StreamSubscription<Object?>> _subs = [];
  int? _shownSeconds;

  void _sync() {
    final left = session.autoEndRemaining;
    if (left == null) {
      if (_shownSeconds != null) {
        _shownSeconds = null;
        unawaited(platform.hideEndReminder());
      }
      return;
    }
    final seconds = (left.inMilliseconds / 1000).ceil();
    if (seconds == _shownSeconds) return;
    _shownSeconds = seconds;
    unawaited(platform.showEndReminder(texts: texts(), seconds: seconds));
  }

  void _onChoice(MeetingEndChoice c) {
    // The card is shared with Meeting Notes: only answer our own.
    if (_shownSeconds == null) return;
    switch (c) {
      case EndStopNow():
        unawaited(platform.showMainWindow());
        unawaited(session.end());
      case EndKeepRecording():
        session.keepTranslating();
      case EndSnooze(:final minutes):
        session.snoozeReminders(minutes);
      case EndHover(:final hovered):
        session.reminderHovered(hovered);
    }
  }

  void dispose() {
    session.removeListener(_sync);
    for (final s in _subs) {
      unawaited(s.cancel());
    }
  }
}

/// Texts for the floating subtitles, already localised.
typedef SubtitleTexts = ({
  String emptyHint,
  String pause,
  String resume,
  String end,
  String openApp,
});

/// Mirrors the session into the floating subtitle window while it is in
/// subtitle mode, and routes the window's buttons back. "End" asks the
/// window to confirm ([endPending]).
class LtSubtitlePresenter {
  LtSubtitlePresenter({
    required this.panel,
    required this.session,
    required this.texts,
    required this.fontScale,
  }) {
    session.addListener(_sync);
    _subs.add(panel.actions.listen(_onAction));
  }

  final SubtitlePanel panel;
  final LiveTranslateSession session;
  final SubtitleTexts Function() texts;
  final double Function() fontScale;
  final List<StreamSubscription<Object?>> _subs = [];
  final _focusRequests = StreamController<void>.broadcast();
  LiveTranslator? _live;
  bool _shown = false;
  String _last = '';

  /// The subtitles handed back to the window (End, open app, close): show
  /// the Live Translation page.
  Stream<void> get focusRequests => _focusRequests.stream;

  /// End was clicked on the subtitles and the page has not confirmed it yet.
  bool endPending = false;

  /// Most recent sentences kept on the strip.
  static const maxLines = 6;

  void _sync() {
    if (!identical(_live, session.live)) {
      _live?.removeListener(_sync);
      _live = session.live?..addListener(_sync);
    }
    final want = panel.supported && session.isActive && session.subtitleMode;
    if (!want) {
      if (_shown) {
        _shown = false;
        _last = '';
        unawaited(panel.hide());
      }
      return;
    }
    final v = session.live?.value;
    final t = texts();
    final rows = v?.rows ?? const [];
    final SubtitleState state = (
      lines: [
        for (final r in rows.skip(
          rows.length > maxLines ? rows.length - maxLines : 0,
        ))
          (original: r.text, translation: r.translation ?? ''),
      ],
      partial: v?.partial ?? '',
      paused: session.isPaused,
      elapsedSeconds: session.elapsed.inSeconds,
      fontScale: fontScale(),
      showOriginal: session.showOriginal,
      showTranslation: session.showTranslation,
      emptyHint: t.emptyHint,
      pauseLabel: t.pause,
      resumeLabel: t.resume,
      endLabel: t.end,
      openAppLabel: t.openApp,
    );
    final key = state.toString();
    if (key == _last) return;
    _last = key;
    _shown = true;
    unawaited(panel.show(state));
  }

  void _onAction(SubtitleAction a) {
    switch (a) {
      case SubtitleAction.pause:
        session.togglePause();
      case SubtitleAction.end:
        endPending = true;
        session.setSubtitleMode(false);
        _focusRequests.add(null);
      case SubtitleAction.openApp || SubtitleAction.close:
        session.setSubtitleMode(false);
        _focusRequests.add(null);
    }
  }

  void dispose() {
    session.removeListener(_sync);
    _live?.removeListener(_sync);
    for (final s in _subs) {
      unawaited(s.cancel());
    }
    unawaited(_focusRequests.close());
  }
}
