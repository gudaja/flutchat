import 'package:rc_core/rc_core.dart';

/// Rodzaj błędu pokazywanego użytkownikowi; tekst komunikatu wybiera interfejs.
enum FailureKind {
  emptyAddress,
  invalidAddress,
  emptyCredentials,
  emptyCode,
  network,
  notAServer,
  badCredentials,
  invalidCode,
  rateLimited,
  forbidden,
  server,
  sessionOpen,
}

/// Czytelny opis błędu: rodzaj i szczegóły potrzebne do komunikatu.
final class Failure {
  const Failure(this.kind, {this.retryAfter, this.code});

  /// Każdy typ [RcException] na rodzaj błędu.
  factory Failure.fromRc(RcException error) => switch (error) {
    RcNetworkException() => const Failure(FailureKind.network),
    RcNotAServerException() => const Failure(FailureKind.notAServer),
    RcUnauthorizedException() => const Failure(FailureKind.badCredentials),
    RcTwoFactorRequiredException(:final invalidCode) => Failure(
      invalidCode ? FailureKind.invalidCode : FailureKind.badCredentials,
    ),
    RcRateLimitedException(:final retryAfter) => Failure(
      FailureKind.rateLimited,
      retryAfter: retryAfter,
    ),
    RcForbiddenException(:final code) => Failure(
      FailureKind.forbidden,
      code: code,
    ),
    RcApiException(:final code) => Failure(FailureKind.server, code: code),
  };

  final FailureKind kind;

  /// Dla [FailureKind.rateLimited]: po jakim czasie można spróbować ponownie.
  final Duration? retryAfter;

  /// Kod serwera, np. `error-not-allowed`.
  final String? code;

  @override
  bool operator ==(Object other) =>
      other is Failure &&
      other.kind == kind &&
      other.retryAfter == retryAfter &&
      other.code == code;

  @override
  int get hashCode => Object.hash(kind, retryAfter, code);

  @override
  String toString() => 'Failure($kind, $retryAfter, $code)';
}
