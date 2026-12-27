import 'package:material_ui/material_ui.dart';

import '../app/format.dart';
import '../app/services.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        children: [
          _SectionHeader(icon: Icons.record_voice_over_rounded, title: 'Voices'),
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
            sample: '\u0627\u0644\u0633\u0644\u0627\u0645 \u0639\u0644\u06CC\u06A9\u0645! \u0622\u067E \u06A9\u06CC \u06A9\u062A\u0627\u0628\u06CC\u06BA \u0627\u06CC\u0633\u06CC \u0633\u0646\u0627\u0626\u06CC \u062F\u06CC\u06BA \u06AF\u06CC\u06D4',
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: cs.surfaceContainerHighest.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.info_outline_rounded, size: 18, color: cs.onSurfaceVariant),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Voices come from your phone\u2019s text-to-speech engine. To get more or '
                      'better voices, install \u201cSpeech Services by Google\u201d from the Play Store '
                      'and download voices in Android Settings \u2192 Text-to-speech.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          _SectionHeader(icon: Icons.bar_chart_rounded, title: 'Your stats'),
          const _StatsCard(),
          const SizedBox(height: 8),
          _SectionHeader(icon: Icons.shield_outlined, title: 'Privacy'),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: cs.primaryContainer.withValues(alpha: 0.3),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: cs.primary.withValues(alpha: 0.2)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.lock_rounded, size: 20, color: cs.primary),
                      const SizedBox(width: 10),
                      Text('Your books stay on this phone',
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: cs.onSurface,
                          )),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Audo has no account, no ads and no tracking, and cannot use the '
                    'internet. Your library is stored encrypted, and books are not '
                    'included in backups.\n\n'
                    'Voices marked \u201conline\u201d are the exception: they send the text being '
                    'read to Google to speak it. Offline voices never do.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: cs.onSurfaceVariant,
                      height: 1.5,
                    ),
                  ),
                ],
              ),
            ),
          ),
          ValueListenableBuilder<bool>(
            valueListenable: player.hideTitle,
            builder: (_, hide, _) => SwitchListTile(
              secondary: const Icon(Icons.visibility_off_outlined),
              title: const Text('Hide book title on lock screen'),
              subtitle: const Text('Show \u201cAudiobook\u201d instead of the title and chapter'),
              value: hide,
              onChanged: player.setHideTitle,
            ),
          ),
          const SizedBox(height: 8),
          _SectionHeader(icon: Icons.info_outline_rounded, title: 'About'),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: cs.surfaceContainerHighest.withValues(alpha: 0.3),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                children: [
                  Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      color: cs.primaryContainer,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Icon(Icons.headphones_rounded, size: 32, color: cs.primary),
                  ),
                  const SizedBox(height: 14),
                  Text('Audo', style: theme.textTheme.titleLarge),
                  const SizedBox(height: 4),
                  Text('Turn any PDF book into an audiobook',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: cs.onSurfaceVariant,
                      )),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    alignment: WrapAlignment.center,
                    children: [
                      Chip(
                        avatar: Icon(Icons.lock_rounded, size: 16, color: cs.primary),
                        label: const Text('Fully offline'),
                      ),
                      Chip(
                        avatar: Icon(Icons.shield_rounded, size: 16, color: cs.primary),
                        label: const Text('Encrypted'),
                      ),
                      Chip(
                        avatar: Icon(Icons.block_rounded, size: 16, color: cs.primary),
                        label: const Text('No ads'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text('Version 1.0.2',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: cs.onSurfaceVariant,
                      )),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }
}

class _StatsCard extends StatelessWidget {
  const _StatsCard();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return FutureBuilder<(int, int, Duration)>(
      future: Future.wait([
        library.bookCount(),
        library.completedBookCount(),
        library.totalListeningTime(),
      ]).then((r) => (r[0] as int, r[1] as int, r[2] as Duration)),
      builder: (_, snap) {
        final data = snap.data;
        if (data == null) return const SizedBox.shrink();
        final (books, completed, listened) = data;
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: Row(
            children: [
              _StatTile(
                icon: Icons.library_books_rounded,
                value: '$books',
                label: 'Books',
                color: cs.primary,
              ),
              const SizedBox(width: 12),
              _StatTile(
                icon: Icons.check_circle_rounded,
                value: '$completed',
                label: 'Finished',
                color: cs.tertiary,
              ),
              const SizedBox(width: 12),
              _StatTile(
                icon: Icons.headphones_rounded,
                value: formatDuration(listened),
                label: 'Listened',
                color: cs.secondary,
              ),
            ],
          ),
        );
      },
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.icon,
    required this.value,
    required this.label,
    required this.color,
  });
  final IconData icon;
  final String value;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          children: [
            Icon(icon, color: color, size: 24),
            const SizedBox(height: 8),
            Text(value,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: cs.onSurface,
                )),
            const SizedBox(height: 2),
            Text(label,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: cs.onSurfaceVariant,
                )),
          ],
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.icon, required this.title});
  final IconData icon;
  final String title;
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
      child: Row(
        children: [
          Icon(icon, size: 18, color: cs.primary),
          const SizedBox(width: 8),
          Text(title,
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                color: cs.primary,
                fontWeight: FontWeight.w700,
              )),
        ],
      ),
    );
  }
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
                  'Install them in Android Settings \u2192 Text-to-speech.',
                ),
              )
            : Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
                    child: Row(
                      children: [
                        Icon(Icons.record_voice_over_rounded,
                            color: Theme.of(c).colorScheme.primary),
                        const SizedBox(width: 12),
                        Text(widget.label, style: Theme.of(c).textTheme.titleLarge),
                      ],
                    ),
                  ),
                  const Divider(),
                  Expanded(
                    child: ListView(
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
    return region.isEmpty ? '$what$where' : '$region \u00b7 $what$where';
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ListTile(
      leading: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: cs.primaryContainer.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(Icons.record_voice_over_outlined, size: 20, color: cs.primary),
      ),
      title: Text(widget.label),
      subtitle: Text(_current == null ? 'Default voice' : _pretty(_current!)),
      trailing: const Icon(Icons.chevron_right),
      onTap: _choose,
    );
  }
}
