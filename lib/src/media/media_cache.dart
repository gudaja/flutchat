import 'dart:typed_data';

import 'package:flutchat/src/media/kept_files.dart';
import 'package:flutchat/src/media/media_cache_stub.dart'
    if (dart.library.io) 'package:flutchat/src/media/media_cache_io.dart'
    as platform;

/// Zapamiętana treść zasobu albo informacja, że awatar nie ma zdjęcia.
final class CachedMedia {
  const CachedMedia(this.bytes, {this.contentType, this.storedAt})
    : isNoPhoto = false;

  /// Awatar bez zdjęcia (serwer podał obraz zastępczy z inicjałem).
  CachedMedia.noPhoto({this.storedAt})
    : bytes = Uint8List(0),
      contentType = null,
      isNoPhoto = true;

  final Uint8List bytes;
  final String? contentType;
  final bool isNoPhoto;

  /// Kiedy treść pobrano z serwera (do odświeżania adresów bez `etag`); null, gdy nieznane.
  final DateTime? storedAt;
}

/// Pamięć podręczna plików i awatarów jednego konta. Klucz to adres bez tokenu
/// (`ServerMediaUrls.cacheKey`), z `etag`, więc nowa wersja ma nowy klucz.
abstract interface class MediaCache {
  Future<CachedMedia?> read(String key);

  /// Błąd zapisu nie trafia do wywołującego: pamięć podręczna jest tylko przyspieszeniem.
  Future<void> write(String key, CachedMedia media);

  /// Usuwa wszystko (po wylogowaniu), także [kept].
  Future<void> wipe();

  /// Kopie plików archiwum (ARC-03) w tej samej pamięci konta; null, gdy pamięć ich nie
  /// obsługuje (web, pamięć w RAM).
  KeptFiles? get kept;
}

/// Pamięć na dysku dla konta [accountKey]: osobny katalog konta w katalogu pamięci podręcznej
/// aplikacji (Linux: `$XDG_CACHE_HOME` albo `~/.cache`, Windows: `%LOCALAPPDATA%`, pozostałe:
/// katalog tymczasowy aplikacji). Na web: [MemoryMediaCache] (resztą zajmuje się pamięć
/// podręczna przeglądarki). [root] zastępuje katalog bazowy (testy, katalog z `path_provider`).
MediaCache openMediaCache(
  String accountKey, {
  String? root,
  int maxBytes = defaultMediaCacheBytes,
}) => platform.openMediaCache(accountKey, root: root, maxBytes: maxBytes);

/// Usuwa pamięć konta bez jej otwierania (np. po wylogowaniu konta, które nie jest otwarte).
Future<void> wipeMediaCache(String accountKey, {String? root}) =>
    platform.wipeMediaCache(accountKey, root: root);

const defaultMediaCacheBytes = 200 * 1024 * 1024;

/// Pamięć w RAM z limitem rozmiaru, usuwa najdawniej używane.
final class MemoryMediaCache implements MediaCache {
  MemoryMediaCache({this.maxBytes = 32 * 1024 * 1024});

  final int maxBytes;
  final _entries = <String, CachedMedia>{};
  int _size = 0;

  @override
  KeptFiles? get kept => null;

  @override
  Future<CachedMedia?> read(String key) async {
    final media = _entries.remove(key);
    if (media != null) _entries[key] = media;
    return media;
  }

  @override
  Future<void> write(String key, CachedMedia media) async {
    if (media.bytes.length > maxBytes) return;
    final old = _entries.remove(key);
    if (old != null) _size -= old.bytes.length;
    _entries[key] = media;
    _size += media.bytes.length;
    while (_size > maxBytes && _entries.isNotEmpty) {
      final oldest = _entries.keys.first;
      _size -= _entries.remove(oldest)!.bytes.length;
    }
  }

  @override
  Future<void> wipe() async {
    _entries.clear();
    _size = 0;
  }
}
