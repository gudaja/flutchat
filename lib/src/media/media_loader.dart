import 'dart:async';
import 'dart:typed_data';

import 'package:flutchat/src/media/media_cache.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_rest/rc_rest.dart';

/// Awatar bez zdjęcia: serwer podał zastępczy obraz z inicjałem (SVG). `RcAvatar` rysuje wtedy
/// własny inicjał (ten wyjątek trafia do jego `errorBuilder`).
final class AvatarPhotoMissing implements Exception {
  const AvatarPhotoMissing();

  @override
  String toString() => 'AvatarPhotoMissing';
}

/// Obraz w formacie, którego nie da się zdekodować jako bitmapy (np. SVG).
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

  bool get isSvg => contentType == 'image/svg+xml';
}

/// Pobiera obrazy (awatary, załączniki, emoji) przez [RcMediaClient] z pamięcią podręczną konta.
///
/// Klucz pamięci to adres bez tokenu ([ServerMediaUrls.cacheKey]). Awatar, który przyszedł jako
/// SVG, to obraz zastępczy z inicjałem: zapamiętany jako „brak zdjęcia” i zgłaszany jako
/// [AvatarPhotoMissing]. Błędy nie są zapamiętywane. Jednoczesne żądania tego samego adresu
/// (bez własnego przerwania) dzielą jedno pobranie.
class MediaLoader {
  MediaLoader({
    required this.accountKey,
    required this.client,
    required this.cache,
    this.maxBytes = 64 * 1024 * 1024,
  });

  /// Konto, do którego należy pamięć (część klucza obrazu w pamięci Fluttera).
  final String accountKey;
  final RcMediaClient client;
  final MediaCache cache;

  /// Największy obraz trzymany w pamięci.
  final int maxBytes;

  final _inFlight = <String, Future<CachedMedia>>{};

  /// Rzuca [RcException], [AvatarPhotoMissing] albo [MediaTooLarge].
  Future<LoadedMedia> load(
    Uri url, {
    ServerImageKind kind = ServerImageKind.attachment,
    void Function(int received, int? total)? onProgress,
    RcCancelToken? cancel,
  }) async {
    final key = ServerMediaUrls.cacheKey(url);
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
    if (media.isNoPhoto) throw const AvatarPhotoMissing();
    return LoadedMedia(media.bytes, contentType: media.contentType);
  }

  Future<CachedMedia> _cachedOrFetched(
    String key,
    Uri url,
    ServerImageKind kind,
    void Function(int received, int? total)? onProgress,
    RcCancelToken? cancel,
  ) async {
    final cached = await cache.read(key);
    if (cached != null) return cached;
    final response = await client.open(url, cancel: cancel);
    if (kind == ServerImageKind.avatar &&
        response.contentType == 'image/svg+xml') {
      unawaited(response.body.drain<void>().catchError((Object _) {}));
      final none = CachedMedia.noPhoto();
      await cache.write(key, none);
      return none;
    }
    final total = response.length;
    if (total != null && total > maxBytes) {
      unawaited(response.body.drain<void>().catchError((Object _) {}));
      throw MediaTooLarge(maxBytes);
    }
    final builder = BytesBuilder(copy: false);
    await for (final chunk in response.body) {
      builder.add(chunk);
      if (builder.length > maxBytes) throw MediaTooLarge(maxBytes);
      onProgress?.call(builder.length, total);
    }
    final media = CachedMedia(
      builder.takeBytes(),
      contentType: response.contentType,
    );
    await cache.write(key, media);
    return media;
  }
}
