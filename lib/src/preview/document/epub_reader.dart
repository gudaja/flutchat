import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutchat/src/preview/document/document_builder.dart';
import 'package:flutchat/src/preview/document/document_model.dart';
import 'package:flutchat/src/preview/document/document_zip.dart';
import 'package:flutchat/src/preview/document/xhtml_reader.dart';

/// Algorytmy z `META-INF/encryption.xml`, które tylko zaciemniają osadzone czcionki
/// (IDPF i Adobe): treść da się czytać. Każdy inny algorytm to DRM.
const _fontObfuscation = {
  'http://www.idpf.org/2008/embedding',
  'http://ns.adobe.com/pdf/enc#RC',
};

/// Najwięcej elementów pierwszego rozdziału przeglądanych w poszukiwaniu okładki.
const _coverScanTokens = 5000;

/// Kroki odczytu książki epub 2 i 3 (MED-16): null, gdy czytnik oddaje wątek (po
/// rozdziale i co kilka tysięcy elementów XML), a na końcu dokładnie jeden dokument.
///
/// Rozdziały idą w kolejności spine (także `linear="no"`, na swoim miejscu), między nimi
/// podział strony. Spis treści z dokumentu nav (epub 3) albo NCX (epub 2), okładka z
/// manifestu (gdy pierwszy rozdział jej nie pokazuje), tytuł z `dc:title`. Książka z DRM
/// (szyfrowanie inne niż zaciemnienie czcionek) nie jest czytana.
Iterable<DocDocument?> epubSteps(Uint8List bytes) sync* {
  final zip = DocZip.open(bytes);
  if (zip == null) {
    yield DocDocument.failed(DocProblem.corrupted);
    return;
  }
  yield* _EpubReader(zip).steps();
}

/// Pozycja manifestu.
final class _Item {
  _Item({
    required this.id,
    required this.path,
    required this.mediaType,
    required this.properties,
    required this.fallback,
  });

  final String id;
  final String path;
  final String mediaType;
  final List<String> properties;
  final String? fallback;

  String get _extension {
    final dot = path.lastIndexOf('.');
    return dot < 0 || dot < path.lastIndexOf('/')
        ? ''
        : path.substring(dot + 1);
  }

  /// Dokument z treścią (XHTML, HTML, SVG, DTBook).
  bool get isDocument => switch (mediaType) {
    'application/xhtml+xml' ||
    'text/html' ||
    'application/xml' ||
    'text/xml' ||
    'image/svg+xml' ||
    'application/x-dtbook+xml' => true,
    '' => const {'xhtml', 'html', 'htm', 'xml', 'svg'}.contains(_extension),
    _ => false,
  };

  /// Obraz rastrowy (w spine: książki z samymi obrazami, komiksy).
  bool get isImage => mediaType.isEmpty
      ? const {'png', 'jpg', 'jpeg', 'gif', 'webp', 'bmp'}.contains(_extension)
      : mediaType.startsWith('image/') && mediaType != 'image/svg+xml';
}

/// Pozycja spisu treści przed powiązaniem z blokami.
final class _TocEntry {
  _TocEntry(this.level, [this.href]);

  final int level;
  String? href;
  final StringBuffer title = StringBuffer();
  bool labelled = false;
}

final class _EpubReader {
  _EpubReader(this.zip);

  final DocZip zip;
  final DocBuilder builder = DocBuilder();
  late final XhtmlReader xhtml = XhtmlReader(builder, zip: zip);

  bool drm = false;
  String opfPath = '';
  String? title;
  String? coverId;
  String? spineToc;
  final Map<String, _Item> manifest = {};
  final List<_Item> manifestOrder = [];
  final List<String> spine = [];

  /// Spis treści i dokument, od którego liczone są jego odnośniki.
  final List<_TocEntry> toc = [];
  String tocPath = '';

