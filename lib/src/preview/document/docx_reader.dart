import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutchat/src/preview/document/document_builder.dart';
import 'package:flutchat/src/preview/document/document_model.dart';
import 'package:flutchat/src/preview/document/document_zip.dart';
import 'package:flutchat/src/preview/document/rtf_reader.dart';
import 'package:flutchat/src/preview/table/table_data.dart'
    show TableProblem, oleProblem;

/// Kroki odczytu docx (także docm, dotx): treść `word/document.xml` czytana kawałkami,
/// style z dziedziczeniem, numeracja, przypisy, obrazy. Makr nic nie uruchamia ani nie
/// czyta. Plik RTF pod nazwą `.docx` (Word tak zapisuje „dokumenty”) czyta czytnik RTF.
Iterable<DocDocument?> docxSteps(Uint8List bytes) sync* {
  final ole = oleProblem(bytes);
  if (ole != null) {
    yield DocDocument.failed(
      ole == TableProblem.encrypted
          ? DocProblem.encrypted
          : DocProblem.legacyFormat,
    );
    return;
  }
  if (_startsWithRtf(bytes)) {
    yield* rtfSteps(bytes);
    return;
  }
  final zip = DocZip.open(bytes);
  if (zip == null) {
    yield DocDocument.failed(DocProblem.corrupted);
    return;
  }
  try {
    yield* _DocxReader(zip).steps();
  } on ZipLimitExceeded {
    yield DocDocument.failed(DocProblem.tooLarge);
  }
}

bool _startsWithRtf(Uint8List b) {
  var i = 0;
  if (b.length >= 3 && b[0] == 0xEF && b[1] == 0xBB && b[2] == 0xBF) i = 3;
  while (i < b.length &&
      i < 64 &&
      (b[i] == 0x20 || b[i] == 0x0A || b[i] == 0x0D || b[i] == 0x09)) {
    i++;
  }
  const magic = [0x7B, 0x5C, 0x72, 0x74, 0x66]; // {\rtf
  if (i + magic.length > b.length) return false;
  for (var k = 0; k < magic.length; k++) {
    if (b[i + k] != magic[k]) return false;
  }
  return true;
}

// Nazwy elementów i atrybutów (bez przedrostka).
final _body = xmlName('body');
final _p = xmlName('p');
final _pPr = xmlName('pPr');
final _r = xmlName('r');
final _rPr = xmlName('rPr');
final _t = xmlName('t');
final _tab = xmlName('tab');
final _br = xmlName('br');
final _cr = xmlName('cr');
final _sym = xmlName('sym');
final _noBreakHyphen = xmlName('noBreakHyphen');
final _tbl = xmlName('tbl');
final _tr = xmlName('tr');
final _tc = xmlName('tc');
final _trPr = xmlName('trPr');
final _tcPr = xmlName('tcPr');
final _tblPr = xmlName('tblPr');
final _tblGrid = xmlName('tblGrid');
final _tblPrEx = xmlName('tblPrEx');
final _gridSpan = xmlName('gridSpan');
final _gridBefore = xmlName('gridBefore');
final _vMerge = xmlName('vMerge');
final _tblHeader = xmlName('tblHeader');
final _bidiVisual = xmlName('bidiVisual');
final _hyperlink = xmlName('hyperlink');
final _fldSimple = xmlName('fldSimple');
final _fldChar = xmlName('fldChar');
final _instrText = xmlName('instrText');
final _ins = xmlName('ins');
final _del = xmlName('del');
final _moveFrom = xmlName('moveFrom');
final _delText = xmlName('delText');
final _delInstrText = xmlName('delInstrText');
final _bookmarkStart = xmlName('bookmarkStart');
final _footnoteReference = xmlName('footnoteReference');
final _endnoteReference = xmlName('endnoteReference');
final _footnoteRef = xmlName('footnoteRef');
final _endnoteRef = xmlName('endnoteRef');
final _footnote = xmlName('footnote');
final _endnote = xmlName('endnote');
final _drawing = xmlName('drawing');
final _docPr = xmlName('docPr');
final _blip = xmlName('blip');
final _imagedata = xmlName('imagedata');
final _txbxContent = xmlName('txbxContent');
final _fallback = xmlName('Fallback');
final _sectPr = xmlName('sectPr');
final _oMath = xmlName('oMath');
final _rt = xmlName('rt');
final _sdtPr = xmlName('sdtPr');
final _sdtEndPr = xmlName('sdtEndPr');
final _commentReference = xmlName('commentReference');
final _pStyle = xmlName('pStyle');
final _rStyle = xmlName('rStyle');
final _numPr = xmlName('numPr');
final _numId = xmlName('numId');
final _ilvl = xmlName('ilvl');
final _outlineLvl = xmlName('outlineLvl');
final _bidi = xmlName('bidi');
final _jc = xmlName('jc');
final _ind = xmlName('ind');
final _pageBreakBefore = xmlName('pageBreakBefore');
final _b = xmlName('b');
final _bCs = xmlName('bCs');
final _i = xmlName('i');
final _u = xmlName('u');
final _strike = xmlName('strike');
final _dstrike = xmlName('dstrike');
final _vertAlign = xmlName('vertAlign');
final _vanish = xmlName('vanish');
final _rFonts = xmlName('rFonts');
final _style = xmlName('style');
final _name = xmlName('name');
final _basedOn = xmlName('basedOn');
final _docDefaults = xmlName('docDefaults');
final _abstractNum = xmlName('abstractNum');
final _num = xmlName('num');
final _abstractNumId = xmlName('abstractNumId');
final _lvl = xmlName('lvl');
final _lvlOverride = xmlName('lvlOverride');
final _startOverride = xmlName('startOverride');
final _start = xmlName('start');
final _numFmt = xmlName('numFmt');
final _lvlText = xmlName('lvlText');
final _isLgl = xmlName('isLgl');
final _numStyleLink = xmlName('numStyleLink');
final _relationship = xmlName('Relationship');
final _titleTag = xmlName('title');

// Atrybuty.
final _val = xmlName('val');
final _id = xmlName('id');
final _type = xmlName('type');
final _styleId = xmlName('styleId');
final _default = xmlName('default');
final _embed = xmlName('embed');
final _link = xmlName('link');
final _descr = xmlName('descr');
final _anchor = xmlName('anchor');
final _instr = xmlName('instr');
final _fldCharType = xmlName('fldCharType');
final _char = xmlName('char');
final _left = xmlName('left');
final _startAttr = xmlName('start');
final _ascii = xmlName('ascii');
final _target = xmlName('Target');
final _targetMode = xmlName('TargetMode');
final _typeAttr = xmlName('Type');
final _idAttr = xmlName('Id');
final _ilvlAttr = xmlName('ilvl');
final _customMarkFollows = xmlName('customMarkFollows');
final _m = xmlName('m');

/// Czy atrybut `w:val` przełącznika (`<w:b/>`, `<w:b w:val="0"/>`) go włącza.
bool _on(XmlScanner s) {
  final v = s.attribute(_val);
  return v == null || !(v == '0' || v == 'false' || v == 'off' || v == 'none');
}

