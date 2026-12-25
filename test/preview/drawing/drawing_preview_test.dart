import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' show Tristate;

import 'package:cad_drawing_reader/cad_drawing_reader.dart'
    show DwgUnsupportedVersionException;
import 'package:flutchat/src/preview/drawing/drawing_model.dart';
import 'package:flutchat/src/preview/drawing/drawing_painter.dart';
import 'package:flutchat/src/preview/drawing/drawing_preview.dart';
import 'package:flutchat/src/preview/drawing/dwg_preview.dart';
import 'package:flutchat/src/preview/drawing/dxf_reader.dart';
import 'package:flutchat/src/preview/preview_formats.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import '../../helpers/dwg_writer.dart';
import '../../helpers/dxf_writer.dart';
import '../../helpers/media_fakes.dart';
import '../../room/content/harness.dart';
import 'samples.dart';

Future<R> _now<M, R>(
  ComputeCallback<M, R> callback,
  M message, {
  String? debugLabel,
}) async => callback(message);

final _canvas = find.byWidgetPredicate(
  (w) => w is CustomPaint && w.painter is DrawingPainter,
);

DrawingPainter _painter(WidgetTester tester) =>
    tester.widget<CustomPaint>(_canvas).painter! as DrawingPainter;

DrawingView _view(WidgetTester tester) => _painter(tester).view;

const _screen = ValueKey('podgląd');

