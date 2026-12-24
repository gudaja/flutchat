import 'dart:math' as math;

import 'package:flutchat/src/preview/table/cell_format.dart';
import 'package:flutchat/src/preview/table/table_data.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

/// Najdłuższy tekst komórki rysowany w siatce; całość pokazuje pasek treści.
const _maxPaintedChars = 300;

/// Kolumny idą od A po lewej także w interfejsie od prawej do lewej, jak adresy komórek.
const _gridDirection =
    TextDirection.ltr; // rc-kierunek-ok: układ arkusza, nie tekstu interfejsu

/// Zaznaczenie: komórka początkowa (kotwica) i bieżąca; zakres między nimi.
@immutable
final class TableSelection {
  const TableSelection(
    this.anchorRow,
    this.anchorColumn,
    this.row,
    this.column,
  );

  const TableSelection.cell(this.row, this.column)
    : anchorRow = row,
      anchorColumn = column;

  final int anchorRow;
  final int anchorColumn;
  final int row;
  final int column;

  CellRange get range => CellRange(
    math.min(anchorRow, row),
    math.min(anchorColumn, column),
    math.max(anchorRow, row),
    math.max(anchorColumn, column),
  );

  @override
  bool operator ==(Object other) =>
      other is TableSelection &&
      other.anchorRow == anchorRow &&
      other.anchorColumn == anchorColumn &&
      other.row == row &&
      other.column == column;

  @override
  int get hashCode => Object.hash(anchorRow, anchorColumn, row, column);
}

/// Stan siatki dla ekranu podglądu: zaznaczenie i przewinięcie do komórki.
final class TableGridController extends ChangeNotifier {
  TableSelection _selection = const TableSelection.cell(0, 0);
  ({int row, int column})? _reveal;

  TableSelection get selection => _selection;

  /// Zaznacza komórkę albo (z [extend]) zakres od kotwicy i pokazuje ją.
  void select(int row, int column, {bool extend = false, bool reveal = true}) {
    final next = extend
        ? TableSelection(
            _selection.anchorRow,
            _selection.anchorColumn,
            row,
            column,
          )
        : TableSelection.cell(row, column);
    if (reveal) _reveal = (row: row, column: column);
    if (next == _selection && !reveal) return;
    _selection = next;
    notifyListeners();
  }

  void selectRange(TableSelection selection) {
    _selection = selection;
    notifyListeners();
  }

  /// Komórka do pokazania (jednorazowo).
  ({int row, int column})? takeReveal() {
    final r = _reveal;
    _reveal = null;
    return r;
  }
}

/// Siatka arkusza: nagłówki kolumn (A, B, C) i wierszy zawsze widoczne, przewijanie
/// w obu kierunkach z rysowaniem tylko widocznych komórek, zmiana szerokości kolumn
/// (przeciągnięcie granicy w nagłówku albo Alt+strzałka), zaznaczanie myszą, dotykiem
/// i klawiaturą (strzałki, Home, End, PageUp, PageDown, z Shift zakres).
class TableGrid extends StatefulWidget {
  const TableGrid({
    required this.sheet,
    required this.format,
    required this.controller,
    required this.focusNode,
    required this.semanticLabel,
    required this.semanticValue,
    this.matches = const {},
    this.currentMatch,
    this.onCopy,
    super.key,
  });

  final TableSheet sheet;
  final CellFormatter format;
  final TableGridController controller;
  final FocusNode focusNode;

  /// Opis siatki i bieżącej komórki dla czytnika ekranu.
  final String semanticLabel;
  final String semanticValue;

  /// Trafienia szukania: klucze [linkKey].
  final Set<int> matches;
  final ({int row, int column})? currentMatch;

  /// Ctrl+C.
  final VoidCallback? onCopy;

  @override
  State<TableGrid> createState() => _TableGridState();
}

class _TableGridState extends State<TableGrid> {
  final _vertical = ScrollController();
  final _horizontal = ScrollController();

  /// Szerokości kolumn w znakach „0” (niezależne od skali tekstu).
  Float64List _widthChars = Float64List(0);
  Float64List _lefts = Float64List(1);
  double _charWidth = 8;

  /// Margines komórki z każdej strony: większy na dotyku, doliczany do szerokości treści.
  double _cellPadding = 4;
  double _rowHeight = 24;
  double _viewportHeight = 0;

  int? _resizing;
  double _resizeStart = 0;
  double _resizeWidth = 0;
  bool _hoverBoundary = false;

  static const _minChars = 2.0;
  static const _maxChars = 60.0;
  static const _defaultChars = 10.0;

  @override
  void initState() {
    super.initState();
    _measureColumns();
    widget.controller.addListener(_onSelection);
  }

