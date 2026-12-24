import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutchat/src/preview/document/document_builder.dart';
import 'package:flutchat/src/preview/document/document_model.dart';
import 'package:flutchat/src/preview/text/text_charset.dart';

/// Czytnik RTF (MED-16) prosto z bajtów, bez rekurencji: grupy `{…}` to jawny stos
/// stanów (formatowanie znaków i akapitu, `\uc`, czcionka, miejsce docelowe tekstu).
///
/// Rozpoznaje tekst w stronach kodowych z `\ansicpg` i `\fcharset` czcionek, `\uN`,
/// akapity (nagłówki z poziomu konspektu stylu, listy z gotowym znacznikiem z
/// `\listtext`, wyrównanie, kierunek, wcięcie), tabele (scalenia w poziomie i pionie,
/// tabele zagnieżdżone spłaszczone do komórki), obrazy PNG i JPEG, pola (odnośniki,
/// obrazy z sieci tylko jako adres), zakładki i przypisy. Nagłówki i stopki stron,
/// tabele kolorów, dane osadzonych obiektów i nieznane grupy `{\*…}` są pomijane.
///
/// Zwraca null co kilka tysięcy elementów (web czyta w kawałkach), a na końcu jeden
/// gotowy dokument. Plik, który nie zaczyna się od `{\rtf`, to [DocProblem.corrupted];
/// urwany albo uszkodzony daje to, co udało się przeczytać.
Iterable<DocDocument?> rtfSteps(Uint8List bytes) sync* {
  final start = _rtfStart(bytes);
  if (start < 0) {
    yield DocDocument.failed(DocProblem.corrupted);
    return;
  }
  final reader = _RtfReader(bytes, start);
  try {
    while (reader.step()) {
      yield null;
    }
    reader.close();
  } on DocLimitReached {
    // Builder dodał już uwagę o obcięciu; zostaje początek dokumentu.
  }
  yield reader.builder.finish(title: reader.title);
}

/// Początek `{\rtf` po ewentualnym BOM i odstępach; -1, gdy to nie RTF.
int _rtfStart(Uint8List b) {
  var i = 0;
  if (b.length >= 3 && b[0] == 0xEF && b[1] == 0xBB && b[2] == 0xBF) i = 3;
  while (i < b.length &&
      (b[i] == 0x20 || b[i] == 0x09 || b[i] == 0x0A || b[i] == 0x0D)) {
    i++;
  }
  const magic = [0x7B, 0x5C, 0x72, 0x74, 0x66]; // {\rtf
  if (i + magic.length > b.length) return -1;
  for (var j = 0; j < magic.length; j++) {
    if (b[i + j] != magic[j]) return -1;
  }
  return i;
}

/// Najgłębsze zagnieżdżenie grup ze stanem; głębsze `{` są tylko liczone.
const _maxDepth = 1024;

/// Ile elementów (słów sterujących, nawiasów, kawałków tekstu) między oddaniem wątku.
const _stepTokens = 4000;

/// Najwięcej bajtów między oddaniem wątku (długi tekst albo pomijana grupa).
const _stepBytes = 256 << 10;

/// Tolerancja przy zrównywaniu krawędzi komórek z różnych wierszy (w twipach).
const _snapTwips = 30;

/// Najwięcej komórek wiersza w buforze; dalsze dopisywane do ostatniej.
const _maxRowCells = 256;

/// Najwięcej definicji komórek (`\cellx`) w wierszu.
const _maxCellDefs = 1024;

// Miejsca docelowe tekstu w grupie.
const _dBody = 0;
const _dFonts = 1;
const _dStyles = 2;
const _dStyle = 3;
const _dInfo = 4;
const _dTitle = 5;
const _dLabel = 6;
const _dFieldInst = 7;
const _dPict = 8;
const _dBookmark = 9;
const _dShape = 10;
const _dUpr = 11;

// Co trzeba zrobić, gdy grupa się zamyka.
const _oNone = 0;
const _oStyle = 1;
const _oLabel = 2;
const _oFieldInst = 3;
const _oField = 4;
const _oPict = 5;
const _oBookmark = 6;
const _oNote = 7;
const _oTitle = 8;
const _oShape = 9;

// Bity stylu tylko dla czytnika (ponad bitami [DocStyle]).
const _hidden = 1 << 16;
const _deleted = 1 << 17;
const _hiddenBits = _hidden | _deleted;
const _visibleBits = 0xFFFF;

/// Strona kodowa czcionki Symbol (bajty jako znaki prywatne U+F0xx).
const _cpSymbol = 42;

/// Stan grupy: formatowanie znaków, akapitu i miejsce docelowe tekstu.
final class _Frame {
  int dest = _dBody;
  int owner = _oNone;

  /// Miejsce docelowe sprzed `\upr` (wraca w `\ud`).
  int savedDest = _dBody;
  int style = 0;
  int uc = 1;

  /// Numer czcionki; -1 to domyślna (`\deff`).
  int font = -1;
  String? link;

  /// -1 domyślne, 0 `\ql`, 1 `\qc`, 2 `\qr`, 3 `\qj`.
  int align = -1;
  bool rtl = false;

  /// Wcięcie w twipach.
  int indent = 0;
  int styleIndex = 0;
  int outline = -1;
  bool inTable = false;
  int itap = 0;
  int listLevel = 0;
  int listId = 0;
  bool pageBefore = false;

  void copyFrom(_Frame o) {
    dest = o.dest;
    owner = _oNone;
    savedDest = o.savedDest;
    style = o.style;
    uc = o.uc;
    font = o.font;
    link = o.link;
    align = o.align;
    rtl = o.rtl;
    indent = o.indent;
    styleIndex = o.styleIndex;
    outline = o.outline;
    inTable = o.inTable;
    itap = o.itap;
    listLevel = o.listLevel;
    listId = o.listId;
    pageBefore = o.pageBefore;
  }

  void resetParagraph() {
    align = -1;
    rtl = false;
    indent = 0;
    styleIndex = 0;
    outline = -1;
    inTable = false;
    itap = 0;
    listLevel = 0;
    listId = 0;
    pageBefore = false;
  }
}

/// Własności akapitu w chwili jego końca.
typedef _Props = ({
  int heading,
  int listLevel,
  String? label,
  bool rtl,
  DocAlign align,
  int indent,
  bool pageBefore,
});

/// Akapit czekający w komórce tabeli.
typedef _ParaRec = ({List<Object> items, _Props props});

/// Definicja komórki: prawa krawędź (twipy) i scalenia (0 brak, 1 początek, 2 ciąg dalszy).
typedef _CellDef = ({int right, int h, int v});

/// Zakładka w treści akapitu.
final class _Anchor {
  const _Anchor(this.name);

  final String name;
}

/// Podział strony w treści akapitu.
final class _PageBreak {
  const _PageBreak();
}

/// Pole (`\field`): instrukcja i to, co z niej wynika.
final class _Field {
  final StringBuffer inst = StringBuffer();
  bool parsed = false;
  String? link;
  bool picture = false;
}

/// Wiersz tabeli w buforze: akapity komórek i definicje komórek.
final class _Row {
  _Row(this.cells, this.defs, {required this.rtl, required this.header});

  final List<List<_ParaRec>> cells;
  final List<_CellDef> defs;
  final bool rtl;

  /// Wiersz nagłówka (`\trhdr`), powtarzany przez Worda na każdej stronie.
  final bool header;
}

/// Komórka wiersza po scaleniu w poziomie, z miejscem w siatce kolumn.
final class _Slot {
  _Slot(this.paras, this.right, this.v);

  final List<_ParaRec> paras;
  int? right;
  final int v;
  int col = 0;
  int span = 1;
  int rowSpan = 1;
  bool covered = false;
}

final class _RtfReader {
  _RtfReader(this.bytes, this.pos) : end = bytes.length {
    _frames.add(_Frame());
    _f = _frames[0];
  }

  final Uint8List bytes;
  int pos;
  final int end;
  final DocBuilder builder = DocBuilder();

  final List<_Frame> _frames = [];
  late _Frame _f;
  int _depth = 0;

  /// Grupy ponad [_maxDepth] (bez stanu) i głębokość pomijanej grupy.
  int _overflow = 0;
  int _skipDepth = 0;
  bool _done = false;

  /// Po `\*`: następne słowo to miejsce docelowe, nieznane pomijamy razem z grupą.
  bool _star = false;

  /// Ile znaków zastępczych po `\uN` jeszcze pominąć.
  int _ucSkip = 0;

  /// Pierwszy bajt znaku dwubajtowego i wysoki surogat czekające na dalszy ciąg.
  int _lead = -1;
  int _high = -1;

  // Czcionki i strony kodowe.
  int _ansiCp = 1252;
  int _deff = 0;
  int _defFont = 0;
  final Map<int, int> _fontCharset = {};
  final Map<int, int> _fontCpg = {};
  int? _cacheFont;
  int _cacheCp = 1252;

  // Style akapitu: numer stylu → poziom konspektu.
  final Map<int, int> _styleOutline = {};
  int _sIdx = 0;
  int _sOutline = -1;
  bool _sPara = true;
  bool _sNameDone = false;
  final StringBuffer _sName = StringBuffer();

  final StringBuffer _title = StringBuffer();
  bool _titleDone = false;

  // Bieżący akapit: odcinki tekstu, obrazy, zakładki, podziały strony.
  List<Object> _items = [];
  final StringBuffer _text = StringBuffer();
  int _textStyle = 0;
  String? _textLink;
  String? _paraLabel;
  final StringBuffer _label = StringBuffer();
  bool _labelSymbol = false;
  final StringBuffer _bookmark = StringBuffer();

  // Przypisy.
  bool _inNote = false;

  /// Jeszcze nic nie trafiło do treści przypisu.
  bool _noteStart = false;
  List<Object> _savedItems = [];
  String? _savedLabel;
  int _footnotes = 0;
  int _endnotes = 0;

  final List<_Field> _fields = [];

  // Obraz.
  String? _pictType;
  Uint8List _pict = Uint8List(4096);
  int _pictLen = 0;
  int _pictNibble = -1;
  bool _pictCollect = false;
  bool _pictBig = false;
  bool _pictInShape = false;
  int _imageCount = 0;
  int _imageBytes = 0;

  /// Kształt (`\shp`) dał już obraz albo tekst: jego `\shprslt` to powtórzenie.
  bool _shapeUsed = false;

  /// Za kształtem: jego pole tekstowe skończyło akapit, więc odstęp na początku
  /// następnego to odstęp po kształcie, a nie wcięcie.
  bool _afterShape = false;

  // Tabela.
  final List<_CellDef> _defs = [];
  int _pendH = 0;
  int _pendV = 0;
  bool _rowRtl = false;
  bool _rowHeader = false;
  bool _tableOpen = false;
  bool _builderTable = false;
  List<_ParaRec> _cellParas = [];
  List<List<_ParaRec>> _rowCells = [];
  final List<_Row> _tableRows = [];

  String? get title {
    final t = _title.toString().trim();
    return t.isEmpty ? null : t;
  }

  /// Czyta do [_stepTokens] elementów; false, gdy plik się skończył.
  bool step() {
    var budget = _stepTokens;
    final stop = pos + _stepBytes;
    while (budget > 0 && pos < end && pos < stop && !_done) {
      budget--;
      if (_skipDepth > 0) {
        _skipChunk();
        continue;
      }
      final c = bytes[pos];
      if (c == 0x7B) {
        pos++;
        _open();
      } else if (c == 0x7D) {
        pos++;
        _close();
      } else if (c == 0x5C) {
        pos++;
        _control();
      } else if (c == 0x0D || c == 0x0A) {
        pos++;
      } else {
        _textRun();
      }
    }
    return pos < end && !_done;
  }

