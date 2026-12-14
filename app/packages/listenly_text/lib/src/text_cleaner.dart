/// Turns raw PDF page text into clean, listenable text.
///
/// Pure Dart (no Flutter), so it is fully unit-tested.
///
/// Steps:
///  1. Split every page into lines and trim them.
///  2. Drop page numbers ("12", "- 12 -", "Page 12 of 300", "xii").
///  3. Drop running headers/footers: short lines that repeat at the top or
///     bottom of many pages (e.g. the book title or chapter name).
///  4. Join words hyphenated across lines ("infor-" + "mation").
///  5. Join lines that were cut mid-sentence into paragraphs.
///  6. Split paragraphs into sentences (long ones into speakable chunks).
library;

import 'book_text.dart';

class TextCleaner {
  /// Sentences longer than this are split at commas/spaces so the TTS engine
  /// (limit ~4000 chars) never chokes and skipping stays fine-grained.
  static const int maxChunk = 350;

  /// Paragraphs are cut after this many characters, so hostile input with
  /// no paragraph breaks can't make the cleaner slow.
  static const int maxParagraph = 8000;

  /// Cleans [pages] (raw text, one entry per PDF page, in order).
  ///
  /// [chapterPages] are 0-based page indexes where a chapter starts, with
  /// titles (from the PDF outline). If empty, headings like "Chapter 3" are
  /// detected from the text.
  static BookText clean(
    List<String> pages, {
    List<({int page, String title})> chapterPages = const [],
  }) {
    final pageLines = [for (final p in pages) _lines(p)];
    _dropPageNumbers(pageLines);
    _dropRunningHeadersFooters(pageLines);

    final chapterStartPages = {for (final c in chapterPages) c.page};
    final paragraphs = <_Para>[];
    _Para? current;
    for (var pi = 0; pi < pageLines.length; pi++) {
      final lines = pageLines[pi];
      final typical = _typicalLineLength(lines);
      // A new page starts a new paragraph when a chapter starts here, or
      // when the previous page ended a sentence.
      if (current != null &&
          (chapterStartPages.contains(pi) || _endsSentence(current.tail))) {
        paragraphs.add(current);
        current = null;
      }
      for (var li = 0; li < lines.length; li++) {
        final line = lines[li];
        if (line.isEmpty) {
          // Blank line = paragraph break, unless the text clearly continues
          // (previous paragraph ended mid-sentence).
          if (current != null && _endsSentence(current.tail)) {
            paragraphs.add(current);
            current = null;
          }
          continue;
        }
        if (current == null) {
          current = _Para(line, pi);
          continue;
        }
        if (current.length > maxParagraph ||
            _isHeading(line) ||
            (current.length <= 70 && _isHeading(current.text))) {
          paragraphs.add(current);
          current = _Para(line, pi);
          continue;
        }
        final how = _join(current.tail, current.lastLine, line, typical);
        if (how != _Join.none) {
          current.append(line, how);
        } else {
          paragraphs.add(current);
          current = _Para(line, pi);
        }
      }
    }
    if (current != null) paragraphs.add(current);

    // Build sentences.
    final sentences = <String>[];
    final paraStarts = <int>[];
    final sentencePages = <int>[];
    final headingSentences = <int, String>{};
    for (final p in paragraphs) {
      final text = _normalizeSpaces(p.text);
      if (text.isEmpty || !_hasSpeakableChars(text)) continue;
      paraStarts.add(sentences.length);
      if (_isHeading(text)) headingSentences[sentences.length] = text;
      for (final s in splitSentences(text)) {
        sentences.add(s);
        sentencePages.add(p.page);
      }
    }

    // Chapters.
    final chapters = <Chapter>[];
    if (chapterPages.isNotEmpty) {
      for (final c in chapterPages) {
        final idx = sentencePages.indexWhere((pg) => pg >= c.page);
        if (idx < 0) continue;
        if (chapters.isNotEmpty && chapters.last.sentence == idx) continue;
        chapters.add(Chapter(c.title.trim(), idx));
      }
    } else {
      final seen = <String>{};
      headingSentences.forEach((idx, title) {
        if (_chapterHeading.hasMatch(title) && seen.add(title.toLowerCase())) {
          chapters.add(Chapter(title, idx));
        }
      });
    }
    chapters.sort((a, b) => a.sentence.compareTo(b.sentence));

    return BookText(
      sentences: sentences,
      paragraphStarts: paraStarts,
      sentencePages: sentencePages,
      chapters: chapters,
    );
  }

