import 'dart:async';

import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/preview/pdf/pdf_outline_check_stub.dart'
    if (dart.library.io) 'package:flutchat/src/preview/pdf/pdf_outline_check_io.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:rc_core/md.dart' show isClickableUrl;
import 'package:rc_ui/rc_ui.dart';

// Ikony w jednym miejscu: później może je zastąpić font ikon Rocket.Chat.
abstract final class _Icons {
  static const outline = RcIcons.listBullets;
  static const zoomOut = RcIcons.textDecrease;
  static const zoomIn = RcIcons.textIncrease;
  static const fitWidth = RcIcons.arrowExpand;
  static const search = RcIcons.magnifier;
  static const previous = RcIcons.chevronUp;
  static const next = RcIcons.chevronDown;
  static const close = RcIcons.cross;
}

/// Najwięcej trafień szukania, jak w podglądzie tekstu.
const maxPdfSearchMatches = 10000;

/// Szerokość, od której spis treści jest panelem obok stron (węższy zasłania strony).
const _sidePanelMinWidth = 720.0;

/// Otwarty dokument: strony przewijane w pionie (rysowane są tylko widoczne), powiększanie
/// (szczypanie, Ctrl+kółko, Ctrl+plus i minus, przyciski, dopasowanie do szerokości), numer
/// strony z przejściem, szukanie (Ctrl+F, Enter i F3 do następnego, Shift do poprzedniego,
/// Esc zamyka), zaznaczanie i kopiowanie (Ctrl+A, Ctrl+C, menu) i spis treści, gdy dokument
/// go ma. Linki z dokumentu po potwierdzeniu idą do [onLink]; JavaScript z dokumentu nie
/// jest wykonywany (PDFium bez V8).
class PdfDocumentView extends StatefulWidget {
  const PdfDocumentView({required this.document, this.onLink, super.key});

  /// Dokument otwarty przez wywołującego; on go też zwalnia.
  final PdfDocument document;
  final void Function(String url, String? label)? onLink;

  @override
  State<PdfDocumentView> createState() => _PdfDocumentViewState();
}

class _PdfDocumentViewState extends State<PdfDocumentView> {
  final _controller = PdfViewerController();
  late final PdfTextSearcher _searcher = PdfTextSearcher(_controller)
    ..addListener(_update);
  late final PdfDocumentRef _ref = PdfDocumentRefDirect(
    widget.document,
    autoDispose: false,
  );

  /// Fokus podglądu: skróty działają od razu po otwarciu.
  final _focus = FocusNode(debugLabel: 'PdfPreview');
  final _query = TextEditingController();
  final _queryFocus = FocusNode(debugLabel: 'PdfPreview.search');
  final _pageInput = TextEditingController();
  final _pageFocus = FocusNode(debugLabel: 'PdfPreview.page');
  final _outlineFocus = FocusNode(debugLabel: 'PdfPreview.outline');

  /// Przeglądarka zmienia miejsce w drzewie przy otwieraniu spisu treści: klucz zachowuje
  /// jej stan (położenie, obrazy stron) zamiast wczytywać dokument od nowa.
  final _viewerKey = GlobalKey(debugLabel: 'PdfPreview.viewer');

  bool _ready = false;
  bool _searching = false;
  bool _outlineOpen = false;
  List<PdfOutlineNode> _outline = const [];
  int _page = 1;
  int _zoomPercent = 100;

