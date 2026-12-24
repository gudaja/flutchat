import 'dart:math' as math;

import 'package:flutchat/src/preview/document/document_builder.dart';
import 'package:flutchat/src/preview/document/document_model.dart';
import 'package:flutchat/src/preview/document/document_zip.dart';
import 'package:flutchat/src/preview/presentation/slide_order.dart';
import 'package:flutchat/src/preview/presentation/xml_tree.dart';
import 'package:flutchat/src/preview/table/table_data.dart'
    show TableProblem, oleProblem;
import 'package:flutter/foundation.dart';

/// Najwięcej slajdów pokazanych w podglądzie; dalsze są pominięte z uwagą.
const maxPresentationSlides = kIsWeb ? 2000 : 10000;

/// Limit slajdów w użyciu (pptx i odp); testy podają mniejszy.
int presentationSlideLimit = maxPresentationSlides;

/// Najwięcej wierszy i serii tabeli danych wykresu.
const maxChartRows = 1000;
const maxChartSeries = 60;

/// Najwięcej punktów diagramu SmartArt.
const maxSmartArtPoints = 5000;

/// Kroki odczytu prezentacji pptx (także ppsx, pptm, potx): slajdy w kolejności
/// z `presentation.xml`, każdy z numerem, tytułem, treścią w kolejności czytania
/// i notatkami prelegenta. Makr nic nie uruchamia.
Iterable<DocDocument?> pptxSteps(Uint8List bytes) sync* {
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
    yield* _PptxReader(zip).steps();
  } on ZipLimitExceeded {
    yield DocDocument.failed(DocProblem.tooLarge);
  }
}

@immutable
final class _Rel {
  const _Rel(this.type, this.target, {required this.external});

  final String type;
  final String target;
  final bool external;
}

/// Własności poziomu tekstu (`a:lvlNpPr`, `a:pPr`); null: dziedziczone.
final class _Lvl {
  /// 0: bez znacznika, 1: znak, 2: numeracja.
  int? bullet;
  String? char;
  String? scheme;
  int startAt = 1;
  BulletFont? font;
  bool? rtl;
  bool? bold;
  bool? italic;
  bool? underline;
}

/// Symbol zastępczy w układzie albo wzorcu: rodzaj, numer, położenie i style poziomów.
final class _Ph {
  _Ph(this.type, this.idx, this.box, this.levels);

  final String type;
  final int? idx;
  final SlideBox? box;
  final List<_Lvl?> levels;
}

final class _Layout {
  _Layout(this.phs, this.master);

  final List<_Ph> phs;
  final String? master;
}

final class _Master {
  _Master(this.phs, this.title, this.body, this.other);

  final List<_Ph> phs;
  final List<_Lvl?> title;
  final List<_Lvl?> body;
  final List<_Lvl?> other;
}

/// Przekształcenie współrzędnych dzieci grupy na współrzędne slajdu.
@immutable
final class _Xf {
  const _Xf(this.ox, this.oy, this.sx, this.sy);

  static const identity = _Xf(0, 0, 1, 1);

  final double ox;
  final double oy;
  final double sx;
  final double sy;

  SlideBox apply(SlideBox b) =>
      (x: ox + sx * b.x, y: oy + sy * b.y, w: sx * b.w, h: sy * b.h);
}

/// Stan jednego slajdu: relacje części i to, co ze slajdu trafi do treści.
final class _Slide {
  _Slide(this.path, this.rels, this.layout, this.master);

  final String path;
  final Map<String, _Rel> rels;
  final _Layout? layout;
  final _Master? master;
  final List<SlideItem> items = [];
  XNode? title;
  List<List<_Lvl?>> titleChain = const [];
  SlideBox? titleBox;
  int order = 0;
}

final class _PptxReader {
  _PptxReader(this.zip);

  final DocZip zip;
  final DocBuilder b = DocBuilder();
  final XTreeBuilder _trees = XTreeBuilder();
  final Map<String, _Layout?> _layouts = {};
  final Map<String, _Master?> _masters = {};
  List<_Lvl?> _defaults = const [];

