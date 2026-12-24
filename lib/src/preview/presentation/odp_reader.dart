import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutchat/src/preview/document/document_builder.dart';
import 'package:flutchat/src/preview/document/document_model.dart';
import 'package:flutchat/src/preview/document/document_zip.dart';
import 'package:flutchat/src/preview/presentation/pptx_reader.dart'
    show maxChartRows, presentationSlideLimit;
import 'package:flutchat/src/preview/presentation/slide_order.dart';
import 'package:flutchat/src/preview/presentation/xml_tree.dart';
import 'package:flutchat/src/preview/table/table_data.dart'
    show TableProblem, oleProblem;

/// Kroki odczytu prezentacji OpenDocument (odp, otp): slajdy `draw:page` w kolejności
/// z `content.xml` (czytanego kawałkami, slajd po slajdzie), treść ramek w kolejności
/// czytania, notatki prelegenta, tabele, obrazy i wykresy z danymi.
Iterable<DocDocument?> odpSteps(Uint8List bytes) sync* {
  final ole = oleProblem(bytes);
  if (ole != null) {
    yield DocDocument.failed(
      ole == TableProblem.encrypted
          ? DocProblem.encrypted
          : DocProblem.legacyFormat,
    );
    return;
  }
  final zip = DocZip.open(bytes);
  if (zip == null) {
    yield DocDocument.failed(DocProblem.corrupted);
    return;
  }
  try {
    final manifest = zip.read('META-INF/manifest.xml');
    if (manifest != null && _contains(manifest, 'encryption-data')) {
      yield DocDocument.failed(DocProblem.encrypted);
      return;
    }
    yield* _OdpReader(zip).steps();
  } on ZipLimitExceeded {
    yield DocDocument.failed(DocProblem.tooLarge);
  }
}

bool _contains(Uint8List bytes, String needle) {
  final n = ascii.encode(needle);
  outer:
  for (var i = 0; i + n.length <= bytes.length; i++) {
    for (var k = 0; k < n.length; k++) {
      if (bytes[i + k] != n[k]) continue outer;
    }
    return true;
  }
  return false;
}

/// Wyróżnienia stylu tekstu (null: dziedziczone).
final class _TextStyle {
  String? parent;
  bool? bold;
  bool? italic;
  bool? underline;
  bool? strike;
  int? position;
  bool? rtl;
}

/// Poziom stylu listy: znak wypunktowania albo format numeru.
final class _ListLevel {
  _ListLevel({
    this.bullet,
    this.format,
    this.prefix = '',
    this.suffix = '',
    this.start = 1,
  });

  /// Znak wypunktowania (pusty: bez znacznika).
  final String? bullet;

  /// Format numeru (`1`, `a`, `A`, `i`, `I`; pusty: bez numeru).
  final String? format;
  final String prefix;
  final String suffix;
  final int start;
}

final class _OdpReader {
  _OdpReader(this.zip);

  final DocZip zip;
  final DocBuilder b = DocBuilder();
  final XTreeBuilder _trees = XTreeBuilder();

  final Map<String, _TextStyle> _text = {};
  final Map<String, List<_ListLevel?>> _lists = {};

  /// Styl ramki (`presentation`, `graphic`): rodzic i styl listy w nim zapisany.
  final Map<String, ({String? parent, String? list})> _frames = {};
  final Set<String> _hiddenPages = {};

