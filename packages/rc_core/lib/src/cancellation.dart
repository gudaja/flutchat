import 'dart:async';

/// Przerwanie trwającej operacji (wysyłki albo pobrania pliku).
///
/// Jeden token może przerwać wiele operacji. Przerwana operacja kończy się
/// `RcCancelledException`. Przerwania nie da się cofnąć.
final class RcCancelToken {
  final _cancelled = Completer<void>();

  bool get isCancelled => _cancelled.isCompleted;

  /// Kończy się w chwili przerwania; nigdy błędem.
  Future<void> get whenCancelled => _cancelled.future;

  /// Przerywa operacje. Kolejne wywołania nic nie robią.
  void cancel() {
    if (!_cancelled.isCompleted) _cancelled.complete();
  }
}
