import 'dart:async';

import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/preview/preview_formats.dart';
import 'package:flutchat/src/preview/table/cell_format.dart';
import 'package:flutchat/src/preview/table/csv_table.dart';
import 'package:flutchat/src/preview/table/table_data.dart';
import 'package:flutchat/src/preview/table/table_grid.dart';
import 'package:flutchat/src/preview/table/table_work.dart';
import 'package:flutchat/src/preview/text/text_charset.dart';
import 'package:flutchat/src/preview/text/text_preview.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/md.dart' show isClickableUrl;
import 'package:rc_ui/rc_ui.dart';

// Ikony w jednym miejscu: później może je zastąpić font ikon Rocket.Chat.
abstract final class _Icons {
  static const search = RcIcons.magnifier;
  static const encoding = RcIcons.language;
  static const separator = RcIcons.listAlt;
  static const copy = RcIcons.copy;
  static const link = RcIcons.link;
  static const previous = RcIcons.chevronUp;
  static const next = RcIcons.chevronDown;
  static const close = RcIcons.cross;
}

/// Największy plik arkusza (spakowany; po rozpakowaniu limit ma `maxUnzippedBytes`).
const maxTablePreviewBytes = kIsWeb ? 16 << 20 : 64 << 20;

/// Najwięcej znaków treści komórki w pasku pod siatką i w opisie dla czytnika ekranu.
/// Pasek układa cały tekst w wątku interfejsu: pole csv z niezamkniętym cudzysłowem
/// (reszta pliku, miliony znaków) zatrzymywało aplikację po zaznaczeniu.
const maxTableBarChars = 10000;

/// Treść komórki do paska: długa ucięta z wielokropkiem.
String tableBarText(String text) {
  if (text.length <= maxTableBarChars) return text;
  var end = maxTableBarChars;
  if ((text.codeUnitAt(end - 1) & 0xFC00) == 0xD800) end--;
  return '${text.substring(0, end)}…';
}

/// Rodzaj tabeli po rozszerzeniu albo (bez rozszerzenia) typie z serwera.
TableFileKind? tableFileKind(String extension, String? mimeType) {
  switch (extension) {
    case 'csv':
      return TableFileKind.csv;
    case 'tsv' || 'tab':
      return TableFileKind.tsv;
    case 'xlsx' || 'xlsm':
      return TableFileKind.xlsx;
    case 'ods':
      return TableFileKind.ods;
    case 'xls':
      return TableFileKind.xls;
  }
  if (extension.isNotEmpty) return null;
  return switch (mimeType) {
    'text/csv' => TableFileKind.csv,
    'text/tab-separated-values' => TableFileKind.tsv,
    'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet' =>
      TableFileKind.xlsx,
    'application/vnd.oasis.opendocument.spreadsheet' => TableFileKind.ods,
    'application/vnd.ms-excel' => TableFileKind.xls,
    _ => null,
  };
}

/// Tabele (MED-15): csv i tsv (z przełącznikiem na źródło), xlsx i ods; stary xls
/// i pliki z hasłem dostają komunikat z drogą obejścia.
final class TablePreviewFormat extends PreviewFormat {
  const TablePreviewFormat();

  @override
  bool matches(String extension, String? mimeType) =>
      tableFileKind(extension, mimeType) != null;

  @override
  int get maxBytes => maxTablePreviewBytes;

  @override
  Widget build(BuildContext context, PreviewContent content) =>
      TablePreview(content: content);
}

/// Nazwa separatora dla użytkownika.
String separatorName(AppLocalizations l10n, CsvSeparator separator) =>
    switch (separator) {
      CsvSeparator.comma => l10n.tableSeparatorComma,
      CsvSeparator.semicolon => l10n.tableSeparatorSemicolon,
      CsvSeparator.tab => l10n.tableSeparatorTab,
      CsvSeparator.pipe => l10n.tableSeparatorPipe,
    };

