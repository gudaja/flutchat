import 'dart:convert';
import 'dart:typed_data';

import 'package:flutchat/src/preview/document/document_builder.dart';
import 'package:flutchat/src/preview/document/document_model.dart';
import 'package:flutchat/src/preview/document/document_zip.dart';

/// Co ile elementów XML czytnik oddaje wątek (web czyta w kawałkach).
const xhtmlTokensPerStep = 4000;

/// Najgłębsze zagnieżdżenie elementów śledzone osobno; głębsze są przezroczyste (ich
/// treść trafia do modelu ze stylem najgłębszego śledzonego).
const _maxDepth = 10000;

/// Ile otwartych elementów w górę szukać dla znacznika zamykającego, który nie pasuje do
/// ostatniego otwartego (błędny HTML).
const _endSearch = 32;

const _utf8 = Utf8Decoder(allowMalformed: true);

/// Zamiana dokumentu XHTML (rozdział epub, a w przyszłości np. notatki prezentacji) na
/// bloki [DocBuilder]: nagłówki, akapity, listy, tabele, obrazy, linki i kotwice.
///
/// Czyta strumieniowo, bez drzewa i bez rekurencji po głębokości XML: otwarte elementy
/// leżą na jawnym stosie. CSS, skryptów ani niczego z sieci nie wczytuje; obraz z sieci
/// to tylko adres.
final class XhtmlReader {
  XhtmlReader(this.builder, {this.zip});

  final DocBuilder builder;

  /// Archiwum z obrazami i celami linków; bez niego obrazy z plików są pomijane, a linki
  /// względne nie powstają.
  final DocZip? zip;

  /// Ostatni dokument zaczynał się od tekstu zamiast znacznika (zaszyfrowany albo to
  /// nie XML): nic z niego nie trafiło do modelu.
  bool notMarkup = false;

  /// Ostatni dokument miał treść (choć jeden znacznik).
  bool sawMarkup = false;

  /// Wyróżnienia i ukrycie z klas CSS arkuszy z archiwum ([addStylesheet]).
  final Map<String, CssStyle> _classes = {};
  final Map<String, CssStyle> _classSets = {};

  /// Dopisuje reguły klas z arkusza [css] z archiwum (np. `.span2 { font-weight: bold }`).
  /// Tylko wyróżnienia tekstu i `display: none`; kolory, czcionki i układ są pomijane, a
  /// `@import` i adresy w arkuszu nie są wczytywane.
  void addStylesheet(String css) {
    parseCssClasses(css, _classes);
    _classSets.clear();
  }

  CssStyle _cssOf(XmlScanner s) {
    var result = CssStyle.none;
    if (_classes.isNotEmpty) {
      final names = _attr(s, _classAttrName);
      if (names != null && names.isNotEmpty) {
        result = _classSets.putIfAbsent(names, () {
          var combined = CssStyle.none;
          for (final name in names.trim().split(_spaces)) {
            final rule = _classes[name];
            if (rule != null) combined = combined.merge(rule);
          }
          return combined;
        });
      }
    }
    final inline = _attr(s, _styleName);
    if (inline != null && inline.isNotEmpty) {
      result = result.merge(parseCssDeclarations(inline));
    }
    return result;
  }

  String _path = '';
  final List<_Frame> _stack = [];
  int _overflow = 0;
  bool _ignoreEnd = false;
  bool _lineStart = true;
  bool _pendingSpace = false;
  int _spaceStyle = 0;
  String? _spaceLink;
  bool _preStart = false;

  _Frame get _top => _stack.last;

  /// Kroki odczytu dokumentu [path] (ścieżka w archiwum, od niej liczone są cele linków
  /// i obrazów i nazwy kotwic `ścieżka#id`): null co [xhtmlTokensPerStep] elementów.
  /// Rzuca [DocLimitReached] (limit modelu) i [ZipLimitExceeded] (limit rozpakowania).
  Iterable<DocDocument?> read(XmlScanner scanner, String path) sync* {
    _path = normalizeZipPath(path);
    _stack
      ..clear()
      ..add(_Frame.root());
    _overflow = 0;
    _ignoreEnd = false;
    _lineStart = true;
    _pendingSpace = false;
    _preStart = false;
    notMarkup = false;
    sawMarkup = false;
    var count = 0;
    while (true) {
      final token = scanner.next();
      switch (token) {
        case XmlToken.eof:
          _closeAll();
          return;
        case XmlToken.start:
          sawMarkup = true;
          _start(scanner);
        case XmlToken.end:
          _end(scanner);
        case XmlToken.text:
          if (!sawMarkup) {
            if (_isBlank(htmlTokenText(scanner))) break;
            // Tekst przed pierwszym znacznikiem: zaszyfrowana treść albo nie XHTML.
            notMarkup = true;
            _closeAll();
            return;
          }
          _text(scanner);
      }
      if (++count >= xhtmlTokensPerStep) {
        count = 0;
        yield null;
      }
    }
  }

  void _closeAll() {
    while (_stack.isNotEmpty) {
      _close(_stack.removeLast());
    }
    _overflow = 0;
    builder.endParagraph();
  }

  // Znaczniki otwierające.

