import 'package:flutter/foundation.dart'
    show listEquals, precisionErrorTolerance;
import 'package:flutter/rendering.dart' show SelectedContent;
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/md.dart';
import 'package:rc_ui/src/components/rc_checkbox.dart';
import 'package:rc_ui/src/message/md_render_context.dart';
import 'package:rc_ui/src/message/md_text.dart';
import 'package:rc_ui/src/message/rc_bidi.dart';
import 'package:rc_ui/src/message/rc_code_block.dart';
import 'package:rc_ui/src/message/rc_message_options.dart';
import 'package:rc_ui/src/message/rc_pressable.dart';
import 'package:rc_ui/src/message/rc_quote.dart';
import 'package:rc_ui/src/theme/generated/rc_colors.g.dart';
import 'package:rc_ui/src/theme/rc_code_colors.dart';
import 'package:rc_ui/src/theme/rc_metrics.dart';
import 'package:rc_ui/src/theme/rc_shadows.dart';
import 'package:rc_ui/src/theme/rc_typography.dart';

// Ikony w jednym miejscu: później może je zastąpić font ikon Rocket.Chat.

/// Cytaty i listy wcinają treść tylko do tej głębokości; głębiej treść
/// stoi w tej samej kolumnie, żeby wąski ekran nie stracił szerokości.
const _maxIndentDepth = 4;

/// Treść wiadomości: bloki z `messageBlocks` (`package:rc_core/md.dart`).
///
/// Rysuje akapity, nagłówki, formatowanie, kod, cytaty, listy, zadania,
/// tabele, linki, wzmianki, emoji, kolory, czas, spoilery i wzory (jako
/// tekst źródłowy). Tekst całej wiadomości można zaznaczyć i skopiować.
///
/// Wymaga ograniczonej szerokości. Linki, wzmianki i zakryte spoilery
/// obsługuje mysz, dotyk i klawiatura (Tab, Enter); adresy otwiera tylko
/// [RcMessageBodyOptions.onLinkTap].
///
/// Tekst ma p2 (14/20), a w profilu dotykowym 16/22
/// (`RcTypography.messageBodyTouch`). W `RcMessageTile` prawy przycisk myszy
/// i przytrzymanie należą do kafelka (menu wiadomości), więc treść nie ma
/// własnego menu zaznaczania, a na dotyku nie zaznacza tekstu.
class RcMessageBody extends StatefulWidget {
  const RcMessageBody({
    required this.blocks,
    required this.options,
    this.selectable = true,
    super.key,
  });

  final List<MdBlock> blocks;
  final RcMessageBodyOptions options;

  /// `false`, gdy zaznaczanie zapewnia przodek (np. jeden `SelectionArea`
  /// na kilka wiadomości).
  final bool selectable;

  @override
  State<RcMessageBody> createState() => _RcMessageBodyState();
}

class _RcMessageBodyState extends State<RcMessageBody> {
  final _revealed = <int>{};
  Widget? _built;
  List<Object?> _builtFrom = const [];

  // Obszar zaznaczania nie jest przystankiem Tab; przystankami są linki,
  // wzmianki i spoilery w treści.
  final _selectionFocus = FocusNode(
    debugLabel: 'RcMessageBody',
    skipTraversal: true,
  );