/// Własności znaków (null: bez zdania, dziedziczone).
final class _RProps {
  bool? bold;
  bool? italic;
  bool? underline;
  bool? strike;
  bool? sup;
  bool? sub;
  bool? code;
  bool? hidden;

  void apply(_RProps o) {
    bold = o.bold ?? bold;
    italic = o.italic ?? italic;
    underline = o.underline ?? underline;
    strike = o.strike ?? strike;
    sup = o.sup ?? sup;
    sub = o.sub ?? sub;
    code = o.code ?? code;
    hidden = o.hidden ?? hidden;
  }

  _RProps copy() => _RProps()..apply(this);

  /// Dokładnie własności [o]: niczego nie zostawia po poprzednim fragmencie.
  void set(_RProps o) {
    bold = o.bold;
    italic = o.italic;
    underline = o.underline;
    strike = o.strike;
    sup = o.sup;
    sub = o.sub;
    code = o.code;
    hidden = o.hidden;
  }

  int get style =>
      (bold ?? false ? DocStyle.bold : 0) |
      (italic ?? false ? DocStyle.italic : 0) |
      (underline ?? false ? DocStyle.underline : 0) |
      (strike ?? false ? DocStyle.strike : 0) |
      (sup ?? false ? DocStyle.superscript : 0) |
      (sub ?? false ? DocStyle.subscript : 0) |
      (code ?? false ? DocStyle.code : 0);
}

const _monoFonts = {
  'courier new',
  'courier',
  'consolas',
  'lucida console',
  'liberation mono',
  'dejavu sans mono',
  'source code pro',
  'menlo',
  'monaco',
  'cascadia code',
  'cascadia mono',
  'noto sans mono',
};

/// Czyta `w:rPr` (bieżący znacznik) do [into].
void _readRPr(XmlScanner s, _RProps into) {
  if (s.selfClosing) {
    s.next();
    return;
  }
  var depth = 1;
  while (depth > 0) {
    switch (s.next()) {
      case XmlToken.start:
        if (depth == 1) {
          if (s.isNamed(_b)) {
            into.bold = _on(s);
          } else if (s.isNamed(_i)) {
            into.italic = _on(s);
          } else if (s.isNamed(_u)) {
            into.underline = _on(s);
          } else if (s.isNamed(_strike) || s.isNamed(_dstrike)) {
            into.strike = _on(s);
          } else if (s.isNamed(_vertAlign)) {
            final v = s.attribute(_val);
            into
              ..sup = v == 'superscript'
              ..sub = v == 'subscript';
          } else if (s.isNamed(_vanish)) {
            into.hidden = _on(s);
          } else if (s.isNamed(_rFonts)) {
            final font = s.attribute(_ascii)?.toLowerCase();
            if (font != null) into.code = _monoFonts.contains(font);
          } else if (s.isNamed(_bCs)) {
            // Pogrubienie pisma złożonego: bez zmian (wystarcza `w:b`).
          }
        }
        if (!s.selfClosing) {
          depth++;
        } else {
          s.next();
        }
      case XmlToken.end:
        depth--;
      case XmlToken.text:
        break;
      case XmlToken.eof:
        return;
    }
  }
}

/// Własności akapitu ze stylu albo z `w:pPr`.
final class _PProps {
  int? outline;
  int? numId;
  int? ilvl;
  bool? rtl;
  DocAlign? align;
  int? indent;
  bool pageBreakBefore = false;
  String? style;
  final _RProps markRun = _RProps();
}

void _readPPr(XmlScanner s, _PProps into) {
  if (s.selfClosing) {
    s.next();
    return;
  }
  var depth = 1;
  while (depth > 0) {
    switch (s.next()) {
      case XmlToken.start:
        if (depth == 1) {
          if (s.isNamed(_pStyle)) {
            into.style = s.attribute(_val);
          } else if (s.isNamed(_outlineLvl)) {
            into.outline = s.intAttribute(_val);
          } else if (s.isNamed(_bidi)) {
            into.rtl = _on(s);
          } else if (s.isNamed(_jc)) {
            into.align = switch (s.attribute(_val)) {
              'center' => DocAlign.center,
              'right' || 'end' => DocAlign.end,
              'both' ||
              'distribute' ||
              'lowKashida' ||
              'mediumKashida' ||
              'highKashida' ||
              'thaiDistribute' => DocAlign.justify,
              _ => DocAlign.start,
            };
          } else if (s.isNamed(_ind)) {
            final left = s.attribute(_startAttr) ?? s.attribute(_left);
            final twips = int.tryParse(left ?? '');
            if (twips != null) into.indent = (twips / 720).round();
          } else if (s.isNamed(_pageBreakBefore)) {
            into.pageBreakBefore = _on(s);
          } else if (s.isNamed(_numPr)) {
            _readNumPr(s, into);
            continue;
          } else if (s.isNamed(_rPr)) {
            _readRPr(s, into.markRun);
            continue;
          } else if (s.isNamed(_sectPr)) {
            s.skipElement();
            continue;
          }
        }
        if (!s.selfClosing) {
          depth++;
        } else {
          s.next();
        }
      case XmlToken.end:
        depth--;
      case XmlToken.text:
        break;
      case XmlToken.eof:
        return;
    }
  }
}

void _readNumPr(XmlScanner s, _PProps into) {
  if (s.selfClosing) {
    s.next();
    return;
  }
  var depth = 1;
  while (depth > 0) {
    switch (s.next()) {
      case XmlToken.start:
        if (s.isNamed(_numId)) into.numId = s.intAttribute(_val);
        if (s.isNamed(_ilvl)) into.ilvl = s.intAttribute(_val);
        if (!s.selfClosing) {
          depth++;
        } else {
          s.next();
        }
      case XmlToken.end:
        depth--;
      case XmlToken.text:
        break;
      case XmlToken.eof:
        return;
    }
  }
}

/// Styl z `styles.xml`.
final class _Style {
  _Style(this.id);

  final String id;
  String? name;
  String? basedOn;
  final _PProps p = _PProps();
  final _RProps r = _RProps();
}

/// Style z dziedziczeniem (`w:basedOn`); poziom nagłówka z `w:outlineLvl` stylu albo
/// stylu bazowego, więc działa też w dokumentach, w których style mają nazwy w innym
/// języku. Nazwa „heading N” jest tylko ostatnią deską ratunku.
final class _Styles {
  final Map<String, _Style> byId = {};
  final _RProps defaults = _RProps();
  String? defaultParagraph;

