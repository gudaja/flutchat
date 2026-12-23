import 'dart:async';

import 'package:flutchat/src/app/failures.dart';
import 'package:flutchat/src/profile/second_factor.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:rc_core/rc_core.dart';

enum TwoFactorStatus { loading, ready, failed }

/// Operacja 2FA, która może czekać na drugi składnik.
enum TwoFactorAction {
  enableTotp,
  verifyTotp,
  disableTotp,
  regenerateCodes,
  enableEmail,
  disableEmail,
}

@immutable
final class TwoFactorState {
  const TwoFactorState({
    this.status = TwoFactorStatus.loading,
    this.profile,
    this.settings = const TwoFactorSettings(),
    this.setup,
    this.backupCodes,
    this.remainingCodes,
    this.busy,
    this.invalidCode = false,
    this.secondFactor,
    this.failure,
  });

  final TwoFactorStatus status;
  final UserProfile? profile;
  final TwoFactorSettings settings;

  /// Trwa włączanie TOTP: sekret i adres `otpauth://` do kodu QR. Ekran prosi o kod
  /// z aplikacji i woła [TwoFactorCubit.verifyTotp].
  final TotpSetup? setup;

  /// Kody zapasowe do pokazania jeden raz (po włączeniu TOTP albo wygenerowaniu nowych).
  /// Po [TwoFactorCubit.acknowledgeCodes] znikają ze stanu.
  final List<String>? backupCodes;

  /// Ile kodów zapasowych zostało; null, gdy TOTP jest wyłączone albo jeszcze nie wiadomo.
  final int? remainingCodes;

  /// Operacja w toku.
  final TwoFactorAction? busy;

  /// Ostatni kod z aplikacji (włączenie, wyłączenie, nowe kody) był zły.
  final bool invalidCode;

  /// Serwer żąda hasła albo kodu przed operacją: [TwoFactorCubit.confirmSecondFactor].
  final SecondFactorPrompt? secondFactor;
  final Failure? failure;

  bool get totpEnabled => profile?.totpEnabled ?? false;
  bool get emailEnabled => profile?.emailTwoFactorEnabled ?? false;

  /// TOTP można włączyć: serwer pozwala, jeszcze nie jest włączone i nic nie trwa.
  bool get canEnableTotp =>
      status == TwoFactorStatus.ready &&
      settings.totp &&
      !totpEnabled &&
      setup == null &&
      busy == null;

  /// Kody e-mailem można włączyć (serwer wymaga potwierdzonego adresu).
  bool get canEnableEmail =>
      status == TwoFactorStatus.ready &&
      settings.email &&
      !emailEnabled &&
      (profile?.emailVerified ?? false) &&
      busy == null;

  TwoFactorState copyWith({
    TwoFactorStatus? status,
    UserProfile? profile,
    TwoFactorSettings? settings,
    TotpSetup? Function()? setup,
    List<String>? Function()? backupCodes,
    int? Function()? remainingCodes,
    TwoFactorAction? Function()? busy,
    bool? invalidCode,
    SecondFactorPrompt? Function()? secondFactor,
    Failure? Function()? failure,
  }) => TwoFactorState(
    status: status ?? this.status,
    profile: profile ?? this.profile,
    settings: settings ?? this.settings,
    setup: setup == null ? this.setup : setup(),
    backupCodes: backupCodes == null ? this.backupCodes : backupCodes(),
    remainingCodes: remainingCodes == null
        ? this.remainingCodes
        : remainingCodes(),
    busy: busy == null ? this.busy : busy(),
    invalidCode: invalidCode ?? this.invalidCode,
    secondFactor: secondFactor == null ? this.secondFactor : secondFactor(),
    failure: failure == null ? this.failure : failure(),
  );

  @override
  bool operator ==(Object other) =>
      other is TwoFactorState &&
      other.status == status &&
      other.profile == profile &&
      other.settings == settings &&
      other.setup == setup &&
      listEquals(other.backupCodes, backupCodes) &&
      other.remainingCodes == remainingCodes &&
      other.busy == busy &&
      other.invalidCode == invalidCode &&
      other.secondFactor == secondFactor &&
      other.failure == failure;

