import 'dart:async';
import 'dart:math' as math;

import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/preview/drawing/drawing_builder.dart';
import 'package:flutchat/src/preview/drawing/drawing_model.dart';
import 'package:flutchat/src/preview/drawing/drawing_painter.dart';
import 'package:flutchat/src/preview/drawing/dxf_reader.dart';
import 'package:flutchat/src/preview/drawing/dxf_tags.dart';
import 'package:flutchat/src/preview/preview_formats.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

// Ikony w jednym miejscu: później może je zastąpić font ikon Rocket.Chat.
abstract final class _Icons {
  static const fit = RcIcons.arrowExpand;
  static const zoomIn = RcIcons.plus;
  static const zoomOut = RcIcons.hBar;
  static const layers = RcIcons.stack;
  static const background = RcIcons.moon;
  static const close = RcIcons.cross;
}

/// Największy plik DXF: na web wczytywanie idzie w wątku interfejsu (w kawałkach).
const maxDrawingPreviewBytes = kIsWeb ? 16 << 20 : 64 << 20;

/// Rysunki DXF (MED-19): tekstowe i binarne, rozpoznane po treści.
final class DxfPreviewFormat extends PreviewFormat {
  const DxfPreviewFormat();

  @override
  bool matches(String extension, String? mimeType) =>
      extension == 'dxf' ||
      (extension.isEmpty &&
          const {
            'image/vnd.dxf',
            'image/x-dxf',
            'application/dxf',
            'application/x-dxf',
          }.contains(mimeType));

  @override
  int get maxBytes => maxDrawingPreviewBytes;

  @override
  bool accepts(Uint8List bytes) => looksLikeDxf(bytes);

  @override
  Widget build(BuildContext context, PreviewContent content) =>
      DrawingPreview.dxf(bytes: content.bytes, fileName: content.fileName);
}

/// Wczytywanie rysunku: w osobnym wątku (`compute`), na web w wątku interfejsu w kawałkach.
abstract final class DrawingWork {
  /// Testy widżetów podają wykonanie od razu (prawdziwy wątek nie kończy się w udawanym
  /// czasie testu).
  @visibleForTesting
  static ComputeImpl runner = compute;

  /// Praca [callback] w osobnym wątku (w testach przez [runner]).
  static Future<R> run<M, R>(ComputeCallback<M, R> callback, M message) =>
      runner(callback, message);

  static Future<Drawing> load(Uint8List bytes, {DrawingPacer? pacer}) {
    if (kIsWeb) {
      return buildDrawing(bytes, limits: DrawingLimits.web, pacer: pacer);
    }
    return runner(_load, bytes);
  }
}

Future<Drawing> _load(Uint8List bytes) => buildDrawing(bytes);

/// Skąd [DrawingPreview] bierze rysunek (DXF, DWG): wczytanie w tle albo w kawałkach.
abstract base class DrawingSource {
  const DrawingSource();

  /// Wczytuje rysunek. [pacer] przerywa pracę po zamknięciu podglądu (na web także oddaje
  /// wątek interfejsu); przerwane wczytywanie kończy się [DrawingCancelled].
  Future<Drawing> load(DrawingPacer pacer);
}

/// Rysunek z pliku DXF.
final class DxfDrawingSource extends DrawingSource {
  const DxfDrawingSource(this.bytes);

  final Uint8List bytes;

  @override
  Future<Drawing> load(DrawingPacer pacer) =>
      DrawingWork.load(bytes, pacer: pacer);
}

/// Ekran zamiast komunikatu o błędzie, gdy rysunku nie da się wczytać.
typedef DrawingFallback = Widget Function(BuildContext context, Object error);

/// Podgląd rysunku (DXF, DWG): przesuwanie (przeciąganie, strzałki), powiększanie (kółko
/// i palce względem punktu, +/-), dopasowanie (0), warstwy (L), tło (B), układy jako
/// zakładki.
class DrawingPreview extends StatefulWidget {
  const DrawingPreview({
    required this.source,
    required this.fileName,
    this.fallback,
    super.key,
  });

  /// Podgląd pliku DXF.
  DrawingPreview.dxf({
    required Uint8List bytes,
    required this.fileName,
    super.key,
  }) : source = DxfDrawingSource(bytes),
       fallback = null;

  final DrawingSource source;
  final String fileName;

  /// Co pokazać, gdy wczytanie się nie uda (np. miniatura DWG z powodem); bez niego
  /// komunikat o błędzie.
  final DrawingFallback? fallback;

