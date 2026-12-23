import 'package:flutchat/src/account_access/invite_flow.dart';
import 'package:flutchat/src/account_access/invite_page.dart';
import 'package:flutchat/src/account_access/password_reset_page.dart';
import 'package:flutchat/src/account_access/registration_page.dart';
import 'package:flutchat/src/app/routes.dart';
import 'package:flutchat/src/login/login_page.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

// Strony ekranów wejścia dla routera (f9-ekrany-wejscia). Adres powrotu po wejściu na konto
// ([Routes.nextParam]) przechodzi między logowaniem, rejestracją i resetem hasła.

/// Ten sam adres powrotu w kolejnej ścieżce ekranów wejścia.
String _keepNext(
  GoRouterState state,
  String path, [
  Map<String, String>? query,
]) {
  final next = state.uri.queryParameters[Routes.nextParam];
  final params = {...?query, Routes.nextParam: ?next};
  return Uri(
    path: path,
    queryParameters: params.isEmpty ? null : params,
  ).toString();
}

Widget login(BuildContext context, GoRouterState state) => LoginPage(
  initialUser: state.uri.queryParameters[Routes.userParam],
  onRegister: () => context.go(_keepNext(state, Routes.register)),
  onResetPassword: () => context.go(_keepNext(state, Routes.passwordReset)),
);

/// Rejestracja z ekranu zaproszenia dostaje jego token jako sekret (tryb „tylko z sekretnym
/// adresem”) z [InviteFlow], nie z adresu: na web adres trafia do historii przeglądarki.
Widget register(BuildContext context, GoRouterState state) => RegistrationPage(
  secret: state.uri.queryParameters[Routes.nextParam] == Routes.invite
      ? context.read<InviteFlow>().state.accept?.state.link.token
      : null,
  onBack: () => context.go(_keepNext(state, Routes.login)),
  onSignIn: (user) =>
      context.go(_keepNext(state, Routes.login, {Routes.userParam: user})),
);

Widget passwordReset(BuildContext context, GoRouterState state) =>
    PasswordResetPage(onBack: () => context.go(_keepNext(state, Routes.login)));

/// Wejście na konto z ekranu zaproszenia wraca na niego ([InvitePage] dołącza sam).
final _backToInvite = {Routes.nextParam: Routes.invite};

Widget invite(BuildContext context, GoRouterState state) => InvitePage(
  onSignIn: () => context.go(
    Uri(path: Routes.login, queryParameters: _backToInvite).toString(),
  ),
  onRegister: (_) => context.go(
    Uri(path: Routes.register, queryParameters: _backToInvite).toString(),
  ),
  onJoined: (room) => context.go(Routes.room(room.rid)),
  onClose: () => context.go(Routes.rooms),
);
