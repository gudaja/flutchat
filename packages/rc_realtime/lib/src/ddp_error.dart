import 'package:rc_core/rc_core.dart';

/// Błąd z odpowiedzi DDP (`result.error` albo `nosub.error`).
class DdpError {
  const DdpError({
    required this.error,
    this.reason,
    this.message,
    this.timeToReset,
  });

  /// Rozpoznaje błąd z ramki; inne wartości dają błąd ogólny.
  factory DdpError.fromJson(Object? json) {
    if (json is! Map<String, Object?>) {
      return DdpError(error: 'unknown', message: '$json');
    }
    final details = json['details'];
    final reset = details is Map<String, Object?>
        ? details['timeToReset']
        : null;
    return DdpError(
      error: json['error'] ?? 'unknown',
      reason: json['reason'] as String?,
      message: json['message'] as String?,
      timeToReset: reset is num ? Duration(milliseconds: reset.toInt()) : null,
    );
  }

  /// Kod błędu: liczba (401, 403, 404, 500) albo napis (`not-allowed`, `too-many-requests`).
  final Object error;
  final String? reason;
  final String? message;

  /// Czas do zdjęcia limitu przy `too-many-requests`.
  final Duration? timeToReset;

  bool get isRateLimited => error == 'too-many-requests';

  /// Token jest nieważny albo wygasł.
  bool get isUnauthorized =>
      error == 401 || error == 403 || error == '401' || error == '403';

  RcException toException() {
    final text = message ?? reason ?? '$error';
    if (isRateLimited) {
      return RcRateLimitedException(text, retryAfter: timeToReset);
    }
    if (isUnauthorized) return RcUnauthorizedException(text);
    return RcApiException(
      text,
      code: error is String ? error as String : null,
      statusCode: error is int ? error as int : null,
    );
  }

  @override
  String toString() => 'DdpError($error, ${message ?? reason ?? ''})';
}
