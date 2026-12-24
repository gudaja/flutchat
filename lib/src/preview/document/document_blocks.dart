import 'dart:math' as math;

import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/preview/document/document_model.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

// Ikony w jednym miejscu: później może je zastąpić font ikon Rocket.Chat.
abstract final class _Icons {
  static const image = RcIcons.image;
}

/// Zaznaczenie trafienia szukania w akapicie: akapit w bloku, początek, długość, czy
/// bieżące.
typedef DocMark = ({int paragraph, int start, int length, bool current});

/// Obrazy dokumentu w pamięci podręcznej obrazów: po zamknięciu podglądu są z niej
/// usuwane, żeby pamięć wróciła od razu, a nie po wyparciu przez inne obrazy.
final class DocImageCache {
  final Set<ImageProvider> _providers = {};

  ImageProvider provider(Uint8List bytes, int width) {
    final provider = ResizeImage(MemoryImage(bytes), width: width);
    _providers.add(provider);
    return provider;
  }

  void dispose() {
    for (final provider in _providers) {
      unawaitedEvict(provider);
    }
    _providers.clear();
  }

  @visibleForTesting
  int get count => _providers.length;

  static void unawaitedEvict(ImageProvider provider) {
    provider.evict().ignore();
  }
}

/// Wspólne dla rysowania bloków: style, kolory, reakcja na linki.
final class DocBlockContext {
  DocBlockContext({
    required this.onLink,
    required this.images,
    required this.currentKey,
  });

  /// Link z treści: adres zewnętrzny albo `#kotwica`.
  final void Function(String link, String label) onLink;
  final DocImageCache images;

  /// Klucz akapitu z bieżącym trafieniem (do pokazania go na ekranie).
  final GlobalKey currentKey;

  /// Położenie bieżącego trafienia w tekście tego akapitu (link i indeks górny liczą się
  /// jako jeden znak zastępczy), zapisywane przy rysowaniu.
  TextRange currentRange = TextRange.empty;
}

/// Licznik położenia w tekście akapitu przy składaniu odcinków.
final class _Cursor {
  int outer = 0;

  /// W linku: wszystkie kawałki to jeden znak zastępczy w [placeholder].
  int? placeholder;
}

/// Kierunek akapitu: z pliku, a bez oznaczenia z pierwszej litery o silnym kierunku
/// (tekst hebrajski albo arabski bez `bidi` też czyta się od prawej).
bool paragraphRtl(DocParagraph p) {
  if (p.rtl) return true;
  for (final run in p.runs) {
    for (final c in run.text.runes) {
      if ((c >= 0x0590 && c <= 0x08FF) ||
          (c >= 0xFB1D && c <= 0xFDFF) ||
          (c >= 0xFE70 && c <= 0xFEFF)) {
        return true;
      }
      if ((c >= 0x41 && c <= 0x5A) ||
          (c >= 0x61 && c <= 0x7A) ||
          (c >= 0xC0 && c <= 0x024F) ||
          (c >= 0x0370 && c <= 0x058F)) {
        return false;
      }
    }
  }
  return false;
}

TextDirection _direction(bool rtl) =>
    rtl ? TextDirection.rtl : TextDirection.ltr;

TextAlign _align(DocAlign align) => switch (align) {
  DocAlign.start => TextAlign.start,
  DocAlign.center => TextAlign.center,
  DocAlign.end => TextAlign.end,
  DocAlign.justify => TextAlign.justify,
};

/// Styl nagłówka poziomu [level] (1–6) z typografii motywu.
TextStyle headingStyle(RcTypography t, int level) => switch (level) {
  1 => t.h1,
  2 => t.h2,
  3 => t.h3,
  4 => t.h4,
  5 => t.h5,
  _ => t.p1b,
};

/// Akapit, nagłówek albo element listy. Linki są osobnymi celami fokusu (Tab, Enter),
/// a trafienia szukania są podświetlone.
class DocParagraphView extends StatelessWidget {
  const DocParagraphView({
    required this.paragraph,
    required this.base,
    required this.context,
    this.marks = const [],
    this.paragraphIndex = 0,
    super.key,
  });