  @override
  State<DrawingPreview> createState() => _DrawingPreviewState();
}

enum _Phase { loading, ready, notDxf, failed, fallback }

class _DrawingPreviewState extends State<DrawingPreview> {
  _Phase _phase = _Phase.loading;
  Object? _error;
  DrawingView? _view;
  DrawingRenderer? _renderer;
  final _pacer = DrawingPacer();
  bool _layersOpen = false;
  final _focus = FocusNode(debugLabel: 'rysunek');
  final _layersButton = FocusNode(debugLabel: 'warstwy');

  // Gest powiększania palcami.
  double _gestureScale = 1;
  Offset _gestureFocal = Offset.zero;

  @override
  void initState() {
    super.initState();
    unawaited(_start());
  }

  Future<void> _start() async {
    try {
      final drawing = await widget.source.load(_pacer);
      if (!mounted) return;
      // Tło na start jak motyw (białe płótno w ciemnym motywie razi); przycisk je zmienia.
      final dark = Theme.of(context).brightness == Brightness.dark;
      setState(() {
        _view = DrawingView(drawing, dark: dark);
        _renderer = DrawingRenderer(drawing);
        _phase = _Phase.ready;
      });
      // Strona podglądu trzyma fokus na sobie (autofocus potomka już nie zadziała): skróty
      // rysunku działają od razu, chyba że użytkownik jest już na którymś przycisku.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final primary = FocusManager.instance.primaryFocus;
        if (primary == null || _focus.ancestors.contains(primary)) {
          _focus.requestFocus();
        }
      });
    } on DrawingCancelled {
      return;
    } on Object catch (error) {
      if (!mounted) return;
      if (widget.fallback != null) {
        setState(() {
          _phase = _Phase.fallback;
          _error = error;
        });
      } else if (error is DxfFormatError) {
        setState(() => _phase = _Phase.notDxf);
      } else {
        debugPrint('Rysunek: ${error.runtimeType}');
        setState(() => _phase = _Phase.failed);
      }
    }
  }

  @override
  void dispose() {
    _pacer.cancelled = true;
    _renderer?.dispose();
    _view?.dispose();
    _focus.dispose();
    _layersButton.dispose();
    super.dispose();
  }

  void _toggleLayers() {
    setState(() => _layersOpen = !_layersOpen);
    if (!_layersOpen) _layersButton.requestFocus();
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final view = _view;
    if (view == null) return KeyEventResult.ignored;
    final key = event.logicalKey;
    final step = view.size.shortestSide * 0.15;
    void Function()? action;
    if (key == LogicalKeyboardKey.escape && _layersOpen) {
      action = _toggleLayers;
    } else if (key == LogicalKeyboardKey.add ||
        key == LogicalKeyboardKey.equal ||
        key == LogicalKeyboardKey.numpadAdd) {
      action = () => view.zoom(1.5);
    } else if (key == LogicalKeyboardKey.minus ||
        key == LogicalKeyboardKey.numpadSubtract) {
      action = () => view.zoom(1 / 1.5);
    } else if (key == LogicalKeyboardKey.digit0 ||
        key == LogicalKeyboardKey.numpad0 ||
        key == LogicalKeyboardKey.home) {
      action = view.fit;
    } else if (key == LogicalKeyboardKey.arrowLeft) {
      action = () => view.pan(Offset(step, 0));
    } else if (key == LogicalKeyboardKey.arrowRight) {
      action = () => view.pan(Offset(-step, 0));
    } else if (key == LogicalKeyboardKey.arrowUp) {
      action = () => view.pan(Offset(0, step));
    } else if (key == LogicalKeyboardKey.arrowDown) {
      action = () => view.pan(Offset(0, -step));
    } else if (key == LogicalKeyboardKey.keyL) {
      action = _toggleLayers;
    } else if (key == LogicalKeyboardKey.keyB) {
      action = () => setState(view.toggleBackground);
    } else if (key == LogicalKeyboardKey.pageDown) {
      action = () => setState(() => view.setSpace(view.space + 1));
    } else if (key == LogicalKeyboardKey.pageUp) {
      action = () => setState(() => view.setSpace(view.space - 1));
    }
    if (action == null) return KeyEventResult.ignored;
    action();
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final view = _view;
    switch (_phase) {
      case _Phase.loading:
        return _Message(text: l10n.drawingPreparing);
      case _Phase.notDxf:
        return _Message(text: l10n.previewNotText);
      case _Phase.failed:
        return _Message(text: l10n.drawingFailed, danger: true);
      case _Phase.fallback:
        return widget.fallback!(context, _error!);
      case _Phase.ready:
    }
    return Focus(
      focusNode: _focus,
      autofocus: true,
      onKeyEvent: _onKey,
      child: LayoutBuilder(
        builder: (context, constraints) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _toolbar(context, view!),
            ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: constraints.maxHeight * 0.3,
              ),
              child: SingleChildScrollView(child: _info(context, view)),
            ),
            const RcDivider(),
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _canvas(context, view),
                  if (_layersOpen)
                    PositionedDirectional(
                      top: 0,
                      bottom: 0,
                      end: 0,
                      width: math.min(
                        constraints.maxWidth,
                        RcMetrics.of(context).spacing(320),
                      ),
                      child: _LayersPanel(view: view, onClose: _toggleLayers),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _toolbar(BuildContext context, DrawingView view) {
    final l10n = context.l10n;
    final m = RcMetrics.of(context);
    final spaces = view.drawing.spaces;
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
          RcIconButton(
            icon: _Icons.fit,
            semanticLabel: l10n.drawingFit,
            onPressed: view.fit,
          ),
          RcIconButton(
            icon: _Icons.zoomIn,
            semanticLabel: l10n.drawingZoomIn,
            onPressed: () => view.zoom(1.5),
          ),
          RcIconButton(
            icon: _Icons.zoomOut,
            semanticLabel: l10n.drawingZoomOut,
            onPressed: () => view.zoom(1 / 1.5),
          ),
          RcIconButton(
            icon: _Icons.layers,
            semanticLabel: l10n.drawingLayers,
            active: _layersOpen,
            focusNode: _layersButton,
            onPressed: _toggleLayers,
          ),
          RcIconButton(
            icon: _Icons.background,
            semanticLabel: l10n.drawingDarkBackground,
            active: view.dark,
            onPressed: () => setState(view.toggleBackground),
          ),
          if (spaces.length > 1)
            for (final (i, space) in spaces.indexed)
              Semantics(
                selected: view.space == i,
                child: RcButton(
                  variant: view.space == i
                      ? RcButtonVariant.primary
                      : RcButtonVariant.secondary,
                  size: RcButtonSize.small,
                  onPressed: () => setState(() => view.setSpace(i)),
                  child: Text(_spaceName(l10n, space)),
                ),
              ),
        ],
      ),
    );
  }

  Widget _info(BuildContext context, DrawingView view) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final drawing = view.drawing;
    final notes = drawingNotes(l10n, drawing);
    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: m.spacing(12),
        vertical: m.spacing(4),
      ),
      child: Semantics(
        container: true,
        liveRegion: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: m.spacing(2),
          children: [
            Text(
              drawingSummary(l10n, drawing, view.current),
              style: t.c1.copyWith(color: c.fontSecondaryInfo),
            ),
            if (view.current.main != null)
              Text(
                l10n.drawingFarElements(l10n.drawingFit),
                style: t.c1.copyWith(color: c.fontSecondaryInfo),
              ),
            for (final note in notes)
              Text(note, style: t.c1.copyWith(color: c.fontDanger)),
          ],
        ),
      ),
    );
  }

  Widget _canvas(BuildContext context, DrawingView view) {
    final c = RcColors.of(context);
    final t = RcTypography.of(context);
    final palette = DrawingPalette(
      background: view.dark ? c.fontPureBlack : c.fontPureWhite,
      foreground: view.dark ? c.fontPureWhite : c.fontPureBlack,
      drafting: t.mono,
      sans: t.p2,
    );
    final l10n = context.l10n;
    return Semantics(
      label: drawingDescription(
        l10n,
        widget.fileName,
        view.drawing,
        view.current,
      ),
      image: true,
      child: Listener(
        onPointerSignal: (event) {
          if (event is PointerScrollEvent) {
            GestureBinding.instance.pointerSignalResolver.register(event, (
              event,
            ) {
              final scroll = event as PointerScrollEvent;
              view.zoomAt(
                scroll.localPosition,
                math.exp(-scroll.scrollDelta.dy / 240),
              );
            });
          }
        },
        child: GestureDetector(
          onScaleStart: (details) {
            _focus.requestFocus();
            _gestureScale = 1;
            _gestureFocal = details.localFocalPoint;
          },
          onScaleUpdate: (details) {
            view.pan(details.localFocalPoint - _gestureFocal);
            _gestureFocal = details.localFocalPoint;
            if (details.scale != _gestureScale && details.scale > 0) {
              view.zoomAt(
                details.localFocalPoint,
                details.scale / _gestureScale,
              );
              _gestureScale = details.scale;
            }
          },
          onDoubleTapDown: (details) => view.zoomAt(details.localPosition, 2),
          onDoubleTap: () {},
          child: MouseRegion(
            cursor: SystemMouseCursors.grab,
            child: CustomPaint(
              size: Size.infinite,
              painter: DrawingPainter(
                view,
                _renderer!,
                palette,
                pixelRatio: MediaQuery.devicePixelRatioOf(context),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Płótno rysunku: przerysowuje się na każdą zmianę widoku (bez klatek, gdy stoi).
class DrawingPainter extends CustomPainter {
  DrawingPainter(this.view, this.renderer, this.palette, {this.pixelRatio = 1})
    : super(repaint: view);

  final DrawingView view;
  final DrawingRenderer renderer;
  final DrawingPalette palette;

  /// Piksele urządzenia na piksel logiczny (ostrość tekstur kafelków).
  final double pixelRatio;

  @override
  void paint(Canvas canvas, Size size) {
    view.resize(size);
    canvas
      ..save()
      ..clipRect(Offset.zero & size);
    renderer.paint(canvas, size, view, palette, pixelRatio: pixelRatio);
    canvas.restore();
  }

  @override
  bool shouldRepaint(DrawingPainter old) =>
      old.view != view ||
      old.renderer != renderer ||
      old.pixelRatio != pixelRatio ||
      old.palette.background != palette.background ||
      old.palette.drafting != palette.drafting;
}

/// Lista warstw z włączaniem (wyłączone i zamrożone w pliku są opisane).
class _LayersPanel extends StatelessWidget {
  const _LayersPanel({required this.view, required this.onClose});

  final DrawingView view;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final layers = view.drawing.layers;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: c.surfaceLight,
        border: BorderDirectional(
          start: BorderSide(color: c.strokeLight, width: m.borderDefault),
        ),
      ),
      child: ListenableBuilder(
        listenable: view,
        builder: (context, _) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsetsDirectional.only(
                start: m.spacing(12),
                end: m.spacing(4),
                top: m.spacing(4),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(
                        l10n.drawingLayersTitle(layers.length),
                        style: t.p2b.copyWith(color: c.fontTitlesLabels),
                      ),
                    ),
                  ),
                  RcIconButton(
                    icon: _Icons.close,
                    semanticLabel: l10n.drawingLayersClose,
                    onPressed: onClose,
                  ),
                ],
              ),
            ),
            Padding(
              padding: EdgeInsets.symmetric(
                horizontal: m.spacing(12),
                vertical: m.spacing(4),
              ),
              child: Wrap(
                spacing: m.spacing(8),
                runSpacing: m.spacing(4),
                children: [
                  RcButton(
                    variant: RcButtonVariant.secondary,
                    size: RcButtonSize.small,
                    onPressed: () => view.setAllLayers(true),
                    child: Text(l10n.drawingLayersShowAll),
                  ),
                  RcButton(
                    variant: RcButtonVariant.secondary,
                    size: RcButtonSize.small,
                    onPressed: () => view.setAllLayers(false),
                    child: Text(l10n.drawingLayersHideAll),
                  ),
                ],
              ),
            ),
            const RcDivider(),
            Expanded(
              child: ListView.builder(
                padding: EdgeInsets.symmetric(vertical: m.spacing(4)),
                itemCount: layers.length,
                itemBuilder: (context, i) {
                  final layer = layers[i];
                  final state = [
                    if (layer.off) l10n.drawingLayerOff,
                    if (layer.frozen) l10n.drawingLayerFrozen,
                    l10n.drawingEntityCount(layer.count),
                  ].join(' · ');
                  return Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: m.spacing(12),
                      vertical: m.spacing(2),
                    ),
                    child: RcCheckbox(
                      value: view.shown[i],
                      onChanged: (value) => view.setLayer(i, value ?? false),
                      label: Row(
                        spacing: m.spacing(8),
                        children: [
                          SizedBox.square(
                            dimension: m.iconSizeSmall,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: layer.color == foregroundColor
                                    ? c.fontDefault
                                    : fileColor(layer.color),
                                border: Border.all(
                                  color: c.strokeMedium,
                                  width: m.borderDefault,
                                ),
                              ),
                            ),
                          ),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  layer.name.isEmpty ? '0' : layer.name,
                                  style: t.p2.copyWith(color: c.fontDefault),
                                ),
                                Text(
                                  state,
                                  style: t.c1.copyWith(
                                    color: c.fontSecondaryInfo,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.text, this.danger = false});

  final String text;
  final bool danger;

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
            style: t.p2.copyWith(color: danger ? c.fontDanger : c.fontDefault),
          ),
        ),
      ),
    );
  }
}

