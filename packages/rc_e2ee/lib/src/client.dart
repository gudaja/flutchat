// Klient E2EE jednego konta (`client/lib/e2ee/rocketchat.e2e.ts`): klucze użytkownika, pokoje,
// rozdawanie kluczy, szyfrowanie i odszyfrowanie wiadomości.

import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:rc_core/rc_core.dart';
import 'package:rc_e2ee/src/codec.dart';
import 'package:rc_e2ee/src/crypto.dart';
import 'package:rc_e2ee/src/errors.dart';
import 'package:rc_e2ee/src/key_store.dart';
import 'package:rc_e2ee/src/keychain.dart';
import 'package:rc_e2ee/src/messages.dart';
import 'package:rc_e2ee/src/passphrase.dart';
import 'package:rc_e2ee/src/platform.dart' as platform;
import 'package:rc_e2ee/src/room.dart';

/// Wysyła prośbę o klucz pokoju do pozostałych członków. Aplikacja wywołuje metodę DDP
/// `stream-notify-room-users` z nazwą `<rid>/e2ekeyRequest` i argumentami `[rid, keyId]`.
typedef E2eKeyRequestSender = Future<void> Function(String rid, String keyId);

/// Dziennik zdarzeń bez danych: tylko nazwy operacji, id pokoi i typy błędów.
typedef E2eLogger = void Function(String message);

/// Zmiana stanu klucza pokoju.
final class E2eRoomStateChange {
  const E2eRoomStateChange(this.rid, this.state);

  final String rid;
  final E2eRoomState state;

  @override
  String toString() => 'E2eRoomStateChange($rid, ${state.name})';
}

/// Wiadomości nie dało się odszyfrować („nie można odszyfrować”).
final class E2eUndecryptableEvent {
  const E2eUndecryptableEvent(this.rid, this.messageId, this.reason);

  final String rid;
  final String messageId;
  final E2eFailureReason reason;

  @override
  String toString() =>
      'E2eUndecryptableEvent($rid, $messageId, ${reason.name})';
}

/// Pokój dostał klucz: wiadomości [messageIds] (wcześniej nieodszyfrowane) trzeba odszyfrować
/// jeszcze raz. Pusta lista: klucz się zmienił, ale nic nie czekało.
final class E2eRetryEvent {
  const E2eRetryEvent(this.rid, this.messageIds);

  final String rid;
  final Set<String> messageIds;

  @override
  String toString() => 'E2eRetryEvent($rid, ${messageIds.length})';
}

/// Decyzja dla wysyłanej wiadomości.
sealed class E2eOutgoing {
  const E2eOutgoing();
}

/// Wyślij zwykłą wiadomością: pokój nie jest szyfrowany albo E2EE jest wyłączone.
final class E2eSendPlain extends E2eOutgoing {
  const E2eSendPlain();
}

/// Wyślij [content] z `msg: ""` i [mentions].
final class E2eSendEncrypted extends E2eOutgoing {
  const E2eSendEncrypted(this.content, this.mentions);

  final E2eEncryptedContent content;
  final E2eMentions? mentions;
}

/// Nie wysyłaj: pokój jest szyfrowany, a klucza nie ma. Nigdy nie wysyłamy jawnie.
final class E2eSendBlocked extends E2eOutgoing {
  const E2eSendBlocked(this.reason);

  final E2eBlockReason reason;
}

/// Klient E2EE jednego zalogowanego konta.
///
/// Aplikacja przekazuje pola E2EE pokoi i subskrypcji ([updateRoom], [updateSubscription],
/// [removeRoom]) z synchronizacji i zdarzeń, a prośby o klucz z DDP do [onKeyRequest]. Klient
/// sam rozdaje klucze oczekującym co [distributionInterval], gdy klucze użytkownika są gotowe.
class E2eClient implements RoomHost {
  E2eClient({
    required this._api,
    required this._store,
    this._settings = const E2eSettings(enabled: true),
    this._requestRoomKey,
    this._logger,
    bool? secureContext,
    this.distributionInterval = const Duration(seconds: 10),
    this.usernamePattern = '[0-9a-zA-Z-_.]+',
    this.serverWait = const Duration(seconds: 3),
  }) : _secureContext = secureContext ?? platform.isSecureContext;

  final RcE2eApi _api;
  final E2eKeyStore _store;
  E2eSettings _settings;
  final E2eKeyRequestSender? _requestRoomKey;
  final E2eLogger? _logger;
  final bool _secureContext;

  /// Co ile rozdawać klucze oczekującym (klient web: 10 s). [Duration.zero] wyłącza timer.
  final Duration distributionInterval;

  /// `UTF8_User_Names_Validation` do wzmianek.
  final String usernamePattern;

  /// Jak długo start z kluczami na urządzeniu czeka na klucze z serwera. Sieć, która nie
  /// odpowiada, nie może trzymać szyfrowania do limitu żądania (30 s): po tym czasie klucze z
  /// urządzenia są gotowe, a zgodność sprawdza spóźniona odpowiedź (NAP-24).
  final Duration serverWait;

  /// Ile razy w sesji można odrzucić zaproponowany klucz w jednym pokoju. Odrzucenie wraca
  /// użytkownika do kolejki, więc bez limitu zły klucz krążyłby w pętli.
  static const maxRejectionsPerRoom = 2;

