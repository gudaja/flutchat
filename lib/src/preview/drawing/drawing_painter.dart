import 'dart:async';
import 'dart:collection';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutchat/src/preview/drawing/drawing_curves.dart';
import 'package:flutchat/src/preview/drawing/drawing_model.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

/// Kolor zapisany w pliku rysunku (RGB, bez przezroczystości).
Color fileColor(int rgb) =>
    // dart format off
    Color(0xFF000000 | rgb); // rc-token-ok: kolor zapisany w pliku rysunku
    // dart format on

/// Kolory i kroje do rysowania (z motywu, bez stałych w kodzie).
@immutable
final class DrawingPalette {
  const DrawingPalette({
    required this.background,
    required this.foreground,
    required this.drafting,
    required this.sans,
  });

  final Color background;

  /// Kolor 7 na tym tle.
  final Color foreground;

  /// Krój zastępujący SHX (kreślarski) i zwykły (TrueType).
  final TextStyle drafting;
  final TextStyle sans;

  /// Najmniejszy kontrast linii z tłem (WCAG 1.4.11, elementy graficzne).
  static const minContrast = 3.0;

  /// Kolor z pliku na tym tle. Zbyt bliski tłu (niebieski na ciemnym, żółty na białym)
  /// jest przesuwany w stronę [foreground], aż osiągnie [minContrast].
  Color colorOf(int rgb) {
    if (rgb == foregroundColor) return foreground;
    final color = fileColor(rgb);
    if (contrast(color, background) >= minContrast) return color;
    for (var t = 0.1; t < 1; t += 0.1) {
      final mixed = Color.lerp(color, foreground, t)!;
      if (contrast(mixed, background) >= minContrast) return mixed;
    }
    return foreground;
  }

  /// Stosunek kontrastu WCAG dwóch kolorów.
  static double contrast(Color a, Color b) {
    final la = a.computeLuminance(), lb = b.computeLuminance();
    return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
  }
}

/// Stan widoku: przestrzeń, środek i skala, widoczne warstwy, tło.
class DrawingView extends ChangeNotifier {
  DrawingView(this.drawing, {this.dark = false})
    : shown = [for (final l in drawing.layers) l.initiallyShown];

  final Drawing drawing;
  final List<bool> shown;
  bool dark;
  int space = 0;

  /// Punkt przestrzeni (względem jej początku) w środku widoku.
  double cx = 0, cy = 0;

  /// Piksele na jednostkę rysunku.
  double scale = 1;
  Size size = Size.zero;
  bool _fitted = false;

  /// Zmienia się, gdy kolory albo widoczność warstw wymagają przerysowania kafelków.
  int styleVersion = 0;

  DrawingSpace get current => drawing.spaces[space];

  void resize(Size value) {
    if (value == size) return;
    size = value;
    if (!_fitted && !value.isEmpty) {
      _fitted = true;
      fit(notify: false);
    }
  }

  /// Rysunek w oknie. Gdy pojedyncze elementy leżą daleko od reszty
  /// ([DrawingSpace.main]), najpierw główna część, a kolejne dopasowanie z tego miejsca
  /// pokazuje całość.
  void fit({bool notify = true}) {
    final s = current;
    if (s.isEmpty || size.isEmpty) {
      cx = cy = 0;
      scale = 1;
    } else {
      final before = (cx, cy, scale);
      final main = s.main;
      _fitTo(main ?? s.bounds);
      if (notify && main != null && before == (cx, cy, scale)) {
        _fitTo(s.bounds);
      }
    }
    if (notify) notifyListeners();
  }

  void _fitTo(Float64List b) {
    cx = (b[0] + b[2]) / 2;
    cy = (b[1] + b[3]) / 2;
    final w = b[2] - b[0], h = b[3] - b[1];
    final sx = w > 0 ? size.width / w : double.infinity;
    final sy = h > 0 ? size.height / h : double.infinity;
    final fitScale = math.min(sx, sy);
    scale = fitScale.isFinite ? fitScale * 0.92 : 1;
  }

  double _scaleFor(double extent) => current.isEmpty || size.isEmpty
      ? 1
      : extent > 0
      ? math.min(size.width, size.height) / extent
      : 1;

  double get minScale =>
      _scaleFor(math.max(current.width, current.height)) / 50;
  double get maxScale =>
      _scaleFor(math.max(current.shownWidth, current.shownHeight)) * 1e6;

  /// Powiększenie o [factor] względem punktu ekranu [focal].
  void zoomAt(Offset focal, double factor) {
    final next = (scale * factor).clamp(minScale, maxScale);
    if (next == scale || !next.isFinite) return;
    final (wx, wy) = toWorld(focal);
    scale = next;
    // Punkt pod kursorem zostaje na miejscu.
    cx = wx - (focal.dx - size.width / 2) / scale;
    cy = wy + (focal.dy - size.height / 2) / scale;
    notifyListeners();
  }

  void zoom(double factor) => zoomAt(size.center(Offset.zero), factor);

  void pan(Offset delta) {
    if (delta == Offset.zero) return;
    cx -= delta.dx / scale;
    cy += delta.dy / scale;
    notifyListeners();
  }