String _spaceName(AppLocalizations l10n, DrawingSpace space) {
  if (space.model) return l10n.drawingModel;
  return space.name.isEmpty ? l10n.drawingPaper : space.name;
}

String _number(String locale, double value) {
  final abs = value.abs();
  final digits = abs >= 1000
      ? 0
      : abs >= 100
      ? 1
      : abs >= 1
      ? 2
      : 4;
  return (NumberFormat.decimalPattern(
    locale,
  )..maximumFractionDigits = digits).format(value);
}

/// Wymiary przestrzeni z jednostką (`$INSUNITS`; na papierze jednostka wydruku układu).
String drawingSize(AppLocalizations l10n, Drawing drawing, DrawingSpace space) {
  if (space.isEmpty) return l10n.drawingEmpty;
  final w = _number(l10n.localeName, space.shownWidth);
  final h = _number(l10n.localeName, space.shownHeight);
  final unit = space.model
      ? insUnitsSymbol(drawing.units)
      : switch (space.paperUnits) {
          0 => 'in',
          1 => 'mm',
          _ => null,
        };
  return unit == null
      ? l10n.drawingSizeNoUnit(w, h)
      : l10n.drawingSizeUnit(w, h, unit);
}

/// Wiersz informacji: format, wymiary, liczba elementów i warstw.
String drawingSummary(
  AppLocalizations l10n,
  Drawing drawing,
  DrawingSpace space,
) {
  final version = acadVersionName(drawing.version) ?? drawing.version;
  return [
    if (version != null && drawing.dwg) l10n.drawingFormatDwg(version),
    if (version != null && !drawing.dwg && drawing.binary)
      l10n.drawingFormatBinary(version),
    if (version != null && !drawing.dwg && !drawing.binary)
      l10n.drawingFormat(version),
    drawingSize(l10n, drawing, space),
    l10n.drawingEntityCount(space.entityCount),
    l10n.drawingLayerCount(drawing.layers.length),
  ].join(' · ');
}