  /// Najwięcej pokoi na jedno rozdawanie (`ROOM_KEY_EXCHANGE_SIZE`).
  static const roomKeyExchangeSize = 10;

  E2eState _state = E2eState.notStarted;
  final _states = StreamController<E2eState>.broadcast(sync: true);
  final _roomStates = StreamController<E2eRoomStateChange>.broadcast();
  final _undecryptable = StreamController<E2eUndecryptableEvent>.broadcast();
  final _retries = StreamController<E2eRetryEvent>.broadcast();

  UserKeyPair? _keys;
  E2eUserKeys? _serverKeys;
  String? _randomPassword;
  Timer? _distribution;
  bool _distributing = false;

  /// Zwiększana przy [stop], [resetKeys] i [dispose]. Operacja, która zaczęła się w innej
  /// epoce, po każdym `await` kończy się bez zapisu kluczy i bez zmiany stanu (wylogowanie w
  /// trakcie startu nie może przywrócić klucza prywatnego na urządzenie).
  int _epoch = 0;

  /// Epoka po ostatnim zatrzymaniu, które usunęło klucze z urządzenia ([stop] z
  /// `forgetLocalKeys`, [resetKeys]). Zapis kluczy dokończony po zatrzymaniu jest usuwany
  /// tylko wtedy, gdy od początku operacji klucze miały zniknąć; [dispose] (zamknięcie konta)
  /// i `stop(forgetLocalKeys: false)` zostawiają go, bo serwer mógł już dostać klucz prywatny
  /// zaszyfrowany losowym hasłem, którego nie ma nigdzie indziej.
  int _forgottenAt = -1;

  bool _forgottenSince(int epoch) => _forgottenAt > epoch;

  final _rooms = <String, E2eRoomInfo>{};
  final _subs = <String, E2eSubscriptionKeys>{};
  final _sessions = <String, E2eRoomSession>{};
  final _pending = <String, Set<String>>{};
  final _handledSuggested = <String, String>{};
  final _rejections = <String, int>{};

  /// Pokoje, które w tej sesji były szyfrowane, a serwer zgłosił je jako nieszyfrowane, choć
  /// ten klient szyfrowania nie wyłączał. Wysyłka jawna czeka na [allowPlaintext].
  final _encryptionDropped = <String>{};
  final _tasks = <Future<void>>{};
  final _random = Random();

  // --- Stan ----------------------------------------------------------------------------------

  E2eState get state => _state;

  /// Każda zmiana stanu (synchronicznie).
  Stream<E2eState> get states => _states.stream;

  /// Zmiany stanów kluczy pokoi.
  Stream<E2eRoomStateChange> get roomStates => _roomStates.stream;

  /// Wiadomości, których nie dało się odszyfrować, z powodem.
  Stream<E2eUndecryptableEvent> get undecryptable => _undecryptable.stream;

  /// Pokoje, w których trzeba ponowić odszyfrowanie.
  Stream<E2eRetryEvent> get retries => _retries.stream;

  E2eSettings get settings => _settings;

  /// Czy szyfrowanie działa (klient web: `isReady`, także przy niezapisanym haśle).
  bool get isReady =>
      _state == E2eState.ready || _state == E2eState.savePassword;

  /// Losowe hasło do pokazania użytkownikowi w stanie [E2eState.savePassword]. Tajne.
  String? get passwordToSave =>
      _state == E2eState.savePassword ? _randomPassword : null;

  /// Stan klucza pokoju; null, gdy klient nie prowadzi tego pokoju.
  E2eRoomState? roomState(String rid) => _sessions[rid]?.state;

  /// Id bieżącego klucza pokoju.
  String? roomKeyId(String rid) => _sessions[rid]?.keyId;

  /// Po [dispose] nic nie zmienia: operacje, które czekały w chwili zamknięcia, mogą kończyć
  /// się później ([resetKeys], [stop]).
  void _setState(E2eState next) {
    if (_state == next || _states.isClosed) return;
    _state = next;
    _states.add(next);
  }

  /// Czeka, aż skończą się zadania w tle (uzgadnianie kluczy, rozdawanie). Do testów i do
  /// zamykania konta.
  Future<void> idle() async {
    while (_tasks.isNotEmpty) {
      await Future.wait(_tasks.toList());
    }
  }

  @override
  void track(Future<void> task) {
    final guarded = task.catchError((Object error) {
      log('zadanie w tle: ${_kind(error)}');
    });
    _tasks.add(guarded);
    unawaited(guarded.whenComplete(() => _tasks.remove(guarded)));
  }

  @override
  void log(String message) => _logger?.call(message);

  // --- Klucze użytkownika (E2E-01) -------------------------------------------------------------

  /// Uruchamia E2EE (`startClient`). Nie rzuca: błąd sieci kończy się stanem
  /// [E2eState.error], po którym można wywołać [start] jeszcze raz.
  ///
  /// Bez sieci, z kluczami zapisanymi na urządzeniu, szyfrowanie jest gotowe od razu (jak w
  /// kliencie web, NAP-24). Zgodność kluczy z serwerem sprawdza wtedy kolejne wywołanie [start]
  /// (aplikacja woła je po każdym połączeniu): klucze zmienione albo usunięte na serwerze w
  /// tym czasie uruchamiają start od nowa.
  Future<void> start({E2eSettings? settings}) async {
    if (settings != null) _settings = settings;
    if (_serverCheckPending && isReady) return _checkServerKeys();
    await _start(retryKeysRace: true);
  }

