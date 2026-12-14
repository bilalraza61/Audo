// Dev tool: runs the cleaner on a raw text dump written by a debug build
// (files/books/<id>.pdf.raw.txt on the phone) and prints the result.
//
//   dart run tool/clean_dump.dart path/to/book.pdf.raw.txt
import 'dart:io';

import 'package:listenly_text/listenly_text.dart';

void main(List<String> args) {
  final raw = File(args.single).readAsStringSync().replaceAll('\r\n', '\n');
  final pages = raw.split(RegExp(r'^=== page \d+ ===\n', multiLine: true))
    ..removeAt(0);
  final t = TextCleaner.clean(pages);
  stdout.writeln('${pages.length} pages, ${t.length} sentences, '
      '${t.paragraphStarts.length} paragraphs, ${t.chapters.length} chapters');
  for (final c in t.chapters) {
    stdout.writeln('  chapter "${c.title}" @ ${c.sentence}');
  }
  for (var p = 0; p < t.paragraphStarts.length; p++) {
    final end = p + 1 < t.paragraphStarts.length ? t.paragraphStarts[p + 1] : t.length;
    final text = t.sentences.sublist(t.paragraphStarts[p], end).join(' ');
    stdout.writeln('\n[¶$p p${t.sentencePages[t.paragraphStarts[p]] + 1}] $text');
  }
}
