import 'package:flutchat/src/preview/table/xml_scan.dart';

/// Najwięcej elementów jednej części czytanej jako drzewo (slajd, układ, wykres).
const maxXmlTreeNodes = 400000;

/// Najgłębsze zagnieżdżenie elementów w drzewie; głębsze są pomijane (grupa w grupie
/// tysiące razy).
const maxXmlTreeDepth = 256;

/// Część ma więcej elementów niż [maxXmlTreeNodes].
final class XmlTreeLimit implements Exception {
  const XmlTreeLimit();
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

/// Składa drzewa z [XmlScanner]: nazwy są wspólne (te same napisy), a liczba elementów
/// ograniczona [maxNodes] łącznie dla wszystkich drzew tego składacza.
final class XTreeBuilder {
  XTreeBuilder({this.maxNodes = maxXmlTreeNodes});

  final int maxNodes;
  int _nodes = 0;
  final Map<String, String> _names = {};

  String _intern(String s) => _names.putIfAbsent(s, () => s);

  /// Zaczyna nowe drzewo z osobnym licznikiem elementów.
  void resetCount() => _nodes = 0;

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
    while (stack.isNotEmpty) {
      switch (s.next()) {
        case XmlToken.start:
          if (stack.length >= maxXmlTreeDepth) {
            s.skipElement();
            continue;
          }
          final node = _node(s);
          stack.last.children.add(node);
          stack.add(node);
        case XmlToken.end:
          stack.removeLast();
        case XmlToken.text:
          final text = s.text();
          if (text.isEmpty) continue;
          // Odstępy z wcięć między elementami (ze znakiem nowego wiersza) nie są treścią.
          if (!s.textIsCdata && _blankWithBreak(text)) continue;
          final children = stack.last.children;
          if (children.isNotEmpty && children.last is String) {
            children[children.length - 1] = (children.last as String) + text;
          } else {
            children.add(text);
          }
        case XmlToken.eof:
          return root;
      }
    }
    return root;
  }

  XNode _node(XmlScanner s) {
    if (++_nodes > maxNodes) throw const XmlTreeLimit();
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