  /// Koniec pliku: zamyka przypis, akapit i tabelę.
  void close() {
    _flushPending();
    _flushText();
    if (_inNote) _endNote();
    if (_items.isNotEmpty || _paraLabel != null) _endPara();
    if (_tableOpen || _tableRows.isNotEmpty || _rowCells.isNotEmpty) {
      _closeTable();
    }
  }

  // Grupy.

  void _open() {
    _flushPending();
    _flushText();
    _ucSkip = 0;
    _star = false;
    if (_overflow > 0 || _depth >= _maxDepth) {
      _overflow++;
      return;
    }
    final parent = _frames[_depth];
    _depth++;
    if (_depth == _frames.length) _frames.add(_Frame());
    final f = _frames[_depth]..copyFrom(parent);
    _f = f;
    if (parent.dest == _dStyles) {
      // Każda podgrupa arkusza stylów to jeden styl.
      f
        ..dest = _dStyle
        ..owner = _oStyle;
      _sIdx = 0;
      _sOutline = -1;
      _sPara = true;
      _sNameDone = false;
      _sName.clear();
    }
  }

  void _close() {
    _flushPending();
    _flushText();
    _ucSkip = 0;
    _star = false;
    if (_overflow > 0) {
      _overflow--;
      return;
    }
    if (_depth == 0) {
      _done = true;
      return;
    }
    _finish();
    _depth--;
    _f = _frames[_depth];
    if (_depth == 0) _done = true;
  }

  /// Pomija resztę bieżącej grupy (szybko, bez stanu).
  void _skipGroup() {
    _flushPending();
    _flushText();
    if (_overflow > 0) {
      _overflow--;
    } else {
      if (_depth <= 1) return;
      _finish();
      _depth--;
      _f = _frames[_depth];
    }
    _skipDepth = 1;
  }

  void _skipChunk() {
    var n = 0;
    while (pos < end && n < 65536) {
      final c = bytes[pos++];
      n++;
      if (c == 0x7B) {
        _skipDepth++;
      } else if (c == 0x7D) {
        if (--_skipDepth == 0) return;
      } else if (c == 0x5C && pos < end) {
        final d = bytes[pos];
        if (d == 0x62 &&
            pos + 3 <= end &&
            bytes[pos + 1] == 0x69 &&
            bytes[pos + 2] == 0x6E &&
            (pos + 3 == end || !_isLetter(bytes[pos + 3]))) {
          // \binN: surowe bajty mogą zawierać nawiasy.
          pos += 3;
          final skip = _skipBinary(_readNumber());
          pos += skip;
        } else if (!_isLetter(d)) {
          pos++;
        }
      }
    }
  }

  /// Liczba po słowie sterującym (z odstępem po niej); 0, gdy jej nie ma.
  int _readNumber() {
    var neg = false;
    if (pos + 1 < end && bytes[pos] == 0x2D && _isDigit(bytes[pos + 1])) {
      neg = true;
      pos++;
    }
    var value = 0;
    var digits = 0;
    while (pos < end && _isDigit(bytes[pos])) {
      if (digits < 10) value = value * 10 + bytes[pos] - 0x30;
      digits++;
      pos++;
    }
    if (pos < end && bytes[pos] == 0x20) pos++;
    return neg ? -value : value;
  }

  /// Ile bajtów pominąć po `\binN` (nie dalej niż koniec pliku).
  int _skipBinary(int n) => n <= 0 ? 0 : math.min(n, end - pos);

  /// Działanie przy końcu grupy, która coś zaczęła.
  void _finish() {
    switch (_f.owner) {
      case _oStyle:
        if (_sPara) {
          var level = _sOutline;
          if (level < 0) level = _headingFromName(_sName.toString());
          if (level >= 0 && level < 9 && _styleOutline.length < 4096) {
            _styleOutline[_sIdx] = level;
          }
        }
      case _oLabel:
        _paraLabel = _labelText();
      case _oFieldInst:
        if (_fields.isNotEmpty && !_fields.last.parsed) {
          _parseField(_fields.last);
        }
      case _oField:
        if (_fields.isNotEmpty) _fields.removeLast();
      case _oPict:
        _finishPict();
      case _oBookmark:
        final name = _bookmark.toString().trim();
        if (name.isNotEmpty) _items.add(_Anchor(name));
      case _oNote:
        _endNote();
      case _oTitle:
        _titleDone = true;
      case _oShape:
        _afterShape = true;
    }
  }

  // Słowa sterujące.

  void _control() {
    if (pos >= end) return;
    final c = bytes[pos];
    if (!_isLetter(c)) {
      pos++;
      _symbol(c);
      return;
    }
    final start = pos;
    while (pos < end && _isLetter(bytes[pos])) {
      pos++;
    }
    final nameEnd = pos;
    final hasParam =
        pos < end &&
        (_isDigit(bytes[pos]) ||
            (bytes[pos] == 0x2D && pos + 1 < end && _isDigit(bytes[pos + 1])));
    final param = _readNumber().clamp(-0x7FFFFFFF, 0x7FFFFFFF);
    final name = nameEnd - start > 32
        ? ''
        : String.fromCharCodes(bytes, start, nameEnd);
    _word(name, param, hasParam);
  }

  void _symbol(int c) {
    _star = false;
    switch (c) {
      case 0x27: // \'hh
        final h1 = pos < end ? _hexValues[bytes[pos]] : -1;
        if (h1 < 0) return;
        pos++;
        final h2 = pos < end ? _hexValues[bytes[pos]] : -1;
        var value = h1;
        if (h2 >= 0) {
          value = h1 * 16 + h2;
          pos++;
        }
        _byte(value);
      case 0x5C || 0x7B || 0x7D:
        _special(c);
      case 0x7E: // \~
        _special(0xA0);
      case 0x5F: // \_
        _special(0x2011);
      case 0x2D: // \- (miękki dywiz)
        if (_ucSkip > 0) _ucSkip--;
      case 0x2A: // \*
        _star = true;
      case 0x0A || 0x0D:
        _ucSkip = 0;
        _flushText();
        if (_f.dest == _dBody) _endPara();
    }
  }

  void _special(int code) {
    if (_ucSkip > 0) {
      _ucSkip--;
      return;
    }
    _out(code);
  }

  void _word(String name, int param, bool hasParam) {
    final star = _star;
    _star = false;
    final ch = _charWords[name];
    if (ch != null && !star) {
      _special(ch);
      return;
    }
    final id = _words[name] ?? 0;
    if (star && (id == 0 || id >= _wFirstProperty)) {
      _skipGroup();
      return;
    }
    if (id == _wU) {
      if (_ucSkip > 0) {
        _ucSkip--;
        return;
      }
      if (!hasParam) return;
      final code = param < 0 ? param + 65536 : param;
      _out(code >= 0 && code <= 0xFFFF ? code : replacementChar);
      _ucSkip = _f.uc;
      return;
    }
    if (id == _wBin) {
      final n = _skipBinary(hasParam ? param : 0);
      if (_ucSkip > 0) {
        _ucSkip--;
      } else if (_f.dest == _dPict) {
        for (var i = 0; i < n; i++) {
          _pictByte(bytes[pos + i]);
        }
      }
      pos += n;
      return;
    }
    _ucSkip = 0;
    _flushText();
    if (id == 0) return;
    if (id < _wFirstProperty) {
      _destination(id);
    } else {
      _property(id, param, hasParam);
    }
  }

  void _destination(int id) {
    if (_overflow > 0) {
      _skipGroup();
      return;
    }
    if (_depth <= 1) return;
    final f = _f;
    switch (id) {
      case _wSkip:
        _skipGroup();
      case _wFonttbl:
        f.dest = _dFonts;
      case _wStylesheet:
        f.dest = _dStyles;
      case _wInfo:
        f.dest = _dInfo;
      case _wTitle:
        if (f.dest != _dInfo || _titleDone) {
          _skipGroup();
          return;
        }
        f
          ..dest = _dTitle
          ..owner = _oTitle;
      case _wListtext:
        if (f.dest != _dBody) {
          _skipGroup();
          return;
        }
        f
          ..dest = _dLabel
          ..owner = _oLabel;
        _label.clear();
        _labelSymbol = false;
      case _wField:
        if (f.dest != _dBody) {
          _skipGroup();
          return;
        }
        _fields.add(_Field());
        f.owner = _oField;
      case _wFldinst:
        if (f.dest != _dBody || _fields.isEmpty) {
          _skipGroup();
          return;
        }
        f
          ..dest = _dFieldInst
          ..owner = _oFieldInst;
      case _wFldrslt:
        if (f.dest != _dBody) {
          _skipGroup();
          return;
        }
        if (_fields.isEmpty) return;
        final field = _fields.last;
        if (!field.parsed) _parseField(field);
        if (field.picture) {
          // Obraz z sieci już jest jako adres; wynik pola to jego kopia.
          _skipGroup();
          return;
        }
        if (field.link != null) f.link = field.link;
      case _wPict:
        // Kształt pokazuje jeden obraz: LibreOffice zapisuje ten sam obraz jeszcze raz
        // jako wypełnienie (`fillBlip`), więc drugi obraz kształtu jest pomijany.
        if ((f.dest != _dBody && f.dest != _dShape) ||
            (f.dest == _dShape && _shapeUsed)) {
          _skipGroup();
          return;
        }
        _pictInShape = f.dest == _dShape;
        f
          ..dest = _dPict
          ..owner = _oPict;
        _pictType = null;
        _pictLen = 0;
        _pictNibble = -1;
        _pictBig = false;
        _pictCollect =
            !_inNote &&
            _imageCount < maxDocImages &&
            _imageBytes < maxDocImageBytes &&
            builder.acceptsImages;
      case _wBkmkstart:
        if (f.dest != _dBody) {
          _skipGroup();
          return;
        }
        f
          ..dest = _dBookmark
          ..owner = _oBookmark;
        _bookmark.clear();
      case _wFootnote:
        if (f.dest != _dBody || _inNote) {
          _skipGroup();
          return;
        }
        _startNote(f);
      case _wShp:
        _shapeUsed = false;
        f.owner = _oShape;
      case _wShpinst:
        f.dest = _dShape;
      case _wShptxt:
        if (f.dest == _dShape) {
          f.dest = _dBody;
          _shapeUsed = true;
        }
      case _wShprslt:
        if (_shapeUsed) _skipGroup();
      case _wUpr:
        f
          ..savedDest = f.dest
          ..dest = _dUpr;
      case _wUd:
        if (f.dest == _dUpr) f.dest = f.savedDest;
      case _wTransparent:
        break;
    }
  }