  final DocParagraph paragraph;
  final TextStyle base;
  final DocBlockContext context;
  final List<DocMark> marks;

  /// Numer akapitu w bloku (dla trafień szukania).
  final int paragraphIndex;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final p = paragraph;
    final heading = p.heading;
    final style = heading > 0
        ? headingStyle(t, heading).copyWith(color: c.fontTitlesLabels)
        : base;
    final own = [
      for (final mark in marks)
        if (mark.paragraph == paragraphIndex) mark,
    ];
    final hasCurrent = own.any((mark) => mark.current);
    final spans = _spans(context, p.runs, style, own, _Cursor());
    Widget text = Text.rich(
      key: hasCurrent ? this.context.currentKey : null,
      TextSpan(style: style, children: spans),
      textAlign: _align(p.align),
      softWrap: !p.preformatted,
    );
    if (p.preformatted) {
      text = SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: text,
      );
    }
    if (heading > 0) text = Semantics(header: true, child: text);
    final label = p.listLabel;
    final indentStep = m.spacing(24);
    final level = p.isListItem ? p.listLevel : p.indent;
    final indent = indentStep * math.min(level, 8);
    var body = text;
    if (label != null) {
      // Znacznik listy obok tekstu z wcięciem wiszącym; przy kopiowaniu go nie ma.
      body = Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ConstrainedBox(
            constraints: BoxConstraints(minWidth: indentStep),
            child: Padding(
              padding: EdgeInsetsDirectional.only(end: m.spacing(6)),
              child: SelectionContainer.disabled(
                child: Text(label, style: style),
              ),
            ),
          ),
          Expanded(child: text),
        ],
      );
    }
    if (indent > 0) {
      body = Padding(
        padding: EdgeInsetsDirectional.only(start: indent),
        child: body,
      );
    }
    return Directionality(
      textDirection: _direction(paragraphRtl(p)),
      child: DocSelectionGroup(separator: '', child: body),
    );
  }

  List<InlineSpan> _spans(
    BuildContext context,
    List<DocRun> runs,
    TextStyle base,
    List<DocMark> marks,
    _Cursor cursor,
  ) {
    final c = RcColors.of(context);
    final out = <InlineSpan>[];
    var offset = 0;
    var i = 0;
    while (i < runs.length) {
      final run = runs[i];
      final link = run.link;
      if (link != null) {
        // Odcinki z tym samym linkiem to jeden cel fokusu.
        final group = <(DocRun, int)>[];
        while (i < runs.length && runs[i].link == link) {
          group.add((runs[i], offset));
          offset += runs[i].text.length;
          i++;
        }
        final children = <InlineSpan>[];
        cursor.placeholder = cursor.outer;
        for (final (r, at) in group) {
          children.addAll(_pieces(context, r, at, base, marks, cursor));
        }
        cursor
          ..placeholder = null
          ..outer += 1;
        final label = group.map((g) => g.$1.text).join();
        out.add(
          WidgetSpan(
            alignment: PlaceholderAlignment.baseline,
            baseline: TextBaseline.alphabetic,
            child: DocLink(
              label: label,
              onOpen: () => this.context.onLink(link, label),
              child: Text.rich(
                TextSpan(
                  style: base.copyWith(
                    color: c.fontInfo,
                    decoration: TextDecoration.underline,
                    decorationColor: c.fontInfo,
                  ),
                  children: children,
                ),
              ),
            ),
          ),
        );
        continue;
      }
      out.addAll(_pieces(context, run, offset, base, marks, cursor));
      offset += run.text.length;
      i++;
    }
    return out;
  }

  /// Odcinek podzielony na kawałki z trafieniami i bez.
  List<InlineSpan> _pieces(
    BuildContext context,
    DocRun run,
    int at,
    TextStyle base,
    List<DocMark> marks,
    _Cursor cursor,
  ) {
    final c = RcColors.of(context);
    final style = runStyle(context, base, run.style);
    final inline = run.style & (DocStyle.superscript | DocStyle.subscript) == 0;
    InlineSpan add(String piece, TextStyle style, {bool current = false}) {
      if (current) {
        final at = cursor.placeholder ?? cursor.outer;
        this.context.currentRange = cursor.placeholder != null || !inline
            ? TextRange(start: at, end: at + 1)
            : TextRange(start: at, end: at + piece.length);
      }
      if (cursor.placeholder == null) cursor.outer += inline ? piece.length : 1;
      return _span(piece, style, run.style);
    }

    final text = run.text;
    final end = at + text.length;
    final out = <InlineSpan>[];
    var cut = at;
    for (final mark in marks) {
      final from = math.max(mark.start, cut);
      final to = math.min(mark.start + mark.length, end);
      if (to <= from) continue;
      if (from > cut) out.add(add(text.substring(cut - at, from - at), style));
      // Tło ostrzeżenia jest jasne we wszystkich motywach, więc tekst zawsze ciemny.
      out.add(
        add(
          text.substring(from - at, to - at),
          style.copyWith(
            backgroundColor: mark.current
                ? c.primary.background
                : c.statusBackgroundWarning,
            color: mark.current ? c.primary.font : c.fontPureBlack,
          ),
          current: mark.current,
        ),
      );
      cut = to;
    }
    if (cut < end) out.add(add(text.substring(cut - at), style));
    return out;
  }

  /// Indeks górny i dolny jako mniejszy tekst przesunięty względem linii bazowej.
  InlineSpan _span(String text, TextStyle style, int bits) {
    final up = bits & DocStyle.superscript != 0;
    final down = bits & DocStyle.subscript != 0;
    if (!up && !down) return TextSpan(text: text, style: style);
    final size = style.fontSize ?? 14;
    return WidgetSpan(
      alignment: PlaceholderAlignment.baseline,
      baseline: TextBaseline.alphabetic,
      child: Transform.translate(
        offset: Offset(0, up ? -size * 0.35 : size * 0.2),
        child: Text(text, style: style.copyWith(fontSize: size * 0.72)),
      ),
    );
  }
}

