import 'package:flutchat/src/external_login/external_login_cubit.dart';
import 'package:flutchat/src/external_login/web_authenticator.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_rest/rc_rest.dart';

/// Tworzy [ExternalLoginCubit] dla serwera. Aplikacja używa prawdziwych klientów, testy
/// podają atrapy.
final class ExternalLoginFactory {
  const ExternalLoginFactory({this.api, this.authenticator, this.restFor});

  /// Null: [DioExternalAuthApi].
  final RcExternalAuthApi? api;

  /// Null: [FlutterWebAuthenticator].
  final WebAuthenticator? authenticator;

  /// Klient REST sesji bez nazwy użytkownika (krok wyboru nazwy). Null: [DioRestApi].
  final RcRestApi Function(Session session)? restFor;

  WebAuthenticator get _authenticator =>
      authenticator ?? const FlutterWebAuthenticator();

  /// Klient publicznych zapytań serwera (lista usług, `/api/info`); także do sprawdzenia
  /// wersji serwera.
  RcExternalAuthApi publicApi() => api ?? DioExternalAuthApi();

  /// Czy logowanie zewnętrzne działa na tej platformie (na web nie).
  bool get isSupported => _authenticator.isSupported;

  ExternalLoginCubit create({
    required Uri baseUrl,
    required Future<bool> Function(Session session) onSession,
    ServerSettings settings = const ServerSettings({}),
  }) => ExternalLoginCubit(
    api: publicApi(),
    authenticator: _authenticator,
    baseUrl: baseUrl,
    onSession: onSession,
    restFor: restFor ?? DioRestApi.new,
    settings: settings,
  );
}