  Iterable<DocDocument?> steps() sync* {
    try {
      yield* _scanPart('META-INF/encryption.xml', _encryption);
      if (drm) {
        yield DocDocument.failed(DocProblem.drm);
        return;
      }
      final opf = _rootfile();
      if (opf == null) {
        yield DocDocument.failed(DocProblem.corrupted);
        return;
      }
      opfPath = opf;
      yield* _scanPart(opf, _package);
    } on ZipLimitExceeded {
      yield DocDocument.failed(DocProblem.tooLarge);
      return;
    }
    final chapters = _chapters();
    if (chapters.isEmpty) {
      yield DocDocument.failed(DocProblem.corrupted);
      return;
    }
    yield null;
    try {
      yield* _readToc();
    } on ZipLimitExceeded {
      // Bez spisu: dalej i tak nic się nie rozpakuje, rozdziały to rozstrzygną.
      toc.clear();
    }
    _stylesheets();
    final rights = zip.has('META-INF/rights.xml');
    var readable = 0;
    var garbage = 0;
    try {
      _cover(chapters.first);
      for (final item in chapters) {
        builder
          ..pageBreak()
          ..anchor(item.path);
        if (item.isImage) {
          if (builder.acceptsImages) {
            builder.image(xhtml.zipImage(item.path));
          } else {
            builder.notices.add(DocNotice.imagesOmitted);
          }
          readable++;
        } else {
          final cached = _parts.remove(item.path);
          final scanner = cached == null
              ? zip.scan(item.path)
              : XmlScanner(cached);
          if (scanner != null) {
            yield* xhtml.read(scanner, item.path);
            if (xhtml.notMarkup) {
              garbage++;
              // Adobe ADEPT bez encryption.xml: zaszyfrowana treść.
              if (rights) break;
            } else if (xhtml.sawMarkup) {
              readable++;
            }
          }
        }
        yield null;
      }
    } on DocLimitReached {
      // Limit modelu: DocBuilder dodał już uwagę o przycięciu.
    } on ZipLimitExceeded {
      if (builder.blocks.isEmpty && !builder.inParagraph) {
        yield DocDocument.failed(DocProblem.tooLarge);
        return;
      }
      builder.notices.add(DocNotice.truncated);
      readable++;
    }
    if (rights && garbage > 0) {
      yield DocDocument.failed(DocProblem.drm);
      return;
    }
    if (readable == 0) {
      yield DocDocument.failed(DocProblem.corrupted);
      return;
    }
    yield _finish();
  }

  /// Arkusze CSS z archiwum (do 1 MB każdy, najwyżej 32): z nich tylko wyróżnienia klas.
  void _stylesheets() {
    var count = 0;
    for (final item in manifestOrder) {
      if (item.mediaType != 'text/css') continue;
      if (++count > 32) break;
      final bytes = zip.read(item.path, limit: 1 << 20);
      if (bytes == null) continue;
      xhtml.addStylesheet(utf8.decode(bytes, allowMalformed: true));
    }
  }

  /// Gotowy dokument: kotwice za końcem wskazują ostatni blok, spis treści z książki
  /// (bez niego: z nagłówków).
  DocDocument _finish() {
    final done = builder.finish(title: title, outline: const []);
    final last = done.blocks.length - 1;
    final anchors = builder.anchors;
    if (last < 0) {
      anchors.clear();
    } else {
      anchors.updateAll((_, v) => v > last ? last : v);
    }
    final outline = last < 0 ? null : _outline(anchors, last);
    if (outline != null) _promoteHeadings(done.blocks, outline);
    return DocDocument(
      blocks: done.blocks,
      title: done.title,
      notices: done.notices,
      anchors: anchors,
      outline: last < 0 ? const [] : outline,
    );
  }