  Iterable<DocDocument?> steps() sync* {
    final styles = zip.read('styles.xml');
    if (styles != null) {
      final s = XmlScanner(styles);
      try {
        final root = _trees.parse(s);
        if (root != null) {
          for (final part in root.elements()) {
            if (part.local == 'styles' || part.local == 'automatic-styles') {
              _readStyles(part);
            }
          }
        }
      } on Exception catch (e) {
        // Style za duże: treść bez nich.
        if (e is! XmlTreeLimit && e is! XmlTreeBudget) rethrow;
      }
    }
    final scanner = zip.scan('content.xml');
    if (scanner == null) {
      yield DocDocument.failed(DocProblem.corrupted);
      return;
    }
    final outline = <DocOutlineEntry>[];
    final page = xmlName('page');
    final automatic = xmlName('automatic-styles');
    final presentation = xmlName('presentation');
    var sawPresentation = false;
    var number = 0;
    try {
      while (true) {
        final token = scanner.next();
        if (token == XmlToken.eof) break;
        if (token != XmlToken.start) continue;
        if (scanner.isNamed(automatic)) {
          _trees.resetCount();
          try {
            _readStyles(_trees.subtree(scanner));
          } on XmlTreeLimit {
            b.notices.add(DocNotice.truncated);
          }
          yield null;
          continue;
        }
        if (scanner.isNamed(presentation)) sawPresentation = true;
        if (!sawPresentation || !scanner.isNamed(page)) continue;
        if (number >= presentationSlideLimit) {
          b.notices.add(DocNotice.truncated);
          break;
        }
        number++;
        _trees.resetCount();
        try {
          _slide(_trees.subtree(scanner), number, outline);
        } on XmlTreeLimit {
          b.notices.add(DocNotice.truncated);
          scanner.skipElement();
        }
        yield null;
      }
    } on DocLimitReached {
      // Limit: zostaje początek prezentacji.
    } on XmlTreeBudget {
      b.notices.add(DocNotice.truncated);
    } on ZipLimitExceeded {
      if (b.blocks.isEmpty) {
        yield DocDocument.failed(DocProblem.tooLarge);
        return;
      }
      b.notices.add(DocNotice.truncated);
    }
    if (!sawPresentation) {
      yield DocDocument.failed(DocProblem.corrupted);
      return;
    }
    yield b.finish(outline: outline);
  }

  // Style.

  void _readStyles(XNode part) {
    for (final style in part.elements()) {
      final name = style.attrNs('name');
      if (name == null) continue;
      switch (style.local) {
        case 'style':
          final family = style.attrNs('family');
          final parent = style.attrNs('parent-style-name');
          if (family == 'drawing-page') {
            final visibility = style
                .child('drawing-page-properties')
                ?.attrNs('visibility');
            if (visibility == 'hidden') _hiddenPages.add(name);
          }
          if (family == 'presentation' || family == 'graphic') {
            final list = style.child('graphic-properties')?.child('list-style');
            String? listName;
            if (list != null) {
              listName = '\u0000$name';
              _lists[listName] = _listLevels(list);
            }
            _frames[name] = (parent: parent, list: listName);
          }
          if (family == 'text' || family == 'paragraph') {
            final t = _TextStyle()..parent = parent;
            final props = style.child('text-properties');
            if (props != null) {
              final weight = props.attrNs('font-weight');
              if (weight != null) {
                t.bold =
                    weight == 'bold' || (int.tryParse(weight) ?? 400) >= 600;
              }
              final fontStyle = props.attrNs('font-style');
              if (fontStyle != null) t.italic = fontStyle != 'normal';
              final u = props.attrNs('text-underline-style');
              if (u != null) t.underline = u != 'none';
              final s = props.attrNs('text-line-through-style');
              if (s != null) t.strike = s != 'none';
              final position = props.attrNs('text-position');
              if (position != null) t.position = _position(position);
            }
            final mode = style
                .child('paragraph-properties')
                ?.attrNs('writing-mode');
            if (mode != null) t.rtl = mode.startsWith('rl');
            _text['$family:$name'] = t;
          }
        case 'list-style':
          _lists[name] = _listLevels(style);
      }
    }
  }

  static int _position(String value) {
    final first = value.trim().split(RegExp(r'\s+')).first;
    if (first == 'super') return 1;
    if (first == 'sub') return -1;
    final percent = double.tryParse(first.replaceAll('%', '')) ?? 0;
    return percent > 0
        ? 1
        : percent < 0
        ? -1
        : 0;
  }