  Iterable<DocDocument?> steps() sync* {
    final root = _rels('');
    var main = 'ppt/presentation.xml';
    for (final rel in root.values) {
      if (rel.type.endsWith('/officeDocument') && !rel.external) {
        main = rel.target;
      }
    }
    final XNode? presentation;
    try {
      presentation = _tree(main);
    } on Exception catch (e) {
      if (e is! XmlTreeLimit && e is! XmlTreeBudget) rethrow;
      yield DocDocument.failed(DocProblem.tooLarge);
      return;
    }
    if (presentation == null || presentation.local != 'presentation') {
      yield DocDocument.failed(DocProblem.corrupted);
      return;
    }
    final rels = _rels(main);
    if (rels.values.any((r) => r.type.endsWith('/vbaProject'))) {
      b.notices.add(DocNotice.macros);
    }
    _defaults = _lstStyle(presentation.child('defaultTextStyle'));
    final slides = <String>[];
    for (final id
        in presentation.child('sldIdLst')?.elements('sldId') ??
            const <XNode>[]) {
      final rel = rels[id.attrNs('id')];
      if (rel == null || rel.external || !rel.type.endsWith('/slide')) {
        continue;
      }
      slides.add(rel.target);
    }
    yield null;
    final outline = <DocOutlineEntry>[];
    try {
      for (var i = 0; i < slides.length; i++) {
        if (i >= presentationSlideLimit) {
          b.notices.add(DocNotice.truncated);
          break;
        }
        try {
          _slide(slides[i], i + 1, outline);
        } on XmlTreeLimit {
          b.notices.add(DocNotice.truncated);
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
    yield b.finish(outline: outline);
  }

  // Części i relacje.

  XNode? _tree(String path) {
    final scanner = zip.scan(path);
    if (scanner == null) return null;
    _trees.resetCount();
    return _trees.parse(scanner);
  }

  /// Relacje części [part] (`''`: pakietu) z celami jako ścieżki w archiwum.
  Map<String, _Rel> _rels(String part) {
    final slash = part.lastIndexOf('/');
    final dir = slash < 0 ? '' : part.substring(0, slash + 1);
    final name = part.substring(slash + 1);
    final bytes = zip.read('${dir}_rels/$name.rels');
    final out = <String, _Rel>{};
    if (bytes == null) return out;
    final s = XmlScanner(bytes);
    final relName = xmlName('Relationship');
    final idName = xmlName('Id');
    final typeName = xmlName('Type');
    final targetName = xmlName('Target');
    final modeName = xmlName('TargetMode');
    while (true) {
      final token = s.next();
      if (token == XmlToken.eof) break;
      if (token != XmlToken.start || !s.isNamed(relName)) continue;
      final id = s.attribute(idName);
      final target = s.attribute(targetName);
      if (id == null || target == null) continue;
      final external = s.attribute(modeName)?.toLowerCase() == 'external';
      out[id] = _Rel(
        s.attribute(typeName) ?? '',
        external ? target : resolveZipPath(part, target),
        external: external,
      );
    }
    return out;
  }

  _Layout? _layout(String path) {
    if (_layouts.containsKey(path)) return _layouts[path];
    // Wpis przed odczytem: pętla w relacjach nie czyta tej samej części drugi raz.
    _layouts[path] = null;
    final tree = _tree(path);
    if (tree == null) return null;
    String? master;
    for (final rel in _rels(path).values) {
      if (rel.type.endsWith('/slideMaster') && !rel.external) {
        master = rel.target;
      }
    }
    return _layouts[path] = _Layout(_placeholders(tree), master);
  }

  _Master? _master(String? path) {
    if (path == null) return null;
    if (_masters.containsKey(path)) return _masters[path];
    _masters[path] = null;
    final tree = _tree(path);
    if (tree == null) return null;
    final styles = tree.child('txStyles');
    return _masters[path] = _Master(
      _placeholders(tree),
      _lstStyle(styles?.child('titleStyle')),
      _lstStyle(styles?.child('bodyStyle')),
      _lstStyle(styles?.child('otherStyle')),
    );
  }

  /// Symbole zastępcze układu albo wzorca (tylko położenie i style, bez tekstu: tekst
  /// zastępczy „Kliknij, aby dodać tytuł” nie trafia do treści).
  List<_Ph> _placeholders(XNode part) {
    final tree = part.path(const ['cSld', 'spTree']);
    if (tree == null) return const [];
    final out = <_Ph>[];
    for (final sp in tree.elements()) {
      final nv =
          sp.child('nvSpPr') ??
          sp.child('nvPicPr') ??
          sp.child('nvGraphicFramePr');
      final ph = nv?.path(const ['nvPr', 'ph']);
      if (ph == null) continue;
      out.add(
        _Ph(
          ph.attr('type') ?? 'body',
          ph.intAttr('idx'),
          _box(sp.child('spPr')?.child('xfrm') ?? sp.child('xfrm')),
          _lstStyle(sp.child('txBody')?.child('lstStyle')),
        ),
      );
    }
    return out;
  }

  // Style poziomów.

  static const _levelNames = [
    'lvl1pPr',
    'lvl2pPr',
    'lvl3pPr',
    'lvl4pPr',
    'lvl5pPr',
    'lvl6pPr',
    'lvl7pPr',
    'lvl8pPr',
    'lvl9pPr',
  ];

  List<_Lvl?> _lstStyle(XNode? list) {
    if (list == null) return const [];
    return [for (final name in _levelNames) _level(list.child(name))];
  }

  static bool? _flag(String? v) => switch (v) {
    '1' || 'true' || 'on' => true,
    '0' || 'false' || 'off' => false,
    _ => null,
  };

  /// Własności poziomu z `a:lvlNpPr` albo `a:pPr` (nowy obiekt za każdym razem, więc
  /// nic nie przechodzi na następny akapit).
  static _Lvl? _level(XNode? pPr) {
    if (pPr == null) return null;
    final l = _Lvl()..rtl = _flag(pPr.attr('rtl'));
    for (final c in pPr.elements()) {
      switch (c.local) {
        case 'buNone':
          l.bullet = 0;
        case 'buChar':
          l
            ..bullet = 1
            ..char = c.attr('char') ?? '•';
        case 'buBlip':
          l
            ..bullet = 1
            ..char = '•';
        case 'buAutoNum':
          l
            ..bullet = 2
            ..scheme = c.attr('type') ?? 'arabicPeriod'
            ..startAt = math.max(1, c.intAttr('startAt') ?? 1);
        case 'buFont':
          l.font = bulletFontOf(c.attr('typeface'));
        case 'buFontTx':
          l.font = BulletFont.text;
        case 'defRPr':
          l
            ..bold = _flag(c.attr('b'))
            ..italic = _flag(c.attr('i'))
            ..underline = switch (c.attr('u')) {
              null => null,
              'none' => false,
              _ => true,
            };
      }
    }
    return l;
  }

  // Slajd.

  void _slide(String path, int number, List<DocOutlineEntry> outline) {
    final tree = _tree(path);
    final rels = _rels(path);
    String? layoutPath;
    String? notesPath;
    for (final rel in rels.values) {
      if (rel.external) continue;
      if (rel.type.endsWith('/slideLayout')) layoutPath = rel.target;
      if (rel.type.endsWith('/notesSlide')) notesPath = rel.target;
    }
    final layout = layoutPath == null ? null : _layout(layoutPath);
    final slide = _Slide(path, rels, layout, _master(layout?.master));
    final hidden = tree?.attr('show') == '0' || tree?.attr('show') == 'false';
    final spTree = tree?.path(const ['cSld', 'spTree']);
    if (spTree != null) _walk(spTree, _Xf.identity, slide);
    final titleText = slide.title == null ? '' : _plain(slide.title!);
    final titled = titleText.trim().isNotEmpty;

    b
      ..endParagraph()
      ..anchor('slide:$path');
    outline.add(
      DocOutlineEntry(
        titleText.replaceAll(RegExp(r'\s+'), ' ').trim(),
        0,
        b.blocks.length,
      ),
    );
    b.topBlock(DocSlide(number, hidden: hidden, titled: titled));
    if (titled) {
      _paragraphs(slide.title!, slide.titleChain, slide, heading: true);
    }
    final rtl = spTree != null && _mostlyRtl(spTree);
    for (final item in readingOrder(slide.items, rtl: rtl)) {
      item.emit();
    }
    if (notesPath != null) _notes(notesPath);
  }

  /// Czy akapity slajdu są w większości od prawej do lewej.
  static bool _mostlyRtl(XNode spTree) {
    var rtl = 0;
    var all = 0;
    for (final p in spTree.findAll('p')) {
      final text = p.textOf('t');
      if (text.trim().isEmpty) continue;
      all++;
      final flag = _flag(p.child('pPr')?.attr('rtl'));
      if (flag ?? startsRtl(text)) rtl++;
    }
    return rtl * 2 > all;
  }

  /// Kształty drzewa [tree] (slajdu albo grupy) we współrzędnych slajdu.
  void _walk(XNode tree, _Xf xf, _Slide slide) {
    for (final node in tree.elements()) {
      switch (node.local) {
        case 'sp':
          _shape(node, xf, slide);
        case 'grpSp':
          // Grupa ukryta (okienko zaznaczenia) ukrywa wszystko w niej.
          final cNvPr = node.child('nvGrpSpPr')?.child('cNvPr');
          if (_flag(cNvPr?.attr('hidden')) ?? false) continue;
          final x = node.child('grpSpPr')?.child('xfrm');
          _walk(node, _groupXf(x, xf), slide);
        case 'graphicFrame':
          _graphicFrame(node, xf, slide);
        case 'pic':
          _picture(node, xf, slide);
        case 'AlternateContent':
          final choice = node.child('Choice') ?? node.child('Fallback');
          if (choice != null) _walk(choice, xf, slide);
      }
    }
  }

  static _Xf _groupXf(XNode? xfrm, _Xf parent) {
    if (xfrm == null) return parent;
    final off = xfrm.child('off');
    final ext = xfrm.child('ext');
    final chOff = xfrm.child('chOff');
    final chExt = xfrm.child('chExt');
    double v(XNode? n, String a) => double.tryParse(n?.attr(a) ?? '') ?? 0;
    final cx = v(ext, 'cx');
    final cy = v(ext, 'cy');
    final ccx = v(chExt, 'cx');
    final ccy = v(chExt, 'cy');
    final kx = ccx == 0 ? 1.0 : cx / ccx;
    final ky = ccy == 0 ? 1.0 : cy / ccy;
    final ox = v(off, 'x') - v(chOff, 'x') * kx;
    final oy = v(off, 'y') - v(chOff, 'y') * ky;
    return _Xf(
      parent.ox + parent.sx * ox,
      parent.oy + parent.sy * oy,
      parent.sx * kx,
      parent.sy * ky,
    );
  }

  static SlideBox? _box(XNode? xfrm) {
    if (xfrm == null) return null;
    final off = xfrm.child('off');
    final ext = xfrm.child('ext');
    if (off == null) return null;
    double v(XNode? n, String a) => double.tryParse(n?.attr(a) ?? '') ?? 0;
    return (x: v(off, 'x'), y: v(off, 'y'), w: v(ext, 'cx'), h: v(ext, 'cy'));
  }

  /// Symbol zastępczy układu pasujący do symbolu slajdu (po numerze, potem rodzaju).
  static _Ph? _match(List<_Ph> phs, String type, int? idx) {
    if (idx != null) {
      for (final p in phs) {
        if (p.idx == idx) return p;
      }
    }
    final kind = _phKind(type);
    for (final p in phs) {
      if (p.type == type) return p;
    }
    for (final p in phs) {
      if (_phKind(p.type) == kind) return p;
    }
    return null;
  }

  /// Rodzaj symbolu do dopasowania we wzorcu: tytuły, treść, reszta po nazwie.
  static String _phKind(String type) => switch (type) {
    'title' || 'ctrTitle' => 'title',
    'body' ||
    'obj' ||
    'subTitle' ||
    'tbl' ||
    'chart' ||
    'dgm' ||
    'media' ||
    'clipArt' ||
    'pic' => 'body',
    _ => type,
  };

  /// Symbole zastępcze, które nie są treścią slajdu (data, stopka, numer, obraz slajdu
  /// w notatkach).
  static const _skipped = {'dt', 'ftr', 'sldNum', 'hdr', 'sldImg'};

  void _shape(XNode sp, _Xf xf, _Slide slide) {
    final nv = sp.child('nvSpPr');
    if (_flag(nv?.child('cNvPr')?.attr('hidden')) ?? false) return;
    final ph = nv?.path(const ['nvPr', 'ph']);
    final type = ph == null ? null : (ph.attr('type') ?? 'body');
    if (type != null && _skipped.contains(type)) return;
    final body = sp.child('txBody');
    if (body == null || _plain(body).trim().isEmpty) return;
    final layoutPh = type == null || slide.layout == null
        ? null
        : _match(slide.layout!.phs, type, ph!.intAttr('idx'));
    final masterPh = type == null || slide.master == null
        ? null
        : _match(slide.master!.phs, layoutPh?.type ?? type, null);
    // `a:xfrm` bywa bez położenia (sam obrót): wtedy położenie z układu.
    final own = _box(sp.child('spPr')?.child('xfrm'));
    final box = own != null ? xf.apply(own) : layoutPh?.box ?? masterPh?.box;
    final master = slide.master;
    final category = type == null
        ? (master?.other ?? const <_Lvl?>[])
        : _phKind(type) == 'title'
        ? (master?.title ?? const <_Lvl?>[])
        : (master?.body ?? const <_Lvl?>[]);
    final chain = [
      _lstStyle(body.child('lstStyle')),
      layoutPh?.levels ?? const <_Lvl?>[],
      masterPh?.levels ?? const <_Lvl?>[],
      category,
      if (type == null) _defaults,
    ];
    if (type == 'title' || type == 'ctrTitle') {
      if (slide.title == null ||
          (box != null &&
              slide.titleBox != null &&
              box.y < slide.titleBox!.y)) {
        // Drugi tytuł (rzadko) zostaje zwykłą treścią.
        final previous = slide.title;
        if (previous != null) {
          final prevChain = slide.titleChain;
          slide.items.add(
            SlideItem(
              box: slide.titleBox,
              order: slide.order++,
              emit: () => _paragraphs(previous, prevChain, slide),
            ),
          );
        }
        slide
          ..title = body
          ..titleChain = chain
          ..titleBox = box;
        return;
      }
    }
    slide.items.add(
      SlideItem(
        box: box,
        order: slide.order++,
        emit: () => _paragraphs(body, chain, slide),
      ),
    );
  }

  void _picture(XNode pic, _Xf xf, _Slide slide) {
    final nv = pic.child('nvPicPr');
    final cNvPr = nv?.child('cNvPr');
    if (_flag(cNvPr?.attr('hidden')) ?? false) return;
    final alt = _alt(cNvPr);
    final nvPr = nv?.child('nvPr');
    final ph = nvPr?.child('ph');
    final own = _box(pic.child('spPr')?.child('xfrm'));
    SlideBox? box = own == null ? null : xf.apply(own);
    if (box == null && ph != null && slide.layout != null) {
      box = _match(
        slide.layout!.phs,
        ph.attr('type') ?? 'body',
        ph.intAttr('idx'),
      )?.box;
    }
    final media =
        nvPr != null &&
        (nvPr.child('videoFile') != null ||
            nvPr.child('audioFile') != null ||
            nvPr.child('quickTimeFile') != null ||
            nvPr.find('media') != null);
    final blip = pic.child('blipFill')?.child('blip');
    slide.items.add(
      SlideItem(
        box: box,
        order: slide.order++,
        emit: () {
          if (media) {
            b.topBlock(
              DocFrame(
                DocFrameKind.media,
                title: alt.isNotEmpty ? alt : (cNvPr?.attr('name') ?? ''),
              ),
            );
            return;
          }
          if (blip != null) b.image(_image(blip, alt, slide));
        },
      ),
    );
  }

  static String _alt(XNode? cNvPr) {
    final descr = cNvPr?.attr('descr')?.trim() ?? '';
    if (descr.isNotEmpty) return descr;
    return cNvPr?.attr('title')?.trim() ?? '';
  }

  DocImage _image(XNode blip, String alt, _Slide slide) {
    final embed = blip.attrNs('embed');
    final link = blip.attrNs('link');
    final rel = slide.rels[embed ?? link];
    if (rel == null) return DocImage(alt: alt, issue: DocImageIssue.missing);
    if (rel.external) {
      return DocImage(url: rel.target, alt: alt, issue: DocImageIssue.external);
    }
    return zip.image(rel.target, alt: alt);
  }

  void _graphicFrame(XNode frame, _Xf xf, _Slide slide) {
    final cNvPr = frame.child('nvGraphicFramePr')?.child('cNvPr');
    if (_flag(cNvPr?.attr('hidden')) ?? false) return;
    final own = _box(frame.child('xfrm'));
    final box = own == null ? null : xf.apply(own);
    final data = frame.child('graphic')?.child('graphicData');
    if (data == null) return;
    final uri = data.attr('uri') ?? '';
    final alt = _alt(cNvPr);
    void add(void Function() emit) =>
        slide.items.add(SlideItem(box: box, order: slide.order++, emit: emit));

    final table = data.child('tbl');
    if (table != null) {
      add(() => _table(table, slide));
      return;
    }
    if (uri.endsWith('/chart') || uri.endsWith('/chartex')) {
      final rel = slide.rels[data.child('chart')?.attrNs('id')];
      add(() => _chart(rel, alt, slide));
      return;
    }
    if (uri.endsWith('/diagram')) {
      final rel = slide.rels[data.child('relIds')?.attrNs('dm')];
      add(() => _smartArt(rel, slide));
      return;
    }
    // Obiekt osadzony (OLE): obraz zastępczy, gdy jest, inaczej ramka.
    final pic = data.find('pic');
    final ole = data.find('oleObj');
    add(() {
      final blip = pic?.child('blipFill')?.child('blip');
      if (blip != null) {
        b.image(
          _image(blip, alt.isNotEmpty ? alt : _alt(pic?.find('cNvPr')), slide),
        );
        return;
      }
      b.topBlock(
        DocFrame(
          DocFrameKind.embedded,
          title: alt.isNotEmpty ? alt : (ole?.attr('name') ?? ''),
        ),
      );
    });
  }

  // Tekst.

  /// Tekst akapitów elementu (do sprawdzenia, czy kształt ma treść).
  static String _plain(XNode body) {
    final out = StringBuffer();
    for (final p in body.elements('p')) {
      if (out.isNotEmpty) out.write('\n');
      for (final t in p.findAll('t')) {
        out.write(t.ownText);
      }
    }
    return out.toString();
  }

  /// Akapity treści kształtu. [chain] to style poziomów od najbliższego (kształt) do
  /// najdalszego (wzorzec, domyślne prezentacji). [heading]: tytuł slajdu jako jeden
  /// nagłówek (akapity tytułu w osobnych wierszach).
  void _paragraphs(
    XNode body,
    List<List<_Lvl?>> chain,
    _Slide? slide, {
    bool heading = false,
  }) {
    final numbering = SlideNumbering();
    var first = true;
    if (heading) b.startParagraph(heading: 2);
    for (final p in body.elements('p')) {
      final pPr = p.child('pPr');
      final level = (pPr?.intAttr('lvl') ?? 0).clamp(0, 8);
      final own = _level(pPr);
      final levels = [own, for (final c in chain) c.elementAtOrNull(level)];
      T? pick<T>(T? Function(_Lvl l) get) {
        for (final l in levels) {
          if (l == null) continue;
          final v = get(l);
          if (v != null) return v;
        }
        return null;
      }

      final text = p.findAll('t').map((t) => t.ownText).join();
      if (text.trim().isEmpty && p.find('m') == null) continue;
      final rtl = pick((l) => l.rtl) ?? startsRtl(text);
      final style = (
        bold: pick((l) => l.bold) ?? false,
        italic: pick((l) => l.italic) ?? false,
        underline: pick((l) => l.underline) ?? false,
      );
      if (heading) {
        if (!first) b.text('\n');
        first = false;
        _runs(p, style, slide);
        continue;
      }
      _Lvl? bulletLevel;
      for (final l in levels) {
        if (l?.bullet != null) {
          bulletLevel = l;
          break;
        }
      }
      final bullet = bulletLevel?.bullet ?? 0;
      final n = numbering.next(
        level,
        bullet == 2 ? bulletLevel!.scheme : null,
        bulletLevel?.startAt ?? 1,
      );
      final label = switch (bullet) {
        1 => bulletLabel(
          bulletLevel!.char ?? '•',
          font: pick((l) => l.font) ?? BulletFont.text,
        ),
        2 => autoNumberLabel(bulletLevel!.scheme!, n!),
        _ => null,
      };
      b.startParagraph(
        listLevel: label == null ? -1 : level,
        listLabel: label,
        indent: label == null ? level : 0,
        rtl: rtl,
      );
      _runs(p, style, slide);
      b.endParagraph();
    }
    if (heading) b.endParagraph();
  }

  /// Odcinki akapitu `a:p` z wyróżnieniami i linkami. [inherited]: wyróżnienia
  /// z poziomu (każdy odcinek może je zmienić u siebie).
  void _runs(
    XNode p,
    ({bool bold, bool italic, bool underline}) inherited,
    _Slide? slide,
  ) {
    for (final r in p.elements()) {
      switch (r.local) {
        case 'r' || 'fld':
          final text = r.child('t')?.ownText ?? '';
          if (text.isEmpty) continue;
          final rPr = r.child('rPr');
          var style = 0;
          if (_flag(rPr?.attr('b')) ?? inherited.bold) style |= DocStyle.bold;
          if (_flag(rPr?.attr('i')) ?? inherited.italic) {
            style |= DocStyle.italic;
          }
          final u = rPr?.attr('u');
          if (u == null ? inherited.underline : u != 'none') {
            style |= DocStyle.underline;
          }
          final strike = rPr?.attr('strike');
          if (strike != null && strike != 'noStrike') style |= DocStyle.strike;
          final baseline = int.tryParse(rPr?.attr('baseline') ?? '') ?? 0;
          if (baseline > 0) style |= DocStyle.superscript;
          if (baseline < 0) style |= DocStyle.subscript;
          b.text(
            text.replaceAll('\u000B', '\n'),
            style: style,
            link: _link(rPr?.child('hlinkClick'), slide),
          );
        case 'br':
          b.text('\n');
        case 'AlternateContent':
          final choice = r.child('Choice') ?? r.child('Fallback');
          if (choice != null) _runs(choice, inherited, slide);
        case 'm':
          // Wzór (a14:m): sam tekst kursywą.
          final math = r.textOf('t');
          if (math.isNotEmpty) {
            b.notices.add(DocNotice.equations);
            b.text(math, style: DocStyle.italic);
          }
      }
    }
  }

  /// Cel linku: adres w sieci albo skok do slajdu (`#slide:ścieżka`). Inne działania
  /// (program, makro, następny slajd) nie są linkami.
  static String? _link(XNode? click, _Slide? slide) {
    if (click == null || slide == null) return null;
    final rel = slide.rels[click.attrNs('id')];
    final action = click.attr('action') ?? '';
    if (action.startsWith('ppaction://hlinksldjump')) {
      return rel == null || rel.external ? null : '#slide:${rel.target}';
    }
    if (action.isNotEmpty || rel == null || !rel.external) return null;
    final scheme = Uri.tryParse(rel.target)?.scheme.toLowerCase();
    return scheme == 'http' || scheme == 'https' || scheme == 'mailto'
        ? rel.target
        : null;
  }

  // Tabele, wykresy, SmartArt.

  void _table(XNode table, _Slide slide) {
    final props = table.child('tblPr');
    final firstRow = _flag(props?.attr('firstRow')) ?? false;
    b.startTable(rtl: _flag(props?.attr('rtl')) ?? false);
    var row = 0;
    for (final tr in table.elements('tr')) {
      b.startRow(header: firstRow && row == 0);
      for (final tc in tr.elements('tc')) {
        if (_flag(tc.attr('hMerge')) ?? false) continue;
        if (_flag(tc.attr('vMerge')) ?? false) continue;
        b.startCell(
          colSpan: math.max(1, tc.intAttr('gridSpan') ?? 1),
          rowSpan: math.max(1, tc.intAttr('rowSpan') ?? 1),
        );
        final body = tc.child('txBody');
        if (body != null) {
          _paragraphs(body, [
            _lstStyle(body.child('lstStyle')),
            slide.master?.other ?? const <_Lvl?>[],
            _defaults,
          ], slide);
        }
        b.endCell();
      }
      b.endRow();
      row++;
    }
    b.endTable();
  }

  /// Wykres: tytuł i dane z pamięci podręcznej wykresu jako tabela; bez danych ramka.
  void _chart(_Rel? rel, String alt, _Slide slide) {
    final XNode? tree;
    try {
      tree = rel == null || rel.external ? null : _tree(rel.target);
    } on XmlTreeLimit {
      b.topBlock(DocFrame(DocFrameKind.chart, title: alt));
      return;
    }
    final chart = tree?.child('chart');
    var title = chart?.child('title')?.textOf('t').trim() ?? '';
    if (title.isEmpty) title = alt;
    final series =
        <({String name, Map<int, String> cats, Map<int, String> vals})>[];
    for (final ser
        in chart?.child('plotArea')?.findAll('ser') ?? const <XNode>[]) {
      if (series.length >= maxChartSeries) break;
      final name = ser.child('tx')?.textOf('v').trim() ?? '';
      final cats = _points(ser.child('cat') ?? ser.child('xVal'));
      final vals = _points(ser.child('val') ?? ser.child('yVal'));
      if (vals.isEmpty && cats.isEmpty) continue;
      series.add((name: name, cats: cats, vals: vals));
    }
    if (series.isEmpty) {
      b.topBlock(DocFrame(DocFrameKind.chart, title: title));
      return;
    }
    b.topBlock(DocFrame(DocFrameKind.chart, title: title, hasData: true));
    var rows = 0;
    for (final s in series) {
      for (final k in [...s.cats.keys, ...s.vals.keys]) {
        rows = math.max(rows, k + 1);
      }
    }
    rows = math.min(rows, maxChartRows);
    b
      ..startTable()
      ..startRow(header: true)
      ..startCell()
      ..endCell();
    for (final s in series) {
      b
        ..startCell()
        ..text(s.name)
        ..endCell();
    }
    b.endRow();
    for (var r = 0; r < rows; r++) {
      b
        ..startRow()
        ..startCell();
      var category = '';
      for (final s in series) {
        category = s.cats[r] ?? '';
        if (category.isNotEmpty) break;
      }
      b
        ..text(category.isEmpty ? '${r + 1}' : category)
        ..endCell();
      for (final s in series) {
        b
          ..startCell()
          ..text(s.vals[r] ?? '')
          ..endCell();
      }
      b.endRow();
    }
    b.endTable();
  }

  /// Punkty pamięci podręcznej (`c:strCache`, `c:numCache`, `c:multiLvlStrCache`):
  /// numer punktu → tekst.
  static Map<int, String> _points(XNode? ref) {
    final out = <int, String>{};
    if (ref == null) return out;
    for (final pt in ref.findAll('pt')) {
      final idx = pt.intAttr('idx');
      if (idx == null || idx < 0 || idx >= maxChartRows) continue;
      final v = pt.child('v')?.ownText.trim() ?? '';
      // Kategorie wielopoziomowe: pierwszy poziom wygrywa.
      out.putIfAbsent(idx, () => v);
    }
    return out;
  }

  /// SmartArt: tekst punktów z części danych, w hierarchii połączeń „rodzic–dziecko”.
  void _smartArt(_Rel? rel, _Slide slide) {
    final XNode? tree;
    try {
      tree = rel == null || rel.external ? null : _tree(rel.target);
    } on XmlTreeLimit {
      return;
    }
    if (tree == null) return;
    final points = <String, XNode>{};
    final order = <String>[];
    String? root;
    for (final pt in tree.child('ptLst')?.elements('pt') ?? const <XNode>[]) {
      if (points.length >= maxSmartArtPoints) break;
      final id = pt.attr('modelId');
      if (id == null || points.containsKey(id)) continue;
      final type = pt.attr('type') ?? 'node';
      if (type == 'doc') root ??= id;
      if (type != 'node' && type != 'asst' && type != 'doc') continue;
      points[id] = pt;
      order.add(id);
    }
    final children = <String, List<(int, String)>>{};
    for (final cxn
        in tree.child('cxnLst')?.elements('cxn') ?? const <XNode>[]) {
      final type = cxn.attr('type') ?? 'parOf';
      if (type != 'parOf') continue;
      final src = cxn.attr('srcId');
      final dest = cxn.attr('destId');
      if (src == null || dest == null || !points.containsKey(dest)) continue;
      (children[src] ??= []).add((cxn.intAttr('srcOrd') ?? 0, dest));
    }
    final visited = <String>{};
    final sequence = <(String, int)>[];
    if (root != null) {
      // W głąb bez rekurencji; odwiedzony punkt nie wraca (pętla w połączeniach).
      final stack = <(String, int)>[(root, -1)];
      while (stack.isNotEmpty) {
        final (id, depth) = stack.removeLast();
        if (!visited.add(id)) continue;
        if (depth >= 0) sequence.add((id, depth));
        final kids = [...?children[id]]..sort((a, b) => a.$1.compareTo(b.$1));
        for (var i = kids.length - 1; i >= 0; i--) {
          stack.add((kids[i].$2, depth + 1));
        }
      }
    }
    // Punkty bez połączeń (albo plik bez nich): po kolei, na pierwszym poziomie.
    for (final id in order) {
      if (!visited.contains(id) && id != root) sequence.add((id, 0));
    }
    for (final (id, depth) in sequence) {
      final body = points[id]?.child('t');
      if (body == null || _plain(body).trim().isEmpty) continue;
      for (final p in body.elements('p')) {
        if (p.findAll('t').map((t) => t.ownText).join().trim().isEmpty) {
          continue;
        }
        b.startParagraph(listLevel: math.min(depth, 8), listLabel: '•');
        _runs(p, (bold: false, italic: false, underline: false), slide);
        b.endParagraph();
      }
    }
  }

  // Notatki prelegenta.

  void _notes(String path) {
    final XNode? tree;
    try {
      tree = _tree(path);
    } on XmlTreeLimit {
      return;
    }
    final spTree = tree?.path(const ['cSld', 'spTree']);
    if (spTree == null) return;
    final rels = _rels(path);
    final context = _Slide(path, rels, null, null);
    // Symbol notatek i każde inne pole z tekstem (pole tekstowe dodane na stronie
    // notatek), bez obrazu slajdu, nagłówka, stopki, daty i numeru.
    final bodies = <XNode>[];
    for (final sp in spTree.findAll('sp')) {
      final nv = sp.child('nvSpPr');
      if (_flag(nv?.child('cNvPr')?.attr('hidden')) ?? false) continue;
      final ph = nv?.path(const ['nvPr', 'ph']);
      if (ph != null && _skipped.contains(ph.attr('type') ?? 'body')) continue;
      final body = sp.child('txBody');
      if (body != null && _plain(body).trim().isNotEmpty) bodies.add(body);
    }
    if (bodies.isEmpty) return;
    b.startSpeakerNotes();
    for (final body in bodies) {
      _paragraphs(body, [_lstStyle(body.child('lstStyle'))], context);
    }
    b.endNote();
  }
}
