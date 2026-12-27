import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:listenly_text/listenly_text.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../app/book_cover.dart';
import '../app/format.dart';
import '../app/services.dart';
import '../audio/reader_handler.dart';
import '../data/library.dart';
import 'library_screen.dart' show BookCover;

/// Reading theme colors for the read-along view.
enum ReadingTheme {
  system('System'),
  sepia('Sepia'),
  dark('Dark'),
  cream('Cream');

  const ReadingTheme(this.label);
  final String label;
}

(Color bg, Color text, Color highlight, Color highlightText) _themeColors(
    ReadingTheme t, ColorScheme cs) {
  return switch (t) {
    ReadingTheme.system => (cs.surface, cs.onSurface, cs.primaryContainer, cs.onPrimaryContainer),
    ReadingTheme.sepia => (
      const Color(0xFFF4E8D1),
      const Color(0xFF5B4636),
      const Color(0xFFE6C9A0),
      const Color(0xFF3E2F22),
    ),
    ReadingTheme.dark => (
      const Color(0xFF1A1A2E),
      const Color(0xFFCCC9DC),
      const Color(0xFF2D2D52),
      const Color(0xFFE0DDEE),
    ),
    ReadingTheme.cream => (
      const Color(0xFFFFF8F0),
      const Color(0xFF4A4A4A),
      const Color(0xFFFFE8CC),
      const Color(0xFF3A3A3A),
    ),
  };
}

class PlayerScreen extends StatefulWidget {
  const PlayerScreen({super.key, required this.book});
  final Book book;

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen> {
  BookText? _text;
  String? _error;
  bool _readAlong = true;
  double _fontSize = 19;
  double _lineSpacing = 1.6;
  ReadingTheme _readingTheme = ReadingTheme.system;
  bool _showedCompletion = false;

  @override
  void initState() {
    super.initState();
    WakelockPlus.enable();
    _load();
    player.playbackState.listen(_checkCompletion);
  }

  @override
  void dispose() {
    WakelockPlus.disable();
    super.dispose();
  }

  void _checkCompletion(PlaybackState state) {
    if (state.processingState == AudioProcessingState.completed && !_showedCompletion) {
      _showedCompletion = true;
      if (mounted) _showCompletionDialog();
    }
  }

  Future<void> _load() async {
    try {
      await player.openBook(widget.book);
      final ra = await library.getSetting('readAlong');
      final fs = double.tryParse(await library.getSetting('fontSize') ?? '');
      final ls = double.tryParse(await library.getSetting('lineSpacing') ?? '');
      final rt = await library.getSetting('readingTheme');
      if (!mounted) return;
      setState(() {
        _text = player.text;
        _readAlong = ra != 'false';
        if (fs != null) _fontSize = fs.clamp(14, 32);
        if (ls != null) _lineSpacing = ls.clamp(1.2, 2.4);
        if (rt != null) {
          _readingTheme = ReadingTheme.values.where((t) => t.name == rt).firstOrNull ??
              ReadingTheme.system;
        }
      });
    } catch (e) {
      if (mounted) setState(() => _error = 'This book could not be opened.');
    }
  }

  void _toggleReadAlong() {
    setState(() => _readAlong = !_readAlong);
    library.setSetting('readAlong', '$_readAlong');
  }

  void _setReadingTheme(ReadingTheme t) {
    setState(() => _readingTheme = t);
    library.setSetting('readingTheme', t.name);
  }

  void _showReadingOptions(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      builder: (_) => _ReadingOptionsSheet(
        fontSize: _fontSize,
        lineSpacing: _lineSpacing,
        readingTheme: _readingTheme,
        onFontSize: (v) {
          setState(() => _fontSize = v);
          library.setSetting('fontSize', '$v');
        },
        onLineSpacing: (v) {
          setState(() => _lineSpacing = v);
          library.setSetting('lineSpacing', '$v');
        },
        onTheme: _setReadingTheme,
      ),
    );
  }

