import 'dart:async';
import 'dart:typed_data';

import 'package:flutchat/src/media/media_cache.dart';
import 'package:flutchat/src/media/svg_raster.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_e2ee/rc_e2ee.dart';
import 'package:rc_rest/rc_rest.dart';

/// Awatar bez zdjęcia: serwer podał zastępczy obraz z inicjałem (SVG). `RcAvatar` rysuje wtedy
/// własny inicjał (ten wyjątek trafia do jego `errorBuilder`).
final class AvatarPhotoMissing implements Exception {
  const AvatarPhotoMissing();

  @override
  String toString() => 'AvatarPhotoMissing';
}

/// Obraz w formacie, którego nie da się pokazać (np. niebezpieczne albo uszkodzone SVG).
final class UnsupportedImageFormat implements Exception {
  const UnsupportedImageFormat(this.contentType);

  final String? contentType;

  @override
  String toString() => 'UnsupportedImageFormat($contentType)';
}

/// Zasób większy niż dopuszczalny dla obrazu w pamięci.
final class MediaTooLarge implements Exception {
  const MediaTooLarge(this.limit);

  final int limit;

  @override
  String toString() => 'MediaTooLarge($limit)';
}

/// Rodzaj obrazu z serwera: od niego zależy rozpoznanie „brak zdjęcia”.
enum ServerImageKind { avatar, attachment, emoji }

/// Treść obrazu z serwera.
final class LoadedMedia {
  const LoadedMedia(this.bytes, {this.contentType});

  final Uint8List bytes;
  final String? contentType;

  /// SVG także pod innym typem niż obrazowy (np. `text/plain` z serwera plików).
  bool get isSvg =>
      contentType == 'image/svg+xml' ||
      (!(contentType?.startsWith('image/') ?? false) && looksLikeSvg(bytes));
}