  @override
  void dispose() {
    _selectionFocus.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(RcMessageBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Numery spoilerów dotyczą konkretnej treści; po edycji wszystko
    // jest znowu zakryte.
    if (!_sameBlocks(oldWidget.blocks, widget.blocks)) _revealed.clear();
  }

  static bool _sameBlocks(List<MdBlock> a, List<MdBlock> b) =>
      identical(a, b) || listEquals(a, b);

  void _reveal(int id) {
    if (_revealed.add(id)) setState(() => _built = null);
  }

  @override
  Widget build(BuildContext context) {
    final metrics = RcMetrics.of(context);
    final inTile = MessageTileScope.contains(context);
    // W kafelku na dotyku przytrzymanie otwiera menu wiadomości, więc treść
    // nie zaznacza tekstu.
    final selectable = widget.selectable && !(inTile && metrics.isTouch);
    final inputs = <Object?>[
      widget.options,
      selectable,
      inTile,
      RcColors.of(context),
      RcTypography.of(context),
      metrics,
      RcCodeColors.of(context),
      RcShadows.of(context),
    ];
    // Ten sam obiekt widżetu pozwala Flutterowi pominąć przebudowę treści,
    // gdy rodzic (np. kafelek na hover) przebudowuje się z tymi samymi danymi.
    final cached = _built;
    if (cached != null &&
        listEquals(inputs, _builtFrom.sublist(1)) &&
        _sameBlocks(_builtFrom.first! as List<MdBlock>, widget.blocks)) {
      return cached;
    }
    final ctx = MdRenderContext(
      colors: inputs[3]! as RcColors,
      typography: messageTypography(inputs[4]! as RcTypography, metrics),
      metrics: metrics,
      code: inputs[6]! as RcCodeColors,
      shadows: inputs[7]! as RcShadows,
      options: widget.options,
      isRevealed: _revealed.contains,
      onReveal: _reveal,
    );
    // Styl bazowy zastępuje otoczenie (np. podkreślenie poza Material).
    Widget body = DefaultTextStyle(
      style: ctx.typography.p2.copyWith(color: ctx.colors.fontDefault),
      child: _BlockBuilder(
        SpoilerCounter(),
        separateLines: selectable,
        inTile: inTile,
      ).column(widget.blocks, ctx, 0),
    );
    if (selectable) {
      // W kafelku prawy przycisk otwiera menu wiadomości zamiast menu
      // zaznaczania; kopiowanie zostaje pod Ctrl+C. Pusty budowniczy, nie
      // null: SelectableRegion po prawym przycisku i tak pokazuje menu
      // i z null rzuca, gdy zaznaczenie ma już nakładkę.
      body = inTile
          ? SelectionArea(
              focusNode: _selectionFocus,
              contextMenuBuilder: (_, _) => const SizedBox.shrink(),
              child: body,
            )
          : SelectionArea(focusNode: _selectionFocus, child: body);
    }
    _builtFrom = [widget.blocks, ...inputs];
    return _built = body;
  }
}

final class _BlockBuilder {
  _BlockBuilder(
    this.counter, {
    required this.separateLines,
    required this.inTile,
  });

  final SpoilerCounter counter;

  /// Grupy zaznaczania z separatorami linii. Tylko pod własnym
  /// `SelectionArea`: zagnieżdżone grupy pod przewijaną listą przodka gubią
  /// zaznaczenie „zaznacz wszystko”.
  final bool separateLines;

  /// Treść w `RcMessageTile`: tekst czyta etykieta wiadomości, więc czytnik
  /// nie dostaje nagłówków ani znaczników list.
  final bool inTile;

  Widget _group(_SelectionSeparator separator, Widget child) => separateLines
      ? _SelectionGroup(separator: separator, child: child)
      : child;

  Widget column(List<MdBlock> blocks, MdRenderContext ctx, int depth) =>
      _lines([for (final b in blocks) block(b, ctx, depth)]);

  /// Kolumna, której skopiowany tekst ma każde dziecko w osobnej linii.
  Widget _lines(List<Widget> children) => _group(
    _SelectionSeparator.line,
    Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: children,
    ),
  );

  TextStyle _base(MdRenderContext ctx) =>
      ctx.typography.p2.copyWith(color: ctx.colors.fontDefault);

  Widget _text(
    List<MdInline> inlines,
    TextStyle style,
    MdRenderContext ctx, {
    TextAlign? align,
  }) => _group(
    // Kod w linii to osobny tekst w WidgetSpan: akapit kopiuje się w całości
    // jako jedna linia.
    _SelectionSeparator.none,
    MdParagraphText(
      inlines: inlines,
      style: style,
      context: ctx,
      firstSpoilerId: counter.reserve(inlines),
      textAlign: align,
    ),
  );