  /// Start z kluczami z urządzenia czeka na sprawdzenie zgodności z serwerem.
  bool _serverCheckPending = false;
  Future<void>? _serverCheck;

  /// [pending]: żądanie kluczy, które już trwa (start nie doczekał odpowiedzi).
  Future<void> _checkServerKeys([Future<E2eUserKeys>? pending]) =>
      _serverCheck ??= _runServerCheck(pending)
          .whenComplete(() => _serverCheck = null);

  Future<void> _runServerCheck(Future<E2eUserKeys>? pending) async {
    final epoch = _epoch;
    final E2eUserKeys server;
    try {
      server = await _inEpoch(epoch, pending ?? _api.fetchMyKeys());
    } on _Stopped {
      return;
    } on RcException catch (error) {
      // Nadal bez serwera: szyfrujemy dalej kluczami z urządzenia, sprawdzimy później.
      log('sprawdzenie kluczy: ${_kind(error)}');
      return;
    }
    _serverCheckPending = false;
    final keys = _keys;
    if (keys != null &&
        server.publicKey != null &&
        server.privateKey != null &&
        _samePublicKey(keys.publicKey, server.publicKey!)) {
      // Ten sam klucz (także po zmianie hasła na innym urządzeniu).
      _serverKeys = server;
      return;
    }
    // Reset na innym urządzeniu albo klucze usunięte z serwera: pełny start z danymi
    // serwera rozstrzyga to tak samo jak przy połączeniu (prośba o hasło albo zapis).
    log('sprawdzenie kluczy: na serwerze inne, start od nowa');
    _clearKeys();
    _setState(E2eState.notStarted);
    await _start(retryKeysRace: true);
  }

  Future<void> _start({required bool retryKeysRace}) async {
    if (_state != E2eState.notStarted &&
        _state != E2eState.error &&
        _state != E2eState.disabled) {
      return;
    }
    if (!_settings.enabled || !_secureContext) {
      _setState(E2eState.disabled);
      return;
    }
    _setState(E2eState.loadingKeys);
    final epoch = _epoch;
    Future<T> step<T>(Future<T> operation) => _inEpoch(epoch, operation);
    var wrote = false;
    try {
      var local = await step(_store.read());
      UserKeyPair? localKeys;
      if (local != null) {
        try {
          localKeys = await step(
            UserKeyPair.load(
              publicKey: local.publicKey,
              privateKey: local.privateKey,
            ),
          );
        } on E2eFormatException {
          // Uszkodzony wpis: jak jego brak (hasło E2E odtworzy klucze z serwera).
          log('start: uszkodzone klucze lokalne');
          local = null;
        }
      }
      final E2eUserKeys server;
      final fetch = _api.fetchMyKeys();
      try {
        server = await step(
          localKeys == null ? fetch : fetch.timeout(serverWait),
        );
      } on Object catch (error) {
        final offline = error is RcException || error is TimeoutException;
        if (localKeys == null || !offline || error is RcUnauthorizedException) {
          rethrow;
        }
        // Bez serwera nic na nim nie zapisujemy; zgodność sprawdzi [start] po połączeniu
        // albo spóźniona odpowiedź na to żądanie.
        log('start: bez serwera, klucze z urządzenia');
        _keys = localKeys;
        _randomPassword = local!.randomPassword;
        _serverCheckPending = true;
        _setState(
          _randomPassword != null ? E2eState.savePassword : E2eState.ready,
        );
        _onReady();
        if (error is TimeoutException) unawaited(_checkServerKeys(fetch));
        return;
      }
      _serverKeys = server;
      if (local != null &&
          server.publicKey != null &&
          !_samePublicKey(local.publicKey, server.publicKey!)) {
        // Klucze zmieniono na innym urządzeniu (reset): lokalne są nieaktualne.
        log('start: lokalne klucze nieaktualne');
        await step(_store.delete());
        local = null;
        localKeys = null;
      }
      if (local != null &&
          local.randomPassword != null &&
          (server.publicKey == null || server.privateKey == null)) {
        // Losowego hasła nikt nie zapisał, a serwer nie ma kluczy: reset na innym urządzeniu
        // (albo nieudany pierwszy zapis). Stara para nie wraca na serwer, bo cofnęłaby reset;
        // nowa, jak w kliencie web, który przy wylogowaniu przez reset usuwa klucze lokalne.
        log('start: serwer bez kluczy, lokalne z niezapisanym hasłem');
        await step(_store.delete());
        local = null;
        localKeys = null;
      }
      if (local == null && server.privateKey != null) {
        _setState(E2eState.enterPassword);
        return;
      }
      final UserKeyPair keys;
      String? randomPassword;
      if (local != null) {
        keys = localKeys!;
        randomPassword = local.randomPassword;
      } else {
        keys = await step(UserKeyPair.generate());
        local = E2eLocalKeys(
          publicKey: keys.publicKey,
          privateKey: keys.privateKeyJwk,
        );
        wrote = true;
        await step(_store.write(local));
        await step(_api.requestSubscriptionKeys());
      }
      _keys = keys;
      _randomPassword = randomPassword;
      if (server.publicKey == null || server.privateKey == null) {
        final password = generatePassphrase();
        wrote = true;
        await step(_store.write(local.withRandomPassword(password)));
        _randomPassword = password;
        try {
          await step(_persist(password));
        } on RcApiException catch (error) {
          // Jedno ponowienie: serwer, który ciągle odpowiada „klucze już są”, a ich nie
          // oddaje, nie może zapętlić startu (każda próba to nowa para RSA).
          if (error.code != E2eErrorCodes.keysAlreadySet || !retryKeysRace) {
            rethrow;
          }
          // Inne urządzenie zapisało klucze w tym samym czasie: bierzemy tamte.
          log('start: klucze zapisane gdzie indziej');
          await step(_store.delete());
          _keys = null;
          _randomPassword = null;
          _setState(E2eState.notStarted);
          return await _start(retryKeysRace: false);
        }
      }
      _setState(
        _randomPassword != null ? E2eState.savePassword : E2eState.ready,
      );
      _onReady();
    } on Object catch (error) {
      // Błąd operacji, która skończyła się już po zatrzymaniu, to też przerwanie: stan
      // ustawiło zatrzymanie, a strumień stanów może być zamknięty.
      if (error is! _Stopped && epoch == _epoch) {
        log('start: ${_kind(error)}');
        _keys = null;
        _setState(E2eState.error);
        return;
      }
      log('start: przerwany przez zatrzymanie');
      // Zapis mógł skończyć się już po usunięciu kluczy przez [stop].
      if (wrote && _forgottenSince(epoch)) await _store.delete();
    }
  }

