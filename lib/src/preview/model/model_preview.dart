import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/preview/model/model_camera.dart';
import 'package:flutchat/src/preview/model/model_engine.dart';
import 'package:flutchat/src/preview/model/model_mesh.dart';
import 'package:flutchat/src/preview/model/model_raster.dart';
import 'package:flutchat/src/preview/model/model_reader.dart';
import 'package:flutchat/src/preview/preview_formats.dart';
import 'package:flutchat/src/room/content/file_card.dart' show fileSizeText;
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

// Ikony w jednym miejscu: później może je zastąpić font ikon Rocket.Chat.
abstract final class _Icons {
  static const view = RcIcons.cube;
  static const fit = RcIcons.arrowExpand;
  static const zoomIn = RcIcons.plus;
  static const zoomOut = RcIcons.hBar;
  // Obrót i przesunięcie w strony ekranu, także od prawej do lewej (obejmuje dwie linie):
  static const left =
      RcIcons.arrowLeft; // rc-kierunek-ok: strona ekranu, nie tekstu
  static const right = RcIcons.arrowRight;
  static const up = RcIcons.arrowUp;
  static const down = RcIcons.arrowDown;
  static const pan = RcIcons.move;
  static const edges = RcIcons.squares;
}

/// Największy plik modelu: na web czytanie idzie w wątku interfejsu.
const maxModelPreviewBytes = kIsWeb ? 32 << 20 : 128 << 20;

/// Pomiary na żywo: `--dart-define=FLUTCHAT_MODEL_STATS=true` wypisuje czasy klatek modelu
/// i każdą klatkę aplikacji (bezczynny podgląd nie powinien mieć żadnej).
const _stats = bool.fromEnvironment('FLUTCHAT_MODEL_STATS');

/// Krok obrotu klawiszem i przyciskiem (stopnie) i powiększenia.
const _rotateStep = 15.0;
const _zoomStep = 1.25;

/// Po tylu milisekundach bez ruchu rysowany jest dokładny obraz.
const _settleDelay = Duration(milliseconds: 160);

/// Modele 3D (MED-17, MED-21): STL, OBJ, PLY, 3MF i STEP po rozszerzeniu (albo typie
/// z serwera). Treść sprawdza czytnik; znane formaty binarne inne niż zip od razu odpadają.
final class ModelPreviewFormat extends PreviewFormat {
  const ModelPreviewFormat();

  @override
  bool matches(String extension, String? mimeType) =>
      modelFormatFor(extension, mimeType) != null;

  @override
  int get maxBytes => maxModelPreviewBytes;

  @override
  bool accepts(Uint8List bytes) => switch (binarySignature(bytes)) {
    null || 'zip' => true,
    _ => false,
  };

  @override
  Widget build(BuildContext context, PreviewContent content) {
    final mime = content.mimeType?.toLowerCase().split(';').first.trim();
    return ModelPreview(
      bytes: content.bytes,
      fileName: content.fileName,
      format:
          modelFormatFor(fileExtension(content.fileName), mime) ??
          ModelFormat.stl,
    );
  }
}

/// Podgląd modelu: obracanie, przesuwanie i powiększanie myszą, dotykiem i klawiaturą, gotowe
/// widoki, dopasowanie do okna, krawędzie, wymiary i liczba trójkątów. Obraz rysuje silnik
/// ([ModelEngine]) w osobnym wątku; w ruchu szybciej (uproszczony model, mniejsza
/// rozdzielczość), po zatrzymaniu dokładnie, a potem nic się nie przerysowuje.
class ModelPreview extends StatefulWidget {
  const ModelPreview({
    required this.bytes,
    required this.fileName,
    required this.format,
    super.key,
  });

  final Uint8List bytes;
  final String fileName;
  final ModelFormat format;

  /// Liczba pokazanych obrazów (testy: ile klatek narysowano).
  @visibleForTesting
  static int debugFrames = 0;

  @override
  State<ModelPreview> createState() => _ModelPreviewState();
}

class _ModelPreviewState extends State<ModelPreview> {
  late final ModelEngine _engine = ModelEngines.create();
  final _focus = FocusNode(debugLabel: 'ModelViewport');

  ModelSummary? _summary;
  ModelReadException? _problem;