/// Opis rysunku dla czytnika ekranu.
String drawingDescription(
  AppLocalizations l10n,
  String name,
  Drawing drawing,
  DrawingSpace space,
) => l10n.drawingDescription(
  name,
  drawingSize(l10n, drawing, space),
  l10n.drawingEntityCount(space.entityCount),
  l10n.drawingLayerCount(drawing.layers.length),
);

/// Uwagi: pominięte i uproszczone elementy, plik urwany, limit, kodowanie.
List<String> drawingNotes(AppLocalizations l10n, Drawing drawing) {
  String reason(String key) => switch (key) {
    DrawingSkip.invalid => l10n.drawingSkipInvalid,
    DrawingSkip.selfInsert => l10n.drawingSkipSelfInsert,
    DrawingSkip.depth => l10n.drawingSkipDepth,
    DrawingSkip.limit => l10n.drawingSkipLimit,
    DrawingSkip.missingBlock => l10n.drawingSkipMissingBlock,
    DrawingSkip.xref => l10n.drawingSkipXref,
    DrawingSkip.splineTooLarge => l10n.drawingSkipSplineTooLarge,
    DrawingSkip.viewport => l10n.drawingSkipViewport,
    _ => key,
  };
  final skipped = drawing.skipped.entries.toList()
    ..sort((a, b) => b.value.compareTo(a.value));
  return [
    if (drawing.truncated) l10n.drawingTruncated,
    if (drawing.limited) l10n.drawingLimited,
    if (skipped.isNotEmpty)
      l10n.drawingSkipped(
        drawing.skippedCount,
        skipped.map((e) => '${e.value} × ${reason(e.key)}').join(', '),
      ),
    if (drawing.approximated[DrawingApprox.gradient] case final n?)
      l10n.drawingApproxGradient(n),
    if (drawing.approximated[DrawingApprox.patternOutline] case final n?)
      l10n.drawingApproxPattern(n),
    if (drawing.unsupportedCodepage || drawing.invalidCharacters)
      l10n.drawingEncodingProblem,
  ];
}
