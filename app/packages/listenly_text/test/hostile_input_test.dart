// Hostile or broken PDFs must not make the cleaner slow or crash it.
import 'package:listenly_text/listenly_text.dart';
import 'package:test/test.dart';

void expectFast(String name, List<String> pages) {
  final sw = Stopwatch()..start();
  final t = TextCleaner.clean(pages);
  sw.stop();
  expect(sw.elapsed, lessThan(const Duration(seconds: 5)), reason: name);
  for (final s in t.sentences) {
    expect(s.length, lessThanOrEqualTo(TextCleaner.maxChunk), reason: name);
  }
}

void main() {
  test('2 MB line without punctuation or spaces', () {
    expectFast('no-space', ['a' * 2000000]);
  });

  test('2 MB of words without punctuation', () {
    expectFast('no-punct', [List.filled(400000, 'word').join(' ')]);
  });

  test('endless abbreviations', () {
    expectFast('abbrev', [List.filled(200000, 'Mr.').join(' ')]);
  });

  test('endless initials', () {
    expectFast('initials', [List.filled(200000, 'J.').join(' ')]);
  });

  test('100k hyphenated lines', () {
    expectFast('hyphens', [List.filled(100000, 'abc-').join('\n')]);
  });

  test('100k soft-break lines', () {
    expectFast('softbreak', [List.filled(100000, 'abc\u0002').join('\n')]);
  });

  test('many pages of the same short line', () {
    expectFast('headers', List.filled(5000, 'HEADER\nBody text.\n12'));
  });

  test('empty, whitespace and control-only pages', () {
    final t = TextCleaner.clean(['', '   ', '\n\n\n', '\u0002\u0002', '\f']);
    expect(t.sentences, isEmpty);
  });
}
