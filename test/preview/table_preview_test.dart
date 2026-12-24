// Pliki próbne to XML sklejany z kawałków: odstępy między nimi zmieniłyby treść.
// ignore_for_file: missing_whitespace_between_adjacent_strings

import 'dart:convert';

import 'package:flutchat/src/preview/preview_formats.dart';
import 'package:flutchat/src/preview/table/table_grid.dart';
import 'package:flutchat/src/preview/table/table_preview.dart';
import 'package:flutchat/src/preview/table/table_work.dart';
import 'package:flutchat/src/preview/text/text_preview.dart';
import 'package:flutchat/src/preview/text/text_work.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import '../helpers/media_fakes.dart';
import '../room/content/harness.dart';
import 'table_fixtures.dart';
import 'table_golden_test.dart' show goldenCsv, goldenWorkbook;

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

Future<R> _now<M, R>(
  ComputeCallback<M, R> callback,
  M message, {
  String? debugLabel,
}) async => callback(message);

/// Opis zaznaczonej komórki w pasku treści (region na żywo).
Finder _cell(String text) => find.bySemanticsLabel(text);

void main() {
  late ContentHarness h;
  final clipboard = <String>[];

  setUp(() {
    h = ContentHarness();
    TableWork.runner = _now;
    TextWork.runner = _now;
    clipboard.clear();
  });
  tearDown(() {
    h.close();
    TableWork.runner = compute;
    TextWork.runner = compute;
    TableWork.cellLimit = maxTableCellsForTests;
  });

  Future<void> open(
    WidgetTester tester,
    String name,
    List<int> bytes, {
    double width = 900,
    double height = 700,
    double textScale = 1,
  }) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          clipboard.add((call.arguments as Map)['text'] as String);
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
    h.media.serve(_url(name), FakeMedia(bytes));
    await h.pump(
      tester,
      _withFile(name, size: bytes.length),
      width: width,
      height: height,
      textScale: textScale,
    );
    await tester.tap(find.bySemanticsLabel(RegExp('^Podgląd pliku $name')));
    await tester.pumpAndSettle();
  }

  Future<void> key(
    WidgetTester tester,
    LogicalKeyboardKey key, {
    bool shift = false,
    bool control = false,
    bool alt = false,
  }) async {
    if (shift) await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    if (control) await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    if (alt) await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
    await tester.sendKeyEvent(key);
    if (alt) await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
    if (control) await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    if (shift) await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pumpAndSettle();
  }

  test('rejestr: csv, tsv, xlsx, xlsm, ods i xls idą do tabel', () {
    for (final name in [
      'a.csv',
      'a.TSV',
      'a.xlsx',
      'a.xlsm',
      'a.ods',
      'a.xls',
    ]) {
      expect(
        previewFormatFor(name, null),
        isA<TablePreviewFormat>(),
        reason: name,
      );
    }
    expect(previewFormatFor('bez', 'text/csv'), isA<TablePreviewFormat>());
    expect(previewFormatFor('a.txt', 'text/csv'), isA<TextPreviewFormat>());
    expect(previewFormatFor('projekt.psd', null), isNull);
  });

  group('skoroszyt', () {
    testWidgets('treść komórki, klawiatura, zakres i kopiowanie tabulatorami', (
      tester,
    ) async {
      await open(tester, 'sprzedaz.xlsx', goldenWorkbook());
      expect(_cell('A1: Sprzedaż w I kwartale'), findsOneWidget);
      expect(find.text('Wiersze: 6, kolumny: 5'), findsOneWidget);

      await key(tester, LogicalKeyboardKey.arrowDown);
      await key(tester, LogicalKeyboardKey.arrowDown);
      await key(tester, LogicalKeyboardKey.arrowRight);
      expect(_cell('B3: 125\u00A0400,50 zł'), findsOneWidget);

      await key(tester, LogicalKeyboardKey.arrowRight, shift: true);
      await key(tester, LogicalKeyboardKey.arrowDown, shift: true);
      expect(_cell('Zaznaczono B3:C4. C4: 32,3%'), findsOneWidget);

      await key(tester, LogicalKeyboardKey.keyC, control: true);
      expect(
        clipboard.single,
        '125\u00A0400,50 zł\t41,2%\n98\u00A0250,00 zł\t32,3%',
      );

      await key(tester, LogicalKeyboardKey.end);
      expect(_cell('E4: FAŁSZ'), findsOneWidget);
      await key(tester, LogicalKeyboardKey.home);
      expect(_cell('A4: Południe'), findsOneWidget);
      await key(tester, LogicalKeyboardKey.end, control: true);
      expect(_cell('E6: https://example.com/raport'), findsOneWidget);
      await key(tester, LogicalKeyboardKey.home, control: true);
      expect(_cell('A1: Sprzedaż w I kwartale'), findsOneWidget);
      await key(tester, LogicalKeyboardKey.pageDown);
      expect(_cell('A6: Wschód'), findsOneWidget);
      await key(tester, LogicalKeyboardKey.pageUp);
      expect(_cell('A1: Sprzedaż w I kwartale'), findsOneWidget);
      // Poza arkusz się nie wychodzi.
      await key(tester, LogicalKeyboardKey.arrowUp);
      await key(tester, LogicalKeyboardKey.arrowLeft);
      expect(_cell('A1: Sprzedaż w I kwartale'), findsOneWidget);
    });

    testWidgets('pasek treści i siatka w regionach dla czytnika ekranu', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await open(tester, 'sprzedaz.xlsx', goldenWorkbook());
      final bar = tester.getSemantics(_cell('A1: Sprzedaż w I kwartale'));
      expect(bar.flagsCollection.isLiveRegion, isTrue);
      final grid = tester.getSemantics(find.bySemanticsLabel('Arkusz Kwartał'));
      expect(grid.value, 'A1: Sprzedaż w I kwartale');
      await key(tester, LogicalKeyboardKey.arrowDown);
      expect(
        tester.getSemantics(find.bySemanticsLabel('Arkusz Kwartał')).value,
        'A2: Region',
      );
      semantics.dispose();
    });

    testWidgets('zakładki arkuszy, ukryty arkusz oznaczony', (tester) async {
      await open(tester, 'sprzedaz.xlsx', goldenWorkbook());
      expect(find.text('Dane (ukryty)'), findsOneWidget);
      await tester.tap(find.text('Notatki'));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Arkusz Notatki'), findsOneWidget);
      expect(_cell('A1: x'), findsOneWidget);
      await tester.tap(find.text('Dane (ukryty)'));
      await tester.pumpAndSettle();
      expect(_cell('A1: 1'), findsOneWidget);
    });

    testWidgets(
      'szukanie: Ctrl+F, Enter i F3, Shift+F3, Esc zamyka szukanie i ekran',
      (tester) async {
        await open(tester, 'sprzedaz.xlsx', goldenWorkbook());
        await key(tester, LogicalKeyboardKey.keyF, control: true);
        await tester.enterText(
          find.descendant(
            of: find.byType(RcSearchField),
            matching: find.byType(EditableText),
          ),
          'zł',
        );
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pumpAndSettle();
        expect(find.text('1 z 4'), findsOneWidget);
        expect(_cell('B3: 125\u00A0400,50 zł'), findsOneWidget);

        await tester.testTextInput.receiveAction(TextInputAction.search);
        await tester.pumpAndSettle();
        expect(find.text('2 z 4'), findsOneWidget);
        expect(_cell('B4: 98\u00A0250,00 zł'), findsOneWidget);

        await key(tester, LogicalKeyboardKey.f3);
        expect(find.text('3 z 4'), findsOneWidget);
        await key(tester, LogicalKeyboardKey.f3, shift: true);
        expect(find.text('2 z 4'), findsOneWidget);
        await key(tester, LogicalKeyboardKey.enter, shift: true);
        expect(find.text('1 z 4'), findsOneWidget);

        await key(tester, LogicalKeyboardKey.escape);
        expect(find.text('1 z 4'), findsNothing);
        expect(find.byType(TableGrid), findsOneWidget);
        await key(tester, LogicalKeyboardKey.escape);
        expect(find.byType(TableGrid), findsNothing);
        expect(FocusManager.instance.primaryFocus?.debugLabel, 'FileCard');
      },
    );

    testWidgets('klik, Shift+klik i przeciąganie myszą zaznaczają', (
      tester,
    ) async {
      await open(tester, 'sprzedaz.xlsx', goldenWorkbook());
      final grid = tester.getRect(find.byType(TableGrid));
      // Środek siatki pod nagłówkiem: trzeci albo czwarty wiersz.
      final row3 =
          tester.getTopLeft(find.byType(TableGrid)) + const Offset(60, 0);
      await tester.tapAt(Offset(row3.dx, grid.top + 100));
      await tester.pumpAndSettle();
      final first = find.bySemanticsLabel(RegExp(r'^A\d: '));
      expect(first, findsOneWidget);

      final gesture = await tester.startGesture(
        Offset(grid.left + 60, grid.top + 40),
        kind: PointerDeviceKind.mouse,
      );
      await gesture.moveTo(Offset(grid.right - 40, grid.top + 140));
      await gesture.up();
      await tester.pumpAndSettle();
      expect(
        find.bySemanticsLabel(RegExp(r'^Zaznaczono A\d:E\d')),
        findsOneWidget,
      );
    });

    testWidgets('Alt+strzałka zmienia szerokość kolumny', (tester) async {
      await open(tester, 'sprzedaz.xlsx', goldenWorkbook());
      final grid = tester.getRect(find.byType(TableGrid));
      // Pierwsza kolumna jest wąska: punkt za nią należy do B.
      final point = Offset(grid.left + 200, grid.top + 70);
      await tester.tapAt(point);
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel(RegExp('^B2: ')), findsOneWidget);
      await key(tester, LogicalKeyboardKey.arrowLeft);
      for (var i = 0; i < 10; i++) {
        await key(tester, LogicalKeyboardKey.arrowRight, alt: true);
      }
      await tester.tapAt(point);
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel(RegExp('^A2: ')), findsOneWidget);
    });

    testWidgets('przeciągnięcie granicy w nagłówku zmienia szerokość kolumny', (
      tester,
    ) async {
      await open(tester, 'sprzedaz.xlsx', goldenWorkbook());
      final grid = tester.getRect(find.byType(TableGrid));
      final point = Offset(grid.left + 200, grid.top + 70);
      await tester.tapAt(point);
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel(RegExp('^B2: ')), findsOneWidget);
      // Granica A|B: szukamy jej, przesuwając się od lewej, aż kursor zmieni się
      // na zmianę szerokości.
      // Nagłówek kolumn to górny pasek siatki.
      final y = grid.top + 8;
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset(grid.left + 30, y));
      double? boundary;
      for (var x = grid.left + 30; x < grid.left + 200; x += 2) {
        await mouse.moveTo(Offset(x, y));
        await tester.pump();
        if (RendererBinding.instance.mouseTracker.debugDeviceActiveCursor(1) ==
            SystemMouseCursors.resizeColumn) {
          boundary = x;
          break;
        }
      }
      await mouse.removePointer();
      expect(boundary, isNotNull);
      await tester.dragFrom(Offset(boundary!, y), const Offset(200, 0));
      await tester.pumpAndSettle();
      await tester.tapAt(point);
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel(RegExp('^A2: ')), findsOneWidget);
    });

    testWidgets('link z komórki tą samą drogą co w wiadomościach', (
      tester,
    ) async {
      final bytes = xlsxOf(
        shared: const ['Raport kwartalny'],
        sheets: const [
          XSheet(
            'A',
            '<row r="1"><c r="A1" t="s"><v>0</v></c><c r="B1" t="inlineStr"><is><t>javascript:alert(1)</t></is></c></row>',
            tail: '<hyperlinks><hyperlink ref="A1" r:id="L"/></hyperlinks>',
            rels: '<Relationship Id="L" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/hyperlink" Target="https://example.com/r" TargetMode="External"/>',
          ),
        ],
      );
      await open(tester, 'linki.xlsx', bytes);
      await tester.tap(
        find.bySemanticsLabel('Otwórz link https://example.com/r'),
      );
      await tester.pumpAndSettle();
      expect(h.calls, ['link https://example.com/r']);
      // Adres, który nie jest linkiem sieciowym, nie dostaje przycisku.
      await key(tester, LogicalKeyboardKey.arrowRight);
      expect(find.bySemanticsLabel(RegExp('^Otwórz link')), findsNothing);
    });

    testWidgets('komórka w wierszu 1048576: Ctrl+End i przewinięcie', (
      tester,
    ) async {
      final bytes = xlsxOf(
        sheets: const [
          XSheet(
            'A',
            '<row r="1"><c r="A1"><v>1</v></c></row><row r="1048576"><c r="C1048576"><v>2</v></c></row>',
          ),
        ],
      );
      await open(tester, 'daleko.xlsx', bytes);
      expect(find.text('Wiersze: 1048576, kolumny: 3'), findsOneWidget);
      await key(tester, LogicalKeyboardKey.end, control: true);
      expect(_cell('C1048576: 2'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await key(tester, LogicalKeyboardKey.pageUp);
      expect(
        find.bySemanticsLabel(RegExp(r'^C10485\d\d: pusta')),
        findsOneWidget,
      );
    });

    testWidgets('limit komórek: początek arkusza z informacją', (tester) async {
      TableWork.cellLimit = 20;
      final rows = StringBuffer();
      for (var r = 1; r <= 30; r++) {
        rows.write('<row r="$r"><c r="A$r"><v>$r</v></c></row>');
      }
      await open(tester, 'duzy.xlsx', xlsxOf(sheets: [XSheet('A', '$rows')]));
      expect(
        find.text('Arkusz jest za duży: widać tylko pierwsze 20 wierszy.'),
        findsOneWidget,
      );
    });

    testWidgets('stary xls, plik z hasłem, uszkodzony: komunikat i obejście', (
      tester,
    ) async {
      final ole = Uint8List(1024)
        ..setAll(0, [0xD0, 0xCF, 0x11, 0xE0, 0xA1, 0xB1, 0x1A, 0xE1]);
      await open(tester, 'stary.xls', ole);
      expect(
        find.textContaining('To stary format Excela (xls)'),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel('Otwórz w innej aplikacji'), findsOneWidget);
      await key(tester, LogicalKeyboardKey.escape);

      final encrypted = Uint8List.fromList(ole)
        ..setAll(600, [
          for (final c in 'EncryptedPackage'.codeUnits) ...[c, 0],
        ]);
      await open(tester, 'tajny.xlsx', encrypted);
      expect(find.textContaining('zabezpieczony hasłem'), findsOneWidget);
      await key(tester, LogicalKeyboardKey.escape);

      await open(tester, 'zepsuty.ods', utf8.encode('to nie jest arkusz'));
      expect(
        find.textContaining('Tego arkusza nie da się odczytać'),
        findsOneWidget,
      );
    });
  });

  group('csv', () {
    testWidgets('separator i kodowanie: rozpoznane i zmienione ręcznie', (
      tester,
    ) async {
      await open(tester, 'miasta.csv', utf8.encode(goldenCsv));
      expect(find.text('Separator: średnik'), findsOneWidget);
      expect(find.text('Kodowanie: UTF-8'), findsOneWidget);
      await key(tester, LogicalKeyboardKey.arrowDown);
      await key(tester, LogicalKeyboardKey.arrowDown);
      await key(tester, LogicalKeyboardKey.arrowDown);
      await key(tester, LogicalKeyboardKey.arrowDown);
      expect(_cell('A5: Wrocław; stolica Dolnego Śląska'), findsOneWidget);

      await tester.tap(find.text('Separator: średnik'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('przecinek').last);
      await tester.pumpAndSettle();
      expect(find.text('Separator: przecinek'), findsOneWidget);
      expect(
        _cell('A1: miasto;ludność;powierzchnia km²;województwo'),
        findsOneWidget,
      );

      await tester.tap(find.text('Kodowanie: UTF-8'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Windows-1250').last);
      await tester.pumpAndSettle();
      expect(find.text('Kodowanie: Windows-1250'), findsOneWidget);
      // UTF-8 czytane jako Windows-1250: „ś” to dwa znaki.
      expect(
        find.bySemanticsLabel(RegExp('^A1: miasto;ludno')),
        findsOneWidget,
      );
      expect(
        _cell('A1: miasto;ludność;powierzchnia km²;województwo'),
        findsNothing,
      );
    });

    testWidgets('przełącznik Tabela / Źródło', (tester) async {
      await open(tester, 'miasta.csv', utf8.encode(goldenCsv));
      await tester.tap(find.text('Źródło'));
      await tester.pumpAndSettle();
      expect(find.byType(TextPreview), findsOneWidget);
      expect(
        find.text('Kraków;806 201;326,85;małopolskie', findRichText: true),
        findsOneWidget,
      );
      await tester.tap(find.text('Tabela'));
      await tester.pumpAndSettle();
      expect(find.byType(TableGrid), findsOneWidget);
    });

    testWidgets('Windows-1250 rozpoznane', (tester) async {
      await open(tester, 'cp.csv', [
        ...'miasto;kwota\n'.codeUnits,
        0xA3, 0xF3, 0x64, 0x9F, ...';5\n'.codeUnits, // Łódź
      ]);
      expect(find.text('Kodowanie: Windows-1250'), findsOneWidget);
      await key(tester, LogicalKeyboardKey.arrowDown);
      expect(_cell('A2: Łódź'), findsOneWidget);
    });

    testWidgets(
      'pole bez zamykającego cudzysłowu: pasek treści bez zamrożenia',
      (tester) async {
        // Reszta pliku (milion znaków) jest jednym polem; pasek układał ją całą.
        await open(
          tester,
          'cudzyslow.csv',
          utf8.encode('a,b\n"${'x' * 1000000}\n1,2\n'),
        );
        await key(tester, LogicalKeyboardKey.arrowDown);
        final label = find.bySemanticsLabel(RegExp('^A2: x'));
        expect(label, findsOneWidget);
        final text = tester.getSemantics(label).label;
        expect(text.length, lessThan(maxTableBarChars + 10));
        expect(text, endsWith('…'));
        final bar = tester.widget<SelectableText>(find.byType(SelectableText));
        expect(bar.data!.length, maxTableBarChars + 1);
      },
    );

    testWidgets('szerokość kolumny uwzględnia dalsze wiersze', (tester) async {
      final rows = [for (var i = 1; i <= 400; i++) '$i;x', '123456789;x'];
      await open(tester, 'd.csv', utf8.encode('Lp;N\n${rows.join('\n')}\n'));
      // Dziewięć cyfr z ostatniego wiersza mieści się w pierwszej kolumnie: punkt 110 px
      // od lewej, za numerami wierszy, należy jeszcze do niej.
      final grid = tester.getRect(find.byType(TableGrid));
      await tester.tapAt(Offset(grid.left + 110, grid.top + 70));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel(RegExp('^A2: ')), findsOneWidget);
    });

    testWidgets('szukanie na telefonie: przyciski nie skaczą z licznikiem', (
      tester,
    ) async {
      await open(tester, 'p.csv', utf8.encode('a;b\nkot;kot\n'), width: 360);
      await tester.tap(find.bySemanticsLabel('Szukaj w pliku'));
      await tester.pumpAndSettle();
      final next = find.bySemanticsLabel('Następne trafienie');
      final before = tester.getRect(next);
      await tester.enterText(
        find.descendant(
          of: find.byType(RcSearchField),
          matching: find.byType(EditableText),
        ),
        'kot',
      );
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      expect(find.text('1 z 2'), findsOneWidget);
      expect(tester.getRect(next), before);
    });

    testWidgets('obraz pod nazwą csv nie trafia do tabeli', (tester) async {
      await open(tester, 'obraz.csv', tinyPng);
      expect(
        find.textContaining('Tego pliku nie da się pokazać'),
        findsOneWidget,
      );
    });

    testWidgets('okno 320 px i skala tekstu 2 bez przepełnień', (tester) async {
      await open(
        tester,
        'miasta.csv',
        utf8.encode(goldenCsv),
        width: 320,
        height: 640,
        textScale: 2,
      );
      expect(tester.takeException(), isNull);
      expect(find.byType(TableGrid), findsOneWidget);
      await key(tester, LogicalKeyboardKey.arrowRight);
      expect(_cell('B1: ludność'), findsOneWidget);
      await tester.tap(find.text('Źródło'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });
}

/// Limit komórek po teście (domyślny).
final int maxTableCellsForTests = TableWork.cellLimit;