  /// Czeka na [operation]; gdy w międzyczasie klient został zatrzymany ([_epoch] inna niż
  /// [epoch]), rzuca [_Stopped].
  Future<T> _inEpoch<T>(int epoch, Future<T> operation) async {
    if (epoch != _epoch) throw const _Stopped();
    final result = await operation;
    if (epoch != _epoch) throw const _Stopped();
    return result;
  }

  bool _samePublicKey(String a, String b) {
    try {
      return decodeJsonObject(a)['n'] == decodeJsonObject(b)['n'];
    } on E2eFormatException {
      return a == b;
    }
  }

  Future<void> _persist(String password, {bool force = false}) async {
    final keys = _keys!;
    final stored = await encryptPrivateKey(
      keys.privateKeyJwk,
      password,
      _api.userId,
    );
    await _api.setUserKeys(
      publicKey: keys.publicKey,
      privateKey: jsonEncode(stored),
      force: force,
    );
  }

  /// Hasło E2E na nowym urządzeniu (stan [E2eState.enterPassword]). Złe hasło:
  /// [E2eWrongPasswordException], stan się nie zmienia.
  Future<void> enterPassword(String password) async {
    final server = _serverKeys;
    if (_state != E2eState.enterPassword || server?.privateKey == null) {
      throw const E2eNotReadyException('klient nie czeka na hasło');
    }
    final epoch = _epoch;
    try {
      final privateKey = await _inEpoch(
        epoch,
        decryptPrivateKey(server!.privateKey!, password, _api.userId),
      );
      final publicKey =
          server.publicKey ?? UserKeyPair.publicFromPrivate(privateKey);
      final UserKeyPair keys;
      try {
        keys = await _inEpoch(
          epoch,
          UserKeyPair.load(publicKey: publicKey, privateKey: privateKey),
        );
      } on E2eFormatException {
        if (epoch != _epoch) throw const _Stopped();
        _setState(E2eState.error);
        rethrow;
      }
      await _inEpoch(
        epoch,
        _store.write(
          E2eLocalKeys(publicKey: publicKey, privateKey: privateKey),
        ),
      );
      _keys = keys;
    } on _Stopped {
      // Wylogowanie w trakcie: zapis mógł się skończyć po usunięciu kluczy.
      if (_forgottenSince(epoch)) await _store.delete();
      throw const E2eNotReadyException('klient zatrzymany');
    }
    _setState(E2eState.ready);
    _onReady();
  }

  /// Użytkownik zapisał losowe hasło (`SAVE_PASSWORD` → `READY`).
  Future<void> confirmPasswordSaved() async {
    if (_state != E2eState.savePassword) return;
    final epoch = _epoch;
    final local = await _store.read();
    if (epoch != _epoch) return;
    if (local != null) await _store.write(local.withoutRandomPassword());
    if (epoch != _epoch) {
      if (_forgottenSince(epoch)) await _store.delete();
      return;
    }
    _randomPassword = null;
    _setState(E2eState.ready);
  }

  /// Nowe hasło E2E (`changePassword`): ten sam klucz prywatny zaszyfrowany nowym hasłem.
  ///
  /// Różnica wobec klienta web: po zmianie losowe hasło przestaje być potrzebne, więc stan
  /// [E2eState.savePassword] przechodzi w [E2eState.ready] (web pokazywałby nowe hasło jako
  /// „do zapisania”).
  Future<void> changePassword(String newPassword) async {
    checkE2ePassword(newPassword);
    if (!isReady || _keys == null) {
      throw const E2eNotReadyException('klucze nie są gotowe');
    }
    final epoch = _epoch;
    await _persist(newPassword, force: true);
    if (_randomPassword != null && epoch == _epoch) {
      final local = await _store.read();
      if (epoch != _epoch) return;
      if (local != null) await _store.write(local.withoutRandomPassword());
      if (epoch != _epoch) {
        if (_forgottenSince(epoch)) await _store.delete();
        return;
      }
      _randomPassword = null;
      _setState(E2eState.ready);
    }
  }

