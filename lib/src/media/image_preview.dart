import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' show Size;

import 'package:flutter/painting.dart' show MemoryImage;
import 'package:rc_core/rc_core.dart';

/// Obrazek z wiadomości przed pobraniem: mały podgląd z `image_preview` i rozmiar miejsca.
final class AttachmentImage {
  const AttachmentImage({required this.link, this.size, this.preview});

  /// Obrazek z załącznika; null, gdy załącznik nie jest obrazem.
  static AttachmentImage? of(Attachment attachment) {
    final link = attachment.imageUrl;
    if (link == null || link.isEmpty) return null;
    final dimensions = attachment.imageDimensions;
    return AttachmentImage(
      link: link,
      size:
          dimensions == null || dimensions.width <= 0 || dimensions.height <= 0
          ? null
          : Size(dimensions.width, dimensions.height),
      preview: decodeImagePreview(attachment.imagePreview),
    );
  }

  /// `image_url`: ścieżka miniatury (≤ 480×360) albo oryginału, gdy obraz jest mały.
  final String link;

  /// Wymiary obrazka pod [link] (dla miniatury: miniatury, nie oryginału); null, gdy serwer
  /// ich nie podał.
  final Size? size;

  /// Podgląd JPEG ok. 32 px do rozmycia w miejscu obrazka, zanim przyjdzie właściwy.
  final Uint8List? preview;

  MemoryImage? get previewImage {
    final bytes = preview;
    return bytes == null ? null : MemoryImage(bytes);
  }

  /// Rozmiar miejsca na obrazek w granicach [maxWidth] × [maxHeight], z zachowaniem proporcji
  /// i bez powiększania. Bez znanych wymiarów: kwadrat o boku [fallbackSide] (w granicach).
  Size placeholderSize({
    required double maxWidth,
    required double maxHeight,
    double fallbackSide = 200,
  }) => fitImageSize(
    size ?? Size.square(fallbackSide),
    maxWidth: maxWidth,
    maxHeight: maxHeight,
  );
}

/// Bajty podglądu `image_preview` (base64, czasem z prefiksem `data:`); null, gdy go nie ma albo
/// nie da się go odczytać.
Uint8List? decodeImagePreview(String? value) {
  if (value == null) return null;
  var text = value.trim();
  final comma = text.indexOf(',');
  if (text.startsWith('data:') && comma > 0) text = text.substring(comma + 1);
  if (text.isEmpty) return null;
  try {
    final bytes = base64.decode(base64.normalize(text));
    return bytes.isEmpty ? null : bytes;
  } on FormatException {
    return null;
  }
}

/// [image] zmniejszony proporcjonalnie, by zmieścił się w [maxWidth] × [maxHeight]; mniejszy
/// zostaje bez zmian. Wymiary niedodatnie dają [Size.zero].
Size fitImageSize(
  Size image, {
  required double maxWidth,
  required double maxHeight,
}) {
  if (image.width <= 0 ||
      image.height <= 0 ||
      maxWidth <= 0 ||
      maxHeight <= 0) {
    return Size.zero;
  }
  final scale = [
    1.0,
    maxWidth / image.width,
    maxHeight / image.height,
  ].reduce((a, b) => a < b ? a : b);
  return Size(image.width * scale, image.height * scale);
}
