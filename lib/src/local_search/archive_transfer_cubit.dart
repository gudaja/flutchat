import 'package:flutchat/src/local_search/archive_files.dart';
import 'package:flutchat/src/local_search/archive_transfer.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

/// Co się teraz dzieje z plikiem archiwum.
enum TransferPhase { idle, exporting, checking, restoring }

/// Wynik ostatniego zapisu albo przywrócenia.
enum TransferOutcome {
  exported,
  restored,
  notArchive,
  unsupported,
  wrongPassword,
  corrupted,
  otherAccount,
  exportFailed,
  restoreFailed,
}

final class ArchiveTransferState {
  const ArchiveTransferState({
    this.phase = TransferPhase.idle,
    this.messages = 0,
    this.files = 0,
    this.skipped = 0,
    this.locked = 0,
    this.percent = 0,
    this.outcome,
  });

  final TransferPhase phase;

  /// Wiadomości zapisane (eksport) albo dodane (przywrócenie).
  final int messages;

  /// Przywrócone kopie plików.
  final int files;

  /// Kopie plików pominięte przy przywróceniu przez limity miejsca.
  final int skipped;

  /// Kopie plików z opuszczonych pokoi szyfrowanych pominięte, bo bez klucza pokoju się
  /// nie otworzą: przy zapisie na innym urządzeniu, przy przywróceniu tutaj.
  final int locked;

  /// Postęp sprawdzania i przywracania pliku.
  final int percent;
  final TransferOutcome? outcome;

  bool get busy => phase != TransferPhase.idle;
}

/// Zapis historii do pliku i przywrócenie jej z pliku (ARC-04).
class ArchiveTransferCubit extends Cubit<ArchiveTransferState> {
  ArchiveTransferCubit(this._transfer, this._files, {this._now = DateTime.now})
    : super(const ArchiveTransferState());

  final ArchiveTransfer _transfer;
  final ArchiveFiles _files;
  final DateTime Function() _now;

  void _emit(ArchiveTransferState next) {
    if (!isClosed) emit(next);
  }

  /// Nazwa pliku z dniem zapisu.
  String get fileName {
    final day = _now().toIso8601String().substring(0, 10);
    return 'flutchat-$day.flutarch';
  }

  Future<void> export(String password, {required bool files}) async {
    if (state.busy) return;
    _emit(const ArchiveTransferState(phase: TransferPhase.exporting));
    var messages = 0;
    var locked = 0;
    try {
      final saved = await _files.save(
        fileName,
        _transfer.export(
          password,
          files: files,
          onLocked: (count) => locked = count,
          onProgress: (count) => _emit(
            ArchiveTransferState(
              phase: TransferPhase.exporting,
              messages: messages = count,
            ),
          ),
        ),
      );
      _emit(
        ArchiveTransferState(
          messages: messages,
          locked: locked,
          outcome: saved ? TransferOutcome.exported : null,
        ),
      );
    } on Object {
      _emit(const ArchiveTransferState(outcome: TransferOutcome.exportFailed));
    }
  }

  /// [onLarge] pyta, co zrobić z kopiami większymi niż limit jednego pliku (zob.
  /// [ArchiveTransfer.restore]).
  Future<void> restore(
    PickedArchive file,
    String password, {
    Future<bool?> Function(LargeFiles large)? onLarge,
  }) async {
    if (state.busy) return;
    _emit(const ArchiveTransferState(phase: TransferPhase.checking));
    try {
      final result = await _transfer.restore(
        file.open,
        password,
        onProgress: (phase, bytes) {
          final length = file.length;
          final percent = length == null || length == 0
              ? 0
              : (bytes * 100 ~/ length).clamp(0, 100);
          final next = switch (phase) {
            RestorePhase.checking => TransferPhase.checking,
            RestorePhase.restoring => TransferPhase.restoring,
          };
          if (next != state.phase || percent != state.percent) {
            _emit(ArchiveTransferState(phase: next, percent: percent));
          }
        },
        onLarge: onLarge,
      );
      _emit(
        result == null
            ? const ArchiveTransferState()
            : ArchiveTransferState(
                messages: result.messages,
                files: result.files,
                skipped: result.skipped,
                locked: result.locked,
                outcome: TransferOutcome.restored,
              ),
      );
    } on ArchiveTransferException catch (error) {
      _emit(
        ArchiveTransferState(
          outcome: switch (error.error) {
            ArchiveTransferError.notArchive => TransferOutcome.notArchive,
            ArchiveTransferError.unsupported => TransferOutcome.unsupported,
            ArchiveTransferError.wrongPassword => TransferOutcome.wrongPassword,
            ArchiveTransferError.corrupted => TransferOutcome.corrupted,
            ArchiveTransferError.otherAccount => TransferOutcome.otherAccount,
          },
        ),
      );
    } on Object {
      _emit(const ArchiveTransferState(outcome: TransferOutcome.restoreFailed));
    }
  }
}
