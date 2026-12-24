import 'package:flutchat/src/app/routes.dart';
import 'package:flutchat/src/local_search/search_hit_tile.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import '../helpers/fakes.dart' show testRoom;
import '../login/entry_harness.dart' show setView;
import '../room/fakes.dart';
import 'local_search_harness.dart';

/// Chwila opuszczenia pokoju „stary” (czas lokalny testu jak w UTC).
final _leftAt = DateTime(2026, 12, 20, 9, 15);

LeftRoom _room({String rid = 'r9', String name = 'stary', int messages = 1}) =>
    LeftRoom(
      entry: testRoom(rid, name, type: RoomType.privateGroup),
      leftAt: _leftAt,
      messages: messages,
    );

/// Wiadomość opuszczonego pokoju r9, zachowana przy wyjściu.
Message _kept() => message(
  'm9',
  rid: 'r9',
  text: 'Raport z opuszczonego pokoju',
  after: const Duration(days: 1),
).copyWith(archivedAt: _leftAt.toUtc());

/// Opuszczone pokoje (ARC-09) na stronie historii i w szukaniu.
void main() {
  Finder field() => find.descendant(
    of: find.byType(RcSearchField),
    matching: find.byType(TextField),
  );

  Future<void> confirm(WidgetTester tester, String label) async {
    await tester.tap(
      find.descendant(
        of: find.byType(RcModal),
        matching: find.widgetWithText(RcButton, label),
      ),
    );
    await tester.pumpAndSettle();
  }

  group('historia na tym urządzeniu', () {
    Future<LocalSearchDeps> open(
      WidgetTester tester, {
      List<LeftRoom>? left,
      Size size = const Size(900, 1000),
      double textScale = 1,
    }) async {
      final deps = LocalSearchDeps();
      deps.archive
        ..enabled = true
        ..left = left ?? [_room(messages: 1250), _room(rid: 'r8', name: 'b')];
      await deps.start();
      setView(tester, size, textScale: textScale);
      await tester.pumpWidget(deps.app(location: Routes.deviceHistory));
      await tester.pumpAndSettle();
      return deps;
    }

    testWidgets('bez opuszczonych pokoi sekcji nie ma', (tester) async {
      await open(tester, left: const []);
      expect(find.text('Opuszczone pokoje'), findsNothing);
    });

    testWidgets('nazwa, chwila opuszczenia i liczba wiadomości; „Otwórz” '
        'prowadzi do pokoju', (tester) async {
      await open(tester);
      expect(find.text('Opuszczone pokoje'), findsOneWidget);
      expect(find.text('stary'), findsOneWidget);
      expect(
        find.text('Opuszczono 20 gru 2026 09:15. Wiadomości: 1\u00a0250.'),
        findsOneWidget,
      );
      await tester.ensureVisible(find.text('Otwórz').first);
      await tester.tap(find.text('Otwórz').first);
      await tester.pumpAndSettle();
      expect(find.text('adres /pokoj/r9'), findsOneWidget);
    });

    testWidgets('historia z pliku, w którym pokój był dołączony: opis bez '
        '„opuszczono”, z chwilą zapisu pliku', (tester) async {
      final room = _room(messages: 7);
      await open(
        tester,
        left: [
          LeftRoom(
            entry: room.entry,
            leftAt: room.leftAt,
            messages: room.messages,
            fromFile: true,
          ),
        ],
      );
      expect(
        find.text(
          'Przywrócono z pliku, stan z 20 gru 2026 09:15. Nie należysz teraz '
          'do tego pokoju. Wiadomości: 7.',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('Opuszczono'), findsNothing);
    });

    testWidgets('„Usuń historię” po potwierdzeniu, którego nie da się cofnąć; '
        'rezygnacja nic nie usuwa', (tester) async {
      final deps = await open(tester);
      final delete = find.text('Usuń historię').first;
      await tester.ensureVisible(delete);
      await tester.tap(delete);
      await tester.pumpAndSettle();
      expect(find.text('Usunąć historię pokoju?'), findsOneWidget);
      expect(
        find.text(
          'Wiadomości, wątki i kopie plików pokoju „stary” znikną z tego '
          'urządzenia na zawsze. Nie da się ich odzyskać.',
        ),
        findsOneWidget,
      );
      await confirm(tester, 'Anuluj');
      expect(deps.archive.calls, isEmpty);

      await tester.tap(delete);
      await tester.pumpAndSettle();
      await confirm(tester, 'Usuń');
      expect(deps.archive.calls, ['forget r9']);
      expect(find.text('stary'), findsNothing);
      expect(find.text('b'), findsOneWidget);

      await tester.tap(find.text('Usuń historię'));
      await tester.pumpAndSettle();
      await confirm(tester, 'Usuń');
      expect(find.text('Opuszczone pokoje'), findsNothing);
    });

    testWidgets('klawiatura i czytnik: nagłówek sekcji, Tab do „Otwórz” i '
        'Enter', (tester) async {
      final semantics = tester.ensureSemantics();
      await open(tester, left: [_room()]);
      expect(
        tester.getSemantics(find.text('Opuszczone pokoje')),
        matchesSemantics(label: 'Opuszczone pokoje', isHeader: true),
      );
      final button = tester.widget<RcButton>(
        find.ancestor(of: find.text('Otwórz'), matching: find.byType(RcButton)),
      );
      bool focused() =>
          FocusManager.instance.primaryFocus?.context
              ?.findAncestorWidgetOfExactType<RcButton>() ==
          button;
      // Tab po kolei przez stronę aż do „Otwórz”.
      for (var i = 0; i < 60 && !focused(); i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
      }
      expect(focused(), isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.text('adres /pokoj/r9'), findsOneWidget);
      semantics.dispose();
    });

    for (final scale in [1.5, 2.0]) {
      testWidgets('szerokość 320, tekst ×$scale: bez przepełnienia', (
        tester,
      ) async {
        await open(tester, size: const Size(320, 1400), textScale: scale);
        await tester.ensureVisible(find.text('Opuszczone pokoje'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('Usuń historię'), findsNWidgets(2));
      });
    }
  });

  group('szukanie', () {
    Future<LocalSearchDeps> open(WidgetTester tester, {String? text}) async {
      final deps = LocalSearchDeps(messages: [...searchMessages(), _kept()]);
      deps.archive.left = [_room()];
      await deps.start();
      setView(tester, const Size(900, 900));
      await tester.pumpWidget(
        deps.app(
          location: text == null
              ? Routes.messageSearch
              : Routes.searchMessages(text),
        ),
      );
      await tester.pumpAndSettle();
      return deps;
    }

    testWidgets('wynik z opuszczonego pokoju z dopiskiem, bez opisu „usunięta '
        'po terminie”; prowadzi do wiadomości w historii pokoju', (
      tester,
    ) async {
      await open(tester, text: 'opuszczonego');
      expect(find.byType(SearchHitTile), findsOneWidget);
      expect(find.text('stary (opuszczony)'), findsOneWidget);
      expect(find.byIcon(RcIcons.archive), findsNothing);
      expect(
        find.bySemanticsLabel(RegExp('w stary \\(opuszczony\\)')),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel(RegExp('Tylko na tym urządzeniu')),
        findsNothing,
      );
      await tester.tap(find.text('Raport z opuszczonego pokoju'));
      await tester.pumpAndSettle();
      expect(
        find.text('adres ${Routes.withMessage('/pokoj/r9', 'm9')}'),
        findsOneWidget,
      );
    });

    testWidgets('filtr pokoju, podpowiedź i operator `w:` znają opuszczone', (
      tester,
    ) async {
      final deps = await open(tester, text: 'raport');
      expect(find.byType(SearchHitTile), findsNWidgets(4));

      await tester.tap(find.text('Pokój: wszystkie'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('stary (opuszczony)').last);
      await tester.pumpAndSettle();
      expect(deps.search.queries.last.rids, {'r9'});
      expect(find.byType(SearchHitTile), findsOneWidget);

      await tester.enterText(field(), 'raport w:sta');
      await tester.pumpAndSettle();
      await tester.tap(
        find.widgetWithText(RcMenuItemTile, 'stary (opuszczony)'),
      );
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(field()).controller!.text,
        'raport w:stary ',
      );
      expect(deps.search.queries.last.rids, {'r9'});
      expect(find.byType(SearchHitTile), findsOneWidget);
    });
  });
}
