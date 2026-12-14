import 'dart:convert';

/// A chapter: its title and the index of its first sentence.
class Chapter {
  const Chapter(this.title, this.sentence);
  final String title;
  final int sentence;

  Map<String, Object> toJson() => {'t': title, 's': sentence};
  factory Chapter.fromJson(Map<String, dynamic> j) =>
      Chapter(j['t'] as String, j['s'] as int);
}

/// The cleaned, listenable text of a book. Positions are sentence indexes.
class BookText {
  BookText({
    required this.sentences,
    required this.paragraphStarts,
    required this.sentencePages,
    required this.chapters,
  });

  final List<String> sentences;

  /// Sorted sentence indexes where each paragraph starts.
  final List<int> paragraphStarts;

  /// 0-based PDF page of each sentence.
  final List<int> sentencePages;

  /// Sorted by [Chapter.sentence].
  final List<Chapter> chapters;

  int get length => sentences.length;
  bool get isEmpty => sentences.isEmpty;

  /// Index into [paragraphStarts] of the paragraph containing [sentence].
  int paragraphOf(int sentence) => _lastAtOrBefore(paragraphStarts, sentence);

  /// Index into [chapters] of the chapter containing [sentence], or -1.
  int chapterOf(int sentence) =>
      _lastAtOrBefore([for (final c in chapters) c.sentence], sentence);

  /// Start of the next paragraph after [sentence], or null at the end.
  int? nextParagraph(int sentence) {
    final p = paragraphOf(sentence);
    return p + 1 < paragraphStarts.length ? paragraphStarts[p + 1] : null;
  }

  /// Start of the current paragraph, or of the previous one if already
  /// at (or just past) the start, like "previous track" in a music player.
  int previousParagraph(int sentence) {
    final p = paragraphOf(sentence);
    if (p < 0) return 0;
    if (sentence - paragraphStarts[p] >= 1 || p == 0) {
      return paragraphStarts[p];
    }
    return paragraphStarts[p - 1];
  }

  int? nextChapter(int sentence) {
    final c = chapterOf(sentence);
    return c + 1 < chapters.length ? chapters[c + 1].sentence : null;
  }

  int previousChapter(int sentence) {
    final c = chapterOf(sentence);
    if (c < 0) return 0;
    if (sentence - chapters[c].sentence >= 3 || c == 0) {
      return chapters[c].sentence;
    }
    return chapters[c - 1].sentence;
  }

  /// Number of characters up to [sentence], for a smooth progress percentage.
  late final List<int> _cumChars = () {
    final out = List<int>.filled(sentences.length + 1, 0);
    for (var i = 0; i < sentences.length; i++) {
      out[i + 1] = out[i] + sentences[i].length + 1;
    }
    return out;
  }();

  double progressAt(int sentence) {
    if (sentences.isEmpty) return 0;
    final i = sentence.clamp(0, sentences.length);
    return _cumChars[i] / _cumChars.last;
  }

  /// Rough listening time left at 1x (≈ 15 characters per second).
  Duration remainingAt(int sentence, {double speed = 1.0}) {
    if (sentences.isEmpty) return Duration.zero;
    final i = sentence.clamp(0, sentences.length);
    final chars = _cumChars.last - _cumChars[i];
    return Duration(seconds: (chars / (15 * speed)).round());
  }

  Map<String, Object> toJson() => {
    'v': 1,
    'sentences': sentences,
    'paragraphs': paragraphStarts,
    'pages': sentencePages,
    'chapters': [for (final c in chapters) c.toJson()],
  };

  String encode() => jsonEncode(toJson());

  factory BookText.decode(String s) {
    final j = jsonDecode(s) as Map<String, dynamic>;
    return BookText(
      sentences: (j['sentences'] as List).cast<String>(),
      paragraphStarts: (j['paragraphs'] as List).cast<int>(),
      sentencePages: (j['pages'] as List).cast<int>(),
      chapters: [
        for (final c in j['chapters'] as List)
          Chapter.fromJson(c as Map<String, dynamic>),
      ],
    );
  }
}

/// Last index i with list[i] <= value (list sorted), or -1.
int _lastAtOrBefore(List<int> list, int value) {
  var lo = 0, hi = list.length - 1, ans = -1;
  while (lo <= hi) {
    final mid = (lo + hi) >> 1;
    if (list[mid] <= value) {
      ans = mid;
      lo = mid + 1;
    } else {
      hi = mid - 1;
    }
  }
  return ans;
}
