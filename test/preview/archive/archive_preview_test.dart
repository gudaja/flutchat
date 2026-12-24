import 'dart:convert';
import 'dart:typed_data';

import 'package:flutchat/src/preview/archive/archive_preview.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import '../preview_harness.dart';
import 'archive_fixtures.dart';

Future<R> _now<M, R>(
  ComputeCallback<M, R> callback,
  M message, {
  String? debugLabel,
}) async => callback(message);

/// Archiwum projektu: jeden folder na wierzchu, podfolder, pliki.
Uint8List _project() => zipListingOf(const [
  TestZipEntry('projekt/'),
  TestZipEntry('projekt/README.md', size: 1200),
  TestZipEntry('projekt/src/'),
  TestZipEntry('projekt/src/main.dart', size: 4096),
  TestZipEntry('projekt/src/util.dart', size: 2048),
  TestZipEntry('projekt/tajne.txt', size: 10, flags: 0x801),
]);

/// Węzeł semantyki wiersza o nazwie [name] (etykieta zaczyna się od nazwy).
Finder _row(String name) =>
    find.bySemanticsLabel(RegExp('^${RegExp.escape(name)}, '));

/// Etykieta węzła semantyki wiersza [name].
String _label(WidgetTester tester, String name) =>
    tester.getSemantics(_row(name)).label;

/// Zaznaczony wiersz (z semantyki).
String _selected(WidgetTester tester) {
  final rows = find.bySemanticsLabel(RegExp(r', poziom \d+$'));
  for (final element in rows.evaluate()) {
    final node = tester.getSemantics(
      find.byElementPredicate((e) => e == element),
    );
    if (node.flagsCollection.isSelected.toBoolOrNull() ?? false) {
      return node.label.split(', ').first;
    }
  }
  return '';
}