  static List<_ListLevel?> _listLevels(XNode list) {
    final out = List<_ListLevel?>.filled(10, null);
    for (final level in list.elements()) {
      final n = (int.tryParse(level.attrNs('level') ?? '') ?? 1) - 1;
      if (n < 0 || n >= out.length) continue;
      switch (level.local) {
        case 'list-level-style-bullet':
          out[n] = _ListLevel(bullet: level.attrNs('bullet-char') ?? '•');
        case 'list-level-style-image':
          out[n] = _ListLevel(bullet: '•');
        case 'list-level-style-number':
          out[n] = _ListLevel(
            format: level.attrNs('num-format') ?? '',
            prefix: level.attrNs('num-prefix') ?? '',
            suffix: level.attrNs('num-suffix') ?? '',
            start: math.max(
              1,
              int.tryParse(level.attrNs('start-value') ?? '') ?? 1,
            ),
          );
      }
    }
    return out;
  }

  /// Wyróżnienia stylu [name] rodziny [family] z dziedziczeniem (najwyżej 32 przodków:
  /// pętla w stylach nie zawiesza odczytu).
  int _styleBits(String family, String? name, int base) {
    var bits = base;
    bool? bold, italic, underline, strike;
    int? position;
    var current = name;
    for (var i = 0; current != null && i < 32; i++) {
      final s = _text['$family:$current'];
      if (s == null) break;
      bold ??= s.bold;
      italic ??= s.italic;
      underline ??= s.underline;
      strike ??= s.strike;
      position ??= s.position;
      current = s.parent;
    }
    void set(bool? v, int flag) {
      if (v == null) return;
      bits = v ? bits | flag : bits & ~flag;
    }

    set(bold, DocStyle.bold);
    set(italic, DocStyle.italic);
    set(underline, DocStyle.underline);
    set(strike, DocStyle.strike);
    if (position != null) {
      bits &= ~(DocStyle.superscript | DocStyle.subscript);
      if (position > 0) bits |= DocStyle.superscript;
      if (position < 0) bits |= DocStyle.subscript;
    }
    return bits;
  }

  bool? _paragraphRtl(String? name) {
    var current = name;
    for (var i = 0; current != null && i < 32; i++) {
      final s = _text['paragraph:$current'];
      if (s == null) return null;
      if (s.rtl != null) return s.rtl;
      current = s.parent;
    }
    return null;
  }

  /// Styl listy ramki: z jej stylu albo przodków (zarys slajdu ma go we wzorcu).
  String? _frameList(String? style) {
    var current = style;
    for (var i = 0; current != null && i < 32; i++) {
      final f = _frames[current];
      if (f == null) return null;
      if (f.list != null) return f.list;
      current = f.parent;
    }
    return null;
  }

  // Slajd.

  void _slide(XNode page, int number, List<DocOutlineEntry> outline) {
    final hidden = _hiddenPages.contains(page.attrNs('style-name'));
    XNode? title;
    final items = <SlideItem>[];
    var order = 0;
    XNode? notes;

    void walk(XNode parent, int depth) {
      for (final node in parent.elements()) {
        switch (node.local) {
          case 'notes':
            if (depth == 0) notes = node;
            continue;
          case 'g':
            walk(node, depth + 1);
            continue;
          case 'forms' || 'par' || 'seq' || 'page-thumbnail':
            continue;
        }
        if (node.prefix != 'draw' && node.local != 'frame') continue;
        final cls = node.attrNs('class') ?? '';
        if (node.attrNs('placeholder') == 'true') continue;
        if (_decorations.contains(cls)) continue;
        final box = _box(node);
        final list = _frameList(node.attrNs('style-name'));
        if (cls == 'title' && title == null && _hasText(node)) {
          title = node;
          continue;
        }
        if (!_hasContent(node)) continue;
        items.add(
          SlideItem(box: box, order: order++, emit: () => _frame(node, list)),
        );
      }
    }

    walk(page, 0);
    final titleText = title == null ? '' : _plain(title!);
    final titled = titleText.trim().isNotEmpty;
    final name = page.attrNs('name');
    b.endParagraph();
    if (name != null) b.anchor('page:$name');
    outline.add(
      DocOutlineEntry(
        titleText.replaceAll(RegExp(r'\s+'), ' ').trim(),
        0,
        b.blocks.length,
      ),
    );
    b.topBlock(DocSlide(number, hidden: hidden, titled: titled));
    if (titled) {
      b.startParagraph(heading: 2);
      var first = true;
      for (final p in title!.findAll('p')) {
        if (_plain(p).trim().isEmpty) continue;
        if (!first) b.text('\n');
        first = false;
        _inline(p, _styleBits('paragraph', p.attrNs('style-name'), 0));
      }
      b.endParagraph();
    }
    final rtl = _mostlyRtl(page);
    for (final item in readingOrder(items, rtl: rtl)) {
      item.emit();
    }
    final n = notes;
    if (n != null) _notes(n);
  }