  void _showCompletionDialog() {
    final cs = Theme.of(context).colorScheme;
    showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        icon: Container(
          width: 72,
          height: 72,
          decoration: BoxDecoration(
            color: cs.primaryContainer,
            shape: BoxShape.circle,
          ),
          child: Icon(Icons.celebration_rounded, size: 36, color: cs.primary),
        ),
        title: const Text('Book finished!'),
        content: Text(
          'You\u2019ve listened to all of "${widget.book.title}". Great job!',
          textAlign: TextAlign.center,
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(c);
              player.jumpTo(0);
            },
            child: const Text('Listen again'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Done'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final text = _text;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.book.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          if (text != null)
            IconButton(
              tooltip: 'Search in book',
              icon: const Icon(Icons.search_rounded),
              onPressed: () => _showSearch(context, text),
            ),
          if (text != null)
            IconButton(
              tooltip: 'Bookmarks',
              icon: const Icon(Icons.bookmark_outline_rounded),
              onPressed: () => _showBookmarks(context, widget.book, text),
            ),
          if (text != null && text.chapters.isNotEmpty)
            IconButton(
              tooltip: 'Chapters',
              icon: const Icon(Icons.toc_rounded),
              onPressed: () => _showChapters(context, text),
            ),
          if (_readAlong)
            IconButton(
              tooltip: 'Reading options',
              icon: const Icon(Icons.tune_rounded),
              onPressed: () => _showReadingOptions(context),
            ),
          IconButton(
            tooltip: _readAlong ? 'Hide text' : 'Show text',
            icon: Icon(_readAlong ? Icons.subject_rounded : Icons.notes_rounded),
            isSelected: _readAlong,
            onPressed: _toggleReadAlong,
          ),
        ],
      ),
      body: _error != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.error_outline_rounded, size: 48,
                        color: Theme.of(context).colorScheme.error),
                    const SizedBox(height: 16),
                    Text(_error!, textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodyLarge),
                  ],
                ),
              ),
            )
          : text == null
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Expanded(
                  child: _readAlong
                      ? ReadAlongView(
                          text: text,
                          fontSize: _fontSize,
                          lineSpacing: _lineSpacing,
                          readingTheme: _readingTheme,
                          bookId: widget.book.id,
                        )
                      : _NowReading(book: widget.book, text: text),
                ),
                _Controls(text: text, bookId: widget.book.id),
              ],
            ),
    );
  }
}

// ------------------------------------------------------------- now reading --

class _NowReading extends StatelessWidget {
  const _NowReading({required this.book, required this.text});
  final Book book;
  final BookText text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final (c1, c2) = coverColors(book.title);
    return ValueListenableBuilder<int>(
      valueListenable: player.index,
      builder: (_, i, _) {
        final c = text.chapterOf(i);
        return Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                c1.withValues(alpha: 0.15),
                cs.surface,
              ],
            ),
          ),
          child: GestureDetector(
            onDoubleTap: player.togglePlay,
            behavior: HitTestBehavior.opaque,
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  BookCover(title: book.title, width: 150, height: 200),
                  const SizedBox(height: 28),
                  Text(book.title,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.titleLarge?.copyWith(
                        color: cs.onSurface,
                      )),
                  if (c >= 0) ...[
                    const SizedBox(height: 6),
                    Text(text.chapters[c].title,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: cs.onSurfaceVariant,
                        )),
                  ],
                  const SizedBox(height: 12),
                  Text('Double-tap to play / pause',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: cs.onSurfaceVariant.withValues(alpha: 0.5),
                      )),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

// -------------------------------------------------------------- read along --

class ReadAlongView extends StatefulWidget {
  const ReadAlongView({
    super.key,
    required this.text,
    this.fontSize = 19,
    this.lineSpacing = 1.6,
    this.readingTheme = ReadingTheme.system,
    required this.bookId,
  });
  final BookText text;
  final double fontSize;
  final double lineSpacing;
  final ReadingTheme readingTheme;
  final int bookId;

  @override
  State<ReadAlongView> createState() => _ReadAlongViewState();
}

