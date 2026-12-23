import 'dart:convert';
import 'dart:typed_data';

import 'package:flutchat/src/e2ee/e2ee_files.dart';
import 'package:flutter_test/flutter_test.dart';

/// JPEG 4×2 z EXIF (big-endian, `MM`) i orientacją 6 (obrót o 90°), z Pillow.
final _rotated = base64Decode(
  '/9j/4AAQSkZJRgABAQAAAQABAAD/4QAiRXhpZgAATU0AKgAAAAgAAQESAAMAAAABAAYAAAAAAAD/2wBDABALDA4MChAODQ4SERATGCgaGBYWGDEjJR0oOjM9PDkzODdASFxOQERXRTc4UG1RV19iZ2hnPk1xeXBkeFxlZ2P/2wBDARESEhgVGC8aGi9jQjhCY2NjY2NjY2NjY2NjY2NjY2NjY2NjY2NjY2NjY2NjY2NjY2NjY2NjY2NjY2NjY2NjY2P/wAARCAACAAQDASIAAhEBAxEB/8QAHwAAAQUBAQEBAQEAAAAAAAAAAAECAwQFBgcICQoL/8QAtRAAAgEDAwIEAwUFBAQAAAF9AQIDAAQRBRIhMUEGE1FhByJxFDKBkaEII0KxwRVS0fAkM2JyggkKFhcYGRolJicoKSo0NTY3ODk6Q0RFRkdISUpTVFVWV1hZWmNkZWZnaGlqc3R1dnd4eXqDhIWGh4iJipKTlJWWl5iZmqKjpKWmp6ipqrKztLW2t7i5usLDxMXGx8jJytLT1NXW19jZ2uHi4+Tl5ufo6erx8vP09fb3+Pn6/8QAHwEAAwEBAQEBAQEBAQAAAAAAAAECAwQFBgcICQoL/8QAtREAAgECBAQDBAcFBAQAAQJ3AAECAxEEBSExBhJBUQdhcRMiMoEIFEKRobHBCSMzUvAVYnLRChYkNOEl8RcYGRomJygpKjU2Nzg5OkNERUZHSElKU1RVVldYWVpjZGVmZ2hpanN0dXZ3eHl6goOEhYaHiImKkpOUlZaXmJmaoqOkpaanqKmqsrO0tba3uLm6wsPExcbHyMnK0tPU1dbX2Nna4uPk5ebn6Onq8vP09fb3+Pn6/9oADAMBAAIRAxEAPwDHooorhPqD/9k=',
);

/// [_rotated] z inną wartością orientacji (pole wartości wpisu 0x0112).
Uint8List withOrientation(int value) {
  final bytes = Uint8List.fromList(_rotated);
  for (var i = 0; i + 10 < bytes.length; i++) {
    if (bytes[i] == 0x01 && bytes[i + 1] == 0x12 && bytes[i + 3] == 3) {
      bytes[i + 9] = value;
      return bytes;
    }
  }
  throw StateError('brak wpisu orientacji');
}

void main() {
  // NAP-27: f13 zakładał, że `ImageDescriptor` podaje wymiary sprzed obrotu EXIF. Silnik
  // 3.50.3 (dekoder Skia, ten sam na pulpicie i w testach; web dekoduje przeglądarką)
  // podaje je już po obrocie, tak jak `naturalWidth/Height` w kliencie web. Test pilnuje,
  // żeby `image_dimensions` zaszyfrowanego zdjęcia pionowego nie wróciły do zamienionych.
  testWidgets('wymiary zdjęcia z obrotem EXIF jak w przeglądarce', (
    tester,
  ) async {
    // Nagłówek (pulpit, telefony) i dekodowanie (web, gdzie nagłówka silnik nie czyta).
    for (final decode in [false, true]) {
      Future<ImageSize?> size(Uint8List bytes) => tester.runAsync<ImageSize?>(
        () => readImageSize(
          bytes.length,
          () => Stream.value(bytes),
          decode: decode,
        ),
      );
      // 90° (6) i 270° (8): szerokość i wysokość zamienione.
      expect(await size(_rotated), (width: 2, height: 4), reason: '$decode');
      expect(await size(withOrientation(8)), (width: 2, height: 4));
      // Bez obrotu (1) i 180° (3): bez zmian.
      expect(await size(withOrientation(1)), (width: 4, height: 2));
      expect(await size(withOrientation(3)), (width: 4, height: 2));
    }
  });
}