  void _start(XmlScanner s) {
    final name = xmlLocalName(s);
    final parent = _top;
    final isVoid = _voidElements.contains(name);
    if (parent.mode != _Mode.normal) {
      if (parent.mode == _Mode.svg && name == 'image') {
        _image(_attr(s, _hrefName), _attr(s, _altName) ?? '');
      }
      if (!isVoid) _push(_Frame.child(name, parent));
      _skipSelfClosingEnd(s, isVoid);
      return;
    }
    if (isVoid) {
      _void(s, name);
      _skipSelfClosingEnd(s, true);
      return;
    }
    final f = _Frame.child(name, parent);
    final css = _cssOf(s);
    if (_hidden(s) || css.hidden || _skipped.contains(name)) {
      f.mode = _Mode.skip;
      _push(f);
      return;
    }
    f.style |= css.style;
    final dir = _attr(s, _dirName);
    if (dir == 'rtl') {
      f.rtl = true;
    } else if (dir == 'ltr') {
      f.rtl = false;
    }
    final kind = _blockKinds[name];
    if (kind != null) {
      builder.endParagraph();
      _pendingSpace = false;
      _anchors(s);
      _startBlock(s, f, name, kind);
      _push(f);
      return;
    }
    _anchors(s);
    switch (name) {
      case 'b' || 'strong':
        f.style |= DocStyle.bold;
      case 'i' || 'em' || 'cite' || 'var' || 'dfn':
        f.style |= DocStyle.italic;
      case 'u' || 'ins':
        f.style |= DocStyle.underline;
      case 's' || 'strike' || 'del':
        f.style |= DocStyle.strike;
      case 'sup':
        f.style |= DocStyle.superscript;
      case 'sub':
        f.style |= DocStyle.subscript;
      case 'code' || 'kbd' || 'samp' || 'tt':
        f.style |= DocStyle.code;
      case 'a':
        final href = _attr(s, _hrefName);
        if (href != null) {
          f.link = resolveLink(href);
          final type = _attr(s, _typeName, prefix: _epubName) ?? '';
          final role = _attr(s, _roleName) ?? '';
          if (type.contains('noteref') || role == 'doc-noteref') {
            f.style |= DocStyle.noteRef;
          }
        }
      case 'q':
        _emit('“', f.style, f.link);
        f.end = _End.quote;
      case 'svg':
        f.mode = _Mode.svg;
      case 'math':
        builder.notices.add(DocNotice.equations);
        final alt = _attr(s, _alttextName);
        if (alt != null && alt.trim().isNotEmpty) {
          _emit(alt.trim(), f.style, f.link);
          f.mode = _Mode.skip;
        } else if (_attr(s, _displayName) == 'block') {
          builder.endParagraph();
          _pendingSpace = false;
          f.end = _End.block;
        }
    }
    _push(f);
  }

  /// Element bez treści (`br`, `img`, `hr`…).
  void _void(XmlScanner s, String name) {
    _anchors(s);
    switch (name) {
      case 'br':
        if (builder.inParagraph) {
          final f = _top;
          builder.text('\n', style: f.style, link: f.link);
          _lineStart = true;
          _pendingSpace = false;
        }
      case 'img':
        _image(_attr(s, _srcName), _attr(s, _altName) ?? '');
      case 'image':
        _image(_attr(s, _hrefName), _attr(s, _altName) ?? '');
      case 'hr':
        builder.endParagraph();
        _pendingSpace = false;
        builder.pageBreak();
    }
  }

  void _startBlock(XmlScanner s, _Frame f, String name, _Block kind) {
    f.end = _End.block;
    final align = _attr(s, _alignName);
    if (align != null) f.align = _align(align, f.rtl);
    switch (kind) {
      case _Block.plain:
        break;
      case _Block.heading:
        f.heading = name.codeUnitAt(1) - 0x30;
      case _Block.indent:
        f.indent++;
      case _Block.center:
        f.align = DocAlign.center;
      case _Block.pre:
        f.pre = true;
        _preStart = true;
      case _Block.list:
        final ordered = name == 'ol';
        final start = int.tryParse(_attr(s, _startName)?.trim() ?? '');
        final reversed = ordered && start != null && _has(s, _reversedName);
        f
          ..list = _List(
            ordered: ordered,
            format: ordered
                ? _listFormat(_attr(s, _typeName))
                : DocNumberFormat.bullet,
            next: start ?? 1,
            step: reversed ? -1 : 1,
          )
          ..listDepth += 1
          ..item = null;
      case _Block.item:
        final list = f.list;
        final value = int.tryParse(_attr(s, _valueName)?.trim() ?? '');
        final String label;
        if (list == null || !list.ordered) {
          label = '•';
        } else {
          if (value != null) list.next = value;
          label = '${formatListNumber(list.next, list.format)}.';
          list.next += list.step;
        }
        f.item = _Item(f.listDepth > 0 ? f.listDepth - 1 : 0, label);
      case _Block.table:
        f
          ..table = _Table(rtl: f.rtl)
          ..end = _End.table;
      case _Block.section:
        final table = f.table;
        if (table != null && name == 'thead') {
          table.head++;
          f.end = _End.head;
        }
      case _Block.row:
        final table = f.table;
        if (table != null) {
          _startTable(table);
          if (table.rowOpen) builder.endRow();
          table.rowOpen = false;
          f.end = _End.row;
        }
      case _Block.cell:
        final table = f.table;
        if (table != null) {
          _startTable(table);
          if (!table.rowOpen) {
            builder.startRow(
              header: table.head > 0 || (table.rows == 0 && name == 'th'),
            );
            table
              ..rowOpen = true
              ..rows += 1;
          }
          builder.startCell(
            colSpan: _span(s, _colspanName),
            rowSpan: _span(s, _rowspanName),
          );
          f
            ..end = _End.cell
            ..heading = 0
            ..indent = 0
            ..item = null
            ..listDepth = 0
            ..list = null;
        }
    }
  }