/// Styl odcinka: pogrubienie, kursywa, podkreślenie, przekreślenie, kod. Kolorów
/// z pliku nie ma: tekst ma kolor motywu, więc jest czytelny w każdym z nich.
TextStyle runStyle(BuildContext context, TextStyle base, int bits) {
  if (bits == 0) return base;
  final t = RcTypography.of(context);
  var style = base;
  if (bits & DocStyle.bold != 0) {
    style = style.copyWith(fontWeight: FontWeight.w700);
  }
  if (bits & DocStyle.italic != 0) {
    style = style.copyWith(fontStyle: FontStyle.italic);
  }
  final decorations = [
    if (bits & DocStyle.underline != 0) TextDecoration.underline,
    if (bits & DocStyle.strike != 0) TextDecoration.lineThrough,
  ];
  if (decorations.isNotEmpty) {
    style = style.copyWith(
      decoration: TextDecoration.combine([?style.decoration, ...decorations]),
    );
  }
  if (bits & DocStyle.code != 0) {
    style = style.copyWith(
      fontFamily: t.mono.fontFamily,
      fontFamilyFallback: t.mono.fontFamilyFallback,
    );
  }
  return style;
}

/// Link w tekście: cel fokusu (Tab, Enter, Spacja), kursor wskazujący, węzeł linku dla
/// czytnika ekranu.
class DocLink extends StatefulWidget {
  const DocLink({
    required this.label,
    required this.onOpen,
    required this.child,
    super.key,
  });

  final String label;
  final VoidCallback onOpen;
  final Widget child;

  @override
  State<DocLink> createState() => _DocLinkState();
}

class _DocLinkState extends State<DocLink> {
  bool _focused = false;
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    return Semantics(
      link: true,
      label: widget.label,
      onTap: widget.onOpen,
      excludeSemantics: true,
      child: FocusableActionDetector(
        mouseCursor: SystemMouseCursors.click,
        onShowFocusHighlight: (value) => setState(() => _focused = value),
        onShowHoverHighlight: (value) => setState(() => _hovered = value),
        shortcuts: const {
          SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.numpadEnter): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
        },
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              widget.onOpen();
              return null;
            },
          ),
        },
        child: GestureDetector(
          onTap: widget.onOpen,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: _focused || _hovered ? c.surfaceHover : null,
              borderRadius: BorderRadius.circular(m.radiusMedium),
              border: _focused
                  ? Border.all(color: c.strokeHighlight, width: m.borderDefault)
                  : null,
            ),
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