  /// Klasy ramek, które nie są treścią: nagłówek, stopka, data, numer, obraz slajdu.
  static const _decorations = {
    'header',
    'footer',
    'date-time',
    'page-number',
    'page',
    'handout',
  };

  static bool _mostlyRtl(XNode page) {
    var rtl = 0;
    var all = 0;
    for (final p in page.findAll('p')) {
      final text = _plain(p);
      if (text.trim().isEmpty) continue;
      all++;
      if (startsRtl(text)) rtl++;
    }
    return rtl * 2 > all;
  }

  /// Położenie ramki w setnych milimetra (z `svg:x`/`svg:y` albo przesunięcia
  /// w `draw:transform`); null, gdy go nie ma.
  static SlideBox? _box(XNode node) {
    var x = _length(node.attrNs('x'));
    var y = _length(node.attrNs('y'));
    final transform = node.attrNs('transform');
    if ((x == null || y == null) && transform != null) {
      final m = RegExp(r'translate\s*\(\s*([^\s,)]+)[\s,]+([^\s,)]+)\s*\)')
          .firstMatch(transform);
      if (m != null) {
        x = _length(m.group(1));
        y = _length(m.group(2));
      }
    }
    if (x == null || y == null) return null;
    return (
      x: x,
      y: y,
      w: _length(node.attrNs('width')) ?? 0,
      h: _length(node.attrNs('height')) ?? 0,
    );
  }

  static double? _length(String? value) {
    if (value == null) return null;
    final m = RegExp(
      r'^\s*(-?[0-9]*\.?[0-9]+(?:[eE][-+]?[0-9]+)?)\s*([a-z%]*)\s*$',
    ).firstMatch(value);
    if (m == null) return null;
    final n = double.tryParse(m.group(1)!);
    if (n == null) return null;
    return switch (m.group(2)) {
      'cm' => n * 1000,
      'mm' => n * 100,
      'in' || 'inch' => n * 2540,
      'pt' => n * 2540 / 72,
      'pc' => n * 2540 / 6,
      'px' => n * 2540 / 96,
      _ => n,
    };
  }

  static bool _hasText(XNode node) => _plain(node).trim().isNotEmpty;

  static bool _hasContent(XNode node) {
    if (_hasText(node)) return true;
    for (final c in node.elements()) {
      if (const {
        'image',
        'object',
        'object-ole',
        'table',
        'plugin',
      }.contains(c.local)) {
        return true;
      }
    }
    return false;
  }

  /// Tekst elementu (akapity w osobnych wierszach).
  static String _plain(XNode node) {
    final out = StringBuffer();
    final stack = <Object>[node];
    while (stack.isNotEmpty) {
      final c = stack.removeLast();
      if (c is String) {
        out.write(c);
        continue;
      }
      final n = c as XNode;
      if ((n.prefix == 'svg' && (n.local == 'desc' || n.local == 'title')) ||
          n.local == 'binary-data') {
        continue;
      }
      if (n.local == 's') out.write(' ');
      if (n.local == 'p' || n.local == 'h') out.write('\n');
      for (var i = n.children.length - 1; i >= 0; i--) {
        stack.add(n.children[i]);
      }
    }
    return out.toString();
  }

