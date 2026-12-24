// Pliki próbne to XML sklejany z kawałków: odstępy między nimi zmieniłyby treść.
// ignore_for_file: missing_whitespace_between_adjacent_strings
import 'dart:typed_data';

import 'package:flutchat/src/preview/archive/archive_preview.dart';
import 'package:flutchat/src/preview/document/document_preview.dart';
import 'package:flutchat/src/preview/document/document_work.dart';
import 'package:flutchat/src/preview/presentation/presentation_preview.dart';
import 'package:flutchat/src/preview/presentation/slide_blocks.dart';
import 'package:flutchat/src/preview/preview_formats.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../preview_harness.dart';
import 'presentation_fixtures.dart';

Future<R> _now<M, R>(
  ComputeCallback<M, R> callback,
  M message, {
  String? debugLabel,
}) async => callback(message);

const _title = 'type="title"';
const _body = 'idx="1"';
const _searchLabel = 'Szukaj w pliku';

/// Slajd z tytułem [title] i akapitami [lines] treści.
TestSlide _slide(
  String title,
  List<String> lines, {
  bool hidden = false,
  String? notes,
}) => TestSlide(
  '${title.isEmpty ? '' : shape(para(title), ph: _title)}'
  '${shape(lines.map(para).join(), ph: _body, id: 3)}',
  hidden: hidden,
  notes: notes,
);

/// Prezentacja z [count] slajdami, każdy z kilkoma akapitami.
Uint8List _deck(int count, {int lines = 8}) => pptxOf([
  for (var i = 1; i <= count; i++)
    _slide('Tytuł slajdu $i', [
      for (var j = 1; j <= lines; j++) 'Punkt $j na slajdzie $i',
    ]),
]);

/// Liczba na pasku narzędzi („N / M”).
String _position(WidgetTester tester) {
  final texts = find
      .descendant(
        of: find.byType(DocumentPreview),
        matching: find.byWidgetPredicate(
          (w) => w is Text && RegExp(r'^\d+ / \d+$').hasMatch(w.data ?? ''),
        ),
      )
      // Bez niewidocznego wzorca szerokości licznika.
      .hitTestable()
      .evaluate();
  return (texts.single.widget as Text).data!;
}

