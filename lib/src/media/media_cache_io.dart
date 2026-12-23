import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutchat/src/media/kept_files_io.dart';
import 'package:flutchat/src/media/media_cache.dart';
import 'package:flutchat/src/storage/account_database.dart';

MediaCache openMediaCache(
  String accountKey, {
  required int maxBytes,
  String? root,
}) => DiskMediaCache(
  Directory(_accountDirectory(accountKey, root)),
  maxBytes: maxBytes,
);

Future<void> wipeMediaCache(String accountKey, {String? root}) =>
    DiskMediaCache(Directory(_accountDirectory(accountKey, root))).wipe();

String _accountDirectory(String accountKey, String? root) {
  final base = root ?? mediaCacheRoot();
  return '$base${Platform.pathSeparator}${accountDatabaseName(accountKey)}';
}

/// Katalog pamięci podręcznej aplikacji. Linux i Windows: katalog pamięci podręcznej
/// użytkownika; Android, iOS i macOS: katalog tymczasowy, który należy tylko do aplikacji. Gdy
/// na Linuksie nie ma ani `XDG_CACHE_HOME`, ani `HOME`, zostaje wspólny katalog tymczasowy; katalog
/// konta i tak jest prywatny (patrz [DiskMediaCache]).
String mediaCacheRoot({Map<String, String>? environment}) {
  final env = environment ?? Platform.environment;
  final sep = Platform.pathSeparator;
  String? base;
  if (Platform.isLinux) {
    final xdg = env['XDG_CACHE_HOME'];
    final home = env['HOME'];
    if (xdg != null && xdg.startsWith('/')) {
      base = xdg;
    } else if (home != null && home.isNotEmpty) {
      base = '$home/.cache';
    }
  } else if (Platform.isWindows) {
    base = env['LOCALAPPDATA'];
  }
  base ??= Directory.systemTemp.path;
  return '$base${sep}flutchat${sep}media';
}

/// Pamięć podręczna w plikach jednego katalogu. Nazwa pliku to skrót klucza, a w pliku jest
/// też sam klucz (sprawdzany przy odczycie, więc kolizja skrótów nie podmieni treści).
/// Po przekroczeniu [maxBytes] usuwa najdawniej używane pliki do 80% limitu.
///
/// Katalog jest prywatny: powstaje z prawami 0700 (poza Windows) i nie może być dowiązaniem.
/// Katalog dostępny dla innych użytkowników (starszy albo podłożony, np. we wspólnym `/tmp`)
/// jest usuwany i tworzony od nowa; gdy się nie da, pamięć nie jest używana.
///
/// [wipe] czeka na zapisy w toku, więc nic nie zostaje na dysku po wylogowaniu.
final class DiskMediaCache implements MediaCache {
  DiskMediaCache(this.directory, {this.maxBytes = defaultMediaCacheBytes});

  final Directory directory;
  final int maxBytes;
  int? _size;
  bool _wiped = false;
  final _random = Random();
  final _writes = <Future<void>>{};

  static const _magic = [0x46, 0x43, 0x4D, 0x32]; // FCM2

  /// Podkatalog `kept`: [_evict] i [_measure] liczą tylko pliki katalogu konta, więc kopie
  /// mają własny limit.
  @override
  late final DiskKeptFiles kept = DiskKeptFiles(
    Directory('${directory.path}${Platform.pathSeparator}kept'),
    prepare: () => _privateDirectory(create: true),
    hash: _hash,
  );

  File _file(String key) =>
      File('${directory.path}${Platform.pathSeparator}${_hash(key)}.bin');

  @override
  Future<CachedMedia?> read(String key) async {
    if (_wiped || !_privateDirectory(create: false)) return null;
    final file = _file(key);
    final Uint8List data;
    try {
      data = await file.readAsBytes();
    } on FileSystemException {
      return null;
    }
    final media = _decode(key, data);
    if (media != null) {
      // Czas użycia dla usuwania najdawniej używanych.
      try {
        file.setLastModifiedSync(DateTime.now());
      } on FileSystemException {
        // Bez znaczenia dla odczytu.
      }
    }
    return media;
  }

  @override
  Future<void> write(String key, CachedMedia media) {
    if (_wiped) return Future.value();
    final writing = _write(key, media);
    _writes.add(writing);
    return writing.whenComplete(() => _writes.remove(writing));
  }

  Future<void> _write(String key, CachedMedia media) async {
    try {
      if (!_privateDirectory(create: true)) return;
      _size ??= _measure();
      final file = _file(key);
      final temp = File('${file.path}.${_random.nextInt(1 << 32)}.tmp');
      final data = _encode(key, media);
      await temp.writeAsBytes(data, flush: true);
      await temp.rename(file.path);
      _size = _size! + data.length;
      if (_size! > maxBytes) _evict();
    } on FileSystemException {
      // Pamięć podręczna jest tylko przyspieszeniem.
    }
  }

  @override
  Future<void> wipe() async {
    _wiped = true;
    _size = 0;
    // Zapis, który już ruszył, mógłby po usunięciu katalogu utworzyć go od nowa.
    await Future.wait([for (final w in _writes) w.catchError((Object _) {})]);
    await kept.close();
    try {
      if (directory.existsSync()) await directory.delete(recursive: true);
    } on FileSystemException {
      // Katalogu już nie ma albo jest zajęty; ponowne wylogowanie spróbuje znowu.
    }
  }

