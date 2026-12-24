import 'dart:typed_data';

import 'package:flutter/foundation.dart';

/// Wspólny model dokumentu (MED-16): docx, odt, rtf i epub czyta się do tych samych
/// bloków i odcinków, a jeden widok je pokazuje jako przewijaną treść. Układu stron nie
/// odtwarzamy: liczy się tekst, nagłówki, listy, tabele, obrazy i przypisy.

/// Styl odcinka tekstu: bity do łączenia.
abstract final class DocStyle {
  static const bold = 1;
  static const italic = 2;
  static const underline = 4;
  static const strike = 8;
  static const superscript = 16;
  static const subscript = 32;
  static const code = 64;

  /// Odwołanie do przypisu (indeks górny z linkiem do treści przypisu).
  static const noteRef = 128;
}

/// Odcinek tekstu w jednym stylu. [link] to adres zewnętrzny albo `#kotwica` wewnątrz
/// dokumentu.
@immutable
final class DocRun {
  const DocRun(this.text, {this.style = 0, this.link});

  final String text;
  final int style;
  final String? link;

  bool has(int flag) => style & flag != 0;
}

/// Wyrównanie akapitu (start i koniec zależą od kierunku akapitu).
enum DocAlign { start, center, end, justify }

/// Blok dokumentu.
sealed class DocBlock {
  const DocBlock();
}

/// Akapit, nagłówek ([heading] 1–6) albo element listy ([listLevel] od 0, [listLabel]
/// to gotowy znacznik, np. „2.1.” albo „•”).
final class DocParagraph extends DocBlock {
  const DocParagraph(
    this.runs, {
    this.heading = 0,
    this.listLevel = -1,
    this.listLabel,
    this.rtl = false,
    this.align = DocAlign.start,
    this.indent = 0,
    this.preformatted = false,
  });

  final List<DocRun> runs;
  final int heading;
  final int listLevel;
  final String? listLabel;

  /// Kierunek od prawej do lewej (`w:bidi`, `dir="rtl"`, `\rtlpar`).
  final bool rtl;
  final DocAlign align;

  /// Wcięcie w poziomach (cytaty, wcięte akapity); lista ma własne [listLevel].
  final int indent;

  /// Tekst z zachowanymi odstępami (blok kodu w epub).
  final bool preformatted;

  bool get isListItem => listLevel >= 0;

  String get text =>
      runs.length == 1 ? runs.first.text : runs.map((r) => r.text).join();
}

/// Komórka tabeli: akapity (i obrazy) z [colSpan] × [rowSpan].
@immutable
final class DocTableCell {
  const DocTableCell(this.blocks, {this.colSpan = 1, this.rowSpan = 1});

  final List<DocBlock> blocks;
  final int colSpan;
  final int rowSpan;
}

@immutable
final class DocTableRow {
  const DocTableRow(this.cells, {this.header = false});

  final List<DocTableCell> cells;
  final bool header;
}

/// Tabela. Długie tabele są dzielone na kawałki ([continued]: dalszy kawałek tej samej
/// tabeli), żeby widok rysował tylko widoczne. [columnChars] to szacowana szerokość
/// kolumn w znakach, a [columnWords] najszersze słowa kolumn (kolumna nie może być od nich
/// węższa, bo słowo złamałoby się w środku); wspólne dla wszystkich kawałków.
final class DocTable extends DocBlock {
  const DocTable(
    this.rows, {
    required this.columnCount,
    required this.columnChars,
    required this.columnWords,
    this.rtl = false,
    this.continued = false,
  });

  final List<DocTableRow> rows;
  final int columnCount;
  final Uint16List columnChars;
  final List<String> columnWords;
  final bool rtl;
  final bool continued;
}

/// Dlaczego obrazu nie widać.
enum DocImageIssue {
  /// Obraz z adresu w sieci: pokazujemy tylko adres.
  external,

  /// Format, którego nie rysujemy (WMF, EMF, TIFF…).
  unsupported,

  /// Za duży (rozmiar albo liczba pikseli ponad limit).
  tooLarge,

  /// Brak w pliku albo uszkodzony.
  missing,
}