  void _startTable(_Table table) {
    if (table.started) return;
    table.started = true;
    builder.startTable(rtl: table.rtl);
  }

  int _span(XmlScanner s, Uint8List name) {
    final v = int.tryParse(_attr(s, name)?.trim() ?? '') ?? 1;
    return v < 1 ? 1 : (v > 1000 ? 1000 : v);
  }

  void _push(_Frame f) {
    if (_stack.length >= _maxDepth) {
      // Zbyt głęboko: element przezroczysty, ale jego koniec musi się sparować.
      _overflow++;
      return;
    }
    _stack.add(f);
  }

  void _skipSelfClosingEnd(XmlScanner s, bool isVoid) {
    if (isVoid && s.selfClosing) _ignoreEnd = true;
  }

  // Znaczniki zamykające.

  void _end(XmlScanner s) {
    if (_ignoreEnd) {
      _ignoreEnd = false;
      return;
    }
    if (_overflow > 0) {
      _overflow--;
      return;
    }
    // Korzeń zostaje do końca dokumentu.
    if (_stack.length <= 1) return;
    final name = xmlLocalName(s);
    final last = _stack.length - 1;
    var at = -1;
    for (var i = last; i >= 1 && i > last - _endSearch; i--) {
      if (_stack[i].name == name) {
        at = i;
        break;
      }
    }
    // Zamknięcie czegoś, czego nie otwarto: pomijane.
    if (at < 0) return;
    while (_stack.length > at) {
      _close(_stack.removeLast());
    }
  }

  void _close(_Frame f) {
    switch (f.end) {
      case _End.none:
        break;
      case _End.block:
        builder.endParagraph();
        _pendingSpace = false;
      case _End.quote:
        if (f.mode == _Mode.normal) _emit('”', f.style, f.link);
      case _End.head:
        f.table!.head--;
        builder.endParagraph();
      case _End.row:
        final table = f.table!;
        if (table.rowOpen) builder.endRow();
        table.rowOpen = false;
      case _End.cell:
        builder.endCell();
        _pendingSpace = false;
      case _End.table:
        if (f.table!.started) {
          builder.endTable();
        } else {
          builder.endParagraph();
        }
        _pendingSpace = false;
    }
  }

  // Tekst.

  void _text(XmlScanner s) {
    final f = _top;
    if (f.mode != _Mode.normal) return;
    var t = htmlTokenText(s);
    if (t.contains('﻿')) t = t.replaceAll('﻿', '');
    if (f.pre) {
      if (t.contains('\r')) {
        t = t.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
      }
      if (_preStart) {
        _preStart = false;
        if (t.startsWith('\n')) t = t.substring(1);
      }
      if (t.isEmpty) return;
      _paragraph();
      builder.text(t, style: f.style, link: f.link);
      _lineStart = false;
      return;
    }
    _emit(t, f.style, f.link);
  }

  /// Tekst ze zwiniętymi odstępami jak w HTML.
  void _emit(String raw, int style, String? link) {
    if (raw.isEmpty) return;
    final t = raw.replaceAll(_spaces, ' ');
    final leading = t.startsWith(' ');
    final trailing = t.length > 1 && t.endsWith(' ');
    final core = t.substring(
      leading ? 1 : 0,
      trailing ? t.length - 1 : t.length,
    );
    final atStart = !builder.inParagraph || _lineStart;
    if (core.isEmpty) {
      if (leading && !atStart && !_pendingSpace) _space(style, link);
      return;
    }
    _paragraph();
    if (!atStart) {
      // Odstęp ze stylem tekstu, w którym stał (spacja po linku nie jest linkiem).
      if (_pendingSpace) {
        builder.text(' ', style: _spaceStyle, link: _spaceLink);
      } else if (leading) {
        builder.text(' ', style: style, link: link);
      }
    }
    builder.text(core, style: style, link: link);
    _lineStart = false;
    _pendingSpace = false;
    if (trailing) _space(style, link);
  }

  void _space(int style, String? link) {
    _pendingSpace = true;
    _spaceStyle = style;
    _spaceLink = link;
  }

