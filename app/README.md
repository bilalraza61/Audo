# Listenly

Turn any PDF book into an audiobook. Developer notes; the overview is in [../README.md](../README.md).

## Run it

```
cd app
flutter run            # phone connected with USB debugging, or an emulator
flutter build apk      # release APK (debug-signed unless android/key.properties exists)
```

## Where things are

| Path | What |
|---|---|
| `packages/listenly_text/` | Pure-Dart text cleaning (page numbers, headers/footers, hyphenation, line joining, sentences, chapters) and the `BookText` model. **All the tests live here.** |
| `lib/services/pdf_importer.dart` | Reads PDF text with PDFium (pdfrx), detects scanned/password PDFs, reads the outline for chapters. |
| `lib/data/` | drift database (books, positions, settings) and `Library` (import, save position, delete). |
| `lib/audio/reader_handler.dart` | Playback engine: phone TTS, sentence by sentence, background service, lock-screen controls, speed, sleep timer. |
| `lib/features/` | Library, player (read-along, chapters, speed, sleep) and settings (voices) screens. |

## Tests

```
cd packages/listenly_text
dart test
```

`flutter test` in the app folder does not work on this PC: pdfium's native build hook
needs Visual Studio C++ for the Windows host. The Android build is not affected.

After changing `lib/data/database.dart`: `dart run build_runner build`.

## How it works

1. The PDF is copied into private app storage (picked with the system file picker, so
   no storage permission).
2. Each page's text is extracted, cleaned, and split into sentences; the result is
   cached as JSON next to the PDF copy.
3. The player speaks one sentence at a time. Position = sentence index, saved every
   few sentences and on pause.
4. Lock screen / notification buttons: ⏮ previous paragraph · ⏪ previous sentence ·
   ⏯ · ⏩ next sentence · ⏭ next paragraph.

## Security and privacy

| Risk | What Listenly does |
|---|---|
| Books leaving the phone | No `INTERNET` permission. It is explicitly *removed* in the manifest, so a future library can't add it. No account, ads or analytics. |
| Access to the user's files | No storage permissions. Files come through the system picker with one-time, read-only access (no lasting grant). |
| Leftover copies | The picker's cached copy is *moved* into private storage, and the picker cache is cleared after every import. |
| Backups / phone transfer | `allowBackup=false` plus `data_extraction_rules.xml`: nothing goes to cloud backup or device-to-device transfer. |
| Reading the library from a copied phone image | The library database (titles, positions, settings) is encrypted with AES-256 (SQLite3MultipleCiphers, as in Nestly). The random per-install key is kept in Android Keystore-backed secure storage. A database left unencrypted by an older version is encrypted in place on first start. The app refuses to run with an unencrypted database. |
| Deleted books recoverable | SQLite `secure_delete` overwrites deleted rows; book files are deleted on removal. |
| Hostile PDFs | Must start with `%PDF-`; max 400 MB, 6,000 pages, 60k characters a page and 30M in total. PDFium is a recent Chromium build, downloaded with an integrity check. |
| Slow-down attacks on the text cleaner | All steps are linear-time; `test/hostile_input_test.dart` feeds megabytes of junk and requires each case to finish in under 5 s. |
| Lock-screen snooping | Settings → "Hide book title on lock screen". |
| Online voices | Google "network" voices send the spoken text to Google. They are labelled "online: text is sent to Google" and explained in Settings. |
| Logs | Release builds strip Android verbose/debug/info logs (R8). The app itself logs no book text. Raw-text dumps exist only in debug builds. |
| Other apps | Only the media service and the media-button receiver are exported, which Android requires for lock-screen and headset controls. The unused web-view activity from a dependency is removed. `taskAffinity=""` prevents task hijacking. |
| Release build | R8 shrinking and obfuscation; not debuggable (`run-as` is refused). |

Not encrypted: the book files themselves (the PDF copy and its extracted text in `files/books/`). They sit in private app storage that other apps can't read, and they are copies of files the user already keeps unencrypted.

## Known limits (v1)

- Scanned PDFs are rejected with a message (OCR is planned for a later version).
- Pausing and resuming restarts the current sentence (TTS can't resume mid-sentence).
- Headset buttons may not reach Listenly: Android sends them to the app producing the sound, which is the phone's TTS engine. The notification and lock-screen buttons work.
- Urdu books are untested (needs a real Urdu PDF).
