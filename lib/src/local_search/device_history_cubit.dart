import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:rc_core/rc_core.dart';

@immutable
final class DeviceHistoryState {
  const DeviceHistoryState({
    this.enabled,
    this.progress = const ArchiveDownloadProgress(),
    this.usage,
    this.failed = false,
  });

  /// Zachowywanie wiadomości usuniętych po terminie; null przed odczytem.
  final bool? enabled;
  final ArchiveDownloadProgress progress;

  /// Null przed odczytem.
  final LocalStorageUsage? usage;

  /// Ostatnia zmiana się nie udała.
  final bool failed;

  DeviceHistoryState copyWith({
    bool? enabled,
    ArchiveDownloadProgress? progress,
    LocalStorageUsage? usage,
    bool? failed,
  }) => DeviceHistoryState(
    enabled: enabled ?? this.enabled,
    progress: progress ?? this.progress,
    usage: usage ?? this.usage,
    failed: failed ?? this.failed,
  );

  @override
  bool operator ==(Object other) =>
      other is DeviceHistoryState &&
      other.enabled == enabled &&
      other.progress == progress &&
      other.usage == usage &&
      other.failed == failed;

  @override
  int get hashCode => Object.hash(enabled, progress, usage, failed);
}

/// Ustawienia „Historia na tym urządzeniu”: archiwum (ARC-01), pobieranie historii z
/// postępem, wstrzymaniem i wznowieniem (ARC-02) oraz zajęte miejsce.
class DeviceHistoryCubit extends Cubit<DeviceHistoryState> {
  DeviceHistoryCubit(this._archive) : super(const DeviceHistoryState()) {
    _enabled = _archive.watchEnabled().listen(
      (enabled) => emit(state.copyWith(enabled: enabled)),
      onError: (Object _) {},
    );
    _progress = _archive.watchDownload().listen(
      _onProgress,
      onError: (Object _) {},
    );
    unawaited(loadUsage());
  }

  final MessageArchive _archive;
  late final StreamSubscription<bool> _enabled;
  late final StreamSubscription<ArchiveDownloadProgress> _progress;

  void _onProgress(ArchiveDownloadProgress progress) {
    // Pokój bywa już zapisany przez zwykłą synchronizację, wtedy pobieranie nic nie
    // dodaje, a liczby z otwarcia strony są nieaktualne.
    final changed =
        progress.messages != state.progress.messages ||
        progress.roomsDone != state.progress.roomsDone;
    emit(state.copyWith(progress: progress));
    if (changed) unawaited(loadUsage());
  }

  Future<void> loadUsage() async {
    try {
      final usage = await _archive.usage();
      if (!isClosed) emit(state.copyWith(usage: usage));
    } on RcException catch (error) {
      debugPrint('Miejsce na urządzeniu: ${error.runtimeType}');
    }
  }

  Future<void> _run(Future<void> Function() change) async {
    emit(state.copyWith(failed: false));
    try {
      await change();
    } on RcException catch (error) {
      debugPrint('Historia na urządzeniu: ${error.runtimeType}');
      if (!isClosed) emit(state.copyWith(failed: true));
    }
  }

  Future<void> setEnabled({required bool enabled}) =>
      _run(() => _archive.setEnabled(enabled: enabled));

  /// Pobiera historię wszystkich pokoi (także dołączonych od poprzedniego pobrania).
  Future<void> download() => _run(_archive.download);

  Future<void> pause() => _run(() => _archive.setDownloadPaused(paused: true));

  Future<void> resume() =>
      _run(() => _archive.setDownloadPaused(paused: false));

  Future<void> cancel() => _run(_archive.cancelDownload);

  /// Usuwa wiadomości, których serwer już nie ma.
  Future<void> clearArchived() async {
    await _run(_archive.clearArchived);
    await loadUsage();
  }

  @override
  Future<void> close() async {
    await _enabled.cancel();
    await _progress.cancel();
    return super.close();
  }
}
