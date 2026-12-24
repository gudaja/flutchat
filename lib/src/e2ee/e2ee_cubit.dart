import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_e2ee/rc_e2ee.dart';

/// Co się nie udało w ostatniej operacji na kluczach E2EE (do komunikatu na ekranie).
enum E2eeFailure {
  /// Złe hasło E2E (klucza prywatnego nie da się nim odszyfrować).
  wrongPassword,

  /// Hasło, którego nie przyjmie klient web: puste albo ze znakami spoza Latin-1 (np. „ą”).
  invalidPassword,

  /// Serwer chce kodu drugiego składnika (reset kluczy): zapytaj o kod i wywołaj jeszcze raz.
  twoFactorRequired,

  /// Brak sieci albo błąd serwera; można ponowić.
  network,

  /// Operacja niedozwolona w tym stanie (np. zmiana hasła bez gotowych kluczy).
  notAllowed,
}

/// Stan E2EE konta dla ekranów.
@immutable
final class E2eeStatus {
  const E2eeStatus({
    this.state = E2eState.notStarted,
    this.passwordToSave,
    this.busy = false,
    this.failure,
    this.twoFactor,
    this.keysPersistent = true,
  });

  /// Stan kluczy użytkownika ([E2eState]).
  final E2eState state;

  /// Losowe hasło E2E do pokazania użytkownikowi w stanie [E2eState.savePassword]. Nigdy
  /// nie trafia do logów ani do bazy.
  final String? passwordToSave;

  /// Trwa operacja (hasło, zmiana, reset).
  final bool busy;
  final E2eeFailure? failure;

  /// Wyzwanie drugiego składnika przy [E2eeFailure.twoFactorRequired].
  final RcTwoFactorRequiredException? twoFactor;

  /// Fałsz, gdy klucze są tylko w pamięci (brak systemowego magazynu haseł): po zamknięciu
  /// programu trzeba podać hasło E2E, a niezapisane losowe hasło przepada.
  final bool keysPersistent;

  /// Szyfrowanie działa (wiadomości i pliki w pokojach szyfrowanych).
  bool get isReady => state == E2eState.ready || state == E2eState.savePassword;

  /// Trzeba podać hasło E2E (nowe urządzenie albo klucze usunięte przy wylogowaniu).
  bool get needsPassword => state == E2eState.enterPassword;

  E2eeStatus _copy({
    E2eState? state,
    String? passwordToSave,
    bool? busy,
    E2eeFailure? failure,
    RcTwoFactorRequiredException? twoFactor,
    bool? keysPersistent,
  }) => E2eeStatus(
    state: state ?? this.state,
    passwordToSave: passwordToSave,
    busy: busy ?? this.busy,
    failure: failure,
    twoFactor: twoFactor,
    keysPersistent: keysPersistent ?? this.keysPersistent,
  );

  @override
  bool operator ==(Object other) =>
      other is E2eeStatus &&
      other.state == state &&
      other.passwordToSave == passwordToSave &&
      other.busy == busy &&
      other.failure == failure &&
      identical(other.twoFactor, twoFactor) &&
      other.keysPersistent == keysPersistent;

  @override
  int get hashCode => Object.hash(
    state,
    passwordToSave,
    busy,
    failure,
    twoFactor,
    keysPersistent,
  );

  // Bez hasła: stan trafia do logów błędów i komunikatów testów.
  @override
  String toString() =>
      'E2eeStatus(${state.name}, busy: $busy, failure: ${failure?.name}, '
      'persistent: $keysPersistent)';
}

/// Klucze E2EE konta dla ekranów: stan, hasło do zapisania, podanie hasła na nowym urządzeniu,
/// zmiana hasła, reset kluczy, stan klucza pokoju, prośba o klucz, szyfrowanie pokoju i zgoda
/// na jawną wysyłkę.
///
/// Klient E2EE ([E2eClient]) należy do konta; cubit go nie zamyka. Parametr `keysPersistent` mówi, czy
/// magazyn kluczy przetrwa zamknięcie programu (sprawdzane przy każdej zmianie stanu, bo
/// magazyn może przejść na pamięć po błędzie zapisu).
class E2eeCubit extends Cubit<E2eeStatus> {
  E2eeCubit(
    this._client, {
    required this._allowPlaintext,
    bool Function()? keysPersistent,
  }) : _keysPersistent = keysPersistent ?? _alwaysPersistent,
       super(E2eeStatus(state: _client.state)) {
    _emitClient();
    _subscription = _client.states.listen((_) => _emitClient());
  }

  final E2eClient _client;
  final Future<void> Function(String rid) _allowPlaintext;
  final bool Function() _keysPersistent;
  late final StreamSubscription<E2eState> _subscription;

  static bool _alwaysPersistent() => true;

  void _emitClient() {
    if (isClosed) return;
    emit(
      state._copy(
        state: _client.state,
        passwordToSave: _client.passwordToSave,
        failure: state.failure,
        twoFactor: state.twoFactor,
        keysPersistent: _keysPersistent(),
      ),
    );
  }

