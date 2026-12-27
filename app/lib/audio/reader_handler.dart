import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:listenly_text/listenly_text.dart';

import '../data/library.dart';

/// What the sleep timer is set to.
sealed class SleepTimer {
  const SleepTimer();
}

class SleepOff extends SleepTimer {
  const SleepOff();
}

class SleepAt extends SleepTimer {
  const SleepAt(this.time);
  final DateTime time;
}

class SleepEndOfChapter extends SleepTimer {
  const SleepEndOfChapter();
}

/// Reads a book aloud, one sentence at a time, with the phone's TTS engine.
///
/// Runs inside audio_service, so it keeps going with the screen off or in
/// another app, and shows controls in the notification and on the lock screen:
///   ⏮ paragraph · ⏪ sentence · ⏯ · ⏩ sentence · ⏭ paragraph
class ReaderHandler extends BaseAudioHandler with SeekHandler {
  ReaderHandler(this.library) {
    _tts.setCompletionHandler(_onSentenceDone);
    _tts.setErrorHandler((_) => _onSentenceDone(error: true));
    _initTts();
  }

  final Library library;
  final FlutterTts _tts = FlutterTts();

  Book? _book;
  BookText? _text;

  /// The sentence being read (or to read next when paused).
  final index = ValueNotifier<int>(0);
  final speed = ValueNotifier<double>(1.0);
  final sleep = ValueNotifier<SleepTimer>(const SleepOff());

  /// Privacy: show "Audo" instead of the book and chapter title on the
  /// lock screen and in the notification.
  final hideTitle = ValueNotifier<bool>(false);

  Book? get book => _book;
  BookText? get text => _text;
  bool get isPlaying => playbackState.value.playing;

  bool _playing = false;

  /// True while a sentence we asked for is being spoken. A completion only
  /// moves us forward when this is set; stop() clears it.
  bool _awaitingDone = false;
  Timer? _sleepTimer;

  /// When playback was last paused, to step back a little after long breaks.
  DateTime? _pausedAt;
  int _errorsInARow = 0;

  AudioSession? _session;

  /// True if a call/other app paused us and we should resume afterwards.
  bool _resumeAfterInterruption = false;

  /// Phone calls and other apps pause the book; unplugging headphones pauses
  /// it (instead of suddenly reading out loud).
  Future<void> _initSession() async {
    final session = await AudioSession.instance;
    await session.configure(const AudioSessionConfiguration.speech());
    _session = session;
    session.becomingNoisyEventStream.listen((_) => pause());
    session.interruptionEventStream.listen((e) {
      if (e.begin) {
        if (_playing && e.type != AudioInterruptionType.duck) {
          _resumeAfterInterruption = e.type == AudioInterruptionType.pause;
          pause();
        }
      } else {
        if (_resumeAfterInterruption && e.type == AudioInterruptionType.pause) {
          play();
        }
        _resumeAfterInterruption = false;
      }
    });
  }

  Future<void> _initTts() async {
    unawaited(_initSession());
    // Completion arrives via the handler; speak() returns right away. (With
    // awaitSpeakCompletion an engine error would leave the call hanging.)
    await _tts.awaitSpeakCompletion(false);
    hideTitle.value = await library.getSetting('hideTitle') == 'true';
    final s = double.tryParse(await library.getSetting('speed') ?? '');
    if (s != null) speed.value = s.clamp(0.5, 3.0);
    await _tts.setSpeechRate(_ttsRate(speed.value));
  }

  /// flutter_tts on Android multiplies by 2, so 0.5 = normal speed.
  static double _ttsRate(double s) => s / 2;

  // ------------------------------------------------------------ loading --

  /// Loads [book] (keeps playing state off). Starts at its saved position.
  Future<void> openBook(Book book) async {
    if (_book?.id == book.id && _text != null) return;
    await pause();
    final text = await library.loadText(book);
    _book = book;
    _text = text;
    index.value = book.position.clamp(0, text.length - 1);
    _pausedAt = book.lastOpenedAt;
    await _applyVoice(book);
    _publishMediaItem();
    _broadcast();
  }

  /// Unloads the current book if it is [bookId] (e.g. it was deleted).
  Future<void> closeBook(int bookId) async {
    if (_book?.id != bookId) return;
    await stop();
    _book = null;
    _text = null;
    mediaItem.add(null);
  }

  Future<void> _applyVoice(Book book) async {
    final voiceJson = await library.getSetting('voice.${book.language}');
    try {
      if (voiceJson != null) {
        final parts = voiceJson.split('\u0001');
        await _tts.setVoice({'name': parts[0], 'locale': parts[1]});
      } else if (book.language == 'ur') {
        await _tts.setLanguage('ur-PK');
      } else {
        await _tts.setLanguage('en-US');
      }
    } catch (_) {
      // Keep the engine's default voice.
    }
  }

