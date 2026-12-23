import 'package:flutchat/src/app/account_services.dart';
import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/app/router.dart';
import 'package:flutchat/src/app/routes.dart';
import 'package:flutchat/src/app/theme.dart';
import 'package:flutchat/src/notifications/app_notifications.dart';
import 'package:flutchat/src/notifications/popup_tracker.dart';
import 'package:flutchat/src/notifications/unread_badge.dart';
import 'package:flutchat/src/server/server_cubit.dart';
import 'package:flutchat/src/session/account.dart';
import 'package:flutchat/src/session/session_cubit.dart';
import 'package:flutchat/src/settings/settings_cubit.dart';
import 'package:flutchat/src/storage/settings_store.dart';
import 'package:flutter/foundation.dart';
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
    this.notifications,
    this.autoAway = true,
  });

  final RcServerApi serverApi;
  final SessionStore sessionStore;
  final SettingsStore settingsStore;
  final AccountFactory accountFactory;

  /// Powiadomienia, licznik i okno; null: bez nich (testy).
  final AppNotifications? notifications;

  /// Automatyczny status „zaraz wracam” po bezczynności.
  final bool autoAway;
}

class FlutchatApp extends StatefulWidget {
  const FlutchatApp({
    required this.dependencies,
    this.initialLocation = Routes.rooms,
    super.key,
  });

  final AppDependencies dependencies;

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
  final _popups = PopupTracker();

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
      observers: [_popups],
    );
    _session.restore();
  }

  @override
  void dispose() {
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
    ],
    child: MultiBlocProvider(
      providers: [
        BlocProvider.value(value: _settings),
        BlocProvider.value(value: _server),
        BlocProvider.value(value: _session),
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
              previous.languageCode != current.languageCode ||
              previous.fontScale != current.fontScale,
          builder: (context, settings) => ValueListenableBuilder(
            valueListenable:
                widget.dependencies.notifications?.badges ?? const _NoUnread(),
            builder: (context, unread, _) => _app(context, settings, unread),
          ),
        ),
      ),
    ),
  );

  Widget _app(
    BuildContext context,
    AppSettings settings,
    UnreadSummary unread,
  ) {
    final themes = themesFor(settings.themeMode, fontScale: settings.fontScale);
    final language = settings.languageCode;
    final deps = widget.dependencies;
    return MaterialApp.router(
      onGenerateTitle: (context) => unreadTitle(context.l10n.appTitle, unread),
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
      builder: (context, child) {
        final media = MediaQuery.of(context);
        final notifications = deps.notifications;
        notifications?.setTexts(notificationTexts(context.l10n));
        return MediaQuery(
          data: media.copyWith(
            textScaler: scaledTextScaler(media.textScaler, settings.fontScale),
          ),
          child: BlocBuilder<SessionCubit, SessionState>(
            buildWhen: (previous, current) =>
                !identical(previous.account, current.account),
            builder: (context, session) {
              final account = session.account;
              final content = child ?? const SizedBox.shrink();
              if (account == null) return content;
              return AccountServices(
                key: ObjectKey(account),
                account: account,
                router: _router,
                settingsStore: deps.settingsStore,
                notifications: notifications,
                autoAway: deps.autoAway,
                popups: _popups.open,
                child: content,
              );
            },
          ),
        );
      },
    );
  }
}

/// Licznik bez powiadomień (zawsze pusty).
class _NoUnread extends ValueListenable<UnreadSummary> {
  const _NoUnread();

  @override
  UnreadSummary get value => UnreadSummary.none;

  @override
  void addListener(VoidCallback listener) {}

  @override
  void removeListener(VoidCallback listener) {}
}
