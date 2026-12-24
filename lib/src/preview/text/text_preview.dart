import 'dart:async';
import 'dart:math' as math;

import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/preview/preview_formats.dart';
import 'package:flutchat/src/preview/text/text_charset.dart';
import 'package:flutchat/src/preview/text/text_rows.dart';
import 'package:flutchat/src/preview/text/text_work.dart';
import 'package:flutchat/src/room/content/code_highlight.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

// Ikony w jednym miejscu: później może je zastąpić font ikon Rocket.Chat.
abstract final class _Icons {
  static const wrap = RcIcons.multiline;
  static const numbers = RcIcons.listNumbers;
  static const search = RcIcons.magnifier;
  static const encoding = RcIcons.language;
  static const copy = RcIcons.copy;
  static const previous = RcIcons.chevronUp;
  static const next = RcIcons.chevronDown;
  static const close = RcIcons.cross;
}

/// Największy plik tekstowy w podglądzie: na web praca idzie w tym samym wątku co interfejs.
const maxTextPreviewBytes = kIsWeb ? 16 << 20 : 64 << 20;

/// Największy plik z kolorowaniem składni; większy jest zwykłym tekstem.
const maxHighlightedFileBytes = 512 << 10;

/// Największy tekst do skopiowania jednym przyciskiem.
const maxCopyAllBytes = 8 << 20;

/// Rozszerzenia tekstu i kodu z językiem kolorowania (nazwy highlight.js; null: bez).
const textLanguages = <String, String?>{
  'txt': null, 'text': null, 'log': null, 'csv': null, 'tsv': null, //
  'nfo': null, 'srt': null, 'vtt': null, 'rst': null, 'adoc': null,
  'json': 'json', 'jsonc': 'json', 'geojson': 'json', 'webmanifest': 'json',
  'xml': 'xml', 'xsd': 'xml', 'xsl': 'xml', 'xslt': 'xml', 'plist': 'xml',
  'svg': 'xml', 'html': 'xml', 'htm': 'xml', 'xhtml': 'xml', 'kml': 'xml',
  'gpx': 'xml', 'yaml': 'yaml', 'yml': 'yaml', 'toml': 'ini', 'ini': 'ini',
  'cfg': 'ini', 'conf': 'ini', 'properties': 'properties', 'env': 'bash',
  'dart': 'dart', 'py': 'python', 'pyw': 'python', 'js': 'javascript',
  'mjs': 'javascript', 'cjs': 'javascript', 'jsx': 'javascript',
  'ts': 'typescript', 'tsx': 'typescript', 'java': 'java', 'kt': 'kotlin',
  'kts': 'kotlin', 'swift': 'swift', 'c': 'c', 'h': 'c', 'cpp': 'cpp',
  'cc': 'cpp', 'cxx': 'cpp', 'hpp': 'cpp', 'hh': 'cpp', 'cs': 'csharp',
  'go': 'go', 'rs': 'rust', 'rb': 'ruby', 'php': 'php', 'pl': 'perl',
  'pm': 'perl', 'lua': 'lua', 'r': 'r', 'sh': 'bash', 'bash': 'bash',
  'zsh': 'bash', 'ps1': 'powershell', 'psm1': 'powershell', 'bat': 'dos',
  'cmd': 'dos', 'sql': 'sql', 'css': 'css', 'scss': 'scss', 'less': 'less',
  'gradle': 'gradle', 'groovy': 'groovy', 'scala': 'scala',
  'm': 'objectivec', 'mm': 'objectivec', 'diff': 'diff', 'patch': 'diff',
  'cmake': 'cmake', 'proto': 'protobuf', 'graphql': 'graphql', 'gql': 'graphql',
  'tex': 'latex', 'vue': 'xml', 'tf': 'ini', 'dockerfile': 'dockerfile',
  'mk': 'makefile', 'make': 'makefile', 'hs': 'haskell', 'ex': 'elixir',
  'exs': 'elixir', 'erl': 'erlang', 'clj': 'clojure', 'fs': 'fsharp',
  'vb': 'vbnet', 'asm': 'x86asm', 's': 'x86asm', 'nim': 'nim', 'zig': 'zig',
};

