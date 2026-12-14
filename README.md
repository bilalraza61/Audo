# Audo

**Turn PDF books into audiobooks on your Android phone.**

Audo reads your PDF books aloud with your phone's built-in voices. It skips page
numbers and headers, remembers where you stopped, and keeps reading with the screen
off. Everything happens on the phone. Audo can't use the internet, and your books
never leave your device.

[**⬇ Download the latest APK**](https://github.com/bilalraza61/Audo/releases/latest)

<p>
  <img src="docs/screenshots/library.png" width="200" alt="Library: books with chapter, progress and time left">
  <img src="docs/screenshots/player.png" width="200" alt="Player: the sentence being read is highlighted">
  <img src="docs/screenshots/chapters.png" width="200" alt="Chapter list">
  <img src="docs/screenshots/settings.png" width="200" alt="Settings: voices and privacy">
</p>

## Features

- **Any PDF with real text:** add a book from your phone's files. Scanned PDFs
  (photos of pages) aren't supported yet.
- **Clean reading:** page numbers, repeated page headers and footers are skipped,
  and words split across lines are joined again.
- **Remembers your place** in every book, with progress and time left.
- **Background playback:** keeps reading with the screen off. Pause and skip from
  the lock screen or the notification.
- **Read-along:** the current sentence is highlighted; tap any sentence to jump to it.
- **Chapters, speed and sleep timer:** jump between chapters, set the speed
  from 0.5× to 3×, and stop after a set time or at the end of a chapter.
- **English and Urdu voices**, chosen per language in Settings.

## Privacy and security

- No internet permission, no account, no ads, no tracking.
- No storage permission: books are opened through the system file picker with
  one-time, read-only access.
- The library is stored in an AES-256 encrypted database, and nothing is included
  in phone backups.
- "Online" voices are the one exception: they're clearly labelled, and they send the
  text being read to Google to speak it. Offline voices never do.

The full list of protections is in [app/README.md](app/README.md#security-and-privacy).
To report a security problem, see [SECURITY.md](SECURITY.md).

## Install

1. Download `Audo-…-arm64-v8a.apk` from the
   [latest release](https://github.com/bilalraza61/Audo/releases/latest). On older or
   very cheap phones where it won't install, use the `armeabi-v7a` one.
2. Open it on your phone. Android asks you to allow installs from your browser or
   file manager the first time.

Needs Android 7.0 or newer.

## Build it yourself

Needs [Flutter](https://docs.flutter.dev/get-started/install) (stable) and the Android SDK.

```
cd app
flutter pub get
flutter run                            # phone with USB debugging, or an emulator
flutter build apk --split-per-abi      # release APKs
```

Tests for the text cleaning:

```
cd app/packages/listenly_text
dart test
```

How the code is organised, and how it works, is described in [app/README.md](app/README.md).

## Status

Version 1.0. Not yet tested with Urdu books or on many phones. Known limits are listed
in [app/README.md](app/README.md#known-limits-v1).
