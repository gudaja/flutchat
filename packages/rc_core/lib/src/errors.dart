import 'package:rc_core/src/models/message.dart';

/// Błąd komunikacji z serwerem. Warstwy sieciowe rzucają wyłącznie te typy.
sealed class RcException implements Exception {
  const RcException(this.message);

  /// Opis techniczny do logów. Teksty dla użytkownika tworzy aplikacja na podstawie typu.
  final String message;

  @override
  String toString() => '$runtimeType: $message';
}

/// Brak połączenia, przekroczony czas albo przerwane żądanie. Nie wiadomo, czy serwer wykonał operację.
final class RcNetworkException extends RcException {
  const RcNetworkException(super.message);
}

/// Operację przerwał klient (`RcCancelToken`). Jak każdy [RcNetworkException] nie mówi, czy
/// serwer zdążył ją wykonać; przerwanie wysyłki pliku przed odpowiedzią zostawia najwyżej plik
/// tymczasowy, który serwer sam usuwa.
final class RcCancelledException extends RcNetworkException {
  const RcCancelledException(super.message);
}

/// Adres nie prowadzi do serwera Rocket.Chat.
final class RcNotAServerException extends RcException {
  const RcNotAServerException(super.message);
}

/// Zły login lub hasło albo nieważny token.
final class RcUnauthorizedException extends RcException {
  const RcUnauthorizedException(super.message);
}

/// Sposób podania drugiego składnika logowania.
enum TwoFactorMethod { totp, email, password }

/// Serwer wymaga drugiego składnika. Należy powtórzyć tę samą operację z kodem.
final class RcTwoFactorRequiredException extends RcException {
  const RcTwoFactorRequiredException(
    super.message, {
    required this.method,
    this.availableMethods = const [],
    this.invalidCode = false,
    this.codeSent = false,
  });

  final TwoFactorMethod method;
  final List<TwoFactorMethod> availableMethods;

  /// Podany kod był błędny (a nie: jeszcze go nie podano).
  final bool invalidCode;

  /// Serwer wysłał kod e-mailem.
  final bool codeSent;
}

/// Przekroczony limit żądań.
final class RcRateLimitedException extends RcException {
  const RcRateLimitedException(super.message, {this.retryAfter});

  final Duration? retryAfter;
}

/// Brak uprawnień do operacji.
final class RcForbiddenException extends RcException {
  const RcForbiddenException(super.message, {this.code});

  final String? code;
}

/// Każda inna odmowa serwera.
final class RcApiException extends RcException {
  const RcApiException(
    super.message, {
    this.code,
    this.statusCode,
    this.serverReason,
  });

  /// Kod serwera, np. `error-message-size-exceeded`.
  final String? code;
  final int? statusCode;

  /// Opis odmowy od serwera (`reason` z `Meteor.Error`), po angielsku, np. „Field dzial is
  /// required”. Null, gdy serwer go nie podał.
  final String? serverReason;
}

/// Usunięcie konta, które jest jedynym właścicielem pokoi (`user-last-owner`): serwer czeka na
/// zgodę (`confirmRelinquish`). Listy zawierają nazwy pokoi.
final class RcLastOwnerException extends RcApiException {
  const RcLastOwnerException(
    super.message, {
    this.changeOwner = const [],
    this.removed = const [],
  }) : super(code: 'user-last-owner', statusCode: 400);

  /// Pokoje, które dostaną nowego właściciela.
  final List<String> changeOwner;

  /// Puste pokoje, które serwer usunie.
  final List<String> removed;
}

/// Wiadomości w pokoju szyfrowanym end-to-end nie da się zaszyfrować, a jawnie jej nie
/// wysyłamy (np. edycja przed otrzymaniem klucza pokoju). Serwer nic nie dostał.
final class RcE2eBlockedException extends RcApiException {
  const RcE2eBlockedException(this.reason)
    : super('wysyłka zablokowana (E2EE)', code: 'e2e-send-blocked');

  final E2eSendBlockReason reason;
}
