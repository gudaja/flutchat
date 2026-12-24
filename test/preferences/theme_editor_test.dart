import 'dart:convert';

import 'package:flutchat/src/preferences/theme_editor_controller.dart';
import 'package:flutchat/src/preferences/theme_editor_page.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import '../login/entry_harness.dart';
import 'preferences_harness.dart';
import '../helpers/focus_helpers.dart';

/// Pliki motywów w pamięci.
class FakeThemeFiles implements ThemeFiles {
  Uint8List? next;
  Exception? error;
  final saved = <String, Uint8List>{};

  @override
  Future<Uint8List?> pick({required int maxBytes}) async {
    if (error case final error?) throw error;
    final bytes = next;
    if (bytes != null && bytes.length > maxBytes) {
      throw const RcThemeFileException(RcThemeFileError.tooLarge);
    }
    return bytes;
  }

  @override
  Future<bool> save(String fileName, Uint8List bytes) async {
    saved[fileName] = bytes;
    return true;
  }
}

RcThemeToken token(String name) => rcThemeTokensByName[name]!;

void main() {
  group('stan edytora', () {
    test('zmiana, przywrócenie, cofanie i ponawianie; wartość bazowa usuwa '
        'zmianę; zapis po opóźnieniu', () async {
      {
        final saved = <RcCustomTheme>[];
        const delay = Duration(milliseconds: 50);
        final c = ThemeEditorController(
          const RcCustomTheme(id: 'w', name: 'W', base: 'light'),
          onSave: (t) async => saved.add(t),
          saveDelay: delay,
        );
        const red = Color(0xFFFF0000);
        c.setColor(token('surface-room'), red);
        expect(c.theme.colors, {'surface-room': red});
        expect(c.bundle.colors.surfaceRoom, red);
        expect(c.canUndo, isTrue);
        expect(saved, isEmpty);
        await Future<void>.delayed(delay * 2);
        expect(saved.single.colors, {'surface-room': red});

        c.setColor(token('font-default'), red);
        c.reset(token('surface-room'));
        expect(c.theme.colors.keys, ['font-default']);
        c.undo();
        expect(c.theme.colors.keys, {'surface-room', 'font-default'});
        c.undo();
        expect(c.theme.colors.keys, ['surface-room']);
        expect(c.canRedo, isTrue);
        c.redo();
        expect(c.theme.colors.keys, {'surface-room', 'font-default'});
        // Kolor taki jak w motywie bazowym: bez zmiany.
        c.setColor(token('font-default'), RcThemes.light().colors.fontDefault);
        expect(c.isChanged('font-default'), isFalse);
        expect(c.canRedo, isFalse);

        // Nazwa bez historii; pusta albo za długa nie przechodzi.
        c.rename('  Nowa  ');
        expect(c.theme.name, 'Nowa');
        c.rename('   ');
        c.rename('x' * 61);
        expect(c.theme.name, 'Nowa');
        c.undo();
        expect(c.theme.name, 'Nowa');
        await Future<void>.delayed(delay * 2);
        expect(saved.last, c.theme);
        c.dispose();
      }
    });

    test('ostrzeżenia o kontraście: tylko nowe problemy, nie odstępstwa '
        'oryginału z motywu bazowego', () {
      final c = ThemeEditorController(
        const RcCustomTheme(id: 'w', name: 'W', base: 'light'),
        onSave: (_) async {},
        saveDelay: Duration.zero,
      );
      // Jasny motyw ma przyjęte odstępstwa (np. ramka pola), ale bez zmian nic nie ma.
      expect(c.issues, isEmpty);
      c.setColor(token('font-default'), RcThemes.light().colors.surfaceRoom);
      expect(c.issues.map((i) => i.pair.id), containsAll(['body-on-room']));
      expect(c.issues.first.ratio, lessThan(1.1));
      c.undo();
      expect(c.issues, isEmpty);
      c.dispose();
    });
  });

  group('edytor w ustawieniach wyglądu', () {
    late PreferencesDeps deps;
    late FakeThemeFiles files;

    Future<void> pumpPage(WidgetTester tester) async {
      deps = PreferencesDeps();
      await deps.start();
      files = FakeThemeFiles();
      setView(tester, const Size(1300, 900));
      await tester.pumpWidget(preferencesApp(deps, files: files));
      await tester.pumpAndSettle();
    }

    Future<void> tap(WidgetTester tester, Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    testWidgets('nowy motyw: kopia, zmiana koloru z podglądem, ostrzeżenie, '
        'przywrócenie, nazwa, eksport i usunięcie z potwierdzeniem', (
      tester,
    ) async {
      await pumpPage(tester);
      await tap(tester, find.text('Nowy motyw'));
      expect(find.text('Edytor motywu'), findsOneWidget);
      final id = deps.settings.state.customTheme!;
      expect(deps.settings.state.activeCustomTheme!.name, 'Systemowy (kopia)');
      expect(deps.settings.state.activeCustomTheme!.base, 'light');

      // Podgląd w barwach motywu: tło treści.
      Color previewRoom() => RcColors.of(
        tester.element(find.text('Cześć! Sprawdzasz nowy motyw?')),
      ).surfaceRoom;
      expect(previewRoom(), RcThemes.light().colors.surfaceRoom);

      // Kolor tekstu jak tło: ostrzeżenie o kontraście.
      // Grupy tokenów są zwinięte poza tłami.
      expect(find.bySemanticsLabel(RegExp(r'^font-default: #')), findsNothing);
      final editorList = find.descendant(
        of: find.byType(ThemeEditorPage),
        matching: find.byType(ListView),
      );
      await tester.dragUntilVisible(
        find.text('Tekst'),
        editorList,
        const Offset(0, -200),
      );
      await tap(tester, find.text('Tekst'));
      final fontRow = find.bySemanticsLabel(RegExp(r'^font-default: #'));
      await tap(tester, fontRow);
      expect(find.text('Kolor: font-default'), findsOneWidget);
      await tester.enterText(
        find.descendant(
          of: find.byType(ColorPickerDialog),
          matching: find.byType(TextField),
        ),
        '#zzz',
      );
      await tester.pump();
      expect(
        find.text('Wpisz kolor jako #RRGGBB albo #RRGGBBAA.'),
        findsOneWidget,
      );
      await tester.enterText(
        find.descendant(
          of: find.byType(ColorPickerDialog),
          matching: find.byType(TextField),
        ),
        '#FFFFFF',
      );
      await tester.pump();
      await tap(tester, find.text('Zastosuj'));
      // Ostrzeżenia są nad grupami.
      await tester.drag(editorList, const Offset(0, 3000));
      await tester.pumpAndSettle();
      expect(find.text('Za mały kontrast po zmianach'), findsOneWidget);
      expect(
        find.textContaining(
          RegExp(r'^treść wiadomości: 1,0:1, wymagane 4,5:1'),
        ),
        findsOneWidget,
      );
      expect(
        RcColors.of(tester.element(find.text('Cześć! Sprawdzasz nowy motyw?')))
            .fontDefault,
        const Color(0xFFFFFFFF),
      );

      // Tło podglądu przez kolor: od razu w podglądzie.
      await tap(tester, find.bySemanticsLabel(RegExp(r'^surface-room: #')));
      await tester.enterText(
        find.descendant(
          of: find.byType(ColorPickerDialog),
          matching: find.byType(TextField),
        ),
        '#101820',
      );
      await tester.pump();
      await tap(tester, find.text('Zastosuj'));
      expect(previewRoom(), const Color(0xFF101820));
      // Biały tekst na ciemnym tle treści: ta para znów przechodzi.
      expect(find.textContaining('treść wiadomości:'), findsNothing);
      expect(
        find.bySemanticsLabel('surface-room: #101820, zmieniony'),
        findsOneWidget,
      );

      // Przywrócenie wartości i cofnięcie.
      await tap(tester, find.bySemanticsLabel('Przywróć wartość surface-room'));
      expect(previewRoom(), RcThemes.light().colors.surfaceRoom);
      await tap(tester, find.bySemanticsLabel('Cofnij'));
      expect(previewRoom(), const Color(0xFF101820));
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      expect(previewRoom(), RcThemes.light().colors.surfaceRoom);

      // Nazwa i zapis na urządzeniu.
      await tester.drag(editorList, const Offset(0, 3000));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byWidgetPredicate(
          (w) => w is TextField && w.controller?.text == 'Systemowy (kopia)',
        ),
        'Mój motyw',
      );
      await tester.pumpAndSettle(const Duration(milliseconds: 400));
      final stored = deps.store.read().activeCustomTheme!;
      expect(stored.name, 'Mój motyw');
      // Ctrl+Z cofnął drugie przywrócenie tła: zostaje tylko kolor tekstu.
      expect(stored.colors, {'font-default': const Color(0xFFFFFFFF)});

      // Eksport: plik motywu do ponownego importu.
      await tap(tester, find.text('Eksportuj…'));
      final file = files.saved['Mój-motyw.json']!;
      final back = RcCustomTheme.decode(file, id: 'x');
      expect(back.name, 'Mój motyw');
      expect(back.colors, stored.colors);
      expect(find.text('Zapisano plik motywu.'), findsOneWidget);

      // Usunięcie: najpierw pytanie, anulowanie niczego nie zmienia.
      await tap(tester, find.text('Usuń motyw'));
      expect(find.text('Usunąć motyw „Mój motyw”?'), findsOneWidget);
      expect(focusedButtonText(), 'Anuluj');
      await tap(tester, find.text('Anuluj'));
      expect(deps.settings.state.customThemes, hasLength(1));
      await tap(tester, find.text('Usuń motyw'));
      await tap(tester, find.text('Usuń'));
      expect(find.text('Edytor motywu'), findsNothing);
      await tester.pumpAndSettle(const Duration(seconds: 1));
      expect(deps.settings.state.customThemes, isEmpty);
      expect(deps.settings.state.customTheme, isNull);
      expect(deps.store.read().customThemes.where((t) => t.id == id), isEmpty);
    });

    testWidgets('import: motyw z pliku wybrany od razu; zły plik z powodem', (
      tester,
    ) async {
      await pumpPage(tester);
      files.next = Uint8List.fromList(
        utf8.encode(
          jsonEncode({
            'format': 'flutchat-theme',
            'version': 1,
            'name': 'Z pliku',
            'base': 'dark',
            'colors': {'surface-room': '#000000'},
          }),
        ),
      );
      await tap(tester, find.text('Importuj motyw…'));
      expect(find.text('Zaimportowano motyw „Z pliku”.'), findsOneWidget);
      final theme = deps.settings.state.activeCustomTheme!;
      expect(theme.name, 'Z pliku');
      expect(theme.colors, {'surface-room': const Color(0xFF000000)});
      expect(find.text('Z pliku'), findsOneWidget);
      expect(find.text('Edytuj motyw'), findsOneWidget);

      files.next = Uint8List.fromList(
        utf8.encode(
          jsonEncode({
            'format': 'flutchat-theme',
            'version': 1,
            'name': 'Zły',
            'colors': {'surface-room': 'czerwony'},
          }),
        ),
      );
      await tap(tester, find.text('Importuj motyw…'));
      expect(
        find.text(
          'Nie udało się zaimportować motywu. Zły zapis koloru „surface-room”: '
          'użyj #RRGGBB albo #RRGGBBAA.',
        ),
        findsOneWidget,
      );
      files.next = Uint8List(rcThemeFileMaxBytes + 1);
      await tap(tester, find.text('Importuj motyw…'));
      expect(
        find.text(
          'Nie udało się zaimportować motywu. Plik jest za duży: motyw ma '
          'najwyżej 64 KB.',
        ),
        findsOneWidget,
      );
      expect(deps.settings.state.customThemes, hasLength(1));

      // Wybór wbudowanego motywu kończy motyw własny.
      await tap(tester, find.text('Ciemny'));
      expect(deps.settings.state.customTheme, isNull);
      expect(find.text('Edytuj motyw'), findsNothing);
    });
  });
}
