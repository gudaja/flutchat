import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutchat/src/preview/document/document_model.dart';
import 'package:flutter/foundation.dart';

/// Najwięcej bloków dokumentu (2000 stron tekstu to około 100 tys. akapitów).
const maxDocBlocks = kIsWeb ? 300000 : 1000000;

/// Najwięcej znaków tekstu (UTF-16).
const maxDocChars = kIsWeb ? 24 << 20 : 96 << 20;

/// Najwięcej komórek wszystkich tabel.
const maxDocTableCells = kIsWeb ? 100000 : 400000;

/// Najwięcej obrazów i ich łączny rozmiar (spakowany, przed dekodowaniem).
const maxDocImages = 2000;
const maxDocImageBytes = kIsWeb ? 48 << 20 : 192 << 20;

/// Najwięcej bajtów jednego obrazu.
const maxDocImageFileBytes = 32 << 20;

/// Najwięcej pikseli obrazu według jego nagłówka (większy to zwykle bomba).
const maxDocImagePixels = 50000000;

/// Najgłębszy poziom listy w modelu; widok i tak wcina najwyżej kilka poziomów.
const maxDocListLevel = 16;

/// Wiersze w jednym kawałku tabeli (widok rysuje tylko widoczne kawałki).
const docTableChunkRows = 100;

/// Najwięcej kolumn tabeli; dalsze komórki wiersza trafiają do ostatniej.
const maxDocTableColumns = 64;

/// Akapit dłuższy niż tyle znaków jest dzielony na bloki przy najbliższym końcu wiersza
/// (`\n`), a dłuższy niż [docParagraphHardChars] także bez niego, przy odstępie. Widok
/// układa każdy akapit w całości w wątku interfejsu: dokument z milionami znaków w
/// jednym akapicie (np. wiersze rozdzielone tylko łamaniem wiersza) zamroziłby go.
const docParagraphSoftChars = 4096;
const docParagraphHardChars = 16384;

/// Dokument przekroczył limit: czytnik kończy, a [DocBuilder.finish] zwraca początek.
final class DocLimitReached implements Exception {
  const DocLimitReached();
}

/// Składa bloki dokumentu w kolejności czytania i pilnuje limitów. Akapity trafiają do
/// bieżącego miejsca: treści, komórki tabeli albo przypisu.
final class DocBuilder {
  final List<DocBlock> blocks = [];
  final Map<String, int> anchors = {};
  final Set<DocNotice> notices = {};
  final List<DocNote> _notes = [];
  final Map<String, int> _noteAnchors = {};

  int _chars = 0;
  int _cells = 0;
  int _images = 0;
  int _imageBytes = 0;

  /// Bieżący akapit.
  _Para? _para;
  final List<DocRun> _runs = [];
  final StringBuffer _buf = StringBuffer();
  int _bufStyle = 0;
  String? _bufLink;

  /// Otwarte tabele (zagnieżdżone dokładają akapity do komórki zewnętrznej).
  final List<_Table> _tables = [];
  int _flattenedTables = 0;

  /// Otwarty przypis i akapit, w którym się zaczął.
  _Note? _note;
  _Para? _savedPara;
  List<DocRun> _savedRuns = const [];
  int _savedTables = 0;

  /// Kotwice czekające na blok (np. zakładka w tabeli, przed jej końcem).
  final List<String> _pendingAnchors = [];

  bool get inParagraph => _para != null;
  bool get inTable => _tables.isNotEmpty;
  bool get inNote => _note != null;
  int get tableDepth => _tables.length + _flattenedTables;

  /// Ile obrazów jeszcze można przyjąć.
  bool get acceptsImages =>
      _images < maxDocImages && _imageBytes < maxDocImageBytes;