  /// Stan klucza pokoju [rid]: najpierw bieżący, potem każda zmiana (null: pokój nieznany
  /// klientowi albo nieszyfrowany).
  Stream<E2eRoomState?> watchRoom(String rid) => Stream.multi((sink) {
    // Subskrypcja zmian przed odczytem bieżącego stanu: zmiana między nimi nie ginie.
    final changes = _client.roomStates
        .where((change) => change.rid == rid)
        .listen(
          (change) => sink.add(change.state),
          onError: sink.addError,
          onDone: sink.close,
        );
    sink
      ..add(_client.roomState(rid))
      ..onCancel = changes.cancel;
  });

  /// Hasło E2E na nowym urządzeniu (stan [E2eState.enterPassword]).
  Future<void> enterPassword(String password) =>
      _run(() => _client.enterPassword(password));

  /// Użytkownik zapisał hasło z [E2eeStatus.passwordToSave].
  Future<void> confirmPasswordSaved() => _run(_client.confirmPasswordSaved);

  /// Nowe hasło E2E (klucz prywatny na serwerze zaszyfrowany od nowa).
  Future<void> changePassword(String password) =>
      _run(() => _client.changePassword(password));

  /// Usuwa klucze użytkownika na serwerze i tworzy nowe. Wiadomości zaszyfrowane starymi
  /// kluczami zostają nieczytelne. [twoFactor]: kod po [E2eeFailure.twoFactorRequired].
  ///
  /// Serwer przy tym wylogowuje wszystkie sesje konta, więc zwykle zaraz potem przychodzi
  /// odrzucenie tokenu; [keysWereReset] mówi, skąd się wzięło (NAP-25).
  Future<void> resetKeys({TwoFactorCode? twoFactor}) => _run(() async {
    await _client.resetKeys(twoFactor: twoFactor);
    keysWereReset = true;
    await _client.start();
  });

  /// Klucze konta zresetowano w tej sesji ([resetKeys]).
  bool keysWereReset = false;

  /// Ponowny start po błędzie ([E2eState.error]).
  Future<void> retry() => _run(_client.start);

  /// Zgoda na jawne wysłanie wiadomości czekających w pokoju, który przestał być szyfrowany
  /// (`E2eSendBlockReason.encryptionDisabled`).
  Future<void> allowPlaintext(String rid) => _allowPlaintext(rid);

  /// Włącza albo wyłącza szyfrowanie pokoju [rid] (`rooms.saveRoomSettings`). Rzuca
  /// [RcException] (np. brak uprawnień albo [E2eErrorCodes.encryptedRoomsEnforced]).
  Future<void> setRoomEncrypted(String rid, {required bool encrypted}) =>
      _client.setRoomEncrypted(rid, encrypted: encrypted);

  /// Bieżący stan klucza pokoju [rid] (null: pokój nieznany klientowi albo nieszyfrowany).
  E2eRoomState? roomState(String rid) => _client.roomState(rid);

  /// Nowy klucz pokoju [rid] (`e2e.resetRoomKey`, NAP-25); pozostali członkowie z kluczem
  /// dostaną go z kolejki serwera. Rzuca [RcException] (np. brak uprawnień) albo
  /// [E2eNotReadyException].
  Future<void> resetRoomKey(String rid) => _client.resetRoomKey(rid);

  /// Prosi pozostałych członków o klucz pokoju [rid] (stan [E2eRoomState.waitingKeys]).
  /// Bez klucza pokoju albo połączenia nic nie robi.
  Future<void> requestRoomKey(String rid) async {
    // Bez klucza sesja pokoju nie zna jeszcze id: bierzemy id klucza z pokoju.
    final keyId = _client.roomInfo(rid)?.e2eKeyId ?? _client.roomKeyId(rid);
    if (keyId == null) return;
    await _client.requestRoomKey(rid, keyId);
  }

  Future<void> _run(Future<void> Function() action) async {
    if (state.busy) return;
    emit(state._copy(busy: true, passwordToSave: _client.passwordToSave));
    E2eeFailure? failure;
    RcTwoFactorRequiredException? twoFactor;
    try {
      await action();
    } on E2eWrongPasswordException {
      failure = E2eeFailure.wrongPassword;
    } on E2eInvalidPasswordException {
      failure = E2eeFailure.invalidPassword;
    } on E2eNotReadyException {
      failure = E2eeFailure.notAllowed;
    } on RcTwoFactorRequiredException catch (error) {
      failure = E2eeFailure.twoFactorRequired;
      twoFactor = error;
    } on RcException {
      failure = E2eeFailure.network;
    } on E2eException {
      failure = E2eeFailure.notAllowed;
    }
    if (isClosed) return;
    emit(
      state._copy(
        state: _client.state,
        passwordToSave: _client.passwordToSave,
        busy: false,
        failure: failure,
        twoFactor: twoFactor,
        keysPersistent: _keysPersistent(),
      ),
    );
  }

  @override
  Future<void> close() async {
    await _subscription.cancel();
    return super.close();
  }
}
