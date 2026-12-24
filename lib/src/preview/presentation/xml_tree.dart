import 'package:flutchat/src/preview/table/xml_scan.dart';
import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;

/// Najwięcej elementów jednej części czytanej jako drzewo (slajd, układ, wykres).
const maxXmlTreeNodes = 400000;

/// Najwięcej atrybutów jednej części (element może mieć ich setki, a każdy to osobny
/// napis w pamięci).
const maxXmlTreeAttributes = 1 << 20;

/// Najwięcej znaków tekstu jednej części.
const maxXmlTreeChars = 16 << 20;

/// Najwięcej elementów i atrybutów wszystkich części jednego pliku razem. Ta sama duża
/// część wskazana tysiące razy (slajd, wykres) byłaby inaczej czytana od nowa przez
/// minutę.
const maxXmlTreeTotal = kIsWeb ? 4000000 : 12000000;

/// Najgłębsze zagnieżdżenie elementów w drzewie; głębsze są pomijane (grupa w grupie
/// tysiące razy).
const maxXmlTreeDepth = 256;

/// Część ma więcej elementów niż [maxXmlTreeNodes] (albo atrybutów, znaków tekstu niż
/// [maxXmlTreeAttributes], [maxXmlTreeChars]).
final class XmlTreeLimit implements Exception {
  const XmlTreeLimit();
}

/// Wszystkie części pliku razem mają więcej elementów i atrybutów niż
/// [maxXmlTreeTotal]: odczyt kończy się na tym, co już jest.
final class XmlTreeBudget implements Exception {
  const XmlTreeBudget();
}

/// Element XML w pamięci: nazwa lokalna, przedrostek, atrybuty i dzieci (elementy
/// [XNode] albo tekst [String]). Slajdy i ich części są małe, a dziedziczenie z układu
/// i wzorca łatwiej czytać z drzewa niż ze strumienia. Drzewo składa [XmlScanner], więc
/// encje z DOCTYPE nie są rozwijane, a nic z sieci nie jest pobierane.
final class XNode {
  XNode(this.local, this.prefix);

  final String local;
  final String prefix;

  /// Atrybuty po kolei: pełna nazwa, wartość, …
  List<String> _attrs = const [];
  final List<Object> children = [];

  /// Atrybut [name] bez przedrostka (np. `id`, `type`).
  String? attr(String name) {
    final a = _attrs;
    for (var i = 0; i < a.length; i += 2) {
      if (a[i] == name) return a[i + 1];
    }
    return null;
  }

  /// Atrybut o nazwie lokalnej [name] z dowolnym przedrostkiem innym niż `xmlns`
  /// (np. `r:id`, `xlink:href`, `presentation:class`).
  String? attrNs(String name) {
    final a = _attrs;
    for (var i = 0; i < a.length; i += 2) {
      final q = a[i];
      final colon = q.indexOf(':');
      if (colon <= 0 || q.startsWith('xmlns')) continue;
      if (q.length - colon - 1 == name.length && q.endsWith(name)) {
        return a[i + 1];
      }
    }
    return null;
  }

  /// Atrybut [name] z przedrostkiem albo bez (najpierw z przedrostkiem).
  String? attrAny(String name) => attrNs(name) ?? attr(name);

  int? intAttr(String name) {
    final v = attr(name);
    return v == null ? null : int.tryParse(v.trim());
  }

  /// Pierwsze dziecko o nazwie lokalnej [name].
  XNode? child(String name) {
    for (final c in children) {
      if (c is XNode && c.local == name) return c;
    }
    return null;
  }

  /// Dzieci-elementy (o nazwie [name], gdy podana).
  Iterable<XNode> elements([String? name]) sync* {
    for (final c in children) {
      if (c is XNode && (name == null || c.local == name)) yield c;
    }
  }

  /// Element na ścieżce nazw lokalnych od tego elementu.
  XNode? path(List<String> names) {
    XNode? node = this;
    for (final n in names) {
      node = node?.child(n);
      if (node == null) return null;
    }
    return node;
  }

  /// Pierwszy potomek o nazwie [name] (w głąb, po kolei), bez rekurencji.
  XNode? find(String name) {
    final stack = <XNode>[this];
    while (stack.isNotEmpty) {
      final node = stack.removeLast();
      for (var i = node.children.length - 1; i >= 0; i--) {
        final c = node.children[i];
        if (c is XNode) stack.add(c);
      }
      if (!identical(node, this) && node.local == name) return node;
    }
    return null;
  }

  /// Wszyscy potomkowie o nazwie [name] w kolejności dokumentu.
  Iterable<XNode> findAll(String name) sync* {
    final stack = <XNode>[this];
    while (stack.isNotEmpty) {
      final node = stack.removeLast();
      if (!identical(node, this) && node.local == name) yield node;
      for (var i = node.children.length - 1; i >= 0; i--) {
        final c = node.children[i];
        if (c is XNode) stack.add(c);
      }
    }
  }