  /// Otwiera akapit z formatem najbliższych elementów, gdy żaden nie jest otwarty.
  void _paragraph() {
    if (builder.inParagraph) return;
    final f = _top;
    final item = f.item;
    builder.startParagraph(
      heading: f.heading,
      listLevel: item?.level ?? -1,
      listLabel: item?.label,
      rtl: f.rtl,
      align: f.align,
      indent: f.indent,
      preformatted: f.pre,
    );
    // Dalsze akapity tego samego elementu listy: wcięte, bez znacznika.
    item?.label = '';
    _lineStart = true;
    _pendingSpace = false;
  }

  // Kotwice, linki, obrazy.

  void _anchors(XmlScanner s) {
    final id = _attr(s, _idName);
    if (id != null && id.isNotEmpty) builder.anchor('$_path#$id');
    final name = _attr(s, _nameName);
    if (name != null && name.isNotEmpty) builder.anchor('$_path#$name');
  }

  /// Cel linku: `#ścieżka#id` w archiwum, adres http(s) albo mailto bez zmian; null dla
  /// innych protokołów (javascript:, file:, data:…) i plików spoza archiwum.
  String? resolveLink(String href) {
    final h = href.trim();
    if (h.isEmpty) return null;
    final scheme = _scheme.firstMatch(h);
    if (scheme != null) {
      final s = scheme.group(1)!.toLowerCase();
      return s == 'http' || s == 'https' || s == 'mailto' ? h : null;
    }
    final zip = this.zip;
    if (zip == null) return null;
    final target = zipHrefTarget(_path, h, zip);
    if (target == null || !zip.has(target.path)) return null;
    return target.fragment.isEmpty
        ? '#${target.path}'
        : '#${target.path}#${target.fragment}';
  }

  void _image(String? src, String alt) {
    final s = src?.trim() ?? '';
    if (s.isEmpty) return;
    final alternative = alt.trim();
    final scheme = _scheme.firstMatch(s)?.group(1)?.toLowerCase();
    if (scheme == 'http' || scheme == 'https') {
      // Nigdy nie pobieramy: tylko adres.
      builder.image(
        DocImage(url: s, alt: alternative, issue: DocImageIssue.external),
      );
      return;
    }
    if (!builder.acceptsImages) {
      builder.notices.add(DocNotice.imagesOmitted);
      return;
    }
    if (scheme == 'data') {
      final image = dataUriImage(s, alt: alternative);
      if (image != null) builder.image(image);
      return;
    }
    if (scheme != null || s.startsWith('//')) return;
    final zip = this.zip;
    if (zip == null) return;
    final target = zipHrefTarget(_path, s, zip);
    if (target == null) return;
    builder.image(zipImage(target.path, alt: alternative));
  }

  final Map<String, DocImage> _images = {};

  /// Obraz z części [path] archiwum, zapamiętany: każdą część [DocZip] da się przeczytać
  /// tylko raz, a ten sam obraz (ozdobnik, logo, okładka) wraca w wielu rozdziałach.
  DocImage zipImage(String path, {String alt = ''}) {
    final zip = this.zip;
    if (zip == null) return DocImage(alt: alt, issue: DocImageIssue.missing);
    final key = normalizeZipPath(path);
    final image = _images[key] ??= zip.image(key);
    if (image.alt == alt) return image;
    return DocImage(
      bytes: image.bytes,
      url: image.url,
      alt: alt,
      width: image.width,
      height: image.height,
      issue: image.issue,
      formatName: image.formatName,
    );
  }

  // Atrybuty.

  bool _hidden(XmlScanner s) {
    if (s.attributeIndex(_hiddenName) >= 0) return true;
    final style = _attr(s, _styleName);
    return style != null && _displayNone.hasMatch(style);
  }

  static bool _has(XmlScanner s, Uint8List name) => s.attributeIndex(name) >= 0;

  static String? _attr(XmlScanner s, Uint8List name, {Uint8List? prefix}) =>
      htmlAttribute(s, name, prefix: prefix);
}

/// Wartość atrybutu [name] z zamienionymi encjami HTML; null, gdy go nie ma.
String? htmlAttribute(XmlScanner s, Uint8List name, {Uint8List? prefix}) {
  final range = s.attributeRange(name, prefix: prefix);
  if (range == null) return null;
  return htmlText(s.bytes, range.$1, range.$2);
}

/// Tekst bieżącego elementu tekstowego z zamienionymi encjami HTML.
String htmlTokenText(XmlScanner s) => s.textIsCdata
    ? _utf8.convert(s.bytes, s.textStart, s.textEnd)
    : htmlText(s.bytes, s.textStart, s.textEnd);

/// Nazwa lokalna bieżącego znacznika małymi literami.
String xmlLocalName(XmlScanner s) {
  final b = s.bytes;
  var upper = false;
  for (var i = s.localStart; i < s.nameEnd; i++) {
    final c = b[i];
    if (c >= 0x41 && c <= 0x5A) {
      upper = true;
      break;
    }
  }
  final name = String.fromCharCodes(b, s.localStart, s.nameEnd);
  return upper ? name.toLowerCase() : name;
}

