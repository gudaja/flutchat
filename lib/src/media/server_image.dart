import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutchat/src/media/media_loader.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:rc_rest/rc_rest.dart';

/// Obraz z serwera (awatar, załącznik, własne emoji) przez [MediaLoader]: z danymi logowania
/// tylko dla zaufanych hostów i z pamięcią podręczną konta.
///
/// Klucz obrazu w pamięci Fluttera to konto i adres bez tokenu, więc ten sam obraz w dwóch
/// miejscach jest dekodowany raz, a konta się nie mieszają. Błędy ([AvatarPhotoMissing],
/// [UnsupportedImageFormat], `RcException`) trafiają do `errorBuilder` widżetu `Image`; `RcAvatar`
/// rysuje wtedy inicjał. Obraz zakończony błędem jest usuwany z pamięci obrazów Fluttera (jak
/// w `NetworkImage`), więc kolejne rozwiązanie po powrocie sieci pobiera go od nowa.
@immutable
class ServerImage extends ImageProvider<ServerImage> {
  const ServerImage(
    this.loader,
    this.url, {
    this.kind = ServerImageKind.attachment,
    this.scale = 1,
  });

  final MediaLoader loader;

  /// Adres bez tokenu (z `ServerMediaUrls`).
  final Uri url;
  final ServerImageKind kind;
  final double scale;

  String get _cacheKey => ServerMediaUrls.cacheKey(url);

  @override
  Future<ServerImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(ServerImage key, ImageDecoderCallback decode) {
    return MultiFrameImageStreamCompleter(
      codec: _load(key, decode),
      scale: key.scale,
      debugLabel: 'ServerImage(${key._cacheKey})',
    );
  }

  static Future<ui.Codec> _load(
    ServerImage key,
    ImageDecoderCallback decode,
  ) async {
    try {
      final media = await key.loader.load(key.url, kind: key.kind);
      if (media.isSvg) throw UnsupportedImageFormat(media.contentType);
      return await decode(await ui.ImmutableBuffer.fromUint8List(media.bytes));
    } on Object {
      // `ImageCache` trzymałby błąd pod tym kluczem do końca działania aplikacji.
      scheduleMicrotask(() => PaintingBinding.instance.imageCache.evict(key));
      rethrow;
    }
  }

  @override
  bool operator ==(Object other) =>
      other is ServerImage &&
      other.loader.accountKey == loader.accountKey &&
      other._cacheKey == _cacheKey &&
      other.kind == kind &&
      other.scale == scale;

  @override
  int get hashCode => Object.hash(loader.accountKey, _cacheKey, kind, scale);

  @override
  String toString() => 'ServerImage($_cacheKey, $kind)';
}