  /// Tekst wszystkich potomków o nazwie [textName] (np. `t`), sklejony.
  String textOf(String textName) {
    final out = StringBuffer();
    for (final t in findAll(textName)) {
      out.write(t.ownText);
    }
    return out.toString();
  }

  /// Tekst bezpośrednio w tym elemencie.
  String get ownText {
    if (children.length == 1 && children.first is String) {
      return children.first as String;
    }
    final out = StringBuffer();
    for (final c in children) {
      if (c is String) out.write(c);
    }
    return out.toString();
  }
}

/// Składa drzewa z [XmlScanner]: nazwy są wspólne (te same napisy). Liczba elementów,
/// atrybutów i znaków jednej części jest ograniczona ([maxNodes], [XmlTreeLimit]),
/// a elementów i atrybutów wszystkich drzew tego składacza razem [maxTotal]
/// ([XmlTreeBudget]).
final class XTreeBuilder {
  XTreeBuilder({this.maxNodes = maxXmlTreeNodes, int? maxTotal})
    : maxTotal = maxTotal ?? totalLimit;

  /// Limit wszystkich części razem; testy podają mniejszy.
  @visibleForTesting
  static int totalLimit = maxXmlTreeTotal;

  final int maxNodes;
  final int maxTotal;
  int _nodes = 0;
  int _attributes = 0;
  int _chars = 0;
  int _total = 0;
  final Map<String, String> _names = {};

  String _intern(String s) => _names.putIfAbsent(s, () => s);

  /// Zaczyna nowe drzewo z osobnym licznikiem elementów (licznik wszystkich części
  /// zostaje).
  void resetCount() {
    _nodes = 0;
    _attributes = 0;
    _chars = 0;
  }

  /// Drzewo całej części czytanej przez [s]; null, gdy nie ma w niej elementu.
  XNode? parse(XmlScanner s) {
    while (true) {
      final token = s.next();
      if (token == XmlToken.eof) return null;
      if (token == XmlToken.start) return subtree(s);
    }
  }

  /// Element, na którego znaczniku otwierającym stoi [s], z całą zawartością. Po
  /// powrocie [s] stoi na jego znaczniku zamykającym. Rzuca [XmlTreeLimit] po
  /// przekroczeniu limitu elementów.
  XNode subtree(XmlScanner s) {
    final root = _node(s);
    final stack = <XNode>[root];
    // Tekst elementu od ostatniego dziecka: kawałki (przedzielone komentarzami, CDATA)
    // są zbierane w buforze, nie sklejane po kolei (to byłoby kwadratowe).
    final pending = StringBuffer();
    void flush() {
      if (pending.isEmpty) return;
      stack.last.children.add(pending.toString());
      pending.clear();
    }

    while (stack.isNotEmpty) {
      switch (s.next()) {
        case XmlToken.start:
          if (stack.length >= maxXmlTreeDepth) {
            s.skipElement();
            continue;
          }
          final node = _node(s);
          flush();
          stack.last.children.add(node);
          stack.add(node);
        case XmlToken.end:
          flush();
          stack.removeLast();
        case XmlToken.text:
          final text = s.text();
          if (text.isEmpty) continue;
          // Odstępy z wcięć między elementami (ze znakiem nowego wiersza) nie są treścią.
          if (!s.textIsCdata && _blankWithBreak(text)) continue;
          _chars += text.length;
          if (_chars > maxXmlTreeChars) throw const XmlTreeLimit();
          pending.write(text);
        case XmlToken.eof:
          flush();
          return root;
      }
    }
    return root;
  }

  XNode _node(XmlScanner s) {
    if (++_nodes > maxNodes) throw const XmlTreeLimit();
    _attributes += s.attrCount;
    if (_attributes > maxXmlTreeAttributes) throw const XmlTreeLimit();
    _total += 1 + s.attrCount;
    if (_total > maxTotal) throw const XmlTreeBudget();
    final name = s.decode(s.nameStart, s.nameEnd);
    final colon = name.indexOf(':');
    final node = colon < 0
        ? XNode(_intern(name), '')
        : XNode(
            _intern(name.substring(colon + 1)),
            _intern(name.substring(0, colon)),
          );
    if (s.attrCount > 0) {
      final attrs = List<String>.filled(s.attrCount * 2, '');
      for (var k = 0; k < s.attrCount; k++) {
        attrs[k * 2] = _intern(s.attributeNameAt(k));
        attrs[k * 2 + 1] = s.attributeValueAt(k);
      }
      node._attrs = attrs;
    }
    return node;
  }

  static bool _blankWithBreak(String text) {
    var newline = false;
    for (var i = 0; i < text.length; i++) {
      final c = text.codeUnitAt(i);
      if (c == 0x0A || c == 0x0D) {
        newline = true;
      } else if (c != 0x20 && c != 0x09) {
        return false;
      }
    }
    return newline;
  }
}