  /// Nowy akapit. [continuation]: dalszy ciąg akapitu przeciętego przez pole tekstowe
  /// albo tabelę (spacje na jego początku są odstępem po tym, co go przecięło).
  void startParagraph({
    int heading = 0,
    int listLevel = -1,
    String? listLabel,
    bool rtl = false,
    DocAlign align = DocAlign.start,
    int indent = 0,
    bool preformatted = false,
    bool continuation = false,
  }) {
    if (_para != null) endParagraph();
    _para = _Para(
      heading: heading.clamp(0, 6),
      listLevel: listLevel < 0 ? -1 : math.min(listLevel, maxDocListLevel),
      listLabel: listLabel,
      rtl: rtl,
      align: align,
      indent: indent.clamp(0, maxDocListLevel),
      preformatted: preformatted,
      trimStart: continuation || _note != null,
    );
  }

  /// Tekst w bieżącym akapicie (otwiera zwykły akapit, gdy żadnego nie ma).
  void text(String s, {int style = 0, String? link}) {
    if (s.isEmpty) return;
    if (_para == null) startParagraph();
    _chars += s.length;
    if (_chars > maxDocChars) {
      notices.add(DocNotice.truncated);
      throw const DocLimitReached();
    }
    // Podział od miejsca [from], bez kopiowania reszty tekstu przy każdym kawałku
    // (dla tekstu z milionami znaków to było kwadratowe).
    var from = 0;
    while (_para!.chars + s.length - from > docParagraphSoftChars) {
      final (cut, skip) = _splitPoint(s, from, _para!.chars);
      if (cut < 0) break;
      _append(s.substring(from, cut), style, link);
      final para = _para!;
      endParagraph();
      _para = para.continuation(trimStart: para.trimStart);
      from = cut + skip;
    }
    _append(from == 0 ? s : s.substring(from), style, link);
  }

  void _append(String s, int style, String? link) {
    if (s.isEmpty) return;
    if (_buf.isNotEmpty && (style != _bufStyle || link != _bufLink)) {
      _flushRun();
    }
    _bufStyle = style;
    _bufLink = link;
    _buf.write(s);
    _para!.chars += s.length;
  }

  /// Miejsce podziału zbyt długiego akapitu w tekście [s] od [from], dopisywanym za
  /// [before] znakami: (pozycja w [s], ile znaków pominąć), a (-1, 0), gdy jeszcze nie
  /// trzeba dzielić. Szuka tylko między granicą miękką i twardą.
  static (int, int) _splitPoint(String s, int from, int before) {
    final int soft = from + math.max(0, docParagraphSoftChars - before);
    final int hard = from + math.max(0, docParagraphHardChars - before);
    final lineEnd = math.min(hard, s.length - 1);
    for (var i = soft; i <= lineEnd; i++) {
      if (s.codeUnitAt(i) == 0x0A) return (i, 1);
    }
    if (s.length <= hard) return (-1, 0);
    for (var i = hard; i >= soft; i--) {
      if (s.codeUnitAt(i) == 0x20) {
        if (i > from || before > 0) return (i, 1);
        break;
      }
    }
    // Bez odstępu: podział w środku słowa (przed [s], gdy akapit już jest pełny), ale
    // nie między połówkami pary zastępczej.
    var cut = hard;
    if (cut > from) {
      final unit = s.codeUnitAt(cut);
      if (unit >= 0xDC00 && unit <= 0xDFFF) cut--;
    }
    return (cut, 0);
  }

  void _flushRun() {
    if (_buf.isEmpty) return;
    _runs.add(DocRun(_buf.toString(), style: _bufStyle, link: _bufLink));
    _buf.clear();
  }

  /// Kotwica (zakładka, identyfikator elementu) w bieżącym miejscu.
  void anchor(String name) {
    if (name.isEmpty || anchors.containsKey(name)) return;
    if (_note != null) {
      _noteAnchors[name] = _notes.length;
      return;
    }
    if (_tables.isNotEmpty || _para != null) {
      _pendingAnchors.add(name);
      return;
    }
    anchors[name] = blocks.length;
  }