  /// Czy [directory] jest prywatnym katalogiem (nie dowiązaniem, poza Windows bez praw dla grupy
  /// i innych). [create] tworzy go, a katalog dostępny dla innych usuwa i tworzy od nowa.
  bool _privateDirectory({required bool create}) {
    final path = directory.path;
    var type = FileSystemEntity.typeSync(path, followLinks: false);
    if (type == FileSystemEntityType.notFound) {
      if (!create) return false;
      _createPrivate();
      type = FileSystemEntity.typeSync(path, followLinks: false);
    }
    if (type != FileSystemEntityType.directory) return false;
    if (_isPrivate()) return true;
    if (!create) return false;
    directory.deleteSync(recursive: true);
    _size = null;
    _createPrivate();
    return FileSystemEntity.typeSync(path, followLinks: false) ==
            FileSystemEntityType.directory &&
        _isPrivate();
  }

  bool _isPrivate() =>
      Platform.isWindows || directory.statSync().mode & 0x3f == 0; // 0o077

  /// Tworzy katalog z prawami 0700: katalog tymczasowy (`mkdtemp`) przemianowany na docelowy.
  void _createPrivate() {
    final parent = directory.parent..createSync(recursive: true);
    final temp = parent.createTempSync('.new-');
    try {
      temp.renameSync(directory.path);
    } on FileSystemException {
      // Ktoś utworzył katalog w międzyczasie; sprawdzi go wywołujący.
      temp.deleteSync(recursive: true);
    }
  }

  int _measure() {
    if (!directory.existsSync()) return 0;
    var total = 0;
    for (final entity in directory.listSync()) {
      if (entity is File) total += entity.statSync().size;
    }
    return total;
  }

  void _evict() {
    final files = [
      for (final entity in directory.listSync())
        if (entity is File) (file: entity, stat: entity.statSync()),
    ]..sort((a, b) => a.stat.modified.compareTo(b.stat.modified));
    var total = files.fold<int>(0, (sum, f) => sum + f.stat.size);
    final target = maxBytes * 4 ~/ 5;
    for (final f in files) {
      if (total <= target) break;
      try {
        f.file.deleteSync();
        total -= f.stat.size;
      } on FileSystemException {
        // Plik zajęty: spróbujemy przy kolejnym zapisie.
      }
    }
    _size = total;
  }

  static Uint8List _encode(String key, CachedMedia media) {
    final keyBytes = utf8.encode(key);
    final typeBytes = utf8.encode(media.contentType ?? '');
    final builder = BytesBuilder(copy: false)
      ..add(_magic)
      ..add(_u32(keyBytes.length))
      ..add(keyBytes)
      ..addByte(media.isNoPhoto ? 1 : 0)
      ..add(_u64((media.storedAt ?? DateTime.now()).millisecondsSinceEpoch))
      ..add(_u32(typeBytes.length))
      ..add(typeBytes)
      ..add(media.bytes);
    return builder.takeBytes();
  }

  static CachedMedia? _decode(String key, Uint8List data) {
    var offset = 0;
    // Odczyt kolejnych pól z kontrolą granic; null, gdy plik jest ucięty albo obcy.
    Uint8List? take(int length) {
      if (length < 0 || offset + length > data.length) return null;
      final part = Uint8List.sublistView(data, offset, offset + length);
      offset += length;
      return part;
    }

    int? u32() {
      final bytes = take(4);
      return bytes?.buffer.asByteData(bytes.offsetInBytes, 4).getUint32(0);
    }

    final magic = take(_magic.length);
    if (magic == null) return null;
    for (var i = 0; i < _magic.length; i++) {
      if (magic[i] != _magic[i]) return null;
    }
    final keyLength = u32();
    final storedKey = keyLength == null ? null : take(keyLength);
    if (storedKey == null) return null;
    try {
      if (utf8.decode(storedKey) != key) return null;
    } on FormatException {
      return null;
    }
    final flags = take(1);
    final stored = take(8);
    final typeLength = u32();
    final type = typeLength == null ? null : take(typeLength);
    if (flags == null || stored == null || type == null) return null;
    final storedAt = DateTime.fromMillisecondsSinceEpoch(
      stored.buffer.asByteData(stored.offsetInBytes, 8).getInt64(0),
    );
    if (flags[0] == 1) return CachedMedia.noPhoto(storedAt: storedAt);
    final String contentType;
    try {
      contentType = utf8.decode(type);
    } on FormatException {
      return null;
    }
    return CachedMedia(
      Uint8List.sublistView(data, offset),
      contentType: contentType.isEmpty ? null : contentType,
      storedAt: storedAt,
    );
  }

  static Uint8List _u32(int value) =>
      Uint8List(4)..buffer.asByteData().setUint32(0, value);

  static Uint8List _u64(int value) =>
      Uint8List(8)..buffer.asByteData().setInt64(0, value);

  /// Dwa skróty FNV-1a (32 bity, wprost i od tyłu) jako 16 znaków szesnastkowych.
  static String _hash(String key) {
    final bytes = utf8.encode(key);
    return _fnv32(bytes).toRadixString(16).padLeft(8, '0') +
        _fnv32(bytes.reversed).toRadixString(16).padLeft(8, '0');
  }

  static int _fnv32(Iterable<int> bytes) {
    var hash = 0x811c9dc5;
    for (final byte in bytes) {
      hash ^= byte;
      hash = (((hash << 24) & 0xffffffff) + hash * 0x193) & 0xffffffff;
    }
    return hash;
  }
}
