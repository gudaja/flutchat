import 'dart:async';
import 'dart:math';

import 'package:flutchat/src/app/failures.dart';
import 'package:flutchat/src/external_login/login_flow.dart';
import 'package:flutchat/src/external_login/login_services.dart';
import 'package:flutchat/src/external_login/web_authenticator.dart';
import 'package:flutchat/src/links/deep_link.dart';
import 'package:flutchat/src/links/server_address.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:rc_core/rc_core.dart';

enum ExternalLoginStep {
  /// Przed [ExternalLoginCubit.loadServices].
  idle,

  /// Pobieranie listy usług.
  loading,

  /// Lista usług do wyboru ([ExternalLoginState.services]).
  choosing,

  /// Otwarte okno logowania; [ExternalLoginCubit.cancel] przerywa czekanie.
  browser,

  /// Wymiana danych z usługi na sesję.
  exchanging,

  /// Serwer chce kodu drugiego składnika ([ExternalLoginState.method]).
  twoFactor,

  /// Pierwsze logowanie: konto nie ma nazwy użytkownika (KS-11).
  username,

  /// Zalogowano; dalej prowadzi stan sesji.
  done,
}

/// Co poszło nie tak (tekst wybiera ekran).
enum ExternalLoginProblem {
  /// Na tej platformie logowanie zewnętrzne nie działa (web).
  unsupported,

  /// Nie udało się pobrać listy usług ([ExternalLoginState.failure]).
  servicesUnavailable,

  /// Nie da się otworzyć okna logowania (np. brak WebView na Linuksie lub Windowsie).
  browserUnavailable,

  /// Użytkownik zamknął okno logowania. Informacja, nie błąd.
  cancelled,

  /// Powrót z przeglądarki nie jest poprawnym linkiem logowania.
  invalidCallback,

  /// Powrót albo link prowadzi do innego serwera niż ten, na którym logujemy.
  hostMismatch,

  /// Serwer odrzucił dane logowania (wygasły albo nieważny token).
  rejected,

  /// Inny błąd serwera albo sieci ([ExternalLoginState.failure]).
  failed,

  /// Zalogowano, ale nie udało się otworzyć konta.
  sessionOpen,

  /// Okno logowania zwróciło token konta, które na pewno nie ma wybranej usługi (np. strona
  /// dostawcy podsunęła token swojego konta). Sesja jest wylogowana.
  otherAccount,

  /// Pusta nazwa użytkownika.
  usernameEmpty,

  /// Nazwa niezgodna z zasadami serwera albo zablokowana.
  usernameInvalid,

  /// Nazwa zajęta.
  usernameTaken,

  /// Serwer odrzucił zapis nazwy (`error-could-not-save-identity`): zajęta albo niezgodna
  /// z jego zasadami; serwer nie mówi, które.
  usernameRejected,
}

@immutable
final class ExternalLoginState {
  const ExternalLoginState({
    this.step = ExternalLoginStep.idle,
    this.services = const [],
    this.service,
    this.problem,
    this.failure,
    this.method,
    this.usernameSuggestion,
    this.busy = false,
  });

  final ExternalLoginStep step;

  /// Usługi z serwera; [LoginService.browser] ekran może dodać sam jako „inną metodę”.
  final List<LoginService> services;

  /// Usługa bieżącej próby (null przy logowaniu linkiem).
  final LoginService? service;
  final ExternalLoginProblem? problem;

  /// Szczegóły błędu serwera dla [ExternalLoginProblem.failed] i
  /// [ExternalLoginProblem.servicesUnavailable].
  final Failure? failure;

  /// Sposób podania kodu w kroku [ExternalLoginStep.twoFactor].
  final TwoFactorMethod? method;

  /// Propozycja serwera w kroku [ExternalLoginStep.username].
  final String? usernameSuggestion;

  /// Trwa żądanie (sprawdzanie nazwy, kodu).
  final bool busy;

