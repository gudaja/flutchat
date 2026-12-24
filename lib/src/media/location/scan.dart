import 'dart:typed_data';

import 'package:flutchat/src/media/location/bytes.dart';

/// Ślady położenia w surowych bajtach, niezależne od budowy pliku. Wzorce są na tyle długie,
/// że w skompresowanym obrazie czy filmie praktycznie nie trafiają się przypadkiem:
/// - wpis wskaźnika katalogu GPS w EXIF (znacznik 0x8825, typ LONG albo IFD, liczba 1)
///   w obu kolejnościach bajtów (8 bajtów);
/// - nazwy właściwości XMP i kluczy QuickTime z położeniem;
/// - pudełka `©xyz` i `loci` tylko z wiarygodną długością przed nazwą (rozmiar do 64 KB,
///   czyli dodatkowe dwa zerowe bajty).
///
/// Służy do sprawdzenia wyniku (po usunięciu nie może zostać żaden ślad) i do plików
/// o nieznanej albo uszkodzonej budowie.
final class LocationScanner {
  bool _found = false;
  Uint8List _tail = Uint8List(0);

  bool get found => _found;

  /// Kolejny kawałek pliku (w kolejności).
  void add(Uint8List chunk) {
    if (_found || chunk.isEmpty) return;
    final Uint8List data;
    if (_tail.isEmpty) {
      data = chunk;
    } else {
      data = Uint8List(_tail.length + chunk.length)
        ..setRange(0, _tail.length, _tail)
        ..setRange(_tail.length, _tail.length + chunk.length, chunk);
    }
    if (_contains(data)) {
      _found = true;
      return;
    }
    final keep = data.length < _overlap ? data.length : _overlap;
    _tail = Uint8List.fromList(Uint8List.sublistView(data, data.length - keep));
  }
}

/// Czy w [data] jest ślad położenia (patrz [LocationScanner]).
bool containsLocationMarker(Uint8List data) => _contains(data);

final _patterns = <Uint8List>[
  Uint8List.fromList([0x88, 0x25, 0x00, 0x04, 0x00, 0x00, 0x00, 0x01]),
  Uint8List.fromList([0x25, 0x88, 0x04, 0x00, 0x01, 0x00, 0x00, 0x00]),
  Uint8List.fromList([0x88, 0x25, 0x00, 0x0D, 0x00, 0x00, 0x00, 0x01]),
  Uint8List.fromList([0x25, 0x88, 0x0D, 0x00, 0x01, 0x00, 0x00, 0x00]),
  for (final text in const [
    'GPSLatitude',
    'GPSLongitude',
    'GpsLatitude',
    'GpsLongitude',
    'ISO6709',
    'LocationShown',
    'LocationCreated',
    'photoshop:City',
    'Iptc4xmpCore:Location',
  ])
    asciiBytes(text),
];

/// Nazwy pudełek, które liczą się tylko z rozmiarem 9…65535 tuż przed nimi.
final _boxes = <Uint8List>[
  Uint8List.fromList([0xA9, 0x78, 0x79, 0x7A]),
  asciiBytes('loci'),
];

final _first = () {
  final table = Uint8List(256);
  for (final p in [..._patterns, ..._boxes]) {
    table[p[0]] = 1;
  }
  return table;
}();

final _overlap = [
  for (final p in _patterns) p.length,
  for (final p in _boxes) p.length + 4,
].reduce((a, b) => a > b ? a : b);

bool _contains(Uint8List data) {
  final n = data.length;
  final first = _first;
  for (var i = 0; i < n; i++) {
    if (first[data[i]] == 0) continue;
    for (final p in _patterns) {
      if (_matchAt(data, i, p)) return true;
    }
    if (i >= 4) {
      for (final p in _boxes) {
        if (!_matchAt(data, i, p)) continue;
        final size =
            data[i - 4] << 24 |
            data[i - 3] << 16 |
            data[i - 2] << 8 |
            data[i - 1];
        if (size >= 9 && size <= 0xFFFF) return true;
      }
    }
  }
  return false;
}

bool _matchAt(Uint8List data, int i, Uint8List p) {
  if (i + p.length > data.length) return false;
  for (var j = 0; j < p.length; j++) {
    if (data[i + j] != p[j]) return false;
  }
  return true;
}