  void _property(int id, int param, bool hasParam) {
    final f = _f;
    final on = !hasParam || param != 0;
    switch (id) {
      case _wPar || _wSect:
        if (f.dest == _dBody) _endPara();
      case _wPard:
        f.resetParagraph();
      case _wPlain:
        f
          ..style = 0
          ..font = -1;
      case _wB:
        f.style = _flag(f.style, DocStyle.bold, on);
      case _wI:
        f.style = _flag(f.style, DocStyle.italic, on);
      case _wUl:
        f.style = _flag(f.style, DocStyle.underline, on);
      case _wUlnone:
        f.style &= ~DocStyle.underline;
      case _wStrike:
        f.style = _flag(f.style, DocStyle.strike, on);
      case _wSuper:
        f.style = (f.style | DocStyle.superscript) & ~DocStyle.subscript;
      case _wSub:
        f.style = (f.style | DocStyle.subscript) & ~DocStyle.superscript;
      case _wNosupersub:
        f.style &= ~(DocStyle.superscript | DocStyle.subscript);
      case _wUp:
        f.style = on
            ? (f.style | DocStyle.superscript) & ~DocStyle.subscript
            : f.style & ~DocStyle.superscript;
      case _wDn:
        f.style = on
            ? (f.style | DocStyle.subscript) & ~DocStyle.superscript
            : f.style & ~DocStyle.subscript;
      case _wV:
        f.style = _flag(f.style, _hidden, on);
      case _wDeleted:
        f.style = _flag(f.style, _deleted, on);
      case _wQl:
        f.align = 0;
      case _wQc:
        f.align = 1;
      case _wQr:
        f.align = 2;
      case _wQj:
        f.align = 3;
      case _wRtlpar:
        f.rtl = true;
      case _wLtrpar:
        f.rtl = false;
      case _wLi:
        f.indent = param;
      case _wOutlinelevel:
        if (f.dest == _dStyle) {
          _sOutline = param;
        } else {
          f.outline = param;
        }
      case _wS:
        if (f.dest == _dStyle) {
          _sIdx = param;
        } else {
          f.styleIndex = param;
        }
      case _wCs:
        if (f.dest == _dStyle) _sPara = false;
      case _wIntbl:
        f.inTable = true;
      case _wItap:
        f.itap = param.clamp(0, 64);
      case _wIlvl:
        f.listLevel = param.clamp(0, maxDocListLevel);
      case _wLs:
        f.listId = param;
      case _wPagebb:
        f.pageBefore = on;
      case _wPage:
        if (f.dest == _dBody) _items.add(const _PageBreak());
      case _wCell:
        if (f.dest == _dBody) _endCell();
      case _wRow:
        if (f.dest == _dBody) _endRow();
      case _wNestcell || _wNestrow:
        if (f.dest == _dBody) _endPara();
      case _wTrowd:
        _defs.clear();
        _pendH = 0;
        _pendV = 0;
        _rowRtl = false;
        _rowHeader = false;
      case _wCellx:
        if (_defs.length < _maxCellDefs) {
          _defs.add((right: param, h: _pendH, v: _pendV));
        }
        _pendH = 0;
        _pendV = 0;
      case _wClmgf:
        _pendH = 1;
      case _wClmrg:
        _pendH = 2;
      case _wClvmgf:
        _pendV = 1;
      case _wClvmrg:
        _pendV = 2;
      case _wRtlrow:
        _rowRtl = true;
      case _wTrhdr:
        _rowHeader = true;
      case _wF:
        if (f.dest == _dFonts) {
          _defFont = param;
        } else {
          f.font = param;
        }
      case _wFcharset:
        if (f.dest == _dFonts && _fontCharset.length < 4096) {
          _fontCharset[_defFont] = param;
          _cacheFont = null;
        }
      case _wCpg:
        if (f.dest == _dFonts && _fontCpg.length < 4096) {
          _fontCpg[_defFont] = param;
          _cacheFont = null;
        }
      case _wDeff:
        _deff = param;
        _cacheFont = null;
      case _wAnsicpg:
        if (_knownCp(param)) _ansiCp = param;
        _cacheFont = null;
      case _wAnsi:
        _ansiCp = 1252;
        _cacheFont = null;
      case _wMac:
        _ansiCp = 10000;
        _cacheFont = null;
      case _wPc:
        _ansiCp = 437;
        _cacheFont = null;
      case _wPca:
        _ansiCp = 850;
        _cacheFont = null;
      case _wUc:
        f.uc = param.clamp(0, 32);
      case _wPngblip:
        _pictKind('PNG');
      case _wJpegblip:
        _pictKind('JPEG');
      case _wEmfblip:
        _pictKind('EMF');
      case _wWmetafile:
        _pictKind('WMF');
      case _wMacpict:
        _pictKind('PICT');
      case _wDibitmap:
        _pictKind('DIB');
      case _wWbitmap:
        _pictKind('DDB');
      case _wPmmetafile:
        _pictKind('PM');
    }
  }

  static int _flag(int style, int bit, bool on) =>
      on ? style | bit : style & ~bit;

  // Tekst.

  void _textRun() {
    final f = _f;
    _star = false;
    var n = 0;
    switch (f.dest) {
      case _dPict:
        // Dane obrazu szesnastkowo; odstępy i inne znaki pomijane.
        while (pos < end && n < 65536) {
          final b = bytes[pos];
          if (b == 0x5C || b == 0x7B || b == 0x7D) break;
          pos++;
          n++;
          final v = _hexValues[b];
          if (v < 0) continue;
          if (_pictNibble < 0) {
            _pictNibble = v;
          } else {
            _pictByte(_pictNibble << 4 | v);
            _pictNibble = -1;
          }
        }
        return;
      case _dBody || _dStyle || _dTitle || _dLabel || _dFieldInst || _dBookmark:
        break;
      default:
        // Tekst bez znaczenia (tablica czcionek, informacje, kształt).
        while (pos < end && n < 65536) {
          final b = bytes[pos];
          if (b == 0x5C || b == 0x7B || b == 0x7D) break;
          pos++;
          n++;
        }
        return;
    }
    final cp = _cp();
    if (f.dest == _dBody &&
        _ucSkip == 0 &&
        _lead < 0 &&
        _high < 0 &&
        f.style & _hiddenBits == 0 &&
        !_isDbcs(cp) &&
        cp != _cpSymbol) {
      // Szybka ścieżka: zwykły tekst w jednobajtowej stronie kodowej.
      final table = _table(cp);
      if (_text.isEmpty) {
        _textStyle = f.style & _visibleBits;
        _textLink = f.link;
      }
      while (pos < end && n < 8192) {
        final b = bytes[pos];
        if (b == 0x5C || b == 0x7B || b == 0x7D) break;
        pos++;
        n++;
        if (b >= 0x80) {
          _text.writeCharCode(table[b - 0x80]);
        } else if (b >= 0x20 || b == 0x09) {
          _text.writeCharCode(b);
        }
      }
      return;
    }
    while (pos < end && n < 4096) {
      final b = bytes[pos];
      if (b == 0x5C || b == 0x7B || b == 0x7D) break;
      pos++;
      n++;
      if (b == 0x0D || b == 0x0A) continue;
      if (b == 0x09) {
        _special(0x09);
      } else if (b >= 0x20) {
        _byte(b);
      }
    }
  }

  /// Bajt tekstu (dosłowny albo `\'hh`) w stronie kodowej bieżącej czcionki.
  void _byte(int b) {
    if (_ucSkip > 0) {
      _ucSkip--;
      return;
    }
    final cp = _cp();
    if (_lead >= 0) {
      _lead = -1;
      if (b >= 0x40 && b <= 0xFE && b != 0x7F) {
        // Znak dwubajtowy: bez tablic CJK jeden znak zastępczy na parę.
        _out(replacementChar);
        return;
      }
      _out(replacementChar);
    }
    if (b < 0x80) {
      _out(b);
      return;
    }
    if (_isDbcs(cp)) {
      if (_isLead(cp, b)) {
        _lead = b;
      } else if (cp == 932 && b >= 0xA1 && b <= 0xDF) {
        _out(0xFF61 + b - 0xA1); // katakana połówkowej szerokości
      } else {
        _out(replacementChar);
      }
      return;
    }
    if (cp == _cpSymbol) {
      if (_f.dest == _dLabel) _labelSymbol = true;
      _out(b == 0xB7 ? 0x2022 : 0xF000 + b);
      return;
    }
    _out(_table(cp)[b - 0x80]);
  }

  /// Znak (jednostka UTF-16 albo punkt kodowy) z parowaniem surogatów.
  void _out(int code) {
    if (_lead >= 0) {
      _lead = -1;
      _char(replacementChar);
    }
    if (_high >= 0) {
      final high = _high;
      _high = -1;
      if (code >= 0xDC00 && code <= 0xDFFF) {
        _char(0x10000 + ((high - 0xD800) << 10) + (code - 0xDC00));
        return;
      }
      _char(replacementChar);
    }
    if (code >= 0xD800 && code <= 0xDBFF) {
      _high = code;
    } else if (code >= 0xDC00 && code <= 0xDFFF) {
      _char(replacementChar);
    } else {
      _char(code);
    }
  }

  /// Znak do miejsca docelowego bieżącej grupy.
  void _char(int code) {
    if (code == 0) return;
    final f = _f;
    switch (f.dest) {
      case _dBody:
        if (f.style & _hiddenBits != 0) {
          if (f.style & _deleted != 0) {
            builder.notices.add(DocNotice.trackedDeletions);
          }
          return;
        }
        if (code < 0x20 && code != 0x09 && code != 0x0A) return;
        if (_text.isEmpty) {
          _textStyle = f.style & _visibleBits;
          _textLink = f.link;
        }
        _text.writeCharCode(code);
      case _dStyle:
        if (code == 0x3B) {
          _sNameDone = true;
        } else if (!_sNameDone) {
          _append(_sName, code, 256);
        }
      case _dTitle:
        _append(_title, code, 1000);
      case _dLabel:
        _append(_label, code, 64);
      case _dFieldInst:
        if (_fields.isNotEmpty) _append(_fields.last.inst, code, 8192);
      case _dBookmark:
        _append(_bookmark, code, 256);
    }
  }

  static void _append(StringBuffer to, int code, int max) {
    if (to.length < max) to.writeCharCode(code);
  }

  /// Rozpoczęte znaki (bajt prowadzący, wysoki surogat) bez dalszego ciągu.
  void _flushPending() {
    if (_lead >= 0) {
      _lead = -1;
      _char(replacementChar);
    }
    if (_high >= 0) {
      _high = -1;
      _char(replacementChar);
    }
  }

  /// Zebrany tekst jako odcinek bieżącego akapitu. Wysoki surogat czeka dalej: między
  /// połówkami bywa słowo sterujące (LibreOffice: `\uc0 \u-10179\uc1 \u-8704`).
  void _flushText() {
    if (_lead >= 0) {
      _lead = -1;
      _char(replacementChar);
    }
    if (_text.isEmpty) return;
    var text = _text.toString();
    _text.clear();
    if (_noteStart) {
      // Odstęp po numerze na początku treści przypisu (`\chftn\tab`).
      text = text.trimLeft();
      if (text.isEmpty) return;
      _noteStart = false;
    }
    _items.add(DocRun(text, style: _textStyle, link: _textLink));
  }

  // Strony kodowe.

  int _cp() {
    final font = _f.font < 0 ? _deff : _f.font;
    if (font == _cacheFont) return _cacheCp;
    var cp = _ansiCp;
    final cpg = _fontCpg[font];
    final charset = _fontCharset[font];
    if (cpg != null && _knownCp(cpg)) {
      cp = cpg;
    } else if (charset != null) {
      cp = _charsetCp(charset);
    }
    _cacheFont = font;
    _cacheCp = cp;
    return cp;
  }