  /// Saves the chosen voice for books in [language] and applies it.
  Future<void> setVoice(String language, Map<String, String>? voice) async {
    await library.setSetting(
      'voice.$language',
      voice == null ? null : '${voice['name']}\u0001${voice['locale']}',
    );
    // Always apply to the TTS engine so previews use the right voice.
    if (voice != null) {
      try {
        await _tts.setVoice(voice);
      } catch (_) {}
    } else {
      try {
        await _tts.setLanguage(language == 'ur' ? 'ur-PK' : 'en-US');
      } catch (_) {}
    }
  }

  Future<void> setHideTitle(bool hide) async {
    hideTitle.value = hide;
    await library.setSetting('hideTitle', '$hide');
    _publishMediaItem();
  }

  Future<List<Map<String, String>>> voices() async {
    final raw = await _tts.getVoices as List? ?? const [];
    return [
      for (final v in raw)
        if (v is Map)
          {
            'name': '${v['name']}',
            'locale': '${v['locale']}',
          },
    ];
  }

  /// Speaks a short sample with the current voice (settings screen).
  Future<void> preview(String sample) async {
    await pause();
    _awaitingDone = false;
    await _tts.speak(sample);
  }

  // ----------------------------------------------------------- playback --

  @override
  Future<void> play() async {
    final text = _text;
    if (text == null || text.isEmpty) return;
    if (index.value >= text.length) index.value = 0; // finished: restart
    // After a break of 5+ minutes, repeat one sentence to get back into it.
    final pausedAt = _pausedAt;
    if (pausedAt != null &&
        DateTime.now().difference(pausedAt) > const Duration(minutes: 5) &&
        index.value > 0) {
      index.value--;
    }
    _pausedAt = null;
    _playing = true;
    _resumeAfterInterruption = false;
    _errorsInARow = 0;
    await _session?.setActive(true);
    _broadcast();
    await _speakCurrent();
  }

  @override
  Future<void> pause() async {
    if (!_playing && !_awaitingDone) return;
    _playing = false;
    _awaitingDone = false;
    _pausedAt = DateTime.now();
    await _tts.stop();
    _broadcast();
    await _save();
  }

  /// The app was swiped away from recent apps: if nothing is playing, remove
  /// the notification too.
  @override
  Future<void> onTaskRemoved() async {
    if (!_playing) await stop();
  }

  /// Keeps the loaded book's details (e.g. its title) up to date.
  void updateBook(Book b) {
    if (_book?.id != b.id) return;
    _book = b;
    _publishMediaItem();
  }

  @override
  Future<void> stop() async {
    await pause();
    _cancelSleep();
    await _session?.setActive(false);
    playbackState.add(playbackState.value.copyWith(
      processingState: AudioProcessingState.idle,
      playing: false,
    ));
    await super.stop();
  }

  Future<void> togglePlay() => _playing ? pause() : play();

  Future<void> _speakCurrent() async {
    final text = _text;
    if (text == null || !_playing) return;
    if (index.value >= text.length) {
      _finished();
      return;
    }
    _awaitingDone = true;
    await _tts.speak(text.sentences[index.value]);
  }

  void _onSentenceDone({bool error = false}) {
    if (!_awaitingDone || !_playing) return;
    _awaitingDone = false;
    final text = _text;
    if (text == null) return;

    if (error) {
      // Skip a sentence the engine can't say, but don't spin forever if the
      // engine itself is broken.
      if (++_errorsInARow >= 5) {
        _playing = false;
        _broadcast(error: 'The voice engine stopped working. Try another voice in Settings.');
        return;
      }
    } else {
      _errorsInARow = 0;
    }

    final next = index.value + 1;
    if (sleep.value is SleepEndOfChapter && text.chapterOf(next) != text.chapterOf(index.value)) {
      index.value = next;
      sleep.value = const SleepOff();
      unawaited(pause());
      return;
    }
    index.value = next;
    _publishPosition();
    if (next % 5 == 0) unawaited(_save());
    unawaited(_speakCurrent());
  }

  void _finished() {
    _playing = false;
    _awaitingDone = false;
    index.value = _text!.length;
    _broadcast(completed: true);
    unawaited(_save());
  }

  Future<void> _restartSentence() async {
    _awaitingDone = false;
    await _tts.stop();
    await _speakCurrent();
  }

  /// Moves to sentence [i] (keeps playing if playing).
  Future<void> jumpTo(int i) async {
    final text = _text;
    if (text == null) return;
    index.value = i.clamp(0, text.length - 1);
    _broadcast();
    if (_playing) {
      await _restartSentence();
    } else {
      await _save();
    }
  }

