import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutchat/src/e2ee/e2ee_files.dart';
import 'package:flutchat/src/media/media_loader.dart';
import 'package:flutchat/src/media/svg_raster.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_rest/rc_rest.dart';

/// Obraz z serwera (awatar, załącznik, własne emoji) przez [MediaLoader]: z danymi logowania
/// tylko dla zaufanych hostów i z pamięcią podręczną konta.
///
/// Klucz obrazu w pamięci Fluttera to konto i adres bez tokenu, więc ten sam obraz w dwóch
/// miejscach jest dekodowany raz, a konta się nie mieszają. Błędy ([AvatarPhotoMissing],
/// [UnsupportedImageFormat], `RcException`) trafiają do `errorBuilder` widżetu `Image`; `RcAvatar`
/// rysuje wtedy inicjał. Obraz zakończony błędem jest usuwany z pamięci obrazów Fluttera (jak
/// w `NetworkImage`), więc kolejne rozwiązanie po powrocie sieci pobiera go od nowa. SVG jest
/// rysowane do bitmapy tylko po sprawdzeniu ([rasterizeSvg]).
///
/// Z [encrypted] (odszyfrowany załącznik z pokoju szyfrowanego) obraz jest odszyfrowywany
/// dopiero po pobraniu całości i sprawdzeniu skrótu ([MediaLoader.loadDecrypted]); na dysku
/// zostaje szyfrogram.
@immutable
class ServerImage extends ImageProvider<ServerImage> {
  const ServerImage(
    this.loader,
    this.url, {
    this.kind = ServerImageKind.attachment,
    this.scale = 1,
    this.encrypted,
  });

  final MediaLoader loader;

  /// Adres bez tokenu (z `ServerMediaUrls`).
  final Uri url;
  final ServerImageKind kind;
  final double scale;

  /// Załącznik z kluczem pliku (`encryption`, `hashes`); null dla zwykłego obrazu.
  final Attachment? encrypted;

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
      final attachment = key.encrypted;
      final secret = attachment == null
          ? null
          : await attachmentSecret(attachment);
      final media = secret == null
          ? await key.loader.load(key.url, kind: key.kind)
          : await key.loader.loadDecrypted(
              key.url,
              secret,
              contentType: attachment?.imageType,
            );
      final bytes = media.isSvg ? await rasterizeSvg(media.bytes) : media.bytes;
      return await decode(await ui.ImmutableBuffer.fromUint8List(bytes));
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
      other.scale == scale &&
      (other.encrypted == null) == (encrypted == null);

  @override
  int get hashCode =>
      Object.hash(loader.accountKey, _cacheKey, kind, scale, encrypted == null);

  @override
  String toString() => 'ServerImage($_cacheKey, $kind)';
}