  /// Reset kluczy użytkownika (`users.resetE2EKey`). Serwer **wylogowuje wszystkie sesje**;
  /// po ponownym zalogowaniu [start] utworzy nowe klucze. Stara historia przepada, jeśli nikt
  /// nie przekaże starych kluczy pokoi. Zwykle trzeba podać [twoFactor] (hasło konta).
  Future<void> resetKeys({TwoFactorCode? twoFactor}) async {
    await _api.resetOwnKeys(twoFactor: twoFactor);
    await _store.delete();
    _clearKeys();
    _forgottenAt = _epoch;
    _setState(E2eState.notStarted);
  }

  /// Zatrzymuje klienta (wylogowanie). [forgetLocalKeys] usuwa klucze z urządzenia, jak
  /// klient web przy wylogowaniu.
  Future<void> stop({bool forgetLocalKeys = true}) async {
    if (forgetLocalKeys) await _store.delete();
    _clearKeys();
    if (forgetLocalKeys) _forgottenAt = _epoch;
    _setState(E2eState.disabled);
  }

  void _clearKeys() {
    _epoch++;
    _serverCheckPending = false;
    _distribution?.cancel();
    _distribution = null;
    _keys = null;
    _serverKeys = null;
    _randomPassword = null;
    _sessions.clear();
    _pending.clear();
    _handledSuggested.clear();
    _rejections.clear();
  }

  /// Zamyka strumienie. Po tym klienta nie da się użyć.
  Future<void> dispose() async {
    _clearKeys();
    await idle();
    await _states.close();
    await _roomStates.close();
    await _undecryptable.close();
    await _retries.close();
  }

  void _onReady() {
    for (final rid in {..._rooms.keys, ..._subs.keys}) {
      _syncRoom(rid);
    }
    for (final session in _sessions.values) {
      session.restart();
    }
    if (distributionInterval > Duration.zero && _distribution == null) {
      _distribution = Timer.periodic(
        distributionInterval,
        (_) => track(distributeKeys()),
      );
    }
    track(distributeKeys());
  }

  // --- RoomHost ------------------------------------------------------------------------------

  @override
  RcE2eApi get api => _api;

  @override
  String get userId => _api.userId;

  @override
  UserKeyPair? get userKeys => isReady ? _keys : null;

  @override
  bool get keysReady => isReady && _keys != null;

  @override
  E2eRoomInfo? roomInfo(String rid) => _rooms[rid];

  @override
  E2eSubscriptionKeys? subscriptionKeys(String rid) => _subs[rid];

  @override
  void patchRoom(E2eRoomInfo room) => _rooms[room.rid] = room;

  @override
  void patchSubscription(E2eSubscriptionKeys sub) => _subs[sub.rid] = sub;

  @override
  Future<void> requestRoomKey(String rid, String keyId) async {
    await _requestRoomKey?.call(rid, keyId);
  }

  @override
  void roomStateChanged(String rid, E2eRoomState state) {
    if (!_roomStates.isClosed) _roomStates.add(E2eRoomStateChange(rid, state));
  }

  @override
  void roomKeysChanged(String rid) {
    final ids = _pending.remove(rid) ?? <String>{};
    if (!_retries.isClosed) _retries.add(E2eRetryEvent(rid, ids));
  }

  // --- Pokoje (E2E-02, E2E-05) ---------------------------------------------------------------

  /// Pola E2EE pokoju z synchronizacji albo zdarzenia `rooms-changed`.
  void updateRoom(E2eRoomInfo room) {
    final before = _rooms[room.rid];
    if (room.encrypted) {
      _encryptionDropped.remove(room.rid);
    } else if (before != null && before.encrypted) {
      log('updateRoom ${room.rid}: szyfrowanie wyłączone');
      _encryptionDropped.add(room.rid);
    }
    _rooms[room.rid] = room;
    _syncRoom(room.rid);
  }

  /// Pola E2EE mojej subskrypcji z synchronizacji albo `subscriptions-changed`.
  void updateSubscription(E2eSubscriptionKeys sub) {
    _subs[sub.rid] = sub;
    _syncRoom(sub.rid);
  }

  /// Użytkownik potwierdził, że w pokoju [rid] z wyłączonym szyfrowaniem chce pisać jawnie
  /// (po [E2eBlockReason.encryptionDisabled]).
  void allowPlaintext(String rid) => _encryptionDropped.remove(rid);

  /// Pokój zniknął z listy (wyjście, usunięcie): klucze tego pokoju znikają z pamięci.
  void removeRoom(String rid) {
    _rooms.remove(rid);
    _subs.remove(rid);
    _sessions.remove(rid);
    _pending.remove(rid);
    _handledSuggested.remove(rid);
    _rejections.remove(rid);
    _encryptionDropped.remove(rid);
  }