  @override
  void didUpdateWidget(TableGrid oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.controller, widget.controller)) {
      oldWidget.controller.removeListener(_onSelection);
      widget.controller.addListener(_onSelection);
    }
    if (!identical(oldWidget.sheet, widget.sheet) ||
        !identical(oldWidget.format, widget.format)) {
      _measureColumns();
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onSelection);
    _vertical.dispose();
    _horizontal.dispose();
    super.dispose();
  }

  void _onSelection() {
    setState(() {});
    final target = widget.controller.takeReveal();
    if (target != null) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _reveal(target.row, target.column),
      );
    }
  }

  /// Szerokości kolumn (w znakach) z treści pierwszych 100 wierszy i 100 rozłożonych
  /// równo do końca arkusza: numery i kwoty bywają dłuższe dopiero dalej.
  void _measureColumns() {
    final sheet = widget.sheet;
    final columns = sheet.columnCount;
    final widths = Float64List(columns)..fillRange(0, columns, _defaultChars);
    final rowCount = sheet.rowCount;
    final head = math.min(rowCount, 100);
    final rest = math.min(rowCount - head, 100);
    final sampleRows = [
      for (var r = 0; r < head; r++) r,
      for (var i = 1; i <= rest; i++) head - 1 + (rowCount - head) * i ~/ rest,
    ];
    final sampleColumns = math.min(columns, 200);
    final seen = List<bool>.filled(sampleColumns, false);
    // Treść scalonej komórki zajmuje kilka kolumn: nie poszerza pierwszej.
    final wide = {
      for (final m in sheet.merges)
        if (m.right > m.left) linkKey(m.top, m.left),
    };
    for (final r in sampleRows) {
      for (var c = 0; c < sampleColumns; c++) {
        if (wide.isNotEmpty && wide.contains(linkKey(r, c))) continue;
        final view = sheet.cell(r, c, widget.format);
        if (view == null) continue;
        final text = view.text;
        final newline = text.indexOf('\n');
        final length = (newline < 0 ? text.length : newline).toDouble() + 0.5;
        if (!seen[c]) {
          widths[c] = math.max(4, length);
          seen[c] = true;
        } else if (length > widths[c]) {
          widths[c] = length;
        }
      }
    }
    for (var c = 0; c < columns; c++) {
      widths[c] = widths[c].clamp(4, 40);
    }
    _widthChars = widths;
  }

  void _layoutColumns() {
    final n = _widthChars.length;
    final lefts = Float64List(n + 1);
    for (var c = 0; c < n; c++) {
      lefts[c + 1] = lefts[c] + _widthChars[c] * _charWidth + _cellPadding * 2;
    }
    _lefts = lefts;
  }

  /// Kolumna w miejscu [x] treści (od lewej krawędzi pierwszej kolumny).
  int _columnAt(double x) {
    final lefts = _lefts;
    if (lefts.length < 2) return 0;
    var lo = 0;
    var hi = lefts.length - 2;
    while (lo < hi) {
      final mid = (lo + hi + 1) >> 1;
      if (lefts[mid] <= x) {
        lo = mid;
      } else {
        hi = mid - 1;
      }
    }
    return lo;
  }

  void _reveal(int row, int column) {
    if (!mounted) return;
    if (_vertical.hasClients) {
      final top = row * _rowHeight;
      final p = _vertical.position;
      final view = p.viewportDimension;
      if (top < p.pixels) {
        _vertical.jumpTo(top.clamp(0, p.maxScrollExtent));
      } else if (top + _rowHeight > p.pixels + view) {
        _vertical.jumpTo((top + _rowHeight - view).clamp(0, p.maxScrollExtent));
      }
    }
    if (_horizontal.hasClients && column + 1 < _lefts.length) {
      final left = _lefts[column];
      final right = _lefts[column + 1];
      final p = _horizontal.position;
      final view = p.viewportDimension;
      if (left < p.pixels || right - left > view) {
        _horizontal.jumpTo(left.clamp(0, p.maxScrollExtent));
      } else if (right > p.pixels + view) {
        _horizontal.jumpTo((right - view).clamp(0, p.maxScrollExtent));
      }
    }
  }

  int get _lastRow => math.max(0, widget.sheet.rowCount - 1);
  int get _lastColumn => math.max(0, widget.sheet.columnCount - 1);

  void _move(int row, int column, {required bool extend}) {
    widget.controller.select(
      row.clamp(0, _lastRow),
      column.clamp(0, _lastColumn),
      extend: extend,
    );
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final keys = HardwareKeyboard.instance;
    final shift = keys.isShiftPressed;
    final control = keys.isControlPressed || keys.isMetaPressed;
    final alt = keys.isAltPressed;
    final s = widget.controller.selection;
    final page = math.max(1, (_viewportHeight / _rowHeight).floor() - 1);
    final key = event.logicalKey;
    if (alt &&
        (key == LogicalKeyboardKey.arrowLeft ||
            key == LogicalKeyboardKey.arrowRight)) {
      if (s.column < _widthChars.length) {
        setState(() {
          final delta = key == LogicalKeyboardKey.arrowRight ? 2.0 : -2.0;
          _widthChars[s.column] = (_widthChars[s.column] + delta).clamp(
            _minChars,
            _maxChars,
          );
        });
      }
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowDown) {
      _move(control ? _lastRow : s.row + 1, s.column, extend: shift);
    } else if (key == LogicalKeyboardKey.arrowUp) {
      _move(control ? 0 : s.row - 1, s.column, extend: shift);
    } else if (key == LogicalKeyboardKey.arrowRight) {
      _move(s.row, control ? _lastColumn : s.column + 1, extend: shift);
    } else if (key == LogicalKeyboardKey.arrowLeft) {
      _move(s.row, control ? 0 : s.column - 1, extend: shift);
    } else if (key == LogicalKeyboardKey.home) {
      _move(control ? 0 : s.row, 0, extend: shift);
    } else if (key == LogicalKeyboardKey.end) {
      _move(control ? _lastRow : s.row, _lastColumn, extend: shift);
    } else if (key == LogicalKeyboardKey.pageDown) {
      _move(s.row + page, s.column, extend: shift);
    } else if (key == LogicalKeyboardKey.pageUp) {
      _move(s.row - page, s.column, extend: shift);
    } else if (control && key == LogicalKeyboardKey.keyA) {
      widget.controller.selectRange(
        TableSelection(0, 0, _lastRow, _lastColumn),
      );
    } else if (control && key == LogicalKeyboardKey.keyC) {
      widget.onCopy?.call();
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  (int, int) _cellAt(Offset local) {
    final y = local.dy + (_vertical.hasClients ? _vertical.offset : 0);
    final x = local.dx + (_horizontal.hasClients ? _horizontal.offset : 0);
    return (
      (y / _rowHeight).floor().clamp(0, _lastRow),
      _columnAt(x).clamp(0, _lastColumn),
    );
  }

  void _tapCell(Offset local, {bool extend = false}) {
    widget.focusNode.requestFocus();
    final (row, column) = _cellAt(local);
    final shift = HardwareKeyboard.instance.isShiftPressed;
    widget.controller.select(
      row,
      column,
      extend: extend || shift,
      reveal: false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final scaler = MediaQuery.textScalerOf(context);
    final style = t.p2.copyWith(color: c.fontDefault);
    final headerStyle = t.c1.copyWith(color: c.fontSecondaryInfo);
    final painter = TextPainter(
      text: TextSpan(text: '0000000000', style: style),
      textDirection: _gridDirection,
      textScaler: scaler,
      maxLines: 1,
    )..layout();
    _charWidth = painter.width / 10;
    final lineHeight = painter.height;
    painter.dispose();
    final padding = m.spacing(m.isTouch ? 8 : 4);
    _cellPadding = padding;
    _rowHeight = (lineHeight + padding * 2).ceilToDouble();
    _layoutColumns();
    final digits = math.max(2, widget.sheet.rowCount.toString().length);
    final headerPainter = TextPainter(
      text: TextSpan(text: '0' * digits, style: headerStyle),
      textDirection: _gridDirection,
      textScaler: scaler,
      maxLines: 1,
    )..layout();
    final rowHeaderWidth = (headerPainter.width + m.spacing(12)).ceilToDouble();
    final headerHeight = (headerPainter.height + padding * 2).ceilToDouble();
    headerPainter.dispose();
    final selection = widget.controller.selection;
    final colors = _GridColors(
      surface: c.surfaceLight,
      header: c.surfaceTint,
      line: c.strokeLight,
      headerLine: c.strokeMedium,
      text: c.fontDefault,
      headerText: c.fontSecondaryInfo,
      danger: c.fontDanger,
      selection: c.primary.background.withValues(alpha: 0.16),
      selectionBorder: c.strokeHighlight,
      headerSelected: c.surfaceSelected,
      match: c.statusBackgroundWarning,
      matchText: c.fontPureBlack,
      current: c.primary.background,
      currentText: c.primary.font,
    );
    final data = _GridData(
      sheet: widget.sheet,
      format: widget.format,
      lefts: _lefts,
      rowHeight: _rowHeight,
      padding: padding,
      style: style,
      scaler: scaler,
      colors: colors,
      selection: selection,
      matches: widget.matches,
      currentMatch: widget.currentMatch,
      borderWidth: m.borderMedium,
    );
    final grid = ScrollConfiguration(
      behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
      child: TwoDimensionalScrollable(
        horizontalDetails: ScrollableDetails.horizontal(
          controller: _horizontal,
        ),
        verticalDetails: ScrollableDetails.vertical(controller: _vertical),
        diagonalDragBehavior: DiagonalDragBehavior.free,
        excludeFromSemantics: true,
        viewportBuilder: (context, vertical, horizontal) => _GridViewport(
          vertical: vertical,
          horizontal: horizontal,
          data: data,
          onViewport: (size) => _viewportHeight = size.height,
        ),
      ),
    );
    final gestures = RawGestureDetector(
      behavior: HitTestBehavior.opaque,
      gestures: {
        TapGestureRecognizer:
            GestureRecognizerFactoryWithHandlers<TapGestureRecognizer>(
              TapGestureRecognizer.new,
              (r) => r.onTapUp = (d) => _tapCell(d.localPosition),
            ),
        LongPressGestureRecognizer:
            GestureRecognizerFactoryWithHandlers<LongPressGestureRecognizer>(
              () => LongPressGestureRecognizer(
                supportedDevices: const {
                  PointerDeviceKind.touch,
                  PointerDeviceKind.stylus,
                },
              ),
              (r) =>
                  r.onLongPressStart = (d) =>
                      _tapCell(d.localPosition, extend: true),
            ),
        PanGestureRecognizer:
            GestureRecognizerFactoryWithHandlers<PanGestureRecognizer>(
              () => PanGestureRecognizer(
                supportedDevices: const {PointerDeviceKind.mouse},
              ),
              (r) {
                // Kotwica tam, gdzie wciśnięto przycisk, nie tam, gdzie ruszył.
                r.dragStartBehavior = DragStartBehavior.down;
                r.onStart = (d) => _tapCell(d.localPosition);
                r.onUpdate = (d) {
                  final (row, column) = _cellAt(d.localPosition);
                  widget.controller.select(
                    row,
                    column,
                    extend: true,
                    reveal: false,
                  );
                };
              },
            ),
      },
      child: grid,
    );
    final scrollbars = Scrollbar(
      controller: _vertical,
      notificationPredicate: (n) => n.metrics.axis == Axis.vertical,
      child: Scrollbar(
        controller: _horizontal,
        notificationPredicate: (n) => n.metrics.axis == Axis.horizontal,
        child: gestures,
      ),
    );
    final range = selection.range;
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: headerHeight,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                width: rowHeaderWidth,
                child: GestureDetector(
                  onTap: () {
                    widget.focusNode.requestFocus();
                    widget.controller.selectRange(
                      TableSelection(0, 0, _lastRow, _lastColumn),
                    );
                  },
                  child: CustomPaint(
                    painter: _CornerPainter(colors, m.borderDefault),
                  ),
                ),
              ),
              Expanded(
                child: _columnHeader(headerStyle, scaler, colors, range, m),
              ),
            ],
          ),
        ),
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                width: rowHeaderWidth,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapUp: (d) {
                    widget.focusNode.requestFocus();
                    final row =
                        ((d.localPosition.dy +
                                    (_vertical.hasClients
                                        ? _vertical.offset
                                        : 0)) /
                                _rowHeight)
                            .floor()
                            .clamp(0, _lastRow);
                    widget.controller.selectRange(
                      TableSelection(row, 0, row, _lastColumn),
                    );
                  },
                  child: CustomPaint(
                    painter: _RowHeaderPainter(
                      scroll: _vertical,
                      rowHeight: _rowHeight,
                      rowCount: widget.sheet.rowCount,
                      style: headerStyle,
                      scaler: scaler,
                      colors: colors,
                      selected: range,
                      line: m.borderDefault,
                    ),
                  ),
                ),
              ),
              Expanded(child: scrollbars),
            ],
          ),
        ),
      ],
    );
    return Directionality(
      textDirection: _gridDirection,
      child: Focus(
        focusNode: widget.focusNode,
        onKeyEvent: _onKey,
        onFocusChange: (_) => setState(() {}),
        child: Semantics(
          container: true,
          focusable: true,
          focused: widget.focusNode.hasFocus,
          label: widget.semanticLabel,
          value: widget.semanticValue,
          child: ExcludeSemantics(child: body),
        ),
      ),
    );
  }

  Widget _columnHeader(
    TextStyle style,
    TextScaler scaler,
    _GridColors colors,
    CellRange range,
    RcMetrics m,
  ) {
    final grab = m.spacing(m.isTouch ? 12 : 5);
    int? boundaryAt(double x) {
      final content = x + (_horizontal.hasClients ? _horizontal.offset : 0);
      final column = _columnAt(content);
      if (column + 1 < _lefts.length &&
          (_lefts[column + 1] - content).abs() <= grab) {
        return column;
      }
      if (column > 0 && (content - _lefts[column]).abs() <= grab) {
        return column - 1;
      }
      return null;
    }

    return MouseRegion(
      cursor: _hoverBoundary || _resizing != null
          ? SystemMouseCursors.resizeColumn
          : SystemMouseCursors.basic,
      onHover: (e) {
        final near = boundaryAt(e.localPosition.dx) != null;
        if (near != _hoverBoundary) setState(() => _hoverBoundary = near);
      },
      onExit: (_) {
        if (_hoverBoundary) setState(() => _hoverBoundary = false);
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        // Granica tam, gdzie wciśnięto, nie tam, gdzie przeciąganie ruszyło.
        dragStartBehavior: DragStartBehavior.down,
        onHorizontalDragStart: (d) {
          final column = boundaryAt(d.localPosition.dx);
          if (column == null) return;
          _resizing = column;
          _resizeStart = d.localPosition.dx;
          _resizeWidth = _widthChars[column];
        },
        onHorizontalDragUpdate: (d) {
          final column = _resizing;
          if (column == null) return;
          final delta = (d.localPosition.dx - _resizeStart) / _charWidth;
          setState(() {
            _widthChars[column] = (_resizeWidth + delta).clamp(
              _minChars,
              _maxChars * 4,
            );
          });
        },
        onHorizontalDragEnd: (_) => setState(() => _resizing = null),
        onTapUp: (d) {
          if (boundaryAt(d.localPosition.dx) != null) return;
          widget.focusNode.requestFocus();
          final column = _columnAt(
            d.localPosition.dx +
                (_horizontal.hasClients ? _horizontal.offset : 0),
          ).clamp(0, _lastColumn);
          widget.controller.selectRange(
            TableSelection(0, column, _lastRow, column),
          );
        },
        child: CustomPaint(
          painter: _ColumnHeaderPainter(
            scroll: _horizontal,
            lefts: _lefts,
            style: style,
            scaler: scaler,
            colors: colors,
            selected: range,
            line: m.borderDefault,
          ),
        ),
      ),
    );
  }
}

