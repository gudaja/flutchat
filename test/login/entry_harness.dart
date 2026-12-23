import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/external_login/external_login_cubit.dart';
import 'package:flutchat/src/external_login/external_login_factory.dart';
import 'package:flutchat/src/login/entry_settings_cubit.dart';
import 'package:flutchat/src/login/login_cubit.dart';
import 'package:flutchat/src/server/server_cubit.dart';
import 'package:flutchat/src/server/tls/certificate_trust.dart';
import 'package:flutchat/src/session/session_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import '../helpers/external_login_fakes.dart';
import '../helpers/fakes.dart';

/// Cubity ekranów wejścia z atrapą serwera.
///
/// Ustawienia publiczne serwera ([settings]) i lista usług logowania przychodzą dopiero po
/// [loadSettings]; bez tego karta logowania nie ma linków ani przycisków usług.
final class EntryDeps {
  EntryDeps({
    ServerInfo? server,
    Uri? initialServer,
    ServerSettings? settings,
    bool webAuthSupported = true,
    CertificateTrust? trust,
    this.onSession,
  }) : api = MockServerApi(),
       authenticator = FakeWebAuthenticator(isSupported: webAuthSupported) {
    // Testy ekranów wejścia nie muszą same rejestrować `Uri` dla `any()`.
    registerFallbackValue(Uri());
    when(() => api.publicSettings(any()))
        .thenAnswer((_) async => settings ?? const ServerSettings({}));
    when(rest.logout).thenAnswer((_) async {});
    session = SessionCubit(
      store: MemorySessionStore(),
      accountFactory: FakeAccounts().call,
    );
    this.server = ServerCubit(api, initialServer: initialServer, trust: trust);
    final baseUrl = (server ?? testServer).baseUrl;
    login = LoginCubit(api, baseUrl: baseUrl, onSession: (_) async => true);
    this.settings = EntrySettingsCubit(api, baseUrl: baseUrl);
    external = externalLogin.create(
      baseUrl: baseUrl,
      onSession: (session) async {
        opened.add(session);
        return await onSession?.call(session) ?? true;
      },
    );
  }

  final MockServerApi api;
  final externalApi = FakeExternalAuthApi();
  final FakeWebAuthenticator authenticator;
  final rest = MockRestApi();
  late final SessionCubit session;
  late final ServerCubit server;
  late final LoginCubit login;
  late final EntrySettingsCubit settings;
  late final ExternalLoginCubit external;

  /// Wynik otwarcia sesji z logowania zewnętrznego (domyślnie udane).
  final Future<bool> Function(Session session)? onSession;

  /// Sesje otwarte przez logowanie zewnętrzne.
  final opened = <Session>[];

  /// Fabryka z atrapami serwera, okna logowania i klienta REST.
  ExternalLoginFactory get externalLogin => ExternalLoginFactory(
    api: externalApi,
    authenticator: authenticator,
    restFor: (_) => rest,
  );

  Future<void> loadSettings() => settings.load();

  Future<void> close() async {
    await external.close();
    await settings.close();
    await login.close();
    await server.close();
    await session.close();
  }
}

/// Cubity ekranów wejścia nad [child].
Widget entryProviders(EntryDeps deps, Widget child) => MultiBlocProvider(
  providers: [
    BlocProvider.value(value: deps.session),
    BlocProvider.value(value: deps.server),
    BlocProvider.value(value: deps.login),
    BlocProvider.value(value: deps.settings),
    BlocProvider.value(value: deps.external),
  ],
  child: child,
);

/// Aplikacja testowa z motywem i polskim językiem.
/// [direction] wymusza kierunek interfejsu (bez tłumaczeń od prawej do lewej).
Widget testApp(Widget home, {RcThemeBundle? theme, TextDirection? direction}) =>
    MaterialApp(
      debugShowCheckedModeBanner: false,
      builder: direction == null
          ? null
          : (context, child) =>
                Directionality(textDirection: direction, child: child!),
      theme: buildThemeData(theme ?? RcThemes.light()),
      themeAnimationDuration: Duration.zero,
      locale: const Locale('pl'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      home: home,
    );

/// Aplikacja testowa z cubitami ekranów wejścia nad [home].
Widget entryApp(EntryDeps deps, Widget home, {RcThemeBundle? theme}) =>
    entryProviders(deps, testApp(home, theme: theme));

/// Ustawia rozmiar okna i skalę tekstu na czas testu.
void setView(WidgetTester tester, Size size, {double textScale = 1}) {
  tester.view
    ..devicePixelRatio = 1
    ..physicalSize = size;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

/// Pole tekstowe ekranu z etykietą [label] (etykieta [RcTextField] leży nad polem).
Finder entryField(String label) => find.descendant(
  of: find.byWidgetPredicate((w) => w is RcTextField && w.label == label),
  matching: find.byType(TextField),
);

/// Czy fokus jest w [finder] albo w jego potomku.
bool hasFocusWithin(Finder finder) => find
    .descendant(
      of: finder,
      matching: find.byElementPredicate(
        (element) => element == FocusManager.instance.primaryFocus?.context,
      ),
      matchRoot: true,
    )
    .evaluate()
    .isNotEmpty;
