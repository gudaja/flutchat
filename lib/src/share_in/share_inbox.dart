import 'dart:async';

import 'package:flutchat/src/app_lock/app_lock_controller.dart';
import 'package:flutchat/src/media/upload_manager.dart';
import 'package:flutchat/src/share_in/share_in_source.dart';
import 'package:flutchat/src/share_in/shared_content.dart';
import 'package:flutter/foundation.dart';

/// Operacje na kopiach udostępnionych plików; na dysku `share_files_io.dart`.
abstract interface class ShareFiles {
  /// Zmienia nazwę pliku w jego katalogu; nowa ścieżka albo null przy błędzie.
  Future<String?> rename(String path, String name);

  /// Usuwa katalog paczki razem z plikami.
  Future<void> delete(String dir);

  /// Nazwy katalogów paczek w [root].
  Future<List<String>> list(String root);
}

/// Wysyłka pliku z paczki w kolejce konta.
typedef ShareUpload = ({UploadManager manager, String rid, String taskId});

/// Udostępnienia z innych aplikacji (SYS-05) od przyjścia do sprzątnięcia kopii.
///
/// Powstaje w `main` przed `runApp`. Paczka z kanału dostaje bezpieczne nazwy plików na dysku
/// (kolejka wysyłek bierze nazwę ze ścieżki, także po restarcie) i czeka na odblokowanie
/// ([AppLockController.whenUnlocked]); dopiero wtedy jest w [next] dla okna udostępniania.
///
/// Kopie znikają: po rezygnacji ([discard]), po wysłaniu samego tekstu, gdy wszystkie wysyłki
/// plików paczki się skończą (wysłane, odrzucone, usunięte z listy; [track]) i przy sprzątaniu
/// po starcie ([sweep]) paczek starszych niż [keepFor], do których nie odwołuje się żadna
/// zapamiętana wysyłka.
class ShareInbox extends ChangeNotifier {
  ShareInbox({
    this._source,
    this._lock,
    required this._files,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now {
    final source = _source;
    if (source == null) {
      _root.complete(null);
      return;
    }
    _available = source.available.listen((_) => unawaited(_take()));
    unawaited(_take());
  }

  /// Ile trzymać paczkę, do której nic się nie odwołuje (wysyłka po restarcie, logowanie).
  static const keepFor = Duration(hours: 24);

  final ShareInSource? _source;
  final AppLockController? _lock;
  final ShareFiles _files;
  final DateTime Function() _clock;
  StreamSubscription<void>? _available;
  final _root = Completer<String?>();
  final _ready = <SharedBatch>[];

  /// Katalogi paczek w użyciu: otwarte okno albo trwające wysyłki.
  final _inUse = <String>{};
  final _watchers = <String, List<StreamSubscription<List<UploadTask>>>>{};
  bool _disposed = false;

  /// Najstarsza paczka gotowa do pokazania; null, gdy żadna nie czeka.
  SharedBatch? get next => _ready.firstOrNull;

  /// Zdejmuje [next] z kolejki; od teraz o kopie dba wywołujący ([discard] albo [track]).
  SharedBatch? take() {
    if (_ready.isEmpty) return null;
    final batch = _ready.removeAt(0);
    _inUse.add(batch.dir);
    notifyListeners();
    return batch;
  }

  Future<void> _take() async {
    final ShareTake take;
    try {
      take = await _source!.take();
    } on Object catch (error) {
      debugPrint('Udostępnianie: ${error.runtimeType}');
      return;
    }
    if (_disposed) return;
    if (!_root.isCompleted && take.root.isNotEmpty) _root.complete(take.root);
    for (final batch in take.batches) {
      final prepared = await _prepare(batch);
      if (_disposed) return;
      if (prepared.isEmpty) {
        unawaited(_files.delete(prepared.dir));
        continue;
      }
      _inUse.add(prepared.dir);
      void release() {
        if (_disposed) return;
        _inUse.remove(prepared.dir);
        _ready.add(prepared);
        notifyListeners();
      }

      final lock = _lock;
      lock == null ? release() : lock.whenUnlocked(release);
    }
  }

  /// Pliki pod bezpiecznymi nazwami (`<paczka>/<n>/data` → `<paczka>/<n>/<nazwa>`).
  Future<SharedBatch> _prepare(SharedBatch batch) async {
    final files = <SharedFile>[];
    final skipped = [...batch.skipped];
    for (final file in batch.files) {
      final path = await _files.rename(file.path, file.name);
      if (path == null) {
        skipped.add(SkippedFile(ShareSkipReason.unreadable, name: file.name));
        continue;
      }
      files.add(
        SharedFile(
          path: path,
          name: file.name,
          size: file.size,
          mimeType: file.mimeType,
        ),
      );
    }
    return batch.copyWith(files: files, skipped: skipped);
  }

  /// Okno zniknęło bez decyzji użytkownika (np. zmiana ekranów po wczytaniu sesji zamyka okna
  /// nad nimi): paczka wraca na początek kolejki.
  void putBack(SharedBatch batch) {
    if (_disposed || _ready.contains(batch)) return;
    _inUse.remove(batch.dir);
    _ready.insert(0, batch);
    notifyListeners();
  }

  /// Rezygnacja albo nic do wysłania z plików: kopie paczki od razu znikają.
  Future<void> discard(SharedBatch batch) async {
    _ready.remove(batch);
    _forget(batch.dir);
    await _files.delete(batch.dir);
  }

  /// Pliki paczki poszły do kolejek wysyłek: kopie znikają, gdy każda z [uploads] się skończy
  /// (wysłana, odrzucona albo usunięta z listy). Nieudane i przerwane czekają na ponowienie.
  void track(SharedBatch batch, List<ShareUpload> uploads) {
    if (uploads.isEmpty) {
      unawaited(discard(batch));
      return;
    }
    _inUse.add(batch.dir);
    final open = {for (final u in uploads) u.taskId};
    final subscriptions = _watchers[batch.dir] = [];
    final groups = <(UploadManager, String), Set<String>>{};
    for (final upload in uploads) {
      (groups[(upload.manager, upload.rid)] ??= {}).add(upload.taskId);
    }
    for (final MapEntry(key: (manager, rid), value: ids) in groups.entries) {
      subscriptions.add(
        manager.watch(rid).listen((tasks) {
          for (final id in ids) {
            final task = tasks.where((t) => t.id == id).firstOrNull;
            if (task == null ||
                task.phase == UploadPhase.done ||
                task.phase == UploadPhase.rejected) {
              open.remove(id);
            }
          }
          if (open.isEmpty && _watchers[batch.dir] == subscriptions) {
            unawaited(discard(batch));
          }
        }),
      );
    }
  }

  void _forget(String dir) {
    _inUse.remove(dir);
    final subscriptions = _watchers.remove(dir);
    if (subscriptions == null) return;
    for (final subscription in subscriptions) {
      unawaited(subscription.cancel());
    }
  }

  /// Paczki, do których odwoływała się zapamiętana wysyłka przy poprzednim sprzątaniu
  /// (wysyłka sprzed restartu, wznowiona z kopii).
  final _referenced = <String>{};

  /// Czy po sprzątaniu zostały paczki zapamiętanych wysyłek; warto sprzątnąć znowu, gdy
  /// te wysyłki się skończą.
  bool get hasReferenced => _referenced.isNotEmpty;

  /// Usuwa paczki starsze niż [keepFor], które nie są w użyciu i do których nie odwołuje się
  /// żadna z [keepPaths] (zapamiętane wysyłki kont). Katalogi o obcej nazwie też. Paczka,
  /// do której wysyłka odwoływała się przy poprzednim sprzątaniu, a już nie (wysłana albo
  /// porzucona), znika od razu, bez czekania [keepFor].
  Future<void> sweep({Set<String> keepPaths = const {}}) async {
    final root = await _root.future;
    if (root == null || _disposed) return;
    final now = _clock();
    final names = await _files.list(root);
    _referenced.retainAll({for (final name in names) '$root/$name'});
    for (final name in names) {
      final dir = '$root/$name';
      if (_inUse.contains(dir) || _ready.any((b) => b.dir == dir)) continue;
      if (keepPaths.any((path) => path.startsWith('$dir/'))) {
        _referenced.add(dir);
        continue;
      }
      final created = batchCreatedAt(name);
      if (!_referenced.remove(dir) &&
          created != null &&
          now.difference(created) < keepFor) {
        continue;
      }
      await _files.delete(dir);
    }
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_available?.cancel());
    for (final dir in [..._watchers.keys]) {
      _forget(dir);
    }
    if (!_root.isCompleted) _root.complete(null);
    super.dispose();
  }
}