@immutable
final class _GridColors {
  const _GridColors({
    required this.surface,
    required this.header,
    required this.line,
    required this.headerLine,
    required this.text,
    required this.headerText,
    required this.danger,
    required this.selection,
    required this.selectionBorder,
    required this.headerSelected,
    required this.match,
    required this.matchText,
    required this.current,
    required this.currentText,
  });

  final Color surface;
  final Color header;
  final Color line;
  final Color headerLine;
  final Color text;
  final Color headerText;
  final Color danger;
  final Color selection;
  final Color selectionBorder;
  final Color headerSelected;
  final Color match;
  final Color matchText;
  final Color current;
  final Color currentText;

  List<Color> get _all => [
    surface,
    header,
    line,
    headerLine,
    text,
    headerText,
    danger,
    selection,
    selectionBorder,
    headerSelected,
    match,
    matchText,
    current,
    currentText,
  ];

  @override
  bool operator ==(Object other) =>
      other is _GridColors && listEquals(other._all, _all);

  @override
  int get hashCode => Object.hashAll(_all);
}

/// Wszystko, czego potrzebuje rysowanie widocznych komórek.
@immutable
final class _GridData {
  const _GridData({
    required this.sheet,
    required this.format,
    required this.lefts,
    required this.rowHeight,
    required this.padding,
    required this.style,
    required this.scaler,
    required this.colors,
    required this.selection,
    required this.matches,
    required this.currentMatch,
    required this.borderWidth,
  });

