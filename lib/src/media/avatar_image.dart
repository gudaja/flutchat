import 'dart:typed_data';

import 'package:flutchat/src/media/location/location_strip.dart';

/// Obraz na awatar (osoby, pokoju) bez miejsca wykonania. Awatar widzi każdy na serwerze,
/// więc położenie znika zawsze, bez względu na ustawienie wysyłki zdjęć. Null, gdy nie da się
/// go usunąć: takiego pliku nie przyjmujemy.
Uint8List? avatarWithoutLocation(
  Uint8List data, {
  required String name,
  String? mimeType,
}) {
  final result = stripLocationInMemory(data, name: name, mimeType: mimeType);
  return switch (result.status) {
    LocationStripStatus.unchanged => data,
    LocationStripStatus.cleaned => result.bytes,
    LocationStripStatus.failed => null,
  };
}
