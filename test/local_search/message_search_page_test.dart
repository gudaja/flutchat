import 'package:flutchat/src/app/routes.dart';
import 'package:flutchat/src/local_search/message_search_cubit.dart';
import 'package:flutchat/src/local_search/search_hit_tile.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import '../login/entry_harness.dart' show setView;
import '../room/fakes.dart';
import 'local_search_harness.dart';

void main() {
  Finder field() => find.descendant(
    of: find.byType(RcSearchField),
    matching: find.byType(TextField),
  );

  /// Tła wyróżnień w tekście wyniku [id].
  List<String> marked(WidgetTester tester, String id) {
    final texts = tester.widgetList<RichText>(
      find.descendant(
        of: find.byKey(ValueKey(id)),
        matching: find.byType(RichText),
      ),
    );
    final out = <String>[];
    for (final text in texts) {
      text.text.visitChildren((span) {
        if (span is TextSpan &&
            span.style?.backgroundColor != null &&
            span.text != null) {
          out.add(span.text!);
        }
        return true;
      });
    }
    return out;
  }

  testWidgets('wyniki na żywo z wyróżnieniem bez ogonków, autor, pokój, data, '
      'zakres na urządzeniu i przejście do wiadomości', (tester) async {
    final deps = LocalSearchDeps();
    await deps.start();
    setView(tester, const Size(900, 900));
    await tester.pumpWidget(deps.app());
    await tester.pumpAndSettle();
    expect(find.text('Wpisz tekst albo wybierz filtr.'), findsOneWidget);
    expect(
      find.text(
        'Na tym urządzeniu są wiadomości od 12 marca 2026. Starszych może '
        'brakować.',
      ),
      findsOneWidget,
    );

    await tester.enterText(field(), 'zolc');
    await tester.pumpAndSettle();
    expect(find.byType(SearchHitTile), findsOneWidget);
    expect(marked(tester, 'm1'), ['żółć']);
    expect(find.text('Bob Kowal'), findsNothing);
    expect(find.text('bob'), findsOneWidget);
    expect(find.text('general'), findsOneWidget);
    expect(find.text('24 grudnia 2026, 10:00'), findsOneWidget);

    await tester.enterText(field(), 'raport');
    await tester.pumpAndSettle();
    expect(find.byType(SearchHitTile), findsNWidgets(3));
    // Trafienie w nazwie pliku pod treścią; wiadomość z archiwum ma znak.
    expect(marked(tester, 'm2'), ['Raport', 'raport']);
    expect(find.byIcon(RcIcons.archive), findsOneWidget);
    expect(
      find.bySemanticsLabel(
        RegExp(
          r'^bob w general, 12 marca 2026, 09:30: Stary raport.*'
          r'Tylko na tym urządzeniu',
        ),
      ),
      findsOneWidget,
    );

    await tester.tap(find.text('Stary raport, którego serwer już nie ma'));
    await tester.pumpAndSettle();
    expect(
      find.text('adres ${Routes.withMessage('/pokoj/r1', 'm3')}'),
      findsOneWidget,
    );
  });

  testWidgets('filtry osoby, pokoju, daty i plików', (tester) async {
    final deps = LocalSearchDeps();
    await deps.start();
    setView(tester, const Size(900, 900));
    await tester.pumpWidget(
      deps.app(location: Routes.searchMessages('raport')),
    );
    await tester.pumpAndSettle();
    expect(find.byType(SearchHitTile), findsNWidgets(3));

    await tester.tap(find.text('Osoba: wszyscy'));
    await tester.pumpAndSettle();
    await tester.enterText(field().last, 'lis');
    await tester.pumpAndSettle();
    await tester.tap(find.text('ewa').last);
    await tester.pumpAndSettle();
    expect(find.text('Osoba: ewa'), findsOneWidget);
    expect(deps.search.queries.last.authorId, ewa.id);
    expect(find.byType(SearchHitTile), findsOneWidget);

    await tester.tap(find.text('Osoba: ewa'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('wszyscy'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pokój: wszystkie'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('general').last);
    await tester.pumpAndSettle();
    expect(deps.search.queries.last.rids, {'r1'});
    expect(find.byType(SearchHitTile), findsNWidgets(2));

    await tester.tap(find.text('Data: dowolna'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Data: starsze niż rok'));
    await tester.pumpAndSettle();
    expect(deps.search.queries.last.to, isNotNull);

    await tester.tap(find.text('Tylko z plikami'));
    await tester.pumpAndSettle();
    expect(deps.search.queries.last.hasFile, isTrue);
    expect(find.text('Brak wyników na tym urządzeniu.'), findsOneWidget);
  });

  testWidgets('własny zakres dat z okna wyboru', (tester) async {
    final deps = LocalSearchDeps();
    await deps.start();
    setView(tester, const Size(900, 900));
    await tester.pumpWidget(
      deps.app(location: Routes.searchMessages('raport')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Data: dowolna'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Data: własny zakres…'));
    await tester.pumpAndSettle();
    // Wpisanie dat zamiast kalendarza.
    await tester.tap(find.byIcon(Icons.edit_outlined));
    await tester.pumpAndSettle();
    final fields = find.descendant(
      of: find.byType(Dialog),
      matching: find.byType(TextField),
    );
    await tester.enterText(fields.at(0), '01.03.2026');
    await tester.enterText(fields.at(1), '12.03.2026');
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    expect(find.text('Data: 1.03.2026 – 12.03.2026'), findsOneWidget);
    final query = deps.search.queries.last;
    expect(query.from, DateTime(2026, 3));
    expect(query.to, DateTime(2026, 3, 13));
    // Tylko wiadomość z 12 marca.
    expect(find.byType(SearchHitTile), findsOneWidget);

    // Powrót do gotowego zakresu usuwa własny.
    await tester.tap(find.text('Data: 1.03.2026 – 12.03.2026'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Data: dowolna'));
    await tester.pumpAndSettle();
    expect(deps.search.queries.last.from, isNull);
    expect(find.byType(SearchHitTile), findsNWidgets(3));
  });

  testWidgets('ekran dotykowy: fokus w polu po otwarciu, ale nie po powrocie '
      'z wiadomości do wyników', (tester) async {
    final deps = LocalSearchDeps();
    await deps.start();
    setView(tester, const Size(390, 800));
    late GoRouter router;
    await tester.pumpWidget(
      deps.app(
        theme: RcThemes.light(
          metrics: RcMetrics.forProfile(RcInputProfile.touch),
        ),
        onRouter: (r) => router = r,
      ),
    );
    await tester.pumpAndSettle();
    bool focused() => tester.widget<TextField>(field()).focusNode!.hasFocus;
    expect(focused(), isTrue);

    await tester.enterText(field(), 'wyjazdu');
    await tester.pumpAndSettle();
    router.go('/pokoj/r2');
    await tester.pumpAndSettle();
    router.go(Routes.messageSearch);
    await tester.pumpAndSettle();
    expect(find.byType(SearchHitTile), findsWidgets);
    expect(focused(), isFalse);
  });

  testWidgets('klawiatura: Tab z pola do filtrów i wyników, Enter otwiera '
      'wiadomość', (tester) async {
    final deps = LocalSearchDeps();
    await deps.start();
    setView(tester, const Size(900, 900));
    await tester.pumpWidget(deps.app());
    await tester.pumpAndSettle();
    // Pole ma fokus od razu (profil desktopowy).
    await tester.sendKeyEvent(LogicalKeyboardKey.keyR);
    await tester.enterText(field(), 'wyjazdu');
    await tester.pumpAndSettle();
    var found = false;
    for (var i = 0; i < 12 && !found; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      found =
          FocusManager.instance.primaryFocus?.context
              ?.findAncestorWidgetOfExactType<SearchHitTile>() !=
          null;
    }
    expect(found, isTrue, reason: 'wynik osiągalny Tabem');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(
      find.text('adres ${Routes.withMessage('/pokoj/r2', 'm2')}'),
      findsOneWidget,
    );
  });

  testWidgets('operatory (SRCH-05): ściąga w pustym stanie, podpowiedzi osób '
      'i pokoi, filtry pokazują to samo co tekst', (tester) async {
    final deps = LocalSearchDeps();
    await deps.start();
    setView(tester, const Size(900, 900));
    await tester.pumpWidget(deps.app());
    await tester.pumpAndSettle();
    expect(find.text('Operatory (działają też angielskie)'), findsOneWidget);
    expect(find.text('od:anna'), findsOneWidget);
    expect(find.text('ma:plik  ma:link'), findsOneWidget);
    expect(find.text('-słowo'), findsOneWidget);

    String fieldText() => tester.widget<TextField>(field()).controller!.text;

    await tester.enterText(field(), 'raport od:e');
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Podpowiedzi'), findsOneWidget);
    // Jedyna pasująca osoba działa już w trakcie pisania.
    expect(find.text('Osoba: ewa'), findsOneWidget);
    await tester.tap(find.widgetWithText(RcMenuItemTile, 'ewa'));
    await tester.pumpAndSettle();
    expect(fieldText(), 'raport od:ewa ');
    expect(find.bySemanticsLabel('Podpowiedzi'), findsNothing);
    expect(find.text('Osoba: ewa'), findsOneWidget);
    expect(deps.search.queries.last.authorId, ewa.id);
    expect(find.byType(SearchHitTile), findsOneWidget);

    // Wybór w filtrze zastępuje operator w polu.
    await tester.tap(find.text('Osoba: ewa'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('wszyscy'));
    await tester.pumpAndSettle();
    expect(fieldText(), 'raport');
    expect(find.text('Osoba: wszyscy'), findsOneWidget);
    expect(find.byType(SearchHitTile), findsNWidgets(3));

    // Angielska nazwa operatora zostaje po wyborze podpowiedzi pokoju.
    await tester.enterText(field(), 'raport in:wyj');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(RcMenuItemTile, 'wyjazdy'));
    await tester.pumpAndSettle();
    expect(fieldText(), 'raport in:wyjazdy ');
    expect(find.text('Pokój: wyjazdy'), findsOneWidget);
    expect(deps.search.queries.last.rids, {'r2'});

    // `ma:plik` zaznacza pole wyboru, odznaczenie usuwa operator.
    await tester.enterText(field(), 'raport ma:plik');
    await tester.pumpAndSettle();
    expect(tester.widget<RcCheckbox>(find.byType(RcCheckbox)).value, isTrue);
    expect(find.byType(SearchHitTile), findsOneWidget);
    await tester.tap(find.text('Tylko z plikami'));
    await tester.pumpAndSettle();
    expect(fieldText(), 'raport');
    expect(tester.widget<RcCheckbox>(find.byType(RcCheckbox)).value, isFalse);

    // Daty z operatorów w filtrze daty: dni graniczne poza zakresem.
    await tester.enterText(field(), 'raport po:2026-12-01 przed:2026-12-10');
    await tester.pumpAndSettle();
    expect(find.text('Data: 2.12.2026 – 9.12.2026'), findsOneWidget);
    await tester.enterText(field(), 'raport po:dziś');
    await tester.pumpAndSettle();
    expect(find.textContaining('Data: od '), findsOneWidget);

    // Osoba spoza urządzenia i niepełny operator.
    await tester.enterText(field(), 'raport od:zenon');
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Na tym urządzeniu nie ma wiadomości osoby „zenon”. Wybierz osobę '
        'z podpowiedzi albo w filtrze.',
      ),
      findsOneWidget,
    );
    expect(find.text('Osoba: zenon'), findsOneWidget);
    await tester.enterText(field(), 'raport przed:2026-1');
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byType(SearchHitTile), findsNWidgets(3));
  });

  for (final (width, scale) in [(320.0, 1.0), (320.0, 2.0), (700.0, 1.5)]) {
    testWidgets('okno $width, tekst ×$scale: bez przepełnień', (tester) async {
      final deps = LocalSearchDeps();
      await deps.start();
      // Najdłuższa etykieta filtra daty: własny zakres.
      await deps.cubit.setFilters(
        MessageSearchFilters(
          date: SearchDateRange.custom,
          days: (first: DateTime(2026, 3), last: DateTime(2026, 12, 31)),
        ),
      );
      setView(tester, Size(width, 800), textScale: scale);
      await tester.pumpWidget(
        deps.app(location: Routes.searchMessages('raport')),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(SearchHitTile), findsWidgets);
    });
  }
}