  final TableSheet sheet;
  final CellFormatter format;
  final Float64List lefts;
  final double rowHeight;
  final double padding;
  final TextStyle style;
  final TextScaler scaler;
  final _GridColors colors;
  final TableSelection selection;
  final Set<int> matches;
  final ({int row, int column})? currentMatch;
  final double borderWidth;

  double get width => lefts.last;
  double get height => sheet.rowCount * rowHeight;

  /// Czy zmieniła się treść albo wygląd komórek (wtedy pamięć tekstów jest czyszczona).
  bool contentDiffers(_GridData other) =>
      !identical(sheet, other.sheet) ||
      !identical(format, other.format) ||
      style != other.style ||
      scaler != other.scaler ||
      colors != other.colors;
}

class _GridViewport extends LeafRenderObjectWidget {
  const _GridViewport({
    required this.vertical,
    required this.horizontal,
    required this.data,
    required this.onViewport,
  });

  final ViewportOffset vertical;
  final ViewportOffset horizontal;
  final _GridData data;
  final void Function(Size size) onViewport;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderGrid(vertical, horizontal, data, onViewport);

  @override
  void updateRenderObject(BuildContext context, _RenderGrid renderObject) {
    renderObject
      ..vertical = vertical
      ..horizontal = horizontal
      ..data = data
      ..onViewport = onViewport;
  }
}