/// Podgląd tabeli: pasek narzędzi, pasek treści zaznaczonej komórki, siatka i zakładki
/// arkuszy. Odczyt, szukanie i kopiowanie idą w tle.
class TablePreview extends StatefulWidget {
  const TablePreview({required this.content, super.key});

  final PreviewContent content;

  @override
  State<TablePreview> createState() => _TablePreviewState();
}

class _TablePreviewState extends State<TablePreview> {
  late final TableFileKind _kind =
      tableFileKind(
        fileExtension(widget.content.fileName),
        widget.content.mimeType,
      ) ??
      TableFileKind.csv;

  bool get _isText => _kind == TableFileKind.csv || _kind == TableFileKind.tsv;

  TableOpened? _opened;
  int _generation = 0;
  TextCharset? _charset;
  CsvSeparator? _separator;
  bool _source = false;
  int _sheet = 0;
  CellFormatter? _format;
  String? _formatLocale;
  final _grid = TableGridController();
  final _gridFocus = FocusNode(debugLabel: 'TablePreview');

  bool _searching = false;
  final _query = TextEditingController();
  final _queryFocus = FocusNode(debugLabel: 'TablePreview.search');
  Timer? _searchDelay;
  TableMatches? _matches;
  Set<int> _matchKeys = const {};
  int _current = 0;
  int _searchGeneration = 0;

  /// Komunikat po kopiowaniu (region na żywo).
  String? _status;

  @override
  void initState() {
    super.initState();
    _grid.addListener(_onSelection);
    unawaited(_open());
  }

  @override
  void dispose() {
    _searchDelay?.cancel();
    _grid
      ..removeListener(_onSelection)
      ..dispose();
    _gridFocus.dispose();
    _query.dispose();
    _queryFocus.dispose();
    super.dispose();
  }

  /// Nowe zaznaczenie: pasek treści i opis dla czytnika; komunikat kopiowania znika.
  void _onSelection() => setState(() => _status = null);

  Future<void> _open() async {
    final generation = ++_generation;
    final opened = await TableWork.open(
      widget.content.bytes,
      _kind,
      name: widget.content.fileName,
      charset: _charset,
      separator: _separator,
    );
    if (!mounted || generation != _generation) return;
    final book = opened.book;
    setState(() {
      _opened = opened;
      _sheet = book == null ? 0 : book.active.clamp(0, book.sheets.length - 1);
      _matches = null;
      _matchKeys = const {};
    });
    _grid.select(0, 0);
    if (_query.text.isNotEmpty) _search(now: true);
    _focusGrid();
  }

