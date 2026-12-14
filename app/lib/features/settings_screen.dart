import 'package:material_ui/material_ui.dart';

import '../app/services.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        children: [
          const _SectionTitle('Voices'),
          const _VoiceTile(
            language: 'en',
            label: 'English books',
            localePrefix: 'en',
            sample: 'Hello! This is how your books will sound.',
          ),
          const _VoiceTile(
            language: 'ur',
            label: 'Urdu books',
            localePrefix: 'ur',
            sample: 'السلام علیکم! آپ کی کتابیں ایسی سنائی دیں گی۔',
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Text(
              'Voices come from your phone\'s text-to-speech engine. To get more or '
              'better voices, install "Speech Services by Google" from the Play Store '
              'and download voices in Android Settings → Text-to-speech.',
              style: theme.textTheme.bodySmall,
            ),
          ),
          const Divider(),
          const _SectionTitle('Privacy'),
          const ListTile(
            leading: Icon(Icons.lock_outline),
            title: Text('Your books stay on this phone'),
            subtitle: Text(
              'Listenly has no account, no ads and no tracking, and cannot use the '
              'internet. Your library is stored encrypted, and books are not '
              'included in backups. Voices marked '
              '"online" are the exception: they send the text being read to '
              'Google to speak it. Offline voices never do.',
            ),
          ),
          ValueListenableBuilder<bool>(
            valueListenable: player.hideTitle,
            builder: (_, hide, _) => SwitchListTile(
              secondary: const Icon(Icons.visibility_off_outlined),
              title: const Text('Hide book title on lock screen'),
              subtitle: const Text('Show "Audiobook" instead of the title and chapter'),
              value: hide,
              onChanged: player.setHideTitle,
            ),
          ),
          const Divider(),
          const _SectionTitle('About'),
          const ListTile(
            leading: Icon(Icons.info_outline),
            title: Text('Listenly'),
            subtitle: Text('Turn any PDF book into an audiobook. Version 1.0'),
          ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
    child: Text(text,
        style: Theme.of(context).textTheme.titleSmall?.copyWith(
          color: Theme.of(context).colorScheme.primary,
        )),
  );
}

class _VoiceTile extends StatefulWidget {
  const _VoiceTile({
    required this.language,
    required this.label,
    required this.localePrefix,
    required this.sample,
  });
  final String language, label, localePrefix, sample;

  @override
  State<_VoiceTile> createState() => _VoiceTileState();
}

class _VoiceTileState extends State<_VoiceTile> {
  String? _current;

  @override
  void initState() {
    super.initState();
    library.getSetting('voice.${widget.language}').then((v) {
      if (mounted) setState(() => _current = v?.split('\u0001').first);
    });
  }

  Future<void> _choose() async {
    final all = await player.voices();
    final voices = all
        .where((v) => v['locale']!.toLowerCase().replaceAll('_', '-').startsWith(widget.localePrefix))
        .toList()
      ..sort((a, b) => a['name']!.compareTo(b['name']!));
    if (!mounted) return;
    final picked = await showModalBottomSheet<Map<String, String>?>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (c) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.7,
        maxChildSize: 0.95,
        builder: (_, scroll) => voices.isEmpty
            ? Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'No ${widget.label.toLowerCase().replaceAll(' books', '')} voices on this phone. '
                  'Install them in Android Settings → Text-to-speech.',
                ),
              )
            : ListView(
                controller: scroll,
                children: [
                  ListTile(
                    leading: const Icon(Icons.auto_awesome_outlined),
                    title: const Text('Default'),
                    subtitle: const Text("The phone's default voice for this language"),
                    onTap: () => Navigator.pop(c, <String, String>{}),
                  ),
                  for (final v in voices)
                    ListTile(
                      selected: v['name'] == _current,
                      title: Text(_pretty(v['name']!)),
                      subtitle: Text(v['locale']!),
                      trailing: IconButton(
                        tooltip: 'Listen',
                        icon: const Icon(Icons.play_circle_outline),
                        onPressed: () async {
                          await player.setVoice(widget.language, v);
                          await player.preview(widget.sample);
                        },
                      ),
                      onTap: () => Navigator.pop(c, v),
                    ),
                ],
              ),
      ),
    );
    // Re-apply whatever is saved (preview may have switched voices).
    if (picked == null) {
      final saved = await library.getSetting('voice.${widget.language}');
      if (saved == null) {
        await player.setVoice(widget.language, null);
      } else {
        final p = saved.split('\u0001');
        await player.setVoice(widget.language, {'name': p[0], 'locale': p[1]});
      }
      return;
    }
    final voice = picked.isEmpty ? null : picked;
    await player.setVoice(widget.language, voice);
    if (mounted) setState(() => _current = voice?['name']);
  }

  static const _regions = {
    'us': 'United States', 'gb': 'United Kingdom', 'au': 'Australia',
    'in': 'India', 'ng': 'Nigeria', 'ca': 'Canada', 'ie': 'Ireland',
    'za': 'South Africa', 'nz': 'New Zealand', 'pk': 'Pakistan',
    'sg': 'Singapore', 'ke': 'Kenya', 'ph': 'Philippines',
  };

  /// "en-au-x-aua-local" -> "Australia · Voice A (offline)",
  /// "en-US-language" -> "United States · Standard".
  static String _pretty(String name) {
    final lower = name.toLowerCase();
    final parts = lower.split('-');
    final region = parts.length > 1 ? (_regions[parts[1]] ?? parts[1].toUpperCase()) : '';
    String what;
    if (lower.endsWith('-language')) {
      what = 'Standard';
    } else if (parts.length >= 4 && parts[2] == 'x' && parts[3].length >= 3) {
      what = 'Voice ${parts[3].substring(2).toUpperCase()}';
    } else {
      return name;
    }
    final where = lower.endsWith('-local')
        ? ' (offline)'
        : lower.endsWith('-network')
        ? ' (online: text is sent to Google)'
        : '';
    return region.isEmpty ? '$what$where' : '$region · $what$where';
  }

  @override
  Widget build(BuildContext context) => ListTile(
    leading: const Icon(Icons.record_voice_over_outlined),
    title: Text(widget.label),
    subtitle: Text(_current == null ? 'Default voice' : _pretty(_current!)),
    trailing: const Icon(Icons.chevron_right),
    onTap: _choose,
  );
}