/// Tekst z bajtów UTF-8 [start, end) z zamienionymi encjami: wbudowanymi, numerycznymi
/// i najczęstszymi nazwanymi z HTML (`&nbsp;`, `&mdash;`, `&eacute;`…). Nieznane zostają
/// dosłownie.
String htmlText(Uint8List b, int start, int end) {
  var amp = -1;
  for (var i = start; i < end; i++) {
    if (b[i] == 0x26) {
      amp = i;
      break;
    }
  }
  if (amp < 0) return _utf8.convert(b, start, end);
  final out = StringBuffer();
  var from = start;
  var i = amp;
  while (i < end) {
    if (b[i] != 0x26) {
      i++;
      continue;
    }
    var semi = i + 1;
    while (semi < end && semi - i <= 32 && b[semi] != 0x3B) {
      semi++;
    }
    final replaced = semi < end && b[semi] == 0x3B
        ? _entity(b, i + 1, semi)
        : null;
    if (replaced == null) {
      i++;
      continue;
    }
    if (from < i) out.write(_utf8.convert(b, from, i));
    out.write(replaced);
    i = semi + 1;
    from = i;
  }
  if (from < end) out.write(_utf8.convert(b, from, end));
  return out.toString();
}

String? _entity(Uint8List b, int start, int end) {
  final n = end - start;
  if (n < 2) return null;
  if (b[start] == 0x23) {
    var code = 0;
    final hex = b[start + 1] == 0x78 || b[start + 1] == 0x58;
    if (hex && n < 3) return null;
    for (var i = start + (hex ? 2 : 1); i < end; i++) {
      final d = b[i];
      final int v;
      if (d >= 0x30 && d <= 0x39) {
        v = d - 0x30;
      } else if (hex && d >= 0x61 && d <= 0x66) {
        v = d - 0x57;
      } else if (hex && d >= 0x41 && d <= 0x46) {
        v = d - 0x37;
      } else {
        return null;
      }
      code = code * (hex ? 16 : 10) + v;
      if (code > 0x10FFFF) return null;
    }
    if (code == 0 || (code >= 0xD800 && code <= 0xDFFF)) return '�';
    return String.fromCharCode(code);
  }
  if (n > 10) return null;
  for (var i = start; i < end; i++) {
    final c = b[i];
    final letter = (c >= 0x41 && c <= 0x5A) || (c >= 0x61 && c <= 0x7A);
    if (!letter && !(c >= 0x30 && c <= 0x39)) return null;
  }
  final code = _entities[String.fromCharCodes(b, start, end)];
  return code == null ? null : String.fromCharCode(code);
}

/// Obraz z adresu `data:` (base64, PNG/JPEG/GIF/WebP/BMP); null, gdy to inny rodzaj albo
/// dane są uszkodzone.
DocImage? dataUriImage(String uri, {String alt = ''}) {
  final comma = uri.indexOf(',');
  if (comma < 0) return null;
  final header = uri.substring(0, comma).toLowerCase();
  if (!header.contains(';base64')) return null;
  if (!header.startsWith('data:image/')) return null;
  final payload = uri.length - comma - 1;
  if (payload > maxDocImageFileBytes ~/ 3 * 4 + 8) {
    return DocImage(alt: alt, issue: DocImageIssue.tooLarge);
  }
  try {
    final data = base64.decode(
      base64.normalize(uri.substring(comma + 1).replaceAll(_spaces, '')),
    );
    return docImageFrom(data, alt: alt);
  } on FormatException {
    return null;
  }
}

/// Cel odnośnika [href] z dokumentu [base]: ścieżka w archiwum (znormalizowana, nie
/// wychodzi poza korzeń) i fragment po `#`; null dla adresu z protokołem. Procenty są
/// rozkodowane; gdy [zip] nie ma takiej części, a ma część o nazwie dosłownej, wygrywa
/// dosłowna.
({String path, String fragment})? zipHrefTarget(
  String base,
  String href, [
  DocZip? zip,
]) {
  final h = href.trim();
  if (_scheme.hasMatch(h) || h.startsWith('//')) return null;
  final hash = h.indexOf('#');
  var path = hash < 0 ? h : h.substring(0, hash);
  final fragment = hash < 0 ? '' : percentDecode(h.substring(hash + 1));
  final query = path.indexOf('?');
  if (query >= 0) path = path.substring(0, query);
  if (path.isEmpty) return (path: normalizeZipPath(base), fragment: fragment);
  final decoded = percentDecode(path);
  var resolved = resolveZipPath(base, decoded);
  if (zip != null && decoded != path && !zip.has(resolved)) {
    final literal = resolveZipPath(base, path);
    if (zip.has(literal)) resolved = literal;
  }
  return (path: resolved, fragment: fragment);
}

/// Rozkodowane `%XX` (UTF-8); błędne sekwencje zostają dosłownie.
String percentDecode(String s) {
  if (!s.contains('%')) return s;
  final out = <int>[];
  final units = utf8.encode(s);
  for (var i = 0; i < units.length; i++) {
    final c = units[i];
    if (c == 0x25 && i + 2 < units.length) {
      final hi = _hex(units[i + 1]);
      final lo = _hex(units[i + 2]);
      if (hi >= 0 && lo >= 0) {
        out.add(hi * 16 + lo);
        i += 2;
        continue;
      }
    }
    out.add(c);
  }
  return _utf8.convert(out);
}