/// Obraz. [bytes] to PNG, JPEG, GIF, BMP albo WebP; gdy obrazu nie da się pokazać,
/// [issue] mówi dlaczego, a [url] (dla obrazu z sieci) i [alt] zastępują obraz.
final class DocImage extends DocBlock {
  const DocImage({
    this.bytes,
    this.url,
    this.alt = '',
    this.width = 0,
    this.height = 0,
    this.issue,
    this.formatName,
  });

  final Uint8List? bytes;
  final String? url;
  final String alt;

  /// Rozmiar w pikselach z nagłówka obrazu (0: nieznany).
  final int width;
  final int height;
  final DocImageIssue? issue;

  /// Nazwa formatu dla komunikatu (np. „WMF”).
  final String? formatName;
}

/// Podział strony: w widoku odstęp z kreską.
final class DocPageBreak extends DocBlock {
  const DocPageBreak();
}

/// Treść przypisu albo przypisu końcowego, zebrana na końcu dokumentu. [anchor] to cel
/// linku z odwołania w tekście.
final class DocNote extends DocBlock {
  const DocNote({
    required this.label,
    required this.anchor,
    required this.blocks,
  });

  final String label;
  final String anchor;
  final List<DocParagraph> blocks;
}

/// Początek slajdu prezentacji (MED-18): numer (od 1) i czy slajd jest ukryty. Tytuł,
/// gdy jest, to następny blok (akapit z nagłówkiem); [titled] mówi, czy go ma.
final class DocSlide extends DocBlock {
  const DocSlide(this.number, {this.hidden = false, this.titled = false});

  final int number;
  final bool hidden;
  final bool titled;
}

/// Notatki prelegenta pod slajdem. Długie notatki są w kilku kolejnych blokach (widok
/// układa blok w całości); [continued]: dalszy ciąg, bez nagłówka.
final class DocSpeakerNotes extends DocBlock {
  const DocSpeakerNotes(this.blocks, {this.continued = false});

  final List<DocParagraph> blocks;
  final bool continued;
}

/// Rodzaj treści, której podgląd nie rysuje, a tylko opisuje ramką.
enum DocFrameKind {
  /// Wykres: z danymi w pliku za ramką idzie ich tabela ([DocFrame.hasData]).
  chart,

  /// Obiekt osadzony (OLE, formuła, inny dokument).
  embedded,

  /// Film albo dźwięk.
  media,
}

/// Ramka z opisem treści, której podgląd nie rysuje (wykres, obiekt osadzony).
final class DocFrame extends DocBlock {
  const DocFrame(this.kind, {this.title = '', this.hasData = false});

  final DocFrameKind kind;
  final String title;
  final bool hasData;
}

/// Pozycja spisu treści: tytuł, poziom (od 0) i numer bloku.
@immutable
final class DocOutlineEntry {
  const DocOutlineEntry(this.title, this.level, this.block);

  final String title;
  final int level;
  final int block;
}

/// Uwagi do całego dokumentu, pokazywane nad treścią.
enum DocNotice {
  /// Zmiany śledzone: usunięty tekst jest pominięty.
  trackedDeletions,

  /// Obrazy w formacie, którego nie rysujemy (WMF, EMF).
  unsupportedImages,

  /// Obrazy z sieci: tylko adresy.
  externalImages,

  /// Dokument przekracza limit: widać początek.
  truncated,

  /// Wzory: pokazany tylko tekst zastępczy.
  equations,

  /// Makra (docm) nie są uruchamiane ani pokazywane.
  macros,

  /// Obrazy pominięte, bo przekroczyły limit.
  imagesOmitted,
}

/// Dlaczego dokumentu nie da się pokazać.
enum DocProblem {
  /// Uszkodzony plik albo inny format.
  corrupted,

  /// Zabezpieczony hasłem.
  encrypted,

  /// Stary format binarny (.doc) albo inny nieobsługiwany.
  legacyFormat,

  /// Książka z zabezpieczeniem DRM.
  drm,

  /// Po rozpakowaniu za duży.
  tooLarge,
}

/// Odczytany dokument albo powód, dla którego się nie da.
final class DocDocument {
  DocDocument({
    required this.blocks,
    this.title,
    this.notices = const {},
    this.anchors = const {},
    List<DocOutlineEntry>? outline,
    this.problem,
  }) : outline = outline ?? headingOutline(blocks);