class _RenderGrid extends RenderBox {
  _RenderGrid(this._vertical, this._horizontal, this._data, this.onViewport);

  void Function(Size size) onViewport;

  ViewportOffset _vertical;
  set vertical(ViewportOffset value) {
    if (identical(value, _vertical)) return;
    if (attached) _vertical.removeListener(markNeedsPaint);
    _vertical = value;
    if (attached) _vertical.addListener(markNeedsPaint);
    markNeedsLayout();
  }

  ViewportOffset _horizontal;
  set horizontal(ViewportOffset value) {
    if (identical(value, _horizontal)) return;
    if (attached) _horizontal.removeListener(markNeedsPaint);
    _horizontal = value;
    if (attached) _horizontal.addListener(markNeedsPaint);
    markNeedsLayout();
  }

  _GridData _data;
  set data(_GridData value) {
    if (identical(value, _data)) return;
    if (value.contentDiffers(_data)) _clearCache();
    final relayout = value.width != _data.width || value.height != _data.height;
    _data = value;
    if (relayout) {
      markNeedsLayout();
    } else {
      markNeedsPaint();
    }
  }

  /// Ułożone teksty widocznych komórek (klucz [linkKey]) i numer rysowania, w którym były
  /// ostatnio potrzebne.
  final _cache = <int, (TextPainter, int)>{};
  int _frame = 0;