  /// Strona kodowa zestawu znaków `\fcharsetN`. ANSI (0) i domyślny (1) to strona
  /// dokumentu z `\ansicpg`.
  int _charsetCp(int charset) => switch (charset) {
    2 => _cpSymbol,
    77 => 10000,
    78 || 128 => 932,
    129 => 949,
    130 => 1361,
    134 => 936,
    136 => 950,
    161 => 1253,
    162 => 1254,
    163 => 1258,
    177 => 1255,
    178 => 1256,
    186 => 1257,
    204 => 1251,
    222 => 874,
    238 => 1250,
    254 => 437,
    255 => 850,
    _ => _ansiCp,
  };

  static bool _knownCp(int cp) =>
      _tables.containsKey(cp) || _isDbcs(cp) || cp == _cpSymbol;

  static bool _isDbcs(int cp) =>
      cp == 932 || cp == 936 || cp == 949 || cp == 950 || cp == 1361;

  static bool _isLead(int cp, int b) => cp == 932
      ? (b >= 0x81 && b <= 0x9F) || (b >= 0xE0 && b <= 0xFC)
      : b >= 0x81 && b <= 0xFE;

  static List<int> _table(int cp) => _tables[cp] ?? _cp1252;

  // Akapity.

  _Props _props() {
    final f = _f;
    var heading = 0;
    if (!_inNote) {
      var level = f.outline;
      if (level < 0) level = _styleOutline[f.styleIndex] ?? -1;
      if (level >= 0 && level < 9) heading = math.min(level + 1, 6);
    }
    var label = _paraLabel;
    // Nagłówek z pustym znacznikiem (numeracja konspektu „brak”) to nie lista.
    if (heading > 0 && label != null && label.isEmpty) label = null;
    final list = label != null || (f.listId > 0 && heading == 0);
    return (
      heading: heading,
      listLevel: list ? f.listLevel : -1,
      label: label,
      rtl: f.rtl,
      align: switch (f.align) {
        0 => f.rtl ? DocAlign.end : DocAlign.start,
        1 => DocAlign.center,
        2 => f.rtl ? DocAlign.start : DocAlign.end,
        3 => DocAlign.justify,
        _ => DocAlign.start,
      },
      indent: list ? 0 : math.max(0, f.indent ~/ 720),
      pageBefore: f.pageBefore && !_inNote,
    );
  }

  /// Koniec akapitu: do przypisu, komórki tabeli albo treści.
  void _endPara({bool cell = false}) {
    _flushText();
    final props = _props();
    final items = _items;
    _paraLabel = null;
    if (_inNote) {
      _emit(items, props);
      items.clear();
      return;
    }
    if (cell || _f.inTable || _f.itap > 0) {
      _tableOpen = true;
      if (items.isNotEmpty) {
        _cellParas.add((items: List.of(items), props: props));
      }
      items.clear();
      return;
    }
    if (_tableOpen) _closeTable();
    _emit(items, props);
    items.clear();
  }

  void _emit(List<Object> items, _Props p) {
    if (p.pageBefore) builder.pageBreak();
    if (items.isEmpty) return;
    builder.startParagraph(
      heading: p.heading,
      listLevel: p.listLevel,
      listLabel: p.label,
      rtl: p.rtl,
      align: p.align,
      indent: p.indent,
      continuation: _afterShape,
    );
    _afterShape = false;
    for (final item in items) {
      switch (item) {
        case final DocRun r:
          builder.text(r.text, style: r.style, link: r.link);
        case final DocImage i:
          builder.image(i);
        case final _Anchor a:
          builder.anchor(a.name);
        case _PageBreak():
          builder.pageBreak();
      }
    }
    builder.endParagraph();
  }

  /// Znacznik listy z `\listtext`/`\pntext` bez końcowego tabulatora; znak z czcionki
  /// symboli (Symbol, Wingdings) to punktor.
  String _labelText() {
    final raw = _label.toString().replaceAll('\t', ' ').trim();
    final out = StringBuffer();
    var count = 0;
    for (final r in raw.runes) {
      out.writeCharCode(r >= 0xF000 && r <= 0xF0FF ? 0x2022 : r);
      count++;
    }
    if (_labelSymbol && count == 1) return '•';
    return out.toString();
  }

  /// Poziom konspektu z nazwy stylu („heading 2”, „Nagłówek 2”); -1, gdy to inny styl.
  static int _headingFromName(String name) {
    final match = _headingName.firstMatch(name.trim().toLowerCase());
    return match == null ? -1 : int.parse(match.group(2)!) - 1;
  }

  // Przypisy.

  void _startNote(_Frame f) {
    final endnote = _nextWordIs('ftnalt');
    final n = endnote ? ++_endnotes : ++_footnotes;
    final label = endnote
        ? formatListNumber(n, DocNumberFormat.lowerRoman)
        : '$n';
    final anchor = endnote ? 'rtf-endnote-$n' : 'rtf-note-$n';
    _items.add(
      DocRun(
        label,
        style: DocStyle.noteRef | DocStyle.superscript,
        link: '#$anchor',
      ),
    );
    _savedItems = _items;
    _savedLabel = _paraLabel;
    _items = [];
    _paraLabel = null;
    _inNote = true;
    _noteStart = true;
    // Treść przypisu nie dziedziczy indeksu górnego znacznika ani odnośnika.
    f
      ..owner = _oNote
      ..style = 0
      ..link = null;
    builder.startNote(label, anchor);
  }

  void _endNote() {
    _endPara();
    builder.endNote();
    _inNote = false;
    _noteStart = false;
    _items = _savedItems;
    _paraLabel = _savedLabel;
    _savedItems = [];
    _savedLabel = null;
  }

  /// Czy następne (po odstępach) jest słowo sterujące [word].
  bool _nextWordIs(String word) {
    var i = pos;
    while (i < end &&
        (bytes[i] == 0x20 || bytes[i] == 0x0D || bytes[i] == 0x0A)) {
      i++;
    }
    if (i >= end || bytes[i] != 0x5C) return false;
    i++;
    for (var j = 0; j < word.length; j++) {
      if (i + j >= end || bytes[i + j] != word.codeUnitAt(j)) return false;
    }
    final after = i + word.length;
    return after >= end || !_isLetter(bytes[after]);
  }

  // Pola.