  DocDocument.failed(DocProblem this.problem)
    : blocks = const [],
      title = null,
      notices = const {},
      anchors = const {},
      outline = const [];

  final List<DocBlock> blocks;
  final String? title;
  final Set<DocNotice> notices;

  /// Kotwice (zakładki, identyfikatory, przypisy) i numer bloku, w którym są.
  final Map<String, int> anchors;
  final List<DocOutlineEntry> outline;
  final DocProblem? problem;
}

/// Spis treści z nagłówków (bez pustych).
List<DocOutlineEntry> headingOutline(List<DocBlock> blocks) {
  final out = <DocOutlineEntry>[];
  for (var i = 0; i < blocks.length; i++) {
    final b = blocks[i];
    if (b is DocParagraph && b.heading > 0) {
      final title = b.text.replaceAll(RegExp(r'\s+'), ' ').trim();
      if (title.isNotEmpty) out.add(DocOutlineEntry(title, b.heading - 1, i));
    }
  }
  return out;
}

/// Teksty bloku do szukania: każdy akapit osobno, w kolejności rysowania (tabela wiersz
/// po wierszu, przypis z etykietą).
List<String> blockTexts(DocBlock block) => switch (block) {
  final DocParagraph p => [p.text],
  final DocTable t => [
    for (final row in t.rows)
      for (final cell in row.cells)
        for (final b in cell.blocks)
          if (b is DocParagraph) b.text,
  ],
  final DocNote n => [for (final p in n.blocks) p.text],
  final DocImage i => [if (i.alt.isNotEmpty) i.alt],
  final DocSpeakerNotes n => [for (final p in n.blocks) p.text],
  DocPageBreak() || DocSlide() || DocFrame() => const [],
};

/// Format numeru listy.
enum DocNumberFormat {
  decimal,
  decimalZero,
  lowerLetter,
  upperLetter,
  lowerRoman,
  upperRoman,
  bullet,
  none,
}

/// Numer [n] (od 1) w formacie [format].
String formatListNumber(int n, DocNumberFormat format) {
  switch (format) {
    case DocNumberFormat.decimal:
      return '$n';
    case DocNumberFormat.decimalZero:
      return n < 10 && n >= 0 ? '0$n' : '$n';
    case DocNumberFormat.lowerLetter:
      return _letters(n).toLowerCase();
    case DocNumberFormat.upperLetter:
      return _letters(n);
    case DocNumberFormat.lowerRoman:
      return _roman(n).toLowerCase();
    case DocNumberFormat.upperRoman:
      return _roman(n);
    case DocNumberFormat.bullet:
      return '•';
    case DocNumberFormat.none:
      return '';
  }
}

/// A…Z, AA…ZZ (jak Word: litera powtórzona).
String _letters(int n) {
  if (n <= 0) return '$n';
  final letter = String.fromCharCode(0x41 + (n - 1) % 26);
  final count = (n - 1) ~/ 26 + 1;
  return count > 8 ? '$n' : letter * count;
}

String _roman(int n) {
  if (n <= 0 || n >= 4000) return '$n';
  const values = [1000, 900, 500, 400, 100, 90, 50, 40, 10, 9, 5, 4, 1];
  const symbols = [
    'M',
    'CM',
    'D',
    'CD',
    'C',
    'XC',
    'L',
    'XL',
    'X',
    'IX',
    'V',
    'IV',
    'I',
  ];
  final out = StringBuffer();
  var rest = n;
  for (var i = 0; i < values.length; i++) {
    while (rest >= values[i]) {
      out.write(symbols[i]);
      rest -= values[i];
    }
  }
  return out.toString();
}

/// Rodzaj obrazu po pierwszych bajtach i jego rozmiar z nagłówka.
typedef DocImageInfo = ({String format, int width, int height});