  ExternalLoginState copyWith({
    ExternalLoginStep? step,
    List<LoginService>? services,
    LoginService? Function()? service,
    ExternalLoginProblem? Function()? problem,
    Failure? Function()? failure,
    TwoFactorMethod? Function()? method,
    String? Function()? usernameSuggestion,
    bool? busy,
  }) => ExternalLoginState(
    step: step ?? this.step,
    services: services ?? this.services,
    service: service == null ? this.service : service(),
    problem: problem == null ? this.problem : problem(),
    failure: failure == null ? this.failure : failure(),
    method: method == null ? this.method : method(),
    usernameSuggestion: usernameSuggestion == null
        ? this.usernameSuggestion
        : usernameSuggestion(),
    busy: busy ?? this.busy,
  );

  @override
  bool operator ==(Object other) =>
      other is ExternalLoginState &&
      other.step == step &&
      listEquals(other.services, services) &&
      other.service == service &&
      other.problem == problem &&
      other.failure == failure &&
      other.method == method &&
      other.usernameSuggestion == usernameSuggestion &&
      other.busy == busy;

  @override
  int get hashCode => Object.hash(
    step,
    Object.hashAll(services),
    service,
    problem,
    failure,
    method,
    usernameSuggestion,
    busy,
  );

  @override
  String toString() =>
      'ExternalLoginState(${step.name}, ${services.length} usł., $service, '
      'problem: ${problem?.name}, $failure, $method, busy: $busy)';
}

/// Logowanie przez usługi zewnętrzne (KS-10) i ustawienie nazwy po pierwszym logowaniu (KS-11)
/// na jednym serwerze.
///
/// Droga: lista usług ([loadServices]) → [start] otwiera stronę serwera w oknie logowania
/// ([WebAuthenticator]) → powrót `rocketchat://auth` sprawdzony przez [parseLoginCallback]
/// (host serwera) → `POST login` z tokenem ([RcExternalAuthApi.loginWithCredential]) → ewentualnie
/// kod 2FA ([submitCode]) i nazwa użytkownika ([submitUsername]) → `onSession`, ta sama droga co
/// po logowaniu hasłem (`SessionCubit.signIn`).
///
/// Link `auth` z systemu (po potwierdzeniu w `LinkQueueCubit`) idzie przez [loginWithLink].
///
/// Token jest tylko w polach prywatnych na czas wymiany; nie trafia do stanu ani logów.
class ExternalLoginCubit extends Cubit<ExternalLoginState> {
  ExternalLoginCubit({
    required this._api,
    required this._authenticator,
    required this._baseUrl,
    required this._onSession,
    required this._restFor,
    this._settings = const ServerSettings({}),
    LoginClient? client,
    this._random,
  }) : _client = client ?? loginClientFor(defaultTargetPlatform),
       super(const ExternalLoginState());

  final RcExternalAuthApi _api;
  final WebAuthenticator _authenticator;
  final Uri _baseUrl;
  final Future<bool> Function(Session session) _onSession;
  final RcRestApi Function(Session session) _restFor;
  ServerSettings _settings;
  final LoginClient _client;
  final Random? _random;

  /// Numer próby: wynik okna logowania z przerwanej próby jest pomijany.
  int _attempt = 0;

  /// Dane do powtórzenia z kodem 2FA.
  AuthDeepLink? _credential;

  /// Sesja bez nazwy użytkownika, do kroku [ExternalLoginStep.username].
  Session? _pending;

  /// Czy logowanie zewnętrzne działa na tej platformie.
  bool get isSupported => _authenticator.isSupported;

  /// Ustawienia publiczne serwera, gdy przyszły po utworzeniu cubitu (ekran logowania pobiera
  /// je równolegle). Wołać przed [loadServices]: od nich zależą CAS, `Site_Url` i wzór nazwy.
  void useSettings(ServerSettings settings) => _settings = settings;