  /// Zamyka bieżący akapit. Pusty akapit w treści jest pomijany (Word używa ich jako
  /// odstępów); w komórce i przypisie też.
  void endParagraph() {
    final para = _para;
    if (para == null) return;
    _flushRun();
    _para = null;
    final runs = List<DocRun>.of(_runs);
    _runs.clear();
    if (runs.every((r) => r.text.trim().isEmpty) && !para.preformatted) {
      return;
    }
    if (!para.preformatted) _trimSpaces(runs, start: para.trimStart);
    _add(
      DocParagraph(
        runs,
        heading: para.heading,
        listLevel: para.listLevel,
        listLabel: para.listLabel,
        rtl: para.rtl,
        align: para.align,
        indent: para.indent,
        preformatted: para.preformatted,
      ),
    );
  }

  /// Bez spacji na końcu akapitu, a w dalszym ciągu akapitu przeciętego obrazem, polem
  /// tekstowym albo podziałem strony (i w przypisie, po jego numerze) także na początku:
  /// „Obraz: (obraz) dalej”. Na początku zwykłego akapitu spacje zostają, bo to wcięcie
  /// (np. wiersze kodu w odt zapisane `text:s`).
  static void _trimSpaces(List<DocRun> runs, {required bool start}) {
    if (start) {
      var drop = 0;
      while (drop < runs.length) {
        final first = runs[drop];
        final text = _trimSpace(first.text, start: true);
        if (text.isEmpty) {
          drop++;
          continue;
        }
        if (text.length != first.text.length) {
          runs[drop] = DocRun(text, style: first.style, link: first.link);
        }
        break;
      }
      runs.removeRange(0, drop);
    }
    var keep = runs.length;
    while (keep > 0) {
      final last = runs[keep - 1];
      final text = _trimSpace(last.text, start: false);
      if (text.isEmpty) {
        keep--;
        continue;
      }
      if (text.length != last.text.length) {
        runs[keep - 1] = DocRun(text, style: last.style, link: last.link);
      }
      break;
    }
    runs.removeRange(keep, runs.length);
  }

  /// [text] bez zwykłych spacji na początku albo końcu (twarda spacja to treść).
  static String _trimSpace(String text, {required bool start}) {
    var from = 0;
    var to = text.length;
    if (start) {
      while (from < to && text.codeUnitAt(from) == 0x20) {
        from++;
      }
    } else {
      while (to > from && text.codeUnitAt(to - 1) == 0x20) {
        to--;
      }
    }
    return text.substring(from, to);
  }

  /// Dodaje gotowy blok w bieżącym miejscu.
  void _add(DocBlock block) {
    final note = _note;
    if (note != null) {
      if (block is DocParagraph) note.blocks.add(block);
      return;
    }
    if (_tables.isNotEmpty) {
      final table = _tables.last;
      if (table.cell == null) table.startCell(1, 1);
      table.cell!.add(block);
      return;
    }
    _addTop(block);
  }

  void _addTop(DocBlock block) {
    if (blocks.length >= maxDocBlocks) {
      notices.add(DocNotice.truncated);
      throw const DocLimitReached();
    }
    for (final a in _pendingAnchors) {
      anchors.putIfAbsent(a, () => blocks.length);
    }
    _pendingAnchors.clear();
    blocks.add(block);
  }

  /// Obraz w bieżącym miejscu. W środku akapitu dzieli go: tekst przed obrazem, obraz,
  /// dalszy tekst z tym samym formatem (bez powtórzonego znacznika listy).
  void image(DocImage image) {
    if (image.bytes != null) {
      if (!acceptsImages) {
        notices.add(DocNotice.imagesOmitted);
        return;
      }
      _images++;
      _imageBytes += image.bytes!.length;
    }
    if (image.issue == DocImageIssue.external) {
      notices.add(DocNotice.externalImages);
    }
    if (image.issue == DocImageIssue.unsupported) {
      notices.add(DocNotice.unsupportedImages);
    }
    final para = _para;
    if (para != null) {
      endParagraph();
      _add(image);
      _para = para.continuation();
    } else {
      _add(image);
    }
  }

  void pageBreak() {
    if (_tables.isNotEmpty || _note != null) return;
    final para = _para;
    if (para != null) endParagraph();
    if (blocks.isNotEmpty && blocks.last is! DocPageBreak) {
      _addTop(const DocPageBreak());
    }
    if (para != null) _para = para.continuation();
  }