  Widget block(MdBlock block, MdRenderContext ctx, int depth) {
    final t = ctx.typography;
    final c = ctx.colors;
    final m = ctx.metrics;
    final base = _base(ctx);
    switch (block) {
      case MdParagraph(:final children):
        return _text(children, base, ctx);
      case MdHeading(:final level, :final children):
        final style = switch (level) {
          1 => t.h1,
          2 => t.h2,
          3 => t.h3,
          4 => t.h4,
          _ => t.h5,
        };
        final text = _text(
          children,
          style.copyWith(color: c.fontTitlesLabels),
          ctx,
        );
        return inTile ? text : Semantics(header: true, child: text);
      case MdQuote(:final children):
        final inner = column(children, ctx, depth + 1);
        return depth < _maxIndentDepth ? RcQuote(child: inner) : inner;
      case MdSpoilerBlock(:final children):
        final id = counter.next++;
        if (!ctx.hidden && ctx.isRevealed(id)) {
          return column(children, ctx, depth);
        }
        final inner = column(children, ctx.asHidden(), depth);
        if (ctx.hidden) return inner;
        return _HiddenSpoilerBlock(
          label: ctx.options.labels.spoiler,
          onReveal: () => ctx.onReveal(id),
          child: inner,
        );
      case MdCode(:final lines, :final language):
        final code = lines.map((l) => l.text).join('\n');
        if (ctx.hidden) {
          return RcCodeBlock(
            code: maskSpoiler(code),
            copyLabel: ctx.options.labels.copyCode,
            copyable: false,
            highlighter: (code, _, _, style) =>
                TextSpan(text: code, style: ctx.hiddenStyle(style)),
          );
        }
        return RcCodeBlock(
          code: code,
          language: language,
          copyLabel: ctx.options.labels.copyCode,
          highlighter: ctx.options.codeHighlighter,
          onCopied: ctx.options.onCodeCopied,
        );
      case MdListBlock():
        return _lines(_listItems(block, ctx, depth));
      case MdTable():
        return _table(block, ctx);
      case MdHorizontalRule():
        return Padding(
          padding: EdgeInsets.symmetric(vertical: m.spacing(8)),
          child: SizedBox(
            height: m.borderDefault,
            child: ColoredBox(color: c.strokeExtraLight),
          ),
        );
      case MdLineBreak():
        return Text('', style: base);
      case MdKatex(:final tex):
        // Serwer zostawia nowe linie z ograniczników `\[` i `\]`.
        return _text([MdInlineKatex(tex.trim())], base, ctx);
      case MdBigEmoji(:final emoji):
        return _text(emoji, t.h1.copyWith(color: c.fontDefault), ctx);
    }
  }

  List<Widget> _listItems(MdListBlock list, MdRenderContext ctx, int depth) {
    final base = _base(ctx);
    // Znaczniki nie trafiają do zaznaczenia, jak w przeglądarce.
    const unselectable = SelectionContainer.disabled;
    final items = switch (list) {
      MdUnorderedList(:final items) => [
        for (final item in items)
          (
            unselectable(
              child: ExcludeSemantics(
                excluding: inTile,
                child: Text(_bullets[depth % _bullets.length], style: base),
              ),
            ),
            item.children,
            item.nested,
          ),
      ],
      MdOrderedList(:final items) => [
        for (final (i, item) in items.indexed)
          (
            unselectable(
              child: ExcludeSemantics(
                excluding: inTile,
                child: Text('${item.number ?? i + 1}.', style: base),
              ),
            ),
            item.children,
            item.nested,
          ),
      ],
      MdTasks(:final tasks) => [
        for (final task in tasks)
          (
            unselectable(
              child: _TaskBox(done: task.done, style: base, ctx: ctx),
            ),
            task.children,
            task.nested,
          ),
      ],
    };
    // Za limitem wcięcia podlisty stoją w tej samej kolumnie co rodzic.
    final nestInside = depth + 1 < _maxIndentDepth;
    return [
      for (final (marker, inlines, nested) in items) ...[
        // Znacznik po stronie początku tekstu punktu (jak `dir="auto"`).
        RcAutoDirection(
          text: plainText([MdParagraph(inlines)]),
          child: _ListRow(
            marker: marker,
            child: _lines([
              _text(inlines, base, ctx),
              if (nestInside)
                for (final n in nested) ..._listItems(n, ctx, depth + 1),
            ]),
          ),
        ),
        if (!nestInside)
          for (final n in nested) ..._listItems(n, ctx, depth + 1),
      ],
    ];
  }