  void _clearCache() {
    for (final entry in _cache.values) {
      entry.$1.dispose();
    }
    _cache.clear();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _vertical.addListener(markNeedsPaint);
    _horizontal.addListener(markNeedsPaint);
  }

  @override
  void detach() {
    _vertical.removeListener(markNeedsPaint);
    _horizontal.removeListener(markNeedsPaint);
    super.detach();
  }

  @override
  void dispose() {
    _clearCache();
    super.dispose();
  }

  @override
  bool get sizedByParent => true;

  @override
  Size computeDryLayout(BoxConstraints constraints) => constraints.biggest;

  @override
  bool hitTestSelf(Offset position) => true;

  @override
  void performLayout() {
    onViewport(size);
    _vertical
      ..applyViewportDimension(size.height)
      ..applyContentDimensions(0, math.max(0, _data.height - size.height));
    _horizontal
      ..applyViewportDimension(size.width)
      ..applyContentDimensions(0, math.max(0, _data.width - size.width));
  }

  int _columnAt(double x) {
    final lefts = _data.lefts;
    var lo = 0;
    var hi = lefts.length - 2;
    if (hi < 0) return 0;
    while (lo < hi) {
      final mid = (lo + hi + 1) >> 1;
      if (lefts[mid] <= x) {
        lo = mid;
      } else {
        hi = mid - 1;
      }
    }
    return lo;
  }