  /// Synchronizuje sesję pokoju z polami pokoju i subskrypcji (`onSubscriptionChanged` i
  /// `getInstanceByRoomId` klienta web).
  void _syncRoom(String rid) {
    if (!isReady) return;
    final room = _rooms[rid];
    final sub = _subs[rid];
    final encrypted = room?.encrypted ?? false;
    if (!encrypted && sub?.e2eKey == null && sub?.suggestedKey == null) {
      // Bez szyfrowania i bez klucza nie ma czego prowadzić. Sesja z kluczem zostaje (stara
      // historia po wyłączeniu szyfrowania).
      final session = _sessions[rid];
      if (session != null && !session.hasKey) _sessions.remove(rid);
      session?.paused = true;
      return;
    }
    if (room == null) return; // Typ i stan pokoju przyjdą z [updateRoom].
    if (!room.supportsEncryption) {
      _sessions[rid]?.disable();
      return;
    }
    final session = _sessions.putIfAbsent(rid, () => E2eRoomSession(this, rid));
    final roomKeyId = room.e2eKeyId;
    if (session.keyId != null &&
        roomKeyId != null &&
        session.keyId != roomKeyId) {
      session.onRoomKeyReset(roomKeyId);
    }
    session.paused = !encrypted;
    final suggested = sub?.suggestedKey;
    if (suggested != null && _handledSuggested[rid] != suggested) {
      _handledSuggested[rid] = suggested;
      track(_handleSuggestedKey(session, suggested));
    }
    if (sub?.e2eKey != null && session.state == E2eRoomState.waitingKeys) {
      session.keyReceived();
    }
    if (sub != null && sub.oldRoomKeys.isNotEmpty && session.isReady) {
      track(session.refreshOldKeys());
    }
  }

  /// Przyjęcie albo odrzucenie zaproponowanego klucza, bez pętli: najwyżej
  /// [maxRejectionsPerRoom] odrzuceń na pokój w sesji, potem sugestia zostaje bez odpowiedzi
  /// (serwer i tak zdjął mnie z kolejki przy jej zapisie).
  Future<void> _handleSuggestedKey(
    E2eRoomSession session,
    String suggested,
  ) async {
    final rid = session.rid;
    final expected = _rooms[rid]?.e2eKeyId;
    if (await session.importGroupKey(suggested, expectedKeyId: expected)) {
      try {
        await _api.acceptSuggestedGroupKey(rid);
      } on RcException catch (error) {
        log('acceptSuggestedGroupKey: ${_kind(error)}');
        _handledSuggested.remove(rid);
        return;
      }
      final sub = _subs[rid];
      _subs[rid] = E2eSubscriptionKeys(
        rid: rid,
        e2eKey: suggested,
        oldRoomKeys: (sub?.oldRoomKeys.isNotEmpty ?? false)
            ? sub!.oldRoomKeys
            : (sub?.suggestedOldRoomKeys ?? const []),
      );
      session.keyReceived();
      if (session.isReady) await session.refreshOldKeys();
      return;
    }
    if (!keysReady) {
      // Brak moich kluczy to nie wina klucza: nie odrzucam.
      _handledSuggested.remove(rid);
      return;
    }
    final count = _rejections[rid] ?? 0;
    if (count >= maxRejectionsPerRoom) {
      log('suggestedKey $rid: pomijam (limit odrzuceń)');
      return;
    }
    _rejections[rid] = count + 1;
    try {
      await _api.rejectSuggestedGroupKey(rid);
    } on RcException catch (error) {
      log('rejectSuggestedGroupKey: ${_kind(error)}');
    }
  }

  /// Prośba o klucz od innego członka (DDP `stream-notify-user`, zdarzenie
  /// `<moje id>/e2ekeyRequest` z argumentami `[rid, keyId]`).
  Future<void> onKeyRequest(String rid, String keyId) async {
    await _sessions[rid]?.provideKeyToUser(keyId);
  }

  /// Rozdaje klucze oczekującym (`initiateKeyDistribution`): do [roomKeyExchangeSize]
  /// losowych pokoi z oczekującymi, w których mam klucz.
  Future<void> distributeKeys() async {
    if (!keysReady || _distributing) return;
    _distributing = true;
    try {
      final candidates = [
        for (final room in _rooms.values)
          if (room.usersWaitingForKeys.isNotEmpty &&
              room.usersWaitingForKeys.every((u) => u.userId != userId) &&
              (_sessions[room.rid]?.isReady ?? false))
            room.rid,
      ]..shuffle(_random);
      if (candidates.isEmpty) return;
      final sample = candidates.take(roomKeyExchangeSize).toList();
      final waiting = await _api.usersWaitingForGroupKey(sample);
      final keys = <String, List<E2eSuggestedGroupKey>>{};
      for (final MapEntry(key: rid, value: users) in waiting.entries) {
        final session = _sessions[rid];
        if (session == null || users.isEmpty) continue;
        final encrypted = await session.encryptForUsers(users);
        if (encrypted.isNotEmpty) keys[rid] = encrypted;
      }
      if (keys.isEmpty) return;
      await _api.provideSuggestedGroupKeys(keys);
    } on Object catch (error) {
      log('distributeKeys: ${_kind(error)}');
    } finally {
      _distributing = false;
    }
  }

  /// Nowy klucz pokoju (rotacja). Pozostali członkowie dostaną go przez rozdawanie, a starą
  /// historię odszyfrują z `oldRoomKeys`. Wymaga uprawnienia `toggle-room-e2e-encryption`.
  Future<void> resetRoomKey(String rid) async {
    final session = _sessions[rid];
    if (session == null) throw const E2eNotReadyException('pokój bez E2EE');
    await session.resetRoomKey();
  }