  /// Akapit, do którego prowadzi pozycja spisu treści i który ma jej tytuł, staje się
  /// nagłówkiem jej poziomu: np. LibreOffice zapisuje nagłówki jako zwykłe akapity z
  /// klasą CSS (samą wielkością czcionki), więc bez tego książka nie miałaby nagłówków.
  static void _promoteHeadings(
    List<DocBlock> blocks,
    List<DocOutlineEntry> outline,
  ) {
    for (final entry in outline) {
      final block = blocks[entry.block];
      if (block is! DocParagraph || block.heading > 0 || block.isListItem) {
        continue;
      }
      if (collapseSpaces(block.text) != entry.title) continue;
      blocks[entry.block] = DocParagraph(
        block.runs,
        heading: math.min(entry.level + 1, 6),
        rtl: block.rtl,
        align: block.align,
        indent: block.indent,
      );
    }
  }

  /// Części przeczytane w całości. [DocZip] daje każdą część tylko raz, a dokument nav
  /// i pierwszy rozdział (szukanie okładki) wracają potem jako rozdziały.
  final Map<String, Uint8List> _parts = {};

  Uint8List? _part(String path) {
    final key = normalizeZipPath(path);
    final cached = _parts[key];
    if (cached != null) return cached;
    final data = zip.read(key);
    if (data != null) _parts[key] = data;
    return data;
  }

  /// Kroki przeglądania małej części [path] (czytanej w całości) z [handle] dla każdego
  /// elementu XML; nic, gdy części nie ma.
  Iterable<DocDocument?> _scanPart(
    String path,
    void Function(XmlScanner s, XmlToken token) handle,
  ) sync* {
    final data = _part(path);
    if (data == null) return;
    final s = XmlScanner(data);
    var count = 0;
    while (true) {
      final token = s.next();
      if (token == XmlToken.eof) return;
      handle(s, token);
      if (++count >= xhtmlTokensPerStep) {
        count = 0;
        yield null;
      }
    }
  }

  // DRM.

  void _encryption(XmlScanner s, XmlToken token) {
    if (token != XmlToken.start || !s.isNamed(_encryptionMethodName)) return;
    final algorithm = s.attribute(_algorithmName)?.trim() ?? '';
    if (algorithm.isNotEmpty && !_fontObfuscation.contains(algorithm)) {
      drm = true;
    }
  }

  // Kontener i pakiet.

  /// Ścieżka pliku OPF z `META-INF/container.xml` (pierwszy istniejący, najpierw typu
  /// OPF); null, gdy go nie ma.
  String? _rootfile() {
    final data = zip.read('META-INF/container.xml');
    if (data == null) return null;
    final s = XmlScanner(data);
    String? preferred;
    String? other;
    while (true) {
      final token = s.next();
      if (token == XmlToken.eof) break;
      if (token != XmlToken.start || !s.isNamed(_rootfileName)) continue;
      final fullPath = s.attribute(_fullPathName)?.trim() ?? '';
      if (fullPath.isEmpty) continue;
      final path = zipHrefTarget('', fullPath, zip)?.path;
      if (path == null || !zip.has(path)) continue;
      if (s.attribute(_mediaTypeName)?.trim() ==
          'application/oebps-package+xml') {
        preferred ??= path;
      } else {
        other ??= path;
      }
    }
    return preferred ?? other;
  }

  int _metadata = 0;
  StringBuffer? _titleText;
  int _titleDepth = 0;

  void _package(XmlScanner s, XmlToken token) {
    final titleText = _titleText;
    switch (token) {
      case XmlToken.text:
        titleText?.write(htmlTokenText(s));
      case XmlToken.end:
        if (titleText != null) {
          if (_titleDepth > 0) {
            _titleDepth--;
            return;
          }
          final value = collapseSpaces(titleText.toString());
          if (value.isNotEmpty) title = value;
          _titleText = null;
          return;
        }
        if (s.isNamed(_metadataName) && _metadata > 0) _metadata--;
      case XmlToken.start:
        if (titleText != null) {
          _titleDepth++;
          return;
        }
        switch (xmlLocalName(s)) {
          case 'metadata':
            _metadata++;
          case 'title' when _metadata > 0 && title == null:
            _titleText = StringBuffer();
            _titleDepth = 0;
          case 'meta':
            if (s.attribute(_nameName)?.trim() == 'cover') {
              coverId ??= s.attribute(_contentName)?.trim();
            }
          case 'item':
            _manifestItem(s);
          case 'itemref':
            final idref = s.attribute(_idrefName)?.trim() ?? '';
            if (idref.isNotEmpty) spine.add(idref);
          case 'spine':
            spineToc = s.attribute(_tocName)?.trim();
        }
      case XmlToken.eof:
        break;
    }
  }

