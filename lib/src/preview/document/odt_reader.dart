import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutchat/src/preview/document/document_builder.dart';
import 'package:flutchat/src/preview/document/document_model.dart';
import 'package:flutchat/src/preview/document/document_zip.dart';

/// Kroki odczytu odt (także ott): `content.xml` czytany kawałkami, style automatyczne
/// i nazwane z dziedziczeniem, listy zagnieżdżone, tabele z powtórzeniami, ramki
/// z obrazami i polami tekstowymi, przypisy, zmiany śledzone.
Iterable<DocDocument?> odtSteps(Uint8List bytes) sync* {
  final zip = DocZip.open(bytes);
  if (zip == null) {
    yield DocDocument.failed(DocProblem.corrupted);
    return;
  }
  try {
    yield* _OdtReader(zip).steps();
  } on ZipLimitExceeded {
    yield DocDocument.failed(DocProblem.tooLarge);
  }
}

final _style = xmlName('style');
final _defaultStyle = xmlName('default-style');
final _paragraphProps = xmlName('paragraph-properties');
final _textProps = xmlName('text-properties');
final _listStyle = xmlName('list-style');
final _outlineStyle = xmlName('outline-style');
final _levelNumber = xmlName('list-level-style-number');
final _levelBullet = xmlName('list-level-style-bullet');
final _levelImage = xmlName('list-level-style-image');
final _outlineLevelStyle = xmlName('outline-level-style');
final _fontFace = xmlName('font-face');
final _encryptionData = xmlName('encryption-data');
final _title = xmlName('title');
final _text = xmlName('text');
final _h = xmlName('h');
final _p = xmlName('p');
final _span = xmlName('span');
final _a = xmlName('a');
final _s = xmlName('s');
final _tab = xmlName('tab');
final _lineBreak = xmlName('line-break');
final _list = xmlName('list');
final _listItem = xmlName('list-item');
final _listHeader = xmlName('list-header');
final _note = xmlName('note');
final _noteCitation = xmlName('note-citation');
final _noteBody = xmlName('note-body');
final _bookmark = xmlName('bookmark');
final _bookmarkStart = xmlName('bookmark-start');
final _frame = xmlName('frame');
final _image = xmlName('image');
final _binaryData = xmlName('binary-data');
final _desc = xmlName('desc');
final _textBox = xmlName('text-box');
final _table = xmlName('table');
final _tableRow = xmlName('table-row');
final _tableCell = xmlName('table-cell');
final _coveredCell = xmlName('covered-table-cell');
final _headerRows = xmlName('table-header-rows');
final _trackedChanges = xmlName('tracked-changes');
final _deletion = xmlName('deletion');
final _annotation = xmlName('annotation');
final _softPageBreak = xmlName('soft-page-break');
final _sequenceDecls = xmlName('sequence-decls');
final _variableDecls = xmlName('variable-decls');
final _userFieldDecls = xmlName('user-field-decls');
final _forms = xmlName('forms');
final _scripts = xmlName('scripts');
final _tableColumn = xmlName('table-column');
final _tableColumns = xmlName('table-columns');
final _changeInfo = xmlName('change-info');
final _ruby = xmlName('ruby-text');
final _office = xmlName('office');
final _svg = xmlName('svg');
final _draw = xmlName('draw');

// Atrybuty.
final _name = xmlName('name');
final _family = xmlName('family');
final _parentStyleName = xmlName('parent-style-name');
final _styleName = xmlName('style-name');
final _listStyleName = xmlName('list-style-name');
final _defaultOutlineLevel = xmlName('default-outline-level');
final _outlineLevel = xmlName('outline-level');
final _fontWeight = xmlName('font-weight');
final _fontStyle = xmlName('font-style');
final _underlineStyle = xmlName('text-underline-style');
final _lineThroughStyle = xmlName('text-line-through-style');
final _textPosition = xmlName('text-position');
final _fontName = xmlName('font-name');
final _fontPitch = xmlName('font-pitch');
final _fontFamily = xmlName('font-family');
final _textAlign = xmlName('text-align');
final _writingMode = xmlName('writing-mode');
final _marginLeft = xmlName('margin-left');
final _breakBefore = xmlName('break-before');
final _level = xmlName('level');
final _numFormat = xmlName('num-format');
final _numPrefix = xmlName('num-prefix');
final _numSuffix = xmlName('num-suffix');
final _displayLevels = xmlName('display-levels');
final _startValue = xmlName('start-value');
final _bulletChar = xmlName('bullet-char');
final _continueNumbering = xmlName('continue-numbering');
final _continueList = xmlName('continue-list');
final _id = xmlName('id');
final _href = xmlName('href');
final _c = xmlName('c');
final _noteClass = xmlName('note-class');
final _columnsSpanned = xmlName('number-columns-spanned');
final _rowsSpanned = xmlName('number-rows-spanned');
final _columnsRepeated = xmlName('number-columns-repeated');
final _rowsRepeated = xmlName('number-rows-repeated');
final _isListHeader = xmlName('is-list-header');

/// Styl odt (null: dziedziczone z rodzica).
final class _OStyle {
  String? parent;
  int? outline;
  String? listStyle;
  bool? bold;
  bool? italic;
  bool? underline;
  bool? strike;
  bool? sup;
  bool? sub;
  bool? code;
  DocAlign? align;
  bool? rtl;
  int? indent;
  bool breakBefore = false;
}