int _hex(int c) => c >= 0x30 && c <= 0x39
    ? c - 0x30
    : c >= 0x61 && c <= 0x66
    ? c - 0x57
    : c >= 0x41 && c <= 0x46
    ? c - 0x37
    : -1;

bool _isBlank(String s) {
  for (var i = 0; i < s.length; i++) {
    final c = s.codeUnitAt(i);
    if (c != 0x20 && c != 0x09 && c != 0x0A && c != 0x0D && c != 0xFEFF) {
      return false;
    }
  }
  return true;
}

DocAlign _align(String value, bool rtl) => switch (value.trim().toLowerCase()) {
  'center' || 'middle' => DocAlign.center,
  'justify' => DocAlign.justify,
  'right' => rtl ? DocAlign.start : DocAlign.end,
  'left' => rtl ? DocAlign.end : DocAlign.start,
  _ => DocAlign.start,
};

DocNumberFormat _listFormat(String? type) => switch (type?.trim()) {
  'a' => DocNumberFormat.lowerLetter,
  'A' => DocNumberFormat.upperLetter,
  'i' => DocNumberFormat.lowerRoman,
  'I' => DocNumberFormat.upperRoman,
  _ => DocNumberFormat.decimal,
};

final _spaces = RegExp('[ \t\n\r\f]+');
final _scheme = RegExp(r'^([a-zA-Z][a-zA-Z0-9+.\-]*):');
final _displayNone = RegExp(r'display\s*:\s*none', caseSensitive: false);

final _hrefName = xmlName('href');
final _srcName = xmlName('src');
final _altName = xmlName('alt');
final _alttextName = xmlName('alttext');
final _displayName = xmlName('display');
final _idName = xmlName('id');
final _nameName = xmlName('name');
final _dirName = xmlName('dir');
final _alignName = xmlName('align');
final _typeName = xmlName('type');
final _epubName = xmlName('epub');
final _roleName = xmlName('role');
final _startName = xmlName('start');
final _reversedName = xmlName('reversed');
final _valueName = xmlName('value');
final _colspanName = xmlName('colspan');
final _rowspanName = xmlName('rowspan');
final _hiddenName = xmlName('hidden');
final _styleName = xmlName('style');
final _classAttrName = xmlName('class');

/// Elementy HTML bez treści: nie trafiają na stos (także bez `/>` w niedbałym HTML).
const _voidElements = {
  'area',
  'base',
  'basefont',
  'br',
  'col',
  'embed',
  'frame',
  'hr',
  'image',
  'img',
  'input',
  'keygen',
  'link',
  'meta',
  'param',
  'source',
  'track',
  'wbr',
};

/// Elementy pomijane razem z treścią: niewidoczne, skrypty, multimedia, wymowa ruby,
/// alternatywy MathML i `epub:case` (z `epub:switch` pokazujemy `epub:default`).
const _skipped = {
  'head',
  'title',
  'script',
  'style',
  'template',
  'iframe',
  'video',
  'audio',
  'rp',
  'rt',
  'annotation',
  'annotation-xml',
  'case',
  'select',
  'textarea',
  'map',
  'datalist',
};

enum _Block {
  plain,
  heading,
  indent,
  center,
  pre,
  list,
  item,
  table,
  section,
  row,
  cell,
}

/// Elementy blokowe: początek i koniec zamyka bieżący akapit.
const _blockKinds = <String, _Block>{
  'html': _Block.plain,
  'body': _Block.plain,
  'p': _Block.plain,
  'div': _Block.plain,
  'section': _Block.plain,
  'article': _Block.plain,
  'aside': _Block.plain,
  'nav': _Block.plain,
  'main': _Block.plain,
  'header': _Block.plain,
  'footer': _Block.plain,
  'figure': _Block.plain,
  'figcaption': _Block.plain,
  'address': _Block.plain,
  'details': _Block.plain,
  'summary': _Block.plain,
  'dialog': _Block.plain,
  'fieldset': _Block.plain,
  'legend': _Block.plain,
  'form': _Block.plain,
  'hgroup': _Block.plain,
  'caption': _Block.plain,
  'dl': _Block.plain,
  'dt': _Block.plain,
  'dd': _Block.indent,
  'blockquote': _Block.indent,
  'center': _Block.center,
  'h1': _Block.heading,
  'h2': _Block.heading,
  'h3': _Block.heading,
  'h4': _Block.heading,
  'h5': _Block.heading,
  'h6': _Block.heading,
  'pre': _Block.pre,
  'listing': _Block.pre,
  'xmp': _Block.pre,
  'ul': _Block.list,
  'ol': _Block.list,
  'menu': _Block.list,
  'dir': _Block.list,
  'li': _Block.item,
  'table': _Block.table,
  'thead': _Block.section,
  'tbody': _Block.section,
  'tfoot': _Block.section,
  'tr': _Block.row,
  'td': _Block.cell,
  'th': _Block.cell,
  // DTBook (stare książki DAISY w epub 2) i podobne.
  'level': _Block.plain,
  'level1': _Block.plain,
  'level2': _Block.plain,
  'level3': _Block.plain,
  'level4': _Block.plain,
  'level5': _Block.plain,
  'level6': _Block.plain,
  'frontmatter': _Block.plain,
  'bodymatter': _Block.plain,
  'rearmatter': _Block.plain,
  'sidebar': _Block.plain,
  'note': _Block.plain,
  'prodnote': _Block.plain,
  'list': _Block.list,
  'linegroup': _Block.plain,
  'line': _Block.plain,
  'poem': _Block.plain,
  'doctitle': _Block.plain,
  'docauthor': _Block.plain,
};

