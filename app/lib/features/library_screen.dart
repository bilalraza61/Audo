import 'package:audio_service/audio_service.dart';
import 'package:material_ui/material_ui.dart';

import '../app/format.dart';
import '../app/services.dart';
import '../data/library.dart';
import '../services/pdf_importer.dart';
import 'player_screen.dart';
import 'settings_screen.dart';

enum _SortMode { recent, title, progress }

class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key});

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  _SortMode _sort = _SortMode.recent;

  List<Book> _sorted(List<Book> books) {
    final sorted = List<Book>.of(books);
    switch (_sort) {
      case _SortMode.recent:
        break; // already sorted by the stream
      case _SortMode.title:
        sorted.sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
      case _SortMode.progress:
        sorted.sort((a, b) => b.progress.compareTo(a.progress));
    }
    return sorted;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Audo'),
        actions: [
          PopupMenuButton<_SortMode>(
            tooltip: 'Sort by',
            icon: const Icon(Icons.sort_rounded),
            initialValue: _sort,
            onSelected: (v) => setState(() => _sort = v),
            itemBuilder: (_) => const [
              PopupMenuItem(value: _SortMode.recent, child: Text('Recently opened')),
              PopupMenuItem(value: _SortMode.title, child: Text('Title')),
              PopupMenuItem(value: _SortMode.progress, child: Text('Progress')),
            ],
          ),
          IconButton(
            tooltip: 'Settings',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const SettingsScreen()),
            ),
          ),
        ],
      ),
      body: StreamBuilder<List<Book>>(
        stream: library.watchBooks(),
        builder: (context, snap) {
          final books = snap.data;
          if (books == null) return const SizedBox.shrink();
          if (books.isEmpty) return const _EmptyLibrary();
          final sorted = _sorted(books);
          final lastOpened = books.first; // stream is sorted by recent
          final showHero = lastOpened.progress > 0 && lastOpened.progress < 1;
          return ListView.builder(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 160),
            itemCount: sorted.length + (showHero ? 1 : 0),
            itemBuilder: (_, i) {
              if (showHero && i == 0) return _ContinueReading(book: lastOpened);
              final bookIndex = showHero ? i - 1 : i;
              final book = sorted[bookIndex];
              if (showHero && book.id == lastOpened.id) {
                return const SizedBox.shrink();
              }
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _BookCard(book),
              );
            },
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => addBook(context),
        icon: const Icon(Icons.add),
        label: const Text('Add book'),
      ),
      bottomNavigationBar: const MiniPlayer(),
    );
  }
}

/// Picks a PDF, prepares it with a progress dialog, then opens the player.
Future<void> addBook(BuildContext context) async {
  final nav = Navigator.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final file = await library.pickPdf();
  if (file == null || !context.mounted) return;

  final stage = ValueNotifier<(String, double?)>(('Preparing\u2026', null));
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => PopScope(
      canPop: false,
      child: AlertDialog(
        title: const Text('Preparing your book'),
        content: ValueListenableBuilder(
          valueListenable: stage,
          builder: (_, s, _) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              LinearProgressIndicator(value: s.$2),
              const SizedBox(height: 12),
              Text(s.$1),
            ],
          ),
        ),
      ),
    ),
  );

  try {
    final book = await library.importPdf(
      file,
      onProgress: (text, f) => stage.value = (text, f),
    );
    nav.pop();
    await nav.push(MaterialPageRoute<void>(builder: (_) => PlayerScreen(book: book)));
  } on ImportException catch (e) {
    nav.pop();
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text("Couldn't add this book"),
        content: Text(e.message),
        actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('OK'))],
      ),
    );
  } catch (e) {
    nav.pop();
    messenger.showSnackBar(const SnackBar(content: Text('Something went wrong.')));
  } finally {
    stage.dispose();
  }
}

// ------------------------------------------------------ continue reading --

class _ContinueReading extends StatelessWidget {
  const _ContinueReading({required this.book});
  final Book book;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final done = book.sentenceCount > 0 && book.position >= book.sentenceCount;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Card(
        color: cs.primaryContainer,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => PlayerScreen(book: book)),
          ),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Row(
              children: [
                Container(
                  width: 56,
                  height: 72,
                  decoration: BoxDecoration(
                    color: cs.primary.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(Icons.headphones_rounded, size: 32, color: cs.primary),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Continue reading',
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: cs.onPrimaryContainer.withValues(alpha: 0.7),
                          )),
                      const SizedBox(height: 2),
                      Text(book.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: cs.onPrimaryContainer,
                          )),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(4),
                              child: LinearProgressIndicator(
                                value: done ? 1 : book.progress,
                                minHeight: 6,
                                backgroundColor: cs.primary.withValues(alpha: 0.15),
                                color: cs.primary,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Text(
                            done ? 'Finished' : '${formatPercent(book.progress)} done',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: cs.onPrimaryContainer.withValues(alpha: 0.7),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Icon(Icons.play_circle_filled_rounded, size: 44, color: cs.primary),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------- empty state --

class _EmptyLibrary extends StatelessWidget {
  const _EmptyLibrary();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(40),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 120,
              height: 120,
              decoration: BoxDecoration(
                color: cs.primaryContainer,
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.headphones_rounded, size: 56, color: cs.primary),
            ),
            const SizedBox(height: 28),
            Text('Your books, read aloud',
                style: theme.textTheme.headlineSmall?.copyWith(
                  color: cs.onSurface,
                )),
            const SizedBox(height: 12),
            Text(
              'Add a PDF book and Audo reads it to you, '
              'remembering where you stopped.\n'
              'Your books stay on this phone.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: cs.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 32),
            FilledButton.icon(
              onPressed: () => addBook(context),
              icon: const Icon(Icons.add),
              label: const Text('Add your first book'),
            ),
          ],
        ),
      ),
    );
  }
}