/// Grupa zaznaczenia: kopiowany tekst części łączy [separator] (akapity nową linią,
/// komórki wiersza tabulatorem). Bez tego zaznaczenie przez kilka akapitów kopiuje się
/// jako jeden ciąg bez odstępów.
class DocSelectionGroup extends StatefulWidget {
  const DocSelectionGroup({
    required this.separator,
    required this.child,
    this.order,
    this.index = 0,
    super.key,
  });

  final String separator;
  final Widget child;

  /// Bloki przewijanej listy (lista łączy je bez odstępu): blok kończy się nową linią,
  /// gdy zaznaczenie sięga dalszego bloku.
  final DocSelectionOrder? order;

  /// Numer bloku w [order].
  final int index;

  @override
  State<DocSelectionGroup> createState() => _DocSelectionGroupState();
}

/// Grupy zaznaczania bloków przewijanej listy według numerów bloków.
final class DocSelectionOrder {
  final Map<int, _JoinDelegate> _groups = {};

  bool _selectedAfter(int index) => _groups.entries.any(
    (group) => group.key > index && group.value.value.hasSelection,
  );
}

class _DocSelectionGroupState extends State<DocSelectionGroup> {
  late final _JoinDelegate _delegate = _JoinDelegate(widget.separator, this);

  @override
  void initState() {
    super.initState();
    widget.order?._groups[widget.index] = _delegate;
  }

  @override
  void didUpdateWidget(DocSelectionGroup oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.order != widget.order || oldWidget.index != widget.index) {
      _unregister(oldWidget);
      widget.order?._groups[widget.index] = _delegate;
    }
  }

  void _unregister(DocSelectionGroup from) {
    final groups = from.order?._groups;
    if (groups != null && identical(groups[from.index], _delegate)) {
      groups.remove(from.index);
    }
  }

  bool get _continues => widget.order?._selectedAfter(widget.index) ?? false;

  @override
  void dispose() {
    _unregister(widget);
    _delegate.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      SelectionContainer(delegate: _delegate, child: widget.child);
}

final class _JoinDelegate extends StaticSelectionContainerDelegate {
  _JoinDelegate(this.separator, this._group);

  final String separator;
  final _DocSelectionGroupState _group;

  @override
  SelectedContent? getSelectedContent() {
    final parts = <String>[
      for (final selectable in selectables)
        if (selectable.getSelectedContent() case final SelectedContent data)
          data.plainText,
    ];
    if (parts.isEmpty) return null;
    final text = parts.join(separator);
    return SelectedContent(plainText: _group._continues ? '$text\n' : text);
  }
}

/// Obraz: zdekodowany do rozmiaru wyświetlania, z opisem z pliku dla czytnika ekranu;
/// obraz, którego nie ma albo nie da się go pokazać, zastępuje ramka z powodem.
class DocImageView extends StatelessWidget {
  const DocImageView({
    required this.image,
    required this.images,
    required this.maxWidth,
    super.key,
  });