  Future<void> loadServices() async {
    if (state.busy || state.step == ExternalLoginStep.loading) return;
    if (!_authenticator.isSupported) {
      emit(
        const ExternalLoginState(
          step: ExternalLoginStep.choosing,
          problem: ExternalLoginProblem.unsupported,
        ),
      );
      return;
    }
    emit(state.copyWith(step: ExternalLoginStep.loading, problem: () => null));
    try {
      final records = await _api.loginServices(_baseUrl);
      _emitIfOpen(
        ExternalLoginState(
          step: ExternalLoginStep.choosing,
          services: parseLoginServices(records, settings: _settings),
        ),
      );
    } on RcException catch (error) {
      _emitIfOpen(
        ExternalLoginState(
          step: ExternalLoginStep.choosing,
          problem: ExternalLoginProblem.servicesUnavailable,
          failure: Failure.fromRc(error),
        ),
      );
    }
  }

  /// Otwiera okno logowania [service] i czeka na powrót. Usługi, których nie da się dokończyć
  /// w oknie aplikacji (CAS, [startsInApp]), nie otwierają niczego.
  Future<void> start(LoginService service) async {
    if (!_canStart || !startsInApp(service)) return;
    if (!_authenticator.isSupported) {
      emit(
        state.copyWith(
          step: ExternalLoginStep.choosing,
          problem: () => ExternalLoginProblem.unsupported,
        ),
      );
      return;
    }
    final attempt = createLoginAttempt(
      server: _baseUrl,
      service: service,
      client: _client,
      random: _random,
    );
    final number = ++_attempt;
    emit(
      state.copyWith(
        step: ExternalLoginStep.browser,
        service: () => service,
        problem: () => null,
        failure: () => null,
      ),
    );
    final Uri callback;
    try {
      callback = await _authenticator.authenticate(
        attempt.url,
        callbackScheme: deepLinkScheme,
      );
    } on WebAuthCancelled {
      if (_current(number)) _back(ExternalLoginProblem.cancelled);
      return;
    } on WebAuthUnavailable {
      if (_current(number)) _back(ExternalLoginProblem.browserUnavailable);
      return;
    }
    if (!_current(number)) return;
    final AuthDeepLink link;
    try {
      link = parseLoginCallback(
        callback,
        server: _baseUrl,
        siteUrl: _settings.text('Site_Url'),
      );
    } on LoginCallbackException catch (error) {
      _back(switch (error.error) {
        LoginCallbackError.invalid => ExternalLoginProblem.invalidCallback,
        LoginCallbackError.hostMismatch => ExternalLoginProblem.hostMismatch,
      });
      return;
    }
    await _exchange(link);
  }

  /// Logowanie linkiem `auth` z systemu. Potwierdzenie użytkownika musi być wcześniej
  /// (`LinkQueueCubit`, krok `confirmLogin`). Link musi prowadzić do adresu tego serwera;
  /// `Site_Url` się nie liczy (serwer mógłby tam wpisać adres cudzego serwera i dostać jego
  /// token). Powrót z okna logowania ([start]) dalej przyjmuje host `Site_Url`, bo tam token
  /// pochodzi z tego serwera i do niego wraca.
  Future<void> loginWithLink(AuthDeepLink link) async {
    if (!_canStart) return;
    ++_attempt;
    final matches =
        sameServer(link.target, _baseUrl) ||
        matchesServer(link.server, server: _baseUrl);
    if (!matches) {
      _back(ExternalLoginProblem.hostMismatch);
      return;
    }
    emit(state.copyWith(service: () => null));
    await _exchange(link);
  }

  /// Ponowienie wymiany z kodem drugiego składnika.
  Future<void> submitCode(String code) async {
    final credential = _credential;
    if (state.busy ||
        state.step != ExternalLoginStep.twoFactor ||
        credential == null) {
      return;
    }
    final trimmed = code.trim();
    if (trimmed.isEmpty) return;
    await _exchange(credential, code: trimmed);
  }