  /// Fokus na siatkę (skróty i strzałki działają od razu), chyba że użytkownik pisze.
  void _focusGrid() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final current = FocusManager.instance.primaryFocus;
      if (mounted &&
          (current == null || current.context?.widget is! EditableText)) {
        _gridFocus.requestFocus();
      }
    });
  }

  void _reopen({TextCharset? charset, CsvSeparator? separator}) {
    setState(() {
      if (charset != null) _charset = charset;
      if (separator != null) _separator = separator;
      _opened = null;
    });
    unawaited(_open());
  }

  CellFormatter _formatter(BuildContext context, TableBook book) {
    final l10n = context.l10n;
    final key = '${l10n.localeName}/${book.dates}';
    if (_format == null || _formatLocale != key) {
      _format = CellFormatter(_locale(context), dates: book.dates);
      _formatLocale = key;
    }
    return _format!;
  }

  TableLocale _locale(BuildContext context) {
    final l10n = context.l10n;
    return TableLocale.of(
      l10n.localeName,
      trueText: l10n.localeName.startsWith('pl') ? 'PRAWDA' : 'TRUE',
      falseText: l10n.localeName.startsWith('pl') ? 'FAŁSZ' : 'FALSE',
    );
  }

  TableSheet? get _currentSheet {
    final book = _opened?.book;
    if (book == null || book.sheets.isEmpty) return null;
    return book.sheets[_sheet.clamp(0, book.sheets.length - 1)];
  }

  void _selectSheet(int index) {
    setState(() {
      _sheet = index;
      _matches = null;
      _matchKeys = const {};
    });
    _grid.select(0, 0);
    if (_query.text.isNotEmpty) _search(now: true);
    _focusGrid();
  }

  // Szukanie: te same skróty co w podglądzie tekstu.

  void _openSearch() {
    setState(() => _searching = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _queryFocus.requestFocus();
      _query.selection = TextSelection(
        baseOffset: 0,
        extentOffset: _query.text.length,
      );
    });
  }

  void _closeSearch() {
    _searchDelay?.cancel();
    _searchGeneration++;
    setState(() {
      _searching = false;
      _matches = null;
      _matchKeys = const {};
      _query.clear();
    });
    _gridFocus.requestFocus();
  }

  void _search({bool now = false}) {
    _searchDelay?.cancel();
    final query = _query.text;
    if (query.isEmpty) {
      _searchGeneration++;
      setState(() {
        _matches = null;
        _matchKeys = const {};
      });
      return;
    }
    _searchDelay = Timer(
      now ? Duration.zero : const Duration(milliseconds: 250),
      () async {
        final sheet = _currentSheet;
        final book = _opened?.book;
        if (sheet == null || book == null || !mounted) return;
        final generation = ++_searchGeneration;
        final matches = await TableWork.search(
          sheet,
          _locale(context),
          query,
          dates: book.dates,
        );
        if (!mounted || generation != _searchGeneration) return;
        final keys = <int>{};
        for (var i = 0; i + 1 < matches.cells.length; i += 2) {
          keys.add(linkKey(matches.cells[i], matches.cells[i + 1]));
        }
        setState(() {
          _matches = matches;
          _matchKeys = keys;
          _current = 0;
        });
        if (matches.cells.isNotEmpty) _reveal(0);
      },
    );
  }

  int get _matchCount => (_matches?.cells.length ?? 0) ~/ 2;

  void _step(int delta) {
    final count = _matchCount;
    if (count == 0) return;
    setState(() => _current = (_current + delta) % count);
    _reveal(_current);
  }

  void _reveal(int index) {
    final cells = _matches?.cells;
    if (cells == null || index * 2 + 1 >= cells.length) return;
    _grid.select(cells[index * 2], cells[index * 2 + 1]);
  }

  Future<void> _copy() async {
    final sheet = _currentSheet;
    final book = _opened?.book;
    if (sheet == null || book == null) return;
    final l10n = context.l10n;
    final text = await TableWork.copy(
      sheet,
      _locale(context),
      _grid.selection.range,
      dates: book.dates,
    );
    if (!mounted) return;
    if (text == null) {
      setState(() => _status = l10n.tableCopyTooLarge);
      return;
    }
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) setState(() => _status = l10n.tableCopied);
  }

  Future<void> _chooseCharset(BuildContext button) async {
    final current = _opened?.charset;
    final choice = await showRcMenu<TextCharset>(
      context: button,
      anchorRect: _anchor(button),
      semanticLabel: context.l10n.previewEncoding,
      sections: [
        RcMenuSection(
          items: [
            for (final charset in TextCharset.values)
              RcMenuItem(
                value: charset,
                label: charsetName(charset),
                selected: charset == current,
              ),
          ],
        ),
      ],
    );
    if (choice != null && choice != current && mounted) {
      _reopen(charset: choice);
    }
  }

  Future<void> _chooseSeparator(BuildContext button) async {
    final l10n = context.l10n;
    final current = _opened?.separator;
    final choice = await showRcMenu<CsvSeparator>(
      context: button,
      anchorRect: _anchor(button),
      semanticLabel: l10n.tableSeparator,
      sections: [
        RcMenuSection(
          items: [
            for (final separator in CsvSeparator.values)
              RcMenuItem(
                value: separator,
                label: separatorName(l10n, separator),
                selected: separator == current,
              ),
          ],
        ),
      ],
    );
    if (choice != null && choice != current && mounted) {
      _reopen(separator: choice);
    }
  }

  Rect? _anchor(BuildContext button) {
    final box = button.findRenderObject() as RenderBox?;
    return box == null ? null : box.localToGlobal(Offset.zero) & box.size;
  }

  Widget _viewSwitch(BuildContext context) {
    final l10n = context.l10n;
    final m = RcMetrics.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: m.spacing(4),
      children: [
        RcButton(
          variant: _source
              ? RcButtonVariant.secondary
              : RcButtonVariant.primary,
          size: RcButtonSize.small,
          onPressed: () => setState(() => _source = false),
          child: Text(l10n.tableView),
        ),
        RcButton(
          variant: _source
              ? RcButtonVariant.primary
              : RcButtonVariant.secondary,
          size: RcButtonSize.small,
          onPressed: () => setState(() => _source = true),
          child: Text(l10n.previewSource),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    if (_isText && _source) {
      return TextPreview(
        bytes: widget.content.bytes,
        toolbarLeading: [_viewSwitch(context)],
      );
    }
    final opened = _opened;
    final Widget body;
    if (opened == null) {
      body = Center(child: RcLoadingIndicator(label: l10n.tablePreparing));
    } else if (opened.problem != null || opened.book == null) {
      body = _Notice(
        text: switch (opened.problem) {
          TableProblem.legacyFormat => l10n.tableLegacyFormat,
          TableProblem.encrypted => l10n.tableEncrypted,
          TableProblem.tooLarge => l10n.tableTooLarge,
          _ => _isText ? l10n.previewNotText : l10n.tableCorrupted,
        },
      );
    } else {
      body = _table(context, opened.book!);
    }
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyF, control: true):
            _openSearch,
        const SingleActivator(LogicalKeyboardKey.keyF, meta: true): _openSearch,
        const SingleActivator(LogicalKeyboardKey.f3): () => _step(1),
        const SingleActivator(LogicalKeyboardKey.f3, shift: true): () =>
            _step(-1),
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _toolbar(context),
          if (_searching) _searchBar(context),
          const RcDivider(),
          Expanded(
            child: ColoredBox(color: c.surfaceLight, child: body),
          ),
        ],
      ),
    );
  }

  Widget _toolbar(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final opened = _opened;
    final sheet = _currentSheet;
    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: m.spacing(8),
        vertical: m.spacing(4),
      ),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: m.spacing(4),
        runSpacing: m.spacing(4),
        children: [
          if (_isText) _viewSwitch(context),
          if (_isText)
            Builder(
              builder: (button) => RcButton(
                variant: RcButtonVariant.secondary,
                size: RcButtonSize.small,
                onPressed: opened == null
                    ? null
                    : () => unawaited(_chooseCharset(button)),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: m.spacing(4),
                  children: [
                    Icon(_Icons.encoding, size: m.iconSizeSmall),
                    Text(
                      opened?.charset == null
                          ? l10n.previewEncoding
                          : l10n.previewEncodingValue(
                              charsetName(opened!.charset!),
                            ),
                    ),
                  ],
                ),
              ),
            ),
          if (_isText)
            Builder(
              builder: (button) => RcButton(
                variant: RcButtonVariant.secondary,
                size: RcButtonSize.small,
                onPressed: opened == null
                    ? null
                    : () => unawaited(_chooseSeparator(button)),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: m.spacing(4),
                  children: [
                    Icon(_Icons.separator, size: m.iconSizeSmall),
                    Text(
                      opened?.separator == null
                          ? l10n.tableSeparator
                          : l10n.tableSeparatorValue(
                              separatorName(l10n, opened!.separator!),
                            ),
                    ),
                  ],
                ),
              ),
            ),
          RcIconButton(
            icon: _Icons.search,
            semanticLabel: l10n.previewSearch,
            active: _searching,
            onPressed: sheet == null
                ? null
                : (_searching ? _closeSearch : _openSearch),
          ),
          RcIconButton(
            icon: _Icons.copy,
            semanticLabel: l10n.tableCopy,
            onPressed: sheet == null ? null : () => unawaited(_copy()),
          ),
          if (sheet != null)
            Text(
              l10n.tableSize(sheet.rowCount, sheet.columnCount),
              style: t.c1.copyWith(color: c.fontSecondaryInfo),
            ),
        ],
      ),
    );
  }

  Widget _searchBar(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final count = _matchCount;
    final matches = _matches;
    final String status;
    if (_query.text.isEmpty || matches == null) {
      status = '';
    } else if (count == 0) {
      status = l10n.previewSearchNone;
    } else if (matches.truncated) {
      status = l10n.previewSearchPositionMore(_current + 1, count);
    } else {
      status = l10n.previewSearchPosition(_current + 1, count);
    }
    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: m.spacing(8),
        vertical: m.spacing(4),
      ),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: m.spacing(4),
        runSpacing: m.spacing(4),
        children: [
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: m.spacing(320)),
            child: CallbackShortcuts(
              bindings: {
                const SingleActivator(
                  LogicalKeyboardKey.enter,
                  shift: true,
                ): () =>
                    _step(-1),
                const SingleActivator(LogicalKeyboardKey.escape): _closeSearch,
              },
              child: RcSearchField(
                controller: _query,
                focusNode: _queryFocus,
                label: l10n.previewSearch,
                placeholder: l10n.previewSearch,
                clearLabel: l10n.messageListSearchClear,
                onChanged: (_) => _search(),
                onSubmitted: (_) {
                  _step(1);
                  _queryFocus.requestFocus();
                },
              ),
            ),
          ),
          // Przyciski razem i przed licznikiem: jego długość nie przesuwa ich pod palcem.
          Row(
            mainAxisSize: MainAxisSize.min,
            spacing: m.spacing(4),
            children: [
              RcIconButton(
                icon: _Icons.previous,
                semanticLabel: l10n.previewSearchPrevious,
                onPressed: count == 0 ? null : () => _step(-1),
              ),
              RcIconButton(
                icon: _Icons.next,
                semanticLabel: l10n.previewSearchNext,
                onPressed: count == 0 ? null : () => _step(1),
              ),
              RcIconButton(
                icon: _Icons.close,
                semanticLabel: l10n.previewSearchClose,
                onPressed: _closeSearch,
              ),
            ],
          ),
          Semantics(
            container: true,
            liveRegion: true,
            child: Text(status, style: t.c1.copyWith(color: c.fontDefault)),
          ),
        ],
      ),
    );
  }

  Widget _table(BuildContext context, TableBook book) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final sheet = _currentSheet!;
    final format = _formatter(context, book);
    final selection = _grid.selection;
    final view = sheet.cell(selection.row, selection.column, format);
    final shown = view == null ? null : tableBarText(view.text);
    final address = cellAddress(selection.row, selection.column);
    final range = selection.range;
    final cellText = shown == null
        ? l10n.tableCellEmpty(address)
        : l10n.tableCell(address, shown);
    final announced = range.isSingle
        ? cellText
        : l10n.tableRange(range.toString(), cellText);
    final link = _linkOf(sheet, selection.row, selection.column, view);
    final onLink = widget.content.onLink;
    final current = _matchCount == 0
        ? null
        : (
            row: _matches!.cells[_current * 2],
            column: _matches!.cells[_current * 2 + 1],
          );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Pasek treści: adres i pełna treść zaznaczonej komórki.
        Semantics(
          container: true,
          liveRegion: true,
          label: announced,
          child: ExcludeSemantics(
            child: Container(
              color: c.surfaceTint,
              padding: EdgeInsets.symmetric(
                horizontal: m.spacing(8),
                vertical: m.spacing(4),
              ),
              constraints: BoxConstraints(maxHeight: m.spacing(96)),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: m.spacing(8),
                children: [
                  Text(
                    range.isSingle ? address : range.toString(),
                    style: t.p2b.copyWith(color: c.fontTitlesLabels),
                  ),
                  Expanded(
                    child: SingleChildScrollView(
                      child: SelectableText(
                        shown ?? '',
                        style: t.p2.copyWith(color: c.fontDefault),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (link != null)
          Padding(
            padding: EdgeInsets.symmetric(
              horizontal: m.spacing(8),
              vertical: m.spacing(2),
            ),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: RcButton(
                variant: RcButtonVariant.secondary,
                size: RcButtonSize.small,
                onPressed: onLink == null
                    ? null
                    : () => onLink(link, view?.text),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: m.spacing(4),
                  children: [
                    Icon(_Icons.link, size: m.iconSizeSmall),
                    Flexible(
                      child: Text(
                        l10n.tableOpenLink(link),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        const RcDivider(),
        Expanded(
          child: sheet.rowCount == 0
              ? _Notice(text: l10n.tableEmpty)
              : TableGrid(
                  key: ValueKey(sheet),
                  sheet: sheet,
                  format: format,
                  controller: _grid,
                  focusNode: _gridFocus,
                  semanticLabel: l10n.tableGrid(sheet.name),
                  semanticValue: announced,
                  matches: _matchKeys,
                  currentMatch: current,
                  onCopy: () => unawaited(_copy()),
                ),
        ),
        if (sheet.truncated) _Info(text: l10n.tableTruncated(sheet.rowCount)),
        if (_status case final status?) _Info(text: status),
        if (book.sheets.length > 1) _tabs(context, book),
      ],
    );
  }

  /// Link komórki z pliku albo adres wpisany jako tekst (tylko http, https, mailto).
  String? _linkOf(TableSheet sheet, int row, int column, CellView? view) {
    final text = view?.text;
    final candidate =
        sheet.link(row, column) ??
        (text == null || text.length > maxTableBarChars ? null : text.trim());
    if (candidate == null || candidate.isEmpty || candidate.contains(' ')) {
      return null;
    }
    final scheme = Uri.tryParse(candidate)?.scheme.toLowerCase();
    if (scheme != 'http' && scheme != 'https' && scheme != 'mailto') {
      return null;
    }
    return isClickableUrl(candidate) ? candidate : null;
  }

  Widget _tabs(BuildContext context, TableBook book) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: c.surfaceTint,
        border: Border(top: BorderSide(color: c.strokeLight)),
      ),
      child: Semantics(
        container: true,
        label: l10n.tableSheets,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: EdgeInsets.symmetric(
            horizontal: m.spacing(8),
            vertical: m.spacing(4),
          ),
          child: Row(
            spacing: m.spacing(4),
            children: [
              for (var i = 0; i < book.sheets.length; i++)
                Semantics(
                  selected: i == _sheet,
                  child: RcButton(
                    variant: i == _sheet
                        ? RcButtonVariant.primary
                        : RcButtonVariant.secondary,
                    size: RcButtonSize.small,
                    onPressed: i == _sheet ? () {} : () => _selectSheet(i),
                    child: Text(
                      book.sheets[i].hidden
                          ? l10n.tableSheetHidden(book.sheets[i].name)
                          : book.sheets[i].name,
                      style: book.sheets[i].hidden
                          ? const TextStyle(fontStyle: FontStyle.italic)
                          : null,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Informacja pod siatką (region na żywo).
class _Info extends StatelessWidget {
  const _Info({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: m.spacing(16),
        vertical: m.spacing(4),
      ),
      child: Semantics(
        container: true,
        liveRegion: true,
        child: Text(text, style: t.c1.copyWith(color: c.fontSecondaryInfo)),
      ),
    );
  }
}

/// Komunikat zamiast treści.
class _Notice extends StatelessWidget {
  const _Notice({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.all(m.spacing(24)),
        child: Semantics(
          container: true,
          liveRegion: true,
          child: Text(
            text,
            textAlign: TextAlign.center,
            style: t.p2.copyWith(color: c.fontDefault),
          ),
        ),
      ),
    );
  }
}
