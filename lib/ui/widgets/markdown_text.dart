import 'package:flutter/material.dart';

import '../theme/tokens.dart';

/// Renders the subset of Markdown the meeting notes use: `#` headings,
/// paragraphs, `-`/`*`/`+` and `1.` lists (nested by indentation), `>`
/// quotes, `---` rules, `- [ ]` task items and inline `**bold**`, `*italic*`,
/// `` `code` `` and `~~strike~~`. Anything else shows as plain text.
class MarkdownText extends StatelessWidget {
  const MarkdownText(this.source, {super.key});
  final String source;

  @override
  Widget build(BuildContext context) {
    final c = AudarColors.of(context);
    final base = TextStyle(
      fontSize: AudarTokens.fsMd + 1,
      height: 1.65,
      color: c.ink2,
    );
    final blocks = parseMarkdownBlocks(source);
    return SelectionArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, b) in blocks.indexed)
            _block(context, b, base, c, first: i == 0),
        ],
      ),
    );
  }

  Widget _block(
    BuildContext context,
    MdBlock b,
    TextStyle base,
    AudarColors c, {
    required bool first,
  }) {
    switch (b.kind) {
      case MdKind.heading:
        final size = switch (b.level) {
          1 => 24.0,
          2 => 19.0,
          3 => 16.5,
          _ => 15.0,
        };
        return Padding(
          padding: EdgeInsets.only(
            top: first ? 0 : (b.level <= 2 ? 26 : 16),
            bottom: 8,
          ),
          child: Text.rich(
            TextSpan(children: inlineSpans(b.text, c)),
            style: base.copyWith(
              fontSize: size,
              fontWeight: FontWeight.w700,
              height: 1.3,
              color: c.ink,
            ),
          ),
        );
      case MdKind.rule:
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Divider(height: 1, color: c.hairline),
        );
      case MdKind.quote:
        return Container(
          margin: const EdgeInsets.symmetric(vertical: 6),
          padding: const EdgeInsets.only(left: 12),
          decoration: BoxDecoration(
            border: Border(left: BorderSide(color: c.hairlineStrong, width: 3)),
          ),
          child: Text.rich(
            TextSpan(children: inlineSpans(b.text, c)),
            style: base.copyWith(color: c.muted),
          ),
        );
      case MdKind.bullet || MdKind.ordered || MdKind.task:
        final marker = switch (b.kind) {
          MdKind.ordered => '${b.number}.',
          MdKind.task => b.checked ? '☑' : '☐',
          _ => const ['•', '◦', '▪'][b.level % 3],
        };
        return Padding(
          padding: EdgeInsets.only(left: 4 + b.level * 20.0, top: 2, bottom: 2),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: b.kind == MdKind.ordered ? 24 : 18,
                child: Text(marker, style: base.copyWith(color: c.muted)),
              ),
              Expanded(
                child: Text.rich(
                  TextSpan(children: inlineSpans(b.text, c)),
                  style: base,
                ),
              ),
            ],
          ),
        );
      case MdKind.paragraph:
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Text.rich(
            TextSpan(children: inlineSpans(b.text, c)),
            style: base,
          ),
        );
    }
  }
}

enum MdKind { heading, paragraph, bullet, ordered, task, quote, rule }

class MdBlock {
  const MdBlock(
    this.kind,
    this.text, {
    this.level = 0,
    this.number = 0,
    this.checked = false,
  });
  final MdKind kind;
  final String text;

  /// Heading level, or list nesting depth.
  final int level;
  final int number;
  final bool checked;

  @override
  String toString() => '$kind($level): $text';
}

final _heading = RegExp(r'^(#{1,6})\s+(.*?)\s*#*\s*$');
final _bullet = RegExp(r'^(\s*)[-*+]\s+(.*)$');
final _task = RegExp(r'^\[([ xX])\]\s+(.*)$');
final _ordered = RegExp(r'^(\s*)(\d+)[.)]\s+(.*)$');
final _rule = RegExp(r'^\s*([-*_])(\s*\1){2,}\s*$');