// ----------------------------------------------------------- book card --

class _BookCard extends StatelessWidget {
  const _BookCard(this.book);
  final Book book;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final done = book.sentenceCount > 0 && book.position >= book.sentenceCount;
    final parts = <String>[
      if (book.chapterTitle != null) book.chapterTitle!,
      if (done) 'Finished' else formatPercent(book.progress),
      if (!done && book.progress > 0) '${formatDuration(Duration(seconds: book.secondsLeft))} left',
      if (book.progress == 0) '${formatDuration(Duration(seconds: book.secondsLeft))} total',
    ];
    return Dismissible(
      key: ValueKey(book.id),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        decoration: BoxDecoration(
          color: cs.error,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Icon(Icons.delete_outline_rounded, color: cs.onError, size: 28),
      ),
      confirmDismiss: (_) => _confirmDelete(context),
      onDismissed: (_) async {
        await player.closeBook(book.id);
        await library.delete(book);
      },
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => PlayerScreen(book: book)),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 4, 16),
            child: Row(
              children: [
                _BookIcon(progress: done ? 1.0 : book.progress, done: done),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(book.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleMedium),
                      const SizedBox(height: 4),
                      Text(parts.join(' \u00b7 '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: cs.onSurfaceVariant,
                          )),
                      const SizedBox(height: 10),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: done ? 1 : book.progress,
                          minHeight: 5,
                          backgroundColor: cs.surfaceContainerHighest,
                          color: done ? cs.tertiary : cs.primary,
                        ),
                      ),
                    ],
                  ),
                ),
                PopupMenuButton<String>(
                  onSelected: (v) => v == 'rename' ? _rename(context) : _delete(context),
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'rename', child: Text('Rename')),
                    PopupMenuItem(value: 'delete', child: Text('Remove from library')),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<bool?> _confirmDelete(BuildContext context) {
    return showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Remove this book?'),
        content: Text('"${book.title}" and your place in it will be removed from Audo. '
            'The original PDF on your phone is not touched.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Remove')),
        ],
      ),
    );
  }

  Future<void> _rename(BuildContext context) async {
    final c = TextEditingController(text: book.title);
    final name = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Rename book'),
        content: TextField(
          controller: c,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            border: OutlineInputBorder(),
            labelText: 'Book title',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(d, c.text), child: const Text('Save')),
        ],
      ),
    );
    c.dispose();
    if (name != null) {
      await library.rename(book, name);
      final fresh = await library.book(book.id);
      if (fresh != null) player.updateBook(fresh);
    }
  }

  Future<void> _delete(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Remove this book?'),
        content: Text('"${book.title}" and your place in it will be removed from Audo. '
            'The original PDF on your phone is not touched.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Remove')),
        ],
      ),
    );
    if (ok == true) {
      await player.closeBook(book.id);
      await library.delete(book);
    }
  }
}

// ----------------------------------------------------------- book icon --

class _BookIcon extends StatelessWidget {
  const _BookIcon({required this.progress, required this.done});
  final double progress;
  final bool done;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return SizedBox(
      width: 52,
      height: 68,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            decoration: BoxDecoration(
              color: done ? cs.tertiaryContainer : cs.primaryContainer,
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          Icon(
            done ? Icons.check_rounded : Icons.menu_book_rounded,
            color: done ? cs.onTertiaryContainer : cs.onPrimaryContainer,
            size: 28,
          ),
        ],
      ),
    );
  }
}

/// Small bar with the current book and play/pause, shown under the library.
class MiniPlayer extends StatelessWidget {
  const MiniPlayer({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<MediaItem?>(
      stream: player.mediaItem,
      builder: (context, snap) {
        final book = player.book;
        if (snap.data == null || book == null) return const SizedBox.shrink();
        final theme = Theme.of(context);
        final cs = theme.colorScheme;
        return Material(
          color: cs.surfaceContainer,
          surfaceTintColor: cs.primary,
          elevation: 3,
          child: SafeArea(
            top: false,
            child: InkWell(
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => PlayerScreen(book: book)),
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
                child: Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: cs.primaryContainer,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(Icons.headphones_rounded, size: 22, color: cs.primary),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(book.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleSmall),
                          if (snap.data!.album != null)
                            Text(snap.data!.album!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: cs.onSurfaceVariant,
                                )),
                        ],
                      ),
                    ),
                    StreamBuilder<PlaybackState>(
                      stream: player.playbackState,
                      builder: (_, s) {
                        final playing = s.data?.playing ?? false;
                        return IconButton.filled(
                          tooltip: playing ? 'Pause' : 'Play',
                          style: IconButton.styleFrom(
                            backgroundColor: cs.primary,
                            foregroundColor: cs.onPrimary,
                          ),
                          icon: Icon(
                            playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                            size: 24,
                          ),
                          onPressed: player.togglePlay,
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
