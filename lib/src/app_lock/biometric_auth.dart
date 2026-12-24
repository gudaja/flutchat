import 'package:flutter/foundation.dart';
import 'package:local_auth/local_auth.dart';

/// Wynik sprawdzenia odcisku palca albo twarzy.
enum BiometricOutcome {
  success,

  /// Użytkownik albo system przerwał (inna aplikacja, telefon, przycisk „Anuluj”).
  cancelled,

  /// Za dużo nieudanych prób: system blokuje czytnik na chwilę albo do kodu urządzenia.
  lockedOut,

  /// Czytnika nie ma, nic nie zapisano albo czytnik jest chwilowo niedostępny.
  unavailable,
  failed,
}

/// Odcisk palca albo twarz za własnym interfejsem (PRF-08); implementację (`local_auth`)
/// podaje aplikacja, testy podają atrapę.
abstract interface class BiometricAuth {
  /// Urządzenie ma czytnik i zapisano w nim odcisk albo twarz.
  Future<bool> available();

  /// Okno systemu z [reason]. Nigdy nie rzuca.
  Future<BiometricOutcome> authenticate(String reason);
}

/// [BiometricAuth] na `local_auth`: Android (BiometricPrompt), iOS (Face ID, Touch ID),
/// macOS (Touch ID), Windows (Windows Hello).
final class LocalBiometricAuth implements BiometricAuth {
  LocalBiometricAuth({LocalAuthentication? auth, this._platform})
    : _auth = auth ?? LocalAuthentication();

  final LocalAuthentication _auth;
  final TargetPlatform? _platform;

  @override
  Future<bool> available() async {
    try {
      if (!await _auth.isDeviceSupported()) return false;
      if (!await _auth.canCheckBiometrics) return false;
      return (await _auth.getAvailableBiometrics()).isNotEmpty;
    } on Object catch (error) {
      debugPrint('Biometria: sprawdzenie (${error.runtimeType})');
      return false;
    }
  }

  @override
  Future<BiometricOutcome> authenticate(String reason) async {
    try {
      final ok = await _auth.authenticate(
        localizedReason: reason,
        // Tylko odcisk albo twarz, nie kod urządzenia: kod aplikacji jest osobny.
        // Windows Hello nie pozwala wybrać metody (może przyjąć PIN Windows Hello).
        biometricOnly:
            (_platform ?? defaultTargetPlatform) != TargetPlatform.windows,
      );
      return ok ? BiometricOutcome.success : BiometricOutcome.failed;
    } on LocalAuthException catch (error) {
      return biometricOutcomeOf(error.code);
    } on Object catch (error) {
      debugPrint('Biometria: ${error.runtimeType}');
      return BiometricOutcome.failed;
    }
  }
}

/// Wynik z kodu błędu `local_auth`.
BiometricOutcome biometricOutcomeOf(LocalAuthExceptionCode code) =>
    switch (code) {
      LocalAuthExceptionCode.userCanceled ||
      LocalAuthExceptionCode.systemCanceled ||
      LocalAuthExceptionCode.timeout ||
      LocalAuthExceptionCode.userRequestedFallback ||
      LocalAuthExceptionCode.authInProgress => BiometricOutcome.cancelled,
      LocalAuthExceptionCode.temporaryLockout ||
      LocalAuthExceptionCode.biometricLockout => BiometricOutcome.lockedOut,
      LocalAuthExceptionCode.noBiometricsEnrolled ||
      LocalAuthExceptionCode.noBiometricHardware ||
      LocalAuthExceptionCode.noCredentialsSet ||
      LocalAuthExceptionCode.biometricHardwareTemporarilyUnavailable ||
      LocalAuthExceptionCode.uiUnavailable => BiometricOutcome.unavailable,
      LocalAuthExceptionCode.deviceError ||
      LocalAuthExceptionCode.unknownError => BiometricOutcome.failed,
    };

/// Odcisk palca albo twarz tej platformy; null w przeglądarce i na Linuksie (`local_auth`
/// ich tam nie obsługuje, więc opcji nie ma).
BiometricAuth? platformBiometrics() {
  if (kIsWeb) return null;
  return switch (defaultTargetPlatform) {
    TargetPlatform.android ||
    TargetPlatform.iOS ||
    TargetPlatform.macOS ||
    TargetPlatform.windows => LocalBiometricAuth(),
    _ => null,
  };
}