  TextPainter? _textOf(int row, int column, CellView view, Color color) {
    final key = linkKey(row, column);
    final cached = _cache[key];
    if (cached != null) {
      _cache[key] = (cached.$1, _frame);
      return cached.$1;
    }
    var text = view.text;
    if (text.length > _maxPaintedChars) {
      text = text.substring(0, _maxPaintedChars);
    }
    text = text.replaceAll(RegExp('[\r\n\t]+'), ' ');
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: _data.style.copyWith(color: color),
      ),
      textDirection: _gridDirection,
      textScaler: _data.scaler,
      maxLines: 1,
      ellipsis: '…',
    );
    _cache[key] = (painter, _frame);
    return painter;
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final data = _data;
    final sheet = data.sheet;
    final canvas = context.canvas;
    _frame++;
    final top = _vertical.pixels;
    final left = _horizontal.pixels;
    final origin = offset - Offset(left, top);
    canvas
      ..save()
      ..clipRect(offset & size)
      ..drawRect(offset & size, Paint()..color = data.colors.surface);
    if (sheet.rowCount == 0 || sheet.columnCount == 0) {
      canvas.restore();
      return;
    }
    final rh = data.rowHeight;
    final firstRow = (top / rh).floor().clamp(0, sheet.rowCount - 1);
    final lastRow = ((top + size.height) / rh).floor().clamp(
      0,
      sheet.rowCount - 1,
    );
    final firstColumn = _columnAt(left).clamp(0, sheet.columnCount - 1);
    final lastColumn = _columnAt(left + size.width)
        .clamp(0, sheet.columnCount - 1);
    final lefts = data.lefts;
    Rect cellRect(int r0, int c0, int r1, int c1) => Rect.fromLTRB(
      origin.dx + lefts[c0],
      origin.dy + r0 * rh,
      origin.dx + lefts[c1 + 1],
      origin.dy + (r1 + 1) * rh,
    );

    // Scalenia widoczne w oknie i zakryte przez nie komórki.
    final merges = <CellRange>[];
    final covered = <int>{};
    for (final m in sheet.merges) {
      if (m.bottom < firstRow ||
          m.top > lastRow ||
          m.right < firstColumn ||
          m.left > lastColumn) {
        continue;
      }
      merges.add(m);
      for (
        var r = math.max(m.top, firstRow);
        r <= math.min(m.bottom, lastRow);
        r++
      ) {
        for (
          var c = math.max(m.left, firstColumn);
          c <= math.min(m.right, lastColumn);
          c++
        ) {
          covered.add(linkKey(r, c));
        }
      }
    }

    final range = data.selection.range;
    final selectionPaint = Paint()..color = data.colors.selection;
    final matchPaint = Paint()..color = data.colors.match;
    final currentPaint = Paint()..color = data.colors.current;
    final current = data.currentMatch;

    // Tła zaznaczenia i trafień.
    final visibleSelection = Rect.fromLTRB(
      origin.dx + lefts[math.max(range.left, 0).clamp(0, lefts.length - 1)],
      origin.dy + range.top * rh,
      origin.dx + lefts[math.min(range.right + 1, lefts.length - 1)],
      origin.dy + (range.bottom + 1) * rh,
    );
    canvas.drawRect(visibleSelection, selectionPaint);
    if (data.matches.isNotEmpty) {
      for (var r = firstRow; r <= lastRow; r++) {
        for (var c = firstColumn; c <= lastColumn; c++) {
          final key = linkKey(r, c);
          if (!data.matches.contains(key)) continue;
          final isCurrent =
              current != null && current.row == r && current.column == c;
          canvas.drawRect(
            cellRect(r, c, r, c),
            isCurrent ? currentPaint : matchPaint,
          );
        }
      }
    }

    // Linie siatki.
    final line = Paint()
      ..color = data.colors.line
      ..strokeWidth = 1;
    // Tylko w obszarze arkusza: pod ostatnim wierszem i za ostatnią kolumną jest tło.
    final right = math.min(offset.dx + size.width, origin.dx + lefts.last);
    final bottom = math.min(
      offset.dy + size.height,
      origin.dy + sheet.rowCount * rh,
    );
    for (var r = firstRow; r <= lastRow + 1; r++) {
      final y = origin.dy + r * rh - 0.5;
      canvas.drawLine(Offset(offset.dx, y), Offset(right, y), line);
    }
    for (var c = firstColumn; c <= lastColumn + 1 && c < lefts.length; c++) {
      final x = origin.dx + lefts[c] - 0.5;
      canvas.drawLine(Offset(x, offset.dy), Offset(x, bottom), line);
    }

    void paintText(int row, int column, Rect rect) {
      final view = sheet.cell(row, column, data.format);
      if (view == null || view.text.isEmpty) return;
      final key = linkKey(row, column);
      final isCurrent =
          current != null && current.row == row && current.column == column;
      final color = isCurrent
          ? data.colors.currentText
          : data.matches.contains(key)
          ? data.colors.matchText
          : (view.align == CellAlign.center &&
                sheet is GridSheet &&
                view.text.startsWith('#'))
          ? data.colors.danger
          : data.colors.text;
      final painter = _textOf(row, column, view, color);
      if (painter == null) return;
      final inner = rect.deflate(data.padding);
      // Tekst szerszy niż komórka kończy się wielokropkiem: ucięta liczba wyglądałaby jak
      // inna liczba. Przy tej samej szerokości układ się nie powtarza.
      painter.layout(maxWidth: math.max(0, inner.width));
      final dx = switch (view.align) {
        CellAlign.start => inner.left,
        CellAlign.end => inner.right - painter.width,
        CellAlign.center => inner.left + (inner.width - painter.width) / 2,
      };
      final dy = rect.top + (rect.height - painter.height) / 2;
      canvas
        ..save()
        ..clipRect(
          Rect.fromLTRB(rect.left + 1, rect.top, rect.right - 1, rect.bottom),
        );
      painter.paint(canvas, Offset(dx, dy));
      canvas.restore();
    }

    for (var r = firstRow; r <= lastRow; r++) {
      for (var c = firstColumn; c <= lastColumn; c++) {
        if (covered.isNotEmpty && covered.contains(linkKey(r, c))) continue;
        paintText(r, c, cellRect(r, c, r, c));
      }
    }

    // Scalone komórki: jedno pole z treścią lewej górnej komórki.
    final border = Paint()
      ..color = data.colors.line
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (final m in merges) {
      final rect = cellRect(m.top, m.left, m.bottom, m.right);
      final selected = range.contains(m.top, m.left);
      canvas.drawRect(rect, Paint()..color = data.colors.surface);
      if (selected) canvas.drawRect(rect, selectionPaint);
      canvas.drawRect(rect.deflate(0.5).translate(-0.5, -0.5), border);
      paintText(m.top, m.left, rect);
    }

    // Ramka zaznaczenia i bieżącej komórki.
    final frame = Paint()
      ..color = data.colors.selectionBorder
      ..style = PaintingStyle.stroke
      ..strokeWidth = data.borderWidth;
    final focusRect = _mergedRect(
      data.selection.row,
      data.selection.column,
      cellRect,
    );
    if (!range.isSingle) {
      canvas.drawRect(
        visibleSelection.deflate(data.borderWidth / 2),
        frame..strokeWidth = 1,
      );
      frame.strokeWidth = data.borderWidth;
    }
    canvas
      ..drawRect(focusRect.deflate(data.borderWidth / 2), frame)
      ..restore();

    // Teksty spoza okna nie są już potrzebne.
    if (_cache.length > 2000) {
      final stale = [
        for (final e in _cache.entries)
          if (e.value.$2 != _frame) e.key,
      ];
      for (final key in stale) {
        _cache.remove(key)!.$1.dispose();
      }
    }
  }

  Rect _mergedRect(
    int row,
    int column,
    Rect Function(int, int, int, int) cellRect,
  ) {
    for (final m in _data.sheet.merges) {
      if (m.contains(row, column)) {
        return cellRect(m.top, m.left, m.bottom, m.right);
      }
    }
    return cellRect(row, column, row, column);
  }
}