  @override
  int get hashCode => Object.hash(
    status,
    profile,
    settings,
    setup,
    backupCodes == null ? null : Object.hashAll(backupCodes!),
    remainingCodes,
    busy,
    invalidCode,
    secondFactor,
    failure,
  );

  /// Bez sekretu i kodów.
  @override
  String toString() =>
      'TwoFactorState($status, totp: $totpEnabled, email: $emailEnabled, '
      'setup: ${setup != null}, codes: ${backupCodes?.length}, '
      'remaining: $remainingCodes, busy: $busy, invalid: $invalidCode, '
      '$secondFactor, $failure)';
}

/// Zarządzanie 2FA (PRF-07): TOTP (sekret, kod QR, potwierdzenie, kody zapasowe, wyłączenie)
/// i kody e-mailem.
///
/// Włączenie TOTP i wyłączenie kodów e-mail serwer chroni drugim składnikiem bez pamiętania
/// wcześniejszej weryfikacji, więc obie kończą się zwykle [TwoFactorState.secondFactor]
/// (hasło, a przy włączonym 2FA kod). Hasło idzie potem także do potwierdzenia TOTP
/// (`users.validateTotp` też żąda składnika); kod e-mail jest jednorazowy, więc o kolejny
/// serwer prosi sam. Poza tym cubit składnika nie pamięta. Sekretu i kodów
/// zapasowych nie zapisuje ani nie loguje: są tylko w stanie, do [cancelEnrollment] albo
/// [acknowledgeCodes].
///
/// Uwaga dla ekranu: potwierdzenie TOTP i włączenie kodów e-mail wylogowują na serwerze
/// wszystkie inne sesje użytkownika.
class TwoFactorCubit extends Cubit<TwoFactorState> {
  TwoFactorCubit({
    required this._rest,
    Stream<RealtimeEvent>? events,
    Stream<ServerSettings>? settings,
  }) : super(const TwoFactorState()) {
    _events = events?.listen(_onEvent, onError: (Object _) {});
    _settings = settings?.listen(
      (value) => emit(state.copyWith(settings: TwoFactorSettings.of(value))),
      onError: (Object _) {},
    );
    unawaited(refresh());
  }

  final RcRestApi _rest;
  StreamSubscription<RealtimeEvent>? _events;
  StreamSubscription<ServerSettings>? _settings;

  /// Operacja czekająca na drugi składnik i jej kod z aplikacji.
  ({TwoFactorAction action, String code})? _pending;

  /// Hasło (jako skrót) podane przy włączaniu TOTP, do potwierdzenia kodem. Tylko hasło:
  /// kod e-mail serwer zużywa przy pierwszym użyciu, a powtórzony liczyłby się jako zła
  /// próba (`Accounts_TwoFactorAuthentication_Max_Invalid_Email_Code_Attempts`).
  TwoFactorCode? _enrollment;

  /// Numer bieżącego włączania TOTP: [cancelEnrollment] i [close] go zmieniają, więc
  /// odpowiedź przerwanego włączania nie pokazuje sekretu ani nie zapamiętuje składnika.
  var _enrollmentGeneration = 0;

  /// Numer bieżącego odczytu: starszy odczyt nie nadpisuje nowszego.
  var _generation = 0;