class _ReadAlongViewState extends State<ReadAlongView> {
  final _currentKey = GlobalKey();
  final _scroll = ScrollController();
  final _recognizers = <TapGestureRecognizer>[];

  int _from = 0, _to = 0;
  int _shownParagraph = -1;
  DateTime _userScrolledAt = DateTime(2000);

  BookText get text => widget.text;

  @override
  void initState() {
    super.initState();
    player.index.addListener(_onIndex);
    _recenter(text.paragraphOf(player.index.value));
  }

  @override
  void dispose() {
    player.index.removeListener(_onIndex);
    _scroll.dispose();
    for (final r in _recognizers) {
      r.dispose();
    }
    super.dispose();
  }

  void _recenter(int p) {
    _from = (p - 2).clamp(0, text.paragraphStarts.length);
    _to = (p + 12).clamp(0, text.paragraphStarts.length);
    _shownParagraph = p;
    _scrollToCurrentSoon(animate: false);
  }

  void _onIndex() {
    final p = text.paragraphOf(player.index.value);
    final following = DateTime.now().difference(_userScrolledAt) > const Duration(seconds: 6);
    setState(() {
      if (p < _from || p >= _to - 2) _recenter(p);
    });
    if (p != _shownParagraph && following) {
      _shownParagraph = p;
      _scrollToCurrentSoon();
    }
  }