  final DocImage image;
  final DocImageCache images;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final bytes = image.bytes;
    if (bytes != null && image.issue == null) {
      final ratio = MediaQuery.devicePixelRatioOf(context);
      final natural = image.width > 0 ? image.width.toDouble() : maxWidth;
      final width = math.min(natural, maxWidth);
      final height = image.width > 0 && image.height > 0
          ? width * image.height / image.width
          : null;
      final decodeWidth = math.max(1, (width * ratio).ceil());
      return Align(
        alignment: AlignmentDirectional.centerStart,
        child: Semantics(
          image: true,
          label: image.alt.isNotEmpty ? image.alt : l10n.documentImage,
          child: SizedBox(
            width: width,
            height: height,
            child: Image(
              image: images.provider(
                bytes,
                image.width > 0
                    ? math.min(decodeWidth, image.width)
                    : decodeWidth,
              ),
              fit: BoxFit.contain,
              excludeFromSemantics: true,
              errorBuilder: (context, _, _) =>
                  _placeholder(context, l10n.documentImageMissing),
            ),
          ),
        ),
      );
    }
    final reason = switch (image.issue) {
      DocImageIssue.external => l10n.documentImageExternal(image.url ?? ''),
      DocImageIssue.unsupported => l10n.documentImageUnsupported(
        image.formatName ?? '?',
      ),
      DocImageIssue.tooLarge => l10n.documentImageTooLarge,
      _ => l10n.documentImageMissing,
    };
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: Container(
        padding: EdgeInsets.all(m.spacing(8)),
        decoration: BoxDecoration(
          color: c.surfaceTint,
          borderRadius: BorderRadius.circular(m.radiusMedium),
          border: Border.all(color: c.strokeExtraLight, width: m.borderDefault),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: m.spacing(8),
          children: [
            Icon(_Icons.image, size: m.iconSize, color: c.fontSecondaryInfo),
            Flexible(
              child: Text(
                [if (image.alt.isNotEmpty) image.alt, reason].join(' · '),
                style: t.c1.copyWith(color: c.fontSecondaryInfo),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _placeholder(BuildContext context, String text) {
    final c = RcColors.of(context);
    final t = RcTypography.of(context);
    return Text(text, style: t.c1.copyWith(color: c.fontSecondaryInfo));
  }
}

/// Tabela (kawałek do `docTableChunkRows` wierszy). Szerokości kolumn są wspólne dla
/// kawałków jednej tabeli; tabela szersza od okna przewija się w poziomie.
class DocTableView extends StatefulWidget {
  const DocTableView({
    required this.table,
    required this.context,
    required this.maxWidth,
    required this.marks,
    super.key,
  });

  final DocTable table;
  final DocBlockContext context;
  final double maxWidth;
  final List<DocMark> marks;

  @override
  State<DocTableView> createState() => _DocTableViewState();
}

/// Komórka na siatce: kolumna, rozpiętość, numer pierwszego akapitu i czy to ciąg dalszy
/// scalenia w pionie (wtedy bez treści).
typedef _Slot = ({
  DocTableCell? cell,
  int column,
  int span,
  int paragraph,
  bool continues,
  bool lastOfMerge,
});

class _DocTableViewState extends State<DocTableView> {
  final _horizontal = ScrollController();

  @override
  void dispose() {
    _horizontal.dispose();
    super.dispose();
  }

  /// Rozkład komórek na siatce (jak w HTML: komórki scalone w pionie zajmują miejsce
  /// w następnych wierszach).
  List<List<_Slot>> _layout() {
    final table = widget.table;
    final columns = table.columnCount;
    final taken = <int, Map<int, (int, bool)>>{};
    final rows = <List<_Slot>>[];
    var paragraph = 0;
    for (var r = 0; r < table.rows.length; r++) {
      final slots = <_Slot>[];
      final busy = taken[r] ?? const {};
      var col = 0;
      void fillTaken() {
        while (busy.containsKey(col) && col < columns) {
          final (span, last) = busy[col]!;
          slots.add((
            cell: null,
            column: col,
            span: span,
            paragraph: -1,
            continues: true,
            lastOfMerge: last,
          ));
          col += span;
        }
      }

      for (final cell in table.rows[r].cells) {
        fillTaken();
        if (col >= columns) break;
        final span = math.min(cell.colSpan, columns - col);
        slots.add((
          cell: cell,
          column: col,
          span: span,
          paragraph: paragraph,
          continues: false,
          lastOfMerge: cell.rowSpan <= 1,
        ));
        paragraph += cell.blocks.whereType<DocParagraph>().length;
        final rowSpan = math.min(cell.rowSpan, table.rows.length - r);
        for (var rr = r + 1; rr < r + rowSpan; rr++) {
          (taken[rr] ??= {})[col] = (span, rr == r + rowSpan - 1);
        }
        col += span;
      }
      fillTaken();
      while (col < columns) {
        // Brakujące komórki wiersza: puste, żeby siatka się zamykała.
        slots.add((
          cell: const DocTableCell([]),
          column: col,
          span: 1,
          paragraph: paragraph,
          continues: false,
          lastOfMerge: true,
        ));
        col++;
        fillTaken();
      }
      rows.add(slots);
    }
    return rows;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final table = widget.table;
    final base = t.p2.copyWith(color: c.fontDefault);
    final scaler = MediaQuery.textScalerOf(context);
    final charWidth = scaler.scale(base.fontSize ?? 14) * 0.55;
    final padding = m.spacing(8);
    final limit = charWidth * 40;
    // Ramka komórki też zabiera miejsce tekstowi.
    final frame = padding * 2 + m.borderDefault;
    final bold = base.copyWith(fontWeight: FontWeight.w700);
    final painter = TextPainter(
      textDirection: _direction(table.rtl),
      textScaler: scaler,
      maxLines: 1,
    );
    double measure(String word) {
      if (word.isEmpty) return 0;
      painter
        ..text = TextSpan(text: word, style: bold)
        ..layout();
      return painter.width.ceilToDouble();
    }

    final widths = <double>[
      for (var i = 0; i < table.columnChars.length; i++)
        math.max(
          math.min(
                math.max(
                  table.columnChars[i] * charWidth,
                  measure(table.columnWords[i]),
                ),
                limit,
              ) +
              frame,
          m.spacing(48),
        ),
    ];
    painter.dispose();
    // Wąska tabela wypełnia szerokość tekstu razem z lewą krawędzią.
    final room = widget.maxWidth - m.borderDefault;
    final total = widths.fold<double>(0, (a, b) => a + b);
    if (total < room && total > 0) {
      final grow = room / total;
      for (var i = 0; i < widths.length; i++) {
        widths[i] *= grow;
      }
    }
    final border = BorderSide(color: c.strokeLight, width: m.borderDefault);
    final rows = _layout();
    final children = <Widget>[];
    for (var r = 0; r < rows.length; r++) {
      final header = table.rows[r].header;
      final cells = <Widget>[];
      for (final slot in rows[r]) {
        var width = 0.0;
        for (var k = slot.column; k < slot.column + slot.span; k++) {
          width += widths[k];
        }
        final cell = slot.cell;
        cells.add(
          Container(
            width: width,
            decoration: BoxDecoration(
              color: header ? c.surfaceTint : null,
              border: BorderDirectional(
                end: border,
                bottom: slot.lastOfMerge ? border : BorderSide.none,
              ),
            ),
            padding: EdgeInsets.all(padding),
            child: cell == null
                ? const SizedBox.shrink()
                : _cell(
                    context,
                    cell,
                    slot.paragraph,
                    header ? bold : base,
                    width - frame,
                  ),
          ),
        );
      }
      children.add(
        IntrinsicHeight(
          child: DocSelectionGroup(
            separator: '\t',
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: cells,
            ),
          ),
        ),
      );
    }
    final width = widths.fold<double>(0, (a, b) => a + b);
    return Semantics(
      container: true,
      label: table.continued
          ? null
          : l10n.documentTable(table.rows.length, table.columnCount),
      child: Directionality(
        textDirection: _direction(table.rtl),
        child: Scrollbar(
          controller: _horizontal,
          child: SingleChildScrollView(
            controller: _horizontal,
            scrollDirection: Axis.horizontal,
            child: Container(
              width: width + m.borderDefault,
              decoration: BoxDecoration(
                border: BorderDirectional(
                  start: border,
                  top: table.continued ? BorderSide.none : border,
                ),
              ),
              child: DocSelectionGroup(
                separator: '\n',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: children,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _cell(
    BuildContext context,
    DocTableCell cell,
    int firstParagraph,
    TextStyle base,
    double width,
  ) {
    final m = RcMetrics.of(context);
    var paragraph = firstParagraph;
    final children = <Widget>[];
    for (final block in cell.blocks) {
      if (block is DocParagraph) {
        children.add(
          DocParagraphView(
            paragraph: block,
            base: base,
            context: widget.context,
            marks: widget.marks,
            paragraphIndex: paragraph,
          ),
        );
        paragraph++;
      } else if (block is DocImage) {
        children.add(
          DocImageView(
            image: block,
            images: widget.context.images,
            maxWidth: math.max(width, m.spacing(16)),
          ),
        );
      }
    }
    return DocSelectionGroup(
      separator: '\n',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: m.spacing(4),
        children: children,
      ),
    );
  }
}