/// Obraz, który widok umie narysować (PNG, JPEG, GIF, BMP, WebP), z rozmiarem z nagłówka;
/// dla innych (WMF, EMF, TIFF, SVG) tylko nazwa formatu i rozmiar 0. Null: nieznany.
DocImageInfo? imageInfo(Uint8List b) {
  bool starts(List<int> magic, [int at = 0]) {
    if (b.length < at + magic.length) return false;
    for (var i = 0; i < magic.length; i++) {
      if (b[at + i] != magic[i]) return false;
    }
    return true;
  }

  int be16(int at) => at + 2 <= b.length ? (b[at] << 8) | b[at + 1] : 0;
  int le16(int at) => at + 2 <= b.length ? b[at] | (b[at + 1] << 8) : 0;
  int be32(int at) => at + 4 <= b.length ? (be16(at) << 16) | be16(at + 2) : 0;
  int le32(int at) => at + 4 <= b.length ? le16(at) | (le16(at + 2) << 16) : 0;

  if (starts(const [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])) {
    return (format: 'PNG', width: be32(16), height: be32(20));
  }
  if (starts(const [0xFF, 0xD8])) {
    // Pierwszy znacznik SOF podaje rozmiar.
    var i = 2;
    while (i + 9 < b.length) {
      if (b[i] != 0xFF) {
        i++;
        continue;
      }
      final marker = b[i + 1];
      if (marker == 0xFF) {
        i++;
        continue;
      }
      if (marker == 0xD8 ||
          marker == 0x01 ||
          (marker >= 0xD0 && marker <= 0xD7)) {
        i += 2;
        continue;
      }
      final length = be16(i + 2);
      if ((marker >= 0xC0 && marker <= 0xCF) &&
          marker != 0xC4 &&
          marker != 0xC8 &&
          marker != 0xCC) {
        return (format: 'JPEG', width: be16(i + 7), height: be16(i + 5));
      }
      if (length < 2) break;
      i += 2 + length;
    }
    return (format: 'JPEG', width: 0, height: 0);
  }
  if (starts('GIF8'.codeUnits)) {
    return (format: 'GIF', width: le16(6), height: le16(8));
  }
  if (starts('BM'.codeUnits) && b.length > 26) {
    return (
      format: 'BMP',
      width: le32(18),
      height: le32(22).toSigned(32).abs(),
    );
  }
  if (starts('RIFF'.codeUnits) && starts('WEBP'.codeUnits, 8)) {
    if (starts('VP8X'.codeUnits, 12) && b.length >= 30) {
      final w = 1 + (b[24] | (b[25] << 8) | (b[26] << 16));
      final h = 1 + (b[27] | (b[28] << 8) | (b[29] << 16));
      return (format: 'WebP', width: w, height: h);
    }
    if (starts('VP8 '.codeUnits, 12) && b.length >= 30) {
      return (
        format: 'WebP',
        width: le16(26) & 0x3FFF,
        height: le16(28) & 0x3FFF,
      );
    }
    if (starts('VP8L'.codeUnits, 12) && b.length >= 25) {
      final bits = le32(21);
      return (
        format: 'WebP',
        width: (bits & 0x3FFF) + 1,
        height: ((bits >> 14) & 0x3FFF) + 1,
      );
    }
    return (format: 'WebP', width: 0, height: 0);
  }
  if (starts(const [0xD7, 0xCD, 0xC6, 0x9A]) ||
      starts(const [0x01, 0x00, 0x09, 0x00]) ||
      starts(const [0x02, 0x00, 0x09, 0x00])) {
    return (format: 'WMF', width: 0, height: 0);
  }
  if (starts(const [0x01, 0x00, 0x00, 0x00]) && starts(' EMF'.codeUnits, 40)) {
    return (format: 'EMF', width: 0, height: 0);
  }
  if (starts('II*\u0000'.codeUnits) || starts('MM\u0000*'.codeUnits)) {
    return (format: 'TIFF', width: 0, height: 0);
  }
  if (starts(const [0x00, 0x00, 0x01, 0x00])) {
    return (format: 'ICO', width: 0, height: 0);
  }
  var i = 0;
  while (i < b.length &&
      i < 256 &&
      (b[i] <= 0x20 || b[i] == 0xEF || b[i] == 0xBB || b[i] == 0xBF)) {
    i++;
  }
  if (starts('<svg'.codeUnits, i) || starts('<?xml'.codeUnits, i)) {
    return (format: 'SVG', width: 0, height: 0);
  }
  return null;
}

/// Formaty, które widok rysuje.
bool isDrawableImage(String format) =>
    const {'PNG', 'JPEG', 'GIF', 'BMP', 'WebP'}.contains(format);