  void _manifestItem(XmlScanner s) {
    final id = s.attribute(_idName)?.trim() ?? '';
    final href = s.attribute(_hrefName) ?? '';
    if (id.isEmpty || href.trim().isEmpty || manifest.containsKey(id)) return;
    final target = zipHrefTarget(opfPath, href, zip);
    // Zasób z sieci (epub 3 pozwala na zdalne multimedia): pomijany.
    if (target == null) return;
    final item = _Item(
      id: id,
      path: target.path,
      mediaType: s.attribute(_mediaTypeName)?.trim().toLowerCase() ?? '',
      properties: (s.attribute(_propertiesName) ?? '')
          .split(_spaces)
          .where((p) => p.isNotEmpty)
          .toList(),
      fallback: s.attribute(_fallbackName)?.trim(),
    );
    manifest[id] = item;
    manifestOrder.add(item);
  }

  /// Rozdziały do pokazania: spine (z zamiennikami `fallback` dla innych typów), bez
  /// powtórzeń i brakujących plików; bez spine: dokumenty w kolejności manifestu.
  List<_Item> _chapters() {
    final out = <_Item>[];
    final seen = <String>{};
    void add(_Item? first) {
      final visited = <String>{};
      var item = first;
      while (item != null && visited.add(item.id)) {
        if (item.isDocument || item.isImage) {
          if (zip.has(item.path) && seen.add(item.path)) out.add(item);
          return;
        }
        final fallback = item.fallback;
        item = fallback == null ? null : manifest[fallback];
      }
    }

    for (final idref in spine) {
      add(manifest[idref]);
    }
    if (out.isEmpty) {
      for (final item in manifestOrder) {
        if (item.isDocument) add(item);
      }
    }
    return out;
  }

  // Okładka.

  /// Okładka z manifestu (`cover-image` w epub 3, `<meta name="cover">` w epub 2), chyba
  /// że pierwszy rozdział już ją pokazuje.
  void _cover(_Item first) {
    final cover = _coverPath();
    if (cover == null || !zip.has(cover) || first.path == cover) return;
    if (first.isDocument && _shows(first.path, cover)) return;
    if (!builder.acceptsImages) return;
    builder.image(xhtml.zipImage(cover));
  }

  String? _coverPath() {
    for (final item in manifestOrder) {
      if (item.properties.contains('cover-image')) {
        return item.isImage ? item.path : null;
      }
    }
    final id = coverId;
    if (id == null || id.isEmpty) return null;
    final item = manifest[id];
    if (item != null) return item.isImage ? item.path : null;
    // Niektóre książki podają w `content` ścieżkę zamiast identyfikatora.
    final target = zipHrefTarget(opfPath, id, zip);
    return target != null && zip.has(target.path) ? target.path : null;
  }

  /// Czy początek dokumentu [path] pokazuje obraz [image].
  bool _shows(String path, String image) {
    final data = _part(path);
    if (data == null) return false;
    final s = XmlScanner(data);
    for (var i = 0; i < _coverScanTokens; i++) {
      final token = s.next();
      if (token == XmlToken.eof) return false;
      if (token != XmlToken.start) continue;
      final String? src;
      if (s.isNamed(_imgName)) {
        src = s.attribute(_srcName);
      } else if (s.isNamed(_imageName)) {
        src = s.attribute(_hrefName);
      } else if (s.isNamed(_objectName)) {
        src = s.attribute(_dataName);
      } else {
        continue;
      }
      if (src == null) continue;
      if (zipHrefTarget(path, src, zip)?.path == image) return true;
    }
    return false;
  }

