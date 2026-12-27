import 'dart:io';
import 'dart:math';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart';

part 'database.g.dart';

/// One book in the library. Its cleaned text lives in a JSON file
/// ([contentPath]); the original PDF copy in [pdfPath] (both in private app
/// storage).
class Books extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get title => text()();
  TextColumn get pdfPath => text()();
  TextColumn get contentPath => text()();
  IntColumn get pageCount => integer().withDefault(const Constant(0))();
  IntColumn get sentenceCount => integer().withDefault(const Constant(0))();
  IntColumn get chapterCount => integer().withDefault(const Constant(0))();

  /// Current position: index of the sentence to read next.
  IntColumn get position => integer().withDefault(const Constant(0))();

  /// 0..1, kept in the row so the library list doesn't load every book.
  RealColumn get progress => real().withDefault(const Constant(0))();
  TextColumn get chapterTitle => text().nullable()();

  /// Rough time left at 1x, in seconds.
  IntColumn get secondsLeft => integer().withDefault(const Constant(0))();

  /// "en", "ur", ... guessed from the text; used to pick a voice.
  TextColumn get language => text().withDefault(const Constant('en'))();

  /// SHA-256 of the PDF, to notice the same book being added twice.
  TextColumn get fileHash => text().nullable()();

  /// Version of the text cleaner that produced [contentPath].
  IntColumn get cleanerVersion => integer().withDefault(const Constant(1))();
  DateTimeColumn get addedAt => dateTime()();
  DateTimeColumn get lastOpenedAt => dateTime().nullable()();
}

/// Simple key/value settings (speed, voice, read-along on/off...).
class Settings extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column> get primaryKey => {key};
}

/// A saved position in a book the user can jump back to.
class Bookmarks extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get bookId => integer().references(Books, #id)();
  IntColumn get sentence => integer()();
  TextColumn get label => text().withDefault(const Constant(''))();
  DateTimeColumn get createdAt => dateTime()();
}

@DriftDatabase(tables: [Books, Settings, Bookmarks])
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.e);

  @override
  int get schemaVersion => 3;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onUpgrade: (m, from, to) async {
      if (from < 2) await m.addColumn(books, books.fileHash);
      if (from < 3) await m.createTable(bookmarks);
    },
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
      // Overwrite deleted data instead of leaving it in free pages.
      await customStatement('PRAGMA secure_delete = ON');
    },
  );

  /// Opens the encrypted library database (AES-256, SQLite3MultipleCiphers).
  ///
  /// An unencrypted database left by an older version is encrypted in
  /// place on first open, keeping the library and positions.
  static Future<AppDatabase> open({
    FlutterSecureStorage storage = const FlutterSecureStorage(),
  }) async {
    final key = await _loadOrCreateKey(storage);
    // Application support = private app storage, invisible to other apps.
    final dir = await getApplicationSupportDirectory();
    final file = File(p.join(dir.path, 'listenly.db'));
    return AppDatabase(
      NativeDatabase.createInBackground(
        file,
        setup: (raw) => applyKey(raw, key, file),
      ),
    );
  }
}

const _keyName = 'listenly.db.key.v1';
final _hexKey = RegExp(r'^[0-9a-f]{64}$');

/// Returns the 256-bit database key, creating it on first launch. It is
/// random per install and kept in Android Keystore-backed secure storage;
/// it never leaves the device and is never logged.
Future<String> _loadOrCreateKey(FlutterSecureStorage storage) async {
  final existing = await storage.read(key: _keyName);
  if (existing != null && _hexKey.hasMatch(existing)) return existing;

  final rnd = Random.secure();
  final hex = List<int>.generate(32, (_) => rnd.nextInt(256))
      .map((b) => b.toRadixString(16).padLeft(2, '0'))
      .join();
  await storage.write(key: _keyName, value: hex);
  return hex;
}

/// True if [file] is a plain (unencrypted) SQLite database.
bool _isPlainSqlite(File file) {
  if (!file.existsSync() || file.lengthSync() < 16) return false;
  final raf = file.openSync();
  try {
    return String.fromCharCodes(raf.readSync(15)) == 'SQLite format 3';
  } finally {
    raf.closeSync();
  }
}

/// Applies the key (encrypting an old plain database first) and checks the
/// database really is encrypted. Throws instead of running unencrypted.
void applyKey(Database raw, String hexKey, File file) {
  if (!_hexKey.hasMatch(hexKey)) {
    throw StateError('invalid database key format');
  }
  if (raw.select('PRAGMA cipher;').isEmpty) {
    throw StateError(
      'sqlite3 was built without encryption support '
      '(check hooks.user_defines in pubspec.yaml)',
    );
  }
  // hexKey is validated hex above, so interpolation is safe here.
  if (_isPlainSqlite(file)) {
    // Database from before encryption: encrypt it in place.
    raw.execute("PRAGMA hexrekey = '$hexKey';");
  } else {
    raw.execute("PRAGMA hexkey = '$hexKey';");
  }
  // Fails with "file is not a database" if the key is wrong.
  raw.select('SELECT count(*) FROM sqlite_master;');
  if (_isPlainSqlite(file)) {
    throw StateError('database is still unencrypted');
  }
}
