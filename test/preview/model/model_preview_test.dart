import 'dart:math';

import 'package:flutchat/src/preview/model/model_engine.dart';
import 'package:flutchat/src/preview/model/model_mesh.dart';
import 'package:flutchat/src/preview/model/model_preview.dart';
import 'package:flutchat/src/preview/model/model_reader.dart';
import 'package:flutchat/src/preview/preview_formats.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../../../tool/model_samples.dart';
import '../../helpers/media_fakes.dart';
import '../../room/content/harness.dart';
import 'step/step_samples.dart';

final _server = Uri.parse('https://chat.example.com');

Message _withFile(String name, int size) => message(
  id: 'f1',
  attachments: [
    Attachment(
      type: 'file',
      title: name,
      titleLink: '/file-upload/F1/$name',
      size: size,
    ),
  ],
);

/// Silnik w wątku testu, który zapisuje, czy go zamknięto.
final class _Engine implements ModelEngine {
  _Engine([ModelLimits limits = modelLimits])
    : _inner = InlineModelEngine(sliced: false, limits: limits);

  final InlineModelEngine _inner;
  bool disposed = false;
  int renders = 0;
  final motions = <bool>[];
  final edges = <bool>[];

  @override
  Future<ModelSummary> load(Uint8List bytes, ModelFormat format) =>
      _inner.load(bytes, format);

  @override
  Future<ModelFrame> render(ModelFrameRequest request) {
    renders++;
    motions.add(request.motion);
    edges.add(request.style.edges);
    return _inner.render(request);
  }

  @override
  void dispose() {
    disposed = true;
    _inner.dispose();
  }
}

