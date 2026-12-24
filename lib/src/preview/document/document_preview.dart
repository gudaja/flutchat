import 'dart:async';
import 'dart:math' as math;

import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/preview/document/document_blocks.dart';
import 'package:flutchat/src/preview/document/document_model.dart';
import 'package:flutchat/src/preview/document/document_search.dart';
import 'package:flutchat/src/preview/document/document_work.dart';
import 'package:flutchat/src/preview/presentation/slide_blocks.dart';
import 'package:flutchat/src/preview/preview_formats.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

// Ikony w jednym miejscu: później może je zastąpić font ikon Rocket.Chat.
abstract final class _Icons {
  static const outline = RcIcons.listBullets;
  static const zoomOut = RcIcons.textDecrease;
  static const zoomIn = RcIcons.textIncrease;
  static const search = RcIcons.magnifier;
  static const copy = RcIcons.copy;
  static const previous = RcIcons.chevronUp;
  static const next = RcIcons.chevronDown;
  static const close = RcIcons.cross;
  static const info = RcIcons.info;
  static const previousSlide = RcDirectionalIcons.chevronLeft;
  static const nextSlide = RcDirectionalIcons.chevronRight;
}

/// Największy plik dokumentu (spakowany; po rozpakowaniu limit ma `maxDocUnzippedBytes`).
const maxDocumentPreviewBytes = kIsWeb ? 16 << 20 : 64 << 20;

/// Kroki powiększenia tekstu.
const _zoomSteps = [
  0.5,
  0.67,
  0.8,
  0.9,
  1.0,
  1.1,
  1.25,
  1.5,
  1.75,
  2.0,
  2.5,
  3.0,
];

/// Szerokość, od której spis treści jest panelem obok treści (węższy ją zasłania).
const _sidePanelMinWidth = 720.0;

/// Dokumenty (MED-16): docx, docm, odt, rtf i epub jako jedna przewijana treść.
final class DocumentPreviewFormat extends PreviewFormat {
  const DocumentPreviewFormat();

  @override
  bool matches(String extension, String? mimeType) =>
      docFileKind(extension, mimeType) != null;

  @override
  int get maxBytes => maxDocumentPreviewBytes;

  @override
  Widget build(BuildContext context, PreviewContent content) =>
      DocumentPreview(content: content);
}

/// Podgląd dokumentu: pasek (spis treści, rozmiar tekstu, szukanie, kopiowanie), uwagi
/// o dokumencie i treść, w której rysowane są tylko widoczne bloki.
class DocumentPreview extends StatefulWidget {
  const DocumentPreview({required this.content, super.key});

  final PreviewContent content;

  @override
  State<DocumentPreview> createState() => _DocumentPreviewState();
}

class _DocumentPreviewState extends State<DocumentPreview> {
  late final DocFileKind _kind =
      docFileKind(
        fileExtension(widget.content.fileName),
        widget.content.mimeType,
      ) ??
      presentationFileKind(
        fileExtension(widget.content.fileName),
        widget.content.mimeType,
      ) ??
      DocFileKind.docx;

  /// Prezentacja (MED-18): slajdy po kolei, pasek z przejściem między nimi.
  bool get _presentation => _kind.isPresentation;

  /// Numery bloków początków slajdów i bieżący slajd (ten u góry widoku).
  List<int> _slides = const [];
  int _slide = 0;
  final Map<int, BuildContext> _probes = {};
  bool _slideCheckPending = false;

  /// Slajd wybrany przyciskiem albo spisem: zostaje bieżący, dopóki jego początek
  /// jest na ekranie (krótki ostatni slajd nie trafia na górę widoku).
  int? _pinnedSlide;

  DocDocument? _document;
  final _images = DocImageCache();
  final _currentKey = GlobalKey(debugLabel: 'DocumentPreview.match');
  late final DocBlockContext _blockContext = DocBlockContext(
    onLink: _onLink,
    images: _images,
    currentKey: _currentKey,
  );

  final _scroll = ScrollController();
  final _centerKey = GlobalKey(debugLabel: 'DocumentPreview.center');
  final _bodyFocus = FocusNode(debugLabel: 'DocumentPreview');
  final _outlineFocus = FocusNode(debugLabel: 'DocumentPreview.outline');

