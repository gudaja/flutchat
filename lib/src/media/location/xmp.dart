import 'dart:typed_data';

import 'package:flutchat/src/media/location/bytes.dart';
import 'package:flutchat/src/media/location/edits.dart';

const _rdf = 'http://www.w3.org/1999/02/22-rdf-syntax-ns#';
const _xmlNs = 'http://www.w3.org/XML/1998/namespace';
const _photoshop = 'http://ns.adobe.com/photoshop/1.0/';
const _iptcCore = 'http://iptc.org/std/Iptc4xmpCore/1.0/xmlns/';
const _iptcExt = 'http://iptc.org/std/Iptc4xmpExt/2008-02-29/';
const _dynamicMedia = 'http://ns.adobe.com/xmp/1.0/DynamicMedia/';
const _xmpNote = 'http://ns.adobe.com/xmp/note/';

/// Czy właściwość XMP opisuje miejsce: każda `GPS…` (EXIF, drony, aparaty), szerokość
/// i długość geograficzna w dowolnej przestrzeni nazw, miasto, region i kraj Photoshopa
/// i IPTC, miejsce wykonania i pokazane (IPTC Extension) i miejsce ujęcia (Dynamic Media).
bool isXmpLocationProperty(String namespace, String local) {
  if (namespace == _rdf || namespace == _xmlNs || namespace.isEmpty) {
    return false;
  }
  if (local.startsWith('GPS') || local.startsWith('Gps')) return true;
  if (local == 'Latitude' || local == 'Longitude') return true;
  return switch (namespace) {
    _photoshop => local == 'City' || local == 'State' || local == 'Country',
    _iptcCore => local == 'Location' || local == 'CountryCode',
    _iptcExt => local == 'LocationCreated' || local == 'LocationShown',
    _dynamicMedia => local == 'shotLocation',
    _ => false,
  };
}

/// Wynik przejrzenia pakietu XMP.
final class XmpScan {
  XmpScan(this.blanks, this.extendedGuid, [this.empties = const []]);

  /// Zakresy `[start, end)` do zastąpienia spacjami: całe elementy właściwości położenia
  /// albo atrybuty `prefiks:Nazwa="…"`. Białe znaki w tych miejscach są poprawnym XML,
  /// a długość pakietu się nie zmienia.
  final List<(int, int)> blanks;

  /// Właściwości położenia bez żadnej wartości (np. pusta lista `LocationCreated`, którą
  /// zapisuje GIMP): położenia w nich nie ma, więc zostają bez zmian.
  final List<(int, int)> empties;

  /// Miejsce wartości `xmpNote:HasExtendedXMP` (32 znaki), jeśli jest.
  final (int, int)? extendedGuid;
}