  // ---------------------------------------------------------------- lines --

  /// PDFium marks a word hyphenated at a line end with U+0002 and joins the
  /// two lines ("rem\x02ember the stories"). We put the line break back so
  /// paragraph detection sees the real (short) last line; [_join] then glues
  /// the word together again.
  static const _softBreak = '\u0002';

  static List<String> _lines(String page) => page
      .replaceAll('\r\n', '\n')
      .replaceAll('\r', '\n')
      .replaceAll(RegExp('$_softBreak\\s*'), '$_softBreak\n')
      // Soft hyphen, zero-width chars, form feed.
      .replaceAll(RegExp('[­​‌‍﻿\f]'), '')
      // Ligatures PDFs often emit.
      .replaceAll('ﬀ', 'ff')
      .replaceAll('ﬁ', 'fi')
      .replaceAll('ﬂ', 'fl')
      .replaceAll('ﬃ', 'ffi')
      .replaceAll('ﬄ', 'ffl')
      .split('\n')
      .map((l) => l.replaceAll(RegExp(r'[ \t ]+'), ' ').trim())
      .toList();

  static final _pageNumber = RegExp(
    r'^(?:[-–—•·|\s]*)(?:page|p\.|pg\.?)?\s*'
    r'(?:\d{1,4}|m{0,3}(?:cm|cd|d?c{0,3})(?:xc|xl|l?x{0,3})(?:ix|iv|v?i{0,3}))'
    r'(?:\s*(?:of|/)\s*\d{1,4})?(?:[-–—•·|\s]*)$',
    caseSensitive: false,
  );

  static bool isPageNumber(String line) =>
      line.isNotEmpty && line.length <= 20 && _pageNumber.hasMatch(line);

  /// Removes page-number lines among the first/last 3 non-empty lines.
  static void _dropPageNumbers(List<List<String>> pages) {
    for (final lines in pages) {
      for (final idx in [..._edgeIndexes(lines)]) {
        if (isPageNumber(lines[idx])) lines[idx] = '';
      }
    }
  }

  static Iterable<int> _edgeIndexes(List<String> lines, {int n = 3}) sync* {
    final nonEmpty = [
      for (var i = 0; i < lines.length; i++)
        if (lines[i].isNotEmpty) i,
    ];
    final seen = <int>{};
    for (final i in nonEmpty.take(n)) {
      if (seen.add(i)) yield i;
    }
    for (final i in nonEmpty.reversed.take(n)) {
      if (seen.add(i)) yield i;
    }
  }

  /// A key for comparing header/footer lines: digits removed (so
  /// "Chapter 3 · 41" and "Chapter 3 · 42" match), case and spaces folded.
  static String _hfKey(String line) => line
      .toLowerCase()
      .replaceAll(RegExp(r'\d+'), '#')
      .replaceAll(RegExp(r'[^a-z#\p{L}]+', unicode: true), '');