  void _scrollToCurrentSoon({bool animate = true}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final ctx = _currentKey.currentContext;
      if (ctx == null || !ctx.mounted) return;
      Scrollable.ensureVisible(
        ctx,
        alignment: 0.25,
        duration: animate ? const Duration(milliseconds: 350) : Duration.zero,
        curve: Curves.easeOut,
      );
    });
  }

  int _paragraphEnd(int p) =>
      p + 1 < text.paragraphStarts.length ? text.paragraphStarts[p + 1] : text.length;

  @override
  Widget build(BuildContext context) {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();

    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final (bgColor, textColor, hlBg, hlText) = _themeColors(widget.readingTheme, cs);
    final current = player.index.value;
    final currentP = text.paragraphOf(current);
    final base = theme.textTheme.bodyLarge!.copyWith(
      fontSize: widget.fontSize,
      height: widget.lineSpacing,
      color: textColor,
    );
    final isUrdu = (player.book?.language ?? 'en') == 'ur';
    final chapterStarts = {for (final c in text.chapters) c.sentence};

    final children = <Widget>[
      if (_from > 0)
        TextButton.icon(
          onPressed: () => setState(() => _from = (_from - 10).clamp(0, _from)),
          icon: const Icon(Icons.expand_less),
          label: const Text('Show earlier text'),
        ),
    ];
    for (var p = _from; p < _to; p++) {
      final start = text.paragraphStarts[p];
      final end = _paragraphEnd(p);
      final isHeading = chapterStarts.contains(start) && end - start == 1;
      final spans = <TextSpan>[];
      for (var s = start; s < end; s++) {
        final r = TapGestureRecognizer()..onTap = () => _tapSentence(s);
        _recognizers.add(r);
        final isCurrent = s == current;
        spans.add(TextSpan(
          text: '${text.sentences[s]} ',
          recognizer: r,
          style: isCurrent
              ? TextStyle(backgroundColor: hlBg, color: hlText)
              : TextStyle(color: textColor),
        ));
      }
      children.add(Padding(
        key: p == currentP ? _currentKey : null,
        padding: EdgeInsets.only(bottom: 16, top: isHeading ? 16 : 0),
        child: Text.rich(
          TextSpan(children: spans),
          style: isHeading
              ? theme.textTheme.titleLarge!.copyWith(color: textColor)
              : base,
          textDirection: isUrdu ? TextDirection.rtl : TextDirection.ltr,
          textAlign: isUrdu ? TextAlign.right : TextAlign.start,
        ),
      ));
    }
    if (_to < text.paragraphStarts.length) {
      children.add(TextButton.icon(
        onPressed: () => setState(
          () => _to = (_to + 10).clamp(0, text.paragraphStarts.length),
        ),
        icon: const Icon(Icons.expand_more),
        label: const Text('Show more text'),
      ));
    }

    return NotificationListener<UserScrollNotification>(
      onNotification: (_) {
        _userScrolledAt = DateTime.now();
        return false;
      },
      child: GestureDetector(
        onDoubleTap: player.togglePlay,
        child: Container(
          color: bgColor,
          child: Stack(
            children: [
              SingleChildScrollView(
                controller: _scroll,
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 48),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
              ),
              Positioned(
                right: 16,
                bottom: 8,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ActionChip(
                      avatar: const Icon(Icons.content_copy_rounded, size: 18),
                      label: const Text('Copy'),
                      onPressed: () {
                        final i = player.index.value.clamp(0, text.length - 1);
                        Clipboard.setData(ClipboardData(text: text.sentences[i]));
                        ScaffoldMessenger.of(context)
                          ..hideCurrentSnackBar()
                          ..showSnackBar(const SnackBar(
                            content: Text('Sentence copied'),
                            duration: Duration(seconds: 2),
                          ));
                      },
                    ),
                    const SizedBox(width: 8),
                    ActionChip(
                      avatar: const Icon(Icons.my_location, size: 18),
                      label: const Text('Current'),
                      onPressed: () {
                        _userScrolledAt = DateTime(2000);
                        setState(() => _recenter(text.paragraphOf(player.index.value)));
                        _scrollToCurrentSoon();
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _tapSentence(int s) {
    _userScrolledAt = DateTime(2000);
    player.jumpTo(s);
    if (!player.isPlaying) player.play();
  }
}

// --------------------------------------------------------------- controls --

class _Controls extends StatelessWidget {
  const _Controls({required this.text, required this.bookId});
  final BookText text;
  final int bookId;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Material(
      color: cs.surfaceContainer,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _ProgressBar(text: text),
              const SizedBox(height: 4),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  IconButton(
                    tooltip: 'Previous paragraph',
                    iconSize: 28,
                    icon: const Icon(Icons.skip_previous_rounded),
                    onPressed: player.previousParagraph,
                  ),
                  IconButton(
                    tooltip: 'Previous sentence',
                    iconSize: 28,
                    icon: const Icon(Icons.fast_rewind_rounded),
                    onPressed: player.previousSentence,
                  ),
                  StreamBuilder<PlaybackState>(
                    stream: player.playbackState,
                    builder: (context, s) {
                      final st = s.data;
                      final playing = st?.playing ?? false;
                      if (st?.processingState == AudioProcessingState.error &&
                          st?.errorMessage != null) {
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          ScaffoldMessenger.of(context)
                            ..hideCurrentSnackBar()
                            ..showSnackBar(SnackBar(content: Text(st!.errorMessage!)));
                        });
                      }
                      return Container(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          boxShadow: [
                            if (playing)
                              BoxShadow(
                                color: cs.primary.withValues(alpha: 0.3),
                                blurRadius: 16,
                                offset: const Offset(0, 4),
                              ),
                          ],
                        ),
                        child: IconButton.filled(
                          tooltip: playing ? 'Pause' : 'Play',
                          iconSize: 40,
                          padding: const EdgeInsets.all(16),
                          style: IconButton.styleFrom(
                            backgroundColor: cs.primary,
                            foregroundColor: cs.onPrimary,
                          ),
                          icon: AnimatedSwitcher(
                            duration: const Duration(milliseconds: 200),
                            child: Icon(
                              playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                              key: ValueKey(playing),
                            ),
                          ),
                          onPressed: player.togglePlay,
                        ),
                      );
                    },
                  ),
                  IconButton(
                    tooltip: 'Next sentence',
                    iconSize: 28,
                    icon: const Icon(Icons.fast_forward_rounded),
                    onPressed: player.nextSentence,
                  ),
                  IconButton(
                    tooltip: 'Next paragraph',
                    iconSize: 28,
                    icon: const Icon(Icons.skip_next_rounded),
                    onPressed: player.nextParagraph,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    ValueListenableBuilder<double>(
                      valueListenable: player.speed,
                      builder: (_, s, _) => ActionChip(
                        avatar: const Icon(Icons.speed_rounded, size: 18),
                        label: Text(formatSpeed(s)),
                        onPressed: () => _showSpeed(context),
                      ),
                    ),
                    const SizedBox(width: 8),
                    _SleepChip(text: text),
                    const SizedBox(width: 8),
                    ActionChip(
                      avatar: const Icon(Icons.bookmark_add_outlined, size: 18),
                      label: const Text('Bookmark'),
                      onPressed: () => _addBookmark(context),
                    ),
                    if (text.chapters.isNotEmpty) ...[
                      const SizedBox(width: 8),
                      ActionChip(
                        avatar: const Icon(Icons.skip_next_rounded, size: 18),
                        label: const Text('Next chapter'),
                        onPressed: player.nextChapter,
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _addBookmark(BuildContext context) async {
    final sentence = player.index.value;
    final preview = text.sentences[sentence.clamp(0, text.length - 1)];
    final truncated = preview.length > 60 ? '${preview.substring(0, 60)}\u2026' : preview;
    final c = TextEditingController(text: truncated);
    final label = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Add bookmark'),
        content: TextField(
          controller: c,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            border: OutlineInputBorder(),
            labelText: 'Label (optional)',
          ),
          maxLines: 2,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(d, c.text), child: const Text('Save')),
        ],
      ),
    );
    c.dispose();
    if (label == null) return;
    await library.addBookmark(bookId, sentence, label);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Bookmark saved'), duration: Duration(seconds: 2)),
      );
    }
  }
}

class _ProgressBar extends StatefulWidget {
  const _ProgressBar({required this.text});
  final BookText text;

  @override
  State<_ProgressBar> createState() => _ProgressBarState();
}

class _ProgressBarState extends State<_ProgressBar> {
  double? _dragging;

  @override
  Widget build(BuildContext context) {
    final text = widget.text;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return ValueListenableBuilder<int>(
      valueListenable: player.index,
      builder: (_, i, _) {
        final max = (text.length - 1).clamp(1, 1 << 30).toDouble();
        final value = _dragging ?? i.clamp(0, max).toDouble();
        final at = value.round();
        final c = text.chapterOf(at);
        return Column(
          children: [
            if (c >= 0)
              Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Text(text.chapters[c].title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: cs.onSurface,
                    )),
              ),
            SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 4,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
              ),
              child: Slider(
                value: value,
                max: max,
                onChanged: (v) => setState(() => _dragging = v),
                onChangeEnd: (v) {
                  setState(() => _dragging = null);
                  player.jumpTo(v.round());
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                children: [
                  Text(formatPercent(text.progressAt(at)),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: cs.onSurfaceVariant,
                      )),
                  const Spacer(),
                  ValueListenableBuilder<double>(
                    valueListenable: player.speed,
                    builder: (_, s, _) => Text(
                      '${formatDuration(text.remainingAt(at, speed: s))} left',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _SleepChip extends StatelessWidget {
  const _SleepChip({required this.text});
  final BookText text;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<SleepTimer>(
      valueListenable: player.sleep,
      builder: (context, t, _) => switch (t) {
        SleepAt(:final time) => StreamBuilder<void>(
          stream: Stream<void>.periodic(const Duration(seconds: 15)),
          builder: (context, _) => ActionChip(
            avatar: const Icon(Icons.bedtime_rounded, size: 18),
            label: Text(formatDuration(time.difference(DateTime.now()) + const Duration(seconds: 59))),
            onPressed: () => _showSleep(context, text),
          ),
        ),
        SleepEndOfChapter() => ActionChip(
          avatar: const Icon(Icons.bedtime_rounded, size: 18),
          label: const Text('End of chapter'),
          onPressed: () => _showSleep(context, text),
        ),
        SleepOff() => ActionChip(
          avatar: const Icon(Icons.bedtime_outlined, size: 18),
          label: const Text('Sleep'),
          onPressed: () => _showSleep(context, text),
        ),
      },
    );
  }
}

// ------------------------------------------------------------------ sheets --

void _showSpeed(BuildContext context) {
  showModalBottomSheet<void>(
    context: context,
    builder: (_) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: ValueListenableBuilder<double>(
          valueListenable: player.speed,
          builder: (context, s, _) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Speed ${formatSpeed(s)}', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 8),
              _SpeedSlider(initial: s),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final v in const [0.75, 1.0, 1.25, 1.5, 1.75, 2.0, 2.5])
                    ChoiceChip(
                      label: Text(formatSpeed(v)),
                      selected: (s - v).abs() < 0.01,
                      onSelected: (_) => player.setSpeed(v),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _SpeedSlider extends StatefulWidget {
  const _SpeedSlider({required this.initial});
  final double initial;
  @override
  State<_SpeedSlider> createState() => _SpeedSliderState();
}

class _SpeedSliderState extends State<_SpeedSlider> {
  double? _v;
  @override
  Widget build(BuildContext context) => Slider(
    value: _v ?? widget.initial,
    min: 0.5,
    max: 3.0,
    divisions: 50,
    label: formatSpeed(_v ?? widget.initial),
    onChanged: (v) => setState(() => _v = v),
    onChangeEnd: (v) {
      setState(() => _v = null);
      player.setSpeed(v);
    },
  );
}

void _showSleep(BuildContext context, BookText text) {
  void set(SleepTimer t) {
    player.setSleepTimer(t);
    Navigator.pop(context);
  }

  showModalBottomSheet<void>(
    context: context,
    builder: (_) => SafeArea(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
              child: Row(
                children: [
                  Icon(Icons.bedtime_rounded, color: Theme.of(context).colorScheme.primary),
                  const SizedBox(width: 12),
                  Text('Sleep timer', style: Theme.of(context).textTheme.titleLarge),
                ],
              ),
            ),
            for (final m in const [15, 30, 45, 60])
              ListTile(
                leading: const Icon(Icons.timer_outlined),
                title: Text('$m minutes'),
                onTap: () => set(SleepAt(DateTime.now().add(Duration(minutes: m)))),
              ),
            if (text.chapters.isNotEmpty)
              ListTile(
                leading: const Icon(Icons.bookmark_outline),
                title: const Text('End of this chapter'),
                onTap: () => set(const SleepEndOfChapter()),
              ),
            ListTile(
              leading: const Icon(Icons.timer_off_outlined),
              title: const Text('Off'),
              onTap: () => set(const SleepOff()),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    ),
  );
}

void _showChapters(BuildContext context, BookText text) {
  final current = text.chapterOf(player.index.value);
  final cs = Theme.of(context).colorScheme;
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (c) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.6,
      maxChildSize: 0.9,
      builder: (_, scroll) => Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
            child: Row(
              children: [
                Icon(Icons.toc_rounded, color: cs.primary),
                const SizedBox(width: 12),
                Text('Chapters', style: Theme.of(c).textTheme.titleLarge),
                const Spacer(),
                Text('${text.chapters.length} chapters',
                    style: Theme.of(c).textTheme.bodySmall),
              ],
            ),
          ),
          const Divider(),
          Expanded(
            child: ListView.builder(
              controller: scroll,
              itemCount: text.chapters.length,
              itemBuilder: (_, i) {
                final ch = text.chapters[i];
                final isCurrent = i == current;
                return ListTile(
                  selected: isCurrent,
                  leading: Container(
                    width: 32,
                    height: 32,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: isCurrent ? cs.primaryContainer : cs.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text('${i + 1}',
                        style: TextStyle(
                          fontWeight: isCurrent ? FontWeight.w700 : FontWeight.w500,
                          color: isCurrent ? cs.onPrimaryContainer : cs.onSurfaceVariant,
                        )),
                  ),
                  title: Text(ch.title, maxLines: 2, overflow: TextOverflow.ellipsis),
                  trailing: Text(formatPercent(text.progressAt(ch.sentence)),
                      style: Theme.of(c).textTheme.bodySmall),
                  onTap: () {
                    player.jumpTo(ch.sentence);
                    Navigator.pop(c);
                  },
                );
              },
            ),
          ),
        ],
      ),
    ),
  );
}

// -------------------------------------------------------- reading options --

class _ReadingOptionsSheet extends StatefulWidget {
  const _ReadingOptionsSheet({
    required this.fontSize,
    required this.lineSpacing,
    required this.readingTheme,
    required this.onFontSize,
    required this.onLineSpacing,
    required this.onTheme,
  });
  final double fontSize;
  final double lineSpacing;
  final ReadingTheme readingTheme;
  final ValueChanged<double> onFontSize;
  final ValueChanged<double> onLineSpacing;
  final ValueChanged<ReadingTheme> onTheme;

  @override
  State<_ReadingOptionsSheet> createState() => _ReadingOptionsSheetState();
}

class _ReadingOptionsSheetState extends State<_ReadingOptionsSheet> {
  late double _fontSize = widget.fontSize;
  late double _lineSpacing = widget.lineSpacing;
  late ReadingTheme _theme = widget.readingTheme;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Reading options', style: theme.textTheme.titleLarge),
            const SizedBox(height: 20),
            Text('Text size', style: theme.textTheme.labelLarge),
            const SizedBox(height: 4),
            Row(
              children: [
                const Icon(Icons.text_fields_rounded, size: 16),
                Expanded(
                  child: Slider(
                    value: _fontSize,
                    min: 14,
                    max: 32,
                    divisions: 6,
                    label: '${_fontSize.round()}',
                    onChanged: (v) {
                      setState(() => _fontSize = v);
                      widget.onFontSize(v);
                    },
                  ),
                ),
                const Icon(Icons.text_fields_rounded, size: 24),
              ],
            ),
            const SizedBox(height: 12),
            Text('Line spacing', style: theme.textTheme.labelLarge),
            const SizedBox(height: 4),
            Row(
              children: [
                const Icon(Icons.density_small_rounded, size: 18),
                Expanded(
                  child: Slider(
                    value: _lineSpacing,
                    min: 1.2,
                    max: 2.4,
                    divisions: 6,
                    label: _lineSpacing.toStringAsFixed(1),
                    onChanged: (v) {
                      setState(() => _lineSpacing = v);
                      widget.onLineSpacing(v);
                    },
                  ),
                ),
                const Icon(Icons.density_large_rounded, size: 18),
              ],
            ),
            const SizedBox(height: 16),
            Text('Reading theme', style: theme.textTheme.labelLarge),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final t in ReadingTheme.values)
                  ChoiceChip(
                    label: Text(t.label),
                    selected: _theme == t,
                    onSelected: (_) {
                      setState(() => _theme = t);
                      widget.onTheme(t);
                    },
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- search --

void _showSearch(BuildContext context, BookText text) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (c) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.7,
      maxChildSize: 0.95,
      builder: (_, scroll) => _SearchSheet(text: text, scroll: scroll),
    ),
  );
}

class _SearchSheet extends StatefulWidget {
  const _SearchSheet({required this.text, required this.scroll});
  final BookText text;
  final ScrollController scroll;

  @override
  State<_SearchSheet> createState() => _SearchSheetState();
}

class _SearchSheetState extends State<_SearchSheet> {
  final _controller = TextEditingController();
  List<int> _results = [];

  void _search(String query) {
    if (query.length < 2) {
      setState(() => _results = []);
      return;
    }
    final q = query.toLowerCase();
    final matches = <int>[];
    for (var i = 0; i < widget.text.length && matches.length < 100; i++) {
      if (widget.text.sentences[i].toLowerCase().contains(q)) {
        matches.add(i);
      }
    }
    setState(() => _results = matches);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: TextField(
            controller: _controller,
            autofocus: true,
            decoration: InputDecoration(
              hintText: 'Search in book\u2026',
              prefixIcon: const Icon(Icons.search_rounded),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
              suffixIcon: _controller.text.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.clear),
                      onPressed: () {
                        _controller.clear();
                        _search('');
                      },
                    )
                  : null,
            ),
            onChanged: _search,
          ),
        ),
        if (_results.isEmpty && _controller.text.length >= 2)
          Padding(
            padding: const EdgeInsets.all(24),
            child: Text('No results found', style: theme.textTheme.bodyMedium?.copyWith(
              color: cs.onSurfaceVariant,
            )),
          )
        else
          Expanded(
            child: ListView.builder(
              controller: widget.scroll,
              itemCount: _results.length,
              itemBuilder: (_, i) {
                final s = _results[i];
                final sentence = widget.text.sentences[s];
                final ch = widget.text.chapterOf(s);
                return ListTile(
                  leading: Icon(Icons.format_quote_rounded, color: cs.primary),
                  title: Text(sentence,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis),
                  subtitle: ch >= 0
                      ? Text(widget.text.chapters[ch].title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall)
                      : null,
                  trailing: Text(formatPercent(widget.text.progressAt(s)),
                      style: theme.textTheme.bodySmall),
                  onTap: () {
                    player.jumpTo(s);
                    Navigator.pop(context);
                  },
                );
              },
            ),
          ),
      ],
    );
  }
}

