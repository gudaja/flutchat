import 'dart:async';

import 'package:flutchat/l10n/generated/app_localizations.g.dart';
import 'package:flutchat/src/app/theme.dart';
import 'package:flutchat/src/settings/settings_cubit.dart';
import 'package:flutchat/src/settings/settings_dialog.dart';
import 'package:flutchat/src/storage/settings_store.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('okno działa po zniknięciu widżetu, który je otworzył', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final settings = SettingsCubit(
      SettingsStore(await SharedPreferences.getInstance()),
    );
    addTearDown(settings.close);
    final opener = GlobalKey<_OpenerState>();
    await tester.pumpWidget(
      BlocProvider.value(
        value: settings,
        child: BlocBuilder<SettingsCubit, AppSettings>(
          builder: (context, state) => MaterialApp(
            theme: themesFor(
              state.themeMode,
              platform: TargetPlatform.linux,
            ).theme,
            locale: const Locale('pl'),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: const [
              AppLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            home: _Opener(key: opener),
          ),
        ),
      ),
    );

    opener.currentState!.open();
    await tester.pumpAndSettle();
    expect(find.byType(SettingsDialog), findsOneWidget);

    // Zmiana motywu przebudowuje okno; kontekst, z którego je otwarto, już nie istnieje.
    await tester.tap(find.text('Ciemny'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Czarny'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(settings.state.themeMode, AppThemeMode.black);
    expect(find.byType(SettingsDialog), findsOneWidget);
  });
}

/// Przycisk, który znika zaraz po otwarciu okna.
class _Opener extends StatefulWidget {
  const _Opener({super.key});

  @override
  State<_Opener> createState() => _OpenerState();
}

class _OpenerState extends State<_Opener> {
  bool _shown = true;
  BuildContext? _buttonContext;

  void open() {
    unawaited(showSettingsDialog(_buttonContext!));
    setState(() => _shown = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: _shown
        ? Builder(
            builder: (context) {
              _buttonContext = context;
              return const SizedBox.expand();
            },
          )
        : const SizedBox.shrink(),
  );
}