  (double, double) toWorld(Offset p) => (
    cx + (p.dx - size.width / 2) / scale,
    cy - (p.dy - size.height / 2) / scale,
  );

  void setLayer(int index, bool value) {
    if (shown[index] == value) return;
    shown[index] = value;
    styleVersion++;
    notifyListeners();
  }

  void setAllLayers(bool value) {
    for (var i = 0; i < shown.length; i++) {
      shown[i] = value;
    }
    styleVersion++;
    notifyListeners();
  }

  void toggleBackground() {
    dark = !dark;
    styleVersion++;
    notifyListeners();
  }

  void setSpace(int index) {
    if (index == space || index < 0 || index >= drawing.spaces.length) return;
    space = index;
    fit(notify: false);
    notifyListeners();
  }

  /// Prośba o następną klatkę (dokończenie kafelków po przekroczeniu budżetu).
  void requestFrame() => notifyListeners();
}

/// Obraz kafelka dla poziomu powiększenia.
final class _Picture {
  _Picture(
    this.bucket,
    this.version,
    this.region,
    this.pixelScale, {
    this.picture,
    this.image,
    this.originX = 0,
    this.originY = 0,
  });

  /// Obraz wektorowy (rasteryzowany w każdej klatce) albo tekstura (tylko kopiowana).
  final ui.Picture? picture;
  final ui.Image? image;
  final int bucket;
  final int version;

  /// Piksele na jednostkę rysunku, przy których powstał.
  final double pixelScale;

  /// Lewy górny róg tekstury we współrzędnych kafelka.
  final double originX, originY;

  /// Fragment (x0, y0, x1, y1 względem kafelka), dla którego obraz jest pełny; null: cały.
  final (double, double, double, double)? region;

  int get bytes => image == null ? 0 : image!.width * image!.height * 4;

  void dispose() {
    picture?.dispose();
    image?.dispose();
  }
}

final class _TextLayout {
  _TextLayout(
    this.paragraph,
    this.version,
    this.width,
    this.height,
    this.baseline,
  );
  final ui.Paragraph paragraph;
  final int version;
  final double width, height, baseline;
}

/// Wysokość wersalików względem rozmiaru kroju (Inter, kroje mono: około 0,72).
const _capRatio = 0.72;

/// Rozmiar kroju przy układaniu tekstu (potem skalowany do wysokości z rysunku).
const _layoutFont = 64.0;

/// Tolerancja przybliżania krzywych w pikselach.
const _tolerancePx = 0.3;

/// Kafelek do tylu pikseli dostaje teksturę w całości; większy tylko okolic widoku
/// (do [_maxImagePx]), a jeszcze większy obraz wektorowy okolic widoku.
const _tileImagePx = 2048.0, _maxImagePx = 4096.0;

/// Margines tekstury w pikselach (połowa najgrubszej linii i wygładzanie krawędzi).
const _imagePad = 6.0;

/// Pamięć tekstur kafelków (LRU).
const _maxImageBytes = kIsWeb ? 96 << 20 : 128 << 20;

/// Wierzchołki nowych tekstur w jednej klatce (rasteryzacja idzie w wątku rastra, poza
/// pomiarem czasu budowania).
const _rasterBudget = 15000;

/// Piksele nowych tekstur w jednej klatce (rasteryzacja bez GPU kosztuje od powierzchni).
const _rasterPixels = 3e6;

/// Po zmianie skali: po tylu milisekundach spokoju tekstury powstają w dokładnej skali.
const _refineDelay = Duration(milliseconds: 150);

final _imagePaint = Paint()..filterQuality = FilterQuality.low;

/// Rysuje kafelki z obrazów zapamiętanych dla poziomu powiększenia (co pół oktawy) i wersji
/// kolorów; przesuwanie tylko przestawia obrazy. Brakujące obrazy powstają w budżecie
/// czasu na klatkę, a reszta w następnych klatkach. Po wszystkim nie ma już klatek.
final class DrawingRenderer {
  DrawingRenderer(this.drawing) {
    live++;
  }

  /// Renderery jeszcze niezwolnione (testy: zamknięcie podglądu zwalnia pamięć).
  @visibleForTesting
  static int live = 0;

  final Drawing drawing;
  final _pictures = <DrawingTile, List<_Picture>>{};
  final _order = <DrawingTile, bool>{};
  int _imageBytes = 0;
  int _work = 0;
  double _workPixels = 0;
  double _lastScale = double.nan;
  bool _refining = false;
  bool _staleScale = false;
  Timer? _refine;
  final _paths = Expando<ui.Path>();
  final _texts = LinkedHashMap<DrawingText, _TextLayout>.identity();
  bool _disposed = false;

  /// Piksele urządzenia na piksel logiczny (tekstury powstają w pikselach urządzenia).
  double _ratio = 1;

  /// Budżet tworzenia obrazów w jednej klatce.
  @visibleForTesting
  static Duration frameBudget = const Duration(milliseconds: 10);