  static _Styles parse(Uint8List? bytes) {
    final styles = _Styles();
    if (bytes == null) return styles;
    final s = XmlScanner(bytes);
    _Style? current;
    var depth = 0;
    var inDefaults = false;
    while (true) {
      final token = s.next();
      if (token == XmlToken.eof) break;
      if (token == XmlToken.end) {
        depth--;
        if (depth == 1) {
          current = null;
          inDefaults = false;
        }
        continue;
      }
      if (token != XmlToken.start) continue;
      if (depth == 1 && s.isNamed(_style)) {
        final id = s.attribute(_styleId) ?? '';
        current = _Style(id);
        if (s.attribute(_type) == 'paragraph' && s.attribute(_default) == '1') {
          styles.defaultParagraph = id;
        }
        styles.byId.putIfAbsent(id, () => current!);
      } else if (depth == 1 && s.isNamed(_docDefaults)) {
        inDefaults = true;
      } else if (current != null && depth == 2) {
        if (s.isNamed(_name)) {
          current.name = s.attribute(_val);
        } else if (s.isNamed(_basedOn)) {
          current.basedOn = s.attribute(_val);
        } else if (s.isNamed(_pPr)) {
          _readPPr(s, current.p);
          continue;
        } else if (s.isNamed(_rPr)) {
          _readRPr(s, current.r);
          continue;
        }
      } else if (inDefaults && s.isNamed(_rPr)) {
        _readRPr(s, styles.defaults);
        continue;
      }
      if (!s.selfClosing) {
        depth++;
      } else {
        s.next();
      }
    }
    return styles;
  }

  /// Łańcuch stylu od najdalszego przodka do [id] (bez pętli).
  List<_Style> chain(String? id) {
    final out = <_Style>[];
    var current = id == null ? null : byId[id];
    final seen = <String>{};
    while (current != null && seen.add(current.id) && out.length < 32) {
      out.add(current);
      current = current.basedOn == null ? null : byId[current.basedOn];
    }
    return out.reversed.toList();
  }

  final Map<String?, _PProps> _resolvedP = {};
  final Map<String?, _RProps> _resolvedR = {};

  /// Własności akapitu stylu [id] po dziedziczeniu.
  _PProps paragraph(String? id) => _resolvedP.putIfAbsent(id, () {
    final out = _PProps();
    String? name;
    for (final style in chain(id)) {
      final p = style.p;
      out
        ..outline = p.outline ?? out.outline
        ..numId = p.numId ?? out.numId
        ..ilvl = p.ilvl ?? out.ilvl
        ..rtl = p.rtl ?? out.rtl
        ..align = p.align ?? out.align
        ..indent = p.indent ?? out.indent;
      name = style.name ?? name;
    }
    if (out.outline == null && name != null) {
      final m = RegExp(
        r'^heading\s*([1-9])$',
        caseSensitive: false,
      ).firstMatch(name.trim());
      if (m != null) out.outline = int.parse(m.group(1)!) - 1;
      if (name.trim().toLowerCase() == 'title') out.outline = 0;
    }
    return out;
  });

  /// Własności znaków stylu (akapitu albo znakowego) [id] po dziedziczeniu.
  _RProps run(String? id) => _resolvedR.putIfAbsent(id, () {
    final out = _RProps();
    for (final style in chain(id)) {
      out.apply(style.r);
    }
    return out;
  });
}

/// Poziom listy z `numbering.xml`.
final class _Level {
  int start = 1;
  DocNumberFormat format = DocNumberFormat.decimal;
  String text = '';
  bool legal = false;
  bool bullet = false;
}

final class _AbstractNum {
  final List<_Level?> levels = List.filled(9, null);
  String? styleLink;
}

final class _Num {
  _Num(this.abstractId);

  final int abstractId;
  final Map<int, int> startOverride = {};
  final Map<int, _Level> levelOverride = {};
}

/// Numeracja: poziomy, formaty, wznowienia (`w:startOverride`) i liczniki.
final class _Numbering {
  final Map<int, _AbstractNum> abstracts = {};
  final Map<int, _Num> nums = {};

  /// Liczniki poziomów; [_unset] to poziom jeszcze nieużyty (lista może zaczynać się
  /// od zera, więc zero nie może tego oznaczać).
  final Map<int, List<int>> _counters = {};
  static const _unset = -0x80000000;
  final Set<int> _started = {};

  static _Numbering parse(Uint8List? bytes) {
    final n = _Numbering();
    if (bytes == null) return n;
    final s = XmlScanner(bytes);
    _AbstractNum? abstract;
    _Num? num;
    var numKey = -1;
    _Level? level;
    var levelIndex = 0;
    var overrideLevel = -1;
    var depth = 0;
    while (true) {
      final token = s.next();
      if (token == XmlToken.eof) break;
      if (token == XmlToken.end) {
        depth--;
        if (depth == 1) {
          abstract = null;
          num = null;
        }
        if (s.isNamed(_lvl)) level = null;
        if (s.isNamed(_lvlOverride)) overrideLevel = -1;
        continue;
      }
      if (token != XmlToken.start) continue;
      if (depth == 1 && s.isNamed(_abstractNum)) {
        final id = s.intAttribute(_abstractNumId) ?? -1;
        abstract = _AbstractNum();
        n.abstracts.putIfAbsent(id, () => abstract!);
      } else if (depth == 1 && s.isNamed(_num)) {
        final id = s.intAttribute(_numId) ?? -1;
        num = _Num(-1);
        numKey = id;
        n.nums.putIfAbsent(id, () => num!);
      } else if (num != null && s.isNamed(_abstractNumId)) {
        final id = s.intAttribute(_val) ?? -1;
        final fresh = _Num(id);
        // Tylko gdy ten numer jest zapisany (pierwszy o tym identyfikatorze).
        if (identical(n.nums[numKey], num)) n.nums[numKey] = fresh;
        num = fresh;
      } else if (num != null && s.isNamed(_lvlOverride)) {
        overrideLevel = s.intAttribute(_ilvlAttr) ?? -1;
      } else if (num != null &&
          overrideLevel >= 0 &&
          s.isNamed(_startOverride)) {
        num.startOverride[overrideLevel] = s.intAttribute(_val) ?? 1;
      } else if (s.isNamed(_lvl)) {
        levelIndex = s.intAttribute(_ilvlAttr) ?? 0;
        if (levelIndex >= 0 && levelIndex < 9) {
          level = _Level();
          if (abstract != null) {
            abstract.levels[levelIndex] = level;
          } else if (num != null) {
            num.levelOverride[levelIndex] = level;
          }
        }
      } else if (abstract != null && s.isNamed(_numStyleLink)) {
        abstract.styleLink = s.attribute(_val);
      } else if (level != null) {
        if (s.isNamed(_start)) {
          level.start = s.intAttribute(_val) ?? 1;
        } else if (s.isNamed(_numFmt)) {
          final v = s.attribute(_val);
          level
            ..bullet = v == 'bullet'
            ..format = switch (v) {
              'upperRoman' => DocNumberFormat.upperRoman,
              'lowerRoman' => DocNumberFormat.lowerRoman,
              'upperLetter' => DocNumberFormat.upperLetter,
              'lowerLetter' => DocNumberFormat.lowerLetter,
              'decimalZero' => DocNumberFormat.decimalZero,
              'bullet' => DocNumberFormat.bullet,
              'none' => DocNumberFormat.none,
              _ => DocNumberFormat.decimal,
            };
        } else if (s.isNamed(_lvlText)) {
          level.text = s.attribute(_val) ?? '';
        } else if (s.isNamed(_isLgl)) {
          level.legal = _on(s);
        }
      }
      if (!s.selfClosing) {
        depth++;
      } else {
        s.next();
      }
    }
    return n;
  }

