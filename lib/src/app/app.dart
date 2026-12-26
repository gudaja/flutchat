import 'dart:async';

import 'package:flutchat/src/account_access/invite_flow.dart';
import 'package:flutchat/src/app/account_services.dart';
import 'package:flutchat/src/app/account_switcher.dart';
import 'package:flutchat/src/app/debug_direction.dart';
import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/app/reduced_motion.dart';
import 'package:flutchat/src/app/router.dart';
import 'package:flutchat/src/app/routes.dart';
import 'package:flutchat/src/app/system_bars.dart';
import 'package:flutchat/src/app/theme.dart';
import 'package:flutchat/src/app_lock/app_lock_controller.dart';
import 'package:flutchat/src/app_lock/app_lock_gate.dart';
import 'package:flutchat/src/external_login/external_login_factory.dart';
import 'package:flutchat/src/links/link_hub.dart';
import 'package:flutchat/src/links/system_links.dart';
import 'package:flutchat/src/media/capture_recovery.dart';
import 'package:flutchat/src/media/dialog_titles.dart';
import 'package:flutchat/src/notifications/app_notifications.dart';
import 'package:flutchat/src/notifications/notification_models.dart';
import 'package:flutchat/src/notifications/popup_tracker.dart';
import 'package:flutchat/src/notifications/unread_badge.dart';
import 'package:flutchat/src/server/server_cubit.dart';
import 'package:flutchat/src/server/tls/certificate_prompt.dart';
import 'package:flutchat/src/server/tls/certificate_trust.dart';
import 'package:flutchat/src/session/account.dart';
import 'package:flutchat/src/session/database_encryption.dart';
import 'package:flutchat/src/session/database_problem_gate.dart';
import 'package:flutchat/src/session/session_cubit.dart';
import 'package:flutchat/src/settings/media_auto_download_scope.dart';
import 'package:flutchat/src/settings/settings_cubit.dart';
import 'package:flutchat/src/share_in/share_in.dart';
import 'package:flutchat/src/share_in/share_inbox.dart';
import 'package:flutchat/src/storage/settings_store.dart';
import 'package:flutchat/src/voice/voice_files.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

/// Zależności aplikacji, wyłącznie przez interfejsy; składa je `main`, a testy podają atrapy.
final class AppDependencies {
  const AppDependencies({
    required this.serverApi,
    required this.sessionStore,
    required this.settingsStore,
    required this.accountFactory,
    this.notifications,
    this.autoAway = true,
    this.certificateTrust,
    this.appLock,
    this.onSessionsRead,
    this.databaseEncryption,
  });

  final RcServerApi serverApi;
  final SessionStore sessionStore;
  final SettingsStore settingsStore;
  final AccountFactory accountFactory;

  /// Powiadomienia, licznik i okno; null: bez nich (testy).
  final AppNotifications? notifications;

  /// Automatyczny status „zaraz wracam” po bezczynności.
  final bool autoAway;

  /// Zaufanie do certyfikatów serwerów (KS-13); null: bez okien zgody (testy, przeglądarka).
  final CertificateTrust? certificateTrust;

  /// Blokada aplikacji kodem PIN (PRF-08); null: bez blokady (testy).
  final AppLockController? appLock;

  /// Po odczycie zapamiętanych sesji przy starcie (`SessionCubit`); null: nic (testy).
  final Future<void> Function(Set<String> accountKeys)? onSessionsRead;

  /// Szyfrowanie baz kont (F-09); null: bez niego (testy, przeglądarka).
  final DatabaseEncryption? databaseEncryption;
}

class FlutchatApp extends StatefulWidget {
  const FlutchatApp({
    required this.dependencies,
    this.initialLocation = Routes.rooms,
    this.externalLogin = const ExternalLoginFactory(),
    this.links,
    this.shareInbox,
    super.key,
  });

  final AppDependencies dependencies;

  /// Udostępnienia z innych aplikacji (SYS-05, Android); `main` tworzy skrzynkę przed
  /// `runApp`. Null: bez udostępniania (testy, inne platformy).
  final ShareInbox? shareInbox;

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
  late final AccountSwitcher _switcher;
  late final GoRouter _router;
  final _popups = PopupTracker();

