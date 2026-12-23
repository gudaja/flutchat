import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutchat/src/media/kept_files.dart';
import 'package:rc_core/rc_core.dart';

/// Kopie plików w katalogu [directory]: treść w `<skrót>.bin` (bajty z serwera bez zmian,
/// więc pliki z pokoi szyfrowanych zostają szyfrogramem) i opis w `<skrót>.json`, zapisywany
/// po treści. Treść bez opisu to przerwany zapis: [load] ją usuwa.
///
/// `prepare` tworzy prywatny katalog nadrzędny (pamięć plików konta); fałsz: nie da się.
final class DiskKeptFiles extends KeptFiles {
  DiskKeptFiles(this.directory, {required this._prepare, required this._hash});

  final Directory directory;
  final bool Function() _prepare;
  final String Function(String key) _hash;
  final _entries = <String, KeptFile>{};
  final _random = Random();
  final _writes = <Future<void>>{};
  Future<void>? _loading;
  bool _closed = false;
  int _total = 0;

  @override
  bool get loaded => _loading != null;

  @override
  bool has(String key) => _entries.containsKey(key);

  @override
  Iterable<KeptFile> get entries => _entries.values;

  @override
  int get totalBytes => _total;

  String _base(String key) =>
      '${directory.path}${Platform.pathSeparator}${_hash(key)}';

  @override
  Future<void> load() => _loading ??= _load();

  Future<void> _load() async {
    if (!directory.existsSync()) return;
    final described = <String>{};
    for (final entity in directory.listSync()) {
      if (entity is! File || !entity.path.endsWith('.json')) continue;
      final base = entity.path.substring(0, entity.path.length - 5);
      KeptFile? file;
      try {
        file = KeptFile.fromJson(jsonDecode(await entity.readAsString()));
      } on Object {
        file = null;
      }
      final data = File('$base.bin');
      if (file == null || _base(file.key) != base || !data.existsSync()) {
        _delete(entity);
        continue;
      }
      described.add(data.path);
      _add(file.withSize(data.lengthSync(), file.contentType));
    }
    for (final entity in directory.listSync()) {
      if (entity is File && !described.contains(entity.path)) {
        if (!entity.path.endsWith('.json')) _delete(entity);
      }
    }
    notifyListeners();
  }

  void _add(KeptFile file) {
    final old = _entries[file.key];
    if (old != null) _total -= old.size;
    _entries[file.key] = file;
    _total += file.size;
  }

  @override
  Future<KeptFile> keep(
    KeptFile file,
    Stream<List<int>> body, {
    int? maxBytes,
    String? contentType,
  }) {
    final writing = _keep(file, body, maxBytes, contentType);
    final done = writing.then((_) {}, onError: (Object _) {});
    _writes.add(done);
    return writing.whenComplete(() => _writes.remove(done));
  }

  Future<KeptFile> _keep(
    KeptFile file,
    Stream<List<int>> body,
    int? maxBytes,
    String? contentType,
  ) async {
    await load();
    if (_closed) throw RcCancelledException('kopia ${file.messageId}');
    if (!_prepare()) {
      throw const RcNetworkException('brak katalogu kopii');
    }
    if (!directory.existsSync()) directory.createSync();
    final base = _base(file.key);
    final temp = File('$base.${_random.nextInt(1 << 32)}.part');
    final sink = await temp.open(mode: FileMode.write);
    var size = 0;
    try {
      await for (final chunk in body) {
        if (_closed) throw RcCancelledException('kopia ${file.messageId}');
        size += chunk.length;
        if (maxBytes != null && size > maxBytes) throw const KeptFileTooLarge();
        await sink.writeFrom(chunk);
      }
      await sink.flush();
      await sink.close();
      if (_closed) throw RcCancelledException('kopia ${file.messageId}');
      await temp.rename('$base.bin');
      final kept = file.withSize(size, contentType ?? file.contentType);
      await File('$base.json').writeAsString(jsonEncode(kept.toJson()));
      _add(kept);
      notifyListeners();
      return kept;
    } on Object {
      await sink.close().then<void>((_) {}, onError: (Object _) {});
      _delete(temp);
      rethrow;
    }
  }

  @override
  MediaResponse? open(String key) {
    final entry = _entries[key];
    if (entry == null) return null;
    final file = File('${_base(key)}.bin');
    if (!file.existsSync()) return null;
    return MediaResponse(
      body: file.openRead(),
      contentType: entry.contentType,
      length: entry.size,
    );
  }

  @override
  String? path(String key) =>
      _entries.containsKey(key) ? '${_base(key)}.bin' : null;

  @override
  Future<void> remove(Iterable<String> keys) async {
    var changed = false;
    for (final key in keys.toList()) {
      final entry = _entries.remove(key);
      if (entry == null) continue;
      _total -= entry.size;
      changed = true;
      // Najpierw opis: bez niego treść i tak zniknie przy następnym wczytaniu.
      _delete(File('${_base(key)}.json'));
      _delete(File('${_base(key)}.bin'));
    }
    if (changed) notifyListeners();
  }

  @override
  Future<void> clear() async {
    await load();
    await remove(_entries.keys);
    if (directory.existsSync()) {
      for (final entity in directory.listSync()) {
        if (entity is File) _delete(entity);
      }
    }
  }

  /// Przed usunięciem pamięci konta: kończy zapisy w toku i nie zaczyna nowych.
  Future<void> close() async {
    _closed = true;
    await Future.wait(_writes.toList());
    _entries.clear();
    _total = 0;
  }

  static void _delete(File file) {
    try {
      if (file.existsSync()) file.deleteSync();
    } on FileSystemException {
      // Plik zajęty: zniknie przy następnym wczytaniu albo wylogowaniu.
    }
  }
}