  int get _pageCount => widget.document.pages.length;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onMatrix);
    _pageFocus.addListener(_onPageFocus);
    _pageInput.text = '1';
    unawaited(_loadOutline());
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
  void dispose() {
    _controller.removeListener(_onMatrix);
    _searcher
      ..removeListener(_update)
      ..dispose();
    _focus.dispose();
    _query.dispose();
    _queryFocus.dispose();
    _pageInput.dispose();
    _pageFocus.dispose();
    _outlineFocus.dispose();
    super.dispose();
  }

  Future<void> _loadOutline() async {
    try {
      // Spis z cyklem zawiesiłby wątek PDFium i zajął całą pamięć: wtedy bez spisu.
      if (!await pdfOutlineIsSafe(widget.document)) {
        debugPrint('Podgląd PDF: spis treści pominięty');
        return;
      }
      if (!mounted) return;
      final outline = await widget.document.loadOutline();
      if (mounted) setState(() => _outline = outline);
    } on Object catch (error) {
      debugPrint('Podgląd PDF, spis treści: ${error.runtimeType}');
    }
  }

  void _update() {
    if (mounted) setState(() {});
  }

  void _onMatrix() {
    if (!_controller.isReady) return;
    final percent = (_controller.currentZoom * 100).round();
    if (percent != _zoomPercent && mounted) {
      setState(() => _zoomPercent = percent);
    }
  }

  void _onPage(int? page) {
    if (page == null || !mounted) return;
    setState(() => _page = page);
    if (!_pageFocus.hasFocus) _pageInput.text = '$page';
  }

  void _onPageFocus() {
    if (_pageFocus.hasFocus) {
      _pageInput.selection = TextSelection(
        baseOffset: 0,
        extentOffset: _pageInput.text.length,
      );
    } else {
      _pageInput.text = '$_page';
    }
  }

  /// Strona dopasowana do szerokości zostaje dopasowana, gdy widok zmienia szerokość (spis
  /// treści obok stron, zmiana okna). Inne powiększenie zostaje bez zmian.
  void _onViewSize(Size size, Size? old, PdfViewerController controller) {
    if (old == null || old.width == size.width || !controller.isReady) return;
    final documentWidth = controller.documentSize.width;
    if (documentWidth <= 0) return;
    final fitted = old.width / documentWidth;
    if ((controller.currentZoom - fitted).abs() > fitted * 0.01) return;
    // Od razu (pdfrx woła to już po przeliczeniu układu) i bez skoku na początek strony:
    // dopasowanie o klatkę później przerywało przejście wybrane w tej chwili ze spisu treści.
    final zoom = size.width / documentWidth;
    final top = controller.visibleRect.top;
    final center = Offset(documentWidth / 2, top + size.height / zoom / 2);
    unawaited(
      controller.goTo(
        controller.calcMatrixFor(center, zoom: zoom),
        duration: Duration.zero,
      ),
    );
  }

  void _goToPage(String value) {
    final page = int.tryParse(value.trim());
    if (page == null || !_controller.isReady) {
      _pageInput.text = '$_page';
      return;
    }
    final target = page.clamp(1, _pageCount);
    _pageInput.text = '$target';
    unawaited(
      _controller.goToPage(pageNumber: target, anchor: PdfPageAnchor.top),
    );
    setState(() => _page = target);
    _focus.requestFocus();
  }

  void _zoomIn() {
    if (_controller.isReady) unawaited(_controller.zoomUp());
  }

  void _zoomOut() {
    if (_controller.isReady) unawaited(_controller.zoomDown());
  }

  void _fitWidth() {
    if (!_controller.isReady) return;
    final matrix = _controller.calcMatrixFitWidthForPage(pageNumber: _page);
    if (matrix != null) unawaited(_controller.goTo(matrix));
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
    _searcher.resetTextSearch();
    setState(() {
      _searching = false;
      _query.clear();
    });
    // Pole znika razem z fokusem: wraca na podgląd, żeby kolejny Esc zamknął ekran.
    _focus.requestFocus();
  }

  void _search(String query) {
    if (query.isEmpty) {
      _searcher.resetTextSearch();
      return;
    }
    _searcher.startTextSearch(
      query,
      startPageNumber: _page,
      maxResults: maxPdfSearchMatches,
    );
  }

  /// Następne albo poprzednie trafienie; za ostatnim jest pierwsze, jak w podglądzie tekstu.
  void _step(int delta) {
    final count = _searcher.matches.length;
    if (count == 0) return;
    final current = _searcher.currentIndex ?? (delta > 0 ? -1 : 0);
    unawaited(_searcher.goToMatchOfIndex((current + delta) % count));
  }

  void _toggleOutline() {
    setState(() => _outlineOpen = !_outlineOpen);
    if (_outlineOpen) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_outlineFocus.context != null) _outlineFocus.requestFocus();
      });
    } else {
      _focus.requestFocus();
    }
  }

  /// Przejście do miejsca w dokumencie (spis treści, link wewnętrzny). Cel `/XYZ` bez
  /// współrzędnej pionowej (null znaczy „bez zmian”) pdfrx dostaje z PDFium jako 0
  /// (`FPDFDest_GetView`) i przewija do dolnej krawędzi strony, czyli prawie na następną.
  /// Taki cel, a także prawdziwe 0, prowadzi więc na górę strony, jak w innych przeglądarkach.
  void _goToDest(PdfDest dest) {
    if (!_controller.isReady) return;
    final params = dest.params;
    final top = params == null || params.length < 2 ? null : params[1];
    if (dest.command == PdfDestCommand.xyz && (top == null || top == 0)) {
      unawaited(
        _controller.goToPage(
          pageNumber: dest.pageNumber,
          anchor: PdfPageAnchor.top,
        ),
      );
    } else {
      unawaited(_controller.goToDest(dest));
    }
  }

  void _openOutlineNode(PdfOutlineNode node, {required bool closePanel}) {
    final dest = node.dest;
    if (dest != null) _goToDest(dest);
    if (closePanel) {
      setState(() => _outlineOpen = false);
      _focus.requestFocus();
    }
  }

  Future<void> _onLink(PdfLink link) async {
    final dest = link.dest;
    if (dest != null) {
      _goToDest(dest);
      return;
    }
    final url = link.url?.toString();
    final open = widget.onLink;
    // Tylko schematy, które otwiera droga linków z wiadomości (http, https, mailto, tel,
    // ftp). Inne (`file:`, `javascript:`) i tak by się nie otworzyły, a okno z
    // przyciskiem „Otwórz” sugerowałoby, że coś się stanie.
    if (url == null || open == null || !isClickableUrl(url)) return;
    // Obszar linku w dokumencie nie pokazuje adresu: zawsze najpierw pytamy.
    final l10n = context.l10n;
    final confirmed = await showRcModal<bool>(
      context: context,
      builder: (context) => RcModal(
        title: l10n.previewPdfLinkTitle,
        actions: [
          RcButton(
            variant: RcButtonVariant.secondary,
            autofocus: true,
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.cancel),
          ),
          RcButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.previewPdfLinkOpen),
          ),
        ],
        child: Text(l10n.previewPdfLinkBody(url)),
      ),
    );
    if (confirmed == true && mounted) open(url, null);
  }

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final bindings = <ShortcutActivator, VoidCallback>{
      const SingleActivator(LogicalKeyboardKey.keyF, control: true):
          _openSearch,
      const SingleActivator(LogicalKeyboardKey.keyF, meta: true): _openSearch,
      const SingleActivator(LogicalKeyboardKey.f3): () => _step(1),
      const SingleActivator(LogicalKeyboardKey.f3, shift: true): () =>
          _step(-1),
      const SingleActivator(LogicalKeyboardKey.equal, control: true): _zoomIn,
      const SingleActivator(LogicalKeyboardKey.add, control: true): _zoomIn,
      const SingleActivator(LogicalKeyboardKey.numpadAdd, control: true):
          _zoomIn,
      const SingleActivator(LogicalKeyboardKey.minus, control: true): _zoomOut,
      const SingleActivator(LogicalKeyboardKey.numpadSubtract, control: true):
          _zoomOut,
      const SingleActivator(LogicalKeyboardKey.digit0, control: true):
          _fitWidth,
    };
    return CallbackShortcuts(
      bindings: bindings,
      // Fokus [_focus] ma przeglądarka stron (strzałki, PageUp, Home, Ctrl+A, Ctrl+C);
      // skróty, których nie obsłuży, trafiają tutaj, a Esc do ekranu podglądu.
      child: Focus(
        skipTraversal: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _toolbar(context),
            if (_searching) _searchBar(context),
            const RcDivider(),
            Expanded(
              child: ColoredBox(
                color: c.surfaceNeutral,
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final side = constraints.maxWidth >= _sidePanelMinWidth;
                    final viewer = KeyedSubtree(
                      key: _viewerKey,
                      child: _viewer(context),
                    );
                    if (!_outlineOpen || _outline.isEmpty) return viewer;
                    final panel = _OutlinePanel(
                      nodes: _outline,
                      focusNode: _outlineFocus,
                      onOpen: (node) =>
                          _openOutlineNode(node, closePanel: !side),
                      onClose: _toggleOutline,
                    );
                    if (!side) {
                      // Wąski ekran: spis zasłania strony, które zostają pod spodem.
                      return Stack(
                        children: [
                          viewer,
                          Positioned.fill(child: panel),
                        ],
                      );
                    }
                    final m = RcMetrics.of(context);
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(width: m.spacing(280), child: panel),
                        VerticalDivider(
                          width: m.borderDefault,
                          thickness: m.borderDefault,
                          color: c.strokeLight,
                        ),
                        Expanded(child: viewer),
                      ],
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _viewer(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final l10n = context.l10n;
    return Semantics(
      label: _ready ? l10n.previewPdfPageStatus(_page, _pageCount) : null,
      child: PdfViewer(
        _ref,
        controller: _controller,
        params: PdfViewerParams(
          backgroundColor: c.surfaceNeutral,
          layoutStrategy: SequentialPagesLayout(
            spacing: m.spacing(8),
            margin: m.spacing(8),
          ),
          pageDropShadow: RcShadows.of(context).elevation1.firstOrNull,
          // Strony są białe w każdym motywie: kolor ostrzeżeń z tła ciemnych motywów byłby
          // na nich nieczytelny, a kropka „zaraz wracam” jest jasna wszędzie.
          matchTextColor: c.statusBulletAway.withValues(alpha: 0.3),
          activeMatchTextColor: c.statusBulletAway.withValues(alpha: 0.7),
          textSelectionParams: const PdfTextSelectionParams(),
          pagePaintCallbacks: [_searcher.pageTextMatchPaintCallback],
          linkHandlerParams: PdfLinkHandlerParams(
            onLinkTap: (link) => unawaited(_onLink(link)),
            linkColor: c.primary.background.withValues(alpha: 0.08),
            linkHoverColor: c.primary.background.withValues(alpha: 0.2),
          ),
          // Strony poza widokiem nie trzymają obrazów dłużej, niż trzeba.
          maxImageBytesCachedOnMemory: 64 << 20,
          onViewerReady: (document, controller) {
            if (!mounted) return;
            setState(() {
              _ready = true;
              _page = controller.pageNumber ?? 1;
              _zoomPercent = (controller.currentZoom * 100).round();
            });
          },
          onPageChanged: _onPage,
          onViewSizeChanged: _onViewSize,
          sizeDelegateProvider: const _KeepZoomProvider(),
          keyHandlerParams: PdfViewerKeyHandlerParams(focusNode: _focus),
          loadingBannerBuilder: (context, _, _) =>
              Center(child: RcLoadingIndicator(label: l10n.previewPdfOpening)),
          // Domyślny baner pokazuje stos wywołań i link do dokumentacji pdfrx.
          errorBannerBuilder: (context, _, _, _) => Center(
            child: Padding(
              padding: EdgeInsets.all(m.spacing(24)),
              child: Semantics(
                container: true,
                liveRegion: true,
                child: Text(
                  l10n.previewPdfFailed,
                  textAlign: TextAlign.center,
                  style: RcTypography.of(context).p2
                      .copyWith(color: c.fontDanger),
                ),
              ),
            ),
          ),
          viewerOverlayBuilder: (context, size, handleLinkTap) => [
            PdfViewerScrollThumb(
              controller: _controller,
              thumbSize: Size(m.spacing(40), m.spacing(24)),
              thumbBuilder: (context, size, page, controller) =>
                  _ScrollThumb(page: page),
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
          if (_outline.isNotEmpty)
            RcIconButton(
              icon: _Icons.outline,
              semanticLabel: l10n.previewPdfOutline,
              active: _outlineOpen,
              onPressed: _toggleOutline,
            ),
          RcIconButton(
            icon: _Icons.zoomOut,
            semanticLabel: l10n.previewPdfZoomOut,
            onPressed: _ready ? _zoomOut : null,
          ),
          Semantics(
            container: true,
            label: l10n.previewPdfZoomLabel(_zoomPercent),
            excludeSemantics: true,
            child: ConstrainedBox(
              constraints: BoxConstraints(minWidth: m.spacing(48)),
              child: Text(
                l10n.previewPdfZoom(_zoomPercent),
                textAlign: TextAlign.center,
                style: t.c1.copyWith(color: c.fontDefault),
              ),
            ),
          ),
          RcIconButton(
            icon: _Icons.zoomIn,
            semanticLabel: l10n.previewPdfZoomIn,
            onPressed: _ready ? _zoomIn : null,
          ),
          RcIconButton(
            icon: _Icons.fitWidth,
            semanticLabel: l10n.previewPdfFitWidth,
            onPressed: _ready ? _fitWidth : null,
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            spacing: m.spacing(4),
            children: [
              SizedBox(
                width: m.spacing(72),
                child: RcTextField(
                  controller: _pageInput,
                  focusNode: _pageFocus,
                  semanticLabel: l10n.previewPdfPage,
                  size: RcTextFieldSize.small,
                  enabled: _ready,
                  keyboardType: TextInputType.number,
                  textInputAction: TextInputAction.go,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  onSubmitted: _goToPage,
                ),
              ),
              Text(
                l10n.previewPdfPageOf(_pageCount),
                style: t.c1.copyWith(color: c.fontSecondaryInfo),
              ),
            ],
          ),
          RcIconButton(
            icon: _Icons.search,
            semanticLabel: l10n.previewSearch,
            active: _searching,
            onPressed: _searching ? _closeSearch : _openSearch,
          ),
        ],
      ),
    );
  }

  String _searchStatus(BuildContext context) {
    final l10n = context.l10n;
    if (_query.text.isEmpty) return '';
    final count = _searcher.matches.length;
    final index = (_searcher.currentIndex ?? 0) + 1;
    if (count == 0) {
      return _searcher.isSearching || !_searcher.isSearchComplete
          ? l10n.previewPdfSearching
          : l10n.previewSearchNone;
    }
    if (_searcher.isResultLimitReached || _searcher.isSearching) {
      return l10n.previewSearchPositionMore(index, count);
    }
    return l10n.previewSearchPosition(index, count);
  }

  Widget _searchBar(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final count = _searcher.matches.length;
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
                onChanged: _search,
                onSubmitted: (_) {
                  _step(1);
                  _queryFocus.requestFocus();
                },
              ),
            ),
          ),
          // Przyciski razem: na wąskim ekranie nie rozchodzą się na dwa rzędy.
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
          // Licznik po przyciskach: jego długość („1 z ponad 354” → „1 z 354”) nie może
          // przesuwać przycisków pod palcem (Wrap ustawia dzieci po kolei).
          Semantics(
            container: true,
            liveRegion: true,
            child: Text(
              _searchStatus(context),
              style: t.c1.copyWith(color: c.fontDefault),
            ),
          ),
        ],
      ),
    );
  }
}