  /// Abstrakcyjna lista numeru (także przez `w:numStyleLink`).
  (int, _AbstractNum)? _abstractOf(_Num num, _Styles styles) {
    var id = num.abstractId;
    for (var hop = 0; hop < 4; hop++) {
      final abstract = abstracts[id];
      if (abstract == null) return null;
      final link = abstract.styleLink;
      if (link == null) return (id, abstract);
      final linked = styles.paragraph(link).numId;
      final next = linked == null ? null : nums[linked];
      if (next == null || next.abstractId == id) return (id, abstract);
      id = next.abstractId;
    }
    return null;
  }

  /// Znacznik kolejnego elementu listy [numId] na poziomie [ilvl]; null: bez numeracji.
  String? next(int numId, int ilvl, _Styles styles) {
    if (numId <= 0) return null;
    final num = nums[numId];
    if (num == null) return null;
    final found = _abstractOf(num, styles);
    if (found == null) return null;
    final (abstractId, abstract) = found;
    final level = ilvl.clamp(0, 8);
    _Level? levelOf(int l) => num.levelOverride[l] ?? abstract.levels[l];
    int startOf(int l) => num.startOverride[l] ?? levelOf(l)?.start ?? 1;
    final counters = _counters.putIfAbsent(
      abstractId,
      () => List.filled(9, _unset),
    );
    if (_started.add(numId)) {
      // Pierwsze użycie numeru z wznowieniem: licznik od nowa.
      for (final l in num.startOverride.keys) {
        if (l >= 0 && l < 9) counters[l] = _unset;
      }
    }
    final info = levelOf(level);
    counters[level] = counters[level] == _unset
        ? startOf(level)
        : counters[level] + 1;
    for (var l = level + 1; l < 9; l++) {
      counters[l] = _unset;
    }
    if (info == null) return '';
    if (info.bullet) return _bullet(info.text);
    final out = StringBuffer();
    final text = info.text;
    for (var k = 0; k < text.length; k++) {
      final ch = text.codeUnitAt(k);
      if (ch == 0x25 && k + 1 < text.length) {
        final d = text.codeUnitAt(k + 1) - 0x31;
        if (d >= 0 && d < 9) {
          final value = counters[d] == _unset ? startOf(d) : counters[d];
          final lvl = levelOf(d);
          final format = info.legal || lvl == null
              ? DocNumberFormat.decimal
              : lvl.format;
          out.write(
            format == DocNumberFormat.bullet
                ? ''
                : formatListNumber(value, format),
          );
          k++;
          continue;
        }
      }
      out.writeCharCode(ch);
    }
    return out.toString();
  }

  /// Znak wypunktowania; znaki z krojów Symbol i Wingdings (obszar prywatny) jako „•”.
  static String _bullet(String text) {
    if (text.isEmpty) return '•';
    final c = text.runes.first;
    if (c >= 0xF000 && c <= 0xF0FF) {
      return switch (c) {
        0xF0A7 || 0xF06E => '▪',
        0xF0D8 || 0xF0E0 => '➢',
        0xF0FC => '✓',
        _ => '•',
      };
    }
    if (c == 0x6F) return '◦';
    return text;
  }
}

/// Powiązanie z `.rels`.
typedef _Rel = ({String type, String target, bool external});

Map<String, _Rel> _readRels(Uint8List? bytes) {
  final out = <String, _Rel>{};
  if (bytes == null) return out;
  final s = XmlScanner(bytes);
  while (true) {
    final token = s.next();
    if (token == XmlToken.eof) break;
    if (token == XmlToken.start && s.isNamed(_relationship)) {
      final id = s.attribute(_idAttr);
      final target = s.attribute(_target);
      if (id != null && target != null) {
        out[id] = (
          type: s.attribute(_typeAttr) ?? '',
          target: target,
          external: s.attribute(_targetMode)?.toLowerCase() == 'external',
        );
      }
    }
  }
  return out;
}

/// Pole (`w:fldChar`): instrukcja do separatora, potem wynik.
final class _Field {
  final StringBuffer instr = StringBuffer();
  bool result = false;
  String? link;
  bool hideResult = false;
}

/// Bieżący akapit w czytniku.
final class _ParaState {
  _ParaState();

  _PProps direct = _PProps();
  bool opened = false;
  bool continuation = false;
  int? heading;
  String? label;
  int listLevel = -1;
  bool rtl = false;
  DocAlign align = DocAlign.start;
  int indent = 0;
  _RProps base = _RProps();
}

/// Tabela w czytniku: pozycje siatki dla scaleń w pionie.
final class _TableState {
  int row = -1;
  int cell = 0;
  int grid = 0;

  /// Komórka otwarta, ale czeka na `w:tcPr` (rozpiętość, scalenie).
  bool pending = false;
  int span = 1;
  bool merged = false;
  String? merge;

  /// Kolumna siatki → (wiersz, komórka) początku scalenia w pionie.
  final Map<int, (int, int)> origins = {};
}

final class _DocxReader {
  _DocxReader(this.zip);

  final DocZip zip;
  final DocBuilder b = DocBuilder();
  late String _main;
  late Map<String, _Rel> _rels;
  late _Styles _styles;
  late _Numbering _numbering;
  String? _title;
  bool _sawBody = false;

  /// Przypisy w kolejności odwołań: (rodzaj, id, etykieta). Każdy tylko raz: kolejne
  /// odwołanie do tego samego przypisu dostaje jego etykietę, a treść nie jest czytana
  /// znowu (wrogi plik z milionem odwołań do dużego przypisu zawiesiłby odczyt).
  final List<(bool, int, String)> _noteOrder = [];
  final Map<(bool, int), String> _noteLabels = {};
  int _footnoteCount = 0;
  int _endnoteCount = 0;