  /// Odczytuje profil (włączone metody) i liczbę kodów zapasowych.
  Future<void> refresh() async {
    final generation = ++_generation;
    try {
      final profile = await _rest.profile();
      if (isClosed || generation != _generation) return;
      // TOTP włączone gdzie indziej (inne urządzenie, sekret innego włączania): to włączanie
      // już się nie uda, a sekret i hasło nie są potrzebne.
      final stale =
          profile.totpEnabled &&
          state.setup != null &&
          state.busy != TwoFactorAction.verifyTotp;
      if (stale) {
        _enrollment = null;
        _enrollmentGeneration++;
        if (_pending?.action == TwoFactorAction.verifyTotp) _pending = null;
      }
      emit(
        state.copyWith(
          status: TwoFactorStatus.ready,
          profile: profile,
          setup: stale ? () => null : null,
          invalidCode: stale ? false : null,
          secondFactor: stale && _pending == null ? () => null : null,
          remainingCodes: profile.totpEnabled ? null : () => null,
          failure: state.status == TwoFactorStatus.failed ? () => null : null,
        ),
      );
      if (profile.totpEnabled) await _loadRemaining(generation);
    } on RcException catch (error) {
      if (isClosed || generation != _generation) return;
      if (state.profile == null) {
        emit(
          state.copyWith(
            status: TwoFactorStatus.failed,
            failure: () => Failure.fromRc(error),
          ),
        );
      }
    }
  }

  Future<void> _loadRemaining(int generation) async {
    try {
      final remaining = await _rest.backupCodesRemaining();
      if (isClosed || generation != _generation) return;
      emit(state.copyWith(remainingCodes: () => remaining));
    } on RcException {
      // Liczba kodów to tylko informacja.
    }
  }

  void _onEvent(RealtimeEvent event) {
    if (event is OwnUserChanged && UserProfile.isAffectedBy(event.diff)) {
      unawaited(refresh());
    }
  }

  /// Pierwszy krok włączenia TOTP: sekret i adres do kodu QR w [TwoFactorState.setup].
  Future<void> startTotp() async {
    if (!state.canEnableTotp) return;
    await _run(TwoFactorAction.enableTotp, '', null);
  }

  /// Potwierdza TOTP kodem z aplikacji; kody zapasowe trafiają do
  /// [TwoFactorState.backupCodes].
  Future<void> verifyTotp(String code) async {
    final clean = _clean(code);
    if (state.setup == null || state.busy != null || clean.isEmpty) return;
    await _run(TwoFactorAction.verifyTotp, clean, _enrollment);
  }

  /// Przerywa włączanie TOTP (sekret znika ze stanu; serwer i tak go nie włączy bez kodu).
  void cancelEnrollment() {
    _enrollment = null;
    _enrollmentGeneration++;
    if (_pending?.action == TwoFactorAction.verifyTotp) _pending = null;
    emit(
      state.copyWith(
        setup: () => null,
        invalidCode: false,
        secondFactor: _pending == null ? () => null : null,
      ),
    );
  }

  /// Wyłącza TOTP kodem z aplikacji albo kodem zapasowym.
  Future<void> disableTotp(String code) async {
    final clean = _clean(code);
    if (!state.totpEnabled || state.busy != null || clean.isEmpty) return;
    await _run(TwoFactorAction.disableTotp, clean, null);
  }

  /// Nowe kody zapasowe w miejsce starych (potwierdzenie kodem z aplikacji).
  Future<void> regenerateCodes(String code) async {
    final clean = _clean(code);
    if (!state.totpEnabled || state.busy != null || clean.isEmpty) return;
    await _run(TwoFactorAction.regenerateCodes, clean, null);
  }

  /// Użytkownik zapisał kody zapasowe: usuwa je ze stanu.
  void acknowledgeCodes() => emit(state.copyWith(backupCodes: () => null));

  Future<void> enableEmail() async {
    if (!state.canEnableEmail) return;
    await _run(TwoFactorAction.enableEmail, '', null);
  }

  Future<void> disableEmail() async {
    if (!state.emailEnabled || state.busy != null) return;
    await _run(TwoFactorAction.disableEmail, '', null);
  }

  /// Powtarza operację czekającą na drugi składnik z hasłem albo kodem użytkownika.
  Future<void> confirmSecondFactor(String input) async {
    final prompt = state.secondFactor;
    final pending = _pending;
    if (prompt == null ||
        pending == null ||
        state.busy != null ||
        input.trim().isEmpty) {
      return;
    }
    await _run(
      pending.action,
      pending.code,
      TwoFactorCode.forMethod(prompt.method, input),
    );
  }

  void cancelSecondFactor() {
    _pending = null;
    emit(state.copyWith(secondFactor: () => null));
  }