  /// Statystyka ostatniej klatki (testy, pomiary).
  int lastBuilt = 0;
  int lastDrawn = 0;
  int lastPending = 0;

  static const _maxPictures = 768;
  static const _maxTexts = 6000;

  /// Zapamiętane obrazy kafelków i ułożone teksty.
  int get cached =>
      _pictures.values.fold(0, (a, l) => a + l.length) + _texts.length;

  /// Pamięć tekstur kafelków w bajtach.
  int get imageBytes => _imageBytes;

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    live--;
    _refine?.cancel();
    for (final list in _pictures.values) {
      for (final p in list) {
        p.dispose();
      }
    }
    _pictures.clear();
    _imageBytes = 0;
    _order.clear();
    for (final t in _texts.values) {
      t.paragraph.dispose();
    }
    _texts.clear();
  }

  void paint(
    Canvas canvas,
    Size size,
    DrawingView view,
    DrawingPalette palette, {
    double pixelRatio = 1,
  }) {
    canvas.drawRect(Offset.zero & size, Paint()..color = palette.background);
    if (_disposed) return;
    _ratio = pixelRatio > 0 && pixelRatio.isFinite ? pixelRatio : 1;
    final watch = Stopwatch()..start();
    lastBuilt = lastDrawn = lastPending = 0;
    _work = 0;
    _workPixels = 0;
    final space = view.current;
    final s = view.scale;
    // Skala stoi (przesuwanie, dokończenie kafelków): tekstury w dokładnej skali. W trakcie
    // powiększania wystarczą tekstury z tego samego przedziału skali, a po chwili spokoju
    // jedna klatka je dopracowuje.
    _refining = s == _lastScale;
    _lastScale = s;
    // Świat (względem początku przestrzeni) → ekran: x' = (x - cx)s + w/2, y' = h/2 - (y - cy)s.
    final affine = (
      s,
      0.0,
      0.0,
      -s,
      size.width / 2 - view.cx * s,
      size.height / 2 + view.cy * s,
    );
    final visible = _inverseRect(affine, Offset.zero & size);
    _drawSpace(canvas, space, affine, visible, s, view, palette, watch);
    if (!space.model && drawing.spaces.first.tiles.isNotEmpty) {
      final model = drawing.spaces.first;
      for (final vp in space.viewports) {
        // Rzutnia: model → papier → ekran.
        final c = math.cos(vp.twist), sn = math.sin(vp.twist);
        final k = vp.scale;
        // papier = środek + k·R·(model - środek widoku)
        final pa = k * c, pb = k * sn, pc = -k * sn, pd = k * c;
        final pe = vp.cx - (pa * vp.modelX + pc * vp.modelY);
        final pf = vp.cy - (pb * vp.modelX + pd * vp.modelY);
        final m = _compose(affine, (pa, pb, pc, pd, pe, pf));
        final clip = Rect.fromCenter(
          center: _apply(affine, vp.cx, vp.cy),
          width: vp.width * s,
          height: vp.height * s,
        ).intersect(Offset.zero & size);
        if (clip.isEmpty) continue;
        canvas
          ..save()
          ..clipRect(clip);
        _drawSpace(
          canvas,
          model,
          m,
          _inverseRect(m, clip),
          s * k,
          view,
          palette,
          watch,
        );
        canvas.restore();
      }
    }
    _trim();
    final stale = _staleScale;
    _staleScale = false;
    _refine?.cancel();
    if (stale && lastPending == 0) {
      _refine = Timer(_refineDelay, () {
        if (!_disposed) view.requestFrame();
      });
    }
    if (lastPending > 0 && !_disposed) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (!_disposed) view.requestFrame();
      });
    }
  }

  void _drawSpace(
    Canvas canvas,
    DrawingSpace space,
    (double, double, double, double, double, double) affine,
    Rect visible,
    double scale,
    DrawingView view,
    DrawingPalette palette,
    Stopwatch watch,
  ) {
    final bucket = (math.log(scale) / math.ln2 * 2).floor();
    // Wektorowo: skala górnej granicy przedziału (błąd przybliżenia nie przekracza
    // tolerancji). Tekstura: dokładna skala tej klatki.
    final bucketScale = math.pow(2, (bucket + 1) / 2).toDouble();
    final version = view.styleVersion;
    // Piksele tekstury na jednostkę rysunku.
    final k = scale * _ratio;
    for (final tile in space.tiles) {
      final b = tile.bounds;
      if (b[2] < visible.left ||
          b[0] > visible.right ||
          b[3] < visible.top ||
          b[1] > visible.bottom) {
        continue;
      }
      // Kafelek i jego widoczna część we współrzędnych kafelka (obraz okolic widoku jest
      // przycięty do kafelka, więc i widok, z którym się go porównuje).
      final whole = (
        b[0] - tile.ox,
        b[1] - tile.oy,
        b[2] - tile.ox,
        b[3] - tile.oy,
      );
      final local = (
        math.max(visible.left - tile.ox, whole.$1),
        math.max(visible.top - tile.oy, whole.$2),
        math.min(visible.right - tile.ox, whole.$3),
        math.min(visible.bottom - tile.oy, whole.$4),
      );
      final margin = (visible.width / 2, visible.height / 2);
      final pixels = _pixels(whole, local, margin, k);
      var picture = _find(tile, bucket, version, local, k);
      // W trakcie zmiany skali wystarczy tekstura z bliskiej skali (do ×4), która pokrywa
      // widok: nowe powstają dopiero po chwili spokoju.
      if (picture == null && !_refining) {
        picture = _near(tile, version, local, k);
      }
      if (picture != null &&
          _refining &&
          picture.image != null &&
          picture.pixelScale != k) {
        // Skala stoi, a tekstura jest z innej: dokładna, gdy starczy budżetu.
        if (!_canBuild(tile, watch, pixels)) {
          lastPending++;
        } else {
          picture = null;
        }
      }
      if (picture == null) {
        if (_canBuild(tile, watch, pixels)) {
          picture = _build(
            tile,
            bucket,
            bucketScale,
            scale,
            k,
            version,
            local,
            whole,
            margin,
            view,
            palette,
          );
          _store(tile, picture);
          lastBuilt++;
          _work += tile.vertices;
          _workPixels += pixels;
        } else {
          lastPending++;
          picture = _stale(tile, version);
          if (picture == null) continue;
        }
      }
      if (picture.image != null && picture.pixelScale != k) {
        _staleScale = true;
      }
      final image = picture.image;
      if (image != null &&
          picture.pixelScale == k &&
          affine.$2 == 0 &&
          affine.$3 == 0 &&
          affine.$1 == scale &&
          affine.$4 == -scale) {
        // Skala tekstury zgadza się z ekranem: piksel w piksel, wyrównane do siatki pikseli
        // urządzenia (bez rozmycia przez filtrowanie).
        final (px, py) = _apply(
          affine,
          tile.ox + picture.originX,
          tile.oy + picture.originY,
        ).toPair();
        final t = canvas.getTransform();
        final dx = t[12] * _ratio, dy = t[13] * _ratio;
        final x = ((px * _ratio + dx).roundToDouble() - dx) / _ratio;
        final y = ((py * _ratio + dy).roundToDouble() - dy) / _ratio;
        canvas
          ..save()
          ..translate(x, y)
          ..scale(1 / _ratio)
          ..drawImage(image, Offset.zero, _imagePaint)
          ..restore();
        lastDrawn++;
        continue;
      }
      final (sx, sy) = _apply(affine, tile.ox, tile.oy).toPair();
      final m = Float64List(16)
        ..[0] = affine.$1
        ..[1] = affine.$2
        ..[4] = affine.$3
        ..[5] = affine.$4
        ..[10] = 1
        ..[12] = sx
        ..[13] = sy
        ..[15] = 1;
      canvas
        ..save()
        ..transform(m);
      if (image != null) {
        // Piksel tekstury (px, py) to punkt kafelka (x0 + px/k, y1 - py/k).
        canvas
          ..translate(picture.originX, picture.originY)
          ..scale(1 / picture.pixelScale, -1 / picture.pixelScale)
          ..drawImage(image, Offset.zero, _imagePaint);
      } else {
        canvas.drawPicture(picture.picture!);
      }
      canvas.restore();
      lastDrawn++;
    }
  }

  bool _canBuild(DrawingTile tile, Stopwatch watch, double pixels) =>
      lastBuilt == 0 ||
      (watch.elapsed < frameBudget &&
          _work + tile.vertices <= _rasterBudget &&
          _workPixels + pixels <= _rasterPixels);

  /// Przybliżona powierzchnia tekstury kafelka (cały albo okolice widoku).
  double _pixels(
    (double, double, double, double) whole,
    (double, double, double, double) local,
    (double, double) margin,
    double scale,
  ) {
    final w = math.min(
      whole.$3 - whole.$1,
      local.$3 - local.$1 + 2 * margin.$1,
    );
    final h = math.min(
      whole.$4 - whole.$2,
      local.$4 - local.$2 + 2 * margin.$2,
    );
    return math.max(0, w) * math.max(0, h) * scale * scale;
  }

  /// Tekstura z bliskiej skali pokrywająca widok (w trakcie powiększania).
  _Picture? _near(
    DrawingTile tile,
    int version,
    (double, double, double, double) view,
    double scale,
  ) {
    final list = _pictures[tile];
    if (list == null) return null;
    _Picture? best;
    for (final p in list) {
      if (p.version != version || p.image == null) continue;
      final ratio = p.pixelScale / scale;
      if (ratio < 0.25 || ratio > 4) continue;
      final r = p.region;
      if (r != null &&
          !(view.$1 >= r.$1 &&
              view.$2 >= r.$2 &&
              view.$3 <= r.$3 &&
              view.$4 <= r.$4)) {
        continue;
      }
      if (best == null ||
          math.log(ratio).abs() < math.log(best.pixelScale / scale).abs()) {
        best = p;
      }
    }
    if (best != null) {
      _order.remove(tile);
      _order[tile] = true;
    }
    return best;
  }

  /// Tekstura kafelka (całego albo okolic widoku) w skali [scale]; obraz wektorowy, gdy
  /// nawet okolice widoku są za duże na teksturę.
  _Picture _build(
    DrawingTile tile,
    int bucket,
    double bucketScale,
    double scale,
    double k,
    int version,
    (double, double, double, double) local,
    (double, double, double, double) whole,
    (double, double) margin,
    DrawingView view,
    DrawingPalette palette,
  ) {
    final (wx0, wy0, wx1, wy1) = whole;
    final (w, h) = margin;
    (double, double, double, double)? region;
    var rect = whole;
    if ((wx1 - wx0) * k > _tileImagePx || (wy1 - wy0) * k > _tileImagePx) {
      // Okolice widoku: widok i pół jego rozmiaru z każdej strony, przycięte do kafelka.
      region = (
        math.max(wx0, local.$1 - w),
        math.max(wy0, local.$2 - h),
        math.min(wx1, local.$3 + w),
        math.min(wy1, local.$4 + h),
      );
      rect = region;
    }
    final (x0, y0, x1, y1) = rect;
    final pad = _imagePad / k;
    final width = ((x1 - x0) * k + 2 * _imagePad).ceil();
    final height = ((y1 - y0) * k + 2 * _imagePad).ceil();
    if (width > _maxImagePx ||
        height > _maxImagePx ||
        width < 1 ||
        height < 1) {
      final vector = (
        local.$1 - 2 * w,
        local.$2 - 2 * h,
        local.$3 + 2 * w,
        local.$4 + 2 * h,
      );
      final big = region != null;
      return _Picture(
        bucket,
        version,
        big ? vector : null,
        bucketScale,
        picture: _record(
          tile,
          bucketScale,
          version,
          big ? vector : null,
          view,
          palette,
        ),
      );
    }
    final originX = x0 - pad, originY = y1 + pad;
    final picture = _record(
      tile,
      scale,
      version,
      region,
      view,
      palette,
      transform: (originX, originY),
      pixelScale: k,
    );
    final image = picture.toImageSync(width, height);
    picture.dispose();
    return _Picture(
      bucket,
      version,
      region,
      k,
      image: image,
      originX: originX,
      originY: originY,
    );
  }

  _Picture? _find(
    DrawingTile tile,
    int bucket,
    int version,
    (double, double, double, double) view,
    double scale,
  ) {
    final list = _pictures[tile];
    if (list == null) return null;
    _Picture? found;
    for (final p in list) {
      if (p.bucket != bucket || p.version != version) continue;
      final r = p.region;
      if (r == null ||
          (view.$1 >= r.$1 &&
              view.$2 >= r.$2 &&
              view.$3 <= r.$3 &&
              view.$4 <= r.$4)) {
        // Najlepiej w dokładnej skali.
        if (found == null || p.pixelScale == scale) found = p;
      }
    }
    if (found != null) {
      _order.remove(tile);
      _order[tile] = true;
    }
    return found;
  }

  /// Obraz z innego poziomu powiększenia (do czasu zbudowania właściwego).
  _Picture? _stale(DrawingTile tile, int version) {
    final list = _pictures[tile];
    if (list == null) return null;
    for (final p in list.reversed) {
      if (p.version == version && p.region == null) return p;
    }
    for (final p in list.reversed) {
      if (p.version == version) return p;
    }
    return null;
  }

  void _store(DrawingTile tile, _Picture picture) {
    final list = _pictures.putIfAbsent(tile, () => []);
    list.add(picture);
    _imageBytes += picture.bytes;
    // Najwyżej cztery obrazy na kafelek (np. model w kilku rzutniach).
    while (list.length > 4) {
      final old = list.removeAt(0);
      _imageBytes -= old.bytes;
      old.dispose();
    }
    _order.remove(tile);
    _order[tile] = true;
  }

  void _trim() {
    var count = _pictures.values.fold(0, (a, l) => a + l.length);
    while ((count > _maxPictures || _imageBytes > _maxImageBytes) &&
        _order.length > 1) {
      final tile = _order.keys.first;
      _order.remove(tile);
      final list = _pictures.remove(tile);
      if (list == null) continue;
      for (final p in list) {
        _imageBytes -= p.bytes;
        p.dispose();
      }
      count -= list.length;
    }
    while (_texts.length > _maxTexts) {
      final key = _texts.keys.first;
      _texts.remove(key)!.paragraph.dispose();
    }
  }

  bool _visible(int style, DrawingView view) {
    final st = drawing.styles[style];
    if (!view.shown[st.layer]) return false;
    final host = st.host;
    // Zamrożona warstwa wstawienia ukrywa cały blok (wyłączona tylko elementy warstwy 0).
    if (host >= 0 &&
        host != st.layer &&
        drawing.layers[host].frozen &&
        !view.shown[host]) {
      return false;
    }
    return true;
  }

  /// Elementy kafelka w skali [scale] (tylko te w [region], gdy jest). [transform]: lewy
  /// górny róg tekstury; wtedy zapis idzie w pikselach tekstury (oś y w dół), po
  /// [pixelScale] na jednostkę rysunku.
  ui.Picture _record(
    DrawingTile tile,
    double scale,
    int version,
    (double, double, double, double)? region,
    DrawingView view,
    DrawingPalette palette, {
    (double, double)? transform,
    double? pixelScale,
  }) {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final k = pixelScale ?? scale;
    if (transform != null) {
      canvas
        ..scale(k, -k)
        ..translate(-transform.$1, -transform.$2);
    }
    final tolerance = _tolerancePx / k;
    final visible = <int, bool>{};
    bool shown(int style) => visible[style] ??= _visible(style, view);
    bool inRegion(Float64List b) =>
        region == null ||
        !(b[2] < region.$1 ||
            b[0] > region.$3 ||
            b[3] < region.$2 ||
            b[1] > region.$4);

    Paint stroke(int style) {
      final st = drawing.styles[style];
      return Paint()
        ..color = palette.colorOf(st.color)
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = math.max(_weightPx(st.weight), _hairlinePx) / scale;
    }

    // Wypełnienia pod liniami.
    for (final fill in tile.fills) {
      if (!shown(fill.style) || !inRegion(fill.bounds)) continue;
      final path = _paths[fill] ??= _path(fill);
      canvas.drawPath(
        path,
        Paint()..color = palette.colorOf(drawing.styles[fill.style].color),
      );
    }
    for (final batch in tile.lines) {
      if (!shown(batch.style)) continue;
      canvas.drawRawPoints(
        ui.PointMode.lines,
        batch.segments,
        stroke(batch.style),
      );
    }
    // Krzywe i linie przerywane: liczone dla tego poziomu powiększenia.
    final computed = <int, _Segments>{};
    for (final curve in tile.curves) {
      if (!shown(curve.style) || !inRegion(curve.bounds)) continue;
      final out = computed.putIfAbsent(curve.style, _Segments.new);
      final sink = _sinkFor(
        out,
        curve.linetype,
        curve.patternScale,
        scale,
        tolerance,
      );
      curve.curve.tessellate(sink, tolerance, clip: region);
    }
    for (final path in tile.paths) {
      if (!shown(path.style) || !inRegion(path.bounds)) continue;
      final out = computed.putIfAbsent(path.style, _Segments.new);
      final sink = _sinkFor(
        out,
        path.linetype,
        path.patternScale,
        scale,
        tolerance,
      );
      final p = path.points;
      sink.moveTo(p[0], p[1]);
      for (var i = 2; i + 1 < p.length; i += 2) {
        sink.lineTo(p[i], p[i + 1]);
      }
      if (path.closed) sink.lineTo(p[0], p[1]);
    }
    for (final entry in computed.entries) {
      if (entry.value.length == 0) continue;
      canvas.drawRawPoints(
        ui.PointMode.lines,
        entry.value.take(),
        stroke(entry.key),
      );
    }
    for (final batch in tile.points) {
      if (!shown(batch.style)) continue;
      canvas.drawRawPoints(
        ui.PointMode.points,
        batch.points,
        stroke(batch.style)..strokeWidth = 3 / scale,
      );
    }
    for (final text in tile.texts) {
      if (!shown(text.style) || !inRegion(text.bounds)) continue;
      // Tekst niższy niż półtora piksela i tak jest nieczytelny.
      if (text.height * scale < 1.5) continue;
      _drawText(canvas, text, version, palette);
    }
    return recorder.endRecording();
  }

  PolylineSink _sinkFor(
    _Segments out,
    int linetype,
    double patternScale,
    double scale,
    double tolerance,
  ) {
    if (linetype < 0) return _SolidSink(out);
    final pattern = drawing.linetypes[linetype];
    final period = pattern.fold(0.0, (a, b) => a + b.abs()) * patternScale;
    // Wzór krótszy niż kilka pikseli wygląda jak linia ciągła.
    if (!(period * scale >= 4)) return _SolidSink(out);
    return _DashSink(out, pattern, patternScale, tolerance);
  }

  /// Najcieńsza linia: piksel urządzenia, a na gęstym ekranie pół piksela logicznego, żeby
  /// była widoczna. Szerokość 0 („włoskowa”) odpada: Impeller w `drawRawPoints` bierze ją
  /// za jednostkę rysunku, więc małe rysunki znikały, a duże miały linie na wiele pikseli.
  double get _hairlinePx => math.max(1 / _ratio, 0.5);

  static double _weightPx(int weight) =>
      weight <= 0 ? 0 : math.min(weight * 0.0378, 8);

  ui.Path _path(FillItem fill) {
    final path = ui.Path()..fillType = ui.PathFillType.evenOdd;
    var k = 0;
    for (final count in fill.rings) {
      if (count < 2) {
        k += count * 2;
        continue;
      }
      path.moveTo(fill.points[k], fill.points[k + 1]);
      for (var i = 1; i < count; i++) {
        path.lineTo(fill.points[k + i * 2], fill.points[k + i * 2 + 1]);
      }
      path.close();
      k += count * 2;
    }
    return path;
  }

  _TextLayout _layout(DrawingText text, int version, DrawingPalette palette) {
    final cached = _texts[text];
    if (cached != null && cached.version == version) return cached;
    cached?.paragraph.dispose();
    final base = text.drafting ? palette.drafting : palette.sans;
    final color = palette.colorOf(drawing.styles[text.style].color);
    final col = text.multiline ? (text.attachment - 1) % 3 : 0;
    final align = text.multiline
        ? const [TextAlign.start, TextAlign.center, TextAlign.end][col]
        : TextAlign.start;
    final builder = ui.ParagraphBuilder(
      ui.ParagraphStyle(
        textAlign: align,
        // rc-kierunek-ok: położenie tekstu w rysunku wyznacza plik (punkt wstawienia), nie język
        textDirection: TextDirection.ltr,
        fontFamily: base.fontFamily,
        fontSize: _layoutFont,
        maxLines: text.multiline ? null : 1,
      ),
    );
    for (final run in text.runs) {
      final decorations = [
        if (run.underline) TextDecoration.underline,
        if (run.overline) TextDecoration.overline,
        if (run.strike) TextDecoration.lineThrough,
      ];
      builder
        ..pushStyle(
          // Kolor z pliku, rozmiar układania potem skalowany do wysokości z rysunku.
          // dart format off
          ui.TextStyle( // rc-token-ok: tekst rysunku, kolor i wysokość z pliku
          // dart format on
            color: run.color == null ? color : palette.colorOf(run.color!),
            fontFamily: base.fontFamily,
            fontFamilyFallback: base.fontFamilyFallback,
            fontSize: _layoutFont * run.height.clamp(0.05, 20),
            fontWeight: text.bold || run.bold
                ? FontWeight.w700
                : FontWeight.w400,
            fontStyle: text.italic || run.italic
                ? FontStyle.italic
                : FontStyle.normal,
            decoration: decorations.isEmpty
                ? null
                : TextDecoration.combine(decorations),
            decorationColor: run.color == null
                ? color
                : palette.colorOf(run.color!),
            // MTEXT: odstęp wierszy 5/3 wysokości wersalików.
            height: text.multiline
                ? 5 / 3 * _capRatio * text.lineSpacing
                : null,
          ),
        )
        ..addText(text.multiline ? run.text : run.text.replaceAll('\n', ' '))
        ..pop();
    }
    final paragraph = builder.build();
    const unit = _capRatio * _layoutFont;
    if (text.multiline && text.boxWidth > 0) {
      paragraph.layout(ui.ParagraphConstraints(width: text.boxWidth * unit));
    } else {
      paragraph.layout(const ui.ParagraphConstraints(width: double.infinity));
      final width = paragraph.maxIntrinsicWidth.ceilToDouble() + 1;
      paragraph.layout(ui.ParagraphConstraints(width: width));
    }
    final width = text.multiline && text.boxWidth > 0
        ? text.boxWidth * unit
        : paragraph.maxIntrinsicWidth;
    final layout = _TextLayout(
      paragraph,
      version,
      width,
      paragraph.height,
      paragraph.alphabeticBaseline,
    );
    _texts.remove(text);
    _texts[text] = layout;
    return layout;
  }

  void _drawText(
    Canvas canvas,
    DrawingText text,
    int version,
    DrawingPalette palette,
  ) {
    final layout = _layout(text, version, palette);
    const k = 1 / (_capRatio * _layoutFont);
    final w = layout.width * k;
    double offX, offY, sx = 1, sy = 1;
    var baseline = layout.baseline;
    if (text.multiline) {
      final col = (text.attachment - 1) % 3;
      final row = (text.attachment - 1) ~/ 3;
      final h = layout.height * k;
      offX = -col * w / 2;
      offY = row * h / 2;
      baseline = 0;
    } else {
      offX = switch (text.hAlign) {
        1 || 4 => -w / 2,
        2 => -w,
        _ => 0,
      };
      if ((text.hAlign == 3 || text.hAlign == 5) &&
          text.fitLength > 0 &&
          w > 0) {
        sx = text.fitLength / w;
        if (text.fitHeight) sy = sx;
      }
      final descent = (layout.height - layout.baseline) * k;
      offY = text.hAlign == 4
          ? -0.5 * sy
          : switch (text.vAlign) {
              1 => descent * sy,
              2 => -0.5 * sy,
              3 => -1.0 * sy,
              _ => 0,
            };
    }
    // Akapit (x, y w dół) → tekst (x, y w górę) → kafelek.
    final la = sx * k, ld = -sy * k;
    final le = offX, lf = offY + sy * k * baseline;
    final t = text.matrix;
    final m = Float64List(16)
      ..[0] = t[0] * la
      ..[1] = t[1] * la
      ..[4] = t[2] * ld
      ..[5] = t[3] * ld
      ..[10] = 1
      ..[12] = t[0] * le + t[2] * lf + t[4]
      ..[13] = t[1] * le + t[3] * lf + t[5]
      ..[15] = 1;
    canvas
      ..save()
      ..transform(m)
      ..drawParagraph(layout.paragraph, Offset.zero)
      ..restore();
  }
}