  Future<void> nextSentence() => jumpTo(index.value + 1);
  Future<void> previousSentence() => jumpTo(index.value - 1);

  Future<void> nextParagraph() async {
    final n = _text?.nextParagraph(index.value);
    if (n != null) await jumpTo(n);
  }

  Future<void> previousParagraph() async {
    if (_text != null) await jumpTo(_text!.previousParagraph(index.value));
  }

  Future<void> nextChapter() async {
    final n = _text?.nextChapter(index.value);
    if (n != null) await jumpTo(n);
  }

  Future<void> previousChapter() async {
    if (_text != null) await jumpTo(_text!.previousChapter(index.value));
  }

  Future<void> _setSpeedInternal(double s) async {
    speed.value = (s * 20).round() / 20; // steps of 0.05
    await _tts.setSpeechRate(_ttsRate(speed.value));
    await library.setSetting('speed', speed.value.toString());
    _broadcast();
    if (_playing) await _restartSentence();
  }

  // Lock screen / notification / headset buttons.
  @override
  Future<void> skipToNext() => nextParagraph();
  @override
  Future<void> skipToPrevious() => previousParagraph();
  @override
  Future<void> fastForward() => nextSentence();
  @override
  Future<void> rewind() => previousSentence();
  @override
  Future<void> setSpeed(double speed) => _setSpeedInternal(speed.clamp(0.5, 3.0));

  @override
  Future<void> seek(Duration position) async {
    // The lock-screen bar is in "estimated time at 1x"; map back to a sentence.
    final text = _text;
    if (text == null) return;
    final total = text.remainingAt(0).inMilliseconds;
    if (total <= 0) return;
    final target = position.inMilliseconds / total;
    var lo = 0, hi = text.length - 1;
    while (lo < hi) {
      final mid = (lo + hi) >> 1;
      if (text.progressAt(mid) < target) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    await jumpTo(lo);
  }

  // -------------------------------------------------------- sleep timer --

  void setSleepTimer(SleepTimer t) {
    _cancelSleep();
    sleep.value = t;
    if (t is SleepAt) {
      final d = t.time.difference(DateTime.now());
      _sleepTimer = Timer(d.isNegative ? Duration.zero : d, () {
        sleep.value = const SleepOff();
        unawaited(pause());
      });
    }
  }

  void _cancelSleep() {
    _sleepTimer?.cancel();
    _sleepTimer = null;
    sleep.value = const SleepOff();
  }

  // ---------------------------------------------------------- reporting --

  Future<void> _save() async {
    final b = _book, t = _text;
    if (b == null || t == null) return;
    try {
      await library.savePosition(b, t, index.value);
    } catch (_) {}
  }

  void _publishMediaItem() {
    final b = _book, t = _text;
    if (b == null || t == null) return;
    final c = t.chapterOf(index.value);
    final hide = hideTitle.value;
    mediaItem.add(MediaItem(
      id: 'book-${b.id}',
      title: hide ? 'Audiobook' : b.title,
      album: hide ? null : (c >= 0 ? t.chapters[c].title : null),
      artist: 'Audo',
      duration: t.remainingAt(0),
    ));
  }

  int _lastChapter = -2;

  void _publishPosition() {
    final t = _text;
    if (t == null) return;
    final c = t.chapterOf(index.value);
    if (c != _lastChapter) {
      _lastChapter = c;
      _publishMediaItem();
    }
    _broadcast();
  }

  Duration _position() {
    final t = _text;
    if (t == null) return Duration.zero;
    return t.remainingAt(0) - t.remainingAt(index.value);
  }

  void _broadcast({bool completed = false, String? error}) {
    final playing = _playing;
    playbackState.add(PlaybackState(
      controls: [
        MediaControl.skipToPrevious,
        MediaControl.rewind,
        if (playing) MediaControl.pause else MediaControl.play,
        MediaControl.fastForward,
        MediaControl.skipToNext,
      ],
      systemActions: const {
        MediaAction.seek,
        MediaAction.playPause,
        MediaAction.skipToNext,
        MediaAction.skipToPrevious,
        MediaAction.fastForward,
        MediaAction.rewind,
        MediaAction.setSpeed,
      },
      androidCompactActionIndices: const [1, 2, 3],
      processingState: error != null
          ? AudioProcessingState.error
          : completed
          ? AudioProcessingState.completed
          : AudioProcessingState.ready,
      errorMessage: error,
      playing: playing,
      updatePosition: _position(),
      speed: playing ? speed.value : 0,
    ));
  }
}
