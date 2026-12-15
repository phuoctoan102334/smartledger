import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:smartledger/core/providers.dart';
import 'package:smartledger/l10n/app_localizations.dart';

/// FR-SET-01: chọn giao diện sáng/tối/theo hệ thống, lưu qua `app_settings`.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final current = ref.watch(themeModeProvider).value ?? ThemeMode.system;

    return Scaffold(
      appBar: AppBar(title: Text(l10n.settingsTitle)),
      body: ListView(
        children: [
          ListTile(
            title: Text(l10n.settingsTheme),
            subtitle: Text(
              switch (current) {
                ThemeMode.light => l10n.settingsThemeLight,
                ThemeMode.dark => l10n.settingsThemeDark,
                ThemeMode.system => l10n.settingsThemeSystem,
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Wrap(
              spacing: 8,
              children: [
                _ThemeButton(
                  mode: ThemeMode.system,
                  label: l10n.settingsThemeSystem,
                  current: current,
                ),
                _ThemeButton(
                  mode: ThemeMode.light,
                  label: l10n.settingsThemeLight,
                  current: current,
                ),
                _ThemeButton(
                  mode: ThemeMode.dark,
                  label: l10n.settingsThemeDark,
                  current: current,
                ),
              ],
            ),
          ),
          const Divider(),
          ListTile(
            key: const Key('settings-recurring'),
            leading: const Icon(Icons.repeat),
            title: Text(l10n.recurringTitle),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.go('/recurring'),
          ),
          SwitchListTile(
            key: const Key('settings-keep-receipt-image'),
            secondary: const Icon(Icons.image_outlined),
            title: Text(l10n.settingsKeepReceiptImage),
            subtitle: Text(l10n.settingsKeepReceiptImageSubtitle),
            value: ref.watch(keepReceiptImageAfterConfirmProvider).value ?? false,
            onChanged: (value) =>
                ref.read(keepReceiptImageAfterConfirmSetterProvider)(value),
          ),
          ListTile(
            key: const Key('settings-ai-quality'),
            leading: const Icon(Icons.insights_outlined),
            title: Text(l10n.settingsAiQuality),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.go('/settings/ai-quality'),
          ),
          ListTile(
            key: const Key('settings-ai'),
            leading: const Icon(Icons.smart_toy_outlined),
            title: Text(l10n.settingsAi),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.go('/settings/ai'),
          ),
        ],
      ),
    );
  }
}

class _ThemeButton extends ConsumerWidget {
  const _ThemeButton({
    required this.mode,
    required this.label,
    required this.current,
  });

  final ThemeMode mode;
  final String label;
  final ThemeMode current;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ChoiceChip(
      key: Key('settings-theme-${mode.name}'),
      label: Text(label),
      selected: current == mode,
      onSelected: (_) => ref.read(themeModeSetterProvider)(mode),
    );
  }
}