/// Uchwyt przewijania z numerem strony (szybkie przejście w długich dokumentach).
class _ScrollThumb extends StatelessWidget {
  const _ScrollThumb({required this.page});

  final int? page;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    return ExcludeSemantics(
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: c.surfaceLight,
          borderRadius: BorderRadius.circular(m.radiusMedium),
          border: Border.all(color: c.strokeLight, width: m.borderDefault),
          boxShadow: RcShadows.of(context).elevation1,
        ),
        child: Center(
          child: Text(
            page == null ? '' : '$page',
            style: t.c1.copyWith(color: c.fontDefault),
          ),
        ),
      ),
    );
  }
}

/// Spis treści dokumentu jako lista z wcięciami (rozwinięta cała). Enter albo dotknięcie
/// przechodzi do miejsca w dokumencie, Esc zamyka panel.
/// Najgłębszy poziom spisu treści z własnym wcięciem.
const _maxIndentLevel = 6;

class _OutlinePanel extends StatelessWidget {
  const _OutlinePanel({
    required this.nodes,
    required this.focusNode,
    required this.onOpen,
    required this.onClose,
  });

  final List<PdfOutlineNode> nodes;
  final FocusNode focusNode;
  final void Function(PdfOutlineNode node) onOpen;
  final VoidCallback onClose;