  ModelCamera? _camera;

  /// Skala po dopasowaniu (100% powiększenia).
  double _fitZoom = 1;

  /// Gotowy widok, jeśli kamera go pokazuje; null po własnym obrocie.
  ModelViewPreset? _preset = ModelViewPreset.iso;

  /// Kamera dopasowana do okna i nieruszana: zmiana okna dopasowuje ją znowu.
  bool _fitted = true;
  bool _edges = true;
  bool _panMode = false;

  Size _size = Size.zero;
  double _ratio = 1;
  RasterStyle? _style;

  ui.Image? _image;
  bool _busy = false;
  bool _dirty = false;
  bool _wantMotion = false;
  Timer? _settle;

  /// Część rozdzielczości w ruchu, dobierana z czasu klatek.
  double _motionScale = 1;
  int _buttons = 0;
  double _lastScale = 1;

  @override
  void initState() {
    super.initState();
    _focus.addListener(_onFocus);
    if (_stats) SchedulerBinding.instance.addTimingsCallback(_onTimings);
    unawaited(_load());
  }

  @override
  void dispose() {
    _settle?.cancel();
    _engine.dispose();
    _focus.dispose();
    final image = _image;
    _image = null;
    // Po klatce: RawImage oddaje swoją kopię przy usuwaniu drzewa.
    if (image != null) {
      SchedulerBinding.instance.addPostFrameCallback((_) => image.dispose());
    }
    if (_stats) SchedulerBinding.instance.removeTimingsCallback(_onTimings);
    super.dispose();
  }

  void _onFocus() => setState(() {});

  void _onTimings(List<ui.FrameTiming> timings) {
    for (final t in timings) {
      debugPrint(
        'Model 3D: klatka aplikacji ${t.totalSpan.inMicroseconds / 1000} ms',
      );
    }
  }