  Iterable<DocDocument?> steps() sync* {
    final root = _readRels(zip.read('_rels/.rels'));
    _main = 'word/document.xml';
    for (final rel in root.values) {
      if (rel.type.endsWith('/officeDocument') && !rel.external) {
        _main = resolveZipPath('', rel.target);
      }
      if (rel.type.endsWith('/core-properties')) {
        _title = _coreTitle(resolveZipPath('', rel.target));
      }
    }
    final scanner = zip.scan(_main);
    if (scanner == null) {
      yield DocDocument.failed(DocProblem.corrupted);
      return;
    }
    final slash = _main.lastIndexOf('/');
    final dir = slash < 0 ? '' : _main.substring(0, slash + 1);
    final name = _main.substring(slash + 1);
    _rels = _readRels(zip.read('${dir}_rels/$name.rels'));
    String? partOf(String suffix) {
      for (final rel in _rels.values) {
        if (rel.type.endsWith(suffix) && !rel.external) {
          return resolveZipPath(_main, rel.target);
        }
      }
      return null;
    }

    _styles = _Styles.parse(zip.read(partOf('/styles') ?? '${dir}styles.xml'));
    _numbering = _Numbering.parse(
      zip.read(partOf('/numbering') ?? '${dir}numbering.xml'),
    );
    if (_rels.values.any((r) => r.type.endsWith('/vbaProject')) ||
        zip.has('${dir}vbaProject.bin')) {
      b.notices.add(DocNotice.macros);
    }
    yield null;
    var any = false;
    try {
      for (final _ in _content(scanner, _rels, _main)) {
        any = true;
        yield null;
      }
      for (final _ in _notes(partOf)) {
        yield null;
      }
    } on DocLimitReached {
      // Limit: zostaje początek dokumentu.
    } on ZipLimitExceeded {
      if (b.blocks.isEmpty) {
        yield DocDocument.failed(DocProblem.tooLarge);
        return;
      }
      b.notices.add(DocNotice.truncated);
    }
    if (!any && b.blocks.isEmpty && !_sawBody) {
      yield DocDocument.failed(DocProblem.corrupted);
      return;
    }
    yield b.finish(title: _title);
  }

  String? _coreTitle(String path) {
    final bytes = zip.read(path);
    if (bytes == null) return null;
    final s = XmlScanner(bytes);
    var inTitle = false;
    while (true) {
      final token = s.next();
      if (token == XmlToken.eof) return null;
      if (token == XmlToken.start && s.isNamed(_titleTag)) inTitle = true;
      if (token == XmlToken.end) inTitle = false;
      if (token == XmlToken.text && inTitle) {
        final t = s.text().trim();
        return t.isEmpty ? null : t;
      }
    }
  }

  /// Przypisy i przypisy końcowe w kolejności odwołań, na końcu dokumentu.
  Iterable<void> _notes(String? Function(String) partOf) sync* {
    if (_noteOrder.isEmpty) return;
    final parts =
        <bool, (Uint8List, Map<int, (int, int)>, Map<String, _Rel>, String)?>{};
    (Uint8List, Map<int, (int, int)>, Map<String, _Rel>, String)? load(
      bool end,
    ) {
      return parts.putIfAbsent(end, () {
        final path = partOf(end ? '/endnotes' : '/footnotes');
        if (path == null) return null;
        final bytes = zip.read(path);
        if (bytes == null) return null;
        final slash = path.lastIndexOf('/');
        final rels = _readRels(
          zip.read(
            '${path.substring(0, slash + 1)}_rels/${path.substring(slash + 1)}.rels',
          ),
        );
        final ranges = <int, (int, int)>{};
        final s = XmlScanner(bytes);
        var depth = 0;
        int? id;
        var start = 0;
        while (true) {
          final token = s.next();
          if (token == XmlToken.eof) break;
          if (token == XmlToken.start) {
            if (depth == 1 && (s.isNamed(_footnote) || s.isNamed(_endnote))) {
              id = s.intAttribute(_id);
              start = s.pos;
              final type = s.attribute(_type);
              if (type != null && type != 'normal') id = null;
            }
            if (!s.selfClosing) {
              depth++;
            } else {
              s.next();
            }
          } else if (token == XmlToken.end) {
            depth--;
            if (depth == 1 && id != null) {
              ranges[id] = (start, s.pos);
              id = null;
            }
          }
        }
        return (bytes, ranges, rels, path);
      });
    }

    for (final (end, id, label) in _noteOrder) {
      final part = load(end);
      if (part == null) continue;
      final (bytes, ranges, rels, path) = part;
      final range = ranges[id];
      if (range == null) continue;
      b.startNote(label, _noteAnchor(end, id));
      for (final _ in _content(
        XmlScanner(bytes, start: range.$1, end: range.$2),
        rels,
        path,
      )) {
        yield null;
      }
      b.endNote();
    }
  }

  static String _noteAnchor(bool end, int id) =>
      end ? 'docx-endnote-$id' : 'docx-footnote-$id';

