import 'dart:async';

import 'package:flutchat/src/about/about_page.dart';
import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/app/room_not_found.dart';
import 'package:flutchat/src/app/routes.dart';
import 'package:flutchat/src/app/start_page.dart';
import 'package:flutchat/src/catalog/catalog_page.dart';
import 'package:flutchat/src/directory/new_chat_dialog.dart';
import 'package:flutchat/src/local_search/device_history_page.dart';
import 'package:flutchat/src/local_search/local_search_page.dart';
import 'package:flutchat/src/login/entry_routes.dart' as entry_routes;
import 'package:flutchat/src/preferences/preferences_page.dart';
import 'package:flutchat/src/profile/account_nav.dart';
import 'package:flutchat/src/profile/profile_page.dart';
import 'package:flutchat/src/profile/security_page.dart';
import 'package:flutchat/src/room/room_page.dart';
import 'package:flutchat/src/room_create/create_dialogs.dart';
import 'package:flutchat/src/rooms/room_links.dart';
import 'package:flutchat/src/rooms/rooms_shell.dart';
import 'package:flutchat/src/server/server_cubit.dart';
import 'package:flutchat/src/server/server_page.dart';
import 'package:flutchat/src/session/session_cubit.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

/// Nawigacja aplikacji; przekierowania liczy [sessionRedirect] przy każdej zmianie sesji
/// albo serwera.
///
/// [lastLocation] podaje ostatni adres konta (powrót po wylogowaniu innego konta), a
/// [onCancelEntry] wraca z dodawania konta albo ponownego logowania do otwartego konta.
GoRouter createRouter({
  required SessionCubit session,
  required ServerCubit server,
  String initialLocation = Routes.rooms,
  List<NavigatorObserver> observers = const [],
  String? Function(String accountKey)? lastLocation,
  VoidCallback? onCancelEntry,
}) {
  // Strona konta z niezapisanymi zmianami pyta przed wyjściem; po wylogowaniu nie ma o co.
  final accountGuard = AccountLeaveGuard();
  FutureOr<bool> leaveAccountPage(BuildContext context, GoRouterState _) =>
      session.state.account == null ? true : accountGuard.confirmLeave(context);
  return _router(
    session: session,
    server: server,
    initialLocation: initialLocation,
    observers: observers,
    accountGuard: accountGuard,
    leaveAccountPage: leaveAccountPage,
    lastLocation: lastLocation,
    onCancelEntry: onCancelEntry ?? session.cancelAdding,
  );
}

/// Przekierowanie sesji, a przy zalogowaniu także konta z adresu (KS-06). Adres innego
/// otwartego konta przełącza na nie tutaj, w tym samym przejściu co zmiana ekranu.
String? _redirect(
  SessionCubit session,
  ServerCubit server,
  Uri location,
  String? Function(String accountKey)? lastLocation,
) {
  String? bySession() => sessionRedirect(
    status: session.state.status,
    serverReady: server.state.status == ServerStatus.ready,
    location: withoutForeignAccount(session.state, location),
    adding: session.state.adding,
  );
  final first = bySession();
  if (first != null || session.state.status != SessionStatus.loggedIn) {
    return first;
  }
  final route = accountRoute(
    state: session.state,
    location: location,
    lastLocation: lastLocation,
  );
  final activate = route.activate;
  if (activate == null) return route.redirect;
  session.activate(activate);
  // Konto z odrzuconym tokenem prowadzi do logowania.
  return bySession() ?? route.redirect;
}

/// Ekran wejścia z przyciskiem powrotu do kont, gdy jakieś konto jest otwarte (dodawanie
/// konta albo ponowne logowanie jednego z kilku).
Widget _entry(
  SessionCubit session,
  VoidCallback onCancel,
  Widget Function(BuildContext, GoRouterState) builder,
  BuildContext context,
  GoRouterState state,
) => _EntryWithCancel(
  session: session,
  onCancel: onCancel,
  child: builder(context, state),
);

