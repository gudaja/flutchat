import 'dart:async';

import 'package:flutchat/src/external_login/web_authenticator.dart';
import 'package:rc_core/rc_core.dart';

/// [RcExternalAuthApi] w pamięci: zapisuje dane logowania i odpowiada według ustawień.
class FakeExternalAuthApi implements RcExternalAuthApi {
  List<Json> services = const [];
  Exception? servicesError;

  /// Kolejne odpowiedzi `loginWithCredential`: [Session] albo [Exception] do rzucenia.
  final responses = <Object>[];
  final logins = <({Uri baseUrl, Json credential, String? code})>[];
  String? suggestion;
  Json info = const {'version': '9.1', 'success': true};

  /// Gdy ustawione, `loginWithCredential` czeka na nie przed odpowiedzią (wyścigi).
  Completer<void>? loginGate;

  /// Gdy ustawione, `usernameSuggestion` czeka na nie przed odpowiedzią (wyścigi).
  Completer<void>? suggestionGate;

  @override
  Future<Json> serverInfo(Uri baseUrl) async => info;

  @override
  Future<List<Json>> loginServices(Uri baseUrl) async {
    if (servicesError case final Exception error) throw error;
    return services;
  }

  @override
  Future<Session> loginWithCredential(
    Uri baseUrl,
    Json credential, {
    String? twoFactorCode,
  }) async {
    logins.add((baseUrl: baseUrl, credential: credential, code: twoFactorCode));
    await loginGate?.future;
    final next = responses.removeAt(0);
    if (next is Session) return next;
    throw next as Exception;
  }

  @override
  Future<String?> usernameSuggestion(Session session) async {
    await suggestionGate?.future;
    return suggestion;
  }

  /// Odpowiedź `accountServices`: domyślnie serwer nic nie mówi (jak stary serwer).
  AccountExternalServices account = (external: null, named: null);
  Exception? accountError;
  final accountChecks = <Session>[];

  /// Gdy ustawione, `accountServices` czeka na nie przed odpowiedzią (wyścigi).
  Completer<void>? accountGate;

  @override
  Future<AccountExternalServices> accountServices(Session session) async {
    accountChecks.add(session);
    await accountGate?.future;
    if (accountError case final Exception error) throw error;
    return account;
  }
}

/// [WebAuthenticator] z ręcznie kończonym wynikiem: test decyduje, kiedy i czym okno się zamyka.
class FakeWebAuthenticator implements WebAuthenticator {
  FakeWebAuthenticator({this.isSupported = true});

  @override
  final bool isSupported;

  final opened = <Uri>[];
  final schemes = <String>[];
  Completer<Uri>? _pending;

  bool get isOpen => _pending != null && !_pending!.isCompleted;

  @override
  Future<Uri> authenticate(Uri url, {required String callbackScheme}) {
    opened.add(url);
    schemes.add(callbackScheme);
    final completer = Completer<Uri>();
    _pending = completer;
    return completer.future;
  }

  /// Ile razy aplikacja zamykała okno ([WebAuthenticator.cancel]).
  int cancels = 0;

  @override
  Future<void> cancel() async => cancels++;

  void returnTo(String callback) => _pending!.complete(Uri.parse(callback));

  void fail(Object error) => _pending!.completeError(error);
}

Session fakeSession(
  Uri baseUrl, {
  String userId = 'u1',
  String token = 'tok-sesji',
  String username = 'jan',
}) => Session(
  baseUrl: baseUrl,
  userId: userId,
  authToken: token,
  me: Me(id: userId, username: username, name: 'Jan Nowak'),
);