  /// Treść (ciało dokumentu albo przypis): pętla po znacznikach bez rekurencji. Stos
  /// akapitów obsługuje pola tekstowe w środku akapitu, stos tabel scalenia w pionie.
  Iterable<void> _content(
    XmlScanner s,
    Map<String, _Rel> rels,
    String part,
  ) sync* {
    final paras = <_ParaState>[];
    final tables = <_TableState>[];
    final fields = <_Field>[];
    // Pola głębiej niż [_maxNesting] (tylko we wrogim pliku): liczone, ich tekst ukryty.
    var fieldOverflow = 0;
    final links = <String?>[];
    final linkDepths = <int>[];
    final run = _RProps();
    var inText = false;
    var inMath = 0;
    final mathText = StringBuffer();
    var depth = 0;
    var pendingAlt = '';
    var tokens = 0;
    var customMark = false;

    bool suppressed() {
      if (fieldOverflow > 0) return true;
      for (final f in fields) {
        if (!f.result || f.hideResult) return true;
      }
      return false;
    }

    String? currentLink() {
      for (var k = fields.length - 1; k >= 0; k--) {
        final link = fields[k].link;
        if (link != null) return link;
      }
      for (var k = links.length - 1; k >= 0; k--) {
        if (links[k] != null) return links[k];
      }
      return null;
    }

    void open(_ParaState p) {
      if (p.opened) return;
      p.opened = true;
      if (p.continuation) {
        b.startParagraph(
          heading: p.heading ?? 0,
          listLevel: p.listLevel,
          listLabel: p.label == null ? null : '',
          rtl: p.rtl,
          align: p.align,
          indent: p.indent,
          continuation: true,
        );
        return;
      }
      b.startParagraph(
        heading: p.heading ?? 0,
        listLevel: p.heading == null ? p.listLevel : -1,
        listLabel: p.heading == null ? p.label : null,
        rtl: p.rtl,
        align: p.align,
        indent: p.indent,
      );
      if (p.heading != null && (p.label ?? '').isNotEmpty) {
        b.text('${p.label} ');
      }
    }

    void emit(String text, {int extra = 0, String? link}) {
      if (text.isEmpty || suppressed()) return;
      if (paras.isEmpty) paras.add(_ParaState()..direct = _PProps());
      final p = paras.last;
      if (run.hidden ?? false) return;
      open(p);
      b.text(text, style: run.style | extra, link: link ?? currentLink());
    }

    void image(DocImage image) {
      if (suppressed()) return;
      if (paras.isNotEmpty) open(paras.last);
      b.image(image);
    }

    /// Własności akapitu po `w:pPr`: styl, nagłówek, lista, kierunek.
    void resolve(_ParaState p) {
      final direct = p.direct;
      final style = _styles.paragraph(direct.style ?? _styles.defaultParagraph);
      final outline = direct.outline ?? style.outline;
      p.heading = outline != null && outline >= 0 && outline < 9
          ? math.min(outline + 1, 6)
          : null;
      final numId = direct.numId ?? style.numId;
      final ilvl = direct.ilvl ?? style.ilvl ?? 0;
      if (numId != null && numId > 0) {
        final label = _numbering.next(numId, ilvl, _styles);
        if (label != null) {
          p
            ..label = label
            ..listLevel = ilvl.clamp(0, 8);
        }
      }
      p
        ..rtl = direct.rtl ?? style.rtl ?? false
        ..align = direct.align ?? style.align ?? DocAlign.start
        ..indent = p.listLevel >= 0
            ? 0
            : math.max(0, direct.indent ?? style.indent ?? 0)
        ..base = (_styles.defaults.copy()
          ..apply(_styles.run(direct.style ?? _styles.defaultParagraph)));
      if (p.heading != null) {
        // Nagłówek i tak jest wyróżniony: pogrubienie stylu niczego nie dodaje.
        p.base.bold = null;
      }
      if (direct.pageBreakBefore) b.pageBreak();
    }

    /// Początek komórki po `w:tcPr`: zwykła komórka albo ciąg dalszy scalenia w pionie
    /// (wtedy komórka znika, a pierwsza komórka scalenia rośnie o wiersz).
    void startPending(_TableState t) {
      t.pending = false;
      final top = tables.length == 1 && b.tableRow >= 0;
      final origin = t.origins[t.grid];
      if (top && t.merged && t.merge != 'restart' && origin != null) {
        b.growRowSpan(origin.$1, origin.$2);
        t.grid += t.span;
        // Treść komórki „ciąg dalszy” Word zostawia pustą: pomijamy ją z końcem komórki.
        var d = 1;
        while (d > 0) {
          final t3 = s.next();
          if (t3 == XmlToken.eof) break;
          if (t3 == XmlToken.start) {
            if (!s.selfClosing) {
              d++;
            } else {
              s.next();
            }
          } else if (t3 == XmlToken.end) {
            d--;
          }
        }
        depth--;
        return;
      }
      if (top) {
        for (var g = t.grid; g < t.grid + t.span; g++) {
          t.origins.remove(g);
        }
        if (t.merged) t.origins[t.grid] = (t.row, t.cell);
      }
      b.startCell(colSpan: t.span);
      t
        ..grid += t.span
        ..cell += 1;
    }

    while (true) {
      final token = s.next();
      if (++tokens % 4000 == 0) yield null;
      if (token == XmlToken.eof) break;
      if (token == XmlToken.text) {
        if (inMath > 0 && inText) {
          mathText.write(s.text());
        } else if (inText) {
          emit(s.text());
        }
        continue;
      }
      if (token == XmlToken.end) {
        depth--;
        if (s.isNamed(_t)) {
          inText = false;
        } else if (s.isNamed(_p) && !s.hasPrefix(_m)) {
          if (paras.isNotEmpty) {
            final p = paras.removeLast();
            if (p.opened) b.endParagraph();
            if (paras.isNotEmpty && paras.last.opened) {
              // Pole tekstowe w środku akapitu: dalszy tekst w nowym kawałku.
              paras.last
                ..opened = false
                ..continuation = true;
            }
          }
        } else if (s.isNamed(_r)) {
          run.set(paras.isEmpty ? _RProps() : paras.last.base);
          customMark = false;
        } else if (s.isNamed(_hyperlink) || s.isNamed(_fldSimple)) {
          if (linkDepths.isNotEmpty && linkDepths.last == depth) {
            linkDepths.removeLast();
            links.removeLast();
          }
        } else if (s.isNamed(_oMath) && inMath > 0) {
          inMath--;
          if (inMath == 0) {
            final text = mathText.toString().trim();
            mathText.clear();
            b.notices.add(DocNotice.equations);
            emit(text.isEmpty ? '[…]' : text, extra: DocStyle.italic);
          }
        } else if (s.isNamed(_tc)) {
          if (tables.isNotEmpty) {
            if (tables.last.pending) startPending(tables.last);
            b.endCell();
          }
        } else if (s.isNamed(_tr)) {
          if (tables.isNotEmpty) b.endRow();
        } else if (s.isNamed(_tbl)) {
          if (tables.isNotEmpty) {
            tables.removeLast();
            b.endTable();
          }
        } else if (s.isNamed(_txbxContent)) {
          // Koniec pola tekstowego: akapit zewnętrzny wznawia się przy następnym tekście.
        }
        continue;
      }
      // Znacznik otwierający. Komórka bez `w:tcPr` zaczyna się przy pierwszej treści.
      if (tables.isNotEmpty && tables.last.pending && !s.isNamed(_tcPr)) {
        startPending(tables.last);
      }
      if (s.isNamed(_pPr)) {
        if (paras.isNotEmpty) {
          _readPPr(s, paras.last.direct);
          resolve(paras.last);
          run.set(paras.last.base);
        } else {
          s.skipElement();
        }
        continue;
      }
      if (s.isNamed(_rPr)) {
        final props = _RProps();
        String? rStyle;
        // Styl znakowy jest wewnątrz rPr: czytamy go razem z resztą.
        final start = s.selfClosing;
        if (start) {
          s.next();
          continue;
        }
        var d = 1;
        while (d > 0) {
          final t2 = s.next();
          if (t2 == XmlToken.eof) break;
          if (t2 == XmlToken.start) {
            if (d == 1 && s.isNamed(_rStyle)) rStyle = s.attribute(_val);
            if (d == 1) {
              if (s.isNamed(_b)) {
                props.bold = _on(s);
              } else if (s.isNamed(_i)) {
                props.italic = _on(s);
              } else if (s.isNamed(_u)) {
                props.underline = _on(s);
              } else if (s.isNamed(_strike) || s.isNamed(_dstrike)) {
                props.strike = _on(s);
              } else if (s.isNamed(_vertAlign)) {
                final v = s.attribute(_val);
                props
                  ..sup = v == 'superscript'
                  ..sub = v == 'subscript';
              } else if (s.isNamed(_vanish)) {
                props.hidden = _on(s);
              } else if (s.isNamed(_rFonts)) {
                final font = s.attribute(_ascii)?.toLowerCase();
                if (font != null) props.code = _monoFonts.contains(font);
              } else if (s.isNamed(_del) || s.isNamed(_ins)) {
                // Zmiana formatu: bez znaczenia dla treści.
              }
            }
            if (!s.selfClosing) {
              d++;
            } else {
              s.next();
            }
          } else if (t2 == XmlToken.end) {
            d--;
          }
        }
        if (rStyle != null) run.apply(_styles.run(rStyle));
        run.apply(props);
        continue;
      }
      if (s.isNamed(_t) && !s.selfClosing) {
        inText = true;
        if (s.hasPrefix(_m)) inText = inMath > 0;
        depth++;
        continue;
      }
      if (s.isNamed(_p) && !s.hasPrefix(_m)) {
        if (paras.isNotEmpty && paras.last.opened) b.endParagraph();
        final p = _ParaState();
        paras.add(p);
        resolve(p);
        run.set(p.base);
        if (s.selfClosing) {
          s.next();
          paras.removeLast();
          continue;
        }
        depth++;
        continue;
      }
      if (s.isNamed(_r) && !s.hasPrefix(_m)) {
        if (!s.selfClosing) depth++;
        if (s.selfClosing) s.next();
        continue;
      }
      if (s.isNamed(_tab) && paras.isNotEmpty && !s.hasPrefix(_m)) {
        // `w:tab` w treści przebiegu (w `w:pPr/w:tabs` jest pomijany razem z pPr).
        emit('\t');
      } else if (s.isNamed(_br)) {
        if (s.attribute(_type) == 'page') {
          if (!suppressed()) {
            if (paras.isNotEmpty && paras.last.opened) {
              b.pageBreak();
            } else {
              b.pageBreak();
            }
          }
        } else {
          emit('\n');
        }
      } else if (s.isNamed(_cr)) {
        emit('\n');
      } else if (s.isNamed(_noBreakHyphen)) {
        emit('‑');
      } else if (s.isNamed(_sym)) {
        final code = int.tryParse(s.attribute(_char) ?? '', radix: 16);
        if (code != null) {
          emit(
            code >= 0xF000 && code <= 0xF0FF
                ? _Numbering._bullet(String.fromCharCode(code))
                : String.fromCharCode(code),
          );
        }
      } else if (s.isNamed(_tbl)) {
        if (paras.isNotEmpty && paras.last.opened) {
          b.endParagraph();
          paras.last
            ..opened = false
            ..continuation = true;
        }
        tables.add(_TableState());
        b.startTable();
      } else if (s.isNamed(_tblPr)) {
        if (tables.isNotEmpty) {
          var rtl = false;
          if (!s.selfClosing) {
            var d = 1;
            while (d > 0) {
              final t2 = s.next();
              if (t2 == XmlToken.eof) break;
              if (t2 == XmlToken.start) {
                if (s.isNamed(_bidiVisual)) rtl = _on(s);
                if (!s.selfClosing) {
                  d++;
                } else {
                  s.next();
                }
              } else if (t2 == XmlToken.end) {
                d--;
              }
            }
          } else {
            s.next();
          }
          if (rtl) b.markTableRtl();
          continue;
        }
        s.skipElement();
        continue;
      } else if (s.isNamed(_tblGrid) || s.isNamed(_sectPr)) {
        s.skipElement();
        continue;
      } else if (s.isNamed(_tr)) {
        if (tables.isNotEmpty) {
          tables.last
            ..row += 1
            ..cell = 0
            ..grid = 0;
          b.startRow();
        }
      } else if (s.isNamed(_trPr)) {
        if (tables.isNotEmpty) {
          final (header, before) = _readTrPr(s);
          if (header) b.markRowHeader();
          if (before > 0) {
            b
              ..startCell(colSpan: before)
              ..endCell();
            tables.last
              ..grid = before
              ..cell = 1;
          }
          continue;
        }
      } else if (s.isNamed(_tblPrEx)) {
        s.skipElement();
        continue;
      } else if (s.isNamed(_tc)) {
        if (tables.isNotEmpty) {
          final t = tables.last
            ..pending = true
            ..span = 1
            ..merged = false
            ..merge = null;
          if (s.selfClosing) {
            s.next();
            startPending(t);
            b.endCell();
            continue;
          }
        }
      } else if (s.isNamed(_tcPr)) {
        if (tables.isNotEmpty && tables.last.pending) {
          final t = tables.last;
          _readTcPr(s, t);
          startPending(t);
          continue;
        }
        s.skipElement();
        continue;
      } else if (s.isNamed(_hyperlink)) {
        String? link;
        final anchor = s.attribute(_anchor);
        final id = s.attribute(_id);
        final rel = id == null ? null : rels[id];
        if (rel != null && rel.external) {
          link = rel.target;
          if (anchor != null && anchor.isNotEmpty) link = '$link#$anchor';
        } else if (anchor != null && anchor.isNotEmpty) {
          link = '#$anchor';
        }
        if (!s.selfClosing) {
          depth++;
          // Głębsze linki pomijane: bieżący link szukany jest przy każdym tekście.
          if (links.length < _maxNesting) {
            links.add(link);
            linkDepths.add(depth - 1);
          }
        } else {
          s.next();
        }
        continue;
      } else if (s.isNamed(_fldSimple)) {
        final instr = s.attribute(_instr) ?? '';
        final field = _parseField(instr);
        if (field.image != null) image(field.image!);
        if (!s.selfClosing) {
          depth++;
          if (field.image != null) {
            s.skipElement();
            depth--;
            continue;
          }
          if (links.length < _maxNesting) {
            links.add(field.link);
            linkDepths.add(depth - 1);
          }
        } else {
          s.next();
        }
        continue;
      } else if (s.isNamed(_fldChar)) {
        switch (s.attribute(_fldCharType)) {
          case 'begin':
            if (fieldOverflow > 0 || fields.length >= _maxNesting) {
              fieldOverflow++;
            } else {
              fields.add(_Field());
            }
          case 'separate':
            if (fieldOverflow == 0 && fields.isNotEmpty) {
              final f = fields.last;
              final parsed = _parseField(f.instr.toString());
              f
                ..result = true
                ..link = parsed.link;
              if (parsed.image != null) {
                // Obraz z adresu: pokazujemy adres, wyniku pola (kopii obrazu) nie.
                f.result = false;
                final keep = List<_Field>.of(fields);
                fields.clear();
                image(parsed.image!);
                fields.addAll(keep);
                f
                  ..result = true
                  ..hideResult = true;
              }
            }
          case 'end':
            if (fieldOverflow > 0) {
              fieldOverflow--;
            } else if (fields.isNotEmpty) {
              final f = fields.removeLast();
              if (!f.result) {
                final parsed = _parseField(f.instr.toString());
                if (parsed.image != null) image(parsed.image!);
              }
            }
        }
      } else if (s.isNamed(_instrText)) {
        if (!s.selfClosing) {
          final buffer = fields.isEmpty || fieldOverflow > 0
              ? null
              : fields.last.instr;
          var d = 1;
          while (d > 0) {
            final t2 = s.next();
            if (t2 == XmlToken.eof) break;
            if (t2 == XmlToken.text) buffer?.write(s.text());
            if (t2 == XmlToken.start && !s.selfClosing) d++;
            if (t2 == XmlToken.start && s.selfClosing) s.next();
            if (t2 == XmlToken.end) d--;
          }
        } else {
          s.next();
        }
        continue;
      } else if (s.isNamed(_del) || s.isNamed(_moveFrom)) {
        // Usunięte w zmianach śledzonych: pomijamy i mówimy o tym.
        if (!s.selfClosing) {
          if (paras.isNotEmpty || depth > 0) {
            b.notices.add(DocNotice.trackedDeletions);
          }
          s.skipElement();
        } else {
          s.next();
        }
        continue;
      } else if (s.isNamed(_delText) ||
          s.isNamed(_delInstrText) ||
          s.isNamed(_fallback) ||
          s.isNamed(_rt) ||
          s.isNamed(_sdtPr) ||
          s.isNamed(_sdtEndPr)) {
        s.skipElement();
        continue;
      } else if (s.isNamed(_bookmarkStart)) {
        final name = s.attribute(_name);
        if (name != null && name != '_GoBack') b.anchor(name);
      } else if (s.isNamed(_footnoteReference) ||
          s.isNamed(_endnoteReference)) {
        final end = s.isNamed(_endnoteReference);
        final id = s.intAttribute(_id);
        customMark = _on2(s.attribute(_customMarkFollows));
        final known = id == null ? null : _noteLabels[(end, id)];
        if (id != null && known != null) {
          if (!customMark) {
            emit(
              known,
              extra: DocStyle.noteRef | DocStyle.superscript,
              link: '#${_noteAnchor(end, id)}',
            );
          }
        } else if (id != null && !customMark) {
          final label = end
              ? formatListNumber(++_endnoteCount, DocNumberFormat.lowerRoman)
              : '${++_footnoteCount}';
          _noteLabels[(end, id)] = label;
          _noteOrder.add((end, id, label));
          emit(
            label,
            extra: DocStyle.noteRef | DocStyle.superscript,
            link: '#${_noteAnchor(end, id)}',
          );
        } else if (id != null) {
          _noteLabels[(end, id)] = '*';
          _noteOrder.add((end, id, '*'));
        }
      } else if (s.isNamed(_footnoteRef) || s.isNamed(_endnoteRef)) {
        // Numer przypisu w jego treści: widok pokazuje etykietę osobno.
      } else if (s.isNamed(_commentReference)) {
        // Komentarze nie są pokazywane.
      } else if (s.isNamed(_body)) {
        _sawBody = true;
      } else if (s.isNamed(_drawing)) {
        pendingAlt = '';
      } else if (s.isNamed(_docPr)) {
        pendingAlt = s.attribute(_descr) ?? s.attribute(_titleTag) ?? '';
      } else if (s.isNamed(_blip)) {
        final embed = s.attribute(_embed);
        final linked = s.attribute(_link);
        final rel = embed != null
            ? rels[embed]
            : (linked != null ? rels[linked] : null);
        if (rel != null) {
          image(_image(rel, part, pendingAlt));
        }
      } else if (s.isNamed(_imagedata)) {
        final id = s.attribute(_id) ?? s.attribute(_embed);
        final rel = id == null ? null : rels[id];
        if (rel != null) {
          image(_image(rel, part, s.attribute(_titleTag) ?? pendingAlt));
        }
      } else if (s.isNamed(_txbxContent)) {
        if (paras.isNotEmpty && paras.last.opened) {
          b.endParagraph();
          paras.last
            ..opened = false
            ..continuation = true;
        }
      } else if (s.isNamed(_oMath) && s.hasPrefix(_m)) {
        inMath++;
      }
      if (!s.selfClosing) {
        depth++;
      } else {
        s.next();
      }
    }
    // Obcięty plik: zamyka to, co otwarte.
    while (paras.isNotEmpty) {
      if (paras.removeLast().opened) b.endParagraph();
    }
    while (tables.isNotEmpty) {
      tables.removeLast();
      b.endTable();
    }
  }