  /// Drops short lines at page edges that repeat on many pages.
  static void _dropRunningHeadersFooters(List<List<String>> pages) {
    if (pages.length < 4) return;
    final counts = <String, int>{};
    for (final lines in pages) {
      final keys = <String>{};
      for (final i in _edgeIndexes(lines, n: 2)) {
        final l = lines[i];
        if (l.length > 80) continue;
        final k = _hfKey(l);
        if (k.isEmpty) continue;
        keys.add(k);
      }
      for (final k in keys) {
        counts[k] = (counts[k] ?? 0) + 1;
      }
    }
    // Repeats on at least 3 pages and on >= 20% of pages.
    final threshold = (pages.length * 0.2).ceil().clamp(3, 1 << 30);
    final running = {
      for (final e in counts.entries)
        if (e.value >= threshold) e.key,
    };
    // Chapter-title headers repeat on fewer pages (e.g. only odd pages of
    // one chapter): a heading-like line at a page edge is kept only where it
    // first appears (the real chapter heading).
    final seenHeading = <String>{};
    for (final lines in pages) {
      for (final i in [..._edgeIndexes(lines, n: 2)]..sort()) {
        final l = lines[i];
        if (l.length > 80) continue;
        // Exact text: "Chapter 1" and "Chapter 2" must stay different.
        final exact = l.toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
        final chapterLike = _chapterHeading.hasMatch(l) && _isHeading(l);
        if (chapterLike) {
          if (!seenHeading.add(exact)) lines[i] = '';
        } else if (running.contains(_hfKey(l))) {
          lines[i] = '';
        } else if (_isHeading(l)) {
          if (!seenHeading.add(exact)) lines[i] = '';
        }
      }
    }
  }

  // ------------------------------------------------------------- joining --

  static final _sentenceEnd = RegExp(r'''[.!?…:;]["'”’»)\]]*$''');

  static bool _endsSentence(String text) => _sentenceEnd.hasMatch(text);

  static final _chapterHeading = RegExp(
    r'^(chapter|part|book|section|prologue|epilogue|introduction|preface|'
    r'foreword|afterword|appendix|conclusion|contents|acknowledg)',
    caseSensitive: false,
  );

  /// A short line with no sentence punctuation that looks like a title.
  static bool _isHeading(String line) {
    if (line.length > 70) return false;
    if (_chapterHeading.hasMatch(line) &&
        !_endsSentence(line) &&
        line.split(' ').length <= 8) {
      return true;
    }
    // ALL CAPS short line (at least 2 letters), e.g. "THE BEGINNING".
    final letters = line.replaceAll(RegExp(r'[^\p{L}]', unicode: true), '');
    return letters.length >= 3 &&
        line.split(' ').length <= 8 &&
        letters == letters.toUpperCase() &&
        letters != letters.toLowerCase();
  }

  static final _hyphenEnd = RegExp(r'(\p{L})-$', unicode: true);
  static final _startsLower = RegExp(r'^\p{Ll}', unicode: true);

  /// Typical (upper-median) length of the text lines on a page.
  static int _typicalLineLength(List<String> lines) {
    final lens = [for (final l in lines) if (l.length > 20) l.length]..sort();
    if (lens.length < 3) return 0;
    return lens[(lens.length * 0.6).floor()];
  }

  /// How [next] continues a paragraph whose text ends with [prevTail].
  /// [prevLine] is the paragraph's last physical line; [typical] the usual
  /// line length on the page (0 if unknown).
  static _Join _join(String prevTail, String prevLine, String next, int typical) {
    if (prevTail.endsWith(_softBreak)) return _Join.dropLast;
    // "infor-" + "mation" -> "information"
    if (_hyphenEnd.hasMatch(prevTail) && _startsLower.hasMatch(next)) {
      return _Join.dropLast;
    }
    if (!_endsSentence(prevTail)) return _Join.space;
    // Ends with punctuation: a new line starting lowercase still continues
    // (e.g. "e.g." or a wrapped abbreviation).
    if (_startsLower.hasMatch(next)) return _Join.space;
    // A sentence end on a clearly short line = last line of a paragraph.
    if (typical > 0 && prevLine.length < typical * 0.85) return _Join.none;
    // Otherwise it was wrapped exactly at a sentence end; keep going.
    return _Join.space;
  }