  /// Blok na najwyższym poziomie treści (początek slajdu, ramka wykresu): zamyka to, co
  /// otwarte w akapicie i tabeli.
  void topBlock(DocBlock block) {
    if (_note != null) endNote();
    endParagraph();
    _flattenedTables = 0;
    while (_tables.isNotEmpty) {
      endTable();
    }
    _addTop(block);
  }

  // Tabele.

  void startTable({bool rtl = false}) {
    endParagraph();
    if (_tables.isNotEmpty || _note != null) {
      // Tabela w tabeli (albo w przypisie): jej akapity idą do bieżącej komórki.
      _flattenedTables++;
      return;
    }
    _tables.add(_Table(rtl: rtl));
  }

  void startRow({bool header = false}) {
    endParagraph();
    if (_flattenedTables > 0 || _tables.isEmpty) return;
    _tables.last.startRow(header: header);
  }

  void startCell({int colSpan = 1, int rowSpan = 1}) {
    endParagraph();
    if (_flattenedTables > 0 || _tables.isEmpty) return;
    _cells++;
    if (_cells > maxDocTableCells) {
      notices.add(DocNotice.truncated);
      throw const DocLimitReached();
    }
    _tables.last.startCell(colSpan, rowSpan);
  }

  void endCell() {
    endParagraph();
    if (_flattenedTables > 0 || _tables.isEmpty) return;
    _tables.last.endCell();
  }

  void endRow() {
    endParagraph();
    if (_flattenedTables > 0 || _tables.isEmpty) return;
    _tables.last.endRow();
  }

  /// Tabela od prawej do lewej (`w:bidiVisual`), gdy jej własności są po początku.
  void markTableRtl() {
    if (_tables.isNotEmpty && _flattenedTables == 0) _tables.last.rtl = true;
  }

  /// Bieżący wiersz to nagłówek tabeli.
  void markRowHeader() {
    if (_tables.isNotEmpty && _flattenedTables == 0) {
      _tables.last._header = true;
    }
  }

  /// Powtarza ostatni zamknięty wiersz bieżącej tabeli [times] razy (odt:
  /// `table:number-rows-repeated`); komórki liczą się do limitu.
  void repeatRow(int times) {
    if (_tables.isEmpty || _flattenedTables > 0 || times <= 0) return;
    final rows = _tables.last.rows;
    if (rows.isEmpty) return;
    final last = rows.last;
    // Pusty wiersz powtórzony (koniec tabeli w odt) niczego nie pokazuje.
    if (last.cells.every((c) => c.blocks.isEmpty)) return;
    for (var k = 0; k < times; k++) {
      _cells += last.cells.length;
      if (_cells > maxDocTableCells) {
        notices.add(DocNotice.truncated);
        throw const DocLimitReached();
      }
      rows.add(DocTableRow(List.of(last.cells), header: last.header));
    }
  }

  /// Powtarza ostatnią zamkniętą komórkę bieżącego wiersza [times] razy (odt:
  /// `table:number-columns-repeated`).
  void repeatCell(int times) {
    if (_tables.isEmpty || _flattenedTables > 0 || times <= 0) return;
    final table = _tables.last;
    final row = table._row;
    if (row == null || row.isEmpty) return;
    final last = row.last;
    for (var k = 0; k < times; k++) {
      if (table._rowColumns + last.colSpan > maxDocTableColumns) return;
      _cells++;
      if (_cells > maxDocTableCells) {
        notices.add(DocNotice.truncated);
        throw const DocLimitReached();
      }
      table._rowColumns += last.colSpan;
      row.add(last);
    }
  }

  /// Numer bieżącego wiersza tabeli (od 0); -1 poza tabelą i w tabeli zagnieżdżonej.
  int get tableRow =>
      _tables.isEmpty || _flattenedTables > 0 ? -1 : _tables.last.rows.length;