/// Przegląda pakiet XMP (UTF-8). Rzuca [MalformedMedia], gdy XML jest uszkodzony.
///
/// Wystarczy prosty odczyt znaczników: wszystkie znaki ważne dla składni są w ASCII, a bajty
/// znaków wielobajtowych UTF-8 są zawsze ≥ 0x80, więc nie da się ich z nimi pomylić.
XmpScan scanXmp(Uint8List b, {LocationEdits? budget}) {
  final blanks = <(int, int)>[];
  final empties = <(int, int)>[];
  (int, int)? guid;
  final stack = <_Element>[];
  var targetDepth = -1;
  // Czy w bieżącej właściwości położenia jest jakakolwiek wartość (tekst albo atrybut).
  var targetData = false;
  final n = b.length;
  var i = 0;
  while (i < n) {
    budget?.step();
    if (b[i] != 0x3C) {
      if (targetDepth >= 0 && !_space(b[i])) targetData = true;
      i++;
      continue;
    }
    if (_at(b, i, '<?')) {
      i = _after(b, i + 2, '?>');
    } else if (_at(b, i, '<!--')) {
      i = _after(b, i + 4, '-->');
    } else if (_at(b, i, '<![CDATA[')) {
      if (targetDepth >= 0) targetData = true;
      i = _after(b, i + 9, ']]>');
    } else if (_at(b, i, '<!')) {
      i = _after(b, i + 2, '>');
    } else if (_at(b, i, '</')) {
      final close = _after(b, i + 2, '>');
      if (stack.isEmpty) {
        throw const MalformedMedia('XMP: nadmiarowe zamknięcie');
      }
      final element = stack.removeLast();
      final name = String.fromCharCodes(b, i + 2, close - 1).trim();
      if (name != element.name) {
        throw const MalformedMedia('XMP: zamknięcie innego elementu');
      }
      if (element.guidValue) {
        guid ??= _trimmed(b, element.contentStart, i);
      }
      if (targetDepth == stack.length) {
        (targetData ? blanks : empties).add((element.start, close));
        targetDepth = -1;
      }
      i = close;
    } else {
      final tag = _parseTag(b, i);
      final scopes = _scopes(stack.isEmpty ? null : stack.last.scopes, tag);
      final (elementNs, elementLocal) = _resolve(
        scopes,
        tag.name,
        element: true,
      );
      final inside = targetDepth >= 0;
      final target = !inside && isXmpLocationProperty(elementNs, elementLocal);
      if (!inside && !target) {
        for (final attribute in tag.attributes) {
          if (_isNamespaceDeclaration(attribute.name)) continue;
          final (ns, local) = _resolve(scopes, attribute.name, element: false);
          if (isXmpLocationProperty(ns, local)) {
            final empty = attribute.value.trim().isEmpty;
            (empty ? empties : blanks).add((attribute.start, attribute.end));
          } else if (ns == _xmpNote && local == 'HasExtendedXMP') {
            guid ??= (attribute.valueStart, attribute.valueEnd);
          }
        }
      } else if (_hasValue(scopes, tag)) {
        targetData = true;
      }
      if (target) targetData = _hasValue(scopes, tag);
      if (tag.selfClosing) {
        if (target) (targetData ? blanks : empties).add((i, tag.end));
      } else {
        if (stack.length >= 256) throw const MalformedMedia('XMP: za głęboko');
        stack.add(
          _Element(
            tag.name,
            i,
            tag.end,
            scopes,
            guidValue:
                !inside &&
                elementNs == _xmpNote &&
                elementLocal == 'HasExtendedXMP',
          ),
        );
        if (target) targetDepth = stack.length - 1;
      }
      i = tag.end;
    }
  }
  if (stack.isNotEmpty) throw const MalformedMedia('XMP: niezamknięty element');
  return XmpScan(blanks, guid, empties);
}

/// Czy znacznik ma atrybut z wartością (poza deklaracjami przestrzeni nazw i budową RDF).
bool _hasValue(Map<String, String> scopes, _Tag tag) {
  for (final attribute in tag.attributes) {
    if (_isNamespaceDeclaration(attribute.name)) continue;
    final (ns, local) = _resolve(scopes, attribute.name, element: false);
    if (ns == _rdf && local == 'parseType') continue;
    if (attribute.value.trim().isNotEmpty) return true;
  }
  return false;
}

/// Dodaje do [edits] zastąpienie położenia w pakiecie [xmp] leżącym w pliku w [where].
/// Zwraca wynik przejrzenia.
XmpScan removeXmpLocation(Uint8List xmp, Extents where, LocationEdits edits) {
  final scan = scanXmp(_packetBody(xmp), budget: edits);
  for (final (start, end) in scan.blanks) {
    where.fill(edits, start, end - start, LocationKind.xmp, fill: 0x20);
  }
  for (final (start, end) in scan.empties) {
    where.benign(edits, start, end - start);
  }
  return scan;
}

/// Pakiet bez końcowych zer (niektóre programy dopełniają nimi segment).
Uint8List _packetBody(Uint8List xmp) {
  var end = xmp.length;
  while (end > 0 && xmp[end - 1] == 0) {
    end--;
  }
  return Uint8List.sublistView(xmp, 0, end);
}

/// Kopia [xmp] z naniesionymi zmianami z [scan] (do sumy rozszerzonego XMP).
Uint8List blankedXmp(Uint8List xmp, XmpScan scan) {
  final out = Uint8List.fromList(xmp);
  for (final (start, end) in scan.blanks) {
    out.fillRange(start, end, 0x20);
  }
  return out;
}

final class _Element {
  _Element(
    this.name,
    this.start,
    this.contentStart,
    this.scopes, {
    required this.guidValue,
  });

  final String name;
  final int start;
  final int contentStart;
  final Map<String, String> scopes;
  final bool guidValue;
}

final class _Attribute {
  _Attribute(this.name, this.value, this.start, this.valueStart, this.valueEnd);

  final String name;
  final String value;
  final int start;
  final int valueStart;
  final int valueEnd;

  /// Za cudzysłowem zamykającym.
  int get end => valueEnd + 1;
}

final class _Tag {
  _Tag(this.name, this.attributes, this.end, {required this.selfClosing});