  /// Włącza albo wyłącza szyfrowanie pokoju (`rooms.saveRoomSettings`). Po włączeniu w pokoju
  /// bez klucza klient go tworzy. Wymuszone szyfrowanie: [RcApiException]
  /// [E2eErrorCodes.encryptedRoomsEnforced].
  Future<void> setRoomEncrypted(String rid, {required bool encrypted}) async {
    await _api.setRoomEncrypted(rid, encrypted: encrypted);
    final room = _rooms[rid] ?? await _api.roomInfo(rid);
    updateRoom(room.copyWith(encrypted: encrypted));
    // Wyłączenie przez tego klienta: użytkownik wie, że pisze jawnie.
    _encryptionDropped.remove(rid);
  }

  // --- Wiadomości (E2E-03) -------------------------------------------------------------------

  /// Odszyfrowuje surową wiadomość. Nigdy nie rzuca. Wiadomości nieszyfrowane wracają od razu,
  /// bez żadnej pracy kryptograficznej.
  Future<E2eDecryption> decryptMessage(Json raw) async {
    final type = raw['t'];
    if (type == 'message_pinned_e2e') return _decryptPinned(raw);
    if (type != 'e2e') return E2eNotEncrypted(raw);
    final rid = raw['rid'];
    final id = raw['_id'];
    if (rid is! String || id is! String) {
      return E2eUndecryptable(
        undecryptableMessage(raw),
        E2eFailureReason.corrupted,
      );
    }
    final payload = encryptedPayload(raw);
    if (payload == null) {
      return _fail(raw, rid, id, E2eFailureReason.corrupted);
    }
    try {
      final decrypted = await _decryptPayload(rid, payload);
      return E2eDecrypted(decryptedMessage(raw, decrypted));
    } on _Failure catch (failure) {
      return _fail(raw, rid, id, failure.reason);
    }
  }

  /// Odszyfrowuje wiele wiadomości (kolejność zachowana).
  Future<List<E2eDecryption>> decryptMessages(Iterable<Json> raws) =>
      Future.wait(raws.map(decryptMessage));

  /// Wspólne odszyfrowanie treści; błąd to [_Failure] z powodem.
  Future<Json> _decryptPayload(String rid, E2eEncryptedContent payload) async {
    if (!isReady) throw const _Failure(E2eFailureReason.notReady);
    final DecodedContent decoded;
    try {
      decoded = decodeContent(payload);
    } on E2eFormatException {
      throw _Failure(
        payload.algorithm == E2eEncryptedContent.v1 ||
                payload.algorithm == E2eEncryptedContent.v2
            ? E2eFailureReason.corrupted
            : E2eFailureReason.unsupported,
      );
    }
    final session = _sessions[rid];
    if (session == null) throw const _Failure(E2eFailureReason.waitingForKey);
    try {
      return await session.decrypt(decoded);
    } on Object catch (error) {
      throw _Failure(missingKeyReason(error) ?? E2eFailureReason.corrupted);
    }
  }

  Future<E2eDecryption> _decryptPinned(Json raw) async {
    final rid = raw['rid'];
    final attachments = raw['attachments'];
    if (rid is! String ||
        attachments is! List<Object?> ||
        attachments.isEmpty ||
        attachments.first is! Json) {
      return E2eNotEncrypted(raw);
    }
    final first = attachments.first! as Json;
    final payload = E2eEncryptedContent.fromJson(first['content']);
    if (payload == null) return E2eNotEncrypted(raw);
    final id = raw['_id'] is String ? raw['_id']! as String : '';
    try {
      final decrypted = sanitizeDecrypted(await _decryptPayload(rid, payload));
      return E2eDecrypted({
        ...raw,
        'attachments': [
          {...first, 'text': decrypted['msg']}..remove('content'),
          ...attachments.skip(1),
        ],
      });
    } on _Failure catch (failure) {
      _remember(rid, id, failure.reason);
      return E2eUndecryptable({
        ...raw,
        'attachments': [
          {...first, 'text': ''}..remove('content'),
          ...attachments.skip(1),
        ],
      }, failure.reason);
    }
  }

  E2eUndecryptable _fail(
    Json raw,
    String rid,
    String id,
    E2eFailureReason reason,
  ) {
    _remember(rid, id, reason);
    return E2eUndecryptable(undecryptableMessage(raw), reason);
  }

  void _remember(String rid, String id, E2eFailureReason reason) {
    final result = E2eUndecryptable(const {}, reason);
    if (result.retryable && id.isNotEmpty) {
      (_pending[rid] ??= <String>{}).add(id);
    }
    if (!_undecryptable.isClosed) {
      _undecryptable.add(E2eUndecryptableEvent(rid, id, reason));
    }
  }

  /// Odszyfrowuje dowolną zaszyfrowaną treść pokoju (np. `content` pliku z `groups.files`).
  /// Null, gdy się nie da.
  Future<Json?> decryptContent(String rid, E2eEncryptedContent content) async {
    try {
      return await _decryptPayload(rid, content);
    } on _Failure {
      return null;
    }
  }

  /// Szyfruje dowolny obiekt kluczem pokoju (np. metadane pliku).
  Future<E2eEncryptedContent> encryptContent(String rid, Json payload) {
    final blocked = _blockReason(rid);
    if (blocked != null) throw E2eBlockedException(blocked);
    return _sessions[rid]!.encrypt(payload);
  }

  /// Powód blokady albo null, gdy pokój ma gotowy klucz. Pokój nieszyfrowany też blokuje
  /// (tu chodzi o szyfrowanie, a nie o decyzję wysyłki).
  E2eBlockReason? _blockReason(String rid) {
    if (!isReady) return E2eBlockReason.notReady;
    if (!_rooms.containsKey(rid)) return E2eBlockReason.unknownRoom;
    final session = _sessions[rid];
    if (session == null || !session.isReady) {
      return E2eBlockReason.waitingForKey;
    }
    return null;
  }