  static String _alt(XNode frame) {
    final desc = frame.child('desc')?.ownText.trim() ?? '';
    if (desc.isNotEmpty) return desc;
    return frame.child('title')?.ownText.trim() ?? '';
  }

  /// Treść ramki albo kształtu: tekst, tabela, obraz, wykres, obiekt.
  void _frame(XNode node, String? list) {
    if (node.local != 'frame') {
      _textContainer(node, list);
      return;
    }
    final alt = _alt(node);
    for (final c in node.elements()) {
      switch (c.local) {
        case 'text-box':
          _textContainer(c, list);
          return;
        case 'table':
          _table(c);
          return;
        case 'image':
          final image = _image(node, alt);
          if (image != null) b.image(image);
          return;
        case 'object':
          _object(node, c, alt);
          return;
        case 'object-ole':
          final image = _image(node, alt);
          if (image != null) {
            b.image(image);
          } else {
            b.topBlock(DocFrame(DocFrameKind.embedded, title: alt));
          }
          return;
        case 'plugin':
          b.topBlock(DocFrame(DocFrameKind.media, title: alt));
          return;
      }
    }
  }

  /// Pierwszy obraz ramki, który da się narysować (LibreOffice zapisuje obok siebie
  /// SVG i PNG zastępczy).
  DocImage? _image(XNode frame, String alt) {
    DocImage? fallback;
    for (final img in frame.elements('image')) {
      final DocImage image;
      final data = img.child('binary-data');
      final href = img.attrNs('href');
      if (data != null) {
        try {
          image = docImageFrom(
            base64.decode(data.ownText.replaceAll(RegExp(r'\s'), '')),
            alt: alt,
          );
        } on FormatException {
          continue;
        }
      } else if (href == null || href.isEmpty) {
        continue;
      } else if (RegExp(r'^[a-zA-Z][a-zA-Z0-9+.-]*:').hasMatch(href)) {
        image = DocImage(url: href, alt: alt, issue: DocImageIssue.external);
      } else {
        image = zip.image(resolveZipPath('', _relative(href)), alt: alt);
      }
      if (image.issue == null) return image;
      fallback ??= image;
    }
    return fallback;
  }

  static String _relative(String href) =>
      href.startsWith('./') ? href.substring(2) : href;

  /// Obiekt osadzony: wykres z danymi z jego tabeli, inny obiekt jako ramka (albo
  /// obraz zastępczy, gdy jest).
  void _object(XNode frame, XNode object, String alt) {
    final href = object.attrNs('href');
    final dir = href == null ? null : _relative(href);
    final XNode? content;
    try {
      content = dir == null || dir.contains(':')
          ? null
          : _partTree(resolveZipPath('', '$dir/content.xml'));
    } on XmlTreeLimit {
      b.topBlock(DocFrame(DocFrameKind.chart, title: alt));
      return;
    }
    final chart = content
        ?.findAll('chart')
        .where((c) => c.prefix == 'chart')
        .firstOrNull;
    if (chart == null) {
      final image = _image(frame, alt);
      if (image != null) {
        b.image(image);
      } else {
        b.topBlock(DocFrame(DocFrameKind.embedded, title: alt));
      }
      return;
    }
    var title = '';
    final t = chart.child('title');
    if (t != null) title = _plain(t).trim();
    if (title.isEmpty) title = alt;
    final table = chart.find('table');
    if (table == null || !_hasText(table)) {
      b.topBlock(DocFrame(DocFrameKind.chart, title: title));
      return;
    }
    b.topBlock(DocFrame(DocFrameKind.chart, title: title, hasData: true));
    _table(table, maxRows: maxChartRows + 1);
  }

  XNode? _partTree(String path) {
    final scanner = zip.scan(path);
    if (scanner == null) return null;
    // Licznik wszystkich części wspólny ze slajdami: ten sam obiekt w tysiącach ramek
    // nie jest czytany bez końca.
    _trees.resetCount();
    return _trees.parse(scanner);
  }

