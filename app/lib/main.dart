import 'package:audio_service/audio_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';

import 'app/services.dart' as services;
import 'app/theme.dart';
import 'audio/reader_handler.dart';
import 'data/database.dart';
import 'data/library.dart';
import 'features/library_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await pdfrxFlutterInitialize();

  final lib = Library(await AppDatabase.open());
  await lib.init();
  services.library = lib;

  services.player = await AudioService.init(
    builder: () => ReaderHandler(lib),
    config: const AudioServiceConfig(
      androidNotificationChannelId: 'com.bilaldev61.listenly.playback',
      androidNotificationChannelName: 'Playback',
      androidNotificationChannelDescription: 'Controls for the book being read aloud',
      androidNotificationIcon: 'drawable/ic_stat_listenly',
      // Keep the service in the foreground while paused, so pressing play on
      // the lock screen later can't be blocked by Android 12+ restrictions.
      androidStopForegroundOnPause: false,
      androidNotificationOngoing: false,
    ),
  );

  runApp(const ListenlyApp());

  // Improve books added with an older version of the text cleaner. The book
  // that is loaded in the player is closed first so it reloads fresh.
  lib.upgradeOldBooks(beforeChange: services.player.closeBook);
}

class ListenlyApp extends StatelessWidget {
  const ListenlyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Listenly',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      home: const LibraryScreen(),
    );
  }
}