  /// Wydłuża o jeden wiersz scalenie w pionie komórki [cell] z wiersza [row] bieżącej
  /// tabeli (docx zapisuje scalenie jako komórki „ciąg dalszy” w kolejnych wierszach).
  void growRowSpan(int row, int cell) {
    if (_tables.isEmpty || _flattenedTables > 0) return;
    final rows = _tables.last.rows;
    if (row < 0 || row >= rows.length) return;
    final cells = rows[row].cells;
    if (cell < 0 || cell >= cells.length) return;
    final c = cells[cell];
    cells[cell] = DocTableCell(
      c.blocks,
      colSpan: c.colSpan,
      rowSpan: c.rowSpan + 1,
    );
  }

  void endTable() {
    endParagraph();
    if (_flattenedTables > 0) {
      _flattenedTables--;
      return;
    }
    if (_tables.isEmpty) return;
    final table = _tables.removeLast()..endRow();
    for (final chunk in table.build()) {
      _addTop(chunk);
    }
  }

  // Przypisy.

  /// Początek treści przypisu [label] z celem linku [anchor].
  ///
  /// Przypis może zacząć się w środku akapitu (odt, rtf): akapit czeka i po [endNote]
  /// ciągnie się dalej.
  void startNote(String label, String anchor) {
    if (_note != null) endNote();
    _flushRun();
    _savedPara = _para;
    _savedRuns = List.of(_runs);
    _savedTables = _flattenedTables;
    _para = null;
    _runs.clear();
    _note = _Note(label, anchor);
  }

  /// Początek notatek prelegenta: akapity do [endNote] trafiają do jednego bloku
  /// [DocSpeakerNotes] w bieżącym miejscu treści (nie na końcu, jak przypisy).
  void startSpeakerNotes() {
    if (_note != null) endNote();
    endParagraph();
    _note = _Note('', '', speaker: true);
  }

  void endNote() {
    endParagraph();
    final note = _note;
    if (note != null && note.speaker) {
      _note = null;
      _addSpeakerNotes(note.blocks);
      return;
    }
    _note = null;
    _para = _savedPara;
    _runs
      ..clear()
      ..addAll(_savedRuns);
    _flattenedTables = _savedTables;
    _savedPara = null;
    _savedRuns = const [];
    if (note == null) return;
    _noteAnchors.putIfAbsent(note.anchor, () => _notes.length);
    _notes.add(
      DocNote(label: note.label, anchor: note.anchor, blocks: note.blocks),
    );
  }

  /// Notatki prelegenta w blokach najwyżej po [docParagraphHardChars] znaków
  /// i 64 akapity: notatka z milionami znaków w jednym bloku zamroziłaby widok.
  void _addSpeakerNotes(List<DocParagraph> paragraphs) {
    var chunk = <DocParagraph>[];
    var chars = 0;
    var continued = false;
    for (final p in paragraphs) {
      final length = p.text.length;
      if (chunk.isNotEmpty &&
          (chars + length > docParagraphHardChars || chunk.length >= 64)) {
        _addTop(DocSpeakerNotes(chunk, continued: continued));
        continued = true;
        chunk = [];
        chars = 0;
      }
      chunk.add(p);
      chars += length;
    }
    if (chunk.isNotEmpty) _addTop(DocSpeakerNotes(chunk, continued: continued));
  }

  /// Gotowy dokument: zamyka to, co otwarte (także po [DocLimitReached]), a przypisy
  /// dopisuje na końcu.
  DocDocument finish({String? title, List<DocOutlineEntry>? outline}) {
    try {
      _flushRun();
      if (_note != null) endNote();
      endParagraph();
      _flattenedTables = 0;
      while (_tables.isNotEmpty) {
        endTable();
      }
    } on DocLimitReached {
      // Limit przy zamykaniu: zostaje to, co już jest.
      _tables.clear();
    }
    final first = blocks.length;
    for (final note in _notes) {
      if (blocks.length >= maxDocBlocks) break;
      blocks.add(note);
    }
    _noteAnchors.forEach((anchor, index) {
      if (first + index < blocks.length) {
        anchors.putIfAbsent(anchor, () => first + index);
      }
    });
    for (final a in _pendingAnchors) {
      anchors.putIfAbsent(a, () => math.max(0, blocks.length - 1));
    }
    if (blocks.isNotEmpty) {
      anchors.updateAll((_, block) => math.min(block, blocks.length - 1));
    }
    return DocDocument(
      blocks: blocks,
      title: title,
      notices: notices,
      anchors: anchors,
      outline: outline,
    );
  }
}