  static String _normalizeSpaces(String s) => s
      .replaceAll(_softBreak, '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  static bool _hasSpeakableChars(String s) =>
      RegExp(r'[\p{L}\p{N}]', unicode: true).hasMatch(s);

  // ----------------------------------------------------------- sentences --

  static final _abbrev = RegExp(
    r'\b(?:mr|mrs|ms|dr|prof|sr|jr|st|vs|etc|e\.g|i\.e|fig|no|vol|ch|pp|'
    r'a\.m|p\.m|approx|dept|est|inc|ltd|co|jan|feb|mar|apr|jun|jul|aug|sep|sept|oct|'
    r'nov|dec|mt|gen|col|capt|lt|sgt|rev|hon)\.$',
    caseSensitive: false,
  );

  static final _initial = RegExp(r'^\p{L}\.$', unicode: true);

  /// Splits a paragraph into sentences; very long ones are split further.
  static List<String> splitSentences(String text) {
    final out = <String>[];
    final re = RegExp(
      r'''[^.!?…۔؟]+(?:[.!?…۔؟]+["'”’»)\]]*|$)\s*''',
      unicode: true,
    );
    final buf = StringBuffer();
    for (final m in re.allMatches(text)) {
      final piece = m.group(0)!;
      buf.write(piece);
      final trimmedPiece = piece.trimRight();
      // Don't split after abbreviations or initials ("J. R. R."). Only the
      // end of the text is inspected, so this stays fast on any input.
      final tail = trimmedPiece.length > 12
          ? trimmedPiece.substring(trimmedPiece.length - 12)
          : trimmedPiece;
      final lastWord = tail.substring(tail.lastIndexOf(' ') + 1);
      final isInitial = _initial.hasMatch(lastWord);
      if ((_abbrev.hasMatch(' $tail') || isInitial) && buf.length < maxChunk * 2) {
        continue;
      }
      out.addAll(_chunk(buf.toString().trim()));
      buf.clear();
    }
    if (buf.toString().trim().isNotEmpty) out.addAll(_chunk(buf.toString().trim()));
    return out.where((s) => s.isNotEmpty).toList();
  }

  static final _chunkSeparators = [RegExp(r'[;:—–]\s'), RegExp(r',\s'), RegExp(r'\s')];

  static List<String> _chunk(String s) {
    if (s.length <= maxChunk) return [s];
    final out = <String>[];
    var from = 0;
    while (s.length - from > maxChunk) {
      final window = s.substring(from, from + maxChunk);
      var cut = -1;
      for (final sep in _chunkSeparators) {
        final ms = sep.allMatches(window).toList();
        if (ms.isNotEmpty && ms.last.start > maxChunk ~/ 3) {
          cut = ms.last.end;
          break;
        }
      }
      if (cut <= 0) cut = maxChunk;
      final piece = window.substring(0, cut).trim();
      if (piece.isNotEmpty) out.add(piece);
      from += cut;
    }
    final rest = s.substring(from).trim();
    if (rest.isNotEmpty) out.add(rest);
    return out;
  }
}

enum _Join { none, space, dropLast }

/// A paragraph being built. Appending is O(line); checks only look at the
/// [tail], never the whole text.
class _Para {
  _Para(String first, this.page) : lastLine = first {
    _parts.add(first);
    _length = first.length;
  }

  final int page;
  final _parts = <String>[];
  int _length = 0;
  String lastLine;

  int get length => _length;

  /// The end of the text (last part plus a little of the one before), enough
  /// for the sentence-end / hyphen checks.
  String get tail {
    final last = _parts.last;
    if (last.length >= 20 || _parts.length == 1) return last;
    return _parts[_parts.length - 2] + last;
  }

  void append(String line, _Join how) {
    if (how == _Join.dropLast) {
      // Remove the trailing hyphen / soft-break marker of the last part.
      final last = _parts.removeLast();
      _parts.add(last.substring(0, last.length - 1));
      _length--;
    } else if (how == _Join.space) {
      _parts.add(' ');
      _length++;
    }
    _parts.add(line);
    _length += line.length;
    lastLine = line;
  }

  String get text => _parts.join();
}