List<MdBlock> parseMarkdownBlocks(String source) {
  final out = <MdBlock>[];
  final para = <String>[];
  void flush() {
    if (para.isNotEmpty) out.add(MdBlock(MdKind.paragraph, para.join(' ')));
    para.clear();
  }

  int depth(String indent) => indent.replaceAll('\t', '    ').length ~/ 2;

  for (final raw in source.replaceAll('\r\n', '\n').split('\n')) {
    final line = raw.trimRight();
    if (line.trim().isEmpty) {
      flush();
      continue;
    }
    if (_rule.hasMatch(line)) {
      flush();
      out.add(const MdBlock(MdKind.rule, ''));
      continue;
    }
    if (_heading.firstMatch(line) case final m?) {
      flush();
      out.add(MdBlock(MdKind.heading, m.group(2)!, level: m.group(1)!.length));
      continue;
    }
    if (_bullet.firstMatch(line) case final m?) {
      flush();
      final text = m.group(2)!;
      if (_task.firstMatch(text) case final t?) {
        out.add(
          MdBlock(
            MdKind.task,
            t.group(2)!,
            level: depth(m.group(1)!),
            checked: t.group(1) != ' ',
          ),
        );
      } else {
        out.add(MdBlock(MdKind.bullet, text, level: depth(m.group(1)!)));
      }
      continue;
    }
    if (_ordered.firstMatch(line) case final m?) {
      flush();
      out.add(
        MdBlock(
          MdKind.ordered,
          m.group(3)!,
          level: depth(m.group(1)!),
          number: int.parse(m.group(2)!),
        ),
      );
      continue;
    }
    if (line.trimLeft().startsWith('>')) {
      flush();
      out.add(
        MdBlock(
          MdKind.quote,
          line.trimLeft().replaceFirst(RegExp(r'^>+\s?'), ''),
        ),
      );
      continue;
    }
    // A wrapped list item continues the previous item.
    if (para.isEmpty &&
        out.isNotEmpty &&
        raw.startsWith('  ') &&
        out.last.kind != MdKind.paragraph) {
      final last = out.removeLast();
      out.add(
        MdBlock(
          last.kind,
          '${last.text} ${line.trim()}',
          level: last.level,
          number: last.number,
          checked: last.checked,
        ),
      );
      continue;
    }
    para.add(line.trim());
  }
  flush();
  return out;
}

final _inline = RegExp(
  r'(\*\*|__)(.+?)\1|(?<![\w*])\*(?!\s)(.+?)(?<!\s)\*(?!\*)|(?<!\w)_(?!\s)(.+?)(?<!\s)_(?!\w)|`([^`]+)`|~~(.+?)~~',
);

/// Inline emphasis → spans.
List<InlineSpan> inlineSpans(String text, AudarColors c) {
  final spans = <InlineSpan>[];
  var at = 0;
  for (final m in _inline.allMatches(text)) {
    if (m.start > at) spans.add(TextSpan(text: text.substring(at, m.start)));
    if (m.group(2) case final s?) {
      spans.add(
        TextSpan(
          children: inlineSpans(s, c),
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
      );
    } else if ((m.group(3) ?? m.group(4)) case final s?) {
      spans.add(
        TextSpan(
          children: inlineSpans(s, c),
          style: const TextStyle(fontStyle: FontStyle.italic),
        ),
      );
    } else if (m.group(5) case final s?) {
      spans.add(
        TextSpan(
          text: s,
          style: TextStyle(
            fontFamily: AudarTokens.mono,
            fontFamilyFallback: AudarTokens.monoFallback,
            fontSize: AudarTokens.fsBase,
            backgroundColor: c.panel2,
          ),
        ),
      );
    } else if (m.group(6) case final s?) {
      spans.add(
        TextSpan(
          text: s,
          style: const TextStyle(decoration: TextDecoration.lineThrough),
        ),
      );
    }
    at = m.end;
  }
  if (at < text.length) spans.add(TextSpan(text: text.substring(at)));
  return spans;
}
