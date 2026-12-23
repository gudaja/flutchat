import 'dart:async';

import 'package:flutchat/src/app/room_not_found.dart';
import 'package:flutchat/src/app/routes.dart';
import 'package:flutchat/src/app/start_page.dart';
import 'package:flutchat/src/catalog/catalog_page.dart';
import 'package:flutchat/src/directory/new_chat_dialog.dart';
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
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Nawigacja aplikacji; przekierowania liczy [sessionRedirect] przy każdej zmianie sesji
/// albo serwera.
GoRouter createRouter({
  required SessionCubit session,
  required ServerCubit server,
  String initialLocation = Routes.rooms,
  List<NavigatorObserver> observers = const [],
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
  );
}

GoRouter _router({
  required SessionCubit session,
  required ServerCubit server,
  required String initialLocation,
  required List<NavigatorObserver> observers,
  required AccountLeaveGuard accountGuard,
  required ExitCallback leaveAccountPage,
}) => GoRouter(
  initialLocation: initialLocation,
  observers: observers,
  refreshListenable: _CubitsListenable([session, server]),
  // Nieznany adres (na web wpisany albo z cudzego linku): lista pokoi zamiast surowego ekranu
  // błędu go_router; przekierowanie sesji prowadzi dalej, gdy nie ma konta.
  onException: (_, _, router) => router.go(Routes.rooms),
  redirect: (context, state) => sessionRedirect(
    status: session.state.status,
    serverReady: server.state.status == ServerStatus.ready,
    location: state.uri,
  ),
  routes: [
    GoRoute(path: '/', redirect: (_, _) => Routes.rooms),
    GoRoute(path: Routes.start, builder: (_, _) => const StartPage()),
    GoRoute(path: Routes.server, builder: (_, _) => const ServerPage()),
    GoRoute(path: Routes.login, builder: entry_routes.login),
    GoRoute(path: Routes.register, builder: entry_routes.register),
    GoRoute(path: Routes.passwordReset, builder: entry_routes.passwordReset),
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
        accountPage: AccountPage.of(state.uri.path),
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
