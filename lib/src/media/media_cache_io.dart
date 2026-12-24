import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutchat/src/media/backup_exclusion.dart';
import 'package:flutchat/src/media/kept_files_io.dart';
import 'package:flutchat/src/media/media_cache.dart';
import 'package:flutchat/src/storage/account_database.dart';

MediaCache openMediaCache(
  String accountKey, {
  required int maxBytes,
  String? root,
  String? keptRoot,
}) => _open(accountKey, root, keptRoot, maxBytes: maxBytes);

Future<void> wipeMediaCache(
  String accountKey, {
  String? root,
  String? keptRoot,
}) => _open(accountKey, root, keptRoot).wipe();

/// Pamięć konta: pamięć podręczna w [root] (domyślnie [mediaCacheRoot]), kopie w [keptRoot]
/// (domyślnie [keptFilesRoot]; z samym [root], np. w testach, w jego podkatalogu `kept`).
/// Kopie z poprzedniego miejsca (`<stary katalog pamięci>/<konto>/kept`) przenosi pierwsze
/// wczytanie kopii.
DiskMediaCache _open(
  String accountKey,
  String? root,
  String? keptRoot, {
  int maxBytes = defaultMediaCacheBytes,
}) {
  final sep = Platform.pathSeparator;
  final name = accountDatabaseName(accountKey);
  final paths = root == null ? appStoragePaths() : null;
  final cacheBase = root ?? paths!.cache;
  final keptBase = keptRoot ?? (root == null ? paths!.kept : '$root${sep}kept');
  final legacyBase = root ?? paths!.legacyCache;
  return DiskMediaCache(
    Directory('$cacheBase$sep$name'),
    maxBytes: maxBytes,
    keptDirectory: Directory('$keptBase$sep$name'),
    legacyDirectory: Directory('$legacyBase$sep$name'),
    onKeptRoot: excludeFromBackup,
  );
}

/// Katalog pamięci podręcznej aplikacji (`cache` z [appStoragePaths]).
String mediaCacheRoot({Map<String, String>? environment}) =>
    appStoragePaths(environment: environment).cache;

/// Katalog kopii plików archiwum (`kept` z [appStoragePaths]).
String keptFilesRoot({Map<String, String>? environment}) =>
    appStoragePaths(environment: environment).kept;

/// Miejsca plików aplikacji na dysku.
typedef AppStoragePaths = ({
  /// Pamięć podręczna mediów (system może ją wyczyścić).
  String cache,

  /// Kopie plików archiwum (ARC-03): trwały katalog danych aplikacji, obok baz kont.
  String kept,

  /// Pamięć podręczna sprzed ARC-10 (z kopiami w podkatalogach `kept` kont).
  String legacyCache,

  /// Katalog dokumentów aplikacji (`path_provider`), w którym drift trzyma bazy kont na
  /// Androidzie, iOS i macOS; null na Linuksie i Windows (tam `databaseDirectoryFor`).
  String? documents,
});

