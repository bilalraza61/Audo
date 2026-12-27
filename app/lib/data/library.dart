import 'dart:io';
import 'dart:math';

import 'package:android_file_picker/android_file_picker.dart';
import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart';
import 'package:file_picker/file_picker.dart';
import 'package:listenly_text/listenly_text.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../services/pdf_importer.dart';
import 'database.dart';

export 'database.dart' show Book, Bookmark;

/// Bump when the text cleaner changes in a way worth re-processing books.
const cleanerVersion = 2;

/// The user's books, reading positions and settings. All local.
class Library {
  Library(this.db);
  final AppDatabase db;

  late final Directory _booksDir;

  Future<void> init() async {
    final base = await getApplicationSupportDirectory();
    _booksDir = Directory(p.join(base.path, 'books'));
    await _booksDir.create(recursive: true);
  }

  /// Re-cleans books imported with an older text cleaner, keeping the
  /// listener's place (by progress). Runs in the background after start-up;
  /// a book that fails simply keeps its old text.
  Future<void> upgradeOldBooks({Future<void> Function(int bookId)? beforeChange}) async {
    await _backfillHashes();
    final old = await (db.select(db.books)
          ..where((b) => b.cleanerVersion.isSmallerThanValue(cleanerVersion)))
        .get();
    for (final b in old) {
      try {
        final r = await PdfImporter.read(b.pdfPath);
        final t = r.text;
        var pos = 0;
        while (pos < t.length && t.progressAt(pos) < b.progress) {
          pos++;
        }
        if (b.position >= b.sentenceCount && b.sentenceCount > 0) pos = t.length;
        await beforeChange?.call(b.id);
        await File(b.contentPath).writeAsString(t.encode(), flush: true);
        final c = t.chapterOf(pos);
        await (db.update(db.books)..where((x) => x.id.equals(b.id))).write(
          BooksCompanion(
            sentenceCount: Value(t.length),
            chapterCount: Value(t.chapters.length),
            position: Value(pos),
            progress: Value(t.progressAt(pos)),
            chapterTitle: Value(c >= 0 ? t.chapters[c].title : null),
            secondsLeft: Value(t.remainingAt(pos).inSeconds),
            language: Value(r.language),
            cleanerVersion: const Value(cleanerVersion),
          ),
        );
      } catch (_) {}
    }
  }

  // ---------------------------------------------------------------- books --

  /// Most recently opened (or added) first.
  Stream<List<Book>> watchBooks() {
    final q = db.select(db.books)
      ..orderBy([
        (b) => OrderingTerm(
          expression: coalesce([b.lastOpenedAt, b.addedAt]),
          mode: OrderingMode.desc,
        ),
      ]);
    return q.watch();
  }

  Future<Book?> book(int id) =>
      (db.select(db.books)..where((b) => b.id.equals(id))).getSingleOrNull();

  Future<BookText> loadText(Book b) async =>
      BookText.decode(await File(b.contentPath).readAsString());