Future<void> _pumpPreview(
  WidgetTester tester,
  Uint8List bytes, {
  String name = 'plyta.dxf',
  double width = 900,
  double height = 700,
  double textScale = 1,
  RcThemeBundle? theme,
}) async {
  tester.view
    ..physicalSize = Size(width, height)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    app(
      MediaQuery.withClampedTextScaling(
        minScaleFactor: textScale,
        maxScaleFactor: textScale,
        child: RepaintBoundary(
          key: _screen,
          child: Scaffold(
            body: DrawingPreview.dxf(bytes: bytes, fileName: name),
          ),
        ),
      ),
      theme: theme,
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => DrawingWork.runner = _now);
  tearDown(() => DrawingWork.runner = compute);

  final sample = samplePlate().text();

  group('rejestr', () {
    test('DXF i DWG po rozszerzeniu, typie i treści', () {
      expect(previewFormatFor('Plyta.DXF', null), isA<DxfPreviewFormat>());
      expect(
        previewFormatFor('rysunek', 'image/vnd.dxf'),
        isA<DxfPreviewFormat>(),
      );
      expect(previewFormatFor('plan.dwg', null), isA<DwgPreviewFormat>());
      expect(
        previewFormatFor('rysunek', 'image/vnd.dwg'),
        isA<DwgPreviewFormat>(),
      );
      expect(const DxfPreviewFormat().accepts(sample), isTrue);
      expect(const DxfPreviewFormat().accepts(samplePlate().binary()), isTrue);
      expect(
        const DxfPreviewFormat().accepts(utf8.encode('Ala ma kota')),
        isFalse,
      );
      expect(const DwgPreviewFormat().accepts(testDwg()), isTrue);
      expect(const DwgPreviewFormat().accepts(utf8.encode('ACAD')), isFalse);
    });
  });

  group('widok', () {
    test('kolory zbyt bliskie tłu dostają kontrast 3:1, reszta bez zmian', () {
      const style = TextStyle();
      const dark = DrawingPalette(
        background: Color(0xFF1F2329),
        foreground: Color(0xFFFFFFFF),
        drafting: style,
        sans: style,
      );
      const light = DrawingPalette(
        background: Color(0xFFFFFFFF),
        foreground: Color(0xFF000000),
        drafting: style,
        sans: style,
      );
      for (final (palette, rgb) in [
        (dark, 0x0000FF),
        (light, 0xFFFF00),
        (light, 0x00FF00),
      ]) {
        final c = palette.colorOf(rgb);
        expect(c, isNot(Color(0xFF000000 | rgb)));
        expect(
          DrawingPalette.contrast(c, palette.background),
          greaterThanOrEqualTo(DrawingPalette.minContrast),
        );
      }
      expect(light.colorOf(0xFF0000), const Color(0xFFFF0000));
      expect(dark.colorOf(0x00FF00), const Color(0xFF00FF00));
      expect(dark.colorOf(foregroundColor), dark.foreground);
    });

    testWidgets('podsumowanie, uwagi i opis dla czytnika ekranu', (
      tester,
    ) async {
      final w = samplePlate()
        ..entity([(0, 'IMAGE'), (8, '0')])
        ..entity(dxfInsert('BRAK', 0, 0));
      await _pumpPreview(tester, w.text());
      final summary = find.textContaining('DXF, AutoCAD 2018');
      expect(summary, findsOneWidget);
      final text = tester.widget<Text>(summary).data!;
      expect(text, contains(' mm · '));
      expect(text, contains('warstw'));
      expect(
        find.text('Pominięto 2 elementy: 1 × IMAGE, 1 × brak definicji bloku.'),
        findsOneWidget,
      );
      final semantics = tester.getSemantics(_canvas);
      expect(semantics.label, startsWith('Rysunek plyta.dxf: '));
      expect(semantics.label, contains('mm'));
      expect(semantics.label, contains('element'));
      // Uwagi i podsumowanie w regionie na żywo z własnym węzłem.
      final live = tester.getSemantics(
        find.ancestor(of: summary, matching: find.byType(Semantics)).first,
      );
      expect(live.flagsCollection.isLiveRegion, isTrue);
    });

    testWidgets('bez jednostki w pliku jest to powiedziane', (tester) async {
      await _pumpPreview(
        tester,
        (DxfWriter()..entity(dxfLine(0, 0, 10, 5))).text(),
      );
      expect(
        find.textContaining('10 × 5, jednostka nieokreślona w pliku'),
        findsOneWidget,
      );
    });

    testWidgets('nie DXF mimo rozszerzenia: komunikat', (tester) async {
      await _pumpPreview(
        tester,
        Uint8List.fromList(utf8.encode('SECTION bez kodów')),
      );
      expect(
        find
            .byType(CustomPaint)
            .evaluate()
            .where((e) => (e.widget as CustomPaint).painter is DrawingPainter),
        isEmpty,
      );
      expect(
        find.textContaining('Tego pliku nie da się pokazać'),
        findsOneWidget,
      );
    });

    testWidgets('przyciski: powiększanie, dopasowanie, tło', (tester) async {
      await _pumpPreview(tester, sample);
      final view = _view(tester);
      final fit = view.scale;
      await tester.tap(find.bySemanticsLabel('Powiększ'));
      await tester.pump();
      expect(view.scale, closeTo(fit * 1.5, 1e-9));
      await tester.tap(find.bySemanticsLabel('Pomniejsz'));
      await tester.tap(find.bySemanticsLabel('Pomniejsz'));
      await tester.pump();
      expect(view.scale, closeTo(fit / 1.5, 1e-9));
      await tester.tap(find.bySemanticsLabel('Dopasuj do okna'));
      await tester.pump();
      expect(view.scale, closeTo(fit, 1e-9));
      expect(view.dark, isFalse);
      await tester.tap(find.bySemanticsLabel('Ciemne tło'));
      await tester.pump();
      expect(view.dark, isTrue);
    });

    Uint8List map({required bool stray, int far = 1}) {
      final w = DxfWriter();
      for (var i = 0; i < 40; i++) {
        final x = 6.5e6 + (i % 8) * 20, y = 5.8e6 + (i ~/ 8) * 20;
        w.entity(dxfLine(x, y, x + 15, y + 15));
      }
      for (var i = 0; stray && i < far; i++) {
        w.entity(dxfLine(i * 10, 0, i * 10 + 1, 1));
      }
      return w.text();
    }

    testWidgets(
      'zabłąkany element przy zerze: widać mapę, a dopasowanie pokazuje '
      'na zmianę całość',
      (tester) async {
        await _pumpPreview(tester, map(stray: true));
        final view = _view(tester);
        final note = find.textContaining('leżą daleko od reszty');
        expect(note, findsOneWidget);
        expect(find.textContaining('155 × 95'), findsOneWidget);
        // Mapa ma 155 jednostek i wypełnia okno, a nie jest kropką w rogu.
        final main = view.scale;
        expect(main * 155, greaterThan(view.size.shortestSide * 0.5));
        final center = view.toWorld(view.size.center(Offset.zero));
        final space = view.current;
        expect(center.$1 + space.originX, closeTo(6.5e6 + 77.5, 1));
        expect(center.$2 + space.originY, closeTo(5.8e6 + 47.5, 1));
        final fit = find.bySemanticsLabel('Dopasuj do okna');
        await tester.tap(fit);
        await tester.pump();
        expect(view.scale * space.width, lessThanOrEqualTo(view.size.width));
        expect(view.scale, lessThan(main / 1000));
        await tester.tap(fit);
        await tester.pump();
        expect(view.scale, closeTo(main, main * 1e-9));
        // Po przesunięciu dopasowanie wraca do głównej części.
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        await tester.tap(fit);
        await tester.pump();
        expect(view.scale, closeTo(main, main * 1e-9));
      },
    );

    testWidgets('bez dalekich elementów albo gdy jest ich dużo: całość', (
      tester,
    ) async {
      for (final bytes in [map(stray: false), map(stray: true, far: 20)]) {
        await _pumpPreview(tester, bytes);
        final view = _view(tester);
        expect(view.current.main, isNull);
        expect(find.textContaining('leżą daleko od reszty'), findsNothing);
        final whole = view.scale;
        await tester.tap(find.bySemanticsLabel('Dopasuj do okna'));
        await tester.pump();
        expect(view.scale, closeTo(whole, whole * 1e-9));
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('klawiatura: + − 0 strzałki B L PageDown', (tester) async {
      await _pumpPreview(tester, sample);
      final view = _view(tester);
      final fit = view.scale;
      await tester.sendKeyEvent(LogicalKeyboardKey.equal);
      expect(view.scale, closeTo(fit * 1.5, 1e-9));
      await tester.sendKeyEvent(LogicalKeyboardKey.numpadSubtract);
      expect(view.scale, closeTo(fit, 1e-9));
      final cx = view.cx;
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      expect(view.cx, greaterThan(cx));
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      expect(view.cx, closeTo(cx, 1e-9));
      final cy = view.cy;
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      expect(view.cy, greaterThan(cy));
      await tester.sendKeyEvent(LogicalKeyboardKey.minus);
      await tester.sendKeyEvent(LogicalKeyboardKey.digit0);
      expect(view.scale, closeTo(fit, 1e-9));
      expect(view.cy, closeTo(cy, 1e-9));
      await tester.sendKeyEvent(LogicalKeyboardKey.keyB);
      expect(view.dark, isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyL);
      await tester.pump();
      expect(find.text('Warstwy (7)'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(find.text('Warstwy (7)'), findsNothing);
      await tester.sendKeyEvent(LogicalKeyboardKey.pageDown);
      await tester.pump();
      expect(view.space, 1);
      expect(find.textContaining('297 × 210'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.pageUp);
      expect(view.space, 0);
    });

    testWidgets('warstwy: przełączanie, wszystkie, stan z pliku', (
      tester,
    ) async {
      await _pumpPreview(tester, sample);
      final view = _view(tester);
      await tester.tap(find.bySemanticsLabel('Warstwy'));
      await tester.pumpAndSettle();
      expect(find.textContaining('zamrożona w pliku'), findsOneWidget);
      final names = view.drawing.layers.map((l) => l.name).toList();
      final osie = names.indexOf('OSIE');
      final ukryta = names.indexOf('UKRYTA');
      expect(view.shown[ukryta], isFalse);
      final version = view.styleVersion;
      await tester.tap(find.text('OSIE'));
      await tester.pump();
      expect(view.shown[osie], isFalse);
      expect(view.styleVersion, version + 1);
      await tester.tap(find.text('Pokaż wszystkie'));
      await tester.pump();
      expect(view.shown, everyElement(isTrue));
      await tester.tap(find.text('Ukryj wszystkie'));
      await tester.pump();
      expect(view.shown, everyElement(isFalse));
      await tester.tap(find.bySemanticsLabel('Zamknij listę warstw'));
      await tester.pumpAndSettle();
      expect(find.text('OSIE'), findsNothing);
      // Fokus wraca na przycisk warstw.
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'warstwy');
    });

    testWidgets('zakładki układów', (tester) async {
      await _pumpPreview(tester, sample);
      final view = _view(tester);
      expect(find.text('Model'), findsOneWidget);
      await tester.tap(find.text('Arkusz 1'));
      await tester.pump();
      expect(view.space, 1);
      expect(view.current.name, 'Arkusz 1');
      final tab = tester.getSemantics(find.text('Arkusz 1'));
      expect(tab.flagsCollection.isSelected, Tristate.isTrue);
    });

    testWidgets('kółko powiększa względem kursora, przeciąganie przesuwa', (
      tester,
    ) async {
      await _pumpPreview(tester, sample);
      final view = _view(tester);
      final box = tester.getRect(_canvas);
      final at = box.topLeft + const Offset(120, 90);
      final local = at - box.topLeft;
      final before = view.toWorld(local);
      final pointer = TestPointer(1, PointerDeviceKind.mouse);
      await tester.sendEventToBinding(pointer.hover(at));
      await tester.sendEventToBinding(pointer.scroll(const Offset(0, -240)));
      await tester.pump();
      expect(view.scale, greaterThan(0));
      final after = view.toWorld(local);
      expect(after.$1, closeTo(before.$1, 1e-9));
      expect(after.$2, closeTo(before.$2, 1e-9));
      final cx = view.cx, cy = view.cy;
      await tester.dragFrom(box.center, const Offset(100, 60));
      await tester.pump(const Duration(milliseconds: 500));
      expect(view.cx, lessThan(cx));
      expect(view.cy, greaterThan(cy));
    });

    testWidgets('dwa palce powiększają względem środka gestu', (tester) async {
      await _pumpPreview(tester, sample);
      final view = _view(tester);
      final box = tester.getRect(_canvas);
      final center = box.center + const Offset(-80, 40);
      final world = view.toWorld(center - box.topLeft);
      final scale = view.scale;
      final a = await tester.startGesture(
        center - const Offset(40, 0),
        pointer: 1,
      );
      final b = await tester.startGesture(
        center + const Offset(40, 0),
        pointer: 2,
      );
      await tester.pump();
      // Małe kroki: ruch sprzed rozpoznania gestu (próg) nie przesuwa punktu.
      for (var i = 1; i <= 40; i++) {
        await a.moveTo(center - Offset(40.0 + i * 2, 0));
        await b.moveTo(center + Offset(40.0 + i * 2, 0));
        await tester.pump();
      }
      await a.up();
      await b.up();
      await tester.pump(const Duration(milliseconds: 500));
      expect(view.scale, closeTo(scale * 2, scale * 0.05));
      final after = view.toWorld(center - box.topLeft);
      expect(after.$1, closeTo(world.$1, 3 / view.scale));
      expect(after.$2, closeTo(world.$2, 3 / view.scale));
    });
  });

  group('płynność i pamięć', () {
    testWidgets('bez zmian nie ma klatek', (tester) async {
      await _pumpPreview(tester, sample);
      expect(tester.binding.hasScheduledFrame, isFalse);
      await tester.sendKeyEvent(LogicalKeyboardKey.equal);
      expect(tester.binding.hasScheduledFrame, isTrue);
      await tester.pumpAndSettle();
      expect(tester.binding.hasScheduledFrame, isFalse);
      // Po zmianie skali: tekstury z bliskiej skali, po 150 ms spokoju jedna klatka
      // dopracowuje je w dokładnej skali, potem znów cisza.
      final renderer = _painter(tester).renderer;
      final cached = renderer.cached;
      await tester.pump(const Duration(milliseconds: 200));
      expect(renderer.lastBuilt, greaterThan(0));
      expect(renderer.cached, greaterThan(cached));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 1));
      expect(tester.binding.hasScheduledFrame, isFalse);
      // Przesuwanie w tej samej skali niczego nie buduje.
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pump();
      expect(renderer.lastBuilt, 0);
      expect(renderer.lastDrawn, greaterThan(0));
    });

    testWidgets('kafelki powstają w budżecie klatki, reszta w kolejnych', (
      tester,
    ) async {
      final w = DxfWriter(units: 4);
      for (var i = 0; i < 30000; i++) {
        final x = (i % 200) * 5.0, y = (i ~/ 200) * 5.0;
        w.entity(dxfLine(x, y, x + 4, y + 4));
      }
      final old = DrawingRenderer.frameBudget;
      DrawingRenderer.frameBudget = Duration.zero;
      addTearDown(() => DrawingRenderer.frameBudget = old);
      tester.view
        ..physicalSize = const Size(900, 700)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        app(
          Scaffold(
            body: DrawingPreview.dxf(bytes: w.text(), fileName: 'siatka.dxf'),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      final renderer = _painter(tester).renderer;
      expect(renderer.lastBuilt, 1);
      expect(renderer.lastPending, greaterThan(5));
      await tester.pumpAndSettle();
      expect(renderer.lastPending, 0);
      expect(renderer.lastDrawn, greaterThan(6));
      expect(tester.binding.hasScheduledFrame, isFalse);
    });

    testWidgets('ekran o gęstości ×2: tekstury w pikselach urządzenia, ostre krawędzie '
        'po przesunięciu o ułamek piksela', (tester) async {
      // Prostokąt wypełniony (SOLID: narożniki 1, 2, 4, 3) i ramka dla zasięgu rysunku.
      final w = DxfWriter(units: 4)
        ..entity([
          (0, 'SOLID'),
          (8, '0'),
          (62, 5),
          (10, 0.0),
          (20, 0.0),
          (30, 0.0),
          (11, 101.3),
          (21, 0.0),
          (31, 0.0),
          (12, 0.0),
          (22, 100.0),
          (32, 0.0),
          (13, 101.3),
          (23, 100.0),
          (33, 0.0),
        ])
        ..entity(dxfLine(-50, -50, -49, -50))
        ..entity(dxfLine(250, 150, 251, 150));
      Future<(DrawingRenderer, DrawingView)> show(double ratio) async {
        tester.view
          ..physicalSize = Size(900 * ratio, 700 * ratio)
          ..devicePixelRatio = ratio;
        await tester.pumpWidget(
          app(
            RepaintBoundary(
              key: const ValueKey('ekran'),
              child: Scaffold(
                body: DrawingPreview.dxf(
                  key: ValueKey(ratio),
                  bytes: w.text(),
                  fileName: 'pole.dxf',
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        return (_painter(tester).renderer, _view(tester));
      }

      addTearDown(tester.view.reset);
      final (one, _) = await show(1);
      final bytes1 = one.imageBytes;
      final (two, view) = await show(2);
      expect(bytes1, greaterThan(0));
      expect(two.imageBytes, greaterThan(bytes1 * 3));
      // Przesunięcie o ułamek piksela: tekstury zostają, krawędź ma być ostra.
      view.pan(const Offset(0.3, 0.2));
      await tester.pump();
      expect(two.lastBuilt, 0);
      final screen = find.byKey(const ValueKey('ekran'));
      final boundary = tester.renderObject<RenderRepaintBoundary>(screen);
      final image = (await tester.runAsync(
        () => boundary.toImage(pixelRatio: 2),
      ))!;
      addTearDown(image.dispose);
      final data = (await tester.runAsync(image.toByteData))!;
      final box = tester.getRect(_canvas).shift(-tester.getTopLeft(screen));
      expect(image.width, (tester.getSize(screen).width * 2).round());
      final y = (box.center.dy * 2).round();
      final x0 = (box.left * 2).round(), x1 = (box.right * 2).round();
      int red(int x) => data.getUint8((y * image.width + x) * 4);
      // Wiersz przez prostokąt: tło, pole i znów tło. Pikseli pośrednich (ani tło, ani
      // pole) najwyżej po jednym na krawędź.
      final background = red(x0 + 2);
      final fill = red(x0 + (x1 - x0) * 3 ~/ 10);
      expect(fill, lessThan(background));
      var partial = 0;
      for (var x = x0 + 4; x < x1 - 4; x++) {
        final r = red(x);
        if (r != fill && r != background) partial++;
      }
      expect(partial, lessThanOrEqualTo(2));
    });

    // Na telefonach i macOS rysuje Impeller, który szerokość 0 rozumie inaczej niż Skia:
    // ten test ma sens z `flutter test --enable-impeller` (osobny krok tool/check.sh).
    for (final size in [0.01, 1.0, 100000.0]) {
      testWidgets('linie widoczne i cienkie w rysunku o boku $size', (
        tester,
      ) async {
        final w = DxfWriter();
        for (var i = 0; i <= 4; i++) {
          final at = size * i / 4;
          w
            ..entity(dxfLine(0, at, size, at))
            ..entity(dxfLine(at, 0, at, size));
        }
        await _pumpPreview(tester, w.text(), name: 'siatka.dxf');
        await tester.pump(const Duration(milliseconds: 200));
        await tester.pumpAndSettle();
        final screen = find.byKey(_screen);
        final image = (await tester.runAsync(
          tester.renderObject<RenderRepaintBoundary>(screen).toImage,
        ))!;
        addTearDown(image.dispose);
        final data = (await tester.runAsync(image.toByteData))!;
        final box = tester.getRect(_canvas).shift(-tester.getTopLeft(screen));
        int pixel(int x, int y) => data.getUint32((y * image.width + x) * 4);
        final background = pixel(box.left.toInt() + 4, box.top.toInt() + 4);
        // Wiersz między liniami poziomymi przecina pięć pionowych.
        final y = box.center.dy.toInt() + 20;
        var lines = 0, marked = 0;
        var previous = background;
        for (var x = box.left.toInt() + 4; x < box.right.toInt() - 4; x++) {
          final p = pixel(x, y);
          if (p != background) {
            marked++;
            if (previous == background) lines++;
          }
          previous = p;
        }
        expect(lines, 5);
        expect(marked, lessThanOrEqualTo(15));
      });
    }

    testWidgets('głęboko powiększony widok na granicy kafelków: klatki ustają, '
        'tekstury w dokładnej skali', (tester) async {
      // Działki o bokach kilkudziesięciu metrów w układzie geodezyjnym i znaki graniczne:
      // dwa kafelki, a widok po powiększeniu wychodzi poza oba.
      final w = DxfWriter(units: 6);
      final rnd = math.Random(2000);
      double jitter() => rnd.nextDouble() * 0.6 - 0.3;
      for (var i = 0; i < 30; i++) {
        for (var j = 0; j < 30; j++) {
          final x = 7512000.0 + i * 20, y = 5543000.0 + j * 25;
          final ax = x + jitter(), ay = y + jitter();
          w
            ..entity(
              dxfLwPolyline([
                (ax, ay, 0),
                (x + 20 + jitter(), y + jitter(), 0),
                (x + 20 + jitter(), y + 25 + jitter(), 0),
                (x + jitter(), y + 25 + jitter(), 0),
              ], closed: true),
            )
            ..entity(dxfCircle(ax, ay, 0.05));
        }
      }
      await _pumpPreview(
        tester,
        w.text(),
        name: 'dzialki.dxf',
        width: 1280,
        height: 720,
      );
      final view = _view(tester);
      final renderer = _painter(tester).renderer;
      for (var i = 0; i < 25; i++) {
        view.zoomAt(const Offset(640, 300), 1.2);
        await tester.pump(const Duration(milliseconds: 50));
      }
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(renderer.lastDrawn, greaterThan(1));
      expect(renderer.lastPending, 0);
      expect(tester.binding.hasScheduledFrame, isFalse);
    });

    testWidgets('zamknięcie zwalnia obrazy kafelków', (tester) async {
      final live = DrawingRenderer.live;
      await _pumpPreview(tester, sample);
      final renderer = _painter(tester).renderer;
      expect(DrawingRenderer.live, live + 1);
      expect(renderer.cached, greaterThan(0));
      await tester.pumpWidget(const SizedBox());
      expect(DrawingRenderer.live, live);
      expect(renderer.cached, 0);
    });
  });

  group('dostępność', () {
    for (final (width, textScale, profile) in [
      (320.0, 1.0, RcInputProfile.touch),
      (320.0, 2.0, RcInputProfile.touch),
      (900.0, 2.0, RcInputProfile.desktop),
      (320.0, 2.0, RcInputProfile.desktop),
    ]) {
      testWidgets(
        'szerokość $width, tekst ×$textScale, ${profile.name}: bez przepełnień, '
        'wytyczne',
        (tester) async {
          final handle = tester.ensureSemantics();
          // Mysz: cele co najmniej 24 px (WCAG 2.5.8), dotyk: 48 px.
          final targets = profile == RcInputProfile.touch
              ? androidTapTargetGuideline
              : const MinimumTapTargetGuideline(
                  size: Size(24, 24),
                  link: 'https://www.w3.org/TR/WCAG22/#target-size-minimum',
                );
          await _pumpPreview(
            tester,
            sample,
            width: width,
            height: 640,
            textScale: textScale,
            theme: RcThemes.byId(
              'light',
              metrics: RcMetrics.forProfile(profile),
            ),
          );
          expect(tester.takeException(), isNull);
          await expectLater(tester, meetsGuideline(targets));
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
          await expectLater(tester, meetsGuideline(textContrastGuideline));
          await tester.sendKeyEvent(LogicalKeyboardKey.keyL);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          await expectLater(tester, meetsGuideline(targets));
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
          await expectLater(tester, meetsGuideline(textContrastGuideline));
          handle.dispose();
        },
      );
    }

    testWidgets('ciemny motyw: ciemne tło na start, kontrast', (tester) async {
      final handle = tester.ensureSemantics();
      await _pumpPreview(tester, sample, theme: RcThemes.byId('dark'));
      expect(_view(tester).dark, isTrue, reason: 'tło jak motyw');
      await expectLater(tester, meetsGuideline(textContrastGuideline));
      handle.dispose();
    });
  });

  group('z karty pliku', () {
    late ContentHarness h;
    setUp(() => h = ContentHarness());
    tearDown(() => h.close());

    testWidgets('Esc zamyka najpierw listę warstw, potem podgląd', (
      tester,
    ) async {
      final url = Uri.parse(
        'https://chat.example.com/file-upload/F1/plyta.dxf',
      );
      h.media.serve(url, FakeMedia(sample));
      await h.pump(
        tester,
        message(
          id: 'f1',
          attachments: [
            Attachment(
              type: 'file',
              title: 'plyta.dxf',
              titleLink: '/file-upload/F1/plyta.dxf',
              size: sample.length,
            ),
          ],
        ),
      );
      await tester.tap(
        find.bySemanticsLabel(RegExp('^Podgląd pliku plyta.dxf')),
      );
      await tester.pumpAndSettle();
      expect(_canvas, findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyL);
      await tester.pumpAndSettle();
      expect(find.text('Warstwy (7)'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text('Warstwy (7)'), findsNothing);
      expect(_canvas, findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(_canvas, findsNothing);
    });

    Future<void> openDwg(
      WidgetTester tester,
      String name,
      Uint8List bytes,
    ) async {
      final url = Uri.parse('https://chat.example.com/file-upload/F1/$name');
      h.media.serve(url, FakeMedia(bytes));
      await h.pump(
        tester,
        message(
          id: 'f1',
          attachments: [
            Attachment(
              type: 'file',
              title: name,
              titleLink: '/file-upload/F1/$name',
              size: bytes.length,
            ),
          ],
        ),
      );
      await tester.tap(find.bySemanticsLabel(RegExp('^Podgląd pliku $name')));
      await tester.pumpAndSettle();
    }

    testWidgets('DWG: pełny rysunek z pliku, „Otwórz w innej aplikacji” jest', (
      tester,
    ) async {
      final bytes = File('test/fixtures/dwg/BLOCKVISIBILITYPARAMETER.dwg')
          .readAsBytesSync();
      await openDwg(tester, 'blok.dwg', bytes);
      expect(_canvas, findsOneWidget);
      expect(find.textContaining('DWG, AutoCAD 2018'), findsOneWidget);
      expect(find.bySemanticsLabel('Otwórz w innej aplikacji'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(_canvas, findsNothing);
    });

    testWidgets('DWG nie do odczytania: miniatura, powód i wyjście', (
      tester,
    ) async {
      // Zaszyfrowany: bit 1 flag bezpieczeństwa pod 0x18 (AutoCAD 2004 i nowsze).
      final encrypted = testDwg(version: 'AC1018', bmp: testDib(16, 16));
      encrypted[0x18] |= 1;
      for (final (name, bytes, reason, thumbnail) in [
        (
          'z.dwg',
          testDwg(bmp: testDib(60, 40)),
          'plik jest uszkodzony',
          'To tylko miniatura',
        ),
        (
          'bez.dwg',
          testDwg(),
          'plik jest uszkodzony',
          'nie ma zapisanej miniatury',
        ),
        (
          'wmf.dwg',
          testDwg(wmf: true),
          'plik jest uszkodzony',
          'tylko miniaturę w formacie WMF',
        ),
        (
          'r14.dwg',
          testDwg(version: 'AC1014', bmp: testDib(16, 16)),
          'od AutoCAD 2000 do AutoCAD 2018',
          'To tylko miniatura',
        ),
        (
          'stary.dwg',
          testDwg(version: 'AC1009'),
          'od AutoCAD 2000 do AutoCAD 2018',
          'sprzed AutoCAD R13',
        ),
        ('haslo.dwg', encrypted, 'chroniony hasłem', 'To tylko miniatura'),
        (
          'zly.dwg',
          testDwg(bmp: testDib(8, 8), breakSentinel: true),
          'plik jest uszkodzony',
          'Miniatury w tym pliku nie da się odczytać',
        ),
      ]) {
        await openDwg(tester, name, bytes);
        expect(_canvas, findsNothing, reason: name);
        expect(find.textContaining(reason), findsOneWidget, reason: name);
        expect(find.textContaining(thumbnail), findsOneWidget, reason: name);
        expect(
          find.bySemanticsLabel('Otwórz w innej aplikacji'),
          findsOneWidget,
          reason: name,
        );
        if (name == 'z.dwg') {
          expect(
            find.bySemanticsLabel('Miniatura rysunku z.dwg'),
            findsOneWidget,
          );
          expect(
            find.text('Rysunek DWG z AutoCAD 2018 (AC1032)'),
            findsOneWidget,
          );
        }
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
      }
    });
  });

  group('DWG bez karty', () {
    final sample = File('test/fixtures/dwg/BLOCKVISIBILITYPARAMETER.dwg')
        .readAsBytesSync();

    Future<void> pumpDwg(WidgetTester tester, DrawingSource source) async {
      await tester.pumpWidget(
        app(
          Scaffold(
            body: DwgPreview(bytes: sample, fileName: 'a.dwg', source: source),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('ponad limit danych: powód i miniatura', (tester) async {
      await pumpDwg(
        tester,
        DwgDrawingSource(sample, maxDecompressedBytes: 1024),
      );
      expect(_canvas, findsNothing);
      expect(
        find.text('Rysunek jest za duży, żeby pokazać go na tym urządzeniu.'),
        findsOneWidget,
      );
      expect(find.textContaining('AutoCAD 2018'), findsOneWidget);
    });

    testWidgets('inny błąd: ogólny powód', (tester) async {
      await pumpDwg(tester, _Throwing(StateError('brak pamięci')));
      expect(find.text('Nie udało się odczytać rysunku.'), findsOneWidget);
    });

    testWidgets('zamknięcie w trakcie przerywa odczyt', (tester) async {
      final source = _Waiting();
      await pumpDwg(tester, source);
      expect(find.text('Przygotowywanie rysunku…'), findsOneWidget);
      await tester.pumpWidget(app(const SizedBox()));
      expect(source.pacer?.cancelled, isTrue);
      source.done.completeError(const DrawingCancelled());
      await tester.pump();
    });

    test('wyjątek biblioteki wraca z osobnego wątku z typem', () async {
      DrawingWork.runner = compute;
      await expectLater(
        DwgDrawingSource(testDwg(version: 'AC1014')).load(DrawingPacer()),
        throwsA(isA<DwgUnsupportedVersionException>()),
      );
      final drawing = await DwgDrawingSource(sample).load(DrawingPacer());
      expect(drawing.dwg, isTrue);
      expect(drawing.spaces.first.entityCount, greaterThan(0));
    });
  });
}

final class _Throwing extends DrawingSource {
  _Throwing(this.error);
  final Error error;

  @override
  Future<Drawing> load(DrawingPacer pacer) async => throw error;
}

final class _Waiting extends DrawingSource {
  final done = Completer<Drawing>();
  DrawingPacer? pacer;

  @override
  Future<Drawing> load(DrawingPacer pacer) {
    this.pacer = pacer;
    return done.future;
  }
}
