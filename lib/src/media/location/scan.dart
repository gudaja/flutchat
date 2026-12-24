import 'dart:typed_data';

import 'package:flutchat/src/media/location/bytes.dart';

/// Ślady położenia w surowych bajtach, niezależne od budowy pliku. Wzorce są na tyle długie,
/// że w skompresowanym obrazie czy filmie praktycznie nie trafiają się przypadkiem:
/// - wpis wskaźnika katalogu GPS w EXIF (znacznik 0x8825, typ LONG albo IFD, liczba 1)
///   w obu kolejnościach bajtów (8 bajtów);
/// - nazwy właściwości XMP i kluczy QuickTime z położeniem;
/// - pudełka `©xyz` i `loci` tylko z wiarygodną długością przed nazwą (rozmiar do 64 KB,
///   czyli dodatkowe dwa zerowe bajty);
/// - te same nazwy XMP w UTF-16 i UTF-32 (XMP dopuszcza te kodowania, a parser czyta tylko
///   UTF-8, więc taki pakiet może jedynie zatrzymać plik);
/// - znacznik Matroski (MKV, WebM) `LOCATION` (pliku tej budowy aplikacja nie czyści).
///
/// Służy do sprawdzenia wyniku (po usunięciu nie może zostać żaden ślad) i do plików
/// o nieznanej albo uszkodzonej budowie. Zakresy `ignore` (bezwzględne w pliku) parser już
/// przeczytał i uznał za puste (np. katalog GPS bez współrzędnych): ślad w całości w nich nie
/// zatrzymuje pliku, który dzięki temu idzie bez zmian.
final class LocationScanner {
  LocationScanner({this._ignore = const []});

  final List<(int, int)> _ignore;
  bool _found = false;
  Uint8List _tail = Uint8List(0);
  int _next = 0;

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
    final base = _next - _tail.length;
    _next += chunk.length;
    if (_contains(data, base, _ignore)) {
      _found = true;
      return;
    }
    final keep = data.length < _overlap ? data.length : _overlap;
    _tail = Uint8List.fromList(Uint8List.sublistView(data, data.length - keep));
  }
}

/// Czy w [data] jest ślad położenia (patrz [LocationScanner]).
bool containsLocationMarker(
  Uint8List data, {
  List<(int, int)> ignore = const [],
}) => _contains(data, 0, ignore);

/// Tekst w UTF-16 i UTF-32 bez bajtów zerowych przed pierwszą literą: ten sam wzorzec pasuje
/// wtedy do obu kolejności bajtów, a skaner nie zatrzymuje się na każdym zerze.
Iterable<Uint8List> _wide(String text) sync* {
  for (final width in const [2, 4]) {
    final out = Uint8List((text.length - 1) * width + 1);
    for (var i = 0; i < text.length; i++) {
      out[i * width] = text.codeUnitAt(i);
    }
    yield out;
  }
}

const _texts = [
  'GPSLatitude',
  'GPSLongitude',
  'GpsLatitude',
  'GpsLongitude',
  'ISO6709',
  'LocationShown',
  'LocationCreated',
  'photoshop:City',
  'Iptc4xmpCore:Location',
];

final _patterns = <Uint8List>[
  Uint8List.fromList([0x88, 0x25, 0x00, 0x04, 0x00, 0x00, 0x00, 0x01]),
  Uint8List.fromList([0x25, 0x88, 0x04, 0x00, 0x01, 0x00, 0x00, 0x00]),
  Uint8List.fromList([0x88, 0x25, 0x00, 0x0D, 0x00, 0x00, 0x00, 0x01]),
  Uint8List.fromList([0x25, 0x88, 0x0D, 0x00, 0x01, 0x00, 0x00, 0x00]),
  for (final text in _texts) asciiBytes(text),
  for (final text in _texts) ..._wide(text),
  // Matroska: identyfikator TagName (0x45A3), długość 8, nazwa.
  Uint8List.fromList([0x45, 0xA3, 0x88, ...asciiBytes('LOCATION')]),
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

bool _contains(Uint8List data, int base, List<(int, int)> ignore) {
  final n = data.length;
  final first = _first;
  for (var i = 0; i < n; i++) {
    if (first[data[i]] == 0) continue;
    for (final p in _patterns) {
      if (_matchAt(data, i, p) && !_ignored(base + i, p.length, ignore)) {
        return true;
      }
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

bool _ignored(int at, int length, List<(int, int)> ignore) {
  for (final (start, end) in ignore) {
    if (at >= start && at + length <= end) return true;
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