typedef _Affine = (double, double, double, double, double, double);

Offset _apply(_Affine m, double x, double y) =>
    Offset(m.$1 * x + m.$3 * y + m.$5, m.$2 * x + m.$4 * y + m.$6);

/// m ∘ n (najpierw n).
_Affine _compose(_Affine m, _Affine n) => (
  m.$1 * n.$1 + m.$3 * n.$2,
  m.$2 * n.$1 + m.$4 * n.$2,
  m.$1 * n.$3 + m.$3 * n.$4,
  m.$2 * n.$3 + m.$4 * n.$4,
  m.$1 * n.$5 + m.$3 * n.$6 + m.$5,
  m.$2 * n.$5 + m.$4 * n.$6 + m.$6,
);

/// Ramka (w świecie) prostokąta ekranu [r] po odwróceniu [m].
Rect _inverseRect(_Affine m, Rect r) {
  final det = m.$1 * m.$4 - m.$2 * m.$3;
  if (det == 0) return Rect.zero;
  final ia = m.$4 / det, ib = -m.$2 / det, ic = -m.$3 / det, id = m.$1 / det;
  final ie = -(ia * m.$5 + ic * m.$6), iff = -(ib * m.$5 + id * m.$6);
  final inverse = (ia, ib, ic, id, ie, iff);
  final corners = [
    _apply(inverse, r.left, r.top),
    _apply(inverse, r.right, r.top),
    _apply(inverse, r.left, r.bottom),
    _apply(inverse, r.right, r.bottom),
  ];
  var x0 = double.infinity, y0 = double.infinity;
  var x1 = double.negativeInfinity, y1 = double.negativeInfinity;
  for (final c in corners) {
    x0 = math.min(x0, c.dx);
    x1 = math.max(x1, c.dx);
    y0 = math.min(y0, c.dy);
    y1 = math.max(y1, c.dy);
  }
  return Rect.fromLTRB(x0, y0, x1, y1);
}