/// Miejsca plików bez `path_provider` (zależność tylko pośrednia), z katalogu tymczasowego
/// i zmiennych środowiska:
///
/// - Linux: pamięć w `$XDG_CACHE_HOME` albo `~/.cache`, kopie w `$XDG_DATA_HOME` albo
///   `~/.local/share` (jak bazy kont, `databaseDirectoryFor`);
/// - Windows: pamięć w `%LOCALAPPDATA%`, kopie w `%APPDATA%` (jak bazy kont);
/// - Android: katalog tymczasowy to `<dane aplikacji>/code_cache` (czyszczony przy aktualizacji);
///   pamięć w `<dane>/cache`, kopie w `<dane>/app_flutter` (katalog dokumentów `path_provider`,
///   w którym drift trzyma bazy kont);
/// - iOS: katalog tymczasowy to `<kontener>/tmp`; pamięć w `<kontener>/Library/Caches`, kopie
///   w `<kontener>/Documents` (bazy kont);
/// - macOS (piaskownica, `HOME` to katalog danych kontenera): pamięć w `~/Library/Caches`, kopie
///   w `~/Documents` (bazy kont).
///
/// Wszędzie w podkatalogach `flutchat/media` i `flutchat/kopie`. Gdy brak potrzebnych
/// zmiennych (Linux bez `HOME`), zostaje katalog tymczasowy.
AppStoragePaths appStoragePaths({
  Map<String, String>? environment,
  String? os,
  String? systemTemp,
  String? separator,
}) {
  final env = environment ?? Platform.environment;
  final system = os ?? Platform.operatingSystem;
  final sep = separator ?? Platform.pathSeparator;
  var temp = systemTemp ?? Directory.systemTemp.path;
  while (temp.length > 1 && temp.endsWith(sep)) {
    temp = temp.substring(0, temp.length - 1);
  }
  String parent(String path) {
    final i = path.lastIndexOf(sep);
    return i <= 0 ? path : path.substring(0, i);
  }

  String? absolute(String? value) =>
      value != null && value.startsWith('/') ? value : null;
  String? nonEmpty(String? value) =>
      value == null || value.isEmpty ? null : value;
  final home = nonEmpty(env['HOME']);

  String? cache;
  String? data;
  String? documents;
  var legacy = temp;
  switch (system) {
    case 'linux':
      cache =
          absolute(env['XDG_CACHE_HOME']) ??
          (home == null ? null : '$home/.cache');
      data =
          absolute(env['XDG_DATA_HOME']) ??
          (home == null ? null : '$home/.local/share');
      legacy = cache ?? temp;
    case 'windows':
      cache = nonEmpty(env['LOCALAPPDATA']);
      data = nonEmpty(env['APPDATA']) ?? cache;
      legacy = cache ?? temp;
    case 'android':
      final app = parent(temp);
      cache = '$app${sep}cache';
      data = documents = '$app${sep}app_flutter';
    case 'ios':
      final container = parent(temp);
      cache = '$container${sep}Library${sep}Caches';
      data = documents = '$container${sep}Documents';
    case 'macos':
      if (home != null) {
        cache = '$home${sep}Library${sep}Caches';
        data = documents = '$home${sep}Documents';
      }
  }
  String under(String base, String name) => '$base${sep}flutchat$sep$name';
  return (
    cache: under(cache ?? temp, 'media'),
    kept: under(data ?? temp, 'kopie'),
    legacyCache: under(legacy, 'media'),
    documents: documents,
  );
}

/// Pamięć podręczna w plikach jednego katalogu. Nazwa pliku to skrót klucza, a w pliku jest
/// też sam klucz (sprawdzany przy odczycie, więc kolizja skrótów nie podmieni treści).
/// Po przekroczeniu [maxBytes] usuwa najdawniej używane pliki do 80% limitu.
///
/// Katalog jest prywatny: powstaje z prawami 0700 (poza Windows) i nie może być dowiązaniem.
/// Katalog dostępny dla innych użytkowników (starszy albo podłożony, np. we wspólnym `/tmp`)
/// jest usuwany i tworzony od nowa; gdy się nie da, pamięć nie jest używana.
///
/// Kopie plików ([kept]) leżą w [keptDirectory], zwykle w trwałym katalogu danych aplikacji
/// (domyślnie podkatalog `kept`, jak przed ARC-10). On i jego katalog nadrzędny są prywatne
/// (0700, nie dowiązania); kopii nie usuwa się z powodu praw: katalog dostępny dla innych
/// dostaje prawa 0700. [onKeptRoot] dostaje katalog nadrzędny kopii po jego przygotowaniu
/// (iOS i macOS: wykluczenie z kopii zapasowej). Kopie ze starego miejsca
/// (`<legacyDirectory>/kept`) przenosi pierwsze wczytanie kopii; potem znika też stary katalog
/// konta, gdy to nie [directory].
///
/// [wipe] czeka na zapisy w toku, więc nic nie zostaje na dysku po wylogowaniu.
final class DiskMediaCache implements MediaCache {
  DiskMediaCache(
    this.directory, {
    this.maxBytes = defaultMediaCacheBytes,
    Directory? keptDirectory,
    this.legacyDirectory,
    this.onKeptRoot,
  }) : keptDirectory =
           keptDirectory ??
           Directory('${directory.path}${Platform.pathSeparator}kept');

