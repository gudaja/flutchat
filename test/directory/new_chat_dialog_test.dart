import 'dart:async';

import 'package:flutchat/src/directory/directory_search_cubit.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import '../login/entry_harness.dart';
import 'new_chat_harness.dart';

void main() {
  late NewChatDeps deps;

  // Sesji nie zamykamy: okno i jego cubity znikają razem z drzewem po teście.
  setUp(() => deps = NewChatDeps());

  final search = find.descendant(
    of: find.byType(RcSearchField),
    matching: find.byType(TextField),
  );
  final start = find.widgetWithText(RcButton, 'Rozpocznij rozmowę');

  Future<void> open(
    WidgetTester tester, {
    Size size = const Size(1000, 900),
    double textScale = 1,
  }) async {
    setView(tester, size, textScale: textScale);
    await deps.start();
    await tester.pumpWidget(newChatApp(deps));
    await tester.tap(find.text('Otwórz'));
    await tester.pumpAndSettle();
  }

  /// Wpisuje zapytanie i czeka na odpowiedź serwera (opóźnienie 300 ms).
  Future<void> type(WidgetTester tester, String text) async {
    await tester.enterText(search, text);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
  }

  Finder person(String name) => find.ancestor(
    of: find.textContaining(name),
    matching: find.byType(RcCheckbox),
  );

  RcCheckbox checkbox(WidgetTester tester, String name) =>
      tester.widget<RcCheckbox>(person(name).first);

  Future<void> tapVisible(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pump();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  testWidgets('okno ma tytuł, pole szukania z fokusem i zachętę', (
    tester,
  ) async {
    await open(tester);
    expect(find.text('Nowa rozmowa'), findsOneWidget);
    expect(hasFocusWithin(search), isTrue);
    expect(find.text('Wpisz nazwę osoby lub pokoju.'), findsOneWidget);
    expect(tester.widget<RcButton>(start).onPressed, isNull);
  });

  testWidgets('wyniki: moje pokoje od razu, osoby i kanały z serwera', (
    tester,
  ) async {
    await open(tester);
    await tester.enterText(search, 'e');
    await tester.pump();
    expect(find.text('Moje pokoje'), findsOneWidget);
    expect(find.text('general'), findsOneWidget);
    expect(find.text('Osoby'), findsNothing);

    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    expect(deps.queries, unorderedEquals(['e', '@e']));
    expect(find.text('Osoby'), findsOneWidget);
    // Osoba z istniejącą rozmową też jest do wyboru (do rozmowy grupowej).
    expect(person('Bob Kowal'), findsOneWidget);
    expect(person('Ewa Lis'), findsOneWidget);
    expect(find.text('Pozostałe kanały'), findsOneWidget);
    expect(find.text('ogloszenia'), findsOneWidget);
  });

  testWidgets('jedna osoba: rozmowa bezpośrednia i przejście do pokoju', (
    tester,
  ) async {
    await open(tester);
    await type(tester, 'bob');
    await tapVisible(tester, person('Bob Kowal'));

    expect(find.text('Wybrano 1 osobę'), findsOneWidget);
    expect(checkbox(tester, 'Bob Kowal').value, isTrue);
    await tapVisible(tester, start);

    expect(deps.rooms.opened, [
      ['bob'],
    ]);
    expect(find.text('pokój dm-bob'), findsOneWidget);
    expect(find.text('Nowa rozmowa'), findsNothing);
  });

  testWidgets('kilka osób: rozmowa grupowa; odznaczenie usuwa z wyboru', (
    tester,
  ) async {
    await open(tester);
    await type(tester, 'o');
    await tapVisible(tester, person('Bob Kowal'));
    await tapVisible(tester, person('Ola Nowak'));
    await tapVisible(tester, person('Ewa Lis'));
    expect(find.text('Wybrano 3 osoby'), findsOneWidget);

    await tapVisible(tester, person('Ewa Lis'));
    expect(find.text('Wybrano 2 osoby'), findsOneWidget);
    await tapVisible(tester, start);

    expect(deps.rooms.opened, [
      ['bob', 'ola'],
    ]);
    expect(find.text('pokój dm-bob-ola'), findsOneWidget);
  });

  testWidgets('wybór zostaje przy zmianie zapytania', (tester) async {
    await open(tester);
    await type(tester, 'bob');
    await tapVisible(tester, person('Bob Kowal'));
    deps.answer = (_) => (users: [ola], rooms: const <Room>[]);
    await type(tester, 'ola');

    expect(person('Bob Kowal'), findsOneWidget);
    expect(checkbox(tester, 'Bob Kowal').value, isTrue);
    expect(person('Ola Nowak'), findsOneWidget);
  });

  testWidgets('„#” zawęża do pokoi: bez osób i bez szukania osób', (
    tester,
  ) async {
    await open(tester);
    await type(tester, '#ogl');
    expect(deps.queries, ['#ogl']);
    expect(find.text('Osoby'), findsNothing);
    expect(find.text('ogloszenia'), findsOneWidget);
  });

  testWidgets('mój pokój otwiera się od razu', (tester) async {
    await open(tester);
    await type(tester, 'general');
    await tapVisible(tester, find.widgetWithText(RcMenuItemTile, 'general'));
    expect(find.text('pokój rGen'), findsOneWidget);
    expect(deps.rooms.opened, isEmpty);
  });

  testWidgets('kanał z serwera otwiera się od razu', (tester) async {
    await open(tester);
    await type(tester, 'ogl');
    await tapVisible(tester, find.text('ogloszenia'));
    expect(find.text('pokój rOgloszenia'), findsOneWidget);
  });

  testWidgets('szukanie: „Szukam…”, potem brak wyników', (tester) async {
    final answer = Completer<Spotlight>();
    deps.answer = (_) => answer.future;
    await open(tester);
    await type(tester, 'xyz');
    expect(find.text('Szukam…'), findsOneWidget);

    answer.complete((users: const <UserRef>[], rooms: const <Room>[]));
    await tester.pump();
    expect(find.text('Brak wyników dla „xyz”.'), findsOneWidget);
  });

  testWidgets('brak sieci: komunikat, lokalne trafienia i ponowienie', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    deps.answer = (_) => throw const RcNetworkException('offline');
    await open(tester);
    await type(tester, 'gen');

    const message =
        'Nie udało się wyszukać. Brak połączenia z serwerem. '
        'Sprawdź adres i sieć.';
    expect(find.text(message), findsOneWidget);
    expect(
      tester.getSemantics(find.text(message)),
      isSemantics(isLiveRegion: true),
    );
    expect(find.text('general'), findsOneWidget);

    deps.answer = (query) => query.startsWith('@')
        ? (users: [bob], rooms: const <Room>[])
        : (users: const <UserRef>[], rooms: const <Room>[]);
    deps.queries.clear();
    await tapVisible(tester, find.widgetWithText(RcButton, 'Spróbuj ponownie'));
    expect(deps.queries, unorderedEquals(['gen', '@gen']));
    expect(find.text(message), findsNothing);
    expect(person('Bob Kowal'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('błąd zakładania rozmowy: komunikat, okno zostaje', (
    tester,
  ) async {
    deps.rooms.openError = const RcNetworkException('offline');
    await open(tester);
    await type(tester, 'bob');
    await tapVisible(tester, person('Bob Kowal'));
    await tapVisible(tester, start);

    expect(
      find.text(
        'Nie udało się otworzyć rozmowy. Brak połączenia z serwerem. '
        'Sprawdź adres i sieć.',
      ),
      findsOneWidget,
    );
    expect(find.text('Nowa rozmowa'), findsOneWidget);
  });

  testWidgets('limit osób z ustawień serwera', (tester) async {
    deps = NewChatDeps(settings: {directMessageMaxUsersSetting: 3});
    await open(tester);
    await type(tester, 'o');
    await tapVisible(tester, person('Bob Kowal'));
    await tapVisible(tester, person('Ola Nowak'));

    expect(
      find.text('Rozmowa grupowa może mieć oprócz Ciebie najwyżej 2 osoby.'),
      findsOneWidget,
    );
    expect(checkbox(tester, 'Ewa Lis').onChanged, isNull);
    expect(checkbox(tester, 'Bob Kowal').onChanged, isNotNull);
  });

  group('klawiatura', () {
    testWidgets('Tab i strzałki po wynikach, spacja zaznacza osobę', (
      tester,
    ) async {
      await open(tester);
      await type(tester, 'bob');

      // Za polem jest przycisk czyszczenia, potem pierwszy wynik.
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(hasFocusWithin(person('Bob Kowal')), isTrue);

      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();
      expect(checkbox(tester, 'Bob Kowal').value, isTrue);

      // Zaznaczona osoba przechodzi do „Wybrano 1 osobę” razem z fokusem.
      expect(find.text('Wybrano 1 osobę'), findsOneWidget);
      expect(hasFocusWithin(person('Bob Kowal')), isTrue);

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      expect(hasFocusWithin(person('Ewa Lis')), isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pump();
      expect(hasFocusWithin(person('Bob Kowal')), isTrue);

      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();
      expect(checkbox(tester, 'Bob Kowal').value, isFalse);
      expect(hasFocusWithin(person('Bob Kowal')), isTrue);
    });

    testWidgets('Enter w polu z wybranymi osobami zakłada rozmowę', (
      tester,
    ) async {
      await open(tester);
      await type(tester, 'bob');
      await tapVisible(tester, person('Bob Kowal'));
      await tester.showKeyboard(search);
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      expect(find.text('pokój dm-bob'), findsOneWidget);
    });

    testWidgets('Esc czyści pole, drugie Esc zamyka okno', (tester) async {
      await open(tester);
      await type(tester, 'bob');
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(tester.widget<TextField>(search).controller!.text, isEmpty);
      expect(find.text('Nowa rozmowa'), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text('Nowa rozmowa'), findsNothing);
      expect(find.text('Otwórz'), findsOneWidget);
    });
  });

  testWidgets('wiersz osoby ma stan zaznaczenia w semantyce', (tester) async {
    final semantics = tester.ensureSemantics();
    await open(tester);
    await type(tester, 'bob');
    await tapVisible(tester, person('Bob Kowal'));
    expect(
      tester.getSemantics(person('Bob Kowal')),
      isSemantics(isChecked: true, hasCheckedState: true),
    );
    semantics.dispose();
  });

  testWidgets('wąskie okno: okno na cały ekran', (tester) async {
    await open(tester, size: const Size(390, 800));
    expect(tester.getSize(find.byType(RcModal)).width, 390);
  });

  for (final scale in [1.5, 2.0]) {
    testWidgets('szerokość 320, tekst ×$scale: bez przepełnień', (
      tester,
    ) async {
      await open(tester, size: const Size(320, 640), textScale: scale);
      await type(tester, 'o');
      await tapVisible(tester, person('Bob Kowal'));
      expect(tester.takeException(), isNull);
      expect(find.text('Wybrano 1 osobę'), findsOneWidget);
    });
  }
}