enum _Mode { normal, skip, svg }

enum _End { none, block, quote, head, row, cell, table }

/// Otwarty element: styl i format dziedziczone przez treść.
final class _Frame {
  _Frame.root() : name = '';

  _Frame.child(this.name, _Frame p)
    : mode = p.mode,
      style = p.style,
      link = p.link,
      rtl = p.rtl,
      heading = p.heading,
      indent = p.indent,
      align = p.align,
      pre = p.pre,
      listDepth = p.listDepth,
      list = p.list,
      item = p.item,
      table = p.table;

  final String name;
  _Mode mode = _Mode.normal;
  _End end = _End.none;
  int style = 0;
  String? link;
  bool rtl = false;
  int heading = 0;
  int indent = 0;
  DocAlign align = DocAlign.start;
  bool pre = false;
  int listDepth = 0;
  _List? list;
  _Item? item;
  _Table? table;
}

final class _List {
  _List({
    required this.ordered,
    required this.format,
    required this.next,
    required this.step,
  });

  final bool ordered;
  final DocNumberFormat format;
  int next;
  final int step;
}

final class _Item {
  _Item(this.level, this.label);

  final int level;
  String label;
}

final class _Table {
  _Table({required this.rtl});

  final bool rtl;
  bool started = false;
  bool rowOpen = false;
  int rows = 0;
  int head = 0;
}

/// Nazwane encje HTML spoza XML: Latin-1 od U+00A0 po kolei, potem typografia, litery
/// polskie i kilka symboli.
final Map<String, int> _entities = {
  for (var i = 0; i < _latin1.length; i++) _latin1[i]: 0xA0 + i,
  'OElig': 0x152,
  'oelig': 0x153,
  'Scaron': 0x160,
  'scaron': 0x161,
  'Yuml': 0x178,
  'fnof': 0x192,
  'circ': 0x2C6,
  'tilde': 0x2DC,
  'Aogon': 0x104,
  'aogon': 0x105,
  'Cacute': 0x106,
  'cacute': 0x107,
  'Eogon': 0x118,
  'eogon': 0x119,
  'Lstrok': 0x141,
  'lstrok': 0x142,
  'Nacute': 0x143,
  'nacute': 0x144,
  'Sacute': 0x15A,
  'sacute': 0x15B,
  'Zacute': 0x179,
  'zacute': 0x17A,
  'Zdot': 0x17B,
  'zdot': 0x17C,
  'ensp': 0x2002,
  'emsp': 0x2003,
  'thinsp': 0x2009,
  'zwnj': 0x200C,
  'zwj': 0x200D,
  'lrm': 0x200E,
  'rlm': 0x200F,
  'ndash': 0x2013,
  'mdash': 0x2014,
  'horbar': 0x2015,
  'lsquo': 0x2018,
  'rsquo': 0x2019,
  'sbquo': 0x201A,
  'ldquo': 0x201C,
  'rdquo': 0x201D,
  'bdquo': 0x201E,
  'dagger': 0x2020,
  'Dagger': 0x2021,
  'bull': 0x2022,
  'hellip': 0x2026,
  'permil': 0x2030,
  'prime': 0x2032,
  'Prime': 0x2033,
  'lsaquo': 0x2039,
  'rsaquo': 0x203A,
  'oline': 0x203E,
  'frasl': 0x2044,
  'euro': 0x20AC,
  'trade': 0x2122,
  'larr': 0x2190,
  'uarr': 0x2191,
  'rarr': 0x2192,
  'darr': 0x2193,
  'harr': 0x2194,
  'minus': 0x2212,
  'radic': 0x221A,
  'infin': 0x221E,
  'asymp': 0x2248,
  'ne': 0x2260,
  'le': 0x2264,
  'ge': 0x2265,
  'loz': 0x25CA,
  'alpha': 0x3B1,
  'beta': 0x3B2,
  'gamma': 0x3B3,
  'delta': 0x3B4,
  'epsilon': 0x3B5,
  'theta': 0x3B8,
  'lambda': 0x3BB,
  'mu': 0x3BC,
  'pi': 0x3C0,
  'sigma': 0x3C3,
  'omega': 0x3C9,
  'Omega': 0x3A9,
  'quot': 0x22,
  'amp': 0x26,
  'apos': 0x27,
  'lt': 0x3C,
  'gt': 0x3E,
};