  Future<void> _run(
    TwoFactorAction action,
    String code,
    TwoFactorCode? twoFactor,
  ) async {
    emit(
      state.copyWith(
        busy: () => action,
        invalidCode: false,
        failure: () => null,
      ),
    );
    final enrollment = _enrollmentGeneration;
    // Włączanie przerwane w trakcie żądania: bez sekretu, prośby o składnik i błędu kodu.
    // Udane potwierdzenie i tak pokazuje kody, bo serwer już włączył TOTP.
    bool cancelled() =>
        (action == TwoFactorAction.enableTotp ||
            action == TwoFactorAction.verifyTotp) &&
        enrollment != _enrollmentGeneration;
    try {
      switch (action) {
        case TwoFactorAction.enableTotp:
          final setup = await _rest.enableTotp(twoFactor: twoFactor);
          if (isClosed) return;
          if (cancelled()) return _done();
          _enrollment = null;
          _remember(twoFactor);
          _done(setup: () => setup);
        case TwoFactorAction.verifyTotp:
          final codes = await _rest.verifyTotp(code, twoFactor: twoFactor);
          _enrollment = null;
          _done(setup: () => null, backupCodes: () => codes);
          await refresh();
        case TwoFactorAction.disableTotp:
          if (await _rest.disableTotp(code)) {
            _done(backupCodes: () => null);
            await refresh();
          } else {
            _done(invalidCode: true);
          }
        case TwoFactorAction.regenerateCodes:
          final codes = await _rest.regenerateBackupCodes(code);
          _done(backupCodes: () => codes, remainingCodes: codes.length);
        case TwoFactorAction.enableEmail:
          await _rest.enableEmailTwoFactor();
          _done();
          await refresh();
        case TwoFactorAction.disableEmail:
          await _rest.disableEmailTwoFactor(twoFactor: twoFactor);
          _done();
          await refresh();
      }
    } on RcTwoFactorRequiredException catch (error) {
      if (isClosed) return;
      if (cancelled()) return _done();
      // Serwer odrzucił zapamiętane hasło (np. zmienione w trakcie): nie powtarzać go.
      if (action == TwoFactorAction.verifyTotp) _enrollment = null;
      _pending = (action: action, code: code);
      emit(
        state.copyWith(
          busy: () => null,
          secondFactor: () => SecondFactorPrompt.from(error),
        ),
      );
    } on RcException catch (error) {
      if (isClosed) return;
      if (cancelled()) return _done();
      if (error is RcApiException &&
          error.code == ProfileErrorCodes.invalidTotp) {
        // Drugi składnik przeszedł, zły był tylko kod z aplikacji.
        if (action == TwoFactorAction.verifyTotp) _remember(twoFactor);
        _done(invalidCode: true);
        return;
      }
      _pending = null;
      emit(
        state.copyWith(
          busy: () => null,
          secondFactor: () => null,
          failure: () => Failure.fromRc(error),
        ),
      );
    }
  }

  void _done({
    TotpSetup? Function()? setup,
    List<String>? Function()? backupCodes,
    int? remainingCodes,
    bool invalidCode = false,
  }) {
    if (isClosed) return;
    _pending = null;
    emit(
      state.copyWith(
        busy: () => null,
        setup: setup,
        backupCodes: backupCodes,
        remainingCodes: remainingCodes == null ? null : () => remainingCodes,
        invalidCode: invalidCode,
        secondFactor: () => null,
      ),
    );
  }

  /// Zapamiętuje składnik do potwierdzenia TOTP, jeśli to hasło i serwer je przyjął.
  void _remember(TwoFactorCode? twoFactor) {
    if (twoFactor == null) return;
    _enrollment = twoFactor.method == TwoFactorMethod.password
        ? twoFactor
        : null;
  }

  static String _clean(String code) => code.replaceAll(RegExp(r'\s'), '');

  @override
  Future<void> close() async {
    _pending = null;
    _enrollment = null;
    _enrollmentGeneration++;
    await _events?.cancel();
    await _settings?.cancel();
    return super.close();
  }
}
