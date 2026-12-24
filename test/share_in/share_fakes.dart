import 'dart:async';

import 'package:flutchat/src/share_in/share_in_source.dart';
import 'package:flutchat/src/share_in/share_inbox.dart';
import 'package:flutchat/src/share_in/shared_content.dart';

/// Kanał udostępniania: paczki czekają do `take`, jak w `ShareInChannel.kt`.
class FakeShareSource implements ShareInSource {
  final _available = StreamController<void>.broadcast();
  final _waiting = <SharedBatch>[];
  String root = MemoryShareFiles.defaultRoot;

  /// Błąd następnego odbioru (np. kanał bez obsługi).
  Exception? error;

  /// Dodaje paczkę; z [notify] daje sygnał jak kanał po skopiowaniu.
  SharedBatch offer(SharedBatch batch, {bool notify = false}) {
    _waiting.add(batch);
    if (notify) _available.add(null);
    return batch;
  }

  @override
  Stream<void> get available => _available.stream;

  @override
  Future<ShareTake> take() async {
    if (error case final Exception error) throw error;
    final batches = [..._waiting];
    _waiting.clear();
    return (root: root, batches: batches);
  }
}

/// Katalogi i pliki paczek w pamięci.
class MemoryShareFiles implements ShareFiles {
  static const defaultRoot = '/data/app/no_backup/share_in';

  final root = defaultRoot;
  final dirs = <String>{};
  final files = <String>{};
  bool failRename = false;
  int _next = 0;

  /// Paczka z kanału utworzona w chwili [at]: pliki `<paczka>/<n>/data` z nazwami [names]
  /// (przed oczyszczeniem, jak z obcej aplikacji).
  SharedBatch batch(DateTime at, List<String> names, {String? text}) {
    final n = (++_next).toRadixString(16).padLeft(12, '0');
    final id = '${at.millisecondsSinceEpoch}-00000000-0000-4000-8000-$n';
    final dir = '$root/$id';
    dirs.add(dir);
    final shared = [
      for (final (index, name) in names.indexed)
        SharedFile(
          path: '$dir/$index/data',
          name: safeFileName(name),
          size: 10,
        ),
    ];
    files.addAll(shared.map((f) => f.path));
    return SharedBatch(id: id, dir: dir, text: text, files: shared);
  }

  @override
  Future<String?> rename(String path, String name) async {
    if (failRename || !files.remove(path)) return null;
    final target = '${path.substring(0, path.lastIndexOf('/'))}/$name';
    files.add(target);
    return target;
  }

  @override
  Future<void> delete(String dir) async {
    dirs.remove(dir);
    files.removeWhere((f) => f.startsWith('$dir/'));
  }

  @override
  Future<List<String>> list(String root) async => [
    for (final dir in dirs)
      if (dir.startsWith('$root/')) dir.substring(root.length + 1),
  ];
}