  /// Ustawia nazwę użytkownika kontu bez nazwy i otwiera sesję.
  Future<void> submitUsername(String username) async {
    final session = _pending;
    if (state.busy ||
        state.step != ExternalLoginStep.username ||
        session == null) {
      return;
    }
    final name = username.trim();
    if (name.isEmpty) {
      emit(state.copyWith(problem: () => ExternalLoginProblem.usernameEmpty));
      return;
    }
    if (!ProfileRules.of(_settings).usernameMatches(name)) {
      emit(state.copyWith(problem: () => ExternalLoginProblem.usernameInvalid));
      return;
    }
    emit(state.copyWith(busy: true, problem: () => null, failure: () => null));
    final number = _attempt;
    // Rezygnacja w trakcie ([cancel]) wylogowała już tę sesję: nic więcej z nią nie robimy.
    bool abandoned() => !_current(number) || !identical(_pending, session);
    final rest = _restFor(session);
    try {
      bool? available;
      try {
        available = await rest.usernameAvailable(name);
      } on RcException {
        // Rocket.Chat 9.1 nie wpuszcza konta bez nazwy do tego zapytania (500 „Users must
        // have a username”); zajętą nazwę odrzuci wtedy sam zapis.
        available = null;
      }
      if (abandoned()) return;
      if (available == false) {
        _emitIfOpen(
          state.copyWith(
            busy: false,
            problem: () => ExternalLoginProblem.usernameTaken,
          ),
        );
        return;
      }
      await rest.updateProfile(ProfileChange(username: name));
    } on RcException catch (error) {
      if (abandoned()) return;
      final code = error is RcApiException ? error.code : null;
      _emitIfOpen(
        state.copyWith(
          busy: false,
          problem: () => switch (code) {
            ProfileErrorCodes.blockedUsername =>
              ExternalLoginProblem.usernameInvalid,
            ProfileErrorCodes.identity => ExternalLoginProblem.usernameRejected,
            _ => ExternalLoginProblem.failed,
          },
          failure: () => Failure.fromRc(error),
        ),
      );
      return;
    }
    if (abandoned()) return;
    _pending = null;
    await _open(session.copyWith(me: session.me.copyWith(username: name)));
  }

  /// Przerywa bieżący krok: zamknięcie czekania na okno logowania (wynik zostanie pominięty;
  /// samo okno zamyka użytkownik albo system), rezygnacja z kodu albo z nazwy użytkownika
  /// (wtedy sesja bez nazwy jest wylogowywana na serwerze, żeby nie został ważny token).
  Future<void> cancel() async {
    ++_attempt;
    _credential = null;
    final pending = _pending;
    _pending = null;
    if (state.step == ExternalLoginStep.done) return;
    _closeWindow();
    _back(null);
    if (pending != null) {
      try {
        await _restFor(pending).logout();
      } on RcException {
        // Token i tak wygaśnie; użytkownik zrezygnował z logowania.
      }
    }
  }

  bool get _canStart =>
      !state.busy &&
      (state.step == ExternalLoginStep.idle ||
          state.step == ExternalLoginStep.choosing);

  bool _current(int number) => !isClosed && number == _attempt;

  Future<void> _exchange(AuthDeepLink link, {String? code}) async {
    final number = _attempt;
    _credential = null;
    emit(
      state.copyWith(
        step: code == null ? ExternalLoginStep.exchanging : state.step,
        busy: true,
        problem: () => null,
        failure: () => null,
      ),
    );
    try {
      final session = await _api.loginWithCredential(
        _baseUrl,
        credentialFor(link),
        twoFactorCode: code,
      );
      if (!_current(number)) {
        // Przerwane albo zamknięte w trakcie wymiany: serwer już wydał token, którego
        // nikt nie użyje. Wylogowujemy go, żeby nie został ważny.
        _logoutQuietly(session);
        return;
      }
      if (!await _hasChosenService(session, number)) return;
      if (session.me.username.isEmpty) {
        await _askUsername(session, number);
        return;
      }
      await _open(session);
    } on RcTwoFactorRequiredException catch (error) {
      if (!_current(number)) return;
      _credential = link;
      emit(
        state.copyWith(
          step: ExternalLoginStep.twoFactor,
          busy: false,
          method: () => error.method,
          problem: () =>
              error.invalidCode ? ExternalLoginProblem.rejected : null,
        ),
      );
    } on RcUnauthorizedException {
      if (_current(number)) _back(ExternalLoginProblem.rejected);
    } on RcException catch (error) {
      if (!_current(number)) return;
      _back(ExternalLoginProblem.failed, failure: Failure.fromRc(error));
    }
  }