  final String name;
  final List<_Attribute> attributes;

  /// Za `>`.
  final int end;
  final bool selfClosing;
}

bool _at(Uint8List b, int i, String text) {
  if (i + text.length > b.length) return false;
  for (var k = 0; k < text.length; k++) {
    if (b[i + k] != text.codeUnitAt(k)) return false;
  }
  return true;
}

/// Pozycja za najbliższym [end] od [from].
int _after(Uint8List b, int from, String end) {
  final at = indexOfBytes(b, end.codeUnits, from);
  if (at < 0) throw const MalformedMedia('XMP: niezakończony znacznik');
  return at + end.length;
}

bool _space(int c) => c == 0x20 || c == 0x09 || c == 0x0A || c == 0x0D;

(int, int) _trimmed(Uint8List b, int start, int end) {
  var s = start;
  var e = end;
  while (s < e && _space(b[s])) {
    s++;
  }
  while (e > s && _space(b[e - 1])) {
    e--;
  }
  return (s, e);
}

_Tag _parseTag(Uint8List b, int start) {
  final n = b.length;
  var i = start + 1;
  int nameEnd() {
    while (i < n &&
        !_space(b[i]) &&
        b[i] != 0x2F &&
        b[i] != 0x3E &&
        b[i] != 0x3D) {
      if (b[i] == 0x3C || b[i] == 0x22 || b[i] == 0x27) {
        throw const MalformedMedia('XMP: zła nazwa');
      }
      i++;
    }
    return i;
  }

  final nameStart = i;
  final name = String.fromCharCodes(b, nameStart, nameEnd());
  if (name.isEmpty) throw const MalformedMedia('XMP: pusta nazwa');
  final attributes = <_Attribute>[];
  while (true) {
    while (i < n && _space(b[i])) {
      i++;
    }
    if (i >= n) throw const MalformedMedia('XMP: niezakończony znacznik');
    if (b[i] == 0x3E) {
      return _Tag(name, attributes, i + 1, selfClosing: false);
    }
    if (b[i] == 0x2F) {
      if (i + 1 < n && b[i + 1] == 0x3E) {
        return _Tag(name, attributes, i + 2, selfClosing: true);
      }
      throw const MalformedMedia('XMP: zły koniec znacznika');
    }
    final attrStart = i;
    final attrName = String.fromCharCodes(b, attrStart, nameEnd());
    if (attrName.isEmpty) throw const MalformedMedia('XMP: zły atrybut');
    while (i < n && _space(b[i])) {
      i++;
    }
    if (i >= n || b[i] != 0x3D) throw const MalformedMedia('XMP: brak =');
    i++;
    while (i < n && _space(b[i])) {
      i++;
    }
    if (i >= n || (b[i] != 0x22 && b[i] != 0x27)) {
      throw const MalformedMedia('XMP: brak cudzysłowu');
    }
    final quote = b[i];
    final valueStart = i + 1;
    var valueEnd = valueStart;
    while (valueEnd < n && b[valueEnd] != quote) {
      valueEnd++;
    }
    if (valueEnd >= n) throw const MalformedMedia('XMP: niezamknięty atrybut');
    attributes.add(
      _Attribute(
        attrName,
        String.fromCharCodes(b, valueStart, valueEnd),
        attrStart,
        valueStart,
        valueEnd,
      ),
    );
    i = valueEnd + 1;
  }
}

bool _isNamespaceDeclaration(String name) =>
    name == 'xmlns' || name.startsWith('xmlns:');

Map<String, String> _scopes(Map<String, String>? parent, _Tag tag) {
  Map<String, String>? own;
  for (final attribute in tag.attributes) {
    if (!_isNamespaceDeclaration(attribute.name)) continue;
    own ??= {...?parent};
    final prefix = attribute.name == 'xmlns' ? '' : attribute.name.substring(6);
    own[prefix] = attribute.value;
  }
  if (own == null) return parent ?? const {};
  return own;
}

(String, String) _resolve(
  Map<String, String> scopes,
  String name, {
  required bool element,
}) {
  final colon = name.indexOf(':');
  if (colon < 0) {
    // Atrybut bez przedrostka nie ma przestrzeni nazw.
    return (element ? scopes[''] ?? '' : '', name);
  }
  final prefix = name.substring(0, colon);
  if (prefix == 'xml') return (_xmlNs, name.substring(colon + 1));
  return (scopes[prefix] ?? '', name.substring(colon + 1));
}