  /// Czy wiadomość w pokoju [rid] trzeba szyfrować (`shouldConvertSentMessages`).
  ///
  /// Wyłączone E2EE na serwerze: zwykła wysyłka. Pokój nieznany klientowi: blokada (aplikacja
  /// musi przekazać [updateRoom], zanim pozwoli pisać).
  ///
  /// Różnica wobec klienta web: tekst zaczynający się od `/` też jest szyfrowany. Komendy idą
  /// przez `commands.run`, a tu trafia tylko wiadomość (np. nieznana komenda przy
  /// `Message_AllowUnrecognizedSlashCommand`, ścieżka pliku, edycja), której nie wolno
  /// wysłać jawnie; serwer przy `chat.update` nawet jej nie odrzuca.
  E2eOutgoing? _plainOrBlocked(String rid, String text) {
    final room = _rooms[rid];
    if (!_settings.enabled) return const E2eSendPlain();
    if (_state == E2eState.disabled) {
      // Bez secure context (np. web po http) pokój szyfrowany nie dostaje tekstu jawnego.
      return room != null && room.encrypted && !_secureContext
          ? const E2eSendBlocked(E2eBlockReason.notReady)
          : const E2eSendPlain();
    }
    if (room == null) return const E2eSendBlocked(E2eBlockReason.unknownRoom);
    if (!room.encrypted) {
      return _encryptionDropped.contains(rid)
          ? const E2eSendBlocked(E2eBlockReason.encryptionDisabled)
          : const E2eSendPlain();
    }
    if (!room.supportsEncryption) {
      // Pokój „szyfrowany” bez znanego typu (np. niepełne dane): nie zgadujemy.
      return room.type == RoomType.unknown
          ? const E2eSendBlocked(E2eBlockReason.unknownRoom)
          : const E2eSendPlain();
    }
    if (!isReady) return const E2eSendBlocked(E2eBlockReason.notReady);
    final session = _sessions[rid];
    if (session == null || !session.isReady) {
      return const E2eSendBlocked(E2eBlockReason.waitingForKey);
    }
    return null;
  }

  /// Decyzja i treść dla nowej wiadomości tekstowej (z cytatem jako linkiem w tekście).
  /// [attachments] trafiają do szyfrowanej treści (np. przy edycji wiadomości z plikiem).
  Future<E2eOutgoing> prepareText(
    String rid,
    String text, {
    List<Json>? attachments,
  }) async {
    final decision = _plainOrBlocked(rid, text);
    if (decision != null) return decision;
    final content = await _sessions[rid]!.encrypt({
      'msg': text,
      'attachments': ?attachments,
    });
    return E2eSendEncrypted(
      content,
      _settings.mentions ? parseMentions(text, pattern: usernamePattern) : null,
    );
  }

  /// Wysyła wiadomość szyfrowaną. Null: pokój nie wymaga szyfrowania, wyślij zwykłą
  /// wiadomością. Blokada: [E2eBlockedException]. Zwraca surową wiadomość z serwera.
  Future<Json?> sendText({
    required String id,
    required String rid,
    required String text,
    String? threadId,
    bool showInChannel = false,
  }) async {
    final decision = await prepareText(rid, text);
    return switch (decision) {
      E2eSendPlain() => null,
      E2eSendBlocked(:final reason) => throw E2eBlockedException(reason),
      E2eSendEncrypted(:final content, :final mentions) =>
        await _api.sendEncryptedMessage(
          id: id,
          rid: rid,
          content: content,
          mentions: mentions,
          threadId: threadId,
          showInChannel: showInChannel,
        ),
    };
  }

  /// Edycja wiadomości szyfrowanej. [original] to odszyfrowana wiadomość: jej załączniki
  /// (pliki) zostają w nowej treści, jak w kliencie web. Fałsz: pokój nie jest szyfrowany,
  /// edytuj zwykłą wiadomością.
  Future<bool> editText({
    required String rid,
    required String id,
    required String text,
    Json? original,
  }) async {
    final attachments = switch (original?['attachments']) {
      final List<Object?> list when list.isNotEmpty => [
        for (final item in list) ?(item is Json ? item : null),
      ],
      _ => null,
    };
    final decision = await prepareText(rid, text, attachments: attachments);
    switch (decision) {
      case E2eSendPlain():
        return false;
      case E2eSendBlocked(:final reason):
        throw E2eBlockedException(reason);
      case E2eSendEncrypted(:final content, :final mentions):
        await _api.updateEncryptedMessage(
          rid: rid,
          id: id,
          content: content,
          mentions: mentions,
        );
        return true;
    }
  }
}

/// Operację przerwało zatrzymanie klienta ([E2eClient.stop], [E2eClient.resetKeys]).
final class _Stopped implements Exception {
  const _Stopped();
}

/// Powód nieudanego odszyfrowania w obrębie klienta.
final class _Failure implements Exception {
  const _Failure(this.reason);

  final E2eFailureReason reason;
}

String _kind(Object error) => switch (error) {
  RcException(:final message) => 'RcException: $message',
  E2eException() => error.toString(),
  CryptoFailure() => error.toString(),
  _ => 'błąd',
};