/// Poziom stylu listy.
final class _OLevel {
  DocNumberFormat format = DocNumberFormat.decimal;
  String prefix = '';
  String suffix = '';
  int display = 1;
  int start = 1;
  String? bullet;
}

typedef _OListStyle = Map<int, _OLevel>;

/// Style z `styles.xml` (nazwane i automatyczne) i `content.xml` (automatyczne).
final class _OStyles {
  /// Style po rodzinie i nazwie: najpierw automatyczne treści, potem nazwane.
  final Map<String, _OStyle> paragraph = {};
  final Map<String, _OStyle> text = {};
  final Map<String, _OListStyle> lists = {};
  _OListStyle outline = {};
  final Set<String> monoFonts = {};
  _OStyle? defaultParagraph;

  /// Czyta style z [bytes] do tego zbioru; style już znane (automatyczne treści czytane
  /// najpierw) mają pierwszeństwo.
  void parse(Uint8List? bytes, {bool stopAtBody = false}) {
    if (bytes == null) return;
    parseScanner(XmlScanner(bytes), stopAtBody: stopAtBody);
  }

  /// Jak [parse], ale z czytnika (duży `content.xml` czytany kawałkami).
  void parseScanner(XmlScanner s, {bool stopAtBody = false}) {
    _OStyle? style;
    _OListStyle? list;
    var styleDepth = -1;
    var listDepth = -1;
    var depth = 0;
    while (true) {
      final token = s.next();
      if (token == XmlToken.eof) break;
      if (token == XmlToken.end) {
        depth--;
        if (depth == styleDepth) {
          style = null;
          styleDepth = -1;
        }
        if (depth == listDepth) {
          list = null;
          listDepth = -1;
        }
        continue;
      }
      if (token != XmlToken.start) continue;
      if (stopAtBody && s.isNamed(xmlName('body'))) break;
      if (s.isNamed(_style) || s.isNamed(_defaultStyle)) {
        final family = s.attribute(_family);
        final name = s.attribute(_name);
        final fresh = _OStyle()
          ..parent = s.attribute(_parentStyleName)
          ..outline = s.intAttribute(_defaultOutlineLevel)
          ..listStyle = s.attribute(_listStyleName);
        if (s.isNamed(_defaultStyle)) {
          if (family == 'paragraph') defaultParagraph ??= fresh;
        } else if (name != null && family == 'paragraph') {
          paragraph.putIfAbsent(name, () => fresh);
        } else if (name != null && family == 'text') {
          text.putIfAbsent(name, () => fresh);
        }
        style = fresh;
        styleDepth = depth;
      } else if (style != null && s.isNamed(_textProps)) {
        _readTextProps(s, style);
      } else if (style != null && s.isNamed(_paragraphProps)) {
        final align = s.attribute(_textAlign);
        if (align != null) {
          style.align = switch (align) {
            'center' => DocAlign.center,
            'end' || 'right' => DocAlign.end,
            'justify' => DocAlign.justify,
            _ => DocAlign.start,
          };
        }
        final mode = s.attribute(_writingMode);
        if (mode != null && mode != 'page') {
          style.rtl = mode.startsWith('rl');
        }
        final margin = _inches(s.attribute(_marginLeft));
        if (margin != null) style.indent = (margin / 0.5).round();
        if (s.attribute(_breakBefore) == 'page') style.breakBefore = true;
      } else if (s.isNamed(_listStyle) || s.isNamed(_outlineStyle)) {
        final fresh = <int, _OLevel>{};
        if (s.isNamed(_outlineStyle)) {
          if (outline.isEmpty) outline = fresh;
        } else {
          final name = s.attribute(_name);
          if (name != null) lists.putIfAbsent(name, () => fresh);
        }
        list = fresh;
        listDepth = depth;
      } else if (list != null &&
          (s.isNamed(_levelNumber) ||
              s.isNamed(_levelBullet) ||
              s.isNamed(_levelImage) ||
              s.isNamed(_outlineLevelStyle))) {
        final level = s.intAttribute(_level) ?? 1;
        final l = _OLevel()
          ..prefix = s.attribute(_numPrefix) ?? ''
          ..suffix = s.attribute(_numSuffix) ?? ''
          ..display = s.intAttribute(_displayLevels) ?? 1
          ..start = s.intAttribute(_startValue) ?? 1;
        if (s.isNamed(_levelBullet)) {
          l.bullet = s.attribute(_bulletChar) ?? '•';
          l.format = DocNumberFormat.bullet;
        } else if (s.isNamed(_levelImage)) {
          l
            ..bullet = '•'
            ..format = DocNumberFormat.bullet;
        } else {
          l.format = _numFormat2(s.attribute(_numFormat));
        }
        list.putIfAbsent(level, () => l);
      } else if (s.isNamed(_fontFace)) {
        final name = s.attribute(_name);
        final family = s.attribute(_fontFamily)?.replaceAll("'", '');
        if (s.attribute(_fontPitch) == 'fixed' ||
            _isMono(family) ||
            _isMono(name)) {
          if (name != null) monoFonts.add(name);
        }
      }
      if (!s.selfClosing) {
        depth++;
      } else {
        s.next();
      }
    }
  }