  DocImage _image(_Rel rel, String part, String alt) {
    if (rel.external) {
      final target = rel.target;
      return DocImage(url: target, alt: alt, issue: DocImageIssue.external);
    }
    return zip.image(resolveZipPath(part, rel.target), alt: alt);
  }
}

/// `w:trPr`: wiersz nagłówka i pominięte kolumny siatki na początku.
(bool, int) _readTrPr(XmlScanner s) {
  var header = false;
  var before = 0;
  if (s.selfClosing) {
    s.next();
    return (header, before);
  }
  var d = 1;
  while (d > 0) {
    final t = s.next();
    if (t == XmlToken.eof) break;
    if (t == XmlToken.start) {
      if (s.isNamed(_tblHeader)) header = _on(s);
      if (s.isNamed(_gridBefore)) before = s.intAttribute(_val) ?? 0;
      if (!s.selfClosing) {
        d++;
      } else {
        s.next();
      }
    } else if (t == XmlToken.end) {
      d--;
    }
  }
  return (header, before.clamp(0, maxDocTableColumns));
}

/// `w:tcPr`: rozpiętość w kolumnach siatki i scalenie w pionie.
void _readTcPr(XmlScanner s, _TableState t) {
  if (s.selfClosing) {
    s.next();
    return;
  }
  var d = 1;
  while (d > 0) {
    final t3 = s.next();
    if (t3 == XmlToken.eof) break;
    if (t3 == XmlToken.start) {
      if (d == 1 && s.isNamed(_gridSpan)) {
        t.span = (s.intAttribute(_val) ?? 1).clamp(1, maxDocTableColumns);
      }
      if (d == 1 && s.isNamed(_vMerge)) {
        t
          ..merged = true
          ..merge = s.attribute(_val);
      }
      if (!s.selfClosing) {
        d++;
      } else {
        s.next();
      }
    } else if (t3 == XmlToken.end) {
      d--;
    }
  }
}

