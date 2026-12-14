import 'package:audio_service/audio_service.dart';
import 'package:material_ui/material_ui.dart';

import '../app/format.dart';
import '../app/services.dart';
import '../data/library.dart';
import '../services/pdf_importer.dart';
import 'player_screen.dart';
import 'settings_screen.dart';

class LibraryScreen extends StatelessWidget {
  const LibraryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Listenly'),
        actions: [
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
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 160),
            itemCount: books.length,
            separatorBuilder: (_, _) => const SizedBox(height: 12),
            itemBuilder: (_, i) => _BookCard(books[i]),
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

  final stage = ValueNotifier<(String, double?)>(('Preparing…', null));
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

class _EmptyLibrary extends StatelessWidget {
  const _EmptyLibrary();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.headphones_rounded, size: 72, color: theme.colorScheme.primary),
            const SizedBox(height: 16),
            Text('Your books, read aloud', style: theme.textTheme.headlineSmall),
            const SizedBox(height: 8),
            Text(
              'Add a PDF book and Listenly reads it to you, '
              'remembering where you stopped.\n'
              'Your books stay on this phone.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: 24),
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

class _BookCard extends StatelessWidget {
  const _BookCard(this.book);
  final Book book;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final done = book.sentenceCount > 0 && book.position >= book.sentenceCount;
    final parts = <String>[
      if (book.chapterTitle != null) book.chapterTitle!,
      if (done) 'Finished' else formatPercent(book.progress),
      if (!done && book.progress > 0) '${formatDuration(Duration(seconds: book.secondsLeft))} left',
      if (book.progress == 0) '${formatDuration(Duration(seconds: book.secondsLeft))} total',
    ];
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => PlayerScreen(book: book)),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 4, 16),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 64,
                decoration: BoxDecoration(
                  color: theme.colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(Icons.menu_book_rounded, color: theme.colorScheme.onPrimaryContainer),
              ),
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
                    Text(parts.join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall),
                    const SizedBox(height: 8),
                    LinearProgressIndicator(
                      value: done ? 1 : book.progress,
                      borderRadius: BorderRadius.circular(4),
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
    );
  }

  Future<void> _rename(BuildContext context) async {
    final c = TextEditingController(text: book.title);
    final name = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Rename book'),
        content: TextField(controller: c, autofocus: true, textCapitalization: TextCapitalization.sentences),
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
        content: Text('"${book.title}" and your place in it will be removed from Listenly. '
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
        return Material(
          color: theme.colorScheme.secondaryContainer,
          child: SafeArea(
            top: false,
            child: ListTile(
              leading: const Icon(Icons.headphones_rounded),
              title: Text(book.title, maxLines: 1, overflow: TextOverflow.ellipsis),
              subtitle: snap.data!.album == null
                  ? null
                  : Text(snap.data!.album!, maxLines: 1, overflow: TextOverflow.ellipsis),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => PlayerScreen(book: book)),
              ),
              trailing: StreamBuilder<PlaybackState>(
                stream: player.playbackState,
                builder: (_, s) {
                  final playing = s.data?.playing ?? false;
                  return IconButton.filled(
                    tooltip: playing ? 'Pause' : 'Play',
                    // Explicit colour: ListTile would otherwise tint it grey.
                    icon: Icon(
                      playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                      color: theme.colorScheme.onPrimary,
                    ),
                    onPressed: player.togglePlay,
                  );
                },
              ),
            ),
          ),
        );
      },
    );
  }
}
