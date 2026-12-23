import 'dart:async';

import 'package:flutchat/l10n/generated/app_localizations.g.dart';
import 'package:flutchat/src/app/account_services.dart';
import 'package:flutchat/src/notifications/app_notifications.dart';
import 'package:flutchat/src/notifications/notification_platform.dart';
import 'package:flutchat/src/preferences/appearance_sync.dart';
import 'package:flutchat/src/preferences/preferences_page.dart';
import 'package:flutchat/src/preferences/theme_editor_page.dart';
import 'package:flutchat/src/session/account.dart';
import 'package:flutchat/src/session/session_cubit.dart';
import 'package:flutchat/src/settings/settings_cubit.dart';
import 'package:flutchat/src/storage/settings_store.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/fakes.dart';
import '../helpers/notification_fakes.dart';

/// Konto, ustawienia urządzenia i powiadomienia dla strony preferencji.
class PreferencesDeps {
  final accounts = FakeAccounts();
  final platform = FakeNotificationPlatform(
    permission: NotificationPermission.notDetermined,
  );
  late final SessionCubit session;
  late final SettingsStore store;
  late final SettingsCubit settings;
  late final AppNotifications notifications;
  late final AppearanceSync appearance;

  Account get account => session.state.account!;

  /// Wywoływane w teście (strefa testu widżetów), jak w innych harnessach.
  Future<void> start() async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    store = SettingsStore(prefs);
    settings = SettingsCubit(store);
    notifications = AppNotifications(platform: platform, prefs: prefs);
    await notifications.hub.initialize();
    session = SessionCubit(
      store: MemorySessionStore([testSession()]),
      accountFactory: accounts.call,
    );
    await session.restore();
    appearance = AppearanceSync(
      preferences: account.preferences,
      settings: settings,
      store: store,
      accountKey: 'konto',
    );
    // Bez czekania: przyszłości ze strefy testu widżetów nie skończą się po teście.
    addTearDown(() {
      unawaited(appearance.close());
      unawaited(settings.close());
    });
  }
}

/// Strona preferencji w aplikacji z motywem [theme].
Widget preferencesApp(
  PreferencesDeps deps, {
  RcThemeBundle? theme,
  ThemeFiles? files,
}) => ThemeFilesScope(
  files: files ?? const PlatformThemeFiles(),
  child: MultiBlocProvider(
    providers: [
      BlocProvider.value(value: deps.session),
      BlocProvider.value(value: deps.settings),
    ],
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: buildThemeData(theme ?? RcThemes.light()),
      themeAnimationDuration: Duration.zero,
      locale: const Locale('pl'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      home: AccountServicesScope(
        appearance: deps.appearance,
        notifications: deps.notifications,
        center: null,
        child: const Scaffold(body: PreferencesPage()),
      ),
    ),
  ),
);