void main() {
  late ContentHarness h;
  late List<_Engine> engines;
  var limits = modelLimits;

  setUp(() {
    h = ContentHarness();
    engines = [];
    limits = modelLimits;
    ModelEngines.debugFactory = () => _Engine(limits)..let(engines.add);
    ModelPreview.debugFrames = 0;
  });
  tearDown(() {
    h.close();
    ModelEngines.debugFactory = null;
  });

  Future<void> open(
    WidgetTester tester,
    String name,
    List<int> bytes, {
    double width = 800,
    double height = 800,
    double textScale = 1,
  }) async {
    h.media.serve(_server.resolve('/file-upload/F1/$name'), FakeMedia(bytes));
    await h.pump(
      tester,
      _withFile(name, bytes.length),
      width: width,
      height: height,
      textScale: textScale,
    );
    await tester.tap(find.bySemanticsLabel(RegExp('^Podgląd pliku $name')));
    await tester.pumpAndSettle();
  }

  /// Etykieta, wartość i podpowiedź obszaru modelu dla czytnika.
  SemanticsData viewport(WidgetTester tester) => tester
      .getSemantics(find.bySemanticsLabel(RegExp('^Model 3D ')))
      .getSemanticsData();

  /// Pozwala dokończyć zamianę klatek na obrazy (prawdziwa asynchroniczność silnika).
  Future<void> settleFrames(WidgetTester tester) async {
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  group('rejestr formatów', () {
    test('rozszerzenie, typ z serwera i treść', () {
      for (final name in [
        'a.stl',
        'B.STL',
        'c.obj',
        'd.ply',
        'e.3mf',
        'f.step',
        'G.STP',
      ]) {
        expect(previewFormatFor(name, null), isA<ModelPreviewFormat>());
      }
      expect(previewFormatFor('model', 'model/stl'), isA<ModelPreviewFormat>());
      expect(
        previewFormatFor('druk', 'model/3mf; charset=binary'),
        isA<ModelPreviewFormat>(),
      );
      // Tekstowy STL z typem tekstowym dalej jest modelem.
      expect(
        previewFormatFor('a.stl', 'text/plain'),
        isA<ModelPreviewFormat>(),
      );
      const format = ModelPreviewFormat();
      expect(format.accepts(Uint8List.fromList(tinyPng)), isFalse);
      expect(format.accepts(threeMf(cube(1))), isTrue);
      expect(format.accepts(stlBinary(cube(1))), isTrue);
    });
  });

  group('podgląd', () {
    testWidgets('STL: wymiary bez jednostki, liczba trójkątów, opis, Esc', (
      tester,
    ) async {
      await open(tester, 'kostka.stl', stlBinary(cube(20)));
      expect(
        find.text(
          '20 × 20 × 20 (plik STL nie zapisuje jednostki) · 12 trójkątów',
        ),
        findsOneWidget,
      );
      final data = viewport(tester);
      expect(
        data.label,
        'Model 3D kostka.stl: 20 × 20 × 20 (plik STL nie zapisuje jednostki), '
        '12 trójkątów',
      );
      expect(data.value, 'Widok ukośny, powiększenie 100%');
      expect(data.hint, startsWith('Przeciągnij, żeby obrócić'));
      // Klawiatura od razu steruje modelem.
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'ModelViewport');

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel(RegExp('^Model 3D ')), findsNothing);
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'FileCard');
      // Silnik (wątek z modelem) zamknięty razem z podglądem.
      expect(engines.single.disposed, isTrue);
    });

    testWidgets('3MF: jednostka z pliku, ułamki i separator tysięcy', (
      tester,
    ) async {
      await open(
        tester,
        'czesc.3mf',
        threeMf(tetrahedron(12.5, 0.25, 3), unit: 'centimeter'),
      );
      expect(find.text('12,5 × 0,25 × 3 cm · 4 trójkąty'), findsOneWidget);
      final big = stlBinary(sphere(10, rings: 30, segments: 40));
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      await open(tester, 'kula.stl', big);
      expect(find.textContaining(RegExp(r'2\s320 trójkątów')), findsOneWidget);
    });

    testWidgets('klawiatura: widoki, powiększenie, obrót, dopasowanie, '
        'krawędzie', (tester) async {
      await open(tester, 'kostka.stl', stlBinary(cube(20)));
      Future<void> key(LogicalKeyboardKey k) async {
        await tester.sendKeyEvent(k);
        await tester.pump();
      }

      await key(LogicalKeyboardKey.digit2);
      expect(viewport(tester).value, 'Widok z góry, powiększenie 100%');
      await key(LogicalKeyboardKey.equal);
      expect(viewport(tester).value, 'Widok z góry, powiększenie 125%');
      await key(LogicalKeyboardKey.minus);
      await key(LogicalKeyboardKey.minus);
      expect(viewport(tester).value, 'Widok z góry, powiększenie 80%');
      await key(LogicalKeyboardKey.digit0);
      expect(viewport(tester).value, 'Widok z góry, powiększenie 100%');
      await key(LogicalKeyboardKey.arrowLeft);
      expect(viewport(tester).value, 'Widok własny, powiększenie 100%');
      await key(LogicalKeyboardKey.digit3);
      expect(viewport(tester).value, 'Widok z boku, powiększenie 100%');
      // Shift ze strzałką przesuwa: widok zostaje.
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await key(LogicalKeyboardKey.arrowUp);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      expect(viewport(tester).value, 'Widok z boku, powiększenie 100%');
      await key(LogicalKeyboardKey.digit1);
      expect(viewport(tester).value, 'Widok z przodu, powiększenie 100%');
      await key(LogicalKeyboardKey.digit4);
      expect(viewport(tester).value, 'Widok ukośny, powiększenie 100%');

      bool edgesOn() => tester
          .getSemantics(find.bySemanticsLabel('Krawędzie'))
          .getSemanticsData()
          .flagsCollection
          .isSelected
          .toBoolOrNull()!;
      expect(edgesOn(), isTrue);
      await key(LogicalKeyboardKey.keyE);
      expect(edgesOn(), isFalse);
      await tester.pumpAndSettle();
    });

    testWidgets('przyciski: widok z menu, powiększenie, obrót, tryb '
        'przesuwania', (tester) async {
      await open(tester, 'kostka.stl', stlBinary(cube(20)));
      await tester.tap(find.bySemanticsLabel('Widok'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('z boku'));
      await tester.pumpAndSettle();
      expect(viewport(tester).value, 'Widok z boku, powiększenie 100%');
      await tester.tap(find.bySemanticsLabel('Powiększ'));
      await tester.pump();
      expect(viewport(tester).value, 'Widok z boku, powiększenie 125%');
      await tester.tap(find.bySemanticsLabel('Pomniejsz'));
      await tester.tap(find.bySemanticsLabel('Pomniejsz'));
      await tester.pump();
      expect(viewport(tester).value, 'Widok z boku, powiększenie 80%');
      await tester.tap(find.bySemanticsLabel('Dopasuj do okna'));
      await tester.pump();
      expect(viewport(tester).value, 'Widok z boku, powiększenie 100%');
      await tester.tap(find.bySemanticsLabel('Obróć w górę'));
      await tester.pump();
      expect(viewport(tester).value, 'Widok własny, powiększenie 100%');

      expect(find.bySemanticsLabel('Przesuń w lewo'), findsNothing);
      await tester.tap(find.bySemanticsLabel('Przesuwanie zamiast obracania'));
      await tester.pump();
      expect(find.bySemanticsLabel('Obróć w lewo'), findsNothing);
      await tester.tap(find.bySemanticsLabel('Przesuń w lewo'));
      await tester.pumpAndSettle();
      expect(viewport(tester).value, 'Widok własny, powiększenie 100%');
    });

    testWidgets('mysz i dotyk: przeciąganie obraca, kółko i szczypanie '
        'powiększają, dwa palce przesuwają', (tester) async {
      await open(tester, 'kostka.stl', stlBinary(cube(20)));
      final center = tester.getCenter(
        find.bySemanticsLabel(RegExp('^Model 3D ')),
      );
      await tester.dragFrom(center, const Offset(60, 0));
      await tester.pump();
      expect(viewport(tester).value, 'Widok własny, powiększenie 100%');

      await tester.sendKeyEvent(LogicalKeyboardKey.digit2);
      await tester.pump();
      // Prawy przycisk przesuwa: widok z góry zostaje.
      final right = await tester.startGesture(
        center,
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryMouseButton,
      );
      await right.moveBy(const Offset(40, 10));
      await right.moveBy(const Offset(40, 10));
      await right.up();
      await tester.pump();
      expect(viewport(tester).value, 'Widok z góry, powiększenie 100%');

      final mouse = TestPointer(1, PointerDeviceKind.mouse);
      await tester.sendEventToBinding(mouse.hover(center));
      await tester.sendEventToBinding(mouse.scroll(const Offset(0, -300)));
      await tester.pump();
      expect(viewport(tester).value, 'Widok z góry, powiększenie 200%');

      final a = await tester.startGesture(center - const Offset(50, 0));
      final b = await tester.startGesture(center + const Offset(50, 0));
      await tester.pump();
      await a.moveBy(const Offset(-25, 0));
      await b.moveBy(const Offset(25, 0));
      await tester.pump();
      await a.moveBy(const Offset(-25, 0));
      await b.moveBy(const Offset(25, 0));
      await a.up();
      await b.up();
      await tester.pump();
      expect(viewport(tester).value, 'Widok z góry, powiększenie 400%');
      await tester.pumpAndSettle();
    });

    testWidgets('po zatrzymaniu jeden dokładny obraz i zero klatek', (
      tester,
    ) async {
      await open(tester, 'kula.stl', stlBinary(sphere(10)));
      await settleFrames(tester);
      final engine = engines.single;
      expect(engine.motions.last, isFalse);
      expect(ModelPreview.debugFrames, greaterThan(0));
      expect(tester.binding.hasScheduledFrame, isFalse);

      // Ruch: klatki w ruchu, po chwili jedna dokładna, potem cisza.
      final before = engine.renders;
      final center = tester.getCenter(
        find.bySemanticsLabel(RegExp('^Model 3D ')),
      );
      final drag = await tester.startGesture(center);
      for (var i = 0; i < 5; i++) {
        await drag.moveBy(const Offset(12, 4));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump(const Duration(milliseconds: 16));
      }
      await drag.up();
      await settleFrames(tester);
      final after = engine.motions.sublist(before);
      expect(after, contains(true));
      expect(after.last, isFalse);
      expect(after.where((m) => !m), hasLength(1));
      final frames = ModelPreview.debugFrames;
      final renders = engine.renders;
      await settleFrames(tester);
      expect(engine.renders, renders);
      expect(ModelPreview.debugFrames, frames);
      expect(tester.binding.hasScheduledFrame, isFalse);
    });

    testWidgets('przełączenie krawędzi rysuje obraz z nowym ustawieniem', (
      tester,
    ) async {
      await open(tester, 'kostka.stl', stlBinary(cube(20)));
      await settleFrames(tester);
      final engine = engines.single;
      expect(engine.edges.last, isTrue);

      await tester.sendKeyEvent(LogicalKeyboardKey.keyE);
      await settleFrames(tester);
      expect(engine.edges.last, isFalse);

      await tester.tap(find.bySemanticsLabel('Krawędzie'));
      await settleFrames(tester);
      expect(engine.edges.last, isTrue);
      expect(engine.motions.last, isFalse);
    });

    testWidgets('STEP: bryły z wymiarami w mm, opis i krawędzie', (
      tester,
    ) async {
      await open(tester, 'czesci.step', brepShowcaseFile());
      expect(find.textContaining('30,5 × 21,5 × 14 mm'), findsOneWidget);
      final data = viewport(tester);
      expect(
        data.label,
        startsWith('Model 3D czesci.step: 30,5 × 21,5 × 14 mm'),
      );
      expect(find.textContaining('Model jest niepełny'), findsNothing);
      expect(find.bySemanticsLabel('Krawędzie'), findsOneWidget);
    });

    testWidgets('STEP z pominiętymi ścianami: wyróżniona uwaga z liczbą', (
      tester,
    ) async {
      final ring = [
        for (var i = 0; i <= 1001; i++)
          [10 * cos(i * 0.1), 10 * sin(i * 0.1), 0.0],
      ];
      final bad = brepSingleFaceFile(
        (w) => bsplineCurve(w, 1000, ring, [1001, 1001], [0, 1]),
        ring.first,
      );
      await open(
        tester,
        'niepelny.stp',
        combinedFile(
          [brepBoxFile(10, 10, 10), bad],
          [
            [0, 0, 0],
            [20, 0, 0],
          ],
        ),
      );
      expect(
        find.textContaining(
          'Model jest niepełny: pominięto 1 ścianę z 7, których podgląd nie '
          'umie pokazać.',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('„Otwórz w innej aplikacji”'), findsOneWidget);
    });

    testWidgets('uwagi: pominięte trójkąty i obcięty plik', (tester) async {
      await open(
        tester,
        'zly.stl',
        stlLying(declared: 20, actual: 12, broken: true),
      );
      expect(
        find.textContaining('Plik jest obcięty: widać tylko to'),
        findsOneWidget,
      );
      expect(
        find.textContaining('Pominięto 2 uszkodzone trójkąty'),
        findsOneWidget,
      );
      expect(find.textContaining('10 trójkątów'), findsOneWidget);
    });

    testWidgets('wąskie okno 320 i tekst w skali 2 bez przepełnień', (
      tester,
    ) async {
      await open(
        tester,
        'kostka.stl',
        stlBinary(cube(20)),
        width: 320,
        textScale: 2,
      );
      expect(tester.takeException(), isNull);
      expect(find.bySemanticsLabel('Krawędzie'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('^Model 3D ')), findsOneWidget);
      // Każdy przycisk z etykietą dla czytnika.
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    });
    testWidgets('telefon poziomo, tekst w skali 2 i uwagi bez przepełnień', (
      tester,
    ) async {
      await open(
        tester,
        'zly.stl',
        stlLying(declared: 20, actual: 12, broken: true),
        width: 640,
        height: 360,
        textScale: 2,
      );
      expect(tester.takeException(), isNull);
      expect(find.bySemanticsLabel(RegExp('^Model 3D ')), findsOneWidget);
    });
  });

  group('pliki, których nie da się pokazać', () {
    testWidgets('uszkodzony 3MF, pusty OBJ, cykl składowych', (tester) async {
      await open(tester, 'zly.3mf', threeMf(cube(1)).sublist(0, 200));
      expect(
        find.text(
          'Nie udało się odczytać modelu: plik jest uszkodzony albo ma inny '
          'format. Zapisz go albo otwórz w innej aplikacji.',
        ),
        findsOneWidget,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      await open(tester, 'pusty.obj', 'v 0 0 0\nv 1 1 1\n'.codeUnits);
      expect(
        find.text('Ten plik nie zawiera żadnych trójkątów do pokazania.'),
        findsOneWidget,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      await open(tester, 'cykl.3mf', threeMfCycle());
      expect(
        find.textContaining('odwołują się same do siebie'),
        findsOneWidget,
      );
    });

    testWidgets('limit trójkątów i bomba zip z drogą obejścia', (tester) async {
      limits = const ModelLimits(maxTriangles: 1000, maxUnpacked: 1 << 20);
      await open(tester, 'kula.stl', stlBinary(sphere(10)));
      expect(
        find.textContaining(
          RegExp(
            r'^Model ma ponad 1\s?000 trójkątów, a podgląd pokazuje najwyżej '
            r'tyle\. Zapisz go albo otwórz w programie do modeli 3D\.$',
          ),
        ),
        findsOneWidget,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      await open(tester, 'bomba.3mf', zipBomb(3));
      expect(
        find.textContaining('Plik 3MF po rozpakowaniu miałby ponad 3'),
        findsOneWidget,
      );
      expect(find.textContaining('najwyżej 1 MB'), findsOneWidget);
    });

    testWidgets('STEP bez brył i STEP-XML', (tester) async {
      final w = StepWriter();
      final ctx = w.context();
      final c = w.add("CIRCLE('',#${w.placement([0, 0, 0])},5.)");
      final set = w.add("GEOMETRIC_CURVE_SET('',(#$c))");
      w.add(
        "GEOMETRICALLY_BOUNDED_WIREFRAME_SHAPE_REPRESENTATION('',(#$set),#$ctx)",
      );
      await open(tester, 'rysunek.step', w.bytes());
      expect(
        find.textContaining('nie zawiera brył ani powierzchni do pokazania'),
        findsOneWidget,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      await open(
        tester,
        'xml.step',
        '<?xml version="1.0"?><iso_10303_28/>'.codeUnits,
      );
      expect(
        find.textContaining('Nie udało się odczytać modelu'),
        findsOneWidget,
      );
    });

    testWidgets('PNG z rozszerzeniem .stl', (tester) async {
      await open(tester, 'obraz.stl', tinyPng);
      expect(
        find.textContaining('Tego pliku nie da się pokazać'),
        findsOneWidget,
      );
      expect(engines, isEmpty);
    });
  });
}

extension<T> on T {
  void let(void Function(T) f) => f(this);
}
