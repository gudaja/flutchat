import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/settings/settings_cubit.dart';
import 'package:flutchat/src/storage/settings_store.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

/// Otwiera okno ustawień. Cubit jest odczytywany od razu: budowa okna trwa dłużej niż
/// [context], który mógł już zniknąć (np. przy zmianie motywu).
Future<void> showSettingsDialog(BuildContext context) {
  final settings = context.read<SettingsCubit>();
  return showDialog<void>(
    context: context,
    builder: (_) =>
        BlocProvider.value(value: settings, child: const SettingsDialog()),
  );
}

/// Motyw i język. Zmiana działa od razu i jest zapamiętywana.
class SettingsDialog extends StatelessWidget {
  const SettingsDialog({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final cubit = context.read<SettingsCubit>();
    final settings = context.watch<SettingsCubit>().state;
    final themeHeader = Theme.of(context).textTheme.titleSmall;
    return AlertDialog(
      title: Text(l10n.settingsTitle),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(l10n.settingsTheme, style: themeHeader),
          ),
          RadioGroup<AppThemeMode>(
            groupValue: settings.themeMode,
            onChanged: (mode) {
              if (mode != null) cubit.setThemeMode(mode);
            },
            child: Column(
              children: [
                for (final mode in AppThemeMode.values)
                  RadioListTile<AppThemeMode>(
                    value: mode,
                    title: Text(_themeName(l10n, mode)),
                  ),
              ],
            ),
          ),
          Semantics(
            header: true,
            child: Text(l10n.settingsLanguage, style: themeHeader),
          ),
          RadioGroup<String>(
            groupValue: settings.languageCode ?? '',
            onChanged: (code) =>
                cubit.setLanguage(code == null || code.isEmpty ? null : code),
            child: Column(
              children: [
                RadioListTile<String>(
                  value: '',
                  title: Text(l10n.languageSystem),
                ),
                RadioListTile<String>(
                  value: 'pl',
                  title: Text(l10n.languagePolish),
                ),
                RadioListTile<String>(
                  value: 'en',
                  title: Text(l10n.languageEnglish),
                ),
              ],
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.close),
        ),
      ],
    );
  }

  static String _themeName(AppLocalizations l10n, AppThemeMode mode) =>
      switch (mode) {
        AppThemeMode.system => l10n.themeSystem,
        AppThemeMode.light => l10n.themeLight,
        AppThemeMode.dark => l10n.themeDark,
        AppThemeMode.highContrast => l10n.themeHighContrast,
        AppThemeMode.black => l10n.themeBlack,
      };
}