extension on Offset {
  (double, double) toPair() => (dx, dy);
}

/// Odcinki do `drawRawPoints` (x0, y0, x1, y1, …).
final class _Segments {
  Float32List data = Float32List(1024);
  int length = 0;

  void add(double a, double b, double c, double d) {
    if (length + 4 > data.length) {
      data = Float32List(data.length * 2)..setAll(0, data);
    }
    data[length] = a;
    data[length + 1] = b;
    data[length + 2] = c;
    data[length + 3] = d;
    length += 4;
  }

  Float32List take() => Float32List.sublistView(data, 0, length);
}

final class _SolidSink implements PolylineSink {
  _SolidSink(this.out);
  final _Segments out;
  double _x = 0, _y = 0;

  @override
  void moveTo(double x, double y) {
    _x = x;
    _y = y;
  }

  @override
  void lineTo(double x, double y) {
    out.add(_x, _y, x, y);
    _x = x;
    _y = y;
  }
}

/// Linia przerywana: kreski (dodatnie), przerwy (ujemne) i kropki (0) wzoru w jednostkach
/// rysunku; wzór biegnie dalej przez wierzchołki łamanej.
final class _DashSink implements PolylineSink {
  _DashSink(this.out, this.pattern, this.scale, this.dot);
  final _Segments out;
  final Float64List pattern;
  final double scale;