// ------------------------------------------------------------- bookmarks --

void _showBookmarks(BuildContext context, Book book, BookText text) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (c) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.6,
      maxChildSize: 0.9,
      builder: (_, scroll) => _BookmarksSheet(book: book, text: text, scroll: scroll),
    ),
  );
}

class _BookmarksSheet extends StatelessWidget {
  const _BookmarksSheet({required this.book, required this.text, required this.scroll});
  final Book book;
  final BookText text;
  final ScrollController scroll;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
          child: Row(
            children: [
              Icon(Icons.bookmark_rounded, color: cs.primary),
              const SizedBox(width: 12),
              Text('Bookmarks', style: theme.textTheme.titleLarge),
            ],
          ),
        ),
        const Divider(),
        Expanded(
          child: StreamBuilder<List<Bookmark>>(
            stream: library.watchBookmarks(book.id),
            builder: (_, snap) {
              final bm = snap.data;
              if (bm == null) return const Center(child: CircularProgressIndicator());
              if (bm.isEmpty) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.bookmark_outline_rounded, size: 48,
                            color: cs.onSurfaceVariant.withValues(alpha: 0.5)),
                        const SizedBox(height: 12),
                        Text('No bookmarks yet',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: cs.onSurfaceVariant,
                            )),
                        const SizedBox(height: 4),
                        Text('Tap the bookmark chip in the controls to save your place',
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: cs.onSurfaceVariant.withValues(alpha: 0.7),
                            )),
                      ],
                    ),
                  ),
                );
              }
              return ListView.builder(
                controller: scroll,
                itemCount: bm.length,
                itemBuilder: (_, i) {
                  final b = bm[i];
                  final ch = text.chapterOf(b.sentence);
                  return Dismissible(
                    key: ValueKey(b.id),
                    direction: DismissDirection.endToStart,
                    background: Container(
                      alignment: Alignment.centerRight,
                      padding: const EdgeInsets.only(right: 20),
                      color: cs.error,
                      child: Icon(Icons.delete_outline_rounded, color: cs.onError),
                    ),
                    onDismissed: (_) => library.deleteBookmark(b.id),
                    child: ListTile(
                      leading: Container(
                        width: 36,
                        height: 36,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: cs.primaryContainer,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Icon(Icons.bookmark_rounded, size: 20, color: cs.primary),
                      ),
                      title: Text(
                        b.label.isEmpty
                            ? text.sentences[b.sentence.clamp(0, text.length - 1)]
                            : b.label,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        '${formatPercent(text.progressAt(b.sentence))}'
                        '${ch >= 0 ? ' \u00b7 ${text.chapters[ch].title}' : ''}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall,
                      ),
                      onTap: () {
                        player.jumpTo(b.sentence);
                        Navigator.pop(context);
                      },
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}