  static const _bullets = ['•', '◦', '▪'];

  Widget _table(MdTable table, MdRenderContext ctx) {
    final c = ctx.colors;
    final m = ctx.metrics;
    final t = ctx.typography;
    final columns = [
      table.header.length,
      for (final row in table.rows) row.cells.length,
    ].fold(0, (a, b) => a > b ? a : b);
    if (columns == 0) return const SizedBox.shrink();

    TableRow row(List<MdTableCell> cells, TextStyle style) => TableRow(
      children: [
        for (var i = 0; i < columns; i++)
          if (i < cells.length)
            Padding(
              padding: m.tableCellPadding,
              child: _text(
                cells[i].children,
                style,
                ctx,
                align: switch (cells[i].align ?? _headerAlign(table, i)) {
                  MdTableAlign.center => TextAlign.center,
                  // Jawne `:--`/`--:` jak `align` w HTML oryginału: strona ekranu.
                  // rc-kierunek-ok: jawne wyrównanie kolumny z treści
                  MdTableAlign.right => TextAlign.right,
                  // rc-kierunek-ok: jawne wyrównanie kolumny z treści
                  MdTableAlign.left => TextAlign.left,
                  // Bez wyrównania w treści: od początku tekstu, także w RTL.
                  null => TextAlign.start,
                },
              ),
            )
          else
            const SizedBox.shrink(),
      ],
    );

    final grid = Table(
      border: TableBorder.all(
        color: c.strokeExtraLight,
        width: m.borderDefault,
      ),
      defaultColumnWidth: MinColumnWidth(
        const IntrinsicColumnWidth(),
        FixedColumnWidth(m.tableCellMaxWidth),
      ),
      children: [
        if (table.header.isNotEmpty)
          row(table.header, t.p2b.copyWith(color: c.fontTitlesLabels)),
        for (final r in table.rows)
          row(r.cells, t.p2.copyWith(color: c.fontDefault)),
      ],
    );
    if (!separateLines) {
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: grid,
      );
    }
    return _SelectionGroup(
      separator: _SelectionSeparator.tableCell,
      scrollHorizontally: true,
      child: grid,
    );
  }

  static MdTableAlign? _headerAlign(MdTable table, int column) =>
      column < table.header.length ? table.header[column].align : null;
}

enum _SelectionSeparator {
  /// Fragmenty jednego akapitu.
  none,

  /// Bloki, punkty listy.
  line,

  /// Komórki tabeli: tabulator w wierszu, nowa linia między wierszami.
  tableCell,
}

/// Grupa zaznaczania z separatorem w kopiowanym tekście.
///
/// `SelectionArea` skleja teksty bez odstępów, więc bez grup cała
/// wiadomość kopiowała się jako jedna linia.
class _SelectionGroup extends StatefulWidget {
  const _SelectionGroup({
    required this.separator,
    required this.child,
    this.scrollHorizontally = false,
  });

  final _SelectionSeparator separator;
  final Widget child;

  /// Dziecko w poziomym przewijaniu. Komórki rejestrują się wprost w grupie:
  /// grupy zagnieżdżone pod obszarem zaznaczania przewijania gubią
  /// „zaznacz wszystko” po kolejnej klatce.
  final bool scrollHorizontally;

  @override
  State<_SelectionGroup> createState() => _SelectionGroupState();
}

class _SelectionGroupState extends State<_SelectionGroup> {
  late final _delegate = _JoiningSelectionDelegate(widget.separator);

  @override
  void didUpdateWidget(_SelectionGroup oldWidget) {
    super.didUpdateWidget(oldWidget);
    _delegate.separator = widget.separator;
  }

  @override
  void dispose() {
    _delegate.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SelectionContainer(
    delegate: _delegate,
    child: widget.scrollHorizontally
        ? SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SelectionRegistrarScope(
              registrar: _delegate,
              child: widget.child,
            ),
          )
        : widget.child,
  );
}

final class _JoiningSelectionDelegate extends StaticSelectionContainerDelegate {
  _JoiningSelectionDelegate(this.separator);

  _SelectionSeparator separator;