  // Spis treści.

  Iterable<DocDocument?> _readToc() sync* {
    final nav = manifestOrder
        .where((i) => i.properties.contains('nav'))
        .firstOrNull;
    if (nav != null) {
      tocPath = nav.path;
      _requireToc = true;
      yield* _scanPart(nav.path, _nav);
      if (toc.isEmpty) {
        // Bez `epub:type="toc"`: pierwszy element nav.
        _requireToc = false;
        _navDepth = -1;
        yield* _scanPart(nav.path, _nav);
      }
      if (toc.isNotEmpty) return;
    }
    final ncx =
        manifest[spineToc ?? ''] ??
        manifestOrder
            .where((i) => i.mediaType == 'application/x-dtbncx+xml')
            .firstOrNull;
    if (ncx == null) return;
    tocPath = ncx.path;
    yield* _scanPart(ncx.path, _ncx);
  }

  bool _requireToc = true;

  /// Głębokość elementów w wybranym nav (-1: przed nim, -2: po nim).
  int _navDepth = -1;
  int _olDepth = 0;
  _TocEntry? _link;
  _TocEntry? _heading;
  int _spanDepth = 0;

  void _nav(XmlScanner s, XmlToken token) {
    if (_navDepth == -2) return;
    switch (token) {
      case XmlToken.start:
        if (_navDepth < 0) {
          if (s.isNamed(_navName) && (!_requireToc || _isTocNav(s))) {
            _navDepth = 1;
            _olDepth = 0;
            _link = null;
            _heading = null;
            _spanDepth = 0;
          }
          return;
        }
        _navDepth++;
        final level = math.min(math.max(0, _olDepth - 1), maxDocListLevel);
        if (s.isNamed(_olName)) {
          _olDepth++;
        } else if (s.isNamed(_aName) && _link == null) {
          final entry = _TocEntry(level, s.attribute(_hrefName) ?? '');
          _link = entry;
          if (_heading == null) toc.add(entry);
        } else if (s.isNamed(_spanName) && _link == null && _olDepth > 0) {
          if (_spanDepth++ == 0) {
            final entry = _TocEntry(level);
            _heading = entry;
            toc.add(entry);
          }
        }
      case XmlToken.end:
        if (_navDepth < 0) return;
        if (--_navDepth == 0) {
          _navDepth = -2;
          return;
        }
        if (s.isNamed(_olName)) {
          if (_olDepth > 0) _olDepth--;
        } else if (s.isNamed(_aName)) {
          _link = null;
        } else if (s.isNamed(_spanName) && _spanDepth > 0) {
          if (--_spanDepth == 0) _heading = null;
        }
      case XmlToken.text:
        (_heading ?? _link)?.title.write(htmlTokenText(s));
      case XmlToken.eof:
        break;
    }
  }

  static bool _isTocNav(XmlScanner s) {
    final type = s.attribute(_typeName, prefix: _epubName) ?? '';
    return type.split(_spaces).contains('toc') ||
        s.attribute(_roleName)?.trim() == 'doc-toc';
  }

  int _navMap = 0;
  final List<_TocEntry> _points = [];
  bool _label = false;