  final Directory directory;
  final Directory keptDirectory;
  final Directory? legacyDirectory;
  final void Function(String path)? onKeptRoot;
  final int maxBytes;
  int? _size;
  bool _wiped = false;
  bool _keptRootReported = false;
  final _random = Random();
  final _writes = <Future<void>>{};

  static const _magic = [0x46, 0x43, 0x4D, 0x32]; // FCM2

  /// [_evict] i [_measure] liczą tylko pliki katalogu konta, więc kopie mają własny limit.
  @override
  late final DiskKeptFiles kept = DiskKeptFiles(
    keptDirectory,
    prepare: _privateKept,
    hash: _hash,
    migrate: _legacyKept == null ? null : _migrate,
  );

  /// Kopie sprzed ARC-10, gdy leżą gdzie indziej niż [keptDirectory].
  Directory? get _legacyKept {
    final legacy = legacyDirectory;
    if (legacy == null) return null;
    final old = Directory('${legacy.path}${Platform.pathSeparator}kept');
    return old.path == keptDirectory.path ? null : old;
  }

  Future<void> _migrate() async {
    final old = _legacyKept!;
    if (FileSystemEntity.typeSync(old.path, followLinks: false) !=
        FileSystemEntityType.directory) {
      return;
    }
    try {
      await moveKeptFiles(old, keptDirectory, prepare: _privateKept);
      final legacy = legacyDirectory!;
      // Stara pamięć podręczna w katalogu tymczasowym (Android `code_cache`) i tak zniknie.
      if (legacy.path != directory.path && legacy.existsSync()) {
        await legacy.delete(recursive: true);
      }
    } on FileSystemException {
      // Stare kopie zostają na miejscu; kolejne uruchomienie spróbuje znowu.
    }
  }

  /// Przygotowuje prywatny katalog kopii i jego katalog nadrzędny.
  bool _privateKept() {
    if (_wiped) return false;
    final root = keptDirectory.parent;
    if (!_ensurePrivate(root)) return false;
    if (!_keptRootReported) {
      _keptRootReported = true;
      onKeptRoot?.call(root.path);
    }
    return _ensurePrivate(keptDirectory);
  }

  /// Katalog [dir] tylko dla użytkownika. Brakujący tworzy z prawami 0700; istniejącemu
  /// z szerszymi prawami odbiera prawa grupy i innych (kopie są trwałe, więc nie usuwa go jak
  /// pamięci podręcznej). Fałsz: dowiązanie, plik albo nie da się.
  static bool _ensurePrivate(Directory dir) {
    var type = FileSystemEntity.typeSync(dir.path, followLinks: false);
    if (type == FileSystemEntityType.notFound) {
      _createPrivateAt(dir);
      type = FileSystemEntity.typeSync(dir.path, followLinks: false);
    }
    if (type != FileSystemEntityType.directory) return false;
    if (_isPrivateAt(dir)) return true;
    try {
      Process.runSync('chmod', ['700', dir.path]);
    } on Object {
      // Niżej: katalog nieprywatny nie jest używany.
    }
    return _isPrivateAt(dir);
  }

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
    for (final dir in [directory, keptDirectory, ?legacyDirectory]) {
      try {
        if (dir.existsSync()) await dir.delete(recursive: true);
      } on FileSystemException {
        // Katalogu już nie ma albo jest zajęty; ponowne wylogowanie spróbuje znowu.
      }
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

  bool _isPrivate() => _isPrivateAt(directory);

  static bool _isPrivateAt(Directory dir) =>
      Platform.isWindows || dir.statSync().mode & 0x3f == 0; // 0o077

  void _createPrivate() => _createPrivateAt(directory);

  /// Tworzy katalog z prawami 0700: katalog tymczasowy (`mkdtemp`) przemianowany na docelowy.
  static void _createPrivateAt(Directory dir) {
    final parent = dir.parent..createSync(recursive: true);
    final temp = parent.createTempSync('.new-');
    try {
      temp.renameSync(dir.path);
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