  /// Powrót z okna logowania nie niesie `state` próby, więc strona otwarta w oknie (np.
  /// dostawca) może przekierować na `rocketchat://auth` z tokenem innego konta. Sesję konta,
  /// które według serwera na pewno nie ma wybranej usługi, wylogowujemy z komunikatem. Gdy
  /// serwer nie daje pewnej informacji (brak pól, błąd), nic nie zmieniamy.
  Future<bool> _hasChosenService(Session session, int number) async {
    final service = state.service;
    if (service == null || service.kind == LoginServiceKind.browser) {
      return true;
    }
    AccountExternalServices account;
    try {
      account = await _api.accountServices(session);
    } on RcException {
      account = (external: null, named: null);
    }
    if (!_current(number)) {
      _logoutQuietly(session);
      return false;
    }
    if (accountMayUseService(account, service)) return true;
    _logoutQuietly(session);
    _back(ExternalLoginProblem.otherAccount);
    return false;
  }

  Future<void> _askUsername(Session session, int number) async {
    _pending = session;
    String? suggestion;
    try {
      suggestion = await _api.usernameSuggestion(session);
    } on RcException {
      // Bez propozycji użytkownik wpisze nazwę sam.
    }
    // Rezygnacja albo zamknięcie w trakcie: sesja już wylogowana, krok nazwy nie wraca.
    if (!_current(number)) return;
    _emitIfOpen(
      state.copyWith(
        step: ExternalLoginStep.username,
        busy: false,
        usernameSuggestion: () => suggestion,
      ),
    );
  }

  Future<void> _open(Session session) async {
    final opened = await _onSession(session);
    _emitIfOpen(
      opened
          ? state.copyWith(step: ExternalLoginStep.done, busy: false)
          : state.copyWith(
              step: ExternalLoginStep.choosing,
              busy: false,
              problem: () => ExternalLoginProblem.sessionOpen,
            ),
    );
  }

  void _back(ExternalLoginProblem? problem, {Failure? failure}) {
    _emitIfOpen(
      ExternalLoginState(
        step: ExternalLoginStep.choosing,
        services: state.services,
        problem: problem,
        failure: failure,
      ),
    );
  }

  void _emitIfOpen(ExternalLoginState next) {
    if (!isClosed) emit(next);
  }

  /// Zamknięcie ekranu w trakcie wyboru nazwy też wylogowuje sesję bez nazwy.
  @override
  Future<void> close() async {
    _closeWindow();
    final pending = _pending;
    _pending = null;
    _credential = null;
    ++_attempt;
    if (pending != null) _logoutQuietly(pending);
    return super.close();
  }

  /// Okno logowania zostawione po rezygnacji dałoby się dokończyć: serwer wydałby token,
  /// którego nikt nie ma i nikt nie wyloguje.
  void _closeWindow() {
    if (state.step != ExternalLoginStep.browser) return;
    unawaited(
      Future.sync(_authenticator.cancel)
          .then<void>((_) {}, onError: (Object _) {}),
    );
  }

  /// Wylogowanie porzuconej sesji w tle; błąd nic nie zmienia (token i tak wygaśnie).
  void _logoutQuietly(Session session) {
    // Future(...) łapie też błąd rzucony od razu, poza zwróconym Future.
    unawaited(
      Future(() => _restFor(session).logout())
          .then<void>((_) {}, onError: (Object _) {}),
    );
  }
}
