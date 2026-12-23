import 'package:flutchat/src/account_access/password_reset_page.dart';
import 'package:flutchat/src/account_access/registration_page.dart';
import 'package:flutchat/src/app/routes.dart';
import 'package:flutchat/src/login/login_page.dart';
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

Widget register(BuildContext context, GoRouterState state) => RegistrationPage(
  secret: state.uri.queryParameters[Routes.secretParam],
  onBack: () => context.go(_keepNext(state, Routes.login)),
  onSignIn: (user) =>
      context.go(_keepNext(state, Routes.login, {Routes.userParam: user})),
);

Widget passwordReset(BuildContext context, GoRouterState state) =>
    PasswordResetPage(onBack: () => context.go(_keepNext(state, Routes.login)));
