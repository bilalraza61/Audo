import 'package:test/test.dart';
import 'package:listenly_text/listenly_text.dart';

String page(String title, int n, String body) => '$title\n$body\n$n';

void main() {
  group('page numbers', () {
    test('recognised', () {
      for (final s in ['12', '- 12 -', 'Page 12', 'page 12 of 300', 'xii', '— 7 —', '12/300']) {
        expect(TextCleaner.isPageNumber(s), isTrue, reason: s);
      }
    });
    test('normal text is not a page number', () {
      for (final s in ['It was 1984.', 'Chapter 12', 'Mix it', 'Mild', '']) {
        expect(TextCleaner.isPageNumber(s), isFalse, reason: s);
      }
    });
  });

  test('joins hyphenated words and broken lines', () {
    final t = TextCleaner.clean([
      'The infor-\nmation was\ncarried across the river.',
    ]);
    expect(t.sentences, ['The information was carried across the river.']);
  });

  test('PDFium soft line-break marker (real output)', () {
    // Exactly what pdfrx returns for a hyphenated line end: the word is
    // marked with U+0002 and the next line is glued on.
    const raw =
        'The garden behind the old library had been locked for as long as anyone\n'
        'in the village could remember. Children made up stories about it, and\n'
        'the grown-ups, who had once been those children, pretended not to rem\u0002ember the stories they had told.\n'
        'Mira found the key on a Tuesday. It was hanging on a nail inside the\n'
        'library storeroom, behind a stack of old encyclopaedias nobody opened.';
    final t = TextCleaner.clean([raw]);
    expect(t.sentences.join(' '), contains('pretended not to remember the stories'));
    expect(t.sentences.join(' '), isNot(contains('\u0002')));
    expect(t.paragraphStarts.length, 2);
    expect(t.sentences[t.paragraphStarts[1]], 'Mira found the key on a Tuesday.');
  });

  test('keeps real hyphens before capitals', () {
    final t = TextCleaner.clean(['He went to the Anglo-\nSaxon hall.']);
    expect(t.sentences.single, 'He went to the Anglo- Saxon hall.');
  });

  test('removes page numbers and running headers/footers', () {
    const words = ['apple', 'river', 'stone', 'cloud', 'bread', 'glass'];
    final pages = [
      for (var i = 1; i <= 6; i++)
        page('THE GREAT BOOK', i, 'Body text about ${words[i - 1]} goes on.'),
    ];
    final t = TextCleaner.clean(pages);
    final all = t.sentences.join(' ');
    expect(all, isNot(contains('GREAT BOOK')));
    for (final w in words) {
      expect(all, contains('Body text about $w goes on.'));
    }
    expect(RegExp(r'\d').hasMatch(all), isFalse);
  });

  test('chapter-title running header is spoken once', () {
    final t = TextCleaner.clean([
      'Chapter 1\nIt began in spring. The birds came back.\n1',
      'The river rose that year.\nChapter 1\n2',
      'Nobody had seen such rain.\n3',
      'Chapter 2\nThen summer came.\n4',
      'It was hot for weeks.\n5',
    ]);
    final all = t.sentences.join(' | ');
    expect('Chapter 1'.allMatches(all).length, 1, reason: all);
    expect(t.chapters.map((c) => c.title), ['Chapter 1', 'Chapter 2']);
  });

  test('sentence joins across pages', () {
    final t = TextCleaner.clean([
      'It was a dark and stormy\n1',
      'night, and the rain fell.\n2',
    ]);
    expect(t.sentences, ['It was a dark and stormy night, and the rain fell.']);
  });

  test('splits sentences but not abbreviations or initials', () {
    final s = TextCleaner.splitSentences(
      'Mr. Smith met Dr. Jones at 5 p.m. today. J. R. R. Tolkien wrote it! Did he? Yes.',
    );
    expect(s, [
      'Mr. Smith met Dr. Jones at 5 p.m. today.',
      'J. R. R. Tolkien wrote it!',
      'Did he?',
      'Yes.',
    ]);
  });

  test('splits Urdu sentences on ۔ and ؟', () {
    final s = TextCleaner.splitSentences('یہ ایک کتاب ہے۔ کیا آپ نے پڑھی؟ ہاں۔');
    expect(s.length, 3);
  });

  test('very long sentences are chunked', () {
    final long = List.filled(120, 'word, another').join(' ');
    final s = TextCleaner.splitSentences('$long.');
    expect(s.length, greaterThan(1));
    for (final c in s) {
      expect(c.length, lessThanOrEqualTo(TextCleaner.maxChunk));
    }
    expect(s.join(' ').replaceAll(RegExp(r'\s+'), ' '), '$long.');
  });

  test('paragraph break after short final line', () {
    const p =
        'This is a long line of text that fills the whole width of the page\n'
        'and this one also fills the whole width of the page with words.\n'
        'Short end.\n'
        'A new paragraph starts here and it is also a fairly long line.\n'
        'It continues on this line which is long enough to be typical too.';
    final t = TextCleaner.clean([p]);
    expect(t.paragraphStarts.length, 2);
    expect(t.sentences[t.paragraphStarts[1]], startsWith('A new paragraph'));
  });

  test('detects chapter headings when no outline', () {
    final t = TextCleaner.clean([
      'Chapter 1\nThe Start\nOnce upon a time there was a cat.',
      'CHAPTER 2\nThe cat slept all day long.',
    ]);
    expect(t.chapters.map((c) => c.title), ['Chapter 1', 'CHAPTER 2']);
    expect(t.sentences[t.chapters[1].sentence], 'CHAPTER 2');
  });

  test('uses outline chapters by page', () {
    final t = TextCleaner.clean(
      ['First page text.', 'Second page text.', 'Third page text.'],
      chapterPages: [(page: 0, title: 'One'), (page: 2, title: 'Two')],
    );
    expect(t.chapters.map((c) => c.sentence), [0, 2]);
  });

  test('ligatures and soft hyphens', () {
    final t = TextCleaner.clean(['The \uFB01rst o\u00AD\uFB03ce.']);
    expect(t.sentences.single, 'The first office.');
  });

  group('BookText navigation', () {
    final t = BookText(
      sentences: List.generate(10, (i) => 'S$i.'),
      paragraphStarts: [0, 3, 6],
      sentencePages: List.filled(10, 0),
      chapters: const [Chapter('A', 0), Chapter('B', 6)],
    );
    test('paragraph skip', () {
      expect(t.nextParagraph(1), 3);
      expect(t.nextParagraph(7), isNull);
      expect(t.previousParagraph(4), 3);
      expect(t.previousParagraph(3), 0);
    });
    test('chapter skip', () {
      expect(t.nextChapter(2), 6);
      expect(t.previousChapter(6), 0);
      expect(t.previousChapter(9), 6);
    });
    test('progress and json round-trip', () {
      expect(t.progressAt(0), 0);
      expect(t.progressAt(10), 1);
      final back = BookText.decode(t.encode());
      expect(back.sentences, t.sentences);
      expect(back.chapters.last.title, 'B');
    });
  });
}