  @override
  SelectedContent? getSelectedContent() {
    final out = StringBuffer();
    double? lastTop;
    var empty = true;
    // Dzieci są posortowane w kolejności czytania.
    for (final selectable in selectables) {
      final content = selectable.getSelectedContent();
      if (content == null) continue;
      final top = MatrixUtils.transformPoint(
        selectable.getTransformTo(null),
        Offset.zero,
      ).dy;
      if (!empty) {
        out.write(switch (separator) {
          _SelectionSeparator.none => '',
          _SelectionSeparator.line => '\n',
          // Komórki jednego wiersza tabeli zaczynają się na tej samej
          // wysokości.
          _SelectionSeparator.tableCell =>
            top > lastTop! + precisionErrorTolerance ? '\n' : '\t',
        });
      }
      out.write(content.plainText);
      lastTop = top;
      empty = false;
    }
    return empty ? null : SelectedContent(plainText: out.toString());
  }
}

/// Wiersz listy: znacznik w kolumnie wcięcia, treść obok.
class _ListRow extends StatelessWidget {
  const _ListRow({required this.marker, required this.child});

  final Widget marker;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final m = RcMetrics.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Szerszy numer (np. „100.”) poszerza kolumnę zamiast się łamać.
        ConstrainedBox(
          constraints: BoxConstraints(minWidth: m.listIndent),
          child: Padding(
            padding: EdgeInsetsDirectional.only(end: m.spacing(8)),
            child: Align(
              alignment: AlignmentDirectional.topEnd,
              widthFactor: 1,
              child: marker,
            ),
          ),
        ),
        Expanded(child: child),
      ],
    );
  }
}

/// Pole zadania tylko do odczytu, wyrównane do pierwszej linii tekstu.
class _TaskBox extends StatelessWidget {
  const _TaskBox({required this.done, required this.style, required this.ctx});

  final bool done;
  final TextStyle style;
  final MdRenderContext ctx;

  @override
  Widget build(BuildContext context) {
    final c = ctx.colors;
    final m = ctx.metrics;
    return Semantics(
      checked: done,
      child: Text.rich(
        WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: Container(
            width: m.taskCheckbox,
            height: m.taskCheckbox,
            decoration: BoxDecoration(
              color: done ? c.primary.background : null,
              borderRadius: BorderRadius.circular(m.radiusSmall),
              border: Border.all(
                color: done ? c.primary.background : c.strokeDark,
                width: m.borderDefault,
              ),
            ),
            child: done
                ? CustomPaint(
                    painter: RcCheckMarkPainter(
                      indeterminate: false,
                      color: c.primary.font,
                      stroke: m.borderMedium,
                    ),
                  )
                : null,
          ),
        ),
        style: style,
      ),
    );
  }
}

/// Zakryty spoiler blokowy: treść zamaskowana i niewidoczna dla czytnika,
/// odsłania ją kliknięcie, dotknięcie albo Enter.
class _HiddenSpoilerBlock extends StatefulWidget {
  const _HiddenSpoilerBlock({
    required this.label,
    required this.onReveal,
    required this.child,
  });

  final String label;
  final VoidCallback onReveal;
  final Widget child;

  @override
  State<_HiddenSpoilerBlock> createState() => _HiddenSpoilerBlockState();
}

class _HiddenSpoilerBlockState extends State<_HiddenSpoilerBlock> {
  final _focus = FocusNode(debugLabel: 'md-spoiler-block');

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  void _reveal() {
    // Po odsłonięciu ten widżet znika razem z węzłem; bez przejścia dalej
    // fokus wracałby do poprzednio fokusowanego elementu.
    if (_focus.hasPrimaryFocus) _focus.nextFocus();
    widget.onReveal();
  }

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    return RcPressable(
      onPressed: _reveal,
      focusNode: _focus,
      semanticLabel: widget.label,
      tooltip: widget.label,
      expandTapTarget: false,
      builder: (context, s) => RcFocusRing(
        visible: s.focused,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(m.radiusMedium),
            border: Border.all(
              color: s.focused ? c.strokeHighlight : Colors.transparent,
              width: m.borderDefault,
            ),
          ),
          child: widget.child,
        ),
      ),
    );
  }
}