  /// Długość kropki (żeby była widoczna).
  final double dot;
  double _x = 0, _y = 0;
  int _index = 0;
  double _left = 0;
  int _dashes = 0;

  static const _maxDashes = 50000;

  @override
  void moveTo(double x, double y) {
    _x = x;
    _y = y;
    _index = 0;
    _left = pattern[0].abs() * scale;
  }

  @override
  void lineTo(double x, double y) {
    final dx = x - _x, dy = y - _y;
    final length = math.sqrt(dx * dx + dy * dy);
    if (length == 0) return;
    // Za dużo kresek (bardzo długa linia przy dużym powiększeniu): reszta ciągła.
    if (_dashes > _maxDashes) {
      out.add(_x, _y, x, y);
      _x = x;
      _y = y;
      return;
    }
    final ux = dx / length, uy = dy / length;
    var done = 0.0;
    while (done < length) {
      final element = pattern[_index];
      final step = math.min(_left, length - done);
      if (element > 0 && step > 0) {
        out.add(
          _x + ux * done,
          _y + uy * done,
          _x + ux * (done + step),
          _y + uy * (done + step),
        );
      } else if (element == 0 && _left == 0) {
        out.add(
          _x + ux * done,
          _y + uy * done,
          _x + ux * (done + dot),
          _y + uy * (done + dot),
        );
      }
      done += step;
      _left -= step;
      if (_left <= 1e-12) {
        _index = (_index + 1) % pattern.length;
        _left = pattern[_index].abs() * scale;
        _dashes++;
        if (_dashes > _maxDashes) {
          if (done < length) out.add(_x + ux * done, _y + uy * done, x, y);
          break;
        }
      }
    }
    _x = x;
    _y = y;
  }
}
