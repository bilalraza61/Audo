import 'dart:io';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:listenly_text/listenly_text.dart';
import 'package:pdfrx/pdfrx.dart';

/// Why a PDF could not be turned into a book.
class ImportException implements Exception {
  ImportException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Result of reading a PDF.
class ImportedText {
  ImportedText(this.text, this.pageCount, this.language);
  final BookText text;
  final int pageCount;
  final String language;
}

/// Reads the text of a PDF (PDFium, on-device) and cleans it for listening.
class PdfImporter {
  /// Limits that protect the app from hostile or broken files.
  static const maxPages = 6000;
  static const maxCharsPerPage = 60000;

  /// About 10× a very long novel.
  static const maxTotalChars = 30 * 1000 * 1000;

  /// True if the file starts like a PDF ("%PDF-" in the first 1 KB), so other
  /// file types are never handed to the PDF engine.
  static Future<bool> looksLikePdf(String path) async {
    final f = await File(path).open();
    try {
      final head = await f.read(1024);
      return String.fromCharCodes(head).contains('%PDF-');
    } finally {
      await f.close();
    }
  }

  /// [onProgress] gets (pagesDone, pageCount).
  static Future<ImportedText> read(
    String pdfPath, {
    void Function(int done, int total)? onProgress,
  }) async {
    if (!await looksLikePdf(pdfPath)) {
      throw ImportException('This file is not a PDF.');
    }
    final PdfDocument doc;
    try {
      doc = await PdfDocument.openFile(pdfPath);
    } on PdfPasswordException {
      throw ImportException(
        'This PDF is password-protected. Remove the password and try again.',
      );
    } catch (e) {
      throw ImportException('This file could not be opened as a PDF.');
    }

    try {
      final pages = doc.pages;
      if (pages.length > maxPages) {
        throw ImportException('This PDF has too many pages (over $maxPages).');
      }
      final texts = <String>[];
      var total = 0;
      for (var i = 0; i < pages.length; i++) {
        String t;
        try {
          t = await pages[i].loadSearchText(ensureLoaded: true) ?? '';
        } catch (_) {
          t = '';
        }
        // A real page holds a few thousand characters; cap junk pages.
        if (t.length > maxCharsPerPage) t = t.substring(0, maxCharsPerPage);
        total += t.length;
        if (total > maxTotalChars) {
          throw ImportException('This PDF has too much text to read as one book.');
        }
        texts.add(t);
        onProgress?.call(i + 1, pages.length);
      }

      if (kDebugMode) {
        // Debug builds only: keep the raw text to tune the cleaner.
        await File('$pdfPath.raw.txt').writeAsString(
          [for (var i = 0; i < texts.length; i++) '=== page ${i + 1} ===\n${texts[i]}'].join('\n'),
        );
      }

      final letters = texts.fold<int>(
        0,
        (n, t) => n + RegExp(r'[\p{L}]', unicode: true).allMatches(t).length,
      );
      if (letters < 40 * pages.length.clamp(1, 5)) {
        throw ImportException(
          'This looks like a scanned book (pictures of pages). '
          'Scanned books are not supported yet; they are planned for a later version.',
        );
      }

      // Chapters from the PDF's table of contents (top level, or the second
      // level if the top level is a single "book" node).
      var chapterPages = <({int page, String title})>[];
      try {
        var nodes = await doc.loadOutline();
        if (nodes.length == 1 && nodes.first.children.length > 1) {
          nodes = nodes.first.children;
        }
        chapterPages = [
          for (final n in nodes)
            if (n.dest != null && n.title.trim().isNotEmpty)
              (page: n.dest!.pageNumber - 1, title: n.title.trim()),
        ]..sort((a, b) => a.page.compareTo(b.page));
      } catch (_) {
        // No outline: chapters are guessed from headings.
      }

      // Cleaning is pure Dart: run it off the UI thread.
      final text = await Isolate.run(
        () => TextCleaner.clean(texts, chapterPages: chapterPages),
      );
      if (text.isEmpty) {
        throw ImportException('No readable text was found in this PDF.');
      }
      return ImportedText(text, pages.length, guessLanguage(text));
    } finally {
      await doc.dispose();
    }
  }

  /// "ur" if the text is mostly Arabic script, else "en".
  static String guessLanguage(BookText text) {
    final sample = text.sentences.take(200).join(' ');
    final arabic = RegExp(r'[؀-ۿ]').allMatches(sample).length;
    final latin = RegExp(r'[A-Za-z]').allMatches(sample).length;
    return arabic > latin ? 'ur' : 'en';
  }

  /// A readable title from a file name ("my_book-final.pdf" -> "My book final").
  static String titleFromFileName(String name) {
    var t = name.replaceAll(RegExp(r'\.pdf$', caseSensitive: false), '');
    t = t.replaceAll(RegExp(r'[_\-.]+'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
    if (t.isEmpty) return 'Untitled book';
    return t[0].toUpperCase() + t.substring(1);
  }

  static Future<void> deleteQuietly(String path) async {
    try {
      await File(path).delete();
    } catch (_) {}
  }
}
