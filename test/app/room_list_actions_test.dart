import 'package:flutchat/src/app/app.dart';
import 'package:flutchat/src/app/routes.dart';
import 'package:flutchat/src/external_login/external_login_factory.dart';
import 'package:flutchat/src/rooms/keyboard_shortcuts.dart';
import 'package:flutchat/src/storage/settings_store.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/external_login_fakes.dart';
import '../helpers/fakes.dart';

const _narrow = Size(400, 800);
const _wide = Size(1200, 800);

/// Pokoje, które zapisują otwierane rozmowy.
class _Rooms extends FakeRoomRepository {
  final opened = <List<String>>[];

  /// Jak nakładka danych: subskrypcja od razu ma flagę nieprzeczytanego.
  @override
  Future<void> markUnread(String rid) async {
    calls.add('markUnread $rid');
    emit([
      for (final entry in current)
        if (entry.rid == rid)
          RoomEntry(subscription: entry.subscription.copyWith(alert: true))
        else
          entry,
    ]);
  }

  @override
  Future<String> openDirectMessage(List<String> usernames) async {
    opened.add(usernames);
    return 'dm';
  }
}

void main() {
  late MemorySessionStore store;
  late FakeAccounts accounts;
  late _Rooms rooms;

  final general = testRoom('r1', 'general');
  final lodz = testRoom('r2', 'lodz', friendlyName: 'Łódź');
  final news = testRoom('r3', 'nowosci', unread: 2);
  final dm = testRoom('r4', 'ewa', type: RoomType.direct);

  setUpAll(() => registerFallbackValue(Uri()));

  setUp(() {
    store = MemorySessionStore([testSession()]);
    rooms = _Rooms()..current = [general, lodz, news, dm];
    accounts = FakeAccounts()..rooms = rooms;
  });

  Future<void> pumpApp(
    WidgetTester tester, {
    Size size = _wide,
    String initialLocation = Routes.rooms,
  }) async {
    SharedPreferences.setMockInitialValues({'jezyk': 'pl'});
    final shared = await SharedPreferences.getInstance();
    final api = MockServerApi();
    when(() => api.publicSettings(any()))
        .thenAnswer((_) async => const ServerSettings({}));
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      FlutchatApp(
        initialLocation: initialLocation,
        externalLogin: ExternalLoginFactory(
          api: FakeExternalAuthApi(),
          authenticator: FakeWebAuthenticator(),
        ),
        dependencies: AppDependencies(
          serverApi: api,
          sessionStore: store,
          settingsStore: SettingsStore(shared),
          accountFactory: accounts.call,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder tile(String title) => find.widgetWithText(RcRoomTile, title);
  Uri location(WidgetTester tester) =>
      GoRouter.of(tester.element(find.byType(RcAppTopBar)))
          .routerDelegate
          .currentConfiguration
          .uri;
  final search = find.descendant(
    of: find.byType(RcSearchField),
    matching: find.byType(TextField),
  );

  Future<void> rightClick(WidgetTester tester, String title) async {
    await tester.tap(
      tile(title),
      buttons: kSecondaryMouseButton,
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();
  }

  Future<void> choose(WidgetTester tester, String item) async {
    await tester.tap(find.text(item).last);
    await tester.pumpAndSettle();
  }

  group('menu pokoju na liście', () {
    testWidgets('prawy przycisk: pozycje w kolejności oryginału i '
        'przeczytany razem z wątkami', (tester) async {
      await pumpApp(tester);
      await rightClick(tester, 'nowosci');
      final labels = [
        'Ukryj',
        'Oznacz jako przeczytany',
        'Dodaj do ulubionych',
      ];
      for (final label in labels) {
        expect(find.text(label), findsOneWidget);
      }
      final tops = [
        for (final label in labels) tester.getTopLeft(find.text(label)).dy,
      ];
      expect(tops, orderedEquals([...tops]..sort()));
      // Bez uprawnień `leave-c` nie ma wyjścia.
      expect(find.text('Opuść pokój'), findsNothing);

      await choose(tester, 'Oznacz jako przeczytany');
      expect(rooms.calls, contains('markRead r3 +wątki'));

      await rightClick(tester, 'general');
      await choose(tester, 'Dodaj do ulubionych');
      expect(rooms.calls, contains('setFavorite r1 true'));
    });

    testWidgets('nieprzeczytany na otwartym pokoju najpierw go zamyka, '
        'więc nie wraca sam do przeczytanego', (tester) async {
      await pumpApp(tester, initialLocation: Routes.room('r2'));
      await rightClick(tester, 'Łódź');
      await choose(tester, 'Oznacz jako nieprzeczytany');

      // Pokój nie zdąży oznaczyć się znów jako przeczytany, także po czasie.
      await tester.pump(const Duration(seconds: 3));
      expect(location(tester).path, Routes.rooms);
      expect(rooms.calls.last, 'markUnread r2');
    });

    testWidgets('ukrycie pyta, a „nie pytaj ponownie” zapisuje preferencję '
        'konta', (tester) async {
      await pumpApp(tester);
      await rightClick(tester, 'general');
      await choose(tester, 'Ukryj');
      expect(
        find.text('Czy na pewno chcesz ukryć kanał „general”?'),
        findsOneWidget,
      );
      await tester.tap(find.text('Nie pytaj ponownie'));
      await tester.pump();
      await tester.tap(find.text('Tak, ukryj'));
      await tester.pumpAndSettle();
      expect(rooms.calls, contains('hide r1'));
      expect(
        accounts.created.last.preferences.preferences.raw['dontAskAgainList'],
        [
          {'action': 'hideRoom', 'label': 'Ukryj'},
        ],
      );

      await rightClick(tester, 'ewa');
      await choose(tester, 'Ukryj');
      expect(find.text('Tak, ukryj'), findsNothing);
      expect(rooms.calls, contains('hide r4'));
    });

    testWidgets('anulowane ukrycie nic nie zmienia', (tester) async {
      await pumpApp(tester);
      await rightClick(tester, 'ewa');
      await choose(tester, 'Ukryj');
      expect(
        find.text('Czy na pewno chcesz ukryć rozmowę z „ewa”?'),
        findsOneWidget,
      );
      await tester.tap(find.text('Anuluj'));
      await tester.pumpAndSettle();
      expect(rooms.calls, isNot(contains('hide r4')));
      expect(
        accounts.created.last.preferences.preferences.raw['dontAskAgainList'],
        isNull,
      );
    });

    testWidgets('dotyk: przytrzymanie otwiera menu', (tester) async {
      await pumpApp(tester, size: _narrow);
      await tester.longPress(tile('general'));
      await tester.pumpAndSettle();
      expect(find.text('Oznacz jako nieprzeczytany'), findsOneWidget);
    });

    testWidgets('klawiatura: Shift+F10 na pokoju otwiera menu, Esc wraca '
        'fokusem do wiersza', (tester) async {
      await pumpApp(tester, size: _narrow);
      // Pole szukania, nagłówek grupy, pierwszy pokój.
      for (var i = 0; i < 3; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
      }
      final focused = FocusManager.instance.primaryFocus;
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.f10);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pumpAndSettle();
      expect(find.text('Ukryj'), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text('Ukryj'), findsNothing);
      expect(FocusManager.instance.primaryFocus, same(focused));
    });
  });

  group('szukanie', () {
    testWidgets('najpierw pokoje z listy, potem serwer bez powtórzeń; wybór '
        'osoby otwiera rozmowę', (tester) async {
      accounts.stubApi = (api) =>
          when(() => api.spotlight(any(), cancel: any(named: 'cancel')))
              .thenAnswer(
                (_) async => (
                  users: const [
                    UserRef(id: 'uEwa', username: 'ewa', name: 'Ewa'),
                    UserRef(id: 'uOla', username: 'ola-e', name: 'Ola'),
                  ],
                  rooms: const [
                    Room(id: 'r1', type: RoomType.channel, name: 'general'),
                    Room(id: 'r9', type: RoomType.channel, name: 'ekipa'),
                  ],
                ),
              );
      await pumpApp(tester);
      await tester.enterText(search, 'e');
      await tester.pump();
      expect(find.text('Szukanie na serwerze…'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();

      final titles = [
        for (final element in find.byType(RcRoomTile).evaluate())
          (element.widget as RcRoomTile).title,
      ];
      expect(titles, ['general', 'ewa', 'ola-e', 'ekipa']);
      final header = tester.getTopLeft(find.text('Na serwerze')).dy;
      expect(header, greaterThan(tester.getTopLeft(tile('ewa')).dy));
      expect(header, lessThan(tester.getTopLeft(tile('ola-e')).dy));

      await tester.tap(tile('ola-e'));
      await tester.pumpAndSettle();
      expect(rooms.opened, [
        ['ola-e'],
      ]);
      expect(location(tester).path, Routes.room('dm'));
    });

    testWidgets('@ zawęża do rozmów bezpośrednich, # do pokoi', (tester) async {
      await pumpApp(tester);
      await tester.enterText(search, '@e');
      await tester.pumpAndSettle();
      expect(tile('ewa'), findsOneWidget);
      expect(tile('general'), findsNothing);

      await tester.enterText(search, '#e');
      await tester.pumpAndSettle();
      expect(tile('ewa'), findsNothing);
      expect(tile('general'), findsOneWidget);
    });

    testWidgets('bez sieci: pokoje z listy i informacja o serwerze', (
      tester,
    ) async {
      accounts.stubApi = (api) =>
          when(() => api.spotlight(any(), cancel: any(named: 'cancel')))
              .thenThrow(const RcNetworkException('offline'));
      await pumpApp(tester);
      await tester.enterText(search, 'lod');
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      expect(tile('Łódź'), findsOneWidget);
      expect(find.text('Nie udało się przeszukać serwera.'), findsOneWidget);
    });

    testWidgets('Enter bez pokoi z listy otwiera pierwszy wynik z serwera', (
      tester,
    ) async {
      accounts.stubApi = (api) =>
          when(() => api.spotlight(any(), cancel: any(named: 'cancel')))
              .thenAnswer(
                (_) async => (
                  users: const <UserRef>[],
                  rooms: const [
                    Room(id: 'r9', type: RoomType.channel, name: 'zoo'),
                  ],
                ),
              );
      await pumpApp(tester);
      await tester.enterText(search, 'zoo');
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(location(tester).path, Routes.room('r9'));
      expect(tester.widget<TextField>(search).controller!.text, isEmpty);
    });
  });

  group('skróty', () {
    Future<void> focusApp(WidgetTester tester) async {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
    }

    testWidgets('Ctrl+P też przenosi do szukania', (tester) async {
      await pumpApp(tester);
      await focusApp(tester);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyP);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<EditableText>(
              find.descendant(of: search, matching: find.byType(EditableText)),
            )
            .focusNode
            .hasFocus,
        isTrue,
      );
    }, variant: TargetPlatformVariant.only(TargetPlatform.linux));

    testWidgets('Ctrl+Esc po potwierdzeniu czyta pokoje z nieprzeczytanymi', (
      tester,
    ) async {
      await pumpApp(tester);
      await focusApp(tester);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      expect(find.text('Wyczyścić wszystkie nieprzeczytane?'), findsOneWidget);
      await tester.tap(find.text('Tak, wyczyść'));
      await tester.pumpAndSettle();
      expect(rooms.calls, ['markRead r3 +wątki']);
    }, variant: TargetPlatformVariant.only(TargetPlatform.linux));

    // Jak `useEscapeKeyStroke` oryginału: Shift albo Ctrl z Esc na każdym systemie
    // (Ctrl+Esc w Windows otwiera menu Start).
    testWidgets('Shift+Esc też pyta o przeczytanie wszystkiego', (
      tester,
    ) async {
      await pumpApp(tester);
      await focusApp(tester);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pumpAndSettle();
      expect(find.text('Wyczyścić wszystkie nieprzeczytane?'), findsOneWidget);
    }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

    testWidgets('Shift+? pokazuje skróty, ale w polu tekstowym wpisuje znak', (
      tester,
    ) async {
      await pumpApp(tester);
      Future<void> question() async {
        await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.slash, character: '?');
        await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
        await tester.pumpAndSettle();
      }

      await tester.tap(search);
      await tester.pump();
      await question();
      expect(find.text('Skróty klawiszowe'), findsNothing);

      await focusApp(tester);
      await question();
      expect(find.text('Skróty klawiszowe'), findsOneWidget);
      expect(find.text('Następny pokój na liście'), findsOneWidget);
      expect(find.text('Alt + ↓'), findsOneWidget);
    }, variant: TargetPlatformVariant.only(TargetPlatform.linux));

    testWidgets('skróty także z menu konta', (tester) async {
      await pumpApp(tester);
      await tester.tap(find.byType(RcAccountButton));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Skróty klawiszowe'));
      await tester.pumpAndSettle();
      expect(find.text('Pokaż skróty klawiszowe'), findsOneWidget);
    }, variant: TargetPlatformVariant.only(TargetPlatform.linux));

    testWidgets('telefon: podpowiedzi skrótów dopiero po klawiszu z '
        'klawiatury fizycznej', (tester) async {
      // Klawisze z poprzednich testów.
      KeyboardHints.instance.debugReset();
      addTearDown(KeyboardHints.instance.debugReset);
      await pumpApp(tester);
      String? placeholder() =>
          tester.widget<RcSearchField>(find.byType(RcSearchField)).placeholder;
      expect(placeholder(), 'Szukaj pokoju');
      await tester.tap(find.byType(RcAccountButton));
      await tester.pumpAndSettle();
      expect(find.text('Skróty klawiszowe'), findsNothing);
      await tester.tapAt(Offset.zero);
      await tester.pumpAndSettle();

      // Klawiatura ekranowa wysyła jako klawisze najwyżej Enter i Backspace.
      await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(placeholder(), 'Szukaj pokoju');

      await tester.sendKeyEvent(LogicalKeyboardKey.keyA, character: 'a');
      await tester.pumpAndSettle();
      expect(placeholder(), 'Szukaj pokoju (Ctrl+K)');
      await tester.tap(find.byType(RcAccountButton));
      await tester.pumpAndSettle();
      expect(find.text('Skróty klawiszowe'), findsOneWidget);
    }, variant: TargetPlatformVariant.only(TargetPlatform.android));
  });

  group('gwiazdka ulubionego w nagłówku', () {
    testWidgets('pełna i żółta jak w oryginale', (tester) async {
      rooms.current = [
        general,
        RoomEntry(subscription: lodz.subscription.copyWith(favorite: true)),
      ];
      await pumpApp(tester, initialLocation: Routes.room('r2'));
      final star = find.descendant(
        of: find.byType(RcRoomHeader),
        matching: find.byIcon(RcIcons.starFilled),
      );
      expect(star, findsOneWidget);
      final context = tester.element(star);
      expect(
        tester.widget<Icon>(star).color,
        RcColors.of(context).statusFontOnWarning,
      );
    });

    testWidgets('bez `Favorite_Rooms` jej nie ma', (tester) async {
      accounts.settings = const ServerSettings({'Favorite_Rooms': false});
      await pumpApp(tester, initialLocation: Routes.room('r2'));
      expect(
        find.descendant(
          of: find.byType(RcRoomHeader),
          matching: find.byIcon(RcIcons.star),
        ),
        findsNothing,
      );
    });
  });
}
