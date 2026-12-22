import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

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
/// użytkownika (nie wspólny `/tmp`, w którym pliki mogliby czytać inni użytkownicy); Android,
/// iOS i macOS: katalog tymczasowy, który należy tylko do aplikacji.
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
final class DiskMediaCache implements MediaCache {
  DiskMediaCache(this.directory, {this.maxBytes = defaultMediaCacheBytes});

  final Directory directory;
  final int maxBytes;
  int? _size;
  bool _wiped = false;
  final _random = Random();

  static const _magic = [0x46, 0x43, 0x4D, 0x31]; // FCM1

  File _file(String key) =>
      File('${directory.path}${Platform.pathSeparator}${_hash(key)}.bin');

  @override
  Future<CachedMedia?> read(String key) async {
    if (_wiped) return null;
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
  Future<void> write(String key, CachedMedia media) async {
    if (_wiped) return;
    try {
      await directory.create(recursive: true);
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
    try {
      if (directory.existsSync()) await directory.delete(recursive: true);
    } on FileSystemException {
      // Katalogu już nie ma albo jest zajęty; ponowne wylogowanie spróbuje znowu.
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
    final typeLength = u32();
    final type = typeLength == null ? null : take(typeLength);
    if (flags == null || type == null) return null;
    if (flags[0] == 1) return CachedMedia.noPhoto();
    final String contentType;
    try {
      contentType = utf8.decode(type);
    } on FormatException {
      return null;
    }
    return CachedMedia(
      Uint8List.sublistView(data, offset),
      contentType: contentType.isEmpty ? null : contentType,
    );
  }

  static Uint8List _u32(int value) =>
      Uint8List(4)..buffer.asByteData().setUint32(0, value);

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
