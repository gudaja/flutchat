import 'dart:typed_data';

import 'package:flutchat/src/preview/model/model_mesh.dart';
import 'package:flutchat/src/preview/model/model_text.dart';

/// Wavefront OBJ: wierzchołki (`v`, także z kolorem `v x y z r g b`) i ściany (`f`)
/// w postaciach `v`, `v/vt`, `v//vn`, `v/vt/vn`, z ujemnymi indeksami (od końca) i dowolną
/// liczbą wierzchołków (wielokąty dzielone na trójkąty). Grupy i obiekty (`g`, `o`), materiały
/// (`usemtl`) i pozostałe polecenia nie zmieniają siatki; pliku materiałów (`mtllib`) nie
/// pobieramy. Wiersz zakończony `\` ciągnie się w następnym. Oddaje postęp 0–1.
Iterable<double> readObj(Uint8List bytes, MeshBuilder out) sync* {
  final s = ByteScanner(bytes);
  // Indeks wierzchołka pliku → indeks w siatce (wierzchołki o tych samych współrzędnych
  // są łączone).
  final vertices = GrowableUint32();
  GrowableUint32? colors;
  final polygon = <int>[];
  final polygonColors = <int>[];
  var lines = 0;
  var commands = 0;

  /// Następny token wiersza z kontynuacją po `\`; komentarz `#` kończy wiersz.
  bool next() {
    while (s.nextTokenInLine()) {
      if (bytes[s.tokenStart] == 0x23) {
        while (!s.atEnd && bytes[s.pos] != 0x0A) {
          s.pos++;
        }
        return false;
      }
      if (s.tokenEnd - s.tokenStart == 1 && bytes[s.tokenStart] == 0x5C) {
        s.skipLine();
        continue;
      }
      return true;
    }
    return false;
  }

  while (!s.atEnd) {
    if (++lines % readerStep == 0) yield s.pos / bytes.length;
    if (!s.nextTokenInLine()) {
      s.skipLine();
      continue;
    }
    if (s.tokenIs('v')) {
      commands++;
      final x = next() ? s.tokenDouble() : double.nan;
      final y = next() ? s.tokenDouble() : double.nan;
      final z = next() ? s.tokenDouble() : double.nan;
      final extra = <double>[];
      while (extra.length < 4 && next()) {
        extra.add(s.tokenDouble());
      }
      vertices.add(out.addVertex(x, y, z));
      // `v x y z r g b` (kolor 0–1); `v x y z w` to waga, nie kolor.
      if (extra.length >= 3) {
        final c = colors ??= _filled(vertices.length - 1);
        c.add(
          rgbColor(
            extra[extra.length - 3],
            extra[extra.length - 2],
            extra.last,
          ),
        );
      } else {
        colors?.add(0);
      }
    } else if (s.tokenIs('f')) {
      commands++;
      polygon.clear();
      polygonColors.clear();
      var broken = false;
      while (next()) {
        final index = _vertexIndex(bytes, s.tokenStart, s.tokenEnd);
        final resolved = index == null
            ? -1
            : index < 0
            ? vertices.length + index
            : index - 1;
        if (resolved < 0 || resolved >= vertices.length) {
          broken = true;
          continue;
        }
        polygon.add(vertices[resolved]);
        polygonColors.add(colors == null ? 0 : colors[resolved]);
      }
      if (broken || polygon.length < 3) {
        out.skipped++;
      } else {
        final color = averageColor(polygonColors);
        triangulatePolygon(
          polygon,
          out.coordinate,
          (a, b, c) => out.addTriangle(a, b, c, color),
        );
      }
    } else if (s.tokenIs('vt') ||
        s.tokenIs('vn') ||
        s.tokenIs('vp') ||
        s.tokenIs('g') ||
        s.tokenIs('o') ||
        s.tokenIs('s') ||
        s.tokenIs('l') ||
        s.tokenIs('p') ||
        s.tokenIs('usemtl') ||
        s.tokenIs('mtllib')) {
      commands++;
    } else if (bytes[s.tokenStart] != 0x23 && commands == 0 && lines > 64) {
      // Przez pierwsze wiersze nic, co przypomina OBJ: to inny plik.
      throw const ModelReadException(ModelProblem.corrupted);
    }
    // Reszta wiersza (także po `\`) nie jest już potrzebna.
    while (next()) {}
    s.skipLine();
  }
  if (commands == 0) throw const ModelReadException(ModelProblem.corrupted);
}

GrowableUint32 _filled(int count) {
  final list = GrowableUint32();
  for (var i = 0; i < count; i++) {
    list.add(0);
  }
  return list;
}

/// Indeks wierzchołka z tokenu ściany (część przed pierwszym `/`).
int? _vertexIndex(Uint8List b, int start, int end) {
  var stop = start;
  while (stop < end && b[stop] != 0x2F) {
    stop++;
  }
  final value = parseAsciiInt(b, start, stop);
  return value == 0 ? null : value;
}