/// Najgłębsze zagnieżdżenie pól i linków śledzone przez czytnik.
const _maxNesting = 64;

bool _on2(String? v) => v == '1' || v == 'true' || v == 'on';

/// Instrukcja pola: link (`HYPERLINK "adres" \l "kotwica"`) albo obraz z adresu
/// (`INCLUDEPICTURE "adres"`), który nie jest pobierany.
({String? link, DocImage? image}) _parseField(String instr) {
  final text = instr.trim();
  final words = <String>[];
  final re = RegExp(r'"([^"]*)"|(\S+)');
  for (final m in re.allMatches(text)) {
    words.add(m.group(1) ?? m.group(2)!);
  }
  if (words.isEmpty) return (link: null, image: null);
  final kind = words.first.toUpperCase();
  if (kind == 'HYPERLINK') {
    String? url;
    String? anchor;
    for (var k = 1; k < words.length; k++) {
      final w = words[k];
      if (w == r'\l' && k + 1 < words.length) {
        anchor = words[++k];
      } else if (w.startsWith(r'\')) {
        if (k + 1 < words.length && !words[k + 1].startsWith(r'\')) k++;
      } else {
        url ??= w;
      }
    }
    if (url != null && anchor != null) {
      return (link: '$url#$anchor', image: null);
    }
    if (url != null) return (link: url, image: null);
    if (anchor != null) return (link: '#$anchor', image: null);
  }
  if (kind == 'INCLUDEPICTURE' && words.length > 1) {
    final url = words
        .skip(1)
        .firstWhere((w) => !w.startsWith(r'\'), orElse: () => '');
    if (url.isNotEmpty) {
      return (
        link: null,
        image: DocImage(url: url, issue: DocImageIssue.external),
      );
    }
  }
  return (link: null, image: null);
}