void main() {
  setUp(() => ArchiveWork.runner = _now);
  tearDown(() {
    ArchiveWork.runner = compute;
    ArchiveWork.chunked = kIsWeb;
  });

  testWidgets('spis: podsumowanie, uwaga, drzewo z folderami, Esc zamyka', (
    tester,
  ) async {
    await openPreview(tester, _project(), 'projekt.zip');
    expect(find.text('4 pliki, 2 foldery, razem 7,2 KB'), findsOne);
    expect(find.textContaining('niczego nie wypakowuje'), findsOne);
    expect(find.textContaining('zaszyfrowane hasłem'), findsOne);
    expect(find.textContaining('nazwy są podejrzane'), findsNothing);
    // Jedyny folder na wierzchu jest rozwinięty: widać jego zawartość.
    expect(find.text('README.md'), findsOne);
    expect(find.text('src'), findsOne);
    expect(find.text('main.dart'), findsNothing);
    expect(
      tester.getSemantics(_row('projekt')),
      isSemantics(isButton: true, hasExpandedState: true, isExpanded: true),
    );
    expect(_label(tester, 'projekt'), contains('folder'));
    expect(_label(tester, 'projekt'), contains('4 pliki'));
    expect(_label(tester, 'projekt'), endsWith('poziom 1'));
    expect(_label(tester, 'README.md'), contains('1,2 KB'));
    expect(_label(tester, 'README.md'), endsWith('poziom 2'));
    expect(
      tester.getSemantics(_row('src')),
      isSemantics(hasExpandedState: true, isExpanded: false),
    );
    // Zaszyfrowany: kłódka i tekst dla czytnika.
    expect(_label(tester, 'tajne.txt'), contains('zaszyfrowany'));
    expect(
      find.descendant(
        of: _row('tajne.txt'),
        matching: find.byIcon(RcIcons.lock),
      ),
      findsOne,
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(ArchivePreview), findsNothing);
  });

  testWidgets('dotknięcie folderu rozwija i zwija; rozwiń i zwiń wszystkie', (
    tester,
  ) async {
    await openPreview(tester, _project(), 'projekt.zip');
    await tester.tap(find.text('src'));
    await tester.pumpAndSettle();
    expect(find.text('main.dart'), findsOne);
    expect(tester.getSemantics(_row('src')), isSemantics(isExpanded: true));
    await tester.tap(find.text('src'));
    await tester.pumpAndSettle();
    expect(find.text('main.dart'), findsNothing);

    await tester.tap(find.bySemanticsLabel('Rozwiń wszystkie foldery'));
    await tester.pumpAndSettle();
    expect(find.text('main.dart'), findsOne);
    expect(find.text('util.dart'), findsOne);
    await tester.tap(find.bySemanticsLabel('Zwiń wszystkie foldery'));
    await tester.pumpAndSettle();
    expect(find.text('README.md'), findsNothing);
    expect(find.text('projekt'), findsOne);
  });

  testWidgets(
    'klawiatura: strzałki, w prawo rozwija, w lewo do rodzica, Enter',
    (tester) async {
      await openPreview(tester, _project(), 'projekt.zip');
      // Drzewo dostaje fokus po otwarciu; zaznaczony pierwszy wiersz.
      expect(_selected(tester), 'projekt');
      await pressKey(tester, LogicalKeyboardKey.arrowDown);
      expect(_selected(tester), 'src');
      await pressKey(tester, LogicalKeyboardKey.arrowRight);
      expect(find.text('main.dart'), findsOne);
      await pressKey(tester, LogicalKeyboardKey.arrowRight);
      expect(_selected(tester), 'main.dart');
      await pressKey(tester, LogicalKeyboardKey.arrowLeft);
      expect(_selected(tester), 'src');
      await pressKey(tester, LogicalKeyboardKey.arrowLeft);
      expect(find.text('main.dart'), findsNothing);
      await pressKey(tester, LogicalKeyboardKey.enter);
      expect(find.text('main.dart'), findsOne);
      await pressKey(tester, LogicalKeyboardKey.space);
      expect(find.text('main.dart'), findsNothing);
      await pressKey(tester, LogicalKeyboardKey.end);
      expect(_selected(tester), 'tajne.txt');
      await pressKey(tester, LogicalKeyboardKey.home);
      expect(_selected(tester), 'projekt');
      // W lewo na folderze najwyższego poziomu zwija go.
      await pressKey(tester, LogicalKeyboardKey.arrowLeft);
      expect(find.text('README.md'), findsNothing);
    },
  );

  testWidgets('RTL: strzałka w lewo rozwija, w prawo zwija', (tester) async {
    await openPreview(tester, _project(), 'projekt.zip', rtl: true);
    expect(tester.takeException(), isNull);
    await pressKey(tester, LogicalKeyboardKey.arrowDown);
    expect(_selected(tester), 'src');
    await pressKey(tester, LogicalKeyboardKey.arrowLeft);
    expect(find.text('main.dart'), findsOne);
    await pressKey(tester, LogicalKeyboardKey.arrowRight);
    expect(find.text('main.dart'), findsNothing);
    // Wcięcie od prawej: plik głębiej jest bardziej na lewo.
    expect(
      tester.getTopRight(find.text('README.md')).dx,
      lessThan(tester.getTopRight(find.text('projekt')).dx),
    );
  });

  testWidgets('100 000 wpisów: rysowane tylko widoczne wiersze, End na koniec', (
    tester,
  ) async {
    final entries = [
      for (var i = 0; i < 100000; i++)
        TestZipEntry('pliki/plik${i.toString().padLeft(6, '0')}.txt', size: i),
    ];
    await openPreview(tester, zipListingOf(entries), 'duże.zip');
    expect(
      find.textContaining(RegExp(r'^100\s000 plików, 1 folder')),
      findsOne,
    );
    final rows = find.bySemanticsLabel(RegExp(r', poziom \d+$'));
    expect(rows.evaluate().length, lessThan(40));
    await pressKey(tester, LogicalKeyboardKey.end);
    expect(find.text('plik099999.txt'), findsOne);
    expect(_selected(tester), 'plik099999.txt');
    expect(rows.evaluate().length, lessThan(40));
    await pressKey(tester, LogicalKeyboardKey.pageUp);
    // Strona wyżej: zaznaczony wiersz widoczny, rysowane dalej tylko widoczne.
    final selected = _selected(tester);
    expect(selected, isNot('plik099999.txt'));
    expect(selected, startsWith('plik0999'));
    expect(find.text(selected), findsOne);
    expect(rows.evaluate().length, lessThan(40));
  });

  testWidgets('End zaraz po rozwinięciu wszystkich: ostatni wiersz widoczny', (
    tester,
  ) async {
    final entries = [
      for (var i = 0; i < 5000; i++)
        TestZipEntry(
          'dane/${(i ~/ 100).toString().padLeft(2, '0')}/plik${i.toString().padLeft(4, '0')}.txt',
        ),
    ];
    await openPreview(tester, zipListingOf(entries), 'foldery.zip');
    // Klawisz przed następną klatką: lista jeszcze nie zna nowej długości.
    await tester.tap(find.bySemanticsLabel('Rozwiń wszystkie foldery'));
    await tester.sendKeyEvent(LogicalKeyboardKey.end);
    await tester.pumpAndSettle();
    expect(_selected(tester), 'plik4999.txt');
    expect(find.text('plik4999.txt'), findsOne);
  });

  testWidgets('podejrzane nazwy pokazane dosłownie i oznaczone', (
    tester,
  ) async {
    await openPreview(
      tester,
      zipListingOf(const [
        TestZipEntry('../ucieczka.sh', size: 5),
        TestZipEntry('/etc/passwd', size: 5),
        TestZipEntry('faktura\u202Etxt.exe', size: 5),
        TestZipEntry('zwykły.txt', size: 5),
      ]),
      'archiwum.zip',
    );
    expect(find.textContaining('nazwy są podejrzane'), findsOne);
    await tester.tap(find.bySemanticsLabel('Rozwiń wszystkie foldery'));
    await tester.pumpAndSettle();
    expect(find.text('..'), findsOne);
    expect(find.text('ucieczka.sh'), findsOne);
    expect(_label(tester, '..'), contains('podejrzana nazwa'));
    // Znak zmiany kierunku widoczny jako kod, nie odwraca nazwy.
    const shown = 'faktura⟨U+202E⟩txt.exe';
    expect(find.text(shown), findsOne);
    expect(_label(tester, shown), contains('podejrzana nazwa'));
    expect(
      find.descendant(of: _row(shown), matching: find.byIcon(RcIcons.warning)),
      findsOne,
    );
    expect(_label(tester, 'zwykły.txt'), isNot(contains('podejrzana')));
    // Ścieżka od korzenia: osobny węzeł „/”.
    expect(find.text('/'), findsOne);
  });

  testWidgets('polski interfejs: stara nazwa zip w CP852 po polsku', (
    tester,
  ) async {
    // „Łódź.txt” w CP852 bez znacznika UTF-8 (polski Windows, 7-Zip).
    await openPreview(
      tester,
      zipListingOf(const [
        TestZipEntry(
          '',
          rawName: [0x9D, 0xA2, 0x64, 0xAB, 0x2E, 0x74, 0x78, 0x74],
          flags: 0,
          madeBy: 0,
          size: 5,
        ),
      ]),
      'polskie.zip',
    );
    expect(find.text('Łódź.txt'), findsOne);
  });

  testWidgets('czas spoza zakresu dat: wiersz bez daty, bez błędu', (
    tester,
  ) async {
    final pax = utf8.encode(paxRecord('mtime', '10000000000000'));
    final tar =
        (BytesBuilder()
              ..add(tarHeader('PaxHeader', type: 0x78, size: pax.length))
              ..add(tarData(pax))
              ..add(tarHeader('daleko.txt', size: 3))
              ..add(tarData([1, 2, 3]))
              ..add(Uint8List(1024)))
            .toBytes();
    await openPreview(tester, tar, 'daty.tar');
    expect(tester.takeException(), isNull);
    // Bez daty: sam rozmiar w opisie.
    expect(_label(tester, 'daleko.txt'), isNot(contains('·')));
    expect(_label(tester, 'daleko.txt'), endsWith('poziom 1'));
  });

  testWidgets('komunikaty: uszkodzone, część wieloczęściowego, puste', (
    tester,
  ) async {
    Future<void> close() async {
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
    }

    await openPreview(tester, Uint8List.fromList(List.filled(300, 7)), 'x.zip');
    expect(find.textContaining('nie da się odczytać'), findsOne);
    await close();
    await openPreview(
      tester,
      zipListingOf(const [TestZipEntry('a.txt')], disk: 2),
      'część.zip',
    );
    expect(find.textContaining('podzielonego na kilka plików'), findsOne);
    await close();
    await openPreview(tester, zipListingOf(const []), 'puste.zip');
    expect(find.text('Archiwum jest puste.'), findsOne);
  });

  testWidgets('320 px przy skali tekstu 2: bez przepełnień, głębokie wcięcie', (
    tester,
  ) async {
    final deep = [for (var i = 0; i < 30; i++) 'poziom$i'].join('/');
    await openPreview(
      tester,
      zipListingOf([
        TestZipEntry('$deep/bardzo_długa_nazwa_pliku_w_głębokim_folderze.txt'),
        ..._projectEntries,
      ]),
      'głębokie.zip',
      size: const Size(320, 640),
      textScale: 2,
    );
    expect(tester.takeException(), isNull);
    await tester.tap(find.bySemanticsLabel('Rozwiń wszystkie foldery'));
    await tester.pumpAndSettle();
    // Najgłębszy wiersz ma nazwę na ekranie, mimo 31 poziomów.
    final name = find.text('bardzo_długa_nazwa_pliku_w_głębokim_folderze.txt');
    await tester.scrollUntilVisible(
      name,
      100,
      scrollable: find.byType(Scrollable).last,
    );
    expect(tester.takeException(), isNull);
    expect(tester.getTopLeft(name).dx, lessThan(320 * 0.6));
    expect(
      _label(tester, 'bardzo_długa_nazwa_pliku_w_głębokim_folderze.txt'),
      endsWith('poziom 31'),
    );
    await pressKey(tester, LogicalKeyboardKey.end);
    expect(_selected(tester), 'tajne.txt');
  });

  testWidgets('web: odczyt w kawałkach kończy się spisem', (tester) async {
    ArchiveWork.chunked = true;
    final entries = [
      for (var i = 0; i < 20000; i++) TestZipEntry('w/plik$i.txt', size: 1),
    ];
    await openPreview(tester, zipListingOf(entries), 'web.zip');
    expect(find.textContaining(RegExp(r'^20\s000 plików, 1 folder')), findsOne);
    expect(find.text('w'), findsOne);
  });
}

const _projectEntries = [
  TestZipEntry('projekt/README.md', size: 1200),
  TestZipEntry('projekt/tajne.txt', size: 10, flags: 0x801),
];