class _CornerPainter extends CustomPainter {
  _CornerPainter(this.colors, this.line);

  final _GridColors colors;
  final double line;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..drawRect(Offset.zero & size, Paint()..color = colors.header)
      ..drawLine(
        Offset(size.width - 0.5, 0),
        Offset(size.width - 0.5, size.height),
        Paint()..color = colors.headerLine,
      )
      ..drawLine(
        Offset(0, size.height - 0.5),
        Offset(size.width, size.height - 0.5),
        Paint()..color = colors.headerLine,
      );
  }

  @override
  bool shouldRepaint(_CornerPainter old) => old.colors != colors;
}

class _ColumnHeaderPainter extends CustomPainter {
  _ColumnHeaderPainter({
    required this.scroll,
    required this.lefts,
    required this.style,
    required this.scaler,
    required this.colors,
    required this.selected,
    required this.line,
  }) : super(repaint: scroll);

  final ScrollController scroll;
  final Float64List lefts;
  final TextStyle style;
  final TextScaler scaler;
  final _GridColors colors;
  final CellRange selected;
  final double line;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..clipRect(Offset.zero & size)
      ..drawRect(Offset.zero & size, Paint()..color = colors.header);
    final left = scroll.hasClients ? scroll.offset : 0.0;
    final linePaint = Paint()..color = colors.headerLine;
    final selectedPaint = Paint()..color = colors.headerSelected;
    for (var c = 0; c + 1 < lefts.length; c++) {
      final x0 = lefts[c] - left;
      final x1 = lefts[c + 1] - left;
      if (x1 < 0) continue;
      if (x0 > size.width) break;
      if (c >= selected.left && c <= selected.right) {
        canvas.drawRect(Rect.fromLTRB(x0, 0, x1, size.height), selectedPaint);
      }
      final painter = TextPainter(
        text: TextSpan(
          text: columnName(c),
          style: style.copyWith(color: colors.headerText),
        ),
        textDirection: _gridDirection,
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      painter.paint(
        canvas,
        Offset(
          x0 + (x1 - x0 - painter.width) / 2,
          (size.height - painter.height) / 2,
        ),
      );
      painter.dispose();
      canvas.drawLine(
        Offset(x1 - 0.5, 0),
        Offset(x1 - 0.5, size.height),
        linePaint,
      );
    }
    canvas
      ..drawLine(
        Offset(0, size.height - 0.5),
        Offset(size.width, size.height - 0.5),
        linePaint..strokeWidth = line,
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_ColumnHeaderPainter old) =>
      !identical(old.lefts, lefts) ||
      old.selected != selected ||
      old.colors != colors ||
      old.style != style ||
      old.scaler != scaler;
}

class _RowHeaderPainter extends CustomPainter {
  _RowHeaderPainter({
    required this.scroll,
    required this.rowHeight,
    required this.rowCount,
    required this.style,
    required this.scaler,
    required this.colors,
    required this.selected,
    required this.line,
  }) : super(repaint: scroll);

  final ScrollController scroll;
  final double rowHeight;
  final int rowCount;
  final TextStyle style;
  final TextScaler scaler;
  final _GridColors colors;
  final CellRange selected;
  final double line;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..clipRect(Offset.zero & size)
      ..drawRect(Offset.zero & size, Paint()..color = colors.header);
    final top = scroll.hasClients ? scroll.offset : 0.0;
    final linePaint = Paint()..color = colors.headerLine;
    final selectedPaint = Paint()..color = colors.headerSelected;
    if (rowCount > 0) {
      final first = (top / rowHeight).floor().clamp(0, rowCount - 1);
      final last = ((top + size.height) / rowHeight).floor().clamp(
        0,
        rowCount - 1,
      );
      for (var r = first; r <= last; r++) {
        final y0 = r * rowHeight - top;
        final y1 = y0 + rowHeight;
        if (r >= selected.top && r <= selected.bottom) {
          canvas.drawRect(Rect.fromLTRB(0, y0, size.width, y1), selectedPaint);
        }
        final painter = TextPainter(
          text: TextSpan(
            text: '${r + 1}',
            style: style.copyWith(color: colors.headerText),
          ),
          textDirection: _gridDirection,
          textScaler: scaler,
          maxLines: 1,
        )..layout();
        painter.paint(
          canvas,
          Offset(
            size.width - painter.width - 6,
            y0 + (rowHeight - painter.height) / 2,
          ),
        );
        painter.dispose();
        canvas.drawLine(
          Offset(0, y1 - 0.5),
          Offset(size.width, y1 - 0.5),
          linePaint,
        );
      }
    }
    canvas
      ..drawLine(
        Offset(size.width - 0.5, 0),
        Offset(size.width - 0.5, size.height),
        linePaint..strokeWidth = line,
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_RowHeaderPainter old) =>
      old.rowHeight != rowHeight ||
      old.rowCount != rowCount ||
      old.selected != selected ||
      old.colors != colors ||
      old.style != style ||
      old.scaler != scaler;
}