  /// Opens the system file picker (no storage permission needed) and returns
  /// the picked file, or null if the user cancelled.
  ///
  /// Least privilege: read-only, one-time access to the one file picked;
  /// Audo never keeps a lasting permission to the user's files.
  Future<PlatformFile?> pickPdf() async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['pdf'],
      androidOptions: const FilePickerAndroidOptions(
        safOptions: AndroidSAFOptions(
          grant: AndroidSAFGrant.transient,
          accessMode: AndroidSAFAccessMode.readOnly,
          persistGrant: false,
        ),
      ),
    );
    return files.isEmpty ? null : files.first;
  }

  /// Largest PDF accepted (big enough for any real book, small enough not to
  /// fill the phone or exhaust memory with a hostile file).
  static const maxPdfBytes = 400 * 1024 * 1024;

  /// Moves [file] into private storage, extracts and cleans its text, and
  /// adds it to the library. Throws [ImportException] with a friendly message.
  Future<Book> importPdf(
    PlatformFile file, {
    void Function(String stage, double? fraction)? onProgress,
  }) async {
    final id = _randomId();
    final pdfPath = p.join(_booksDir.path, '$id.pdf');
    final contentPath = p.join(_booksDir.path, '$id.json');
    try {
      final size = await file.length();
      if (size != null && size > maxPdfBytes) {
        throw ImportException('This file is too large (over 400 MB).');
      }
      onProgress?.call('Copying book…', null);
      await _takeFile(file, pdfPath);
      if (await File(pdfPath).length() > maxPdfBytes) {
        throw ImportException('This file is too large (over 400 MB).');
      }

      final hash = await _sha256(pdfPath);
      final existing = await (db.select(db.books)..where((b) => b.fileHash.equals(hash)))
          .getSingleOrNull();
      if (existing != null) {
        throw ImportException('This book is already in your library as "${existing.title}".');
      }

      onProgress?.call('Reading pages…', 0);
      final r = await PdfImporter.read(
        pdfPath,
        onProgress: (d, t) => onProgress?.call('Reading page $d of $t…', d / t),
      );
      onProgress?.call('Saving…', null);
      await File(contentPath).writeAsString(r.text.encode(), flush: true);

      final first = r.text.chapters.isNotEmpty && r.text.chapters.first.sentence == 0
          ? r.text.chapters.first.title
          : null;
      final rowId = await db.into(db.books).insert(
        BooksCompanion.insert(
          title: PdfImporter.titleFromFileName(file.name),
          pdfPath: pdfPath,
          contentPath: contentPath,
          pageCount: Value(r.pageCount),
          sentenceCount: Value(r.text.length),
          chapterCount: Value(r.text.chapters.length),
          chapterTitle: Value(first),
          secondsLeft: Value(r.text.remainingAt(0).inSeconds),
          language: Value(r.language),
          fileHash: Value(hash),
          cleanerVersion: const Value(cleanerVersion),
          addedAt: DateTime.now(),
        ),
      );
      return (await book(rowId))!;
    } catch (e) {
      await PdfImporter.deleteQuietly(pdfPath);
      await PdfImporter.deleteQuietly(contentPath);
      await PdfImporter.deleteQuietly('$pdfPath.raw.txt');
      if (e is ImportException) rethrow;
      throw ImportException('Something went wrong while reading this PDF.');
    } finally {
      // The picker keeps its own copy in the app cache: never leave it behind.
      try {
        await FilePicker.clearTemporaryFiles();
      } catch (_) {}
    }
  }

  /// Moves the picker's cached copy into the library (no second copy), or
  /// streams it if there is no local file.
  Future<void> _takeFile(PlatformFile file, String dest) async {
    final src = file.path;
    if (src != null) {
      try {
        await File(src).rename(dest);
        return;
      } catch (_) {
        // Different file system: fall back to copying.
      }
    }
    final sink = File(dest).openWrite();
    try {
      await sink.addStream(file.readAsByteStream());
    } finally {
      await sink.close();
    }
  }

  static Future<String> _sha256(String path) async {
    final digest = await sha256.bind(File(path).openRead()).first;
    return digest.toString();
  }

  /// Fills in fingerprints for books added before duplicate detection.
  Future<void> _backfillHashes() async {
    final rows = await (db.select(db.books)..where((b) => b.fileHash.isNull())).get();
    for (final b in rows) {
      try {
        final h = await _sha256(b.pdfPath);
        await (db.update(db.books)..where((x) => x.id.equals(b.id)))
            .write(BooksCompanion(fileHash: Value(h)));
      } catch (_) {}
    }
  }

  Future<void> savePosition(Book b, BookText text, int sentence) async {
    final c = text.chapterOf(sentence);
    await (db.update(db.books)..where((x) => x.id.equals(b.id))).write(
      BooksCompanion(
        position: Value(sentence),
        progress: Value(text.progressAt(sentence)),
        chapterTitle: Value(c >= 0 ? text.chapters[c].title : null),
        secondsLeft: Value(text.remainingAt(sentence).inSeconds),
        lastOpenedAt: Value(DateTime.now()),
      ),
    );
  }

  Future<void> rename(Book b, String title) async {
    final t = title.trim();
    if (t.isEmpty) return;
    await (db.update(db.books)..where((x) => x.id.equals(b.id)))
        .write(BooksCompanion(title: Value(t)));
  }

  Future<void> delete(Book b) async {
    await deleteBookmarksFor(b.id);
    await (db.delete(db.books)..where((x) => x.id.equals(b.id))).go();
    await PdfImporter.deleteQuietly(b.pdfPath);
    await PdfImporter.deleteQuietly('${b.pdfPath}.raw.txt');
    await PdfImporter.deleteQuietly(b.contentPath);
  }

  // ----------------------------------------------------------- bookmarks --

  Future<List<Bookmark>> bookmarksFor(int bookId) async {
    final q = db.select(db.bookmarks)
      ..where((b) => b.bookId.equals(bookId))
      ..orderBy([(b) => OrderingTerm.asc(b.sentence)]);
    return q.get();
  }

  Stream<List<Bookmark>> watchBookmarks(int bookId) {
    final q = db.select(db.bookmarks)
      ..where((b) => b.bookId.equals(bookId))
      ..orderBy([(b) => OrderingTerm.asc(b.sentence)]);
    return q.watch();
  }

  Future<Bookmark> addBookmark(int bookId, int sentence, String label) async {
    final id = await db.into(db.bookmarks).insert(
      BookmarksCompanion.insert(
        bookId: bookId,
        sentence: sentence,
        label: Value(label),
        createdAt: DateTime.now(),
      ),
    );
    return (await (db.select(db.bookmarks)..where((b) => b.id.equals(id))).getSingle());
  }

  Future<void> deleteBookmark(int id) async {
    await (db.delete(db.bookmarks)..where((b) => b.id.equals(id))).go();
  }

  Future<void> deleteBookmarksFor(int bookId) async {
    await (db.delete(db.bookmarks)..where((b) => b.bookId.equals(bookId))).go();
  }

  // --------------------------------------------------------------- stats --

  Future<int> bookCount() async =>
      (await db.select(db.books).get()).length;

  Future<int> completedBookCount() async =>
      (await (db.select(db.books)..where((b) =>
        b.sentenceCount.isBiggerThanValue(0) &
        b.position.isBiggerOrEqual(b.sentenceCount)
      )).get()).length;

  Future<Duration> totalListeningTime() async {
    final books = await db.select(db.books).get();
    var totalSeconds = 0;
    for (final b in books) {
      if (b.sentenceCount == 0) continue;
      final totalSecs = b.secondsLeft / (1 - b.progress).clamp(0.001, 1);
      totalSeconds += (totalSecs * b.progress).round();
    }
    return Duration(seconds: totalSeconds);
  }

  // ------------------------------------------------------------- settings --

  Future<String?> getSetting(String key) async => (await (db.select(db.settings)
            ..where((s) => s.key.equals(key)))
          .getSingleOrNull())
      ?.value;

  Future<void> setSetting(String key, String? value) async {
    if (value == null) {
      await (db.delete(db.settings)..where((s) => s.key.equals(key))).go();
    } else {
      await db.into(db.settings).insertOnConflictUpdate(
        SettingsCompanion.insert(key: key, value: value),
      );
    }
  }

  static String _randomId() {
    final r = Random.secure();
    return List.generate(16, (_) => r.nextInt(16).toRadixString(16)).join();
  }
}
