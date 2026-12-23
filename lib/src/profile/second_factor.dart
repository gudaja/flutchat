import 'package:flutter/foundation.dart';
import 'package:rc_core/rc_core.dart';

/// Prośba serwera o drugi składnik przed operacją wrażliwą (zmiana e-maila lub hasła,
/// włączenie i wyłączenie 2FA). Ekran pokazuje pole na hasło albo kod według [method], a cubit
/// powtarza operację z tym, co wpisze użytkownik.
@immutable
final class SecondFactorPrompt {
  const SecondFactorPrompt({
    required this.method,
    this.availableMethods = const [],
    this.invalidCode = false,
    this.codeSent = false,
  });

  factory SecondFactorPrompt.from(RcTwoFactorRequiredException error) =>
      SecondFactorPrompt(
        method: error.method,
        availableMethods: error.availableMethods,
        invalidCode: error.invalidCode,
        codeSent: error.codeSent,
      );

  /// Hasło ([TwoFactorMethod.password]: pusta lista metod oznacza „podaj hasło”), kod
  /// z aplikacji albo kod z e-maila.
  final TwoFactorMethod method;
  final List<TwoFactorMethod> availableMethods;

  /// Poprzednio wpisane hasło albo kod były złe.
  final bool invalidCode;

  /// Serwer właśnie wysłał kod e-mailem.
  final bool codeSent;

  @override
  bool operator ==(Object other) =>
      other is SecondFactorPrompt &&
      other.method == method &&
      listEquals(other.availableMethods, availableMethods) &&
      other.invalidCode == invalidCode &&
      other.codeSent == codeSent;

  @override
  int get hashCode => Object.hash(
    method,
    Object.hashAll(availableMethods),
    invalidCode,
    codeSent,
  );

  @override
  String toString() =>
      'SecondFactorPrompt(${method.name}, invalid: $invalidCode, sent: $codeSent)';
}