  // Tekst.

  /// Akapity i listy pola tekstowego albo kształtu.
  void _textContainer(XNode box, String? frameList) {
    for (final c in box.elements()) {
      switch (c.local) {
        case 'p' || 'h':
          _paragraph(c);
        case 'list':
          _list(c, frameList);
      }
    }
  }

  void _paragraph(
    XNode p, {
    int listLevel = -1,
    String? label,
    int indent = 0,
  }) {
    final style = p.attrNs('style-name');
    final text = _plain(p);
    b.startParagraph(
      listLevel: listLevel,
      listLabel: label,
      indent: indent,
      rtl: _paragraphRtl(style) ?? startsRtl(text),
    );
    _inline(p, _styleBits('paragraph', style, 0));
    b.endParagraph();
  }

  /// Lista z poziomami (bez rekurencji: lista w liście tysiące razy nie wyczerpie
  /// stosu). Numer każdego poziomu liczony osobno; styl z listy, z ramki albo
  /// wypunktowanie.
  void _list(XNode list, String? frameList) {
    final styleName = list.attrNs('style-name') ?? frameList;
    final styles = _lists[styleName] ?? const <_ListLevel?>[];
    final counters = <int>[];
    final stack = <(XNode, int, int)>[(list, 0, 0)];
    while (stack.isNotEmpty) {
      final (node, level, index) = stack.removeLast();
      final kids = node.children;
      if (index >= kids.length) continue;
      stack.add((node, level, index + 1));
      final item = kids[index];
      if (item is! XNode) continue;
      if (item.local != 'list-item' && item.local != 'list-header') continue;
      final header = item.local == 'list-header';
      while (counters.length <= level) {
        counters.add(0);
      }
      counters.length = level + 1;
      final style = level < styles.length ? styles[level] : null;
      final restart = int.tryParse(item.attrNs('start-value') ?? '');
      if (!header) {
        counters[level] =
            restart ??
            (counters[level] == 0 ? (style?.start ?? 1) : counters[level] + 1);
      }
      String? label;
      if (!header) {
        if (style == null) {
          label = styles.isEmpty ? '•' : null;
        } else if (style.bullet != null) {
          label = style.bullet!.isEmpty ? null : bulletLabel(style.bullet!);
        } else {
          final format = _format(style.format);
          label = format == null
              ? null
              : '${style.prefix}${formatListNumber(counters[level], format)}${style.suffix}';
        }
      }
      // Dzieci elementu listy: akapity tego poziomu i listy głębiej (po nich dalej
      // ten poziom).
      final nested = <(XNode, int, int)>[];
      var first = true;
      for (final c in item.elements()) {
        if (c.local == 'p' || c.local == 'h') {
          _paragraph(
            c,
            listLevel: label == null ? -1 : math.min(level, maxDocListLevel),
            label: first ? label : (label == null ? null : ''),
            indent: label == null ? level : 0,
          );
          first = false;
        } else if (c.local == 'list') {
          // Lista zagnieżdżona: przetwarzana od razu, przed dalszymi dziećmi.
          nested.add((c, level + 1, 0));
        }
      }
      for (var i = nested.length - 1; i >= 0; i--) {
        stack.add(nested[i]);
      }
    }
  }

  static DocNumberFormat? _format(String? f) => switch (f) {
    '1' => DocNumberFormat.decimal,
    'a' => DocNumberFormat.lowerLetter,
    'A' => DocNumberFormat.upperLetter,
    'i' => DocNumberFormat.lowerRoman,
    'I' => DocNumberFormat.upperRoman,
    _ => null,
  };