  /// Serwer zalogowanego konta: po wylogowaniu logowanie wraca na niego.
  Uri? _signedInServer;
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
      trust: deps.certificateTrust,
    );
    _session = SessionCubit(
      store: deps.sessionStore,
      accountFactory: deps.accountFactory,
      preferredAccount: _settings.state.lastAccount,
      onAccountChanged: _settings.rememberAccount,
      order: _settings.state.accountOrder,
      onOrderChanged: _settings.rememberAccountOrder,
      // Nagrania przerwane wylogowaniem; trwające (też w drugiej kopii) zostają.
      onLoggedOut: (_) => unawaited(sweepVoiceTemp()),
      onSessionsRead: deps.onSessionsRead,
    );
    _switcher = AccountSwitcher(
      session: _session,
      server: _server,
      store: deps.settingsStore,
    );
    _router = createRouter(
      session: _session,
      server: _server,
      initialLocation: widget.initialLocation,
      observers: [_popups],
      lastLocation: _switcher.lastLocation,
      onCancelEntry: _switcher.cancelAdding,
    );
    _switcher.attach(_router);
    _session.restore();
    // Koniec z zasobnika: baza i połączenie konta zamykają się przed końcem procesu.
    deps.notifications?.closeAccounts = _session.close;
    // Zdjęcie odzyskane po zamknięciu aplikacji w czasie pracy aparatu (MED-10): jego
    // konto i pokój, gdy konto jest już otwarte.
    CaptureRecovery.shared?.addListener(_openRecoveredCapture);
    _captureSessions = _session.stream.listen((_) => _openRecoveredCapture());
  }

  StreamSubscription<SessionState>? _captureSessions;
  CaptureTarget? _openedCapture;

  void _openRecoveredCapture() {
    final target = CaptureRecovery.shared?.pending?.target;
    if (target == null || target == _openedCapture) return;
    final entry = _session.state.entry(target.accountKey);
    if (entry == null || entry.status != AccountEntryStatus.open) return;
    _openedCapture = target;
    _whenUnlocked(
      () => _switcher.open(
        target.accountKey,
        notificationLocation(
          NotificationTarget(
            accountKey: target.accountKey,
            rid: target.rid,
            threadId: target.threadId,
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    CaptureRecovery.shared?.removeListener(_openRecoveredCapture);
    unawaited(_captureSessions?.cancel());
    if (widget.links == null) unawaited(_links.close());
    _switcher.detach();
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
      RepositoryProvider.value(value: _switcher),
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
        // Po odrzuceniu tokenu i po wylogowaniu wracamy do logowania na tym samym serwerze
        // (po przywróceniu sesji serwer nie był jeszcze sprawdzany).
        listenWhen: (previous, current) =>
            previous.status != current.status ||
            previous.activeKey != current.activeKey ||
            previous.accounts.length != current.accounts.length,
        listener: (context, state) {
          _forgetRemoved(state);
          final Uri? server;
          switch (state.status) {
            case SessionStatus.loggedIn:
              _signedInServer = state.account?.session.baseUrl;
              return;
            case SessionStatus.tokenRejected:
              server = state.rejected?.baseUrl;
            case SessionStatus.loggedOut:
              server = _signedInServer;
            case SessionStatus.restoring:
              return;
          }
          _signedInServer = null;
          final ready = _server.state;
          if (server == null ||
              (ready.status == ServerStatus.ready &&
                  ready.server?.baseUrl == server)) {
            return;
          }
          unawaited(_server.check(server.toString()));
        },
        // Motyw serwera aktywnego konta (THM-04) ma pierwszeństwo przed globalnym.
        child: BlocSelector<SessionCubit, SessionState, Uri?>(
          selector: (state) =>
              state.entry(state.activeKey ?? '')?.session.baseUrl,
          builder: (context, server) => BlocBuilder<SettingsCubit, AppSettings>(
            buildWhen: (previous, current) =>
                previous.themeFor(server) != current.themeFor(server) ||
                previous.customThemeFor(server) !=
                    current.customThemeFor(server) ||
                previous.languageCode != current.languageCode ||
                previous.fontScale != current.fontScale,
            builder: (context, settings) => _app(context, settings, server),
          ),
        ),
      ),
    ),
  );

  /// Konta, które zniknęły z listy (wylogowane): ich kolejność, wyciszenie i ostatni adres.
  final _known = <String>{};
  void _forgetRemoved(SessionState state) {
    final keys = {for (final entry in state.accounts) entry.key};
    for (final key in _known.difference(keys)) {
      // Odrzucony token zostaje na liście; tu tylko konta naprawdę usunięte.
      unawaited(_settings.forgetAccount(key));
      _switcher.forget(key);
    }
    _known
      ..clear()
      ..addAll(keys);
  }

  /// Okno zgody, gdy serwer zalogowanego konta pokaże niezaufany certyfikat (KS-13).
  Widget _certificates(Widget child) {
    final trust = widget.dependencies.certificateTrust;
    if (trust == null) return child;
    return CertificatePrompt(
      trust: trust,
      knownServers: () => {
        for (final entry in _session.state.accounts)
          hostPortOf(entry.session.baseUrl),
      },
      dialogContext: () => _router.routerDelegate.navigatorKey.currentContext,
      child: child,
    );
  }

  /// Blokada kodem PIN zakrywa wszystko pod sobą, także okna i banery (PRF-08).
  Widget _locked(Widget child) {
    final lock = widget.dependencies.appLock;
    return lock == null
        ? child
        : AppLockGate(
            controller: lock,
            sessionStore: widget.dependencies.sessionStore,
            child: child,
          );
  }

  /// Konta, których bazy nie da się otworzyć z braku klucza (F-09): ekran z decyzją pod
  /// blokadą kodem PIN, nad resztą aplikacji.
  Widget _databaseProblems(Widget child) {
    final encryption = widget.dependencies.databaseEncryption;
    return encryption == null
        ? child
        : DatabaseProblemGate(encryption: encryption, child: child);
  }

  /// Okno udostępniania dla treści z innych aplikacji (SYS-05).
  Widget _sharing(Widget child) {
    final inbox = widget.shareInbox;
    if (inbox == null) return child;
    return ShareIn(
      inbox: inbox,
      router: _router,
      onOpen: _switcher.open,
      child: child,
    );
  }

  void _whenUnlocked(VoidCallback action) {
    final lock = widget.dependencies.appLock;
    lock == null ? action() : lock.whenUnlocked(action);
  }

  Widget _app(BuildContext context, AppSettings settings, Uri? server) {
    final themes = themesFor(
      settings.themeFor(server),
      fontScale: settings.fontScale,
      custom: settings.customThemeFor(server),
    );
    final language = settings.languageCode;
    final deps = widget.dependencies;
    final still = MediaQuery.disableAnimationsOf(context);
    return MaterialApp.router(
      onGenerateTitle: (context) => context.l10n.appTitle,
      theme: reduceMotion(themes.theme, disableAnimations: still),
      darkTheme: reduceMotion(themes.darkTheme, disableAnimations: still),
      highContrastTheme: reduceMotion(
        themes.highContrastTheme,
        disableAnimations: still,
      ),
      themeMode: themes.themeMode,
      themeAnimationDuration: still ? Duration.zero : kThemeAnimationDuration,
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
        notifications?.setLanguage(context.l10n);
        DialogTitles.update(context.l10n);
        final content = MediaQuery(
          data: media.copyWith(
            textScaler: scaledTextScaler(media.textScaler, settings.fontScale),
          ),
          // Linux nie ogłasza obszarów na żywo sam (A11Y-01).
          child: RcLiveRegionAnnouncer(
            child: _locked(
              _databaseProblems(
                DebugDirection(
                  child: SystemLinks(
                    hub: _links,
                    router: _router,
                    sessionStore: deps.sessionStore,
                    child: _sharing(
                      AccountServices(
                        router: _router,
                        settingsStore: deps.settingsStore,
                        notifications: notifications,
                        autoAway: deps.autoAway,
                        popups: _popups.open,
                        // Kliknięte powiadomienie czeka na odblokowanie.
                        onOpenTarget: (target) => _whenUnlocked(
                          () => _switcher.open(
                            target.accountKey,
                            notificationLocation(target),
                          ),
                        ),
                        child: MediaAutoDownloadScope(
                          child: _certificates(
                            child ?? const SizedBox.shrink(),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        // Ikony paska stanu na tle ekranu; górny pasek listy ma własne (ciemny nagłówek).
        final app = AnnotatedRegion<SystemUiOverlayStyle>(
          value: statusBarOver(Theme.of(context).brightness),
          child: content,
        );
        if (notifications == null) return app;
        // Licznik w tytule tylko tutaj: przebudowa całej aplikacji przy każdej nowej
        // wiadomości tworzyłaby motyw od nowa, a z nim wszystkie widoki.
        return ValueListenableBuilder(
          valueListenable: notifications.badges,
          builder: (context, unread, child) => Title(
            title: unreadTitle(context.l10n.appTitle, unread),
            color: Theme.of(context).primaryColor,
            child: child!,
          ),
          child: app,
        );
      },
    );
  }
}