void main() {
  final clipboard = <String>[];
  final links = <String>[];

  setUp(() {
    DocumentWork.runner = _now;
    clipboard.clear();
    links.clear();
  });
  tearDown(() {
    DocumentWork.runner = compute;
    DocumentWork.chunked = kIsWeb;
  });

  test('rejestr: prezentacje osobno, dokumenty i archiwa bez zmian', () {
    for (final name in [
      'a.pptx',
      'a.PPSX',
      'a.pptm',
      'a.ppsm',
      'a.potx',
      'a.odp',
      'a.otp',
    ]) {
      expect(
        previewFormatFor(name, null),
        isA<PresentationPreviewFormat>(),
        reason: name,
      );
    }
    expect(
      previewFormatFor(
        'bez_rozszerzenia',
        'application/vnd.openxmlformats-officedocument.presentationml.presentation',
      ),
      isA<PresentationPreviewFormat>(),
    );
    expect(
      previewFormatFor('x', 'application/vnd.oasis.opendocument.presentation'),
      isA<PresentationPreviewFormat>(),
    );
    // Dokumenty, arkusze i modele zostają przy swoich podglądach.
    for (final name in ['a.docx', 'a.odt', 'a.epub']) {
      expect(
        previewFormatFor(name, null),
        isNot(isA<PresentationPreviewFormat>()),
        reason: name,
      );
      expect(
        previewFormatFor(name, null),
        isNot(isA<ArchivePreviewFormat>()),
        reason: name,
      );
    }
    for (final name in ['a.xlsx', 'a.ods', 'a.3mf']) {
      final format = previewFormatFor(name, null);
      expect(format, isNot(isA<PresentationPreviewFormat>()), reason: name);
      expect(format, isNot(isA<ArchivePreviewFormat>()), reason: name);
    }
    // Stary ppt nie ma podglądu.
    expect(previewFormatFor('a.ppt', null), isNull);
  });

  testWidgets('slajdy: zdanie o układzie, numery, nagłówki, Esc zamyka', (
    tester,
  ) async {
    await openPreview(
      tester,
      pptxOf([
        _slide('Plan', ['Pierwszy punkt']),
        _slide('', ['Sam tekst']),
      ]),
      'slajdy.pptx',
    );
    expect(find.textContaining('bez układu, animacji i przejść'), findsOne);
    expect(find.text('Plan'), findsOne);
    expect(find.text('Pierwszy punkt'), findsOne);
    expect(find.text('Slajd 1 z 2'), findsOne);
    expect(find.text('Slajd 2 z 2'), findsOne);
    // Tytuł jest nagłówkiem; slajd bez tytułu ma nagłówek z numerem.
    expect(
      tester.getSemantics(find.text('Plan')),
      matchesSemantics(label: 'Plan', isHeader: true),
    );
    expect(find.bySemanticsLabel('Slajd 2 z 2'), findsOne);
    expect(
      tester.getSemantics(find.text('Slajd 2 z 2')),
      matchesSemantics(label: 'Slajd 2 z 2', isHeader: true),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(DocumentPreview), findsNothing);
  });

  testWidgets('ukryty slajd: znacznik i etykieta; notatki prelegenta osobno', (
    tester,
  ) async {
    await openPreview(
      tester,
      pptxOf([
        _slide('Widoczny', ['A'], notes: para('Powiedz o budżecie.')),
        _slide('Schowany', ['B'], hidden: true),
      ]),
      'slajdy.pptx',
    );
    expect(find.text('Ukryty'), findsOne);
    expect(find.bySemanticsLabel('Slajd 2 z 2, slajd ukryty'), findsOne);
    expect(find.byType(SpeakerNotesView), findsOne);
    expect(
      find.descendant(
        of: find.byType(SpeakerNotesView),
        matching: find.text('Notatki prelegenta'),
      ),
      findsOne,
    );
    expect(
      find.descendant(
        of: find.byType(SpeakerNotesView),
        matching: find.text('Powiedz o budżecie.'),
      ),
      findsOne,
    );
    expect(
      tester.getSemantics(find.text('Notatki prelegenta')),
      matchesSemantics(label: 'Notatki prelegenta', isHeader: true),
    );
  });

  testWidgets('notatki z 12 mln znaków: widok bez zacięcia, nagłówek raz', (
    tester,
  ) async {
    final words = List.filled(2000000, 'słowo').join(' ');
    final watch = Stopwatch()..start();
    await openPreview(
      tester,
      pptxOf([
        _slide('Slajd', ['A'], notes: para(words)),
      ]),
      'notatki.pptx',
    );
    watch.stop();
    expect(find.text('Notatki prelegenta'), findsOne);
    // Przed poprawką notatki były jednym blokiem układanym w całości w wątku
    // interfejsu: ok. 40 s.
    expect(watch.elapsed, lessThan(const Duration(seconds: 10)));
  });

  testWidgets('pasek: poprzedni i następny slajd, licznik, spis slajdów', (
    tester,
  ) async {
    await openPreview(tester, _deck(5, lines: 14), 'duża.pptx');
    expect(_position(tester), '1 / 5');
    expect(find.bySemanticsLabel('Slajd 1 z 5'), findsWidgets);
    final previous = find.bySemanticsLabel('Poprzedni slajd');
    final next = find.bySemanticsLabel('Następny slajd');
    expect(
      tester.getSemantics(previous),
      // Na pierwszym slajdzie „poprzedni” jest wyłączony.
      isSemantics(
        label: 'Poprzedni slajd',
        isButton: true,
        hasEnabledState: true,
        isEnabled: false,
      ),
    );
    expect(
      tester.getSemantics(next),
      isSemantics(label: 'Następny slajd', isButton: true, isEnabled: true),
    );
    await tester.tap(next);
    await tester.pumpAndSettle();
    expect(_position(tester), '2 / 5');
    // Tytuł drugiego slajdu na górze treści.
    final top = tester.getRect(find.byType(Scrollable).last).top;
    expect(
      tester.getRect(find.text('Tytuł slajdu 2')).top,
      inInclusiveRange(top, top + 120),
    );
    await tester.tap(next);
    await tester.pumpAndSettle();
    await tester.tap(previous);
    await tester.pumpAndSettle();
    expect(_position(tester), '2 / 5');

    // Przewinięcie zmienia licznik: liczy się slajd na górze widoku (po End
    // koniec piątego slajdu jest przy dolnej krawędzi, a na górze czwarty).
    await tester.tap(find.text('Punkt 1 na slajdzie 2'));
    await tester.pumpAndSettle();
    await pressKey(tester, LogicalKeyboardKey.end);
    await tester.pump();
    expect(find.text('Punkt 14 na slajdzie 5'), findsOne);
    expect(_position(tester), '4 / 5');
    await tester.tap(next);
    await tester.pumpAndSettle();
    expect(_position(tester), '5 / 5');
    await pressKey(tester, LogicalKeyboardKey.home);
    await tester.pump();
    expect(_position(tester), '1 / 5');

    // PageDown dalej przewija treść.
    ScrollPosition content() =>
        tester.state<ScrollableState>(find.byType(Scrollable).last).position;
    final before = content().pixels;
    await pressKey(tester, LogicalKeyboardKey.pageDown);
    expect(content().pixels, greaterThan(before + 300));
    await pressKey(tester, LogicalKeyboardKey.pageUp);
    expect(content().pixels, before);

    // Spis slajdów: numer i tytuł; wybór przenosi do slajdu.
    await tester.tap(find.bySemanticsLabel('Spis slajdów'));
    await tester.pumpAndSettle();
    expect(find.text('4. Tytuł slajdu 4'), findsOne);
    await tester.tap(find.text('4. Tytuł slajdu 4'));
    await tester.pumpAndSettle();
    expect(_position(tester), '4 / 5');
  });

  testWidgets('przyciski za licznikiem slajdów stoją w miejscu', (
    tester,
  ) async {
    await openPreview(tester, _deck(12, lines: 2), 'dwanaście.pptx');
    final search = find.bySemanticsLabel(_searchLabel);
    final next = find.bySemanticsLabel('Następny slajd');
    final before = (tester.getRect(search), tester.getRect(next));
    expect(_position(tester), '1 / 12');
    await tester.tap(find.bySemanticsLabel('Spis slajdów'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('12. Tytuł slajdu 12'));
    await tester.pumpAndSettle();
    expect(_position(tester), '12 / 12');
    expect((tester.getRect(search), tester.getRect(next)), before);
  });

  testWidgets('spis: slajd bez tytułu jako „Slajd N”', (tester) async {
    await openPreview(
      tester,
      pptxOf([
        _slide('Wstęp', ['a']),
        _slide('', ['b']),
      ]),
      'slajdy.pptx',
    );
    await tester.tap(find.bySemanticsLabel('Spis slajdów'));
    await tester.pumpAndSettle();
    expect(find.text('1. Wstęp'), findsOne);
    expect(find.text('Slajd 2'), findsOne);
  });

  testWidgets('kopiowanie całości: numery slajdów i notatki w tekście', (
    tester,
  ) async {
    await openPreview(
      tester,
      pptxOf([
        _slide('Plan', ['Punkt'], notes: para('Notatka')),
        _slide('Koniec', ['Dziękuję']),
      ]),
      'slajdy.pptx',
      clipboard: clipboard,
    );
    await tester.tap(find.bySemanticsLabel('Kopiuj cały tekst'));
    await tester.pumpAndSettle();
    expect(clipboard, hasLength(1));
    final text = clipboard.single;
    expect(text, contains('— 1 —'));
    expect(text, contains('— 2 —'));
    expect(text.indexOf('Plan'), lessThan(text.indexOf('Dziękuję')));
    expect(text, contains('> Notatka'));
  });

  testWidgets('link ze slajdu idzie drogą linków wiadomości', (tester) async {
    await openPreview(
      tester,
      pptxOf([
        TestSlide(
          shape(
            para(run('strona', rChildren: '<a:hlinkClick r:id="rIdW"/>')),
            ph: _body,
          ),
          rels: {'rIdW': ('hyperlink', 'https://example.com/a', true)},
        ),
      ]),
      'link.pptx',
      links: links,
    );
    await tester.tap(find.text('strona'));
    await tester.pumpAndSettle();
    expect(links, ['https://example.com/a']);
  });

  testWidgets('komunikaty: hasło, stary ppt, uszkodzony, pusta', (
    tester,
  ) async {
    Uint8List ole(String stream) {
      final b = BytesBuilder()
        ..add(const [0xD0, 0xCF, 0x11, 0xE0, 0xA1, 0xB1, 0x1A, 0xE1])
        ..add(Uint8List(504));
      for (final c in stream.codeUnits) {
        b.add([c, 0]);
      }
      b.add(Uint8List(1024));
      return b.toBytes();
    }

    Future<void> close() async {
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
    }

    await openPreview(tester, ole('EncryptedPackage'), 'tajne.pptx');
    expect(find.textContaining('zabezpieczona hasłem'), findsOne);
    expect(_liveContainer(tester, 'zabezpieczona hasłem'), isTrue);
    await close();
    await openPreview(tester, ole('PowerPoint Document'), 'stara.pptx');
    expect(find.textContaining('stary format PowerPointa'), findsOne);
    await close();
    await openPreview(tester, Uint8List.fromList(List.filled(300, 7)), 'x.odp');
    expect(find.textContaining('Tej prezentacji nie da się'), findsOne);
    await close();
    await openPreview(tester, pptxOf([]), 'pusta.pptx');
    expect(find.text('Prezentacja nie ma slajdów.'), findsOne);
  });

  testWidgets('odp: slajdy i pasek jak w pptx', (tester) async {
    await openPreview(
      tester,
      odpOf([
        '${odpFrame('<text:p>Tytuł ODP</text:p>', cls: 'title')}${odpFrame('<text:p>Treść ODP</text:p>', y: 5)}',
        odpFrame('<text:p>Drugi</text:p>', cls: 'title'),
      ]),
      'pokaz.odp',
    );
    expect(find.text('Tytuł ODP'), findsOne);
    expect(find.text('Treść ODP'), findsOne);
    expect(_position(tester), '1 / 2');
  });

  testWidgets('320 px przy skali tekstu 2: bez przepełnień', (tester) async {
    await openPreview(
      tester,
      pptxOf([
        _slide(
          'Bardzo długi tytuł slajdu, który musi się zawinąć',
          ['Punkt'],
          hidden: true,
          notes: para('Notatka'),
        ),
        _slide('Drugi', ['b']),
      ]),
      'slajdy.pptx',
      size: const Size(320, 640),
      textScale: 2,
    );
    expect(tester.takeException(), isNull);
    // Przy dużym tekście uwagi zajmują ekran: slajd niżej.
    await tester.scrollUntilVisible(
      find.text('Ukryty'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(tester.takeException(), isNull);
    await tester.scrollUntilVisible(
      find.text('Notatka'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('RTL: strzałki slajdów odwrócone, bez przepełnień', (
    tester,
  ) async {
    await openPreview(
      tester,
      pptxOf([
        _slide('שלום', ['עולם']),
        _slide('שני', ['b']),
      ]),
      'rtl.pptx',
      rtl: true,
    );
    expect(tester.takeException(), isNull);
    // Następny slajd po lewej stronie poprzedniego.
    expect(
      tester.getCenter(find.bySemanticsLabel('Następny slajd')).dx,
      lessThan(tester.getCenter(find.bySemanticsLabel('Poprzedni slajd')).dx),
    );
    expect(
      Directionality.of(tester.element(find.text('עולם'))),
      TextDirection.rtl,
    );
  });

  testWidgets(
    'szukanie: trafienie na późnym slajdzie widoczne po klawiaturze ekranowej',
    (tester) async {
      await openPreview(tester, _deck(30), 'duża.pptx');
      await pressKey(tester, LogicalKeyboardKey.keyF, control: true);
      await tester.enterText(find.byType(EditableText).last, 'slajdzie 27');
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      expect(find.text('1 z 8'), findsOne);
      final match = find.byWidgetPredicate(
        (w) =>
            w is Text &&
            w.key is GlobalKey &&
            w.key.toString().contains('DocumentPreview.match'),
      );
      expect(match, findsOne);
      expect(tester.getRect(match).bottom, lessThanOrEqualTo(700));
      expect(_position(tester), '27 / 30');
      tester.view.viewInsets = const FakeViewPadding(bottom: 320);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();
      expect(tester.getRect(match).bottom, lessThanOrEqualTo(700 - 320));
      expect(tester.getRect(match).top, greaterThanOrEqualTo(0));
    },
  );

  testWidgets('web: odczyt w kawałkach kończy się prezentacją', (tester) async {
    DocumentWork.chunked = true;
    await openPreview(tester, _deck(300, lines: 3), 'web.pptx');
    expect(find.text('Tytuł slajdu 1'), findsOne);
    expect(_position(tester), '1 / 300');
  });
}

/// Czy tekst [part] leży w regionie na żywo z `container: true`.
bool _liveContainer(WidgetTester tester, String part) {
  final element = tester.element(find.textContaining(part));
  var found = false;
  element.visitAncestorElements((e) {
    final w = e.widget;
    if (w is Semantics && (w.properties.liveRegion ?? false) && w.container) {
      found = true;
      return false;
    }
    return true;
  });
  return found;
}