  void _readTextProps(XmlScanner s, _OStyle style) {
    final weight = s.attribute(_fontWeight);
    if (weight != null) {
      style.bold = weight == 'bold' || (int.tryParse(weight) ?? 400) >= 600;
    }
    final italic = s.attribute(_fontStyle);
    if (italic != null) style.italic = italic != 'normal';
    final underline = s.attribute(_underlineStyle);
    if (underline != null) style.underline = underline != 'none';
    final strike = s.attribute(_lineThroughStyle);
    if (strike != null) style.strike = strike != 'none';
    final position = s.attribute(_textPosition);
    if (position != null) {
      final first = position.trim().split(RegExp(r'\s+')).first;
      final percent = double.tryParse(first.replaceAll('%', ''));
      style
        ..sup = first == 'super' || (percent != null && percent > 0)
        ..sub = first == 'sub' || (percent != null && percent < 0);
    }
    final font = s.attribute(_fontName);
    if (font != null) style.code = monoFonts.contains(font) || _isMono(font);
  }

  final Map<String, _OStyle> _resolvedP = {};
  final Map<String, _OStyle> _resolvedT = {};

  /// Styl akapitu [name] z dziedziczeniem (domyślny styl na dole łańcucha).
  _OStyle resolveParagraph(String? name) =>
      _resolvedP.putIfAbsent(name ?? '', () {
        final chain = <_OStyle>[];
        var current = name == null ? null : paragraph[name];
        final seen = <String>{};
        var key = name;
        while (current != null &&
            key != null &&
            seen.add(key) &&
            chain.length < 32) {
          chain.add(current);
          key = current.parent;
          current = key == null ? null : paragraph[key];
        }
        final out = _OStyle();
        for (final style in [?defaultParagraph, ...chain.reversed]) {
          _merge(out, style);
        }
        return out;
      });

  _OStyle resolveText(String? name) => _resolvedT.putIfAbsent(name ?? '', () {
    final chain = <_OStyle>[];
    var current = name == null ? null : text[name];
    final seen = <String>{};
    var key = name;
    while (current != null &&
        key != null &&
        seen.add(key) &&
        chain.length < 32) {
      chain.add(current);
      key = current.parent;
      current = key == null ? null : text[key];
    }
    final out = _OStyle();
    for (final style in chain.reversed) {
      _merge(out, style);
    }
    return out;
  });

  static void _merge(_OStyle out, _OStyle s) {
    out
      ..outline = s.outline ?? out.outline
      ..listStyle = s.listStyle ?? out.listStyle
      ..bold = s.bold ?? out.bold
      ..italic = s.italic ?? out.italic
      ..underline = s.underline ?? out.underline
      ..strike = s.strike ?? out.strike
      ..sup = s.sup ?? out.sup
      ..sub = s.sub ?? out.sub
      ..code = s.code ?? out.code
      ..align = s.align ?? out.align
      ..rtl = s.rtl ?? out.rtl
      ..indent = s.indent ?? out.indent
      ..breakBefore = s.breakBefore || out.breakBefore;
  }
}

bool _isMono(String? font) {
  if (font == null) return false;
  final f = font.toLowerCase();
  return f.contains('mono') ||
      f.contains('courier') ||
      f.contains('consolas') ||
      f.contains('code');
}

DocNumberFormat _numFormat2(String? format) => switch (format) {
  'a' => DocNumberFormat.lowerLetter,
  'A' => DocNumberFormat.upperLetter,
  'i' => DocNumberFormat.lowerRoman,
  'I' => DocNumberFormat.upperRoman,
  '' || null => DocNumberFormat.none,
  _ => DocNumberFormat.decimal,
};

/// Długość z jednostką (cm, mm, in, pt, pc, px) w calach; null, gdy nie da się odczytać.
double? _inches(String? value) {
  if (value == null) return null;
  final m = RegExp(r'^(-?[0-9.]+)\s*(cm|mm|in|pt|pc|px)?$')
      .firstMatch(value.trim());
  if (m == null) return null;
  final n = double.tryParse(m.group(1)!);
  if (n == null) return null;
  return switch (m.group(2)) {
    'cm' => n / 2.54,
    'mm' => n / 25.4,
    'in' => n,
    'pt' => n / 72,
    'pc' => n / 6,
    'px' => n / 96,
    _ => null,
  };
}

/// Lista w trakcie czytania: styl i liczniki poziomów (wspólne dla list zagnieżdżonych
/// i list kontynuowanych).
final class _ListInstance {
  _ListInstance(this.style);

  String? style;
  final List<int> counters = List.filled(10, 0);
}

final class _ListFrame {
  _ListFrame(this.instance, this.level);

  final _ListInstance instance;
  final int level;
  bool header = false;
  int? startValue;
  bool labelUsed = false;
}

/// Akapit w czytniku.
final class _OPara {
  _OPara(this.builder);

  final DocBuilder builder;
  bool opened = false;
  bool continuation = false;
  int heading = 0;
  String? label;
  int listLevel = -1;
  bool rtl = false;
  DocAlign align = DocAlign.start;
  int indent = 0;
  int style = 0;