const _latin1 = [
  'nbsp', 'iexcl', 'cent', 'pound', 'curren', 'yen', 'brvbar', 'sect', //
  'uml', 'copy', 'ordf', 'laquo', 'not', 'shy', 'reg', 'macr',
  'deg', 'plusmn', 'sup2', 'sup3', 'acute', 'micro', 'para', 'middot',
  'cedil', 'sup1', 'ordm', 'raquo', 'frac14', 'frac12', 'frac34', 'iquest',
  'Agrave', 'Aacute', 'Acirc', 'Atilde', 'Auml', 'Aring', 'AElig', 'Ccedil',
  'Egrave', 'Eacute', 'Ecirc', 'Euml', 'Igrave', 'Iacute', 'Icirc', 'Iuml',
  'ETH', 'Ntilde', 'Ograve', 'Oacute', 'Ocirc', 'Otilde', 'Ouml', 'times',
  'Oslash', 'Ugrave', 'Uacute', 'Ucirc', 'Uuml', 'Yacute', 'THORN', 'szlig',
  'agrave', 'aacute', 'acirc', 'atilde', 'auml', 'aring', 'aelig', 'ccedil',
  'egrave', 'eacute', 'ecirc', 'euml', 'igrave', 'iacute', 'icirc', 'iuml',
  'eth', 'ntilde', 'ograve', 'oacute', 'ocirc', 'otilde', 'ouml', 'divide',
  'oslash', 'ugrave', 'uacute', 'ucirc', 'uuml', 'yacute', 'thorn', 'yuml',
];

/// Wyróżnienia tekstu z reguły CSS: bity [DocStyle] i `display: none`.
final class CssStyle {
  const CssStyle(this.style, {this.hidden = false});

  static const none = CssStyle(0);

  final int style;
  final bool hidden;

  CssStyle merge(CssStyle other) =>
      CssStyle(style | other.style, hidden: hidden || other.hidden);
}

final _cssClassSelector = RegExp(r'^[a-zA-Z0-9]*\.([-_a-zA-Z0-9]+)$');

/// Reguły klas z arkusza [css] dopisane do [into]. Brane są tylko selektory
/// `.klasa` i `znacznik.klasa` (bez potomków, pseudoklas i atrybutów); bloki `@media`
/// i inne reguły z `@` są pomijane w całości.
void parseCssClasses(String css, Map<String, CssStyle> into) {
  final text = _withoutCssComments(css);
  var depth = 0;
  var start = 0;
  var skipDepth = -1;
  var selector = '';
  for (var i = 0; i < text.length; i++) {
    final c = text.codeUnitAt(i);
    if (c == 0x7B) {
      // {
      final head = text.substring(start, i).trim();
      if (head.startsWith('@') && skipDepth < 0) skipDepth = depth;
      depth++;
      selector = head;
      start = i + 1;
    } else if (c == 0x7D) {
      // }
      if (depth > 0) depth--;
      if (skipDepth < 0 && depth == 0) {
        final rule = parseCssDeclarations(text.substring(start, i));
        if (rule.style != 0 || rule.hidden) {
          for (final part in selector.split(',')) {
            final match = _cssClassSelector.firstMatch(part.trim());
            if (match == null) continue;
            final name = match.group(1)!;
            into[name] = (into[name] ?? CssStyle.none).merge(rule);
          }
        }
      }
      if (skipDepth >= 0 && depth <= skipDepth) skipDepth = -1;
      start = i + 1;
    }
  }
}

/// [css] bez komentarzy `/* … */` (niezamknięty komentarz sięga do końca). Bez wyrażenia
/// regularnego: przy tysiącach niezamkniętych `/*` szukało każdego zamknięcia od nowa, aż
/// do końca arkusza.
String _withoutCssComments(String css) {
  var open = css.indexOf('/*');
  if (open < 0) return css;
  final out = StringBuffer();
  var from = 0;
  while (open >= 0) {
    out
      ..write(css.substring(from, open))
      ..write(' ');
    final close = css.indexOf('*/', open + 2);
    if (close < 0) return out.toString();
    from = close + 2;
    open = css.indexOf('/*', from);
  }
  out.write(css.substring(from));
  return out.toString();
}

/// Wyróżnienia z deklaracji CSS (`font-weight: bold; font-style: italic`).
CssStyle parseCssDeclarations(String declarations) {
  var style = 0;
  var hidden = false;
  for (final declaration in declarations.split(';')) {
    final colon = declaration.indexOf(':');
    if (colon < 0) continue;
    final name = declaration.substring(0, colon).trim().toLowerCase();
    final value = declaration
        .substring(colon + 1)
        .replaceAll('!important', '')
        .trim()
        .toLowerCase();
    switch (name) {
      case 'font-weight':
        final weight = int.tryParse(value);
        if (value == 'bold' ||
            value == 'bolder' ||
            (weight != null && weight >= 600)) {
          style |= DocStyle.bold;
        }
      case 'font-style':
        if (value.startsWith('italic') || value.startsWith('oblique')) {
          style |= DocStyle.italic;
        }
      case 'text-decoration' || 'text-decoration-line':
        if (value.contains('underline')) style |= DocStyle.underline;
        if (value.contains('line-through')) style |= DocStyle.strike;
      case 'vertical-align':
        if (value == 'super') style |= DocStyle.superscript;
        if (value == 'sub') style |= DocStyle.subscript;
      case 'display':
        if (value == 'none') hidden = true;
    }
  }
  return CssStyle(style, hidden: hidden);
}
