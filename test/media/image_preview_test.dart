import 'dart:convert';
import 'dart:io';
import 'dart:ui' show Size;

import 'package:flutchat/src/media/image_preview.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';

void main() {
  Attachment fixtureAttachment() {
    final json =
        jsonDecode(File('test/fixtures/md/att-image.json').readAsStringSync())
            as Json;
    final message = Message.fromJson(json['message']! as Json);
    return message.attachments.firstWhere((a) => a.imageUrl != null);
  }

  test('obrazek z załącznika serwera: podgląd JPEG i wymiary', () {
    final image = AttachmentImage.of(fixtureAttachment())!;
    expect(image.link, startsWith('/file-upload/'));
    expect(image.size, isNotNull);
    final preview = image.preview!;
    // Nagłówek JPEG.
    expect(preview.sublist(0, 2), [0xFF, 0xD8]);
    expect(image.previewImage, isNotNull);
  });

  test('załącznik bez obrazka i bez podglądu', () {
    expect(AttachmentImage.of(const Attachment(title: 'a.txt')), isNull);
    final image = AttachmentImage.of(
      const Attachment(imageUrl: '/file-upload/F/a.png'),
    )!;
    expect(image.preview, isNull);
    expect(image.size, isNull);
    expect(
      image.placeholderSize(maxWidth: 150, maxHeight: 300),
      const Size(150, 150),
    );
  });

  test('podgląd: base64, z prefiksem data:, bez dopełnienia, zły', () {
    expect(decodeImagePreview(base64.encode([1, 2, 3])), [1, 2, 3]);
    expect(
      decodeImagePreview('data:image/jpeg;base64,${base64.encode([4, 5])}'),
      [4, 5],
    );
    expect(decodeImagePreview('AQID'), [1, 2, 3]);
    expect(decodeImagePreview('AQI'), [1, 2]);
    expect(decodeImagePreview(null), isNull);
    expect(decodeImagePreview(''), isNull);
    expect(decodeImagePreview('***'), isNull);
  });

  test('miejsce na obraz: proporcje, bez powiększania', () {
    const thumb = AttachmentImage(link: 'x', size: Size(480, 360));
    expect(
      thumb.placeholderSize(maxWidth: 240, maxHeight: 400),
      const Size(240, 180),
    );
    expect(
      thumb.placeholderSize(maxWidth: 1000, maxHeight: 90),
      const Size(120, 90),
    );
    expect(
      thumb.placeholderSize(maxWidth: 1000, maxHeight: 1000),
      const Size(480, 360),
    );
    expect(
      fitImageSize(Size.zero, maxWidth: 10, maxHeight: 10),
      Size.zero,
    );
  });
}