  /// Ile odcinków (`text:span`) i linków było otwartych przed tym akapitem: te należą
  /// do akapitu zewnętrznego (przypis albo pole tekstowe w pogrubionym fragmencie nie
  /// jest przez to pogrubione).
  int spanBase = 0;
  int linkBase = 0;

  /// Ostatni znak był odstępem (zwijanie odstępów jak w ODF).
  bool space = true;
}

/// Ramka: obrazy (pierwszy, który da się narysować) i opis.
final class _Frame {
  final List<String> hrefs = [];
  Uint8List? binary;
  final StringBuffer alt = StringBuffer();
  int altDepth = -1;
}

/// Tabela w czytniku: powtórzenia.
final class _OTable {
  bool header = false;
  int headerDepth = -1;
  final List<int> rowRepeats = [];
  final List<int> cellRepeats = [];
}

final class _OdtReader {
  _OdtReader(this.zip);

  final DocZip zip;
  final DocBuilder main = DocBuilder();
  final _OStyles styles = _OStyles();
  final Map<String, _ListInstance> _listsById = {};
  final Map<String, _ListInstance> _lastListByStyle = {};
  final List<int> _outlineCounters = List.filled(10, 0);
  int _noteCount = 0;
  int _endnoteCount = 0;

  Iterable<DocDocument?> steps() sync* {
    if (_encrypted()) {
      yield DocDocument.failed(DocProblem.encrypted);
      return;
    }
    final content = zip.read('content.xml', limit: 4 << 20);
    // Style automatyczne treści najpierw (pierwszeństwo), potem styles.xml.
    if (content != null) {
      styles.parse(content, stopAtBody: true);
    } else {
      // Duża treść: style automatyczne z jej początku czyta osobne przejście.
      final head = zip.scan('content.xml');
      if (head == null) {
        yield DocDocument.failed(DocProblem.corrupted);
        return;
      }
      styles.parseScanner(head, stopAtBody: true);
    }
    styles.parse(zip.read('styles.xml'));
    final title = _metaTitle();
    yield null;
    final scanner = content != null
        ? XmlScanner(content)
        : zip.scan('content.xml');
    if (scanner == null) {
      yield DocDocument.failed(DocProblem.corrupted);
      return;
    }
    var sawText = false;
    try {
      for (final found in _content(scanner)) {
        if (found) sawText = true;
        yield null;
      }
    } on DocLimitReached {
      // Limit: zostaje początek.
    } on ZipLimitExceeded {
      if (main.blocks.isEmpty) {
        yield DocDocument.failed(DocProblem.tooLarge);
        return;
      }
      main.notices.add(DocNotice.truncated);
    }
    if (!sawText && main.blocks.isEmpty) {
      yield DocDocument.failed(DocProblem.corrupted);
      return;
    }
    yield main.finish(title: title);
  }

  bool _encrypted() {
    final manifest = zip.read('META-INF/manifest.xml');
    if (manifest == null) return false;
    final s = XmlScanner(manifest);
    while (true) {
      final token = s.next();
      if (token == XmlToken.eof) return false;
      if (token == XmlToken.start && s.isNamed(_encryptionData)) return true;
    }
  }

  String? _metaTitle() {
    final meta = zip.read('meta.xml');
    if (meta == null) return null;
    final s = XmlScanner(meta);
    var inTitle = false;
    while (true) {
      final token = s.next();
      if (token == XmlToken.eof) return null;
      if (token == XmlToken.start && s.isNamed(_title)) inTitle = true;
      if (token == XmlToken.end) inTitle = false;
      if (token == XmlToken.text && inTitle) {
        final t = s.text().trim();
        return t.isEmpty ? null : t;
      }
    }
  }