  /// Element listy na górze widoku (0: uwagi, potem bloki od 1); treść przed nim rośnie
  /// w górę, więc skok do dowolnego miejsca nie wymaga znajomości wysokości bloków.
  int _anchor = 0;
  double _zoom = 1;
  bool _outlineOpen = false;

  bool _searching = false;
  final _query = TextEditingController();
  final _queryFocus = FocusNode(debugLabel: 'DocumentPreview.search');
  Timer? _searchDelay;
  DocTextIndex? _index;
  DocMatches? _matches;
  int _current = 0;
  int _searchGeneration = 0;
  double? _viewHeight;

  /// Komunikat po kopiowaniu (region na żywo).
  String? _status;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_scheduleSlideCheck);
    unawaited(_open());
  }

  @override
  void dispose() {
    _searchDelay?.cancel();
    _searchGeneration++;
    _images.dispose();
    _scroll
      ..removeListener(_scheduleSlideCheck)
      ..dispose();
    _bodyFocus.dispose();
    _outlineFocus.dispose();
    _query.dispose();
    _queryFocus.dispose();
    super.dispose();
  }

  Future<void> _open() async {
    final document = await DocumentWork.open(widget.content.bytes, _kind);
    if (!mounted) return;
    setState(() {
      _document = document;
      _slides = [
        for (var i = 0; i < document.blocks.length; i++)
          if (document.blocks[i] is DocSlide) i,
      ];
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final current = FocusManager.instance.primaryFocus;
      if (mounted &&
          (current == null || current.context?.widget is! EditableText)) {
        _bodyFocus.requestFocus();
      }
    });
  }

  // Przewijanie.

  /// Pokazuje blok [block] na górze widoku.
  void _jumpToBlock(int block) {
    final document = _document;
    if (document == null) return;
    final item = (block + 1).clamp(0, document.blocks.length);
    setState(() {
      _anchor = item;
      if (_slides.isNotEmpty) _slide = _pinnedSlide = _slideOf(block);
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  // Slajdy.

  /// Numer slajdu (od 0), do którego należy blok [block].
  int _slideOf(int block) {
    var lo = 0;
    var hi = _slides.length;
    while (lo < hi) {
      final mid = (lo + hi) >> 1;
      if (_slides[mid] <= block) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    return math.max(0, lo - 1);
  }

  void _goSlide(int delta) {
    if (_slides.isEmpty) return;
    final target = (_slide + delta).clamp(0, _slides.length - 1);
    _jumpToBlock(_slides[target]);
  }

  void _scheduleSlideCheck() {
    if (_slides.isEmpty || _slideCheckPending) return;
    _slideCheckPending = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _slideCheckPending = false;
      _checkSlide();
    });
  }

  /// Bieżący slajd z bloku na górze widoku (po przewinięciu).
  void _checkSlide() {
    if (!mounted || !_scroll.hasClients || _slides.isEmpty) return;
    final position = _scroll.position;
    final pixels = position.pixels;
    final pinned = _pinnedSlide;
    if (pinned != null) {
      final start = _probeStart(_slides[pinned] + 1);
      if (start != null &&
          start >= pixels - 1 &&
          start < pixels + position.viewportDimension) {
        if (pinned != _slide) setState(() => _slide = pinned);
        return;
      }
      _pinnedSlide = null;
    }
    int? top;
    var best = double.negativeInfinity;
    for (final index in _probes.keys) {
      final start = _probeStart(index);
      if (start != null && start <= pixels + 1 && start > best) {
        best = start;
        top = index;
      }
    }
    if (top == null) return;
    final slide = _slideOf(math.max(0, top - 1));
    if (slide != _slide) setState(() => _slide = slide);
  }

  /// Przesunięcie przewijania, przy którym element [index] listy jest na górze
  /// widoku (null: element nie jest zbudowany).
  double? _probeStart(int index) {
    final box = _probes[index]?.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return null;
    final viewport = RenderAbstractViewport.maybeOf(box);
    if (viewport == null) return null;
    return viewport.getOffsetToReveal(box, 0).offset;
  }

  void _toStart() {
    _pinnedSlide = null;
    setState(() {
      _anchor = 0;
      _slide = 0;
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _toEnd() {
    final document = _document;
    if (document == null) return;
    _pinnedSlide = null;
    setState(() => _anchor = document.blocks.length);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      final position = _scroll.position;
      // Przesunięcie bywa to samo co przed zmianą kotwicy: licznik slajdów od nowa.
      _scheduleSlideCheck();
      if (position.maxScrollExtent > 0) {
        _scroll.jumpTo(position.maxScrollExtent);
        return;
      }
      // Ostatni blok (kotwica listy) jest niższy od widoku: koniec dokumentu ma być
      // przy dolnej krawędzi, z poprzednimi blokami nad nim, a nie sam u góry.
      final sliver = _centerKey.currentContext?.findRenderObject();
      final tail = sliver is RenderSliver
          ? sliver.geometry?.scrollExtent
          : null;
      if (tail == null) return;
      _scroll.jumpTo(
        math.max(position.minScrollExtent, tail - position.viewportDimension),
      );
    });
  }

  void _scrollBy(double fraction) {
    if (!_scroll.hasClients) return;
    _pinnedSlide = null;
    final position = _scroll.position;
    final target = (position.pixels + position.viewportDimension * fraction)
        .clamp(position.minScrollExtent, position.maxScrollExtent);
    _scroll.jumpTo(target);
  }

  void _scrollLine(double lines) {
    if (!_scroll.hasClients) return;
    final position = _scroll.position;
    final step = RcMetrics.of(context).spacing(40) * lines;
    _scroll.jumpTo(
      (position.pixels + step).clamp(
        position.minScrollExtent,
        position.maxScrollExtent,
      ),
    );
  }

  /// Link z treści: kotwica przewija dokument, adres zewnętrzny idzie drogą linków
  /// z wiadomości (z ostrzeżeniem przy niezgodnym tekście).
  void _onLink(String link, String label) {
    if (link.startsWith('#')) {
      final block = _document?.anchors[link.substring(1)];
      if (block != null) _jumpToBlock(block);
      return;
    }
    final uri = Uri.tryParse(link);
    final scheme = uri?.scheme.toLowerCase();
    if (scheme != 'http' && scheme != 'https' && scheme != 'mailto') return;
    widget.content.onLink?.call(link, label);
  }

  // Powiększenie.

  void _zoomBy(int step) {
    var index = _zoomSteps.indexWhere((z) => z >= _zoom - 0.001);
    if (index < 0) index = _zoomSteps.length - 1;
    index = (index + step).clamp(0, _zoomSteps.length - 1);
    setState(() => _zoom = _zoomSteps[index]);
    _revealSoon();
  }

  void _zoomReset() {
    setState(() => _zoom = 1);
    _revealSoon();
  }

  // Spis treści.

  void _toggleOutline() {
    setState(() => _outlineOpen = !_outlineOpen);
    if (_outlineOpen) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_outlineFocus.context != null) _outlineFocus.requestFocus();
      });
    } else {
      _bodyFocus.requestFocus();
    }
  }

  void _openOutline(DocOutlineEntry entry, {required bool closePanel}) {
    _jumpToBlock(entry.block);
    if (closePanel) {
      setState(() => _outlineOpen = false);
      _bodyFocus.requestFocus();
    }
  }

  // Szukanie: te same skróty co w podglądzie tekstu.

  void _openSearch() {
    if (_document?.problem != null) return;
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
    _bodyFocus.requestFocus();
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
        final document = _document;
        if (document == null || !mounted) return;
        final generation = ++_searchGeneration;
        final index = _index ??= DocTextIndex.of(document);
        final matches = await searchDocument(
          index,
          query,
          cancelled: () => !mounted || generation != _searchGeneration,
        );
        if (!mounted || generation != _searchGeneration) return;
        setState(() {
          _matches = matches;
          _current = 0;
        });
        if (!matches.isEmpty) _reveal();
      },
    );
  }

  int get _matchCount => _matches?.length ?? 0;

  void _step(int delta) {
    final count = _matchCount;
    if (count == 0) return;
    setState(() => _current = (_current + delta) % count);
    _reveal();
  }

  /// Pokazuje bieżące trafienie: najpierw jego blok (gdy nie jest narysowany), potem
  /// dokładne miejsce w akapicie, także w tabeli przewijanej w poziomie.
  void _reveal() {
    final matches = _matches;
    if (matches == null || matches.isEmpty) return;
    final match = matches[_current];
    if (!_isBuilt(match.block)) _jumpToBlock(match.block);
    _revealSoon();
  }

  /// Czy blok jest zbudowany (na ekranie albo tuż obok): wtedy wystarczy go
  /// przesunąć, bez skoku.
  bool _isBuilt(int block) => _builtBlocks.contains(block);

  final _selectionOrder = DocSelectionOrder();

  /// Bloki zbudowane w ostatniej klatce.
  final Set<int> _builtBlocks = {};

  void _revealSoon() {
    WidgetsBinding.instance.addPostFrameCallback((_) => _showCurrent());
  }

  void _showCurrent() {
    if (!mounted || _matchCount == 0) return;
    final object = _paragraphOf(_currentKey.currentContext?.findRenderObject());
    if (object == null || !object.attached) return;
    final range = _blockContext.currentRange;
    final boxes = range.isValid && !range.isCollapsed
        ? object.getBoxesForSelection(
            TextSelection(baseOffset: range.start, extentOffset: range.end),
          )
        : const <TextBox>[];
    final rect = boxes.isEmpty
        ? Offset.zero & object.size
        : boxes.first.toRect().inflate(RcMetrics.of(context).spacing(24));
    object.showOnScreen(rect: rect);
  }

  /// Akapit pod kluczem trafienia (tekst z zaznaczaniem owija go w kontener).
  static RenderParagraph? _paragraphOf(RenderObject? object) {
    if (object == null) return null;
    if (object is RenderParagraph) return object;
    RenderParagraph? found;
    object.visitChildren((child) => found ??= _paragraphOf(child));
    return found;
  }

  Future<void> _copyAll() async {
    final document = _document;
    if (document == null) return;
    final l10n = context.l10n;
    final text = documentPlainText(document);
    if (text == null) {
      setState(() => _status = l10n.documentCopyTooLarge);
      return;
    }
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) setState(() => _status = l10n.documentCopied);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final document = _document;
    final Widget body;
    if (document == null) {
      body = Center(
        child: RcLoadingIndicator(
          label: _presentation
              ? l10n.presentationPreparing
              : l10n.documentPreparing,
        ),
      );
    } else if (document.problem != null) {
      final p = _presentation;
      body = _Notice(
        text: switch (document.problem!) {
          DocProblem.encrypted =>
            p ? l10n.presentationEncrypted : l10n.documentEncrypted,
          DocProblem.legacyFormat =>
            p ? l10n.presentationLegacyFormat : l10n.documentLegacyFormat,
          DocProblem.drm => l10n.documentDrm,
          DocProblem.tooLarge =>
            p ? l10n.presentationTooLarge : l10n.documentTooLarge,
          DocProblem.corrupted =>
            p ? l10n.presentationCorrupted : l10n.documentCorrupted,
        },
      );
    } else if (document.blocks.isEmpty) {
      body = _Notice(
        text: _presentation ? l10n.presentationEmpty : l10n.documentEmpty,
      );
    } else {
      body = _content(context, document);
    }
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyF, control: true):
            _openSearch,
        const SingleActivator(LogicalKeyboardKey.keyF, meta: true): _openSearch,
        const SingleActivator(LogicalKeyboardKey.f3): () => _step(1),
        const SingleActivator(LogicalKeyboardKey.f3, shift: true): () =>
            _step(-1),
        const SingleActivator(LogicalKeyboardKey.equal, control: true): () =>
            _zoomBy(1),
        const SingleActivator(LogicalKeyboardKey.add, control: true): () =>
            _zoomBy(1),
        const SingleActivator(
          LogicalKeyboardKey.numpadAdd,
          control: true,
        ): () =>
            _zoomBy(1),
        const SingleActivator(LogicalKeyboardKey.minus, control: true): () =>
            _zoomBy(-1),
        const SingleActivator(
          LogicalKeyboardKey.numpadSubtract,
          control: true,
        ): () =>
            _zoomBy(-1),
        const SingleActivator(LogicalKeyboardKey.digit0, control: true):
            _zoomReset,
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
          if (_status case final status?) _Info(text: status),
        ],
      ),
    );
  }

  Widget _toolbar(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final document = _document;
    final ready = document != null && document.problem == null;
    final percent = (_zoom * 100).round();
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
          if (ready && document.outline.isNotEmpty)
            RcIconButton(
              icon: _Icons.outline,
              semanticLabel: _presentation
                  ? l10n.presentationOutline
                  : l10n.documentOutline,
              active: _outlineOpen,
              onPressed: _toggleOutline,
            ),
          if (ready && _slides.isNotEmpty) ..._slideButtons(context),
          RcIconButton(
            icon: _Icons.zoomOut,
            semanticLabel: l10n.documentZoomOut,
            onPressed: ready && _zoom > _zoomSteps.first
                ? () => _zoomBy(-1)
                : null,
          ),
          Semantics(
            container: true,
            label: l10n.documentZoomLabel(percent),
            excludeSemantics: true,
            child: ConstrainedBox(
              constraints: BoxConstraints(minWidth: m.spacing(48)),
              child: Text(
                l10n.documentZoom(percent),
                textAlign: TextAlign.center,
                style: t.c1.copyWith(color: c.fontDefault),
              ),
            ),
          ),
          RcIconButton(
            icon: _Icons.zoomIn,
            semanticLabel: l10n.documentZoomIn,
            onPressed: ready && _zoom < _zoomSteps.last
                ? () => _zoomBy(1)
                : null,
          ),
          RcIconButton(
            icon: _Icons.search,
            semanticLabel: l10n.previewSearch,
            active: _searching,
            onPressed: ready ? (_searching ? _closeSearch : _openSearch) : null,
          ),
          RcIconButton(
            icon: _Icons.copy,
            semanticLabel: l10n.previewCopyAll,
            onPressed: ready ? () => unawaited(_copyAll()) : null,
          ),
        ],
      ),
    );
  }

  /// Poprzedni i następny slajd oraz numer bieżącego z liczbą wszystkich.
  List<Widget> _slideButtons(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final total = _slides.length;
    final number = _slide + 1;
    final counter = t.c1.copyWith(
      color: c.fontDefault,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return [
      RcIconButton(
        icon: _Icons.previousSlide,
        semanticLabel: l10n.presentationPreviousSlide,
        onPressed: _slide > 0 ? () => _goSlide(-1) : null,
      ),
      Semantics(
        container: true,
        label: l10n.presentationSlideOf(number, total),
        excludeSemantics: true,
        child: ConstrainedBox(
          constraints: BoxConstraints(minWidth: m.spacing(56)),
          // Miejsce na najdłuższy licznik i cyfry równej szerokości: przyciski za
          // licznikiem nie przesuwają się przy przewijaniu.
          child: Stack(
            alignment: Alignment.center,
            children: [
              Visibility.maintain(
                visible: false,
                child: Text(
                  l10n.presentationPosition(total, total),
                  style: counter,
                ),
              ),
              Text(
                l10n.presentationPosition(number, total),
                textAlign: TextAlign.center,
                style: counter,
              ),
            ],
          ),
        ),
      ),
      RcIconButton(
        icon: _Icons.nextSlide,
        semanticLabel: l10n.presentationNextSlide,
        onPressed: _slide < total - 1 ? () => _goSlide(1) : null,
      ),
    ];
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
    // Przyciski stoją tuż za polem, a licznik za nimi: zmiana jego długości ich nie
    // przesuwa.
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
              Semantics(
                container: true,
                liveRegion: true,
                child: Text(status, style: t.c1.copyWith(color: c.fontDefault)),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _content(BuildContext context, DocDocument document) {
    final c = RcColors.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        // Zmiana wysokości (klawiatura ekranowa, obrót): bieżące trafienie zostaje
        // widoczne.
        final height = constraints.maxHeight;
        if (_viewHeight != null && _viewHeight != height && _matchCount > 0) {
          _revealSoon();
        }
        _viewHeight = height;
        final side = constraints.maxWidth >= _sidePanelMinWidth;
        final reader = _reader(context, document);
        if (!_outlineOpen || document.outline.isEmpty) return reader;
        final panel = _OutlinePanel(
          title: _presentation
              ? context.l10n.presentationOutline
              : context.l10n.documentOutline,
          entries: _presentation
              ? _slideOutline(context, document)
              : document.outline,
          focusNode: _outlineFocus,
          onOpen: (entry) => _openOutline(entry, closePanel: !side),
          onClose: _toggleOutline,
        );
        if (!side) {
          return Stack(
            children: [
              reader,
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
            Expanded(child: reader),
          ],
        );
      },
    );
  }

  /// Spis slajdów: „3. Tytuł” albo „Slajd 3”, gdy slajd nie ma tytułu.
  List<DocOutlineEntry> _slideOutline(
    BuildContext context,
    DocDocument document,
  ) {
    final l10n = context.l10n;
    return [
      for (final entry in document.outline)
        if (document.blocks.elementAtOrNull(entry.block) case final DocSlide s)
          DocOutlineEntry(
            entry.title.isEmpty
                ? l10n.presentationOutlineUntitled(s.number)
                : l10n.presentationOutlineEntry(s.number, entry.title),
            entry.level,
            entry.block,
          )
        else
          entry,
    ];
  }

  Widget _reader(BuildContext context, DocDocument document) {
    final l10n = context.l10n;
    final media = MediaQuery.of(context);
    final scaler = _ZoomScaler(media.textScaler, _zoom);
    final count = document.blocks.length + 1;
    final anchor = _anchor.clamp(0, count - 1);
    _builtBlocks.clear();
    Widget item(int index) {
      if (index > 0) _builtBlocks.add(index - 1);
      return _item(context, document, index);
    }

    final list = CustomScrollView(
      controller: _scroll,
      center: _centerKey,
      scrollCacheExtent: const ScrollCacheExtent.viewport(1),
      slivers: [
        SliverList(
          delegate: SliverChildBuilderDelegate(
            (context, i) => item(anchor - 1 - i),
            childCount: anchor,
          ),
        ),
        SliverList(
          key: _centerKey,
          delegate: SliverChildBuilderDelegate(
            (context, i) => item(anchor + i),
            childCount: count - anchor,
          ),
        ),
      ],
    );
    return MediaQuery(
      data: media.copyWith(textScaler: scaler),
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.arrowDown): () =>
              _scrollLine(1),
          const SingleActivator(LogicalKeyboardKey.arrowUp): () =>
              _scrollLine(-1),
          const SingleActivator(LogicalKeyboardKey.pageDown): () =>
              _scrollBy(0.9),
          const SingleActivator(LogicalKeyboardKey.pageUp): () =>
              _scrollBy(-0.9),
          const SingleActivator(LogicalKeyboardKey.space): () => _scrollBy(0.9),
          const SingleActivator(LogicalKeyboardKey.space, shift: true): () =>
              _scrollBy(-0.9),
          const SingleActivator(LogicalKeyboardKey.home): _toStart,
          const SingleActivator(LogicalKeyboardKey.home, control: true):
              _toStart,
          const SingleActivator(LogicalKeyboardKey.end): _toEnd,
          const SingleActivator(LogicalKeyboardKey.end, control: true): _toEnd,
        },
        child: Focus(
          focusNode: _bodyFocus,
          child: Semantics(
            container: true,
            label: _presentation
                ? l10n.presentationContent
                : l10n.documentContent,
            child: SelectionArea(
              child: Scrollbar(controller: _scroll, child: list),
            ),
          ),
        ),
      ),
    );
  }

  Widget _item(BuildContext context, DocDocument document, int index) {
    final m = RcMetrics.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final readable = m.spacing(720) * _zoom;
        final width = math.min(constraints.maxWidth, readable);
        final inner = width - m.spacing(16) * 2;
        final child = index == 0
            ? _header(context, document)
            : DocSelectionGroup(
                // Własny stan zaznaczania dla każdego bloku: po skoku to samo miejsce
                // listy pokazuje inny blok.
                key: ValueKey(index),
                separator: '\n',
                order: _selectionOrder,
                index: index,
                child: _block(context, document, index - 1, inner),
              );
        final probed = _presentation
            ? _ItemProbe(index: index, probes: _probes, child: child)
            : child;
        return Center(
          child: SizedBox(
            width: width,
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                m.spacing(16),
                index == 0 ? m.spacing(16) : m.spacing(4),
                m.spacing(16),
                index == document.blocks.length ? m.spacing(48) : m.spacing(4),
              ),
              child: probed,
            ),
          ),
        );
      },
    );
  }

  /// Uwagi nad treścią: uproszczony układ (jedno zdanie) i to, co pominięto.
  Widget _header(BuildContext context, DocDocument document) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final p = _presentation;
    final notes = [
      if (p && kIsWeb)
        l10n.presentationLayoutNoteWeb
      else if (p)
        l10n.presentationLayoutNote
      else if (kIsWeb)
        l10n.documentLayoutNoteWeb
      else
        l10n.documentLayoutNote,
      for (final notice in DocNotice.values)
        if (document.notices.contains(notice))
          switch (notice) {
            DocNotice.trackedDeletions => l10n.documentNoticeTrackedDeletions,
            DocNotice.unsupportedImages => l10n.documentNoticeUnsupportedImages,
            DocNotice.externalImages => l10n.documentNoticeExternalImages,
            DocNotice.truncated =>
              p
                  ? l10n.presentationNoticeTruncated
                  : l10n.documentNoticeTruncated,
            DocNotice.equations => l10n.documentNoticeEquations,
            DocNotice.macros =>
              p ? l10n.presentationNoticeMacros : l10n.documentNoticeMacros,
            DocNotice.imagesOmitted => l10n.documentNoticeImagesOmitted,
          },
    ];
    return SelectionContainer.disabled(
      child: Semantics(
        container: true,
        liveRegion: true,
        child: Container(
          padding: EdgeInsets.all(m.spacing(8)),
          decoration: BoxDecoration(
            color: c.surfaceTint,
            borderRadius: BorderRadius.circular(m.radiusMedium),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: m.spacing(8),
            children: [
              Icon(
                _Icons.info,
                size: m.iconSizeSmall,
                color: c.fontSecondaryInfo,
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: m.spacing(2),
                  children: [
                    for (final note in notes)
                      Text(
                        note,
                        style: t.c1.copyWith(color: c.fontSecondaryInfo),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<DocMark> _marksOf(int block) {
    final matches = _matches;
    if (matches == null || matches.isEmpty) return const [];
    final (from, to) = matches.rangeOf(block);
    return [
      for (var i = from; i < to; i++)
        (
          paragraph: matches[i].paragraph,
          start: matches[i].start,
          length: matches[i].length,
          current: i == _current,
        ),
    ];
  }

  Widget _block(
    BuildContext context,
    DocDocument document,
    int index,
    double width,
  ) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final block = document.blocks[index];
    final base = t.p1.copyWith(color: c.fontDefault);
    final marks = _marksOf(index);
    switch (block) {
      case DocParagraph():
        final heading = block.heading;
        return Padding(
          padding: EdgeInsets.only(
            top: heading > 0 ? m.spacing(heading <= 2 ? 16 : 8) : 0,
          ),
          child: DocParagraphView(
            paragraph: block,
            base: block.preformatted
                ? runStyle(context, base, DocStyle.code)
                : base,
            context: _blockContext,
            marks: marks,
          ),
        );
      case DocTable():
        return DocTableView(
          table: block,
          context: _blockContext,
          maxWidth: width,
          marks: marks,
        );
      case DocImage():
        return Padding(
          padding: EdgeInsets.symmetric(vertical: m.spacing(4)),
          child: DocImageView(image: block, images: _images, maxWidth: width),
        );
      case DocPageBreak():
        return Padding(
          padding: EdgeInsets.symmetric(vertical: m.spacing(16)),
          child: const ExcludeSemantics(child: RcDivider()),
        );
      case DocSlide():
        return SlideHeaderView(slide: block, total: _slides.length);
      case DocSpeakerNotes():
        return SpeakerNotesView(
          notes: block,
          context: _blockContext,
          marks: marks,
        );
      case DocFrame():
        return DocFrameView(frame: block);
      case DocNote():
        final first = index == 0 || document.blocks[index - 1] is! DocNote;
        final small = t.p2.copyWith(color: c.fontDefault);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: m.spacing(2),
          children: [
            if (first) ...[
              const ExcludeSemantics(child: RcDivider()),
              Semantics(
                header: true,
                child: Text(
                  l10n.documentNotes,
                  style: t.p1b.copyWith(color: c.fontTitlesLabels),
                ),
              ),
            ],
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: m.spacing(6),
              children: [
                SelectionContainer.disabled(
                  child: Text(
                    block.label,
                    style: small.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
                Expanded(
                  child: DocSelectionGroup(
                    separator: '\n',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (var p = 0; p < block.blocks.length; p++)
                          DocParagraphView(
                            paragraph: block.blocks[p],
                            base: small,
                            context: _blockContext,
                            marks: marks,
                            paragraphIndex: p,
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ],
        );
    }
  }
}

/// Skala tekstu systemu razy powiększenie podglądu.
final class _ZoomScaler extends TextScaler {
  const _ZoomScaler(this.base, this.zoom);

  final TextScaler base;
  final double zoom;

  @override
  double scale(double fontSize) => base.scale(fontSize) * zoom;

  @override
  // Przestarzałe w API, ale wymagane przez klasę bazową.
  // ignore: deprecated_member_use
  double get textScaleFactor => base.scale(14) / 14 * zoom;

  @override
  bool operator ==(Object other) =>
      other is _ZoomScaler && other.base == base && other.zoom == zoom;

  @override
  int get hashCode => Object.hash(base, zoom);
}

/// Spis treści (nagłówki dokumentu albo spis z epub) jako lista z wcięciami. Enter albo
/// dotknięcie przewija do miejsca, Esc zamyka panel.
class _OutlinePanel extends StatelessWidget {
  const _OutlinePanel({
    required this.title,
    required this.entries,
    required this.focusNode,
    required this.onOpen,
    required this.onClose,
  });

  final String title;
  final List<DocOutlineEntry> entries;
  final FocusNode focusNode;
  final void Function(DocOutlineEntry entry) onOpen;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final top = entries.fold<int>(99, (a, e) => math.min(a, e.level));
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
                        title,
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
                  itemCount: entries.length,
                  padding: EdgeInsets.symmetric(vertical: m.spacing(4)),
                  itemBuilder: (context, index) {
                    final entry = entries[index];
                    final depth = math.min(entry.level - top, 6);
                    return RcTapTarget(
                      focusNode: index == 0 ? focusNode : null,
                      onTap: () => onOpen(entry),
                      // Cel dotyku centruje wygląd: wiersz ma wypełnić szerokość panelu.
                      builder: (context, state) => Container(
                        width: double.infinity,
                        color: state.hovered || state.focused || state.pressed
                            ? c.surfaceHover
                            : c.surfaceLight,
                        child: Padding(
                          padding: EdgeInsetsDirectional.fromSTEB(
                            m.spacing(16) + m.spacing(16) * depth,
                            m.spacing(8),
                            m.spacing(16),
                            m.spacing(8),
                          ),
                          child: Text(
                            entry.title,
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

/// Zapisuje element bloku listy, żeby po przewinięciu znaleźć blok u góry widoku
/// (bieżący slajd).
class _ItemProbe extends StatefulWidget {
  const _ItemProbe({
    required this.index,
    required this.probes,
    required this.child,
  });

  final int index;
  final Map<int, BuildContext> probes;
  final Widget child;

  @override
  State<_ItemProbe> createState() => _ItemProbeState();
}

class _ItemProbeState extends State<_ItemProbe> {
  @override
  void initState() {
    super.initState();
    widget.probes[widget.index] = context;
  }

  @override
  void didUpdateWidget(_ItemProbe old) {
    super.didUpdateWidget(old);
    if (old.index != widget.index) {
      if (identical(old.probes[old.index], context)) {
        old.probes.remove(old.index);
      }
      widget.probes[widget.index] = context;
    }
  }

  @override
  void dispose() {
    if (identical(widget.probes[widget.index], context)) {
      widget.probes.remove(widget.index);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Informacja pod treścią (region na żywo).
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