/// Rozszerzenia plików na pewno nietekstowych: typ `text/*` od serwera ich nie zmienia.
const _binaryExtensions = {
  'pdf', 'doc', 'docx', 'xls', 'xlsx', 'ppt', 'pptx', 'odt', 'ods', 'odp', //
  'zip', 'rar', '7z', 'gz', 'tar', 'bz2', 'xz', 'png', 'jpg', 'jpeg', 'gif',
  'webp', 'bmp', 'heic', 'mp3', 'mp4', 'm4a', 'ogg', 'wav', 'webm', 'mov',
  'exe', 'dll', 'apk', 'dmg', 'msi', 'iso', 'bin',
};

/// Tekst i kod (MED-13): rozszerzenia z [textLanguages], a bez znanego rozszerzenia typ
/// tekstowy z serwera. Treść sprawdza rozpoznanie kodowania (zera, znaki sterujące) i znane
/// początki plików binarnych.
final class TextPreviewFormat extends PreviewFormat {
  const TextPreviewFormat();

  @override
  bool matches(String extension, String? mimeType) {
    if (textLanguages.containsKey(extension)) return true;
    if (_binaryExtensions.contains(extension)) return false;
    final mime = mimeType ?? '';
    return mime.startsWith('text/') ||
        const {
          'application/json',
          'application/xml',
          'application/x-yaml',
          'application/yaml',
          'application/toml',
        }.contains(mime);
  }

  @override
  int get maxBytes => maxTextPreviewBytes;

  @override
  bool accepts(Uint8List bytes) => binarySignature(bytes) == null;

  @override
  Widget build(BuildContext context, PreviewContent content) => TextPreview(
    bytes: content.bytes,
    language: textLanguages[fileExtension(content.fileName)],
  );
}

/// Nazwa kodowania dla użytkownika.
String charsetName(TextCharset charset) => switch (charset) {
  TextCharset.utf8 => 'UTF-8',
  TextCharset.utf16le => 'UTF-16 LE',
  TextCharset.utf16be => 'UTF-16 BE',
  TextCharset.windows1250 => 'Windows-1250',
  TextCharset.iso88592 => 'ISO-8859-2',
};

/// Tekst pliku: rysowane są tylko widoczne wiersze (stała wysokość wiersza), rozpoznanie
/// kodowania, podział na wiersze, szukanie i kolorowanie idą w tle. Numery wierszy, zawijanie,
/// szukanie (Ctrl+F, Enter i F3 do następnego, Shift do poprzedniego), ręczny wybór kodowania,
/// zaznaczanie i kopiowanie.
class TextPreview extends StatefulWidget {
  const TextPreview({
    required this.bytes,
    this.language,
    this.toolbarLeading = const [],
    super.key,
  });

  final Uint8List bytes;

  /// Język kolorowania (highlight.js); null: zwykły tekst.
  final String? language;

  /// Dodatkowe przyciski na początku paska narzędzi (np. przełącznik Markdown).
  final List<Widget> toolbarLeading;

  @override
  State<TextPreview> createState() => _TextPreviewState();
}

class _TextPreviewState extends State<TextPreview> {
  TextAnalysis? _analysis;

  /// Numer bieżącej [_analysis]; kolory starszej treści odrzucamy.
  int _analyzed = 0;
  TextRows? _rows;
  TextCharset? _forced;
  bool _wrap = false;
  bool _numbers = true;
  Int32List? _runs;

  /// Kolumny zawijania (szerokość widoku); bez zawijania [maxRowColumns].
  int _wrapColumns = 80;
  Timer? _relayout;

  /// Kolejne zlecenia pracy w tle: wynik starszego jest pomijany.
  int _generation = 0;

  /// Numer podziału na wiersze; nowa analiza unieważnia też starsze podziały.
  int _layouts = 0;

  bool _searching = false;
  final _query = TextEditingController();
  final _queryFocus = FocusNode(debugLabel: 'TextPreview.search');

  /// Fokus podglądu: skróty (Ctrl+F, F3) działają od razu po otwarciu.
  final _focus = FocusNode(debugLabel: 'TextPreview');
  Timer? _searchDelay;
  TextMatches? _matches;
  int _current = 0;
  int _searchGeneration = 0;