  /// Treść: pętla po znacznikach bez rekurencji. Zwraca true po każdym kawałku, w którym
  /// był element `office:text`.
  Iterable<bool> _content(XmlScanner s) sync* {
    final b = main;
    final paras = <_OPara>[];
    final lists = <_ListFrame>[];
    final tables = <_OTable>[];
    final spans = <int>[];
    final spanDepths = <int>[];
    final links = <String?>[];
    final linkDepths = <int>[];
    final frames = <_Frame>[];
    final frameDepths = <int>[];
    final noteDepths = <int>[];
    // Liczba akapitów otwartych przed każdym przypisem: tych przypis nie dzieli.
    final noteBases = <int>[];
    var citation = false;
    var citationText = StringBuffer();
    var noteAnchor = '';
    var noteEnd = false;
    var depth = 0;
    var tokens = 0;
    var inText = false;

    int currentStyle() {
      if (paras.isEmpty) return spans.isEmpty ? 0 : spans.last;
      final p = paras.last;
      return spans.length > p.spanBase ? spans.last : p.style;
    }

    /// Czy akapit zewnętrzny trzeba podzielić (akapit w polu tekstowym tak, w przypisie
    /// nie: przypis idzie na koniec dokumentu, a akapit ciągnie się dalej).
    bool splitsOuter() =>
        paras.isNotEmpty &&
        paras.last.opened &&
        (noteBases.isEmpty || paras.length > noteBases.last);

    String? currentLink() {
      final base = paras.isEmpty ? 0 : paras.last.linkBase;
      for (var k = links.length - 1; k >= base; k--) {
        if (links[k] != null) return links[k];
      }
      return null;
    }

    void open(_OPara p) {
      if (p.opened) return;
      p.opened = true;
      p.builder.startParagraph(
        heading: p.heading,
        listLevel: p.heading > 0 ? -1 : p.listLevel,
        listLabel: p.continuation
            ? (p.label == null ? null : '')
            : (p.heading > 0 ? null : p.label),
        rtl: p.rtl,
        align: p.align,
        indent: p.indent,
        continuation: p.continuation,
      );
      if (!p.continuation && p.heading > 0 && (p.label ?? '').isNotEmpty) {
        p.builder.text('${p.label} ');
      }
    }

    void emitRaw(String text) {
      if (text.isEmpty || citation) return;
      if (paras.isEmpty) return;
      final p = paras.last;
      open(p);
      p.builder.text(text, style: currentStyle(), link: currentLink());
    }

    /// Tekst z odstępami zwiniętymi jak w ODF (ciąg białych znaków to jedna spacja,
    /// bez spacji na początku akapitu).
    void emit(String raw) {
      if (paras.isEmpty || raw.isEmpty) return;
      if (citation) {
        citationText.write(raw);
        return;
      }
      final p = paras.last;
      final out = StringBuffer();
      for (var k = 0; k < raw.length; k++) {
        final ch = raw.codeUnitAt(k);
        if (ch == 0x20 || ch == 0x09 || ch == 0x0A || ch == 0x0D) {
          if (!p.space) out.writeCharCode(0x20);
          p.space = true;
        } else {
          out.writeCharCode(ch);
          p.space = false;
        }
      }
      emitRaw(out.toString());
    }

    void emitLiteral(String text) {
      if (paras.isEmpty) return;
      emitRaw(text);
      paras.last.space = text.endsWith(' ') || text.endsWith('\n');
    }

    /// Znacznik elementu listy i poziom.
    (String?, int) listLabel() {
      if (lists.isEmpty) return (null, -1);
      final frame = lists.last;
      final level = lists.length - 1;
      if (frame.header || frame.labelUsed) return ('', level);
      frame.labelUsed = true;
      final instance = frame.instance;
      final style = styles.lists[instance.style ?? ''] ?? const {};
      final lvl = math.min(level, 9);
      // Lista bez stylu (albo bez tego poziomu): wypunktowanie.
      final info = style[lvl + 1];
      if (info == null) return (_bullet(null), level);
      if (info.format == DocNumberFormat.bullet) {
        return (_bullet(info.bullet), level);
      }
      final counters = instance.counters;
      counters[lvl] =
          frame.startValue ??
          (counters[lvl] == 0 ? info.start : counters[lvl] + 1);
      for (var l = lvl + 1; l < counters.length; l++) {
        counters[l] = 0;
      }
      if (info.format == DocNumberFormat.none) {
        return ('${info.prefix}${info.suffix}', level);
      }
      final parts = <String>[];
      final first = math.max(0, lvl - info.display + 1);
      for (var l = first; l <= lvl; l++) {
        final li = style[l + 1] ?? _OLevel();
        final value = counters[l] == 0 ? li.start : counters[l];
        parts.add(
          formatListNumber(
            value,
            li.format == DocNumberFormat.bullet ||
                    li.format == DocNumberFormat.none
                ? DocNumberFormat.decimal
                : li.format,
          ),
        );
      }
      return ('${info.prefix}${parts.join('.')}${info.suffix}', level);
    }

    /// Numer nagłówka z `text:outline-style` (np. „1.2”); pusty, gdy styl go nie ma.
    String? outlineLabel(int level) {
      final lvl = (level - 1).clamp(0, 9);
      final info = styles.outline[lvl + 1];
      _outlineCounters[lvl] = _outlineCounters[lvl] == 0
          ? (info?.start ?? 1)
          : _outlineCounters[lvl] + 1;
      for (var l = lvl + 1; l < 10; l++) {
        _outlineCounters[l] = 0;
      }
      if (info == null || info.format == DocNumberFormat.none) return null;
      final parts = <String>[];
      for (var l = math.max(0, lvl - info.display + 1); l <= lvl; l++) {
        final li = styles.outline[l + 1];
        final value = _outlineCounters[l] == 0
            ? (li?.start ?? 1)
            : _outlineCounters[l];
        parts.add(
          formatListNumber(
            value,
            li == null || li.format == DocNumberFormat.none
                ? DocNumberFormat.decimal
                : li.format,
          ),
        );
      }
      return '${info.prefix}${parts.join('.')}${info.suffix}';
    }

    void startParagraph({required bool heading}) {
      if (splitsOuter()) {
        // Akapit w akapicie (pole tekstowe): zewnętrzny ciągnie się później.
        b.endParagraph();
        paras.last
          ..opened = false
          ..continuation = true;
      }
      final p = _OPara(b)
        ..spanBase = spans.length
        ..linkBase = links.length;
      final styleName = s.attribute(_styleName);
      final style = styles.resolveParagraph(styleName);
      if (heading) {
        final level = s.intAttribute(_outlineLevel) ?? style.outline ?? 1;
        p.heading = level.clamp(1, 6);
        if (s.attribute(_isListHeader) != 'true' && lists.isEmpty) {
          p.label = outlineLabel(level.clamp(1, 10));
        }
      }
      if (lists.isNotEmpty && lists.last.instance.style == null) {
        lists.last.instance.style = style.listStyle;
      }
      if (lists.isNotEmpty && !heading) {
        final (label, level) = listLabel();
        p
          ..label = label
          ..listLevel = level;
      } else if (lists.isNotEmpty && heading) {
        listLabel();
      }
      p
        ..rtl = style.rtl ?? false
        ..align = style.align ?? DocAlign.start
        ..indent = p.listLevel >= 0 ? 0 : math.max(0, style.indent ?? 0)
        ..style = _applyBits(0, style) & (heading ? ~DocStyle.bold : ~0);
      if (style.breakBefore) b.pageBreak();
      paras.add(p);
    }

    while (true) {
      final token = s.next();
      if (++tokens % 4000 == 0) yield inText;
      if (token == XmlToken.eof) break;
      if (token == XmlToken.text) {
        if (frames.isNotEmpty && frames.last.altDepth >= 0) {
          frames.last.alt.write(s.text());
        } else if (paras.isNotEmpty) {
          emit(s.text());
        }
        continue;
      }
      if (token == XmlToken.end) {
        depth--;
        if (s.isNamed(_p) || s.isNamed(_h)) {
          if (paras.isNotEmpty) {
            final p = paras.removeLast();
            if (p.opened) p.builder.endParagraph();
            if (splitsOuter()) {
              paras.last
                ..opened = false
                ..continuation = true;
            }
          }
        } else if (s.isNamed(_span)) {
          if (spanDepths.isNotEmpty && spanDepths.last == depth) {
            spanDepths.removeLast();
            spans.removeLast();
          }
        } else if (s.isNamed(_a)) {
          if (linkDepths.isNotEmpty && linkDepths.last == depth) {
            linkDepths.removeLast();
            links.removeLast();
          }
        } else if (s.isNamed(_list)) {
          if (lists.isNotEmpty) lists.removeLast();
        } else if (s.isNamed(_listItem) || s.isNamed(_listHeader)) {
          if (lists.isNotEmpty) {
            lists.last
              ..header = false
              ..startValue = null
              ..labelUsed = false;
          }
        } else if (s.isNamed(_noteCitation)) {
          citation = false;
          final label = citationText.toString().trim();
          final fallback = noteEnd
              ? formatListNumber(++_endnoteCount, DocNumberFormat.lowerRoman)
              : '${++_noteCount}';
          final text = label.isEmpty ? fallback : label;
          if (paras.isNotEmpty) {
            final p = paras.last;
            open(p);
            p.builder.text(
              text,
              style: DocStyle.noteRef | DocStyle.superscript,
              link: '#$noteAnchor',
            );
            p.space = false;
          }
          citationText = StringBuffer();
          noteBases.add(paras.length);
          b.startNote(text, noteAnchor);
        } else if (s.isNamed(_noteBody)) {
          // Treść przypisu skończona.
        } else if (s.isNamed(_note)) {
          if (noteDepths.isNotEmpty && noteDepths.last == depth) {
            noteDepths.removeLast();
            if (noteBases.isNotEmpty) {
              noteBases.removeLast();
              b.endNote();
            }
          }
        } else if (s.isNamed(_frame) && s.hasPrefix(_draw)) {
          if (frameDepths.isNotEmpty && frameDepths.last == depth) {
            frameDepths.removeLast();
            final frame = frames.removeLast();
            final image = _frameImage(frame);
            if (image != null) {
              if (paras.isNotEmpty) open(paras.last);
              b.image(image);
            }
          }
        } else if ((s.isNamed(_desc) || s.isNamed(_title)) &&
            frames.isNotEmpty &&
            frames.last.altDepth == depth) {
          frames.last.altDepth = -1;
        } else if (s.isNamed(_tableCell)) {
          if (tables.isNotEmpty) {
            b.endCell();
            final times = tables.last.cellRepeats.removeLast();
            if (times > 1) b.repeatCell(math.min(times - 1, 1024));
          }
        } else if (s.isNamed(_tableRow)) {
          if (tables.isNotEmpty) {
            b.endRow();
            final times = tables.last.rowRepeats.removeLast();
            if (times > 1) b.repeatRow(times - 1);
          }
        } else if (s.isNamed(_headerRows)) {
          if (tables.isNotEmpty) tables.last.header = false;
        } else if (s.isNamed(_table) && s.hasPrefix(xmlName('table'))) {
          if (tables.isNotEmpty) {
            tables.removeLast();
            b.endTable();
          }
        } else if (s.isNamed(_text) && s.hasPrefix(_office)) {
          inText = false;
        }
        continue;
      }
      // Znacznik otwierający.
      if (s.isNamed(_text) && s.hasPrefix(_office)) {
        inText = true;
        yield true;
      } else if (s.isNamed(_p) || s.isNamed(_h)) {
        if (s.selfClosing) {
          // Pusty akapit: tylko przesuwa licznik listy.
          if (lists.isNotEmpty) listLabel();
          s.next();
          continue;
        }
        startParagraph(heading: s.isNamed(_h));
      } else if (s.isNamed(_span)) {
        if (!s.selfClosing) {
          final name = s.attribute(_styleName);
          spans.add(_applyBits(currentStyle(), styles.resolveText(name)));
          spanDepths.add(depth);
        }
      } else if (s.isNamed(_a) && !s.hasPrefix(_draw)) {
        // Głębiej zagnieżdżone linki (tylko we wrogim pliku) są pomijane: szukanie
        // bieżącego linku nie przechodzi wtedy przez tysiące poziomów przy każdym tekście.
        if (!s.selfClosing && links.length < _maxNesting) {
          final href = s.attribute(_href);
          links.add(_link(href));
          linkDepths.add(depth);
        }
      } else if (s.isNamed(_s) && paras.isNotEmpty) {
        final count = (s.intAttribute(_c) ?? 1).clamp(1, 1000);
        emitLiteral(' ' * count);
      } else if (s.isNamed(_tab) && paras.isNotEmpty) {
        emitLiteral('\t');
      } else if (s.isNamed(_lineBreak) && paras.isNotEmpty) {
        emitLiteral('\n');
      } else if (s.isNamed(_list)) {
        final styleName = s.attribute(_styleName);
        _ListInstance instance;
        if (lists.isNotEmpty) {
          instance = lists.last.instance;
        } else {
          final continueId = s.attribute(_continueList);
          final key = styleName ?? '';
          if (continueId != null && _listsById.containsKey(continueId)) {
            instance = _listsById[continueId]!;
          } else if (s.attribute(_continueNumbering) == 'true' &&
              _lastListByStyle.containsKey(key)) {
            instance = _lastListByStyle[key]!;
          } else {
            instance = _ListInstance(styleName);
          }
          _lastListByStyle[key] = instance;
        }
        final id = s.attribute(_id);
        if (id != null) _listsById[id] = instance;
        if (styleName != null && lists.isNotEmpty) {
          // Lista zagnieżdżona z własnym stylem: liczniki zewnętrznej, styl jej.
          final own = _ListInstance(styleName);
          for (var k = 0; k < own.counters.length; k++) {
            own.counters[k] = instance.counters[k];
          }
          instance = own;
        }
        if (!s.selfClosing) lists.add(_ListFrame(instance, lists.length));
      } else if (s.isNamed(_listItem) || s.isNamed(_listHeader)) {
        if (lists.isNotEmpty) {
          lists.last
            ..header = s.isNamed(_listHeader)
            ..startValue = s.intAttribute(_startValue)
            ..labelUsed = false;
        }
      } else if (s.isNamed(_note) && !s.selfClosing) {
        noteEnd = s.attribute(_noteClass) == 'endnote';
        final id = s.attribute(_id) ?? 'n${_noteCount + _endnoteCount}';
        noteAnchor = 'odt-note-$id';
        noteDepths.add(depth);
      } else if (s.isNamed(_noteCitation)) {
        citation = true;
      } else if (s.isNamed(_noteBody)) {
        // Akapity przypisu trafiają do przypisu (startNote przy końcu odnośnika).
      } else if (s.isNamed(_bookmark) || s.isNamed(_bookmarkStart)) {
        final name = s.attribute(_name);
        if (name != null) b.anchor(name);
      } else if (s.isNamed(_frame) && s.hasPrefix(_draw)) {
        if (!s.selfClosing) {
          frames.add(_Frame());
          frameDepths.add(depth);
        }
      } else if (s.isNamed(_image) && s.hasPrefix(_draw)) {
        final href = s.attribute(_href);
        if (frames.isNotEmpty) {
          if (href != null) frames.last.hrefs.add(href);
        } else if (href != null) {
          final f = _Frame()..hrefs.add(href);
          final image = _frameImage(f);
          if (image != null) {
            if (paras.isNotEmpty) open(paras.last);
            b.image(image);
          }
        }
      } else if (s.isNamed(_binaryData) && frames.isNotEmpty) {
        final data = StringBuffer();
        if (!s.selfClosing) {
          while (true) {
            final t2 = s.next();
            if (t2 != XmlToken.text) break;
            if (data.length < maxDocImageFileBytes * 4 ~/ 3 + 4) {
              data.write(s.text());
            }
          }
        }
        try {
          frames.last.binary = base64.decode(
            data.toString().replaceAll(RegExp(r'\s+'), ''),
          );
        } on FormatException {
          frames.last.binary = null;
        }
        continue;
      } else if ((s.isNamed(_desc) || s.isNamed(_title)) &&
          s.hasPrefix(_svg) &&
          frames.isNotEmpty) {
        if (!s.selfClosing) frames.last.altDepth = depth;
      } else if (s.isNamed(_textBox)) {
        if (splitsOuter()) {
          b.endParagraph();
          paras.last
            ..opened = false
            ..continuation = true;
        }
      } else if (s.isNamed(_table) && s.hasPrefix(xmlName('table'))) {
        if (!s.selfClosing) {
          if (paras.isNotEmpty && paras.last.opened) {
            b.endParagraph();
            paras.last
              ..opened = false
              ..continuation = true;
          }
          tables.add(_OTable());
          b.startTable();
        }
      } else if (s.isNamed(_headerRows)) {
        if (tables.isNotEmpty) tables.last.header = true;
      } else if (s.isNamed(_tableRow)) {
        if (tables.isNotEmpty) {
          final repeat = (s.intAttribute(_rowsRepeated) ?? 1).clamp(1, 1 << 20);
          if (s.selfClosing) {
            s.next();
            continue;
          }
          tables.last.rowRepeats.add(repeat);
          b.startRow(header: tables.last.header);
        }
      } else if (s.isNamed(_tableCell)) {
        if (tables.isNotEmpty) {
          final repeat = (s.intAttribute(_columnsRepeated) ?? 1).clamp(
            1,
            1 << 14,
          );
          b.startCell(
            colSpan: s.intAttribute(_columnsSpanned) ?? 1,
            rowSpan: s.intAttribute(_rowsSpanned) ?? 1,
          );
          if (s.selfClosing) {
            s.next();
            b.endCell();
            if (repeat > 1) b.repeatCell(math.min(repeat - 1, 1024));
            continue;
          }
          tables.last.cellRepeats.add(repeat);
        }
      } else if (s.isNamed(_coveredCell) ||
          s.isNamed(_tableColumn) ||
          s.isNamed(_tableColumns) ||
          s.isNamed(_annotation) ||
          s.isNamed(_sequenceDecls) ||
          s.isNamed(_variableDecls) ||
          s.isNamed(_userFieldDecls) ||
          s.isNamed(_forms) ||
          s.isNamed(_scripts) ||
          s.isNamed(_changeInfo) ||
          s.isNamed(_ruby) ||
          s.isNamed(xmlName('automatic-styles')) ||
          s.isNamed(xmlName('font-face-decls'))) {
        s.skipElement();
        continue;
      } else if (s.isNamed(_trackedChanges)) {
        // Usunięty tekst jest tu, a nie w treści: pomijamy go i mówimy o tym.
        if (_containsDeletion(s)) main.notices.add(DocNotice.trackedDeletions);
        continue;
      } else if (s.isNamed(_softPageBreak)) {
        // Miękki podział strony (z układu w LibreOffice): bez znaczenia.
      }
      if (!s.selfClosing) {
        depth++;
      } else {
        s.next();
      }
    }
    while (noteBases.isNotEmpty) {
      noteBases.removeLast();
      b.endNote();
    }
    while (paras.isNotEmpty) {
      final p = paras.removeLast();
      if (p.opened) p.builder.endParagraph();
    }
  }