  void _parseField(_Field field) {
    field.parsed = true;
    final tokens = _fieldTokens(field.inst.toString());
    if (tokens.isEmpty) return;
    String? target;
    String? anchor;
    for (var i = 1; i < tokens.length; i++) {
      final t = tokens[i];
      if (!t.quoted && t.text.startsWith(r'\')) {
        final sw = t.text.toLowerCase();
        if (sw == r'\l') {
          if (i + 1 < tokens.length) anchor = tokens[++i].text;
        } else if (const {r'\o', r'\t', r'\*', r'\@', r'\#'}.contains(sw)) {
          i++;
        }
        continue;
      }
      target ??= t.text;
    }
    switch (tokens.first.text.toUpperCase()) {
      case 'HYPERLINK':
        final hasTarget = target != null && target.isNotEmpty;
        final hasAnchor = anchor != null && anchor.isNotEmpty;
        field.link = hasTarget
            ? (hasAnchor ? '$target#$anchor' : target)
            : (hasAnchor ? '#$anchor' : null);
      case 'INCLUDEPICTURE':
        if (target == null || target.isEmpty) return;
        field.picture = true;
        // Nic nie pobieramy: widok pokaże tylko adres.
        if (!_inNote) {
          _items.add(DocImage(url: target, issue: DocImageIssue.external));
        }
    }
  }

  /// Słowa instrukcji pola; w cudzysłowie razem z odstępami (i `\\` jako `\`).
  static List<({String text, bool quoted})> _fieldTokens(String s) {
    final out = <({String text, bool quoted})>[];
    var i = 0;
    while (i < s.length && out.length < 64) {
      final c = s.codeUnitAt(i);
      if (c <= 0x20) {
        i++;
        continue;
      }
      if (c == 0x22) {
        final close = s.indexOf('"', i + 1);
        final stop = close < 0 ? s.length : close;
        out.add((
          text: s.substring(i + 1, stop).replaceAll(r'\\', r'\'),
          quoted: true,
        ));
        i = stop + 1;
        continue;
      }
      var j = i;
      while (j < s.length && s.codeUnitAt(j) > 0x20) {
        j++;
      }
      out.add((text: s.substring(i, j), quoted: false));
      i = j;
    }
    return out;
  }

  // Obrazy.

  void _pictKind(String kind) {
    if (_f.dest != _dPict) return;
    _pictType = kind;
    if (kind != 'PNG' && kind != 'JPEG') _pictCollect = false;
  }

  void _pictByte(int v) {
    if (!_pictCollect) return;
    if (_pictLen >= maxDocImageFileBytes) {
      _pictBig = true;
      _pictCollect = false;
      return;
    }
    if (_pictLen == _pict.length) {
      final bigger = Uint8List(math.min(_pict.length * 2, maxDocImageFileBytes))
        ..setRange(0, _pictLen, _pict);
      _pict = bigger;
    }
    _pict[_pictLen++] = v;
  }

  void _finishPict() {
    if (_pictInShape) _shapeUsed = true;
    if (_inNote) return;
    final type = _pictType;
    DocImage image;
    if (type != null && type != 'PNG' && type != 'JPEG') {
      image = DocImage(issue: DocImageIssue.unsupported, formatName: type);
    } else if (_pictBig) {
      image = const DocImage(issue: DocImageIssue.tooLarge);
    } else if (!_pictCollect) {
      builder.notices.add(DocNotice.imagesOmitted);
      return;
    } else {
      final data = Uint8List.fromList(
        Uint8List.sublistView(_pict, 0, _pictLen),
      );
      image = docImageFrom(data.isEmpty ? null : data);
      if (image.bytes != null) {
        _imageCount++;
        _imageBytes += data.length;
      }
    }
    if (_pict.length > 1 << 20) _pict = Uint8List(4096);
    _pictLen = 0;
    _items.add(image);
  }

  // Tabele.

  void _endCell() {
    if (_inNote) {
      _endPara();
      return;
    }
    _endPara(cell: true);
    if (_rowCells.length >= _maxRowCells) {
      _rowCells.last.addAll(_cellParas);
    } else {
      _rowCells.add(_cellParas);
    }
    _cellParas = [];
  }

  void _endRow() {
    if (_inNote) {
      _endPara();
      return;
    }
    if (_items.isNotEmpty || _cellParas.isNotEmpty) _endCell();
    _tableOpen = true;
    if (_rowCells.isEmpty) return;
    _tableRows.add(
      _Row(_rowCells, List.of(_defs), rtl: _rowRtl, header: _rowHeader),
    );
    _rowCells = [];
    if (_tableRows.length >= docTableChunkRows) _flushRows();
  }

  void _closeTable() {
    _tableOpen = false;
    if (_cellParas.isNotEmpty) {
      _rowCells.add(_cellParas);
      _cellParas = [];
    }
    if (_rowCells.isNotEmpty) {
      _tableRows.add(
        _Row(_rowCells, List.of(_defs), rtl: _rowRtl, header: _rowHeader),
      );
      _rowCells = [];
    }
    _flushRows();
    if (_builderTable) {
      _builderTable = false;
      builder.endTable();
    }
  }

  /// Przekazuje zebrane wiersze do buildera. Szerokości komórek z krawędzi `\cellx`
  /// wszystkich wierszy kawałka dają siatkę kolumn (komórka szersza niż kolumna to
  /// scalenie w poziomie, jak w Wordzie), `\clmrg` dokleja komórkę do poprzedniej,
  /// a `\clvmrg` wydłuża scalenie w pionie komórki z wiersza wyżej.
  void _flushRows() {
    final rows = _tableRows;
    if (rows.isEmpty) return;
    final layout = <List<_Slot>>[];
    final rights = <int>[];
    for (final row in rows) {
      final slots = <_Slot>[];
      for (var i = 0; i < row.cells.length; i++) {
        final def = i < row.defs.length ? row.defs[i] : null;
        if (def != null && def.h == 2 && slots.isNotEmpty) {
          slots.last
            ..paras.addAll(row.cells[i])
            ..right = def.right;
          continue;
        }
        slots.add(_Slot(row.cells[i], def?.right, def?.v ?? 0));
      }
      for (final s in slots) {
        final right = s.right;
        if (right != null) rights.add(right);
      }
      layout.add(slots);
    }
    final grid = _grid(rights);
    for (final slots in layout) {
      var col = 0;
      var prev = -1;
      for (final s in slots) {
        var span = 1;
        final right = s.right;
        if (grid.isNotEmpty && right != null) {
          final index = _gridIndex(grid, right);
          if (index > prev) {
            span = index - prev;
            prev = index;
          } else {
            prev++;
          }
        } else {
          prev++;
        }
        s
          ..col = col
          ..span = span;
        col += span;
      }
    }
    var open = <int, _Slot>{};
    for (final slots in layout) {
      final next = <int, _Slot>{};
      for (final s in slots) {
        if (s.v == 1) {
          next[s.col] = s;
        } else if (s.v == 2) {
          final first = open[s.col];
          if (first != null && first.span == s.span) {
            first.rowSpan++;
            s.covered = true;
            next[s.col] = first;
          } else {
            next[s.col] = s;
          }
        }
      }
      open = next;
    }
    if (!_builderTable) {
      builder.startTable(rtl: rows.first.rtl);
      _builderTable = true;
    }
    for (var r = 0; r < layout.length; r++) {
      final slots = layout[r];
      builder.startRow(header: rows[r].header);
      for (final s in slots) {
        if (s.covered) continue;
        builder.startCell(colSpan: s.span, rowSpan: s.rowSpan);
        for (final p in s.paras) {
          _emit(p.items, p.props);
        }
        builder.endCell();
      }
      builder.endRow();
    }
    rows.clear();
  }

  /// Krawędzie kolumn: posortowane, bliskie zrównane; puste przy zbyt wielu.
  static List<int> _grid(List<int> rights) {
    if (rights.isEmpty) return const [];
    rights.sort();
    final points = <int>[];
    for (final r in rights) {
      if (points.isEmpty || r - points.last > _snapTwips) {
        points.add(r);
        if (points.length > maxDocTableColumns) return const [];
      }
    }
    return points;
  }

  /// Numer krawędzi siatki dla prawej krawędzi komórki [value].
  static int _gridIndex(List<int> points, int value) {
    var lo = 0;
    var hi = points.length - 1;
    var best = 0;
    while (lo <= hi) {
      final mid = (lo + hi) >> 1;
      if (points[mid] <= value + _snapTwips) {
        best = mid;
        lo = mid + 1;
      } else {
        hi = mid - 1;
      }
    }
    return best;
  }
}

final _headingName = RegExp(r'^(heading|nagłówek)\s*([1-9])$');

bool _isLetter(int c) => (c >= 0x61 && c <= 0x7A) || (c >= 0x41 && c <= 0x5A);

bool _isDigit(int c) => c >= 0x30 && c <= 0x39;

final Int8List _hexValues = () {
  final t = Int8List(256)..fillRange(0, 256, -1);
  for (var i = 0; i < 10; i++) {
    t[0x30 + i] = i;
  }
  for (var i = 0; i < 6; i++) {
    t[0x41 + i] = 10 + i;
    t[0x61 + i] = 10 + i;
  }
  return t;
}();

// Słowa sterujące. Najpierw miejsca docelowe (grupy), potem własności.
const _wSkip = 1;
const _wFonttbl = 2;
const _wStylesheet = 3;
const _wInfo = 4;
const _wTitle = 5;
const _wListtext = 6;
const _wField = 7;
const _wFldinst = 8;
const _wFldrslt = 9;
const _wPict = 10;
const _wBkmkstart = 11;
const _wFootnote = 12;
const _wShp = 13;
const _wShpinst = 14;
const _wShptxt = 15;
const _wShprslt = 16;
const _wUpr = 17;
const _wUd = 18;
const _wTransparent = 19;

const _wFirstProperty = 40;
const _wPar = 40;
const _wSect = 41;
const _wPard = 42;
const _wPlain = 43;
const _wB = 44;
const _wI = 45;
const _wUl = 46;
const _wUlnone = 47;
const _wStrike = 48;
const _wSuper = 49;
const _wSub = 50;
const _wNosupersub = 51;
const _wUp = 52;
const _wDn = 53;
const _wV = 54;
const _wDeleted = 55;
const _wQl = 56;
const _wQc = 57;
const _wQr = 58;
const _wQj = 59;
const _wRtlpar = 60;
const _wLtrpar = 61;
const _wLi = 62;
const _wOutlinelevel = 63;
const _wS = 64;
const _wCs = 65;
const _wIntbl = 66;
const _wItap = 67;
const _wIlvl = 68;
const _wLs = 69;
const _wPagebb = 70;
const _wPage = 71;
const _wCell = 72;
const _wRow = 73;
const _wNestcell = 74;
const _wNestrow = 75;
const _wTrowd = 76;
const _wCellx = 77;
const _wClmgf = 78;
const _wClmrg = 79;
const _wClvmgf = 80;
const _wClvmrg = 81;
const _wRtlrow = 82;
const _wF = 83;
const _wFcharset = 84;
const _wCpg = 85;
const _wDeff = 86;
const _wAnsicpg = 87;
const _wAnsi = 88;
const _wMac = 89;
const _wPc = 90;
const _wPca = 91;
const _wUc = 92;
const _wU = 93;
const _wBin = 94;
const _wChftn = 95;
const _wPngblip = 96;
const _wJpegblip = 97;
const _wEmfblip = 98;
const _wWmetafile = 99;
const _wMacpict = 100;
const _wDibitmap = 101;
const _wWbitmap = 102;
const _wPmmetafile = 103;
const _wTrhdr = 104;

const _words = <String, int>{
  // Grupy pomijane w całości.
  'colortbl': _wSkip,
  'header': _wSkip,
  'headerl': _wSkip,
  'headerr': _wSkip,
  'headerf': _wSkip,
  'footer': _wSkip,
  'footerl': _wSkip,
  'footerr': _wSkip,
  'footerf': _wSkip,
  'listtable': _wSkip,
  'listoverridetable': _wSkip,
  'rsidtbl': _wSkip,
  'generator': _wSkip,
  'xmlnstbl': _wSkip,
  'themedata': _wSkip,
  'colorschememapping': _wSkip,
  'datastore': _wSkip,
  'latentstyles': _wSkip,
  'nonshppict': _wSkip,
  'pn': _wSkip,
  'nonesttables': _wSkip,
  'nesttableprops': _wSkip,
  'revtbl': _wSkip,
  'filetbl': _wSkip,
  'bkmkend': _wSkip,
  'xe': _wSkip,
  'tc': _wSkip,
  'tcn': _wSkip,
  'ftnsep': _wSkip,
  'ftnsepc': _wSkip,
  'ftncn': _wSkip,
  'aftnsep': _wSkip,
  'aftnsepc': _wSkip,
  'aftncn': _wSkip,
  'private': _wSkip,
  'pgdsctbl': _wSkip,
  'author': _wSkip,
  'operator': _wSkip,
  'keywords': _wSkip,
  'subject': _wSkip,
  'doccomm': _wSkip,
  'comment': _wSkip,
  'company': _wSkip,
  'manager': _wSkip,
  'category': _wSkip,
  'hlinkbase': _wSkip,
  'objdata': _wSkip,
  'objclass': _wSkip,
  'picprop': _wSkip,
  'blipuid': _wSkip,
  'listpicture': _wSkip,
  'annotation': _wSkip,
  'atnid': _wSkip,
  'atnauthor': _wSkip,
  'template': _wSkip,
  'docvar': _wSkip,
  'userprops': _wSkip,
  'background': _wSkip,
  'fldtype': _wSkip,
  'formfield': _wSkip,
  'datafield': _wSkip,
  'pgptbl': _wSkip,
  'protusertbl': _wSkip,
  'wgrffmtfilter': _wSkip,
  // Grupy z treścią albo danymi.
  'fonttbl': _wFonttbl,
  'stylesheet': _wStylesheet,
  'info': _wInfo,
  'title': _wTitle,
  'listtext': _wListtext,
  'pntext': _wListtext,
  'field': _wField,
  'fldinst': _wFldinst,
  'fldrslt': _wFldrslt,
  'pict': _wPict,
  'bkmkstart': _wBkmkstart,
  'footnote': _wFootnote,
  'shp': _wShp,
  'shpinst': _wShpinst,
  'shptxt': _wShptxt,
  'shprslt': _wShprslt,
  'upr': _wUpr,
  'ud': _wUd,
  'shppict': _wTransparent,
  'shpgrp': _wTransparent,
  'object': _wTransparent,
  'result': _wTransparent,
  // Akapit i tekst.
  'par': _wPar,
  'sect': _wSect,
  'pard': _wPard,
  'plain': _wPlain,
  'b': _wB,
  'i': _wI,
  'ul': _wUl,
  'uld': _wUl,
  'uldash': _wUl,
  'uldashd': _wUl,
  'uldashdd': _wUl,
  'uldb': _wUl,
  'ulhwave': _wUl,
  'ulldash': _wUl,
  'ulth': _wUl,
  'ulthd': _wUl,
  'ulthdash': _wUl,
  'ulthdashd': _wUl,
  'ulthdashdd': _wUl,
  'ulthldash': _wUl,
  'ululdbwave': _wUl,
  'ulw': _wUl,
  'ulwave': _wUl,
  'ulnone': _wUlnone,
  'strike': _wStrike,
  'striked': _wStrike,
  'super': _wSuper,
  'sub': _wSub,
  'nosupersub': _wNosupersub,
  'up': _wUp,
  'dn': _wDn,
  'v': _wV,
  'deleted': _wDeleted,
  'ql': _wQl,
  'qc': _wQc,
  'qr': _wQr,
  'qj': _wQj,
  'qd': _wQj,
  'rtlpar': _wRtlpar,
  'ltrpar': _wLtrpar,
  'li': _wLi,
  'lin': _wLi,
  'outlinelevel': _wOutlinelevel,
  's': _wS,
  'cs': _wCs,
  'ds': _wCs,
  'ts': _wCs,
  'intbl': _wIntbl,
  'itap': _wItap,
  'ilvl': _wIlvl,
  'ls': _wLs,
  'pagebb': _wPagebb,
  'page': _wPage,
  'cell': _wCell,
  'row': _wRow,
  'nestcell': _wNestcell,
  'nestrow': _wNestrow,
  'trowd': _wTrowd,
  'cellx': _wCellx,
  'clmgf': _wClmgf,
  'clmrg': _wClmrg,
  'clvmgf': _wClvmgf,
  'clvmrg': _wClvmrg,
  'rtlrow': _wRtlrow,
  'trhdr': _wTrhdr,
  'f': _wF,
  'fcharset': _wFcharset,
  'cpg': _wCpg,
  'deff': _wDeff,
  'ansicpg': _wAnsicpg,
  'ansi': _wAnsi,
  'mac': _wMac,
  'pc': _wPc,
  'pca': _wPca,
  'uc': _wUc,
  'u': _wU,
  'bin': _wBin,
  'chftn': _wChftn,
  'pngblip': _wPngblip,
  'jpegblip': _wJpegblip,
  'emfblip': _wEmfblip,
  'wmetafile': _wWmetafile,
  'macpict': _wMacpict,
  'dibitmap': _wDibitmap,
  'wbitmap': _wWbitmap,
  'pmmetafile': _wPmmetafile,
};

/// Słowa sterujące, które są jednym znakiem.
const _charWords = <String, int>{
  'tab': 0x09,
  'line': 0x0A,
  'emdash': 0x2014,
  'endash': 0x2013,
  'lquote': 0x2018,
  'rquote': 0x2019,
  'ldblquote': 0x201C,
  'rdblquote': 0x201D,
  'bullet': 0x2022,
  'emspace': 0x2003,
  'enspace': 0x2002,
  'qmspace': 0x2005,
  'zwj': 0x200D,
  'zwnj': 0x200C,
  'zwbo': 0x200B,
  'ltrmark': 0x200E,
  'rtlmark': 0x200F,
};

/// Jednobajtowe strony kodowe: znaki bajtów 0x80–0xFF (U+FFFD dla pustych miejsc).
const _tables = <int, List<int>>{
  437: _cp437,
  850: _cp850,
  852: _cp852,
  866: _cp866,
  874: _cp874,
  1250: windows1250High,
  1251: _cp1251,
  1252: _cp1252,
  1253: _cp1253,
  1254: _cp1254,
  1255: _cp1255,
  1256: _cp1256,
  1257: _cp1257,
  1258: _cp1258,
  10000: _cp10000,
};

// Tablice wygenerowane z kodeków Pythona (cp437 … cp1258, mac_roman).

const _cp437 = <int>[
  // 0x80
  0x00C7, 0x00FC, 0x00E9, 0x00E2, 0x00E4, 0x00E0, 0x00E5, 0x00E7,
  0x00EA, 0x00EB, 0x00E8, 0x00EF, 0x00EE, 0x00EC, 0x00C4, 0x00C5,
  // 0x90
  0x00C9, 0x00E6, 0x00C6, 0x00F4, 0x00F6, 0x00F2, 0x00FB, 0x00F9,
  0x00FF, 0x00D6, 0x00DC, 0x00A2, 0x00A3, 0x00A5, 0x20A7, 0x0192,
  // 0xA0
  0x00E1, 0x00ED, 0x00F3, 0x00FA, 0x00F1, 0x00D1, 0x00AA, 0x00BA,
  0x00BF, 0x2310, 0x00AC, 0x00BD, 0x00BC, 0x00A1, 0x00AB, 0x00BB,
  // 0xB0
  0x2591, 0x2592, 0x2593, 0x2502, 0x2524, 0x2561, 0x2562, 0x2556,
  0x2555, 0x2563, 0x2551, 0x2557, 0x255D, 0x255C, 0x255B, 0x2510,
  // 0xC0
  0x2514, 0x2534, 0x252C, 0x251C, 0x2500, 0x253C, 0x255E, 0x255F,
  0x255A, 0x2554, 0x2569, 0x2566, 0x2560, 0x2550, 0x256C, 0x2567,
  // 0xD0
  0x2568, 0x2564, 0x2565, 0x2559, 0x2558, 0x2552, 0x2553, 0x256B,
  0x256A, 0x2518, 0x250C, 0x2588, 0x2584, 0x258C, 0x2590, 0x2580,
  // 0xE0
  0x03B1, 0x00DF, 0x0393, 0x03C0, 0x03A3, 0x03C3, 0x00B5, 0x03C4,
  0x03A6, 0x0398, 0x03A9, 0x03B4, 0x221E, 0x03C6, 0x03B5, 0x2229,
  // 0xF0
  0x2261, 0x00B1, 0x2265, 0x2264, 0x2320, 0x2321, 0x00F7, 0x2248,
  0x00B0, 0x2219, 0x00B7, 0x221A, 0x207F, 0x00B2, 0x25A0, 0x00A0,
];

const _cp850 = <int>[
  // 0x80
  0x00C7, 0x00FC, 0x00E9, 0x00E2, 0x00E4, 0x00E0, 0x00E5, 0x00E7,
  0x00EA, 0x00EB, 0x00E8, 0x00EF, 0x00EE, 0x00EC, 0x00C4, 0x00C5,
  // 0x90
  0x00C9, 0x00E6, 0x00C6, 0x00F4, 0x00F6, 0x00F2, 0x00FB, 0x00F9,
  0x00FF, 0x00D6, 0x00DC, 0x00F8, 0x00A3, 0x00D8, 0x00D7, 0x0192,
  // 0xA0
  0x00E1, 0x00ED, 0x00F3, 0x00FA, 0x00F1, 0x00D1, 0x00AA, 0x00BA,
  0x00BF, 0x00AE, 0x00AC, 0x00BD, 0x00BC, 0x00A1, 0x00AB, 0x00BB,
  // 0xB0
  0x2591, 0x2592, 0x2593, 0x2502, 0x2524, 0x00C1, 0x00C2, 0x00C0,
  0x00A9, 0x2563, 0x2551, 0x2557, 0x255D, 0x00A2, 0x00A5, 0x2510,
  // 0xC0
  0x2514, 0x2534, 0x252C, 0x251C, 0x2500, 0x253C, 0x00E3, 0x00C3,
  0x255A, 0x2554, 0x2569, 0x2566, 0x2560, 0x2550, 0x256C, 0x00A4,
  // 0xD0
  0x00F0, 0x00D0, 0x00CA, 0x00CB, 0x00C8, 0x0131, 0x00CD, 0x00CE,
  0x00CF, 0x2518, 0x250C, 0x2588, 0x2584, 0x00A6, 0x00CC, 0x2580,
  // 0xE0
  0x00D3, 0x00DF, 0x00D4, 0x00D2, 0x00F5, 0x00D5, 0x00B5, 0x00FE,
  0x00DE, 0x00DA, 0x00DB, 0x00D9, 0x00FD, 0x00DD, 0x00AF, 0x00B4,
  // 0xF0
  0x00AD, 0x00B1, 0x2017, 0x00BE, 0x00B6, 0x00A7, 0x00F7, 0x00B8,
  0x00B0, 0x00A8, 0x00B7, 0x00B9, 0x00B3, 0x00B2, 0x25A0, 0x00A0,
];

const _cp852 = <int>[
  // 0x80
  0x00C7, 0x00FC, 0x00E9, 0x00E2, 0x00E4, 0x016F, 0x0107, 0x00E7,
  0x0142, 0x00EB, 0x0150, 0x0151, 0x00EE, 0x0179, 0x00C4, 0x0106,
  // 0x90
  0x00C9, 0x0139, 0x013A, 0x00F4, 0x00F6, 0x013D, 0x013E, 0x015A,
  0x015B, 0x00D6, 0x00DC, 0x0164, 0x0165, 0x0141, 0x00D7, 0x010D,
  // 0xA0
  0x00E1, 0x00ED, 0x00F3, 0x00FA, 0x0104, 0x0105, 0x017D, 0x017E,
  0x0118, 0x0119, 0x00AC, 0x017A, 0x010C, 0x015F, 0x00AB, 0x00BB,
  // 0xB0
  0x2591, 0x2592, 0x2593, 0x2502, 0x2524, 0x00C1, 0x00C2, 0x011A,
  0x015E, 0x2563, 0x2551, 0x2557, 0x255D, 0x017B, 0x017C, 0x2510,
  // 0xC0
  0x2514, 0x2534, 0x252C, 0x251C, 0x2500, 0x253C, 0x0102, 0x0103,
  0x255A, 0x2554, 0x2569, 0x2566, 0x2560, 0x2550, 0x256C, 0x00A4,
  // 0xD0
  0x0111, 0x0110, 0x010E, 0x00CB, 0x010F, 0x0147, 0x00CD, 0x00CE,
  0x011B, 0x2518, 0x250C, 0x2588, 0x2584, 0x0162, 0x016E, 0x2580,
  // 0xE0
  0x00D3, 0x00DF, 0x00D4, 0x0143, 0x0144, 0x0148, 0x0160, 0x0161,
  0x0154, 0x00DA, 0x0155, 0x0170, 0x00FD, 0x00DD, 0x0163, 0x00B4,
  // 0xF0
  0x00AD, 0x02DD, 0x02DB, 0x02C7, 0x02D8, 0x00A7, 0x00F7, 0x00B8,
  0x00B0, 0x00A8, 0x02D9, 0x0171, 0x0158, 0x0159, 0x25A0, 0x00A0,
];

const _cp866 = <int>[
  // 0x80
  0x0410, 0x0411, 0x0412, 0x0413, 0x0414, 0x0415, 0x0416, 0x0417,
  0x0418, 0x0419, 0x041A, 0x041B, 0x041C, 0x041D, 0x041E, 0x041F,
  // 0x90
  0x0420, 0x0421, 0x0422, 0x0423, 0x0424, 0x0425, 0x0426, 0x0427,
  0x0428, 0x0429, 0x042A, 0x042B, 0x042C, 0x042D, 0x042E, 0x042F,
  // 0xA0
  0x0430, 0x0431, 0x0432, 0x0433, 0x0434, 0x0435, 0x0436, 0x0437,
  0x0438, 0x0439, 0x043A, 0x043B, 0x043C, 0x043D, 0x043E, 0x043F,
  // 0xB0
  0x2591, 0x2592, 0x2593, 0x2502, 0x2524, 0x2561, 0x2562, 0x2556,
  0x2555, 0x2563, 0x2551, 0x2557, 0x255D, 0x255C, 0x255B, 0x2510,
  // 0xC0
  0x2514, 0x2534, 0x252C, 0x251C, 0x2500, 0x253C, 0x255E, 0x255F,
  0x255A, 0x2554, 0x2569, 0x2566, 0x2560, 0x2550, 0x256C, 0x2567,
  // 0xD0
  0x2568, 0x2564, 0x2565, 0x2559, 0x2558, 0x2552, 0x2553, 0x256B,
  0x256A, 0x2518, 0x250C, 0x2588, 0x2584, 0x258C, 0x2590, 0x2580,
  // 0xE0
  0x0440, 0x0441, 0x0442, 0x0443, 0x0444, 0x0445, 0x0446, 0x0447,
  0x0448, 0x0449, 0x044A, 0x044B, 0x044C, 0x044D, 0x044E, 0x044F,
  // 0xF0
  0x0401, 0x0451, 0x0404, 0x0454, 0x0407, 0x0457, 0x040E, 0x045E,
  0x00B0, 0x2219, 0x00B7, 0x221A, 0x2116, 0x00A4, 0x25A0, 0x00A0,
];

const _cp874 = <int>[
  // 0x80
  0x20AC, 0xFFFD, 0xFFFD, 0xFFFD, 0xFFFD, 0x2026, 0xFFFD, 0xFFFD,
  0xFFFD, 0xFFFD, 0xFFFD, 0xFFFD, 0xFFFD, 0xFFFD, 0xFFFD, 0xFFFD,
  // 0x90
  0xFFFD, 0x2018, 0x2019, 0x201C, 0x201D, 0x2022, 0x2013, 0x2014,
  0xFFFD, 0xFFFD, 0xFFFD, 0xFFFD, 0xFFFD, 0xFFFD, 0xFFFD, 0xFFFD,
  // 0xA0
  0x00A0, 0x0E01, 0x0E02, 0x0E03, 0x0E04, 0x0E05, 0x0E06, 0x0E07,
  0x0E08, 0x0E09, 0x0E0A, 0x0E0B, 0x0E0C, 0x0E0D, 0x0E0E, 0x0E0F,
  // 0xB0
  0x0E10, 0x0E11, 0x0E12, 0x0E13, 0x0E14, 0x0E15, 0x0E16, 0x0E17,
  0x0E18, 0x0E19, 0x0E1A, 0x0E1B, 0x0E1C, 0x0E1D, 0x0E1E, 0x0E1F,
  // 0xC0
  0x0E20, 0x0E21, 0x0E22, 0x0E23, 0x0E24, 0x0E25, 0x0E26, 0x0E27,
  0x0E28, 0x0E29, 0x0E2A, 0x0E2B, 0x0E2C, 0x0E2D, 0x0E2E, 0x0E2F,
  // 0xD0
  0x0E30, 0x0E31, 0x0E32, 0x0E33, 0x0E34, 0x0E35, 0x0E36, 0x0E37,
  0x0E38, 0x0E39, 0x0E3A, 0xFFFD, 0xFFFD, 0xFFFD, 0xFFFD, 0x0E3F,
  // 0xE0
  0x0E40, 0x0E41, 0x0E42, 0x0E43, 0x0E44, 0x0E45, 0x0E46, 0x0E47,
  0x0E48, 0x0E49, 0x0E4A, 0x0E4B, 0x0E4C, 0x0E4D, 0x0E4E, 0x0E4F,
  // 0xF0
  0x0E50, 0x0E51, 0x0E52, 0x0E53, 0x0E54, 0x0E55, 0x0E56, 0x0E57,
  0x0E58, 0x0E59, 0x0E5A, 0x0E5B, 0xFFFD, 0xFFFD, 0xFFFD, 0xFFFD,
];

const _cp1251 = <int>[
  // 0x80
  0x0402, 0x0403, 0x201A, 0x0453, 0x201E, 0x2026, 0x2020, 0x2021,
  0x20AC, 0x2030, 0x0409, 0x2039, 0x040A, 0x040C, 0x040B, 0x040F,
  // 0x90
  0x0452, 0x2018, 0x2019, 0x201C, 0x201D, 0x2022, 0x2013, 0x2014,
  0xFFFD, 0x2122, 0x0459, 0x203A, 0x045A, 0x045C, 0x045B, 0x045F,
  // 0xA0
  0x00A0, 0x040E, 0x045E, 0x0408, 0x00A4, 0x0490, 0x00A6, 0x00A7,
  0x0401, 0x00A9, 0x0404, 0x00AB, 0x00AC, 0x00AD, 0x00AE, 0x0407,
  // 0xB0
  0x00B0, 0x00B1, 0x0406, 0x0456, 0x0491, 0x00B5, 0x00B6, 0x00B7,
  0x0451, 0x2116, 0x0454, 0x00BB, 0x0458, 0x0405, 0x0455, 0x0457,
  // 0xC0
  0x0410, 0x0411, 0x0412, 0x0413, 0x0414, 0x0415, 0x0416, 0x0417,
  0x0418, 0x0419, 0x041A, 0x041B, 0x041C, 0x041D, 0x041E, 0x041F,
  // 0xD0
  0x0420, 0x0421, 0x0422, 0x0423, 0x0424, 0x0425, 0x0426, 0x0427,
  0x0428, 0x0429, 0x042A, 0x042B, 0x042C, 0x042D, 0x042E, 0x042F,
  // 0xE0
  0x0430, 0x0431, 0x0432, 0x0433, 0x0434, 0x0435, 0x0436, 0x0437,
  0x0438, 0x0439, 0x043A, 0x043B, 0x043C, 0x043D, 0x043E, 0x043F,
  // 0xF0
  0x0440, 0x0441, 0x0442, 0x0443, 0x0444, 0x0445, 0x0446, 0x0447,
  0x0448, 0x0449, 0x044A, 0x044B, 0x044C, 0x044D, 0x044E, 0x044F,
];

const _cp1252 = <int>[
  // 0x80
  0x20AC, 0xFFFD, 0x201A, 0x0192, 0x201E, 0x2026, 0x2020, 0x2021,
  0x02C6, 0x2030, 0x0160, 0x2039, 0x0152, 0xFFFD, 0x017D, 0xFFFD,
  // 0x90
  0xFFFD, 0x2018, 0x2019, 0x201C, 0x201D, 0x2022, 0x2013, 0x2014,
  0x02DC, 0x2122, 0x0161, 0x203A, 0x0153, 0xFFFD, 0x017E, 0x0178,
  // 0xA0
  0x00A0, 0x00A1, 0x00A2, 0x00A3, 0x00A4, 0x00A5, 0x00A6, 0x00A7,
  0x00A8, 0x00A9, 0x00AA, 0x00AB, 0x00AC, 0x00AD, 0x00AE, 0x00AF,
  // 0xB0
  0x00B0, 0x00B1, 0x00B2, 0x00B3, 0x00B4, 0x00B5, 0x00B6, 0x00B7,
  0x00B8, 0x00B9, 0x00BA, 0x00BB, 0x00BC, 0x00BD, 0x00BE, 0x00BF,
  // 0xC0
  0x00C0, 0x00C1, 0x00C2, 0x00C3, 0x00C4, 0x00C5, 0x00C6, 0x00C7,
  0x00C8, 0x00C9, 0x00CA, 0x00CB, 0x00CC, 0x00CD, 0x00CE, 0x00CF,
  // 0xD0
  0x00D0, 0x00D1, 0x00D2, 0x00D3, 0x00D4, 0x00D5, 0x00D6, 0x00D7,
  0x00D8, 0x00D9, 0x00DA, 0x00DB, 0x00DC, 0x00DD, 0x00DE, 0x00DF,
  // 0xE0
  0x00E0, 0x00E1, 0x00E2, 0x00E3, 0x00E4, 0x00E5, 0x00E6, 0x00E7,
  0x00E8, 0x00E9, 0x00EA, 0x00EB, 0x00EC, 0x00ED, 0x00EE, 0x00EF,
  // 0xF0
  0x00F0, 0x00F1, 0x00F2, 0x00F3, 0x00F4, 0x00F5, 0x00F6, 0x00F7,
  0x00F8, 0x00F9, 0x00FA, 0x00FB, 0x00FC, 0x00FD, 0x00FE, 0x00FF,
];

const _cp1253 = <int>[
  // 0x80
  0x20AC, 0xFFFD, 0x201A, 0x0192, 0x201E, 0x2026, 0x2020, 0x2021,
  0xFFFD, 0x2030, 0xFFFD, 0x2039, 0xFFFD, 0xFFFD, 0xFFFD, 0xFFFD,
  // 0x90
  0xFFFD, 0x2018, 0x2019, 0x201C, 0x201D, 0x2022, 0x2013, 0x2014,
  0xFFFD, 0x2122, 0xFFFD, 0x203A, 0xFFFD, 0xFFFD, 0xFFFD, 0xFFFD,
  // 0xA0
  0x00A0, 0x0385, 0x0386, 0x00A3, 0x00A4, 0x00A5, 0x00A6, 0x00A7,
  0x00A8, 0x00A9, 0xFFFD, 0x00AB, 0x00AC, 0x00AD, 0x00AE, 0x2015,
  // 0xB0
  0x00B0, 0x00B1, 0x00B2, 0x00B3, 0x0384, 0x00B5, 0x00B6, 0x00B7,
  0x0388, 0x0389, 0x038A, 0x00BB, 0x038C, 0x00BD, 0x038E, 0x038F,
  // 0xC0
  0x0390, 0x0391, 0x0392, 0x0393, 0x0394, 0x0395, 0x0396, 0x0397,
  0x0398, 0x0399, 0x039A, 0x039B, 0x039C, 0x039D, 0x039E, 0x039F,
  // 0xD0
  0x03A0, 0x03A1, 0xFFFD, 0x03A3, 0x03A4, 0x03A5, 0x03A6, 0x03A7,
  0x03A8, 0x03A9, 0x03AA, 0x03AB, 0x03AC, 0x03AD, 0x03AE, 0x03AF,
  // 0xE0
  0x03B0, 0x03B1, 0x03B2, 0x03B3, 0x03B4, 0x03B5, 0x03B6, 0x03B7,
  0x03B8, 0x03B9, 0x03BA, 0x03BB, 0x03BC, 0x03BD, 0x03BE, 0x03BF,
  // 0xF0
  0x03C0, 0x03C1, 0x03C2, 0x03C3, 0x03C4, 0x03C5, 0x03C6, 0x03C7,
  0x03C8, 0x03C9, 0x03CA, 0x03CB, 0x03CC, 0x03CD, 0x03CE, 0xFFFD,
];

const _cp1254 = <int>[
  // 0x80
  0x20AC, 0xFFFD, 0x201A, 0x0192, 0x201E, 0x2026, 0x2020, 0x2021,
  0x02C6, 0x2030, 0x0160, 0x2039, 0x0152, 0xFFFD, 0xFFFD, 0xFFFD,
  // 0x90
  0xFFFD, 0x2018, 0x2019, 0x201C, 0x201D, 0x2022, 0x2013, 0x2014,
  0x02DC, 0x2122, 0x0161, 0x203A, 0x0153, 0xFFFD, 0xFFFD, 0x0178,
  // 0xA0
  0x00A0, 0x00A1, 0x00A2, 0x00A3, 0x00A4, 0x00A5, 0x00A6, 0x00A7,
  0x00A8, 0x00A9, 0x00AA, 0x00AB, 0x00AC, 0x00AD, 0x00AE, 0x00AF,
  // 0xB0
  0x00B0, 0x00B1, 0x00B2, 0x00B3, 0x00B4, 0x00B5, 0x00B6, 0x00B7,
  0x00B8, 0x00B9, 0x00BA, 0x00BB, 0x00BC, 0x00BD, 0x00BE, 0x00BF,
  // 0xC0
  0x00C0, 0x00C1, 0x00C2, 0x00C3, 0x00C4, 0x00C5, 0x00C6, 0x00C7,
  0x00C8, 0x00C9, 0x00CA, 0x00CB, 0x00CC, 0x00CD, 0x00CE, 0x00CF,
  // 0xD0
  0x011E, 0x00D1, 0x00D2, 0x00D3, 0x00D4, 0x00D5, 0x00D6, 0x00D7,
  0x00D8, 0x00D9, 0x00DA, 0x00DB, 0x00DC, 0x0130, 0x015E, 0x00DF,
  // 0xE0
  0x00E0, 0x00E1, 0x00E2, 0x00E3, 0x00E4, 0x00E5, 0x00E6, 0x00E7,
  0x00E8, 0x00E9, 0x00EA, 0x00EB, 0x00EC, 0x00ED, 0x00EE, 0x00EF,
  // 0xF0
  0x011F, 0x00F1, 0x00F2, 0x00F3, 0x00F4, 0x00F5, 0x00F6, 0x00F7,
  0x00F8, 0x00F9, 0x00FA, 0x00FB, 0x00FC, 0x0131, 0x015F, 0x00FF,
];

const _cp1255 = <int>[
  // 0x80
  0x20AC, 0xFFFD, 0x201A, 0x0192, 0x201E, 0x2026, 0x2020, 0x2021,
  0x02C6, 0x2030, 0xFFFD, 0x2039, 0xFFFD, 0xFFFD, 0xFFFD, 0xFFFD,
  // 0x90
  0xFFFD, 0x2018, 0x2019, 0x201C, 0x201D, 0x2022, 0x2013, 0x2014,
  0x02DC, 0x2122, 0xFFFD, 0x203A, 0xFFFD, 0xFFFD, 0xFFFD, 0xFFFD,
  // 0xA0
  0x00A0, 0x00A1, 0x00A2, 0x00A3, 0x20AA, 0x00A5, 0x00A6, 0x00A7,
  0x00A8, 0x00A9, 0x00D7, 0x00AB, 0x00AC, 0x00AD, 0x00AE, 0x00AF,
  // 0xB0
  0x00B0, 0x00B1, 0x00B2, 0x00B3, 0x00B4, 0x00B5, 0x00B6, 0x00B7,
  0x00B8, 0x00B9, 0x00F7, 0x00BB, 0x00BC, 0x00BD, 0x00BE, 0x00BF,
  // 0xC0
  0x05B0, 0x05B1, 0x05B2, 0x05B3, 0x05B4, 0x05B5, 0x05B6, 0x05B7,
  0x05B8, 0x05B9, 0xFFFD, 0x05BB, 0x05BC, 0x05BD, 0x05BE, 0x05BF,
  // 0xD0
  0x05C0, 0x05C1, 0x05C2, 0x05C3, 0x05F0, 0x05F1, 0x05F2, 0x05F3,
  0x05F4, 0xFFFD, 0xFFFD, 0xFFFD, 0xFFFD, 0xFFFD, 0xFFFD, 0xFFFD,
  // 0xE0
  0x05D0, 0x05D1, 0x05D2, 0x05D3, 0x05D4, 0x05D5, 0x05D6, 0x05D7,
  0x05D8, 0x05D9, 0x05DA, 0x05DB, 0x05DC, 0x05DD, 0x05DE, 0x05DF,
  // 0xF0
  0x05E0, 0x05E1, 0x05E2, 0x05E3, 0x05E4, 0x05E5, 0x05E6, 0x05E7,
  0x05E8, 0x05E9, 0x05EA, 0xFFFD, 0xFFFD, 0x200E, 0x200F, 0xFFFD,
];

const _cp1256 = <int>[
  // 0x80
  0x20AC, 0x067E, 0x201A, 0x0192, 0x201E, 0x2026, 0x2020, 0x2021,
  0x02C6, 0x2030, 0x0679, 0x2039, 0x0152, 0x0686, 0x0698, 0x0688,
  // 0x90
  0x06AF, 0x2018, 0x2019, 0x201C, 0x201D, 0x2022, 0x2013, 0x2014,
  0x06A9, 0x2122, 0x0691, 0x203A, 0x0153, 0x200C, 0x200D, 0x06BA,
  // 0xA0
  0x00A0, 0x060C, 0x00A2, 0x00A3, 0x00A4, 0x00A5, 0x00A6, 0x00A7,
  0x00A8, 0x00A9, 0x06BE, 0x00AB, 0x00AC, 0x00AD, 0x00AE, 0x00AF,
  // 0xB0
  0x00B0, 0x00B1, 0x00B2, 0x00B3, 0x00B4, 0x00B5, 0x00B6, 0x00B7,
  0x00B8, 0x00B9, 0x061B, 0x00BB, 0x00BC, 0x00BD, 0x00BE, 0x061F,
  // 0xC0
  0x06C1, 0x0621, 0x0622, 0x0623, 0x0624, 0x0625, 0x0626, 0x0627,
  0x0628, 0x0629, 0x062A, 0x062B, 0x062C, 0x062D, 0x062E, 0x062F,
  // 0xD0
  0x0630, 0x0631, 0x0632, 0x0633, 0x0634, 0x0635, 0x0636, 0x00D7,
  0x0637, 0x0638, 0x0639, 0x063A, 0x0640, 0x0641, 0x0642, 0x0643,
  // 0xE0
  0x00E0, 0x0644, 0x00E2, 0x0645, 0x0646, 0x0647, 0x0648, 0x00E7,
  0x00E8, 0x00E9, 0x00EA, 0x00EB, 0x0649, 0x064A, 0x00EE, 0x00EF,
  // 0xF0
  0x064B, 0x064C, 0x064D, 0x064E, 0x00F4, 0x064F, 0x0650, 0x00F7,
  0x0651, 0x00F9, 0x0652, 0x00FB, 0x00FC, 0x200E, 0x200F, 0x06D2,
];

const _cp1257 = <int>[
  // 0x80
  0x20AC, 0xFFFD, 0x201A, 0xFFFD, 0x201E, 0x2026, 0x2020, 0x2021,
  0xFFFD, 0x2030, 0xFFFD, 0x2039, 0xFFFD, 0x00A8, 0x02C7, 0x00B8,
  // 0x90
  0xFFFD, 0x2018, 0x2019, 0x201C, 0x201D, 0x2022, 0x2013, 0x2014,
  0xFFFD, 0x2122, 0xFFFD, 0x203A, 0xFFFD, 0x00AF, 0x02DB, 0xFFFD,
  // 0xA0
  0x00A0, 0xFFFD, 0x00A2, 0x00A3, 0x00A4, 0xFFFD, 0x00A6, 0x00A7,
  0x00D8, 0x00A9, 0x0156, 0x00AB, 0x00AC, 0x00AD, 0x00AE, 0x00C6,
  // 0xB0
  0x00B0, 0x00B1, 0x00B2, 0x00B3, 0x00B4, 0x00B5, 0x00B6, 0x00B7,
  0x00F8, 0x00B9, 0x0157, 0x00BB, 0x00BC, 0x00BD, 0x00BE, 0x00E6,
  // 0xC0
  0x0104, 0x012E, 0x0100, 0x0106, 0x00C4, 0x00C5, 0x0118, 0x0112,
  0x010C, 0x00C9, 0x0179, 0x0116, 0x0122, 0x0136, 0x012A, 0x013B,
  // 0xD0
  0x0160, 0x0143, 0x0145, 0x00D3, 0x014C, 0x00D5, 0x00D6, 0x00D7,
  0x0172, 0x0141, 0x015A, 0x016A, 0x00DC, 0x017B, 0x017D, 0x00DF,
  // 0xE0
  0x0105, 0x012F, 0x0101, 0x0107, 0x00E4, 0x00E5, 0x0119, 0x0113,
  0x010D, 0x00E9, 0x017A, 0x0117, 0x0123, 0x0137, 0x012B, 0x013C,
  // 0xF0
  0x0161, 0x0144, 0x0146, 0x00F3, 0x014D, 0x00F5, 0x00F6, 0x00F7,
  0x0173, 0x0142, 0x015B, 0x016B, 0x00FC, 0x017C, 0x017E, 0x02D9,
];

const _cp1258 = <int>[
  // 0x80
  0x20AC, 0xFFFD, 0x201A, 0x0192, 0x201E, 0x2026, 0x2020, 0x2021,
  0x02C6, 0x2030, 0xFFFD, 0x2039, 0x0152, 0xFFFD, 0xFFFD, 0xFFFD,
  // 0x90
  0xFFFD, 0x2018, 0x2019, 0x201C, 0x201D, 0x2022, 0x2013, 0x2014,
  0x02DC, 0x2122, 0xFFFD, 0x203A, 0x0153, 0xFFFD, 0xFFFD, 0x0178,
  // 0xA0
  0x00A0, 0x00A1, 0x00A2, 0x00A3, 0x00A4, 0x00A5, 0x00A6, 0x00A7,
  0x00A8, 0x00A9, 0x00AA, 0x00AB, 0x00AC, 0x00AD, 0x00AE, 0x00AF,
  // 0xB0
  0x00B0, 0x00B1, 0x00B2, 0x00B3, 0x00B4, 0x00B5, 0x00B6, 0x00B7,
  0x00B8, 0x00B9, 0x00BA, 0x00BB, 0x00BC, 0x00BD, 0x00BE, 0x00BF,
  // 0xC0
  0x00C0, 0x00C1, 0x00C2, 0x0102, 0x00C4, 0x00C5, 0x00C6, 0x00C7,
  0x00C8, 0x00C9, 0x00CA, 0x00CB, 0x0300, 0x00CD, 0x00CE, 0x00CF,
  // 0xD0
  0x0110, 0x00D1, 0x0309, 0x00D3, 0x00D4, 0x01A0, 0x00D6, 0x00D7,
  0x00D8, 0x00D9, 0x00DA, 0x00DB, 0x00DC, 0x01AF, 0x0303, 0x00DF,
  // 0xE0
  0x00E0, 0x00E1, 0x00E2, 0x0103, 0x00E4, 0x00E5, 0x00E6, 0x00E7,
  0x00E8, 0x00E9, 0x00EA, 0x00EB, 0x0301, 0x00ED, 0x00EE, 0x00EF,
  // 0xF0
  0x0111, 0x00F1, 0x0323, 0x00F3, 0x00F4, 0x01A1, 0x00F6, 0x00F7,
  0x00F8, 0x00F9, 0x00FA, 0x00FB, 0x00FC, 0x01B0, 0x20AB, 0x00FF,
];

const _cp10000 = <int>[
  // 0x80
  0x00C4, 0x00C5, 0x00C7, 0x00C9, 0x00D1, 0x00D6, 0x00DC, 0x00E1,
  0x00E0, 0x00E2, 0x00E4, 0x00E3, 0x00E5, 0x00E7, 0x00E9, 0x00E8,
  // 0x90
  0x00EA, 0x00EB, 0x00ED, 0x00EC, 0x00EE, 0x00EF, 0x00F1, 0x00F3,
  0x00F2, 0x00F4, 0x00F6, 0x00F5, 0x00FA, 0x00F9, 0x00FB, 0x00FC,
  // 0xA0
  0x2020, 0x00B0, 0x00A2, 0x00A3, 0x00A7, 0x2022, 0x00B6, 0x00DF,
  0x00AE, 0x00A9, 0x2122, 0x00B4, 0x00A8, 0x2260, 0x00C6, 0x00D8,
  // 0xB0
  0x221E, 0x00B1, 0x2264, 0x2265, 0x00A5, 0x00B5, 0x2202, 0x2211,
  0x220F, 0x03C0, 0x222B, 0x00AA, 0x00BA, 0x03A9, 0x00E6, 0x00F8,
  // 0xC0
  0x00BF, 0x00A1, 0x00AC, 0x221A, 0x0192, 0x2248, 0x2206, 0x00AB,
  0x00BB, 0x2026, 0x00A0, 0x00C0, 0x00C3, 0x00D5, 0x0152, 0x0153,
  // 0xD0
  0x2013, 0x2014, 0x201C, 0x201D, 0x2018, 0x2019, 0x00F7, 0x25CA,
  0x00FF, 0x0178, 0x2044, 0x20AC, 0x2039, 0x203A, 0xFB01, 0xFB02,
  // 0xE0
  0x2021, 0x00B7, 0x201A, 0x201E, 0x2030, 0x00C2, 0x00CA, 0x00C1,
  0x00CB, 0x00C8, 0x00CD, 0x00CE, 0x00CF, 0x00CC, 0x00D3, 0x00D4,
  // 0xF0
  0xF8FF, 0x00D2, 0x00DA, 0x00DB, 0x00D9, 0x0131, 0x02C6, 0x02DC,
  0x00AF, 0x02D8, 0x02D9, 0x02DA, 0x00B8, 0x02DD, 0x02DB, 0x02C7,
];