  final _vertical = ScrollController();
  final _gutter = ScrollController();
  final _horizontal = ScrollController();
  double _lineHeight = 20;
  double _charWidth = 8;

  bool get _highlightable =>
      widget.language != null && widget.bytes.length <= maxHighlightedFileBytes;

  int get _columns => _wrap ? _wrapColumns : maxRowColumns;

  @override
  void initState() {
    super.initState();
    _vertical.addListener(_syncGutter);
    unawaited(_analyze());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final current = FocusManager.instance.primaryFocus;
      // Fokus przenosi się tylko z samego ekranu podglądu, nie z pola tekstowego.
      if (mounted &&
          (current == null || current.context?.widget is! EditableText)) {
        _focus.requestFocus();
      }
    });
  }

  @override
  void didUpdateWidget(TextPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.bytes, widget.bytes)) unawaited(_analyze());
  }

  @override
  void dispose() {
    _relayout?.cancel();
    _searchDelay?.cancel();
    _query.dispose();
    _queryFocus.dispose();
    _focus.dispose();
    _vertical.dispose();
    _gutter.dispose();
    _horizontal.dispose();
    super.dispose();
  }

  void _syncGutter() {
    if (!_gutter.hasClients || !_vertical.hasClients) return;
    final target = _vertical.offset.clamp(
      0.0,
      _gutter.position.maxScrollExtent,
    );
    if (_gutter.offset != target) _gutter.jumpTo(target);
  }

  Future<void> _analyze() async {
    final generation = ++_generation;
    _layouts++;
    final analysis = await TextWork.analyze(
      widget.bytes,
      columns: _columns,
      charset: _forced,
      withChars: _highlightable,
    );
    if (!mounted || generation != _generation) return;
    setState(() {
      _analysis = analysis;
      _analyzed = generation;
      _rows = analysis.rows;
      _runs = null;
    });
    if (!analysis.isText) return;
    if (_highlightable) unawaited(_highlight(analysis, generation));
    if (_query.text.isNotEmpty) _search(now: true);
  }

  /// Kolory zależą tylko od treści i kodowania, nie od podziału na wiersze: wynik
  /// przyjmujemy, dopóki [analysis] (numer [analyzed]) jest aktualna.
  Future<void> _highlight(TextAnalysis analysis, int analyzed) async {
    final runs = await TextWork.highlight(
      widget.bytes,
      analysis.charset,
      begin: analysis.bom,
      language: widget.language!,
    );
    if (!mounted || analyzed != _analyzed) return;
    setState(() => _runs = runs);
  }

  /// Nowy podział na wiersze (zawijanie, szerokość); kodowanie i BOM zostają.
  Future<void> _layout() async {
    final analysis = _analysis;
    if (analysis == null || !analysis.isText) return;
    final generation = ++_layouts;
    final analyzed = _analyzed;
    final rows = await TextWork.layout(
      widget.bytes,
      analysis.charset,
      begin: analysis.bom,
      columns: _columns,
      withChars: _highlightable,
    );
    if (!mounted || generation != _layouts || analyzed != _analyzed) return;
    final top = _topLine();
    setState(() => _rows = rows);
    // Ten sam wiersz pliku zostaje na górze.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_vertical.hasClients && top != null) {
        _vertical.jumpTo(
          (rows.rowOfLine(top) * _lineHeight).clamp(
            0.0,
            _vertical.position.maxScrollExtent,
          ),
        );
      }
    });
    if (_query.text.isNotEmpty) _search(now: true);
  }

  int? _topLine() {
    final rows = _rows;
    if (rows == null || rows.length == 0 || !_vertical.hasClients) return null;
    final row = (_vertical.offset / _lineHeight).floor().clamp(
      0,
      rows.length - 1,
    );
    return rows.lines[row];
  }

  void _setCharset(TextCharset charset) {
    setState(() {
      _forced = charset;
      _analysis = null;
      _matches = null;
    });
    unawaited(_analyze());
  }

  void _toggleWrap() {
    setState(() => _wrap = !_wrap);
    unawaited(_layout());
  }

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
      _query.clear();
    });
    // Pole znika razem z fokusem: wraca na podgląd, żeby kolejny Esc zamknął ekran.
    _focus.requestFocus();
  }

  void _search({bool now = false}) {
    _searchDelay?.cancel();
    final query = _query.text;
    if (query.isEmpty) {
      _searchGeneration++;
      setState(() => _matches = null);
      return;
    }
    _searchDelay = Timer(
      now ? Duration.zero : const Duration(milliseconds: 250),
      () async {
        final analysis = _analysis;
        final rows = _rows;
        if (analysis == null || rows == null || !analysis.isText) return;
        final generation = ++_searchGeneration;
        final matches = await TextWork.search(
          widget.bytes,
          analysis.charset,
          rows,
          query,
        );
        if (!mounted || generation != _searchGeneration) return;
        setState(() {
          _matches = matches;
          _current = 0;
        });
        if (matches.matches.isNotEmpty) _reveal(0);
      },
    );
  }

  int get _matchCount => (_matches?.matches.length ?? 0) ~/ 3;

  void _step(int delta) {
    final count = _matchCount;
    if (count == 0) return;
    setState(() => _current = (_current + delta) % count);
    _reveal(_current);
  }

  /// Przewija do trafienia [index]: wiersz na górnej jednej trzeciej widoku, kolumna
  /// w poziomie widoczna.
  void _reveal(int index) {
    final matches = _matches?.matches;
    if (matches == null || index * 3 >= matches.length) return;
    final row = matches[index * 3];
    final column = matches[index * 3 + 1];
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_vertical.hasClients) {
        final top = row * _lineHeight;
        final position = _vertical.position;
        if (top < position.pixels ||
            top + _lineHeight > position.pixels + position.viewportDimension) {
          _vertical.jumpTo(
            (top - position.viewportDimension / 3).clamp(
              0.0,
              position.maxScrollExtent,
            ),
          );
        }
      }
      if (_horizontal.hasClients) {
        final x = column * _charWidth;
        final position = _horizontal.position;
        if (x < position.pixels ||
            x > position.pixels + position.viewportDimension - _charWidth * 4) {
          _horizontal.jumpTo(
            (x - position.viewportDimension / 3).clamp(
              0.0,
              position.maxScrollExtent,
            ),
          );
        }
      }
    });
  }

  Future<void> _copyAll() async {
    final analysis = _analysis;
    if (analysis == null) return;
    final text = decodeText(
      widget.bytes,
      analysis.bom,
      widget.bytes.length,
      analysis.charset,
    );
    await Clipboard.setData(ClipboardData(text: text));
  }

  Future<void> _chooseCharset(BuildContext button) async {
    final l10n = context.l10n;
    final current = _analysis?.charset;
    final box = button.findRenderObject() as RenderBox?;
    final anchor = box == null
        ? null
        : box.localToGlobal(Offset.zero) & box.size;
    final choice = await showRcMenu<TextCharset>(
      context: button,
      anchorRect: anchor,
      semanticLabel: l10n.previewEncoding,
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
    if (choice != null && choice != current && mounted) _setCharset(choice);
  }

  /// Wymiary wiersza z czcionki o stałej szerokości i skali tekstu.
  void _measure(TextStyle style, TextScaler scaler) {
    final painter = TextPainter(
      text: TextSpan(text: '0123456789', style: style),
      textDirection: Directionality.of(context),
      textScaler: scaler,
      maxLines: 1,
    )..layout();
    _charWidth = painter.width / 10;
    _lineHeight = painter.height.ceilToDouble();
    painter.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final analysis = _analysis;
    final style = t.monoBlock.copyWith(color: c.fontDefault);
    _measure(style, MediaQuery.textScalerOf(context));
    final bindings = <ShortcutActivator, VoidCallback>{
      const SingleActivator(LogicalKeyboardKey.keyF, control: true):
          _openSearch,
      const SingleActivator(LogicalKeyboardKey.keyF, meta: true): _openSearch,
      const SingleActivator(LogicalKeyboardKey.f3): () => _step(1),
      const SingleActivator(LogicalKeyboardKey.f3, shift: true): () =>
          _step(-1),
    };
    final Widget body;
    if (analysis == null) {
      body = Center(child: RcLoadingIndicator(label: l10n.previewPreparing));
    } else if (!analysis.isText) {
      body = _Notice(text: l10n.previewNotText);
    } else {
      body = _textArea(context, style);
    }
    return CallbackShortcuts(
      bindings: bindings,
      child: Focus(
        focusNode: _focus,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _toolbar(context),
            if (_searching) _searchBar(context),
            const RcDivider(),
            Expanded(
              child: ColoredBox(color: c.surfaceLight, child: body),
            ),
            if (analysis != null &&
                analysis.isText &&
                widget.language != null &&
                !_highlightable)
              Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: m.spacing(16),
                  vertical: m.spacing(4),
                ),
                child: Text(
                  l10n.previewNoHighlight,
                  style: t.c1.copyWith(color: c.fontSecondaryInfo),
                ),
              ),
            if (analysis != null &&
                analysis.isText &&
                (_rows?.truncated ?? false))
              Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: m.spacing(16),
                  vertical: m.spacing(4),
                ),
                child: Text(
                  l10n.previewRowsTruncated,
                  style: t.c1.copyWith(color: c.fontSecondaryInfo),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _toolbar(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final analysis = _analysis;
    final rows = _rows;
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
          ...widget.toolbarLeading,
          Builder(
            builder: (button) => RcButton(
              variant: RcButtonVariant.secondary,
              size: RcButtonSize.small,
              onPressed: analysis == null
                  ? null
                  : () => unawaited(_chooseCharset(button)),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: m.spacing(4),
                children: [
                  Icon(_Icons.encoding, size: m.iconSizeSmall),
                  Text(
                    analysis == null
                        ? l10n.previewEncoding
                        : l10n.previewEncodingValue(
                            charsetName(analysis.charset),
                          ),
                  ),
                ],
              ),
            ),
          ),
          RcIconButton(
            icon: _Icons.wrap,
            semanticLabel: l10n.previewWrap,
            active: _wrap,
            onPressed: _toggleWrap,
          ),
          RcIconButton(
            icon: _Icons.numbers,
            semanticLabel: l10n.previewLineNumbers,
            active: _numbers,
            onPressed: () => setState(() => _numbers = !_numbers),
          ),
          RcIconButton(
            icon: _Icons.search,
            semanticLabel: l10n.previewSearch,
            active: _searching,
            onPressed: _searching ? _closeSearch : _openSearch,
          ),
          if (widget.bytes.length <= maxCopyAllBytes)
            RcIconButton(
              icon: _Icons.copy,
              semanticLabel: l10n.previewCopyAll,
              onPressed: analysis == null || !analysis.isText
                  ? null
                  : () => unawaited(_copyAll()),
            ),
          if (rows != null && analysis != null && analysis.isText)
            Text(
              l10n.previewLineCount(rows.lineCount),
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

  Widget _textArea(BuildContext context, TextStyle style) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final rows = _rows!;
    final padding = m.spacing(8);
    final digits = math.max(2, rows.lineCount.toString().length);
    final gutterWidth = digits * _charWidth + padding * 2;
    return LayoutBuilder(
      builder: (context, constraints) {
        final textWidth =
            constraints.maxWidth - (_numbers ? gutterWidth : 0) - padding * 2;
        if (_wrap) {
          final columns = math.max(8, (textWidth / _charWidth).floor());
          if (columns != _wrapColumns) {
            _wrapColumns = columns;
            _relayout?.cancel();
            _relayout = Timer(
              const Duration(milliseconds: 150),
              () => unawaited(_layout()),
            );
          }
        }
        final list = ListView.builder(
          controller: _vertical,
          itemExtent: _lineHeight,
          itemCount: rows.length,
          padding: EdgeInsets.zero,
          itemBuilder: (context, row) => Padding(
            padding: EdgeInsets.symmetric(horizontal: padding),
            child: Text.rich(
              _rowSpan(context, rows, row, style),
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.clip,
            ),
          ),
        );
        final contentWidth = math.max(
          textWidth + padding * 2,
          (rows.widest + 1) * _charWidth + padding * 2,
        );
        final Widget text = _wrap
            ? Scrollbar(controller: _vertical, child: list)
            : Scrollbar(
                controller: _vertical,
                notificationPredicate: (n) => n.depth == 1,
                child: Scrollbar(
                  controller: _horizontal,
                  child: SingleChildScrollView(
                    controller: _horizontal,
                    scrollDirection: Axis.horizontal,
                    child: SizedBox(width: contentWidth, child: list),
                  ),
                ),
              );
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_numbers)
              SizedBox(
                width: gutterWidth,
                child: ColoredBox(
                  color: c.surfaceTint,
                  child: ExcludeSemantics(
                    child: ScrollConfiguration(
                      behavior: ScrollConfiguration.of(context)
                          .copyWith(scrollbars: false),
                      child: ListView.builder(
                        controller: _gutter,
                        physics: const NeverScrollableScrollPhysics(),
                        itemExtent: _lineHeight,
                        itemCount: rows.length,
                        padding: EdgeInsets.zero,
                        itemBuilder: (context, row) => Padding(
                          padding: EdgeInsets.symmetric(horizontal: padding),
                          child: Text(
                            rows.startsLine(row)
                                ? '${rows.lines[row] + 1}'
                                : '',
                            textAlign: TextAlign.end,
                            maxLines: 1,
                            softWrap: false,
                            style: style.copyWith(color: c.fontSecondaryInfo),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            Expanded(child: SelectionArea(child: text)),
          ],
        );
      },
    );
  }

  TextSpan _rowSpan(
    BuildContext context,
    TextRows rows,
    int row,
    TextStyle style,
  ) {
    final c = RcColors.of(context);
    final code = RcCodeColors.of(context);
    final analysis = _analysis!;
    final runs = _runs;
    final segments = rowSegments(
      widget.bytes,
      analysis.charset,
      rows.starts[row],
      rows.starts[row + 1],
      charStart: rows.charStarts?[row] ?? 0,
      runs: runs,
    );
    TextStyle styleOf(int kind) => kind < 0
        ? style
        : codeTokenStyle(CodeTokenKind.values[kind], code, style);
    final marks = _marksIn(row);
    if (marks.isEmpty) {
      return TextSpan(
        style: style,
        children: [
          for (final s in segments)
            TextSpan(text: s.text, style: styleOf(s.kind)),
        ],
      );
    }
    // Tło ostrzeżenia jest jasne we wszystkich motywach, więc tekst zawsze ciemny.
    final marked = style.copyWith(
      backgroundColor: c.statusBackgroundWarning,
      color: c.fontPureBlack,
    );
    final current = style.copyWith(
      backgroundColor: c.primary.background,
      color: c.primary.font,
    );
    final children = <InlineSpan>[];
    var pos = 0;
    for (final s in segments) {
      final segStart = pos;
      final segEnd = pos + s.text.length;
      var cut = segStart;
      for (final (start, end, isCurrent) in marks) {
        if (end <= cut || start >= segEnd) continue;
        final from = math.max(start, cut);
        final to = math.min(end, segEnd);
        if (from > cut) {
          children.add(
            TextSpan(
              text: s.text.substring(cut - segStart, from - segStart),
              style: styleOf(s.kind),
            ),
          );
        }
        children.add(
          TextSpan(
            text: s.text.substring(from - segStart, to - segStart),
            style: isCurrent ? current : marked,
          ),
        );
        cut = to;
      }
      if (cut < segEnd) {
        children.add(
          TextSpan(
            text: s.text.substring(cut - segStart),
            style: styleOf(s.kind),
          ),
        );
      }
      pos = segEnd;
    }
    return TextSpan(style: style, children: children);
  }

  /// Trafienia w wierszu ekranu [row]: (początek, koniec, czy bieżące).
  List<(int, int, bool)> _marksIn(int row) {
    final matches = _matches?.matches;
    if (matches == null || matches.isEmpty) return const [];
    var lo = 0;
    var hi = matches.length ~/ 3;
    while (lo < hi) {
      final mid = (lo + hi) >> 1;
      if (matches[mid * 3] < row) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    final marks = <(int, int, bool)>[];
    for (var i = lo; i * 3 < matches.length && matches[i * 3] == row; i++) {
      final start = matches[i * 3 + 1];
      marks.add((start, start + matches[i * 3 + 2], i == _current));
    }
    return marks;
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
