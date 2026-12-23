import 'dart:async';

import 'package:flutchat/src/e2ee/e2ee_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_e2ee/rc_e2ee.dart';

/// Hasło w testach: nie jest prawdziwym hasłem żadnego konta.
const testE2eePassword = 'ptak lampa rzeka okno';

/// [E2eeCubit] bez klienta E2EE: stan ustawia test, operacje zapisują wywołania i zmieniają
/// stan jak prawdziwy klient (złe hasło, reset z drugim składnikiem, błąd sieci).
class FakeE2eeCubit extends Cubit<E2eeStatus> implements E2eeCubit {
  FakeE2eeCubit([super.initialState = const E2eeStatus()]);

  /// Stan „zapisz hasło” z losowym hasłem testowym.
  FakeE2eeCubit.savePassword({bool keysPersistent = true})
    : this(
        E2eeStatus(
          state: E2eState.savePassword,
          passwordToSave: testE2eePassword,
          keysPersistent: keysPersistent,
        ),
      );

  final calls = <String>[];

  /// Hasło, które `enterPassword` przyjmie.
  String correctPassword = testE2eePassword;

  /// Następna operacja kończy się tym błędem.
  E2eeFailure? nextFailure;

  /// Reset wymaga drugiego składnika, dopóki nie przyjdzie kod.
  RcTwoFactorRequiredException? resetChallenge;
  TwoFactorCode? lastTwoFactor;

  /// Operacje czekają na ten zamek (sprawdzanie stanu „w trakcie”).
  Completer<void>? gate;

  final roomStates = <String, StreamController<E2eRoomState?>>{};
  final roomStateNow = <String, E2eRoomState?>{};
  final encryptedChanges = <(String, bool)>[];
  Exception? setEncryptedError;

  void set(E2eeStatus status) => emit(status);

  void setRoom(String rid, E2eRoomState? state) {
    roomStateNow[rid] = state;
    roomStates[rid]?.add(state);
  }

  Future<void> _run(String name, E2eeStatus Function() onSuccess) async {
    calls.add(name);
    emit(_with(busy: true));
    await gate?.future;
    final failure = nextFailure;
    nextFailure = null;
    if (isClosed) return;
    emit(failure == null ? onSuccess() : _with(failure: failure));
  }

  E2eeStatus _with({
    E2eState? state,
    bool busy = false,
    E2eeFailure? failure,
    RcTwoFactorRequiredException? twoFactor,
    String? passwordToSave,
  }) => E2eeStatus(
    state: state ?? this.state.state,
    passwordToSave:
        passwordToSave ??
        ((state ?? this.state.state) == E2eState.savePassword
            ? this.state.passwordToSave
            : null),
    busy: busy,
    failure: failure,
    twoFactor: twoFactor,
    keysPersistent: this.state.keysPersistent,
  );

  @override
  Stream<E2eRoomState?> watchRoom(String rid) async* {
    final controller = roomStates[rid] ??= StreamController.broadcast();
    yield roomStateNow[rid];
    yield* controller.stream;
  }

  @override
  Future<void> enterPassword(String password) => _run(
    'enterPassword',
    () => password == correctPassword
        ? _with(state: E2eState.ready)
        : _with(failure: E2eeFailure.wrongPassword),
  );

  @override
  Future<void> confirmPasswordSaved() =>
      _run('confirmPasswordSaved', () => _with(state: E2eState.ready));

  @override
  Future<void> changePassword(String password) =>
      _run('changePassword:${password.length}', _with);

  @override
  Future<void> resetKeys({TwoFactorCode? twoFactor}) {
    lastTwoFactor = twoFactor;
    final challenge = resetChallenge;
    return _run('resetKeys', () {
      if (challenge != null && twoFactor == null) {
        return _with(
          failure: E2eeFailure.twoFactorRequired,
          twoFactor: challenge,
        );
      }
      keysWereReset = true;
      return _with(state: E2eState.notStarted);
    });
  }

  @override
  bool keysWereReset = false;

  @override
  Future<void> retry() => _run('retry', () => _with(state: E2eState.ready));

  @override
  Future<void> allowPlaintext(String rid) async => calls.add('allow:$rid');

  @override
  Future<void> setRoomEncrypted(String rid, {required bool encrypted}) async {
    calls.add('setRoomEncrypted:$rid:$encrypted');
    if (setEncryptedError case final error?) throw error;
    encryptedChanges.add((rid, encrypted));
  }

  @override
  E2eRoomState? roomState(String rid) => roomStateNow[rid];

  /// Następny reset klucza pokoju kończy się tym błędem.
  Exception? resetRoomKeyError;

  @override
  Future<void> resetRoomKey(String rid) async {
    calls.add('resetRoomKey:$rid');
    if (resetRoomKeyError case final error?) throw error;
    setRoom(rid, E2eRoomState.ready);
  }

  @override
  Future<void> requestRoomKey(String rid) async =>
      calls.add('requestRoomKey:$rid');

  @override
  Future<void> close() async {
    for (final controller in roomStates.values) {
      await controller.close();
    }
    return super.close();
  }
}