  void _ncx(XmlScanner s, XmlToken token) {
    switch (token) {
      case XmlToken.start:
        if (s.isNamed(_navMapName)) {
          _navMap++;
        } else if (_navMap == 0) {
          return;
        } else if (s.isNamed(_navPointName)) {
          final entry = _TocEntry(math.min(_points.length, maxDocListLevel));
          toc.add(entry);
          _points.add(entry);
        } else if (s.isNamed(_navLabelName)) {
          _label = _points.isNotEmpty;
        } else if (s.isNamed(_contentName) && _points.isNotEmpty) {
          _points.last.href ??= s.attribute(_srcName);
        }
      case XmlToken.end:
        if (s.isNamed(_navMapName)) {
          if (_navMap > 0) _navMap--;
        } else if (s.isNamed(_navPointName)) {
          if (_points.isNotEmpty) _points.removeLast();
        } else if (s.isNamed(_navLabelName)) {
          _label = false;
          if (_points.isNotEmpty) _points.last.labelled = true;
        } else if (_label && s.isNamed(_textName) && _points.isNotEmpty) {
          // Kolejne <text> to zwykle ten sam tytuł w innym języku.
          final last = _points.last;
          if (last.title.isNotEmpty) last.labelled = true;
        }
      case XmlToken.text:
        if (_label && _points.isNotEmpty && !_points.last.labelled) {
          _points.last.title.write(htmlTokenText(s));
        }
      case XmlToken.eof:
        break;
    }
  }

  /// Spis treści z numerami bloków: cel `rozdział#id`, a bez takiej kotwicy początek
  /// rozdziału; pozycja bez celu (nagłówek części w nav) prowadzi tam, gdzie następna.
  /// Null (spis z nagłówków), gdy książka nie ma spisu albo nic z niego nie trafia.
  List<DocOutlineEntry>? _outline(Map<String, int> anchors, int last) {
    if (toc.isEmpty) return null;
    final blocks = List<int?>.filled(toc.length, null);
    for (var i = 0; i < toc.length; i++) {
      final href = toc[i].href;
      if (href == null || href.trim().isEmpty) continue;
      final target = zipHrefTarget(tocPath, href, zip);
      if (target == null) continue;
      blocks[i] = target.fragment.isEmpty
          ? anchors[target.path]
          : anchors['${target.path}#${target.fragment}'] ??
                anchors[target.path];
    }
    int? next;
    for (var i = toc.length - 1; i >= 0; i--) {
      if (toc[i].href == null) {
        blocks[i] ??= next;
      } else {
        next = blocks[i] ?? next;
      }
    }
    final out = <DocOutlineEntry>[];
    for (var i = 0; i < toc.length; i++) {
      final block = blocks[i];
      if (block == null) continue;
      final title = collapseSpaces(toc[i].title.toString());
      if (title.isEmpty) continue;
      out.add(DocOutlineEntry(title, toc[i].level, math.min(block, last)));
    }
    return out.isEmpty ? null : out;
  }
}

/// Tekst ze zwiniętymi odstępami (jak HTML), bez odstępów na brzegach.
String collapseSpaces(String s) => s.replaceAll(_spaces, ' ').trim();

final _spaces = RegExp('[ \t\n\r\f]+');

final _encryptionMethodName = xmlName('EncryptionMethod');
final _algorithmName = xmlName('Algorithm');
final _rootfileName = xmlName('rootfile');
final _fullPathName = xmlName('full-path');
final _mediaTypeName = xmlName('media-type');
final _metadataName = xmlName('metadata');
final _nameName = xmlName('name');
final _contentName = xmlName('content');
final _idName = xmlName('id');
final _idrefName = xmlName('idref');
final _hrefName = xmlName('href');
final _srcName = xmlName('src');
final _dataName = xmlName('data');
final _propertiesName = xmlName('properties');
final _fallbackName = xmlName('fallback');
final _tocName = xmlName('toc');
final _imgName = xmlName('img');
final _imageName = xmlName('image');
final _objectName = xmlName('object');
final _navName = xmlName('nav');
final _olName = xmlName('ol');
final _aName = xmlName('a');
final _spanName = xmlName('span');
final _typeName = xmlName('type');
final _epubName = xmlName('epub');
final _roleName = xmlName('role');
final _navMapName = xmlName('navMap');
final _navPointName = xmlName('navPoint');
final _navLabelName = xmlName('navLabel');
final _textName = xmlName('text');
