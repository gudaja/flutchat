import 'dart:async';

import 'package:flutchat/src/account_access/invite_flow.dart';
import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/app/router.dart';
import 'package:flutchat/src/app/routes.dart';
import 'package:flutchat/src/app/theme.dart';
import 'package:flutchat/src/external_login/external_login_factory.dart';
import 'package:flutchat/src/links/link_hub.dart';
import 'package:flutchat/src/links/system_links.dart';
import 'package:flutchat/src/server/server_cubit.dart';
import 'package:flutchat/src/session/account.dart';
import 'package:flutchat/src/session/session_cubit.dart';
import 'package:flutchat/src/settings/settings_cubit.dart';
import 'package:flutchat/src/storage/settings_store.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

/// Zależności aplikacji, wyłącznie przez interfejsy; składa je `main`, a testy podają atrapy.
final class AppDependencies {
  const AppDependencies({
    required this.serverApi,
    required this.sessionStore,
    required this.settingsStore,
    required this.accountFactory,
  });

  final RcServerApi serverApi;
  final SessionStore sessionStore;
  final SettingsStore settingsStore;
  final AccountFactory accountFactory;
}

class FlutchatApp extends StatefulWidget {
  const FlutchatApp({
    required this.dependencies,
    this.initialLocation = Routes.rooms,
    this.externalLogin = const ExternalLoginFactory(),
    this.links,
    super.key,
  });

  final AppDependencies dependencies;

  /// Logowanie przez usługi zewnętrzne (f9-ekrany-wejscia); testy podają atrapy.
  final ExternalLoginFactory externalLogin;

  /// Linki systemowe (f9-ekrany-wejscia); `main` tworzy je przed `runApp`, żeby nie zgubić
  /// linku z zimnego startu. Null: własna kolejka bez źródła (testy).
  final LinkHub? links;

  /// Początkowy adres (poza web, gdzie decyduje pasek adresu).
  final String initialLocation;

  @override
  State<FlutchatApp> createState() => _FlutchatAppState();
}

class _FlutchatAppState extends State<FlutchatApp> {
  late final SettingsCubit _settings;
  late final ServerCubit _server;
  late final SessionCubit _session;
  late final GoRouter _router;
  late final LinkHub _links = widget.links ?? LinkHub();

  @override
  void initState() {
    super.initState();
    final deps = widget.dependencies;
    _settings = SettingsCubit(deps.settingsStore);
    _server = ServerCubit(
      deps.serverApi,
      initialServer: _settings.state.lastServer,
      onServerReady: _settings.rememberServer,
    );
    _session = SessionCubit(
      store: deps.sessionStore,
      accountFactory: deps.accountFactory,
      preferredAccount: _settings.state.lastAccount,
      onAccountChanged: _settings.rememberAccount,
    );
    _router = createRouter(
      session: _session,
      server: _server,
      initialLocation: widget.initialLocation,
    );
    _session.restore();
  }

  @override
  void dispose() {
    if (widget.links == null) unawaited(_links.close());
    _router.dispose();
    _session.close();
    _server.close();
    _settings.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MultiRepositoryProvider(
    providers: [
      RepositoryProvider<RcServerApi>.value(
        value: widget.dependencies.serverApi,
      ),
      RepositoryProvider.value(value: widget.externalLogin),
      RepositoryProvider.value(value: _links),
    ],
    child: MultiBlocProvider(
      providers: [
        BlocProvider.value(value: _settings),
        BlocProvider.value(value: _server),
        BlocProvider.value(value: _session),
        BlocProvider(
          create: (_) => InviteFlow(api: widget.dependencies.serverApi),
        ),
      ],
      child: BlocListener<SessionCubit, SessionState>(
        // Po odrzuceniu tokenu wracamy do logowania na tym samym serwerze.
        listenWhen: (previous, current) =>
            current.status == SessionStatus.tokenRejected &&
            previous.status != SessionStatus.tokenRejected,
        listener: (context, state) {
          final rejected = state.rejected;
          if (rejected != null) _server.check(rejected.baseUrl.toString());
        },
        child: BlocBuilder<SettingsCubit, AppSettings>(
          buildWhen: (previous, current) =>
              previous.themeMode != current.themeMode ||
              previous.languageCode != current.languageCode,
          builder: (context, settings) {
            final themes = themesFor(settings.themeMode);
            final language = settings.languageCode;
            return MaterialApp.router(
              onGenerateTitle: (context) => context.l10n.appTitle,
              theme: themes.theme,
              darkTheme: themes.darkTheme,
              highContrastTheme: themes.highContrastTheme,
              themeMode: themes.themeMode,
              themeAnimationDuration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : kThemeAnimationDuration,
              locale: language == null ? null : Locale(language),
              supportedLocales: AppLocalizations.supportedLocales,
              localizationsDelegates: const [
                AppLocalizations.delegate,
                ...GlobalMaterialLocalizations.delegates,
              ],
              routerConfig: _router,
              builder: (context, child) => SystemLinks(
                hub: _links,
                router: _router,
                sessionStore: widget.dependencies.sessionStore,
                child: child ?? const SizedBox.shrink(),
              ),
            );
          },
        ),
      ),
    ),
  );
}