GoRouter _router({
  required SessionCubit session,
  required ServerCubit server,
  required String initialLocation,
  required List<NavigatorObserver> observers,
  required AccountLeaveGuard accountGuard,
  required ExitCallback leaveAccountPage,
  required String? Function(String accountKey)? lastLocation,
  required VoidCallback onCancelEntry,
}) => GoRouter(
  initialLocation: initialLocation,
  observers: observers,
  refreshListenable: _CubitsListenable([session, server]),
  // Nieznany adres (na web wpisany albo z cudzego linku): lista pokoi zamiast surowego ekranu
  // błędu go_router; przekierowanie sesji prowadzi dalej, gdy nie ma konta.
  onException: (_, _, router) => router.go(Routes.rooms),
  redirect: (context, state) =>
      _redirect(session, server, state.uri, lastLocation),
  routes: [
    GoRoute(path: '/', redirect: (_, _) => Routes.rooms),
    GoRoute(path: Routes.start, builder: (_, _) => const StartPage()),
    for (final (path, builder) in [
      (Routes.server, (_, _) => const ServerPage()),
      (Routes.login, entry_routes.login),
      (Routes.register, entry_routes.register),
      (Routes.passwordReset, entry_routes.passwordReset),
    ])
      GoRoute(
        path: path,
        builder: (context, state) =>
            _entry(session, onCancelEntry, builder, context, state),
      ),
    GoRoute(path: Routes.invite, builder: entry_routes.invite),
    for (final (path, kind) in [
      (Routes.channelLinkPattern, RoomLinkKind.channel),
      (Routes.groupLinkPattern, RoomLinkKind.group),
      (Routes.directLinkPattern, RoomLinkKind.direct),
    ])
      GoRoute(
        path: path,
        redirect: (_, state) {
          final account = session.state.account;
          if (account == null) return Routes.rooms;
          return resolveRoomLink(
            account,
            kind,
            state.pathParameters['name'] ?? '',
            messageId: state.uri.queryParameters[Routes.messageParam],
          );
        },
      ),
    ShellRoute(
      builder: (context, state, child) => RoomsShell(
        selectedRid: state.pathParameters['rid'],
        home: state.uri.path == Routes.rooms,
        onNewChat: () => showNewChat(context),
        onCreate: showCreateMenu,
        directory: state.uri.path == Routes.directory,
        messageSearch: state.uri.path == Routes.messageSearch,
        accountPage: AccountPage.of(state.uri.path),
        accountParam: state.uri.queryParameters[Routes.accountParam],
        child: child,
      ),
      routes: [
        GoRoute(
          path: Routes.rooms,
          pageBuilder: (_, state) =>
              NoTransitionPage(key: state.pageKey, child: const RoomsHome()),
        ),
        GoRoute(
          path: Routes.roomNotFound,
          pageBuilder: (_, state) => NoTransitionPage(
            key: state.pageKey,
            child: const RoomNotFoundPage(),
          ),
        ),
        GoRoute(
          path: Routes.directory,
          pageBuilder: (_, state) =>
              NoTransitionPage(key: state.pageKey, child: const CatalogPage()),
        ),
        GoRoute(
          path: Routes.messageSearch,
          pageBuilder: (_, state) => NoTransitionPage(
            key: state.pageKey,
            child: LocalSearchPage(
              initialText: state.uri.queryParameters[Routes.searchParam],
            ),
          ),
        ),
        GoRoute(
          path: Routes.deviceHistory,
          pageBuilder: (_, state) => NoTransitionPage(
            key: state.pageKey,
            child: const DeviceHistoryPage(),
          ),
        ),
        GoRoute(
          path: Routes.profile,
          onExit: leaveAccountPage,
          pageBuilder: (_, state) => NoTransitionPage(
            key: state.pageKey,
            child: ProfilePage(leaveGuard: accountGuard),
          ),
        ),
        GoRoute(
          path: Routes.security,
          onExit: leaveAccountPage,
          pageBuilder: (_, state) => NoTransitionPage(
            key: state.pageKey,
            child: SecurityPage(leaveGuard: accountGuard),
          ),
        ),
        GoRoute(
          path: Routes.preferences,
          pageBuilder: (_, state) => NoTransitionPage(
            key: state.pageKey,
            child: const PreferencesPage(),
          ),
        ),
        GoRoute(
          path: Routes.about,
          pageBuilder: (_, state) =>
              NoTransitionPage(key: state.pageKey, child: const AboutPage()),
        ),
        for (final path in [
          Routes.roomPattern,
          Routes.roomPanelPattern,
          Routes.roomPanelParamPattern,
        ])
          GoRoute(path: path, pageBuilder: _roomPage),
      ],
    ),
  ],
);

/// Pokój z panelem i bez niego to ta sama strona (klucz z `rid`): otwarcie panelu nie
/// buduje osi ani pola pisania od nowa.
Page<void> _roomPage(BuildContext context, GoRouterState state) {
  final rid = state.pathParameters['rid'] ?? '';
  return NoTransitionPage(
    key: ValueKey('pokoj/$rid'),
    child: RoomPage(
      key: ValueKey(rid),
      rid: rid,
      panel: state.pathParameters['panel'],
      panelParam: state.pathParameters['param'],
      jumpTo: state.uri.queryParameters[Routes.messageParam],
    ),
  );
}

class _EntryWithCancel extends StatelessWidget {
  const _EntryWithCancel({
    required this.session,
    required this.onCancel,
    required this.child,
  });

  final SessionCubit session;
  final VoidCallback onCancel;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final cancellable = context.select<SessionCubit, bool>((cubit) {
      final state = cubit.state;
      return state.adding ||
          (state.status == SessionStatus.tokenRejected &&
              state.openAccounts.isNotEmpty);
    });
    if (!cancellable) return child;
    final m = RcMetrics.of(context);
    final label = context.l10n.accountsBackToAccounts;
    // Pasek nad ekranem, nie nakładka: ekran zaczyna się od komunikatów o sesji („Sesja
    // wygasła”), a przycisk leżał na ich ikonie.
    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): onCancel},
      child: Column(
        children: [
          ColoredBox(
            color: RcColors.of(context).surfaceTint,
            child: SafeArea(
              bottom: false,
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: Padding(
                  padding: EdgeInsets.all(m.spacing(8)),
                  child: RcTooltip(
                    message: label,
                    child: RcIconButton(
                      icon: RcDirectionalIcons.arrowBack,
                      semanticLabel: label,
                      onPressed: onCancel,
                    ),
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: MediaQuery.removePadding(
              context: context,
              removeTop: true,
              child: child,
            ),
          ),
        ],
      ),
    );
  }
}

/// Powiadamia router o każdej zmianie stanu podanych cubitów.
class _CubitsListenable extends ChangeNotifier {
  _CubitsListenable(List<BlocBase<Object?>> cubits) {
    for (final cubit in cubits) {
      _subscriptions.add(cubit.stream.listen((_) => notifyListeners()));
    }
  }

  final _subscriptions = <StreamSubscription<Object?>>[];

  @override
  void dispose() {
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    super.dispose();
  }
}
