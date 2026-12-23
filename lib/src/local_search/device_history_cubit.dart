import 'dart:async';

import 'package:flutchat/src/media/file_keeper.dart';
import 'package:flutchat/src/media/kept_files.dart';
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
    this.files,
    this.keptCount = 0,
    this.keptBytes = 0,
    this.activity = KeeperActivity.idle,
  });

  /// Zachowywanie wiadomości usuniętych po terminie; null przed odczytem.
  final bool? enabled;
  final ArchiveDownloadProgress progress;

  /// Null przed odczytem.
  final LocalStorageUsage? usage;

  /// Ostatnia zmiana się nie udała.
  final bool failed;

  /// Ustawienia kopii plików (ARC-03); null przed odczytem.
  final KeptFilesSettings? files;

  /// Kopie plików na urządzeniu.
  final int keptCount;
  final int keptBytes;
  final KeeperActivity activity;

  DeviceHistoryState copyWith({
    bool? enabled,
    ArchiveDownloadProgress? progress,
    LocalStorageUsage? usage,
    bool? failed,
    KeptFilesSettings? files,
    int? keptCount,
    int? keptBytes,
    KeeperActivity? activity,
  }) => DeviceHistoryState(
    enabled: enabled ?? this.enabled,
    progress: progress ?? this.progress,
    usage: usage ?? this.usage,
    failed: failed ?? this.failed,
    files: files ?? this.files,
    keptCount: keptCount ?? this.keptCount,
    keptBytes: keptBytes ?? this.keptBytes,
    activity: activity ?? this.activity,
  );

  @override
  bool operator ==(Object other) =>
      other is DeviceHistoryState &&
      other.enabled == enabled &&
      other.progress == progress &&
      other.usage == usage &&
      other.failed == failed &&
      other.files == files &&
      other.keptCount == keptCount &&
      other.keptBytes == keptBytes &&
      other.activity == activity;

  @override
  int get hashCode => Object.hash(
    enabled,
    progress,
    usage,
    failed,
    files,
    keptCount,
    keptBytes,
    activity,
  );
}

/// Ustawienia „Historia na tym urządzeniu”: archiwum (ARC-01), pobieranie historii z
/// postępem, wstrzymaniem i wznowieniem (ARC-02), kopie plików (ARC-03) oraz zajęte miejsce.
class DeviceHistoryCubit extends Cubit<DeviceHistoryState> {
  DeviceHistoryCubit(this._archive, {this._kept, this._activity})
    : super(const DeviceHistoryState()) {
    _files = _archive.watchFileSettings().listen(
      (files) => emit(state.copyWith(files: files)),
      onError: (Object _) {},
    );
    _kept?.addListener(_onKept);
    _activity?.addListener(_onKept);
    _onKept();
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
  final KeptFiles? _kept;
  final ValueListenable<KeeperActivity>? _activity;
  late final StreamSubscription<KeptFilesSettings> _files;
  late final StreamSubscription<bool> _enabled;
  late final StreamSubscription<ArchiveDownloadProgress> _progress;

  void _onKept() {
    if (isClosed) return;
    final kept = _kept;
    emit(
      state.copyWith(
        keptCount: kept?.entries.length ?? 0,
        keptBytes: kept?.totalBytes ?? 0,
        activity: _activity?.value ?? KeeperActivity.idle,
      ),
    );
  }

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

  Future<void> setFileSettings(KeptFilesSettings files) =>
      _run(() => _archive.setFileSettings(files));

  /// Wyłącza kopiowanie i usuwa kopie plików.
  Future<void> clearKept() => _run(() async {
    final files = state.files ?? const KeptFilesSettings();
    await _archive.setFileSettings(files.copyWith(mode: KeptFilesMode.off));
    await _kept?.clear();
  });

  @override
  Future<void> close() async {
    _kept?.removeListener(_onKept);
    _activity?.removeListener(_onKept);
    await _files.cancel();
    await _enabled.cancel();
    await _progress.cancel();
    return super.close();
  }
}