final class _Para {
  _Para({
    required this.heading,
    required this.listLevel,
    required this.listLabel,
    required this.rtl,
    required this.align,
    required this.indent,
    required this.preformatted,
    this.trimStart = false,
  });

  final int heading;
  final int listLevel;
  final String? listLabel;
  final bool rtl;
  final DocAlign align;
  final int indent;
  final bool preformatted;

  /// Spacje na początku to odstęp po tym, co przecięło akapit (obraz, pole tekstowe).
  final bool trimStart;

  /// Znaki dopisane do akapitu (do podziału zbyt długiego).
  int chars = 0;

  /// Dalszy ciąg akapitu po obrazie (albo po podziale zbyt długiego akapitu, wtedy
  /// [trimStart] jak w nim): ten sam format, bez znacznika listy.
  _Para continuation({bool trimStart = true}) => _Para(
    heading: heading,
    listLevel: listLevel,
    listLabel: listLabel == null ? null : '',
    rtl: rtl,
    align: align,
    indent: indent,
    preformatted: preformatted,
    trimStart: trimStart,
  );
}

final class _Note {
  _Note(this.label, this.anchor, {this.speaker = false});

  final String label;
  final String anchor;

  /// Notatki prelegenta: blok w treści, a nie przypis na końcu.
  final bool speaker;
  final List<DocParagraph> blocks = [];
}

final class _Table {
  _Table({required this.rtl});

  bool rtl;
  final List<DocTableRow> rows = [];
  List<DocTableCell>? _row;
  bool _header = false;
  List<DocBlock>? cell;
  int _colSpan = 1;
  int _rowSpan = 1;
  int _rowColumns = 0;

  void startRow({required bool header}) {
    endRow();
    _row = [];
    _header = header;
    _rowColumns = 0;
  }

  void startCell(int colSpan, int rowSpan) {
    endCell();
    if (_row == null) startRow(header: false);
    cell = [];
    _colSpan = colSpan.clamp(1, maxDocTableColumns);
    _rowSpan = math.max(1, rowSpan);
  }

  void endCell() {
    final blocks = cell;
    if (blocks == null) return;
    cell = null;
    final row = _row!;
    if (_rowColumns >= maxDocTableColumns && row.isNotEmpty) {
      // Za dużo kolumn: treść dalszych komórek dopisana do ostatniej.
      final last = row.removeLast();
      row.add(
        DocTableCell(
          [...last.blocks, ...blocks],
          colSpan: last.colSpan,
          rowSpan: last.rowSpan,
        ),
      );
      return;
    }
    final span = math.min(_colSpan, maxDocTableColumns - _rowColumns);
    _rowColumns += span;
    row.add(DocTableCell(blocks, colSpan: span, rowSpan: _rowSpan));
  }

  void endRow() {
    endCell();
    final row = _row;
    if (row == null) return;
    _row = null;
    rows.add(DocTableRow(row, header: _header));
  }