  /// Pomija `text:tracked-changes`; true, gdy było w nim usunięcie.
  bool _containsDeletion(XmlScanner s) {
    if (s.selfClosing) {
      s.next();
      return false;
    }
    var found = false;
    var d = 1;
    while (d > 0) {
      final t = s.next();
      if (t == XmlToken.eof) break;
      if (t == XmlToken.start) {
        if (s.isNamed(_deletion)) found = true;
        if (!s.selfClosing) {
          d++;
        } else {
          s.next();
        }
      } else if (t == XmlToken.end) {
        d--;
      }
    }
    return found;
  }

  DocImage? _frameImage(_Frame frame) {
    final alt = frame.alt.toString().trim();
    final binary = frame.binary;
    if (binary != null) return docImageFrom(binary, alt: alt);
    DocImage? fallback;
    for (final href in frame.hrefs) {
      final uri = Uri.tryParse(href);
      final scheme = uri?.scheme.toLowerCase() ?? '';
      if (scheme == 'http' || scheme == 'https' || scheme == 'ftp') {
        fallback ??= DocImage(
          url: href,
          alt: alt,
          issue: DocImageIssue.external,
        );
        continue;
      }
      if (scheme.isNotEmpty && scheme.length > 1) continue;
      var path = href;
      while (path.startsWith('./')) {
        path = path.substring(2);
      }
      // Obiekt osadzony (np. wykres) to katalog; jego obraz zastępczy jest osobno.
      if (!zip.has(path)) continue;
      final image = zip.image(path, alt: alt);
      if (image.bytes != null) return image;
      fallback ??= image;
    }
    return fallback;
  }
}

