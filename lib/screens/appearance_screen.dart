import 'package:flutter/material.dart';

import '../services/appearance.dart';
import '../utils/theme.dart';
import '../widgets/common.dart';

/// Settings → Appearance: theme (system / light / dark) and text size.
class AppearanceScreen extends StatelessWidget {
  const AppearanceScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final appearance = AppearanceController.instance;
    return ListenableBuilder(
      listenable: appearance,
      builder: (context, _) => Scaffold(
        appBar: AppBar(title: const Text('Appearance')),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          const SectionTitle('Theme'),
          Card(
            child: Column(children: [
              _ThemeOption(
                mode: ThemeMode.system,
                icon: Icons.brightness_auto_outlined,
                title: 'System default',
                subtitle: 'Match your phone\'s light or dark setting',
                selected: appearance.themeMode,
              ),
              _ThemeOption(
                mode: ThemeMode.light,
                icon: Icons.light_mode_outlined,
                title: 'Light',
                subtitle: 'Cream and olive',
                selected: appearance.themeMode,
              ),
              _ThemeOption(
                mode: ThemeMode.dark,
                icon: Icons.dark_mode_outlined,
                title: 'Dark',
                subtitle: 'Easier on the eyes at night',
                selected: appearance.themeMode,
              ),
            ]),
          ),
          const SectionTitle('Text size'),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                SegmentedButton<TextSizeOption>(
                  showSelectedIcon: false,
                  segments: [
                    for (final t in TextSizeOption.values)
                      ButtonSegment(
                        value: t,
                        label: Text('A', style: TextStyle(fontSize: 14 * t.scale)),
                        tooltip: t.label,
                      ),
                  ],
                  selected: {appearance.textSize},
                  onSelectionChanged: (s) => appearance.setTextSize(s.first),
                ),
                const SizedBox(height: 8),
                Text(appearance.textSize.label,
                    textAlign: TextAlign.center, style: TextStyle(color: AppColors.muted)),
              ]),
            ),
          ),
          const SectionTitle('Preview'),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  CircleAvatar(
                    backgroundColor: AppColors.primary,
                    child: Text('N', style: TextStyle(color: AppColors.onPrimary)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Walking home tonight?', style: Theme.of(context).textTheme.titleMedium),
                      Text('This is how text will look in Night Owl.',
                          style: TextStyle(color: AppColors.muted)),
                    ]),
                  ),
                ]),
                const SizedBox(height: 14),
                FilledButton.icon(
                  onPressed: () {},
                  icon: const Icon(Icons.directions_walk),
                  label: const Text('Start Walk'),
                ),
              ]),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Maps always use light map tiles so streets stay easy to read.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.muted, fontSize: 12),
          ),
        ]),
      ),
    );
  }
}

class _ThemeOption extends StatelessWidget {
  final ThemeMode mode;
  final ThemeMode selected;
  final IconData icon;
  final String title;
  final String subtitle;
  const _ThemeOption({
    required this.mode,
    required this.selected,
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    final isSelected = mode == selected;
    return ListTile(
      leading: Icon(icon, color: isSelected ? AppColors.primary : AppColors.muted),
      title: Text(title, style: TextStyle(fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500)),
      subtitle: Text(subtitle),
      trailing: Icon(
        isSelected ? Icons.radio_button_checked : Icons.radio_button_unchecked,
        color: isSelected ? AppColors.primary : AppColors.muted,
      ),
      onTap: () => AppearanceController.instance.setThemeMode(mode),
    );
  }
}