  /// Kawałki po [docTableChunkRows] wierszy ze wspólnymi szerokościami kolumn.
  List<DocTable> build() {
    if (rows.isEmpty) return const [];
    var columns = 1;
    for (final row in rows) {
      var n = 0;
      for (final c in row.cells) {
        n += c.colSpan;
      }
      columns = math.max(columns, n);
    }
    columns = math.min(columns, maxDocTableColumns);
    final chars = Uint16List(columns);
    final widest = List.filled(columns, '');
    final weights = List.filled(columns, 0.0);
    for (var r = 0; r < rows.length && r < 200; r++) {
      var col = 0;
      for (final c in rows[r].cells) {
        if (col >= columns) break;
        if (c.colSpan == 1) {
          var longest = 0;
          for (final b in c.blocks) {
            if (b is DocParagraph) {
              // Twarda spacja nie łamie wiersza, więc nie dzieli słowa.
              final words = b.text.split(RegExp(r'[ \t\n\r]+'));
              final length = b.text.length;
              // Długi tekst i tak się zawinie: szerokość od najdłuższego słowa w górę.
              var word = 0;
              for (final w in words) {
                word = math.max(word, w.length);
                if (w.length > _maxColumnWord) continue;
                final weight = _wordWeight(w);
                if (weight > weights[col]) {
                  weights[col] = weight;
                  widest[col] = w;
                }
              }
              longest = math.max(longest, math.max(word, math.min(length, 40)));
            } else if (b is DocImage) {
              longest = math.max(longest, 20);
            }
          }
          chars[col] = math.max(chars[col], math.min(longest, 60));
        }
        col += c.colSpan;
      }
    }
    for (var i = 0; i < columns; i++) {
      chars[i] = math.max(chars[i], 3);
    }
    final out = <DocTable>[];
    for (var start = 0; start < rows.length; start += docTableChunkRows) {
      final end = math.min(rows.length, start + docTableChunkRows);
      final chunk = <DocTableRow>[];
      for (var r = start; r < end; r++) {
        final row = rows[r];
        // Scalenie w pionie nie wychodzi poza kawałek.
        final limit = end - r;
        chunk.add(
          row.cells.any((c) => c.rowSpan > limit)
              ? DocTableRow([
                  for (final c in row.cells)
                    if (c.rowSpan > limit)
                      DocTableCell(c.blocks, colSpan: c.colSpan, rowSpan: limit)
                    else
                      c,
                ], header: row.header)
              : row,
        );
      }
      out.add(
        DocTable(
          chunk,
          columnCount: columns,
          columnChars: chars,
          columnWords: widest,
          rtl: rtl,
          continued: start > 0,
        ),
      );
    }
    return out;
  }
}

/// Dłuższe słowa (adresy, sumy kontrolne) i tak się łamią: kolumna ma górną granicę.
const _maxColumnWord = 40;

/// Przybliżona szerokość słowa, tylko do wyboru najszerszego: dokładnie mierzy widok.
double _wordWeight(String word) {
  var sum = 0.0;
  for (final unit in word.codeUnits) {
    sum += switch (unit) {
      // i j l I t f r oraz . , : ; ' ! |
      0x69 || 0x6a || 0x6c || 0x49 || 0x74 || 0x66 || 0x72 => 0.5,
      0x2e || 0x2c || 0x3a || 0x3b || 0x27 || 0x21 || 0x7c => 0.5,
      // m w M W @ %
      0x6d || 0x77 || 0x4d || 0x57 || 0x40 || 0x25 => 1.5,
      >= 0x41 && <= 0x5a => 1.2,
      >= 0x2e80 => 1.8,
      _ => 1,
    };
  }
  return sum;
}

/// Obraz z bajtów z pliku: rozpoznany format i rozmiar z nagłówka, a gdy się nie da go
/// narysować, powód ([DocImage.issue]).
DocImage docImageFrom(Uint8List? bytes, {String alt = ''}) {
  if (bytes == null || bytes.isEmpty) {
    return DocImage(alt: alt, issue: DocImageIssue.missing);
  }
  if (bytes.length > maxDocImageFileBytes) {
    return DocImage(alt: alt, issue: DocImageIssue.tooLarge);
  }
  final info = imageInfo(bytes);
  if (info == null) return DocImage(alt: alt, issue: DocImageIssue.missing);
  if (!isDrawableImage(info.format)) {
    return DocImage(
      alt: alt,
      issue: DocImageIssue.unsupported,
      formatName: info.format,
    );
  }
  if (info.width * info.height > maxDocImagePixels ||
      info.width > 30000 ||
      info.height > 30000) {
    return DocImage(alt: alt, issue: DocImageIssue.tooLarge);
  }
  return DocImage(
    bytes: bytes,
    alt: alt,
    width: info.width,
    height: info.height,
    formatName: info.format,
  );
}
