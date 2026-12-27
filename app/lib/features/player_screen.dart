import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/gestures.dart';
import 'package:listenly_text/listenly_text.dart';
import 'package:material_ui/material_ui.dart';

import '../app/format.dart';
import '../app/services.dart';
import '../audio/reader_handler.dart';
import '../data/library.dart';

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

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      await player.openBook(widget.book);
      final ra = await library.getSetting('readAlong');
      final fs = double.tryParse(await library.getSetting('fontSize') ?? '');
      if (!mounted) return;
      setState(() {
        _text = player.text;
        _readAlong = ra != 'false';
        if (fs != null) _fontSize = fs.clamp(14, 32);
      });
    } catch (e) {
      if (mounted) setState(() => _error = 'This book could not be opened.');
    }
  }

  void _toggleReadAlong() {
    setState(() => _readAlong = !_readAlong);
    library.setSetting('readAlong', '$_readAlong');
  }

  @override
  Widget build(BuildContext context) {
    final text = _text;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.book.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          if (text != null && text.chapters.isNotEmpty)
            IconButton(
              tooltip: 'Chapters',
              icon: const Icon(Icons.toc_rounded),
              onPressed: () => _showChapters(context, text),
            ),
          if (_readAlong)
            PopupMenuButton<double>(
              tooltip: 'Text size',
              icon: const Icon(Icons.format_size_rounded),
              initialValue: _fontSize,
              onSelected: (v) {
                setState(() => _fontSize = v);
                library.setSetting('fontSize', '$v');
              },
              itemBuilder: (_) => [
                for (final (label, size) in const [
                  ('Small', 16.0),
                  ('Medium', 19.0),
                  ('Large', 23.0),
                  ('Extra large', 28.0),
                ])
                  PopupMenuItem(value: size, child: Text(label, style: TextStyle(fontSize: size))),
              ],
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
                      ? ReadAlongView(text: text, fontSize: _fontSize)
                      : _NowReading(book: widget.book, text: text),
                ),
                _Controls(text: text),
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
                cs.primaryContainer.withValues(alpha: 0.3),
                cs.surface,
              ],
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 160,
                  height: 200,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        cs.primaryContainer,
                        cs.primary.withValues(alpha: 0.3),
                      ],
                    ),
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [
                      BoxShadow(
                        color: cs.primary.withValues(alpha: 0.2),
                        blurRadius: 24,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.headphones_rounded, size: 56, color: cs.primary),
                      const SizedBox(height: 8),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Text(
                          book.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: cs.onPrimaryContainer.withValues(alpha: 0.7),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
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
              ],
            ),
          ),
        );
      },
    );
  }
}

// -------------------------------------------------------------- read along --

/// Shows the text around the current sentence, highlights the sentence being
/// read, and starts reading from any sentence you tap.
class ReadAlongView extends StatefulWidget {
  const ReadAlongView({super.key, required this.text, this.fontSize = 19});
  final BookText text;
  final double fontSize;

  @override
  State<ReadAlongView> createState() => _ReadAlongViewState();
}

class _ReadAlongViewState extends State<ReadAlongView> {
  final _currentKey = GlobalKey();
  final _scroll = ScrollController();
  final _recognizers = <TapGestureRecognizer>[];

  /// Paragraph window shown: [_from, _to).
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
    final current = player.index.value;
    final currentP = text.paragraphOf(current);
    final base = theme.textTheme.bodyLarge!.copyWith(fontSize: widget.fontSize, height: 1.6);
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
              ? TextStyle(
                  backgroundColor: cs.primaryContainer,
                  color: cs.onPrimaryContainer,
                )
              : null,
        ));
      }
      children.add(Padding(
        key: p == currentP ? _currentKey : null,
        padding: EdgeInsets.only(bottom: 16, top: isHeading ? 16 : 0),
        child: Text.rich(
          TextSpan(children: spans),
          style: isHeading ? theme.textTheme.titleLarge : base,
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
            child: ActionChip(
              avatar: const Icon(Icons.my_location, size: 18),
              label: const Text('Current'),
              onPressed: () {
                _userScrolledAt = DateTime(2000);
                setState(() => _recenter(text.paragraphOf(player.index.value)));
                _scrollToCurrentSoon();
              },
            ),
          ),
        ],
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
  const _Controls({required this.text});
  final BookText text;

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
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  ValueListenableBuilder<double>(
                    valueListenable: player.speed,
                    builder: (_, s, _) => ActionChip(
                      avatar: const Icon(Icons.speed_rounded, size: 18),
                      label: Text(formatSpeed(s)),
                      onPressed: () => _showSpeed(context),
                    ),
                  ),
                  _SleepChip(text: text),
                  if (text.chapters.isNotEmpty)
                    ActionChip(
                      avatar: const Icon(Icons.skip_next_rounded, size: 18),
                      label: const Text('Next chapter'),
                      onPressed: player.nextChapter,
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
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

/// Applies the speed when the finger is lifted, not on every tick.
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
