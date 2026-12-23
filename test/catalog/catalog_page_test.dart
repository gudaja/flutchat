import 'package:flutchat/src/catalog/catalog_page.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import '../room/room_page_harness.dart';
import '../room_create/create_harness.dart';
import '../room_info/room_info_harness.dart';

final _created = DateTime.utc(2026, 3, 4, 10);

/// Kanały `kanal0…kanal{total-1}` i dwie osoby.
DirectoryPage _page(DirectoryType type, int offset, int count, int total) =>
    switch (type) {
      DirectoryType.users => (
        entries: const [
          DirectoryUser(id: 'uBob456', username: 'bob', name: 'Bob Kowal'),
          DirectoryUser(id: 'uEwa789', username: 'ewa'),
        ],
        total: 2,
      ),
      _ => (
        entries: [
          for (var i = offset; i < (offset + count).clamp(0, total); i++)
            DirectoryRoom(
              id: 'c$i',
              type: RoomType.channel,
              name: 'kanal$i',
              topic: i == 0 ? 'Ogłoszenia firmy' : null,
              usersCount: 10 + i,
              createdAt: _created,
              teamMain: type == DirectoryType.teams,
            ),
        ],
        total: total,
      ),
    };

void main() {
  late RoomPageDeps deps;
  late GoRouter router;
  late List<String> calls;

  setUpAll(() {
    registerFallbackValue(DirectoryType.channels);
    registerFallbackValue(DirectorySort.byName);
  });

  void stubDirectory({int total = 3}) {
    when(
      () => deps.api.directory(
        any(),
        text: any(named: 'text'),
        sort: any(named: 'sort'),
        offset: any(named: 'offset'),
        count: any(named: 'count'),
      ),
    ).thenAnswer((call) async {
      final type = call.positionalArguments.single as DirectoryType;
      final text = call.namedArguments[#text] as String;
      final sort = call.namedArguments[#sort] as DirectorySort;
      final offset = call.namedArguments[#offset] as int;
      final count = call.namedArguments[#count] as int;
      calls.add(
        '${type.name} "$text" ${sort.field.name} '
        '${sort.ascending ? 'asc' : 'desc'} $offset',
      );
      return _page(type, offset, count, total);
    });
  }

  setUp(() {
    calls = [];
    deps = RoomPageDeps(session: roomInfoSession)
      ..permissions = roomInfoPermissions;
    stubDirectory();
  });

  Future<void> pump(
    WidgetTester tester, {
    Size size = const Size(1100, 800),
    double textScale = 1,
  }) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = size;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await deps.start();
    await tester.pumpWidget(
      createApp(
        deps,
        home: const CatalogPage(toLocal: utc),
        router: (value) => router = value,
      ),
    );
    await tester.pumpAndSettle();
  }

  String location() => router.routerDelegate.currentConfiguration.uri.path;

  testWidgets('kanały z kolumnami; wiersz otwiera pokój', (tester) async {
    await pump(tester);

    expect(calls.first, 'channels "" name asc 0');
    expect(find.text('kanal0'), findsOneWidget);
    expect(find.text('Ogłoszenia firmy'), findsOneWidget);
    expect(find.text('10'), findsOneWidget);
    expect(find.text('Członkowie'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('^kanal1, 11')), findsOneWidget);

    await tester.tap(find.text('kanal1'));
    await tester.pumpAndSettle();
    expect(location(), '/pokoj/c1');
  });

  testWidgets('zakładka osób; osoba otwiera rozmowę bezpośrednią', (
    tester,
  ) async {
    await pump(tester);
    await tester.tap(find.bySemanticsLabel('Użytkownicy'));
    await tester.pumpAndSettle();

    expect(calls.last, startsWith('users ""'));
    expect(find.text('Bob Kowal'), findsOneWidget);
    expect(find.text('@bob'), findsOneWidget);
    expect(find.text('Nazwa użytkownika'), findsOneWidget);

    await tester.tap(find.text('Bob Kowal'));
    await tester.pumpAndSettle();
    expect(deps.rooms.directs, [
      ['bob'],
    ]);
    expect(location(), '/pokoj/dm-bob');
  });

  testWidgets('sortowanie z nagłówka: klik, potem Enter z klawiatury', (
    tester,
  ) async {
    await pump(tester);

    await tester.tap(find.bySemanticsLabel('Sortuj według: Członkowie'));
    await tester.pumpAndSettle();
    expect(calls.last, 'channels "" usersCount asc 0');
    expect(
      find.bySemanticsLabel('Członkowie, sortowanie rosnąco'),
      findsOneWidget,
    );

    Focus.of(tester.element(find.text('Członkowie'))).requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(calls.last, 'channels "" usersCount desc 0');
  });

  testWidgets('wyszukiwanie po chwili wysyła tekst', (tester) async {
    await pump(tester);
    await tester.enterText(find.byType(EditableText), 'kan');
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();

    expect(calls.last, 'channels "kan" name asc 0');
  });

  testWidgets('przewinięcie do końca wczytuje następną stronę', (tester) async {
    stubDirectory(total: 60);
    await pump(tester);
    expect(calls, hasLength(1));

    await tester.drag(find.byType(ListView), const Offset(0, -3000));
    await tester.pumpAndSettle();
    expect(calls.map((call) => call.split(' ').last), ['0', '25', '50']);
  });

  testWidgets(
    'moje zespoły: kanały, członkowie, wejście do zespołu (TEAM-06)',
    (tester) async {
      deps.teams.mine = [
        TeamSummary(
          id: 't1',
          name: 'ekipa',
          roomId: 'rTeam',
          channels: 4,
          members: 12,
          createdAt: _created,
        ),
      ];
      await pump(tester);
      await tester.tap(find.bySemanticsLabel('Moje zespoły'));
      await tester.pumpAndSettle();

      expect(find.text('ekipa'), findsOneWidget);
      // Zakładka „Kanały” i kolumna liczby kanałów.
      expect(find.text('Kanały'), findsNWidgets(2));
      expect(find.text('Członkowie'), findsOneWidget);
      expect(find.text('4'), findsOneWidget);
      expect(find.text('12'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('^ekipa, 4, 12')), findsOneWidget);
      expect(find.byIcon(RcIcons.team), findsOneWidget);

      await tester.tap(find.text('ekipa'));
      await tester.pumpAndSettle();
      expect(location(), '/pokoj/rTeam');
    },
  );

  testWidgets('moje zespoły: stan pusty i błąd z ponowieniem', (tester) async {
    deps.teams.errors['myTeams'] = const RcNetworkException('brak sieci');
    await pump(tester);
    await tester.tap(find.bySemanticsLabel('Moje zespoły'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(RcButton, 'Spróbuj ponownie'), findsOneWidget);

    await tester.tap(find.widgetWithText(RcButton, 'Spróbuj ponownie'));
    await tester.pumpAndSettle();
    expect(find.text('Nie należysz do żadnego zespołu.'), findsOneWidget);
  });

  for (final scale in [1.5, 2.0]) {
    testWidgets('320 px, tekst ×$scale: tylko kolumna nazwy, bez przepełnień', (
      tester,
    ) async {
      await pump(tester, size: const Size(320, 640), textScale: scale);

      expect(find.text('Członkowie'), findsNothing);
      expect(find.text('kanal0'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