/// Najgłębsze zagnieżdżenie linków śledzone przez czytnik.
const _maxNesting = 64;

/// [base] ze zmianami ze stylu znakowego [t].
int _applyBits(int base, _OStyle t) {
  var out = base;
  void set(bool? value, int flag) {
    if (value == null) return;
    out = value ? out | flag : out & ~flag;
  }

  set(t.bold, DocStyle.bold);
  set(t.italic, DocStyle.italic);
  set(t.underline, DocStyle.underline);
  set(t.strike, DocStyle.strike);
  set(t.sup, DocStyle.superscript);
  set(t.sub, DocStyle.subscript);
  set(t.code, DocStyle.code);
  return out;
}

String _bullet(String? char) {
  if (char == null || char.isEmpty) return '•';
  final c = char.runes.first;
  if (c >= 0xE000 && c <= 0xF8FF) return '•';
  return char;
}

/// Link z `xlink:href`: adres zewnętrzny albo kotwica w dokumencie (`#nazwa`, a dla
/// nagłówków LibreOffice `#nazwa|outline`); inne schematy (np. skrypty) pomijane.
String? _link(String? href) {
  if (href == null || href.isEmpty) return null;
  if (href.startsWith('#')) {
    final bar = href.indexOf('|');
    return bar > 0 ? href.substring(0, bar) : href;
  }
  final uri = Uri.tryParse(href);
  final scheme = uri?.scheme.toLowerCase();
  if (scheme == 'http' || scheme == 'https' || scheme == 'mailto') {
    return href;
  }
  return null;
}
