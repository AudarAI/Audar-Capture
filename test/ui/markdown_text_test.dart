import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:audar/ui/theme/tokens.dart';
import 'package:audar/ui/widgets/markdown_text.dart';

void main() {
  test('blocks: headings, nested lists, tasks, quotes, rules, paragraphs', () {
    final blocks = parseMarkdownBlocks('''
## Summary
We agreed to ship
on Friday.

- Release
  - notes by Sara
1. Freeze
2) Tag
- [x] Done item
- [ ] Open item
> quoted
---
''');
    expect(blocks.map((b) => (b.kind, b.level, b.text)).toList(), [
      (MdKind.heading, 2, 'Summary'),
      (MdKind.paragraph, 0, 'We agreed to ship on Friday.'),
      (MdKind.bullet, 0, 'Release'),
      (MdKind.bullet, 1, 'notes by Sara'),
      (MdKind.ordered, 0, 'Freeze'),
      (MdKind.ordered, 0, 'Tag'),
      (MdKind.task, 0, 'Done item'),
      (MdKind.task, 0, 'Open item'),
      (MdKind.quote, 0, 'quoted'),
      (MdKind.rule, 0, ''),
    ]);
    expect(blocks[5].number, 2);
    expect(blocks[6].checked, isTrue);
    expect(blocks[7].checked, isFalse);
  });

  test('inline emphasis', () {
    final spans = inlineSpans(
      'a **bold** and *it* plus `code`, ~~gone~~ snake_case_name',
      AudarColors.light,
    );
    String flat(InlineSpan s) => s is TextSpan
        ? (s.text ?? '') + (s.children ?? []).map(flat).join()
        : '';
    expect(
      spans.map(flat).join(),
      'a bold and it plus code, gone snake_case_name',
    );
    final bold = spans.whereType<TextSpan>().firstWhere(
      (s) => s.style?.fontWeight == FontWeight.w700,
    );
    expect(flat(bold), 'bold');
    expect(
      spans
          .whereType<TextSpan>()
          .where((s) => s.style?.fontStyle == FontStyle.italic)
          .map(flat),
      ['it'],
    );
  });
}