  static void _flatten(
    List<PdfOutlineNode> nodes,
    int depth,
    List<(PdfOutlineNode, int)> into,
  ) {
    for (final node in nodes) {
      into.add((node, depth));
      _flatten(node.children, depth + 1, into);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final items = <(PdfOutlineNode, int)>[];
    _flatten(nodes, 0, items);
    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): onClose},
      child: ColoredBox(
        color: c.surfaceLight,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsetsDirectional.fromSTEB(
                m.spacing(16),
                m.spacing(8),
                m.spacing(8),
                m.spacing(8),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(
                        l10n.previewPdfOutline,
                        style: t.p2b.copyWith(color: c.fontTitlesLabels),
                      ),
                    ),
                  ),
                  RcIconButton(
                    icon: _Icons.close,
                    semanticLabel: l10n.close,
                    onPressed: onClose,
                  ),
                ],
              ),
            ),
            const RcDivider(),
            Expanded(
              child: FocusTraversalGroup(
                child: ListView.builder(
                  itemCount: items.length,
                  padding: EdgeInsets.symmetric(vertical: m.spacing(4)),
                  itemBuilder: (context, index) {
                    final (node, depth) = items[index];
                    return RcTapTarget(
                      focusNode: index == 0 ? focusNode : null,
                      onTap: node.dest == null ? null : () => onOpen(node),
                      // Cel dotyku centruje wygląd: wiersz ma wypełnić szerokość panelu.
                      builder: (context, state) => Container(
                        width: double.infinity,
                        color: state.hovered || state.focused || state.pressed
                            ? c.surfaceHover
                            : c.surfaceLight,
                        child: Padding(
                          // Wcięcie najwyżej do 6. poziomu: głębsze pozycje wypadały
                          // poza panel i miały tytuł o szerokości 0.
                          padding: EdgeInsetsDirectional.fromSTEB(
                            m.spacing(16) +
                                m.spacing(16) * depth.clamp(0, _maxIndentLevel),
                            m.spacing(8),
                            m.spacing(16),
                            m.spacing(8),
                          ),
                          child: Text(
                            node.title,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: (depth == 0 ? t.p2m : t.p2).copyWith(
                              color: c.fontDefault,
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Domyślne zasady powiększania pdfrx, ale zmiana rozmiaru widoku zostawia powiększenie.
/// Domyślnie widok „na najmniejszym” idzie za nowym najmniejszym (cała strona), więc
/// klawiatura ekranowa i obrót telefonu zmniejszały dopasowaną stronę do nieczytelnej.
class _KeepZoomProvider extends PdfViewerSizeDelegateProvider {
  const _KeepZoomProvider();

  @override
  PdfViewerSizeDelegate create() => _KeepZoomDelegate();

  @override
  bool operator ==(Object other) => other is _KeepZoomProvider;

  @override
  int get hashCode => (_KeepZoomProvider).hashCode;
}

class _KeepZoomDelegate extends PdfViewerSizeDelegateLegacy {
  _KeepZoomDelegate()
    : super(
        maxScale: 8,
        minScale: 0.1,
        useAlternativeFitScaleAsMinScale: true,
        onePassRenderingScaleThreshold: 200 / 72,
        calculateInitialZoom: null,
      );

  @override
  void onLayoutUpdate({
    required PdfViewerLayoutSnapshot oldState,
    required PdfViewerLayoutSnapshot newState,
    required double currentZoom,
    required Rect oldVisibleRect,
    required int? anchorPageNumber,
    required bool isLayoutChanged,
    required bool isViewSizeChanged,
  }) => super.onLayoutUpdate(
    oldState: PdfViewerLayoutSnapshot(
      viewSize: oldState.viewSize,
      layout: oldState.layout,
      // Żadne powiększenie nie jest „najmniejszym”, za którym widok miałby iść.
      minScale: 0,
      coverScale: oldState.coverScale,
      alternativeFitScale: oldState.alternativeFitScale,
    ),
    newState: newState,
    currentZoom: currentZoom,
    oldVisibleRect: oldVisibleRect,
    anchorPageNumber: anchorPageNumber,
    isLayoutChanged: isLayoutChanged,
    isViewSizeChanged: isViewSizeChanged,
  );
}