  /// Tekst akapitu z wyróżnieniami i linkami ([base]: wyróżnienia akapitu).
  void _inline(XNode p, int base) {
    final stack = <(Object, int, String?)>[];
    for (var i = p.children.length - 1; i >= 0; i--) {
      stack.add((p.children[i], base, null));
    }
    while (stack.isNotEmpty) {
      final (c, style, link) = stack.removeLast();
      if (c is String) {
        final text = c.replaceAll(RegExp(r'[\t\n\r ]+'), ' ');
        if (text.isNotEmpty) b.text(text, style: style, link: link);
        continue;
      }
      final n = c as XNode;
      var s = style;
      var l = link;
      switch (n.local) {
        case 'span':
          s = _styleBits('text', n.attrNs('style-name'), style);
        case 'a':
          l = _link(n.attrNs('href'));
        case 's':
          final count = (int.tryParse(n.attrNs('c') ?? '') ?? 1).clamp(1, 1000);
          b.text(' ' * count, style: style, link: link);
          continue;
        case 'tab':
          b.text('\t', style: style, link: link);
          continue;
        case 'line-break':
          b.text('\n', style: style, link: link);
          continue;
        case 'note' ||
            'annotation' ||
            'bookmark' ||
            'bookmark-start' ||
            'soft-page-break' ||
            'frame':
          continue;
      }
      for (var i = n.children.length - 1; i >= 0; i--) {
        stack.add((n.children[i], s, l));
      }
    }
  }

  /// Link: adres w sieci albo skok do slajdu po nazwie (`#Slajd 2`).
  static String? _link(String? href) {
    if (href == null || href.isEmpty) return null;
    if (href.startsWith('#')) return '#page:${href.substring(1)}';
    final scheme = Uri.tryParse(href)?.scheme.toLowerCase();
    return scheme == 'http' || scheme == 'https' || scheme == 'mailto'
        ? href
        : null;
  }

  /// Tabela ze scaleniami: komórki zakryte pomijane, wiersze nagłówka z
  /// `table:table-header-rows`.
  void _table(XNode table, {int maxRows = 1 << 30}) {
    b.startTable();
    var rows = 0;
    void row(XNode tr, {required bool header}) {
      if (rows++ >= maxRows) return;
      b.startRow(header: header);
      for (final tc in tr.elements()) {
        if (tc.local != 'table-cell') continue;
        b.startCell(
          colSpan: math.max(
            1,
            int.tryParse(tc.attrNs('number-columns-spanned') ?? '') ?? 1,
          ),
          rowSpan: math.max(
            1,
            int.tryParse(tc.attrNs('number-rows-spanned') ?? '') ?? 1,
          ),
        );
        var any = false;
        for (final c in tc.elements()) {
          if (c.local == 'p' || c.local == 'h') {
            _paragraph(c);
            any = true;
          } else if (c.local == 'list') {
            _list(c, null);
            any = true;
          }
        }
        if (!any) {
          final value = tc.attrNs('value');
          if (value != null) b.text(value);
        }
        b.endCell();
      }
      b.endRow();
    }

    void rowsOf(XNode parent, {required bool header}) {
      for (final c in parent.elements()) {
        switch (c.local) {
          case 'table-row':
            row(c, header: header);
          case 'table-header-rows':
            rowsOf(c, header: true);
          case 'table-rows' || 'table-row-group':
            rowsOf(c, header: header);
        }
      }
    }

    rowsOf(table, header: false);
    b.endTable();
  }

  /// Notatki: ramka notatek i każde inne pole albo kształt z tekstem na stronie
  /// notatek (także w grupie), bez obrazu slajdu, nagłówka, stopki, daty i numeru.
  void _notes(XNode notes) {
    final bodies = <XNode>[];
    void walk(XNode parent) {
      for (final node in parent.elements()) {
        if (node.local == 'g') {
          walk(node);
          continue;
        }
        if (node.prefix != 'draw' || node.local == 'page-thumbnail') continue;
        if (node.attrNs('placeholder') == 'true') continue;
        if (_decorations.contains(node.attrNs('class') ?? '')) continue;
        final box = node.local == 'frame' ? node.child('text-box') : node;
        if (box != null && _hasText(box)) bodies.add(box);
      }
    }

    walk(notes);
    if (bodies.isEmpty) return;
    b.startSpeakerNotes();
    for (final box in bodies) {
      _textContainer(box, null);
    }
    b.endNote();
  }
}
