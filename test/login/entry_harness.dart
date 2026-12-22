import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/login/login_cubit.dart';
import 'package:flutchat/src/server/server_cubit.dart';
import 'package:flutchat/src/session/session_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import '../helpers/fakes.dart';

/// Cubity ekranów wejścia z atrapą serwera.
final class EntryDeps {
  EntryDeps({ServerInfo? server, Uri? initialServer}) : api = MockServerApi() {
    session = SessionCubit(
      store: MemorySessionStore(),
      accountFactory: FakeAccounts().call,
    );
    this.server = ServerCubit(api, initialServer: initialServer);
    login = LoginCubit(
      api,
      baseUrl: (server ?? testServer).baseUrl,
      onSession: (_) async => true,
    );
  }

  final MockServerApi api;
  late final SessionCubit session;
  late final ServerCubit server;
  late final LoginCubit login;

  Future<void> close() async {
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
  ],
  child: child,
);

/// Aplikacja testowa z motywem i polskim językiem.
Widget testApp(Widget home, {RcThemeBundle? theme}) => MaterialApp(
  debugShowCheckedModeBanner: false,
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