/// Pobiera obrazy (awatary, załączniki, emoji) przez [RcMediaClient] z pamięcią podręczną konta.
///
/// Klucz pamięci to adres bez tokenu ([ServerMediaUrls.cacheKey]). Awatar, który przyszedł jako
/// SVG, to obraz zastępczy z inicjałem: zapamiętany jako „brak zdjęcia” i zgłaszany jako
/// [AvatarPhotoMissing]. Błędy nie są zapamiętywane. Jednoczesne żądania tego samego adresu
/// (bez własnego przerwania) dzielą jedno pobranie.
///
/// Awatar i emoji bez `etag` w adresie (np. awatar autora wiadomości) mogą się zmienić pod tym
/// samym adresem, więc ich zapamiętana wersja (także „brak zdjęcia”) jest ważna [unversionedMaxAge];
/// starsza jest pobierana od nowa, a przy błędzie sieci zostaje stara. Pliki z wiadomości się nie
/// zmieniają.
class MediaLoader {
  MediaLoader({
    required this.accountKey,
    required this.client,
    required this.cache,
    this.maxBytes = 64 * 1024 * 1024,
    this.unversionedMaxAge = const Duration(hours: 1),
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  /// Konto, do którego należy pamięć (część klucza obrazu w pamięci Fluttera).
  final String accountKey;
  final RcMediaClient client;
  final MediaCache cache;

  /// Największy obraz trzymany w pamięci.
  final int maxBytes;

  /// Ważność zapamiętanego awatara albo emoji bez `etag` w adresie.
  final Duration unversionedMaxAge;
  final DateTime Function() _now;

  final _inFlight = <String, Future<CachedMedia>>{};
  final _active = <RcCancelToken>{};
  bool _closed = false;

  /// Przerywa trwające pobrania; kolejne [load] kończą się [RcCancelledException] (konto
  /// zamknięte albo wylogowane: nic z niego nie trafi już do pamięci obrazów).
  void close() {
    _closed = true;
    for (final token in _active.toList()) {
      token.cancel();
    }
  }

  /// Rzuca [RcException], [AvatarPhotoMissing] albo [MediaTooLarge].
  Future<LoadedMedia> load(
    Uri url, {
    ServerImageKind kind = ServerImageKind.attachment,
    void Function(int received, int? total)? onProgress,
    RcCancelToken? cancel,
  }) async {
    final key = ServerMediaUrls.cacheKey(url);
    _throwIfClosed(url);
    final CachedMedia media;
    if (cancel == null && onProgress == null) {
      final shared = _inFlight[key];
      if (shared != null) {
        media = await shared;
      } else {
        final fetching = _cachedOrFetched(key, url, kind, null, null);
        _inFlight[key] = fetching;
        try {
          media = await fetching;
        } finally {
          unawaited(_inFlight.remove(key));
        }
      }
    } else {
      media = await _cachedOrFetched(key, url, kind, onProgress, cancel);
    }
    _throwIfClosed(url);
    if (media.isNoPhoto) throw const AvatarPhotoMissing();
    return LoadedMedia(media.bytes, contentType: media.contentType);
  }

  /// Plik szyfrowany end-to-end (obraz z wiadomości w pokoju szyfrowanym): pamięć podręczna
  /// i pobranie jak w [load], więc na dysku jest tylko szyfrogram. Treść wraca dopiero po
  /// odszyfrowaniu całości i sprawdzeniu skrótu SHA-256 z metadanych; niezgodność albo
  /// uszkodzenie to [E2eFileIntegrityException]. [contentType] z odszyfrowanych metadanych
  /// (serwer zna tylko `application/octet-stream`).
  Future<LoadedMedia> loadDecrypted(
    Uri url,
    E2eFileSecret secret, {
    String? contentType,
    void Function(int received, int? total)? onProgress,
    RcCancelToken? cancel,
  }) async {
    final encrypted = await load(url, onProgress: onProgress, cancel: cancel);
    final plain = await decryptFileBytes(encrypted.bytes, secret);
    _throwIfClosed(url);
    return LoadedMedia(plain, contentType: contentType);
  }

  Future<CachedMedia> _cachedOrFetched(
    String key,
    Uri url,
    ServerImageKind kind,
    void Function(int received, int? total)? onProgress,
    RcCancelToken? cancel,
  ) async {
    final cached = await cache.read(key);
    if (cached != null && _isFresh(cached, url, kind)) return cached;
    _throwIfClosed(url);
    // Przerywany przez [cancel] albo [close].
    final token = RcCancelToken();
    if (cancel != null) {
      if (cancel.isCancelled) token.cancel();
      unawaited(cancel.whenCancelled.then((_) => token.cancel()));
    }
    _active.add(token);
    try {
      return await _fetch(key, url, kind, cached, onProgress, token);
    } finally {
      _active.remove(token);
    }
  }

  Future<CachedMedia> _fetch(
    String key,
    Uri url,
    ServerImageKind kind,
    CachedMedia? cached,
    void Function(int received, int? total)? onProgress,
    RcCancelToken cancel,
  ) async {
    final MediaResponse response;
    try {
      response = await client.open(url, cancel: cancel);
    } on RcCancelledException {
      rethrow;
    } on RcNetworkException {
      // Bez sieci lepsza starsza wersja niż żadna.
      if (cached != null) return cached;
      rethrow;
    }
    if (kind == ServerImageKind.avatar &&
        response.contentType == 'image/svg+xml') {
      _discard(response.body);
      _throwIfClosed(url);
      final none = CachedMedia.noPhoto(storedAt: _now());
      await cache.write(key, none);
      return none;
    }
    final total = response.length;
    if (total != null && total > maxBytes) {
      // Bez czytania reszty: przerwanie odczytu zamyka połączenie.
      _discard(response.body);
      throw MediaTooLarge(maxBytes);
    }
    final builder = BytesBuilder(copy: false);
    await for (final chunk in response.body) {
      builder.add(chunk);
      if (builder.length > maxBytes) throw MediaTooLarge(maxBytes);
      onProgress?.call(builder.length, total);
    }
    _throwIfClosed(url);
    final media = CachedMedia(
      builder.takeBytes(),
      contentType: response.contentType,
      storedAt: _now(),
    );
    await cache.write(key, media);
    return media;
  }

  bool _isFresh(CachedMedia media, Uri url, ServerImageKind kind) {
    if (kind == ServerImageKind.attachment) return true;
    if (url.queryParameters.containsKey('etag')) return true;
    final storedAt = media.storedAt;
    return storedAt != null && _now().difference(storedAt) < unversionedMaxAge;
  }

  void _throwIfClosed(Uri url) {
    if (_closed) throw RcCancelledException('GET ${url.path}: konto zamknięte');
  }

  static void _discard(Stream<List<int>> body) {
    unawaited(
      body
          .listen(null, onError: (Object _) {}, cancelOnError: true)
          .cancel()
          .catchError((Object _) {}),
    );
  }
}
