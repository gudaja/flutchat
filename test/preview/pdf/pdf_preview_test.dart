// MED-14: podgląd PDF z prawdziwym PDFium (biblioteka natywna z pakietu pdfium_dart, jak
// w programie). Praca PDFium idzie w osobnym wątku, więc testy czekają w prawdziwym czasie
// (`pumpUntil`).
import 'dart:convert';

import 'package:flutchat/src/preview/pdf/pdf_preview.dart';
import 'package:flutchat/src/preview/preview_formats.dart';
import 'package:flutchat/src/preview/text/text_preview.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import '../../helpers/media_fakes.dart';
import '../../room/content/harness.dart';
import 'pdf_helpers.dart';
import 'pdf_samples.dart';

final _server = Uri.parse('https://chat.example.com');

Message _withFile(String name, {int? size}) => message(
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

Uri _url(String name) => _server.resolve('/file-upload/F1/$name');

/// Etykieta przeglądarki stron dla czytnika („Strona N z M”).
String? pageLabel(WidgetTester tester) => tester
    .widgetList<Semantics>(find.byType(Semantics))
    .map((s) => s.properties.label)
    .firstWhere(
      (l) => l != null && l.startsWith('Strona '),
      orElse: () => null,
    );

/// Czeka, aż etykieta bieżącej strony będzie równa [label] (przewijanie trwa
/// w prawdziwym czasie, pod obciążeniem dłużej), i sprawdza ją.
Future<void> expectPage(WidgetTester tester, String label) async {
  final end = DateTime.now().add(const Duration(seconds: 30));
  while (pageLabel(tester) != label && DateTime.now().isBefore(end)) {
    await settle(tester, rounds: 1);
  }
  expect(pageLabel(tester), label);
}

/// Czy strona [page] (od 1) jest choć częściowo w widoku.
bool pageVisible(WidgetTester tester, int page) {
  final controller = tester
      .widget<PdfViewer>(find.byType(PdfViewer))
      .controller!;
  return controller.visibleRect.overlaps(
    controller.layout.pageLayouts[page - 1],
  );
}

/// Pozycja spisu treści (tekst stron też bywa w drzewie, np. jako semantyka).
Finder outlineItem(String title) =>
    find.descendant(of: find.byType(ListView), matching: find.text(title));

int _zoomPercent(WidgetTester tester) {
  final text = tester
      .widgetList<Text>(find.byType(Text))
      .map((t) => t.data ?? '')
      .firstWhere((t) => RegExp(r'^\d+%$').hasMatch(t));
  return int.parse(text.substring(0, text.length - 1));
}

void main() {
  late ContentHarness h;

  setUpAll(warmUpPdfEngine);
  setUp(() => h = ContentHarness());
  tearDown(() => h.close());

  Future<void> openPdf(
    WidgetTester tester,
    String name,
    Uint8List bytes, {
    double width = 1000,
    double height = 800,
  }) async {
    h.media.serve(_url(name), FakeMedia(bytes));
    await h.pump(
      tester,
      _withFile(name, size: bytes.length),
      width: width,
      height: height,
    );
    await tester.tap(find.bySemanticsLabel(RegExp('^Podgląd pliku $name')));
    await tester.pump();
  }

  Future<void> closePreview(WidgetTester tester) async {
    await tester.tap(find.bySemanticsLabel('Zamknij').last);
    await settle(tester, rounds: 5);
  }

  group('rozpoznanie', () {
    test('rozszerzenie, typ bez rozszerzenia i sygnatura', () {
      expect(previewFormatFor('Plan.PDF', null), isA<PdfPreviewFormat>());
      expect(
        previewFormatFor('plan.pdf', 'text/plain'),
        isA<PdfPreviewFormat>(),
      );
      expect(
        previewFormatFor('skan', 'application/pdf'),
        isA<PdfPreviewFormat>(),
      );
      // Rozszerzenie wygrywa z typem z serwera.
      expect(
        previewFormatFor('notatka.txt', 'application/pdf'),
        isA<TextPreviewFormat>(),
      );
      const format = PdfPreviewFormat();
      expect(format.accepts(samplePdf(const [SamplePage()])), isTrue);
      expect(format.accepts(utf8.encode('to nie jest PDF')), isFalse);
      expect(format.accepts(Uint8List(0)), isFalse);
      // Śmieci przed nagłówkiem: do 1024 bajtów tak, dalej nie.
      expect(
        format.accepts(
          Uint8List.fromList([
            ...List.filled(500, 0x20),
            ...'%PDF-1.4'.codeUnits,
          ]),
        ),
        isTrue,
      );
      expect(
        format.accepts(
          Uint8List.fromList([
            ...List.filled(1100, 0x20),
            ...'%PDF-1.4'.codeUnits,
          ]),
        ),
        isFalse,
      );
    });
  });

  group('otwarcie', () {
    testWidgets(
      'strony, liczba stron, spis treści; zamknięcie zwalnia dokument',
      (tester) async {
        final before = openPdfDocuments;
        await openPdf(tester, 'raport.pdf', richSamplePdf());
        await pumpUntil(tester, find.text('z 6'));
        await pumpUntil(tester, find.bySemanticsLabel('Strona 1 z 6'));
        // Spis treści przychodzi po sprawdzeniu (pdfOutlineIsSafe).
        await pumpUntil(tester, find.bySemanticsLabel('Spis treści'));
        expect(find.bySemanticsLabel('Spis treści'), findsOneWidget);
        expect(find.bySemanticsLabel('Powiększ'), findsOneWidget);
        expect(openPdfDocuments, before + 1);

        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await settle(tester, rounds: 5);
        expect(find.text('z 6'), findsNothing);
        expect(openPdfDocuments, before);
      },
    );

    testWidgets('plik .pdf, który nie jest PDF: komunikat bez otwierania', (
      tester,
    ) async {
      await openPdf(tester, 'faktura.pdf', utf8.encode('<html>blad</html>'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Tego pliku nie da się pokazać'),
        findsOneWidget,
      );
    });

    testWidgets('losowe bajty po nagłówku: komunikat o uszkodzeniu', (
      tester,
    ) async {
      await openPdf(tester, 'zepsuty.pdf', garbagePdf());
      await pumpUntil(
        tester,
        find.textContaining('Tego dokumentu PDF nie da się otworzyć'),
      );
      final notice = tester.getSemantics(
        find.textContaining('Tego dokumentu PDF nie da się otworzyć'),
      );
      expect(notice.flagsCollection.isLiveRegion, isTrue);
      // Esc dalej zamyka ekran.
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.textContaining('Tego dokumentu PDF'), findsNothing);
    });

    testWidgets(
      'obcięty plik: PDFium odbudowuje to, co się da, albo komunikat',
      (tester) async {
        await openPdf(tester, 'obciety.pdf', truncatedPdf());
        final pages = find.textContaining(RegExp(r'^z \d+$'));
        final failed = find.textContaining('Tego dokumentu PDF nie da się');
        await pumpUntil(
          tester,
          find.byWidgetPredicate(
            (_) => pages.evaluate().isNotEmpty || failed.evaluate().isNotEmpty,
          ),
        );
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('hasło', () {
    testWidgets('pytanie, złe hasło z komunikatem, dobre otwiera', (
      tester,
    ) async {
      await openPdf(tester, 'tajne.pdf', passwordPdf());
      await pumpUntil(tester, find.text('Dokument jest chroniony hasłem.'));
      expect(
        find.text('Nieprawidłowe hasło. Spróbuj jeszcze raz.'),
        findsNothing,
      );
      final field = find.byType(EditableText);
      expect(tester.widget<EditableText>(field).obscureText, isTrue);
      // Fokus od razu w polu hasła.
      expect(tester.widget<EditableText>(field).focusNode.hasFocus, isTrue);

      await tester.enterText(field, 'zle-haslo');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await pumpUntil(
        tester,
        find.text('Nieprawidłowe hasło. Spróbuj jeszcze raz.'),
      );
      final wrong = tester.getSemantics(
        find.text('Nieprawidłowe hasło. Spróbuj jeszcze raz.'),
      );
      expect(wrong.flagsCollection.isLiveRegion, isTrue);
      // Pole jest puste po próbie: hasło nie zostaje w pamięci widżetu.
      expect(tester.widget<EditableText>(field).controller.text, isEmpty);

      await tester.enterText(find.byType(EditableText), samplePassword);
      await tester.pump();
      await tester.tap(find.text('Otwórz'));
      await pumpUntil(tester, find.text('z 1'));
      expect(find.text('Dokument jest chroniony hasłem.'), findsNothing);
    });

    testWidgets(
      'anulowanie zostawia dokument zamknięty, można spróbować znowu',
      (tester) async {
        await openPdf(tester, 'tajne.pdf', passwordPdf());
        await pumpUntil(tester, find.text('Dokument jest chroniony hasłem.'));
        await tester.tap(find.text('Anuluj'));
        await pumpUntil(
          tester,
          find.text('Dokument zostaje zamknięty bez hasła.'),
        );
        expect(find.byType(EditableText), findsNothing);

        await tester.tap(find.text('Wpisz hasło'));
        await pumpUntil(tester, find.text('Dokument jest chroniony hasłem.'));
        // Esc w polu hasła anuluje pytanie, kolejny zamyka ekran.
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await pumpUntil(
          tester,
          find.text('Dokument zostaje zamknięty bez hasła.'),
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(
          find.text('Dokument zostaje zamknięty bez hasła.'),
          findsNothing,
        );
      },
    );

    testWidgets('zamknięcie ekranu w trakcie pytania nic nie zostawia', (
      tester,
    ) async {
      final before = openPdfDocuments;
      await openPdf(tester, 'tajne.pdf', passwordPdf());
      await pumpUntil(tester, find.text('Dokument jest chroniony hasłem.'));
      await closePreview(tester);
      expect(find.text('Dokument jest chroniony hasłem.'), findsNothing);
      expect(openPdfDocuments, before);
    });
  });

  group('przeglądanie', () {
    testWidgets(
      'powiększanie przyciskami, skrótami i dopasowanie do szerokości',
      (tester) async {
        await openPdf(tester, 'raport.pdf', richSamplePdf());
        await pumpUntil(tester, find.bySemanticsLabel('Strona 1 z 6'));
        await settle(tester);
        final start = _zoomPercent(tester);

        await tester.tap(find.bySemanticsLabel('Powiększ'));
        await settle(tester);
        final zoomed = _zoomPercent(tester);
        expect(zoomed, greaterThan(start));

        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.minus);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        await settle(tester);
        expect(_zoomPercent(tester), lessThan(zoomed));

        await tester.tap(find.bySemanticsLabel('Pomniejsz'));
        await settle(tester);
        await tester.tap(find.bySemanticsLabel('Dopasuj do szerokości'));
        await settle(tester);
        // Strona A4 (595 pt) na szerokość widoku 1000 px bez marginesów.
        final fit = _zoomPercent(tester);
        expect(fit, inInclusiveRange(150, 170));
        expect(find.bySemanticsLabel('Powiększenie $fit%'), findsOneWidget);
      },
    );

    testWidgets('spis treści obok stron zachowuje dopasowanie do szerokości', (
      tester,
    ) async {
      await openPdf(tester, 'raport.pdf', richSamplePdf());
      await pumpUntil(tester, find.bySemanticsLabel('Spis treści'));
      await settle(tester);
      final wide = _zoomPercent(tester);
      await tester.tap(find.bySemanticsLabel('Spis treści'));
      await settle(tester);
      // Widok węższy o panel (280 px): strona dalej mieści się na szerokość.
      final narrow = _zoomPercent(tester);
      expect(narrow, lessThan(wide * 0.8));
      await tester.tap(find.bySemanticsLabel('Spis treści'));
      await settle(tester);
      expect(_zoomPercent(tester), closeTo(wide, 2));

      // Powiększenie wybrane ręcznie zostaje.
      await tester.tap(find.bySemanticsLabel('Powiększ'));
      await settle(tester);
      final manual = _zoomPercent(tester);
      await tester.tap(find.bySemanticsLabel('Spis treści'));
      await settle(tester);
      expect(_zoomPercent(tester), manual);
    });

    testWidgets('klawiatura ekranowa i obrót nie zmniejszają strony', (
      tester,
    ) async {
      await openPdf(
        tester,
        'raport.pdf',
        richSamplePdf(),
        width: 400,
        height: 800,
      );
      await pumpUntil(tester, find.bySemanticsLabel('Strona 1 z 6'));
      await settle(tester);
      final portrait = _zoomPercent(tester);
      final view = tester.view;
      view.viewInsets = FakeViewPadding(bottom: 300 * view.devicePixelRatio);
      addTearDown(view.resetViewInsets);
      await settle(tester);
      expect(_zoomPercent(tester), portrait);
      view.viewInsets = FakeViewPadding.zero;
      await settle(tester);
      expect(_zoomPercent(tester), portrait);

      // Obrót: strona dopasowana do szerokości dalej jest do niej dopasowana.
      final size = view.physicalSize;
      view.physicalSize = Size(size.height, size.width);
      await settle(tester);
      expect(_zoomPercent(tester), closeTo(portrait * 2, 4));
      view.physicalSize = size;
      await settle(tester);
      expect(_zoomPercent(tester), closeTo(portrait, 2));
    });

    testWidgets('skok do strony z pola numeru', (tester) async {
      await openPdf(tester, 'dlugi.pdf', manyPagesPdf(40));
      await pumpUntil(tester, find.text('z 40'));
      await settle(tester);
      final field = find.descendant(
        of: find.byWidgetPredicate(
          (w) => w is RcTextField && w.semanticLabel == 'Numer strony',
        ),
        matching: find.byType(EditableText),
      );
      await tester.tap(field);
      await tester.enterText(field, '25');
      await tester.testTextInput.receiveAction(TextInputAction.go);
      await expectPage(tester, 'Strona 25 z 40');
      // Za duży numer: ostatnia strona.
      await tester.tap(field);
      await tester.enterText(field, '999');
      await tester.testTextInput.receiveAction(TextInputAction.go);
      await expectPage(tester, 'Strona 40 z 40');
      expect(tester.widget<EditableText>(field).controller.text, '40');
    });

    testWidgets('szukanie: Ctrl+F, Enter i F3 dalej, Shift wstecz, Esc', (
      tester,
    ) async {
      await openPdf(tester, 'raport.pdf', richSamplePdf());
      await pumpUntil(tester, find.bySemanticsLabel('Strona 1 z 6'));
      await settle(tester);

      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();
      final field = find.descendant(
        of: find.byType(RcSearchField),
        matching: find.byType(EditableText),
      );
      expect(tester.widget<EditableText>(field).focusNode.hasFocus, isTrue);

      await tester.enterText(field, 'kiwi');
      await pumpUntil(tester, find.text('1 z 2'));
      final status = tester.getSemantics(find.text('1 z 2'));
      expect(status.flagsCollection.isLiveRegion, isTrue);
      await settle(tester);
      expect(pageVisible(tester, 2), isTrue);

      await tester.testTextInput.receiveAction(TextInputAction.search);
      await pumpUntil(tester, find.text('2 z 2'));
      await settle(tester);
      expect(pageVisible(tester, 5), isTrue);
      expect(pageVisible(tester, 2), isFalse);

      await tester.sendKeyEvent(LogicalKeyboardKey.f3);
      await pumpUntil(tester, find.text('1 z 2'));
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.f3);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await pumpUntil(tester, find.text('2 z 2'));

      await tester.enterText(field, 'ananas');
      await pumpUntil(tester, find.text('Brak trafień'));

      // Esc zamyka szukanie, drugi Esc ekran.
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(find.byType(RcSearchField), findsNothing);
      expect(find.text('z 6'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await settle(tester, rounds: 3);
      expect(find.text('z 6'), findsNothing);
    });

    testWidgets('szukanie na telefonie: przyciski nie skaczą z licznikiem', (
      tester,
    ) async {
      // 360 dp: pole w pierwszym rzędzie, przyciski w drugim. Zmiana długości licznika
      // („1 z ponad 354” → „1 z 354”) przesuwała je pod palcem.
      await openPdf(tester, 'raport.pdf', richSamplePdf(), width: 360);
      await pumpUntil(tester, find.bySemanticsLabel('Strona 1 z 6'));
      await settle(tester);
      await tester.tap(find.bySemanticsLabel('Szukaj w pliku').first);
      await tester.pump();

      List<Offset> buttons() => [
        for (final label in ['Poprzednie trafienie', 'Następne trafienie'])
          tester.getCenter(find.bySemanticsLabel(label).last),
        tester.getCenter(find.bySemanticsLabel('Zamknij szukanie').last),
      ];
      final before = buttons();

      final field = find.descendant(
        of: find.byType(RcSearchField),
        matching: find.byType(EditableText),
      );
      await tester.enterText(field, 'kiwi');
      await pumpUntil(tester, find.text('1 z 2'));
      expect(buttons(), before);
      await tester.enterText(field, 'ananas');
      await pumpUntil(tester, find.text('Brak trafień'));
      expect(buttons(), before);
      expect(tester.takeException(), isNull);
    });

    testWidgets('spis treści: wcięcia, przejście do rozdziału, Esc zamyka', (
      tester,
    ) async {
      await openPdf(tester, 'raport.pdf', richSamplePdf());
      await pumpUntil(tester, find.bySemanticsLabel('Spis treści'));
      await settle(tester);
      await tester.tap(find.bySemanticsLabel('Spis treści'));
      await tester.pump();
      expect(outlineItem('Wstep'), findsOneWidget);
      final top = tester.getTopLeft(outlineItem('Rozdzialy'));
      final child = tester.getTopLeft(outlineItem('Rozdzial drugi'));
      expect(child.dx, greaterThan(top.dx));
      // Fokus na pierwszej pozycji spisu.
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'PdfPreview.outline',
      );

      await tester.tap(outlineItem('Rozdzial drugi'));
      await expectPage(tester, 'Strona 5 z 6');
      // Szeroki ekran: panel zostaje obok stron.
      expect(outlineItem('Wstep'), findsOneWidget);

      await tester.tap(outlineItem('Wstep'));
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(outlineItem('Wstep'), findsNothing);
      expect(find.text('z 6'), findsOneWidget);
    });

    testWidgets('wąski ekran: spis zasłania strony i zamyka się po wyborze', (
      tester,
    ) async {
      await openPdf(tester, 'raport.pdf', richSamplePdf(), width: 400);
      await pumpUntil(tester, find.bySemanticsLabel('Spis treści'));
      await settle(tester);
      await tester.tap(find.bySemanticsLabel('Spis treści'));
      await tester.pump();
      await tester.tap(outlineItem('Rozdzial pierwszy'));
      await expectPage(tester, 'Strona 2 z 6');
      expect(outlineItem('Wstep'), findsNothing);
    });

    testWidgets(
      'link do adresu: ostrzeżenie, potem droga linków z wiadomości',
      (tester) async {
        await openPdf(tester, 'raport.pdf', richSamplePdf());
        await pumpUntil(tester, find.bySemanticsLabel('Strona 1 z 6'));
        await settle(tester, rounds: 20);
        final viewer = tester.widget<PdfViewer>(find.byType(PdfViewer));
        final controller = viewer.controller!;
        final links = await tester.runAsync(
          () => controller.document.pages[0].loadLinks(),
        );
        final web = links!.firstWhere((l) => l.url != null);
        Offset centerOf(PdfLink link) => controller.documentToGlobal(
          controller
              .calcRectForRectInsidePage(pageNumber: 1, rect: link.rects.first)
              .center,
        )!;

        await tester.tapAt(centerOf(web));
        await pumpUntil(tester, find.text('Otworzyć link z dokumentu?'));
        expect(
          find.text('Link prowadzi do: https://example.org/raport'),
          findsOneWidget,
        );
        await tester.tap(find.text('Anuluj'));
        await tester.pumpAndSettle();
        expect(h.calls, isEmpty);

        await tester.tapAt(centerOf(web));
        await pumpUntil(tester, find.text('Otworzyć link z dokumentu?'));
        await tester.tap(find.widgetWithText(RcButton, 'Otwórz'));
        await tester.pumpAndSettle();
        expect(h.calls, ['link https://example.org/raport']);

        // Link wewnętrzny przewija do strony bez pytania.
        final internal = links.firstWhere((l) => l.dest != null);
        await tester.tapAt(centerOf(internal));
        await expectPage(tester, 'Strona 5 z 6');
        expect(find.text('Otworzyć link z dokumentu?'), findsNothing);
      },
    );

    testWidgets('zaznaczanie i kopiowanie: Ctrl+A, Ctrl+C', (tester) async {
      final copied = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied.add((call.arguments as Map)['text'] as String);
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      await openPdf(tester, 'raport.pdf', richSamplePdf());
      await pumpUntil(tester, find.bySemanticsLabel('Strona 1 z 6'));
      await settle(tester, rounds: 20);
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'PdfPreview');

      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await settle(tester);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await settle(tester);
      expect(copied, isNotEmpty);
      expect(copied.last, contains('Raport kwartalny'));
      expect(copied.last, contains('Jeszcze raz kiwi'));
    });
  });

  group('dostępność', () {
    testWidgets('320 dp i skala tekstu 2: pasek, szukanie, spis', (
      tester,
    ) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await openPdf(
        tester,
        'raport.pdf',
        richSamplePdf(),
        width: 320,
        height: 640,
      );
      await pumpUntil(tester, find.bySemanticsLabel('Strona 1 z 6'));
      await settle(tester);
      expect(tester.takeException(), isNull);
      await tester.tap(find.bySemanticsLabel('Szukaj w pliku').first);
      await tester.pump();
      await tester.enterText(
        find.descendant(
          of: find.byType(RcSearchField),
          matching: find.byType(EditableText),
        ),
        'kiwi',
      );
      await pumpUntil(tester, find.text('1 z 2'));
      expect(tester.takeException(), isNull);
      await tester.tap(find.bySemanticsLabel('Spis treści'));
      await settle(tester, rounds: 3);
      expect(tester.takeException(), isNull);
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    });

    testWidgets('320 dp i skala tekstu 2: hasło', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await openPdf(
        tester,
        'tajne.pdf',
        passwordPdf(),
        width: 320,
        height: 640,
      );
      await pumpUntil(tester, find.text('Hasło do dokumentu'));
      await settle(tester, rounds: 3);
      expect(tester.takeException(), isNull);
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    });
  });

  group('szybkie otwieranie i zamykanie', () {
    testWidgets('pięć razy otwórz i od razu zamknij: nic nie zostaje', (
      tester,
    ) async {
      final before = openPdfDocuments;
      final bytes = manyPagesPdf(4000);
      for (var i = 0; i < 5; i++) {
        await openPdf(tester, 'duzy.pdf', bytes);
        await tester.pump();
        await tester.binding.handlePopRoute();
        await tester.pump();
        expect(find.byType(PdfPreview), findsNothing);
      }
      // Dokumenty otwierane w tle są zwalniane, gdy PDFium skończy.
      final end = DateTime.now().add(const Duration(seconds: 30));
      while (openPdfDocuments != before && DateTime.now().isBefore(end)) {
        await settle(tester, rounds: 1);
      }
      await settle(tester);
      expect(openPdfDocuments, before);
      // Fokus wraca na kartę pliku.
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'FileCard');
      expect(tester.takeException(), isNull);
    });
  });

  group('złośliwe pliki', () {
    testWidgets('spis treści z cyklem: bez spisu, PDFium dalej pracuje', (
      tester,
    ) async {
      // pdfrx nie wykrywa cykli w spisie: bez sprawdzenia wątek PDFium kręcił się bez
      // końca i zajmował setki MB na sekundę.
      final before = openPdfDocuments;
      await openPdf(tester, 'cykl.pdf', cyclicOutlinePdf());
      await pumpUntil(tester, find.bySemanticsLabel('Strona 1 z 1'));
      await settle(tester);
      expect(find.bySemanticsLabel('Spis treści'), findsNothing);
      // Następny dokument otwiera się od razu: wątek PDFium nie jest zajęty.
      final other = await tester.runAsync(
        () => PdfDocument.openData(
          richSamplePdf(),
          sourceName: 'po-cyklu',
        ).timeout(const Duration(seconds: 10)),
      );
      await tester.runAsync(() => other!.dispose());
      await closePreview(tester);
      expect(openPdfDocuments, before);
    });

    testWidgets('link file: i javascript: bez okna potwierdzenia', (
      tester,
    ) async {
      // Droga linków z wiadomości i tak ich nie otworzy: okno „Otworzyć link?” z
      // przyciskiem, który nic nie robi, tylko myliło.
      await openPdf(
        tester,
        'linki.pdf',
        samplePdf(const [
          SamplePage(
            lines: ['Linki'],
            links: [
              SampleLink.uri('file:///etc/passwd', [72, 700, 300, 730]),
              SampleLink.uri('javascript:alert(1)', [72, 600, 300, 630]),
            ],
          ),
        ]),
      );
      await pumpUntil(tester, find.bySemanticsLabel('Strona 1 z 1'));
      await settle(tester, rounds: 20);
      final controller = tester
          .widget<PdfViewer>(find.byType(PdfViewer))
          .controller!;
      final links = await tester.runAsync(
        () => controller.document.pages[0].loadLinks(),
      );
      expect(links, hasLength(2));
      for (final link in links!) {
        await tester.tapAt(
          controller.documentToGlobal(
            controller
                .calcRectForRectInsidePage(
                  pageNumber: 1,
                  rect: link.rects.first,
                )
                .center,
          )!,
        );
        await settle(tester, rounds: 3);
        expect(find.text('Otworzyć link z dokumentu?'), findsNothing);
      }
      expect(h.calls, isEmpty);
    });

    testWidgets('spis treści głębszy niż limit: bez spisu', (tester) async {
      await openPdf(tester, 'gleboki.pdf', deepOutlinePdf(2000));
      await pumpUntil(tester, find.bySemanticsLabel('Strona 1 z 1'));
      await settle(tester);
      expect(find.bySemanticsLabel('Spis treści'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('głęboki spis w limicie: każda pozycja widoczna', (
      tester,
    ) async {
      await openPdf(tester, 'gleboki.pdf', deepOutlinePdf(40));
      await pumpUntil(tester, find.bySemanticsLabel('Spis treści'));
      await settle(tester);
      await tester.tap(find.bySemanticsLabel('Spis treści'));
      await tester.pump();
      // Wcięcie 16 dp na poziom wypychało głębokie pozycje poza panel (szerokość 0).
      await tester.scrollUntilVisible(
        outlineItem('Poziom 40'),
        200,
        scrollable: find
            .descendant(
              of: find.byType(ListView),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(tester.getSize(outlineItem('Poziom 40')).width, greaterThan(40));
      expect(tester.takeException(), isNull);
    });
  });

  group('duże dokumenty', () {
    testWidgets('300 stron i strona A0 otwierają się, interfejs odpowiada', (
      tester,
    ) async {
      await openPdf(tester, 'gruby.pdf', manyPagesPdf(300));
      await pumpUntil(tester, find.text('z 300'));
      await settle(tester);
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'PdfPreview');
      await tester.sendKeyEvent(LogicalKeyboardKey.end);
      await expectPage(tester, 'Strona 300 z 300');
      await closePreview(tester);

      await openPdf(tester, 'plakat.pdf', a0Pdf());
      await pumpUntil(tester, find.text('z 1'));
      await settle(tester);
      await tester.tap(find.bySemanticsLabel('Powiększ'));
      await tester.tap(find.bySemanticsLabel('Powiększ'));
      await settle(tester);
      expect(tester.takeException(), isNull);
    });

    testWidgets('plik ponad 1 MB otwiera się', (tester) async {
      final bytes = manyPagesPdf(4000);
      expect(bytes.length, greaterThan(1 << 20));
      await openPdf(tester, 'duzy.pdf', bytes);
      await pumpUntil(tester, find.text('z 4000'));
    });
  });
}