  Future<void> _load() async {
    try {
      final summary = await _engine.load(widget.bytes, widget.format);
      if (!mounted) return;
      setState(() => _summary = summary);
      // Klawiatura od razu steruje modelem; Esc dalej zamyka podgląd.
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (mounted) _focus.requestFocus();
      });
    } on ModelReadException catch (error) {
      if (mounted) setState(() => _problem = error);
    } on Object catch (error) {
      debugPrint('Podgląd modelu: ${error.runtimeType}');
      if (mounted) {
        setState(
          () => _problem = const ModelReadException(ModelProblem.corrupted),
        );
      }
    }
  }

  // --- Kamera ---

  ModelUpAxis get _up => _summary?.upAxis ?? ModelUpAxis.z;

  ModelCamera _fit(ModelCamera camera) =>
      camera.fitted(_summary!.bounds, _up, _size.width, _size.height);

  void _setCamera(
    ModelCamera camera, {
    ModelViewPreset? preset,
    bool fitted = false,
  }) {
    setState(() {
      _camera = camera;
      _preset = preset;
      _fitted = fitted;
      if (fitted) _fitZoom = camera.zoom;
    });
    _requestFrame(motion: true);
    _settle?.cancel();
    _settle = Timer(_settleDelay, () => _requestFrame(motion: false));
  }

  void _showPreset(ModelViewPreset preset) => _setCamera(
    _fit(ModelCamera.preset(preset)),
    preset: preset,
    fitted: true,
  );

  void _fitView() => _setCamera(_fit(_camera!), preset: _preset, fitted: true);

  void _rotate(double dYaw, double dPitch) =>
      _setCamera(_camera!.rotated(dYaw, dPitch));

  void _pan(double dx, double dy) =>
      _setCamera(_camera!.panned(dx, dy), preset: _preset);

  void _zoom(double factor, [Offset? focus]) {
    final camera = _camera!;
    final limited = (camera.zoom * factor).clamp(_fitZoom / 50, _fitZoom * 200);
    final f = limited / camera.zoom;
    _setCamera(
      camera.zoomed(f, focusX: focus?.dx ?? 0, focusY: focus?.dy ?? 0),
      preset: _preset,
    );
  }

  /// Krok przesuwania klawiszem i przyciskiem: dziesiąta część okna.
  double get _panStep => math.min(_size.width, _size.height) / 10;

  /// Nowy obraz zamawia [build], gdy styl rysowania ma już nowe ustawienie.
  void _toggleEdges() => setState(() => _edges = !_edges);

  // --- Klatki ---

  void _requestFrame({required bool motion}) {
    _dirty = true;
    _wantMotion = motion;
    if (!_busy) unawaited(_renderLoop());
  }

  ModelFrameRequest? _request(bool motion) {
    final camera = _camera, style = _style;
    if (camera == null || style == null || _size.isEmpty) return null;
    final scale = _ratio * (motion ? _motionScale : 1);
    final width = (_size.width * scale).round().clamp(1, 8192);
    final height = (_size.height * scale).round().clamp(1, 8192);
    return ModelFrameRequest(
      camera: camera,
      width: width,
      height: height,
      pixelRatio: width / _size.width,
      motion: motion,
      style: style,
    );
  }

  /// Najwyżej jedna klatka naraz; z próśb w trakcie zostaje ostatnia.
  Future<void> _renderLoop() async {
    _busy = true;
    try {
      while (_dirty && mounted) {
        _dirty = false;
        final motion = _wantMotion;
        final request = _request(motion);
        if (request == null) break;
        final frame = await _engine.render(request);
        if (!mounted) return;
        if (motion) _adapt(frame.micros);
        if (_stats) {
          debugPrint(
            'Model 3D: ${motion ? 'ruch' : 'obraz'} ${frame.width}×'
            '${frame.height} ${frame.micros / 1000} ms',
          );
        }
        final image = await _decode(frame);
        if (!mounted) {
          image.dispose();
          return;
        }
        final old = _image;
        setState(() => _image = image);
        ModelPreview.debugFrames++;
        if (old != null) {
          SchedulerBinding.instance.addPostFrameCallback((_) => old.dispose());
        }
      }
    } on Object catch (error) {
      if (mounted) debugPrint('Podgląd modelu, klatka: ${error.runtimeType}');
    } finally {
      _busy = false;
    }
  }

  /// Rozdzielczość w ruchu: mniejsza, gdy klatka trwa ponad 24 ms, większa poniżej 10 ms.
  void _adapt(int micros) {
    if (micros > 24000) {
      _motionScale = math.max(0.35, _motionScale * 0.8);
    } else if (micros < 10000) {
      _motionScale = math.min(1, _motionScale * 1.15);
    }
  }

  Future<ui.Image> _decode(ModelFrame frame) {
    final done = Completer<ui.Image>();
    ui.decodeImageFromPixels(
      frame.pixels,
      frame.width,
      frame.height,
      ui.PixelFormat.rgba8888,
      done.complete,
    );
    return done.future;
  }

  // --- Wejście ---

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent || _camera == null) return KeyEventResult.ignored;
    final key = event.logicalKey;
    final shift = HardwareKeyboard.instance.isShiftPressed;
    final pan = shift || _panMode;
    final step = _panStep;
    if (key == LogicalKeyboardKey.arrowLeft) {
      pan ? _pan(-step, 0) : _rotate(-_rotateStep, 0);
    } else if (key == LogicalKeyboardKey.arrowRight) {
      pan ? _pan(step, 0) : _rotate(_rotateStep, 0);
    } else if (key == LogicalKeyboardKey.arrowUp) {
      pan ? _pan(0, -step) : _rotate(0, -_rotateStep);
    } else if (key == LogicalKeyboardKey.arrowDown) {
      pan ? _pan(0, step) : _rotate(0, _rotateStep);
    } else if (key == LogicalKeyboardKey.equal ||
        key == LogicalKeyboardKey.add ||
        key == LogicalKeyboardKey.numpadAdd) {
      _zoom(_zoomStep);
    } else if (key == LogicalKeyboardKey.minus ||
        key == LogicalKeyboardKey.numpadSubtract) {
      _zoom(1 / _zoomStep);
    } else if (key == LogicalKeyboardKey.digit0 ||
        key == LogicalKeyboardKey.numpad0 ||
        key == LogicalKeyboardKey.home) {
      _fitView();
    } else if (_presetKeys[key] case final preset?) {
      _showPreset(preset);
    } else if (key == LogicalKeyboardKey.keyE && event is KeyDownEvent) {
      _toggleEdges();
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  static final _presetKeys = {
    LogicalKeyboardKey.digit1: ModelViewPreset.front,
    LogicalKeyboardKey.numpad1: ModelViewPreset.front,
    LogicalKeyboardKey.digit2: ModelViewPreset.top,
    LogicalKeyboardKey.numpad2: ModelViewPreset.top,
    LogicalKeyboardKey.digit3: ModelViewPreset.side,
    LogicalKeyboardKey.numpad3: ModelViewPreset.side,
    LogicalKeyboardKey.digit4: ModelViewPreset.iso,
    LogicalKeyboardKey.numpad4: ModelViewPreset.iso,
  };

  /// Punkt względem środka okna.
  Offset _fromCenter(Offset local) =>
      local - Offset(_size.width / 2, _size.height / 2);

  void _onPointerDown(PointerDownEvent event) {
    _buttons = event.buttons;
    if (event.kind == PointerDeviceKind.mouse &&
        event.buttons & kSecondaryMouseButton != 0) {
      // Prawy przycisk przesuwa model: na web bez menu przeglądarki.
      RcBrowserContextMenu.suppressFor(event);
    }
    _focus.requestFocus();
  }

  void _onPointerSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent || _camera == null) return;
    GestureBinding.instance.pointerSignalResolver.register(event, (event) {
      final scroll = event as PointerScrollEvent;
      _zoom(
        math.pow(2, -scroll.scrollDelta.dy / 300).toDouble(),
        _fromCenter(scroll.localPosition),
      );
    });
  }

  void _onScaleUpdate(ScaleUpdateDetails details) {
    if (_camera == null) return;
    final delta = details.focalPointDelta;
    if (details.pointerCount >= 2) {
      // Dwa palce albo gładzik: przesunięcie i szczypanie naraz.
      final factor = details.scale / _lastScale;
      _lastScale = details.scale;
      final moved = _camera!.panned(delta.dx, delta.dy);
      final focus = _fromCenter(details.localFocalPoint);
      final limited = (moved.zoom * factor).clamp(
        _fitZoom / 50,
        _fitZoom * 200,
      );
      _setCamera(
        moved.zoomed(limited / moved.zoom, focusX: focus.dx, focusY: focus.dy),
        preset: _preset,
      );
      return;
    }
    final pan =
        _panMode ||
        HardwareKeyboard.instance.isShiftPressed ||
        _buttons & (kSecondaryMouseButton | kMiddleMouseButton) != 0;
    if (pan) {
      _pan(delta.dx, delta.dy);
    } else {
      _rotate(delta.dx * 0.5, delta.dy * 0.5);
    }
  }

  // --- Widok ---

  String _length(double value) {
    final digits = value <= 0
        ? 0
        : (3 - (math.log(value) / math.ln10).floor()).clamp(0, 6);
    final format = NumberFormat.decimalPattern(context.l10n.localeName)
      ..minimumFractionDigits = 0
      ..maximumFractionDigits = digits;
    return format.format(value);
  }

  String _dimensions(ModelSummary s) {
    final l10n = context.l10n;
    final b = s.bounds;
    final x = _length(b[3] - b[0]);
    final y = _length(b[4] - b[1]);
    final z = _length(b[5] - b[2]);
    final unit = s.unit;
    if (unit == null) {
      return '${l10n.model3dDimensions(x, y, z)} '
          '(${l10n.model3dNoUnit(widget.format.label)})';
    }
    return l10n.model3dDimensionsUnit(x, y, z, l10n.model3dUnit(unit.name));
  }

  String _presetName(ModelViewPreset? preset) {
    final l10n = context.l10n;
    return switch (preset) {
      ModelViewPreset.front => l10n.model3dViewFront,
      ModelViewPreset.top => l10n.model3dViewTop,
      ModelViewPreset.side => l10n.model3dViewSide,
      ModelViewPreset.iso => l10n.model3dViewIso,
      null => l10n.model3dViewCustom,
    };
  }

  String _problemText(ModelReadException problem) {
    final l10n = context.l10n;
    return switch (problem.problem) {
      ModelProblem.corrupted => l10n.model3dCorrupted,
      ModelProblem.empty => l10n.model3dEmpty,
      ModelProblem.componentCycle => l10n.model3dCycle,
      ModelProblem.tooManyTriangles => l10n.model3dTooMany(
        NumberFormat.decimalPattern(l10n.localeName)
            .format(problem.limit ?? modelLimits.maxTriangles),
      ),
      ModelProblem.tooLargeUnpacked => l10n.model3dTooLargeUnpacked(
        fileSizeText(l10n.localeName, problem.size ?? 0),
        fileSizeText(l10n.localeName, problem.limit ?? modelLimits.maxUnpacked),
      ),
      ModelProblem.tooComplex => l10n.model3dTooComplex,
      ModelProblem.noSolids => l10n.model3dNoSolids,
      ModelProblem.unsupportedGeometry => l10n.model3dUnsupportedGeometry,
    };
  }

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final problem = _problem;
    if (problem != null) {
      return _Message(text: _problemText(problem), danger: true);
    }
    final summary = _summary;
    if (summary == null) return _Message(text: context.l10n.model3dPreparing);
    final style = RasterStyle(
      background: c.surfaceTint.toARGB32(),
      surface: c.primary.background.toARGB32(),
      edge: c.fontDefault.toARGB32(),
      edges: _edges,
    );
    final old = _style;
    _style = style;
    if (old != null &&
        (old.background != style.background ||
            old.surface != style.surface ||
            old.edge != style.edge ||
            old.edges != style.edges)) {
      // Inny motyw albo krawędzie: nowy obraz po tej klatce.
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (mounted) _requestFrame(motion: false);
      });
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _toolbar(context, summary),
        Expanded(child: _viewport(context, summary)),
      ],
    );
  }

  Widget _toolbar(BuildContext context, ModelSummary summary) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final pan = _panMode;
    final step = _panStep;
    // Model niepełny (bryły STEP): uwaga wyróżniona, żeby nie wyglądał na cały.
    final warnings = [
      if (summary.interrupted) l10n.model3dInterrupted,
      if (summary.limited) l10n.model3dLimited,
      if (summary.skippedFaces > 0)
        l10n.model3dSkippedFaces(
          summary.skippedFaces,
          NumberFormat.decimalPattern(l10n.localeName).format(summary.faces),
        ),
    ];
    final notes = [
      if (summary.truncated) l10n.model3dTruncated,
      if (summary.skipped > 0) l10n.model3dSkipped(summary.skipped),
      if (summary.simplified) l10n.model3dSimplified,
    ];
    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: m.spacing(8),
        vertical: m.spacing(4),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: m.spacing(4),
        children: [
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: m.spacing(4),
            runSpacing: m.spacing(4),
            children: [
              Builder(
                builder: (button) => RcIconButton(
                  icon: _Icons.view,
                  semanticLabel: l10n.model3dView,
                  onPressed: () => unawaited(_chooseView(button)),
                ),
              ),
              RcIconButton(
                icon: _Icons.fit,
                semanticLabel: l10n.model3dFit,
                onPressed: _fitView,
              ),
              RcIconButton(
                icon: _Icons.zoomIn,
                semanticLabel: l10n.model3dZoomIn,
                onPressed: () => _zoom(_zoomStep),
              ),
              RcIconButton(
                icon: _Icons.zoomOut,
                semanticLabel: l10n.model3dZoomOut,
                onPressed: () => _zoom(1 / _zoomStep),
              ),
              RcIconButton(
                icon: _Icons.left,
                semanticLabel: pan
                    ? l10n.model3dPanLeft
                    : l10n.model3dRotateLeft,
                onPressed: () =>
                    pan ? _pan(-step, 0) : _rotate(-_rotateStep, 0),
              ),
              RcIconButton(
                icon: _Icons.right,
                semanticLabel: pan
                    ? l10n.model3dPanRight
                    : l10n.model3dRotateRight,
                onPressed: () => pan ? _pan(step, 0) : _rotate(_rotateStep, 0),
              ),
              RcIconButton(
                icon: _Icons.up,
                semanticLabel: pan ? l10n.model3dPanUp : l10n.model3dRotateUp,
                onPressed: () =>
                    pan ? _pan(0, -step) : _rotate(0, -_rotateStep),
              ),
              RcIconButton(
                icon: _Icons.down,
                semanticLabel: pan
                    ? l10n.model3dPanDown
                    : l10n.model3dRotateDown,
                onPressed: () => pan ? _pan(0, step) : _rotate(0, _rotateStep),
              ),
              RcIconButton(
                icon: _Icons.pan,
                semanticLabel: l10n.model3dPanMode,
                active: pan,
                onPressed: () => setState(() => _panMode = !_panMode),
              ),
              RcIconButton(
                icon: _Icons.edges,
                semanticLabel: l10n.model3dEdges,
                active: _edges,
                onPressed: _toggleEdges,
              ),
              Text(
                '${_dimensions(summary)} · '
                '${l10n.model3dTriangles(summary.triangles)}',
                style: t.c1.copyWith(color: c.fontSecondaryInfo),
              ),
            ],
          ),
          if (warnings.isNotEmpty)
            Semantics(
              container: true,
              liveRegion: true,
              child: Text(
                warnings.join(' '),
                style: t.c1.copyWith(color: c.fontDanger),
              ),
            ),
          if (notes.isNotEmpty)
            Semantics(
              container: true,
              liveRegion: true,
              child: Text(
                notes.join(' '),
                style: t.c1.copyWith(color: c.fontSecondaryInfo),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _chooseView(BuildContext button) async {
    final l10n = context.l10n;
    final box = button.findRenderObject() as RenderBox?;
    final anchor = box == null
        ? null
        : box.localToGlobal(Offset.zero) & box.size;
    final choice = await showRcMenu<ModelViewPreset>(
      context: button,
      anchorRect: anchor,
      semanticLabel: l10n.model3dView,
      sections: [
        RcMenuSection(
          items: [
            for (final preset in ModelViewPreset.values)
              RcMenuItem(
                value: preset,
                label: _presetName(preset),
                selected: preset == _preset,
              ),
          ],
        ),
      ],
    );
    if (choice != null && mounted) {
      _showPreset(choice);
      _focus.requestFocus();
    }
  }

  Widget _viewport(BuildContext context, ModelSummary summary) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final ratio = MediaQuery.devicePixelRatioOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        if (size != _size || ratio != _ratio) {
          _size = size;
          _ratio = ratio;
          final camera = _camera;
          if (!size.isEmpty) {
            if (camera == null || _fitted) {
              _camera = _fit(camera ?? ModelCamera.preset(_preset!));
              _fitZoom = _camera!.zoom;
            }
            SchedulerBinding.instance.addPostFrameCallback((_) {
              if (!mounted) return;
              _requestFrame(motion: true);
              _settle?.cancel();
              _settle = Timer(_settleDelay, () => _requestFrame(motion: false));
            });
          }
        }
        final camera = _camera;
        final percent = camera == null
            ? 100
            : (camera.zoom / _fitZoom * 100).round();
        return Focus(
          focusNode: _focus,
          onKeyEvent: _onKey,
          child: Semantics(
            container: true,
            image: true,
            focusable: true,
            focused: _focus.hasFocus,
            label: l10n.model3dDescription(
              widget.fileName,
              _dimensions(summary),
              l10n.model3dTriangles(summary.triangles),
            ),
            value: l10n.model3dViewValue(_presetName(_preset), percent),
            hint: l10n.model3dHint,
            child: Listener(
              onPointerDown: _onPointerDown,
              onPointerSignal: _onPointerSignal,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onScaleStart: (_) => _lastScale = 1,
                onScaleUpdate: _onScaleUpdate,
                child: RepaintBoundary(
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      ColoredBox(color: c.surfaceTint),
                      if (_image case final image?)
                        RawImage(image: image, fit: BoxFit.fill),
                      if (_focus.hasFocus)
                        IgnorePointer(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              border: Border.all(
                                color: c.strokeHighlight,
                                width: m.focusRingWidth,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Komunikat zamiast modelu (region na żywo).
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
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: m.spacing(480)),
          child: Semantics(
            container: true,
            liveRegion: true,
            child: Text(
              text,
              textAlign: TextAlign.center,
              style: t.p2.copyWith(
                color: danger ? c.fontDanger : c.fontDefault,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
