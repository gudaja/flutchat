import 'dart:async';

import 'package:flutchat/l10n/generated/app_localizations.g.dart';
import 'package:flutchat/src/app/theme.dart';
import 'package:flutchat/src/media/server_image.dart';
import 'package:flutchat/src/preferences/memory_preferences.dart';
import 'package:flutchat/src/room/composer/composer_drafts.dart';
import 'package:flutchat/src/room/presence_registry.dart';
import 'package:flutchat/src/rooms/room_list_cubit.dart';
import 'package:flutchat/src/rooms/room_list_pane.dart';
import 'package:flutchat/src/rooms/room_list_peers.dart';
import 'package:flutchat/src/storage/settings_store.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import '../helpers/fakes.dart';

const myId = 'uAbC123';

RoomEntry room(
  String rid, {
  RoomType type = RoomType.channel,
  Subscription Function(Subscription)? sub,
  Room? details,
}) {
  final base = Subscription(id: 's-$rid', rid: rid, type: type, name: rid);
  return RoomEntry(subscription: sub?.call(base) ?? base, room: details);
}

RoomEntry dm(String username, String peerId) => RoomEntry(
  subscription: Subscription(
    id: 's-$peerId',
    rid: '$peerId$myId',
    type: RoomType.direct,
    name: username,
  ),
  room: Room(id: '$peerId$myId', type: RoomType.direct, uids: [myId, peerId]),
);

void main() {
  late FakeRoomRepository rooms;
  RoomListCubit? cubit;
  RoomListPeersCubit? peersCubit;
  late MockRestApi rest;
  late MockRealtime realtime;
  late StreamController<RealtimeEvent> events;
  late List<String> opened;
  late List<String> menus;
  Future<void> menu(
    RoomEntry entry,
    String title,
    Rect anchor,
    PointerDeviceKind? kind,
  ) async => menus.add(entry.rid);
  ServerSettings? serverSettings;

  setUpAll(() => registerFallbackValue(<String>{}));

  setUp(() {
    rooms = FakeRoomRepository();
    cubit = null;
    rest = MockRestApi();
    realtime = MockRealtime();
    events = StreamController.broadcast();
    when(() => realtime.statusChanges)
        .thenAnswer((_) => Stream.value(RealtimeStatus.connected));
    when(() => realtime.events).thenAnswer((_) => events.stream);
    when(() => rest.presence(any()))
        .thenAnswer((_) async => {'p1': UserPresence.away});
    peersCubit = null;
    serverSettings = null;
    opened = [];
    menus = [];
  });

  // Bez czekania: subskrypcje powstały w udawanym czasie testu widżetów, więc ich
  // zamknięcie nie skończyłoby się poza nim.
  tearDown(() {
    unawaited(cubit?.close());
    unawaited(peersCubit?.close());
    unawaited(events.close());
  });

  // Cubit powstaje przy pierwszym pokazaniu, gdy test ustawił już pokoje.
  late MemoryPreferences accountPreferences;

  RoomListCubit list() => cubit ??= RoomListCubit(
    FakeAccountRepository(rooms: rooms, settings: serverSettings),
    preferences: accountPreferences,
  );

  RoomListPeersCubit peers() => peersCubit ??= RoomListPeersCubit(
    realtime: realtime,
    registry: PresenceRegistry(realtime, rest: rest),
    myId: myId,
  );
  final media = testMedia(testSession());
  final theme = themesFor(
    AppThemeMode.light,
    platform: TargetPlatform.linux,
  ).theme;

  Future<void> pumpList(
    WidgetTester tester, {
    String? selectedRid,
    Map<String, Object?> preferences = const {},
    double width = 280,
    double textScale = 1,
    Size view = const Size(800, 600),
    ComposerDrafts? drafts,
  }) async {
    tester.view
      ..physicalSize = view
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final me = Me(
      id: myId,
      username: 'anna',
      settings: {'preferences': preferences},
    );
    if (cubit == null) {
      accountPreferences = MemoryPreferences(me);
    } else {
      await accountPreferences.updatePreferences(preferences);
    }
    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        locale: const Locale('pl'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        home: MultiBlocProvider(
          providers: [
            BlocProvider.value(value: list()),
            BlocProvider.value(value: peers()),
          ],
          child: BlocListener<RoomListCubit, RoomListState>(
            listener: (context, state) => peers().track(state.rooms),
            child: MediaQuery.withClampedTextScaling(
              minScaleFactor: textScale,
              maxScaleFactor: textScale,
              child: Scaffold(
                body: Align(
                  alignment: AlignmentDirectional.topStart,
                  child: SizedBox(
                    width: width,
                    child: RcNavScope(
                      child: RoomListPane(
                        selectedRid: selectedRid,
                        me: me,
                        media: media,
                        onOpen: opened.add,
                        onMenu: menu,
                        drafts: drafts,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    // Pierwszy stan listy mógł przyjść przed słuchaczem.
    peers().track(list().state.rooms);
    await tester.pumpAndSettle();
  }

  Finder tile(String title) => find.widgetWithText(RcRoomTile, title);
  RcRoomTile tileOf(WidgetTester tester, String title) =>
      tester.widget<RcRoomTile>(tile(title));

  testWidgets('1000 pokoi: buduje tylko widoczne wiersze', (tester) async {
    rooms.current = [for (var i = 0; i < 1000; i++) room('r$i')];
    await pumpList(tester);

    final built = find.byType(RcRoomTile, skipOffstage: false).evaluate();
    expect(built.length, lessThan(60));
    expect(tile('r0'), findsOneWidget);
    expect(tile('r999'), findsNothing);
  });

  testWidgets('1000 pokoi: przewijanie do końca bez budowania całej listy', (
    tester,
  ) async {
    rooms.current = [for (var i = 0; i < 1000; i++) room('r$i')];
    await pumpList(tester);
    for (var i = 0; i < 3; i++) {
      await tester.fling(find.byType(ListView), const Offset(0, -40000), 8000);
      await tester.pumpAndSettle();
    }
    expect(tile('r999'), findsOneWidget);
    expect(
      find.byType(RcRoomTile, skipOffstage: false).evaluate().length,
      lessThan(60),
    );

    // Menu z wiersza na końcu listy dostaje swój pokój.
    await tester.tap(
      tile('r999'),
      buttons: kSecondaryMouseButton,
      kind: PointerDeviceKind.mouse,
    );
    expect(menus, ['r999']);
  });

  testWidgets('zmiana jednego pokoju nie przebudowuje pozostałych', (
    tester,
  ) async {
    rooms.current = [for (var i = 0; i < 1000; i++) room('r$i')];
    await pumpList(tester);
    final before = {
      for (final title in ['r0', 'r1', 'r10']) title: tileOf(tester, title),
    };

    rooms.emit([
      room('r0'),
      room('r1', sub: (s) => s.copyWith(unread: 4)),
      for (var i = 2; i < 1000; i++) room('r$i'),
    ]);
    await tester.pumpAndSettle();

    expect(tileOf(tester, 'r0'), same(before['r0']));
    expect(tileOf(tester, 'r10'), same(before['r10']));
    expect(tileOf(tester, 'r1'), isNot(same(before['r1'])));
    expect(tileOf(tester, 'r1').badge, '4');
  });

  testWidgets('zmiana zaznaczenia przebudowuje tylko dwa wiersze', (
    tester,
  ) async {
    rooms.current = [room('a'), room('b'), room('c')];
    await pumpList(tester, selectedRid: 'a');
    final c = tileOf(tester, 'c');
    expect(tileOf(tester, 'a').selected, isTrue);

    await pumpList(tester, selectedRid: 'b');

    expect(tileOf(tester, 'a').selected, isFalse);
    expect(tileOf(tester, 'b').selected, isTrue);
    expect(tileOf(tester, 'c'), same(c));
  });

  testWidgets('grupy jak w oryginale; nagłówek zwija i rozwija grupę', (
    tester,
  ) async {
    rooms.current = [
      room('general'),
      dm('jan', 'p1'),
      room('ulubiony', sub: (s) => s.copyWith(favorite: true)),
    ];
    await pumpList(tester);

    final headers = tester
        .widgetList<RcRoomGroupHeader>(find.byType(RcRoomGroupHeader))
        .map((header) => header.title);
    expect(headers, ['Ulubione', 'Kanały', 'Rozmowy bezpośrednie']);

    await tester.tap(find.text('Kanały'));
    await tester.pumpAndSettle();
    expect(tile('general'), findsNothing);
    // Nagłówek, a w nim przycisk z nazwą grupy i stanem rozwinięcia.
    expect(
      tester.getSemantics(find.text('Kanały')),
      matchesSemantics(
        label: 'Kanały',
        isButton: true,
        hasExpandedState: true,
        hasTapAction: true,
        hasFocusAction: true,
        isFocusable: true,
        hasEnabledState: true,
        isEnabled: true,
      ),
    );
    expect(
      tester.getSemantics(find.text('Kanały')).parent,
      matchesSemantics(isHeader: true),
    );

    await tester.tap(find.text('Kanały'));
    await tester.pumpAndSettle();
    expect(tile('general'), findsOneWidget);
  });

  testWidgets('plakietki: liczba z wątkami, kolor według wzmianek', (
    tester,
  ) async {
    rooms.current = [
      room('zwykly', sub: (s) => s.copyWith(unread: 2)),
      room('ja', sub: (s) => s.copyWith(unread: 1, userMentions: 1)),
      room('grupa', sub: (s) => s.copyWith(unread: 3, groupMentions: 1)),
      room('watki', sub: (s) => s.copyWith(unreadThreads: ['t1', 't2'])),
      room('ukryty', sub: (s) => s.copyWith(unread: 5, hideUnreadStatus: true)),
      room('alert', sub: (s) => s.copyWith(alert: true)),
    ];
    await pumpList(tester);

    (String?, RcBadgeVariant, bool) badge(String title) {
      final t = tileOf(tester, title);
      return (t.badge, t.badgeVariant, t.unread);
    }

    expect(badge('zwykly'), ('2', RcBadgeVariant.secondary, true));
    expect(badge('ja'), ('1', RcBadgeVariant.danger, true));
    expect(badge('grupa'), ('3', RcBadgeVariant.warning, true));
    expect(badge('watki'), ('2', RcBadgeVariant.primary, true));
    expect(badge('ukryty').$1, isNull);
    expect(badge('ukryty').$3, isFalse);
    expect(badge('alert'), (null, RcBadgeVariant.secondary, true));
  });

  testWidgets('ikony rodzajów pokoi', (tester) async {
    rooms.current = [
      room('kanal'),
      room('prywatny', type: RoomType.privateGroup),
      room(
        'zespol',
        details: const Room(
          id: 'zespol',
          type: RoomType.channel,
          teamMain: true,
        ),
      ),
      room(
        'dyskusja',
        details: const Room(
          id: 'dyskusja',
          type: RoomType.channel,
          parentRoomId: 'kanal',
        ),
      ),
      room('gosc', type: RoomType.omnichannel),
      room('d', type: RoomType.direct),
    ];
    await pumpList(tester, view: const Size(800, 900));

    expect(tileOf(tester, 'kanal').icon, RcIcons.hash);
    expect(tileOf(tester, 'prywatny').icon, RcIcons.hashLock);
    expect(tileOf(tester, 'zespol').icon, RcIcons.team);
    expect(tileOf(tester, 'zespol').avatarKind, RcAvatarKind.group);
    expect(tileOf(tester, 'dyskusja').icon, RcIcons.discussion);
    expect(tileOf(tester, 'gosc').icon, RcIcons.omnichannel);
    expect(tileOf(tester, 'd').icon, RcIcons.at);
  });

  testWidgets('zaproszenie: koperta, etykieta i licznik wzmianki (RL-15)', (
    tester,
  ) async {
    rooms.current = [
      room(
        'zaproszony',
        sub: (s) => s.copyWith(
          status: SubscriptionStatus.invited,
          inviter: const UserRef(id: 'u2', username: 'ewa'),
          unread: 1,
          userMentions: 1,
        ),
      ),
      // Sam status bez zapraszającego to nie zaproszenie (np. stary zapis).
      room('bez-zapraszajacego', sub: (s) => s.copyWith(status: 'INVITED')),
    ];
    await pumpList(tester, view: const Size(800, 900));

    final tile = tileOf(tester, 'zaproszony');
    expect(tile.icon, RcIcons.mail);
    expect(tile.badge, '1');
    expect(tile.semanticLabel, startsWith('zaproszony, zaproszenie, '));
    expect(tileOf(tester, 'bez-zapraszajacego').icon, RcIcons.hash);
    // Grupa zaproszeń na samej górze listy.
    final headers = tester
        .widgetList<RcRoomGroupHeader>(find.byType(RcRoomGroupHeader))
        .map((h) => h.title)
        .toList();
    expect(headers.first, 'Zaproszenia');
    expect(
      tester.getTopLeft(find.text('Zaproszenia')).dy,
      lessThan(tester.getTopLeft(find.text('zaproszony')).dy),
    );
    expect(
      tester.getTopLeft(find.text('zaproszony')).dy,
      lessThan(tester.getTopLeft(find.text('bez-zapraszajacego')).dy),
    );
  });

  testWidgets('rozmowa: obecność rozmówcy z serwera i ze zdarzeń', (
    tester,
  ) async {
    rooms.current = [dm('jan', 'p1')];
    await pumpList(tester);

    final t = tileOf(tester, 'jan');
    expect(t.presence, RcPresence.away);
    expect(t.avatarKind, RcAvatarKind.user);
    expect(t.semanticLabel, 'jan, Zaraz wracam');

    events.add(const PresenceChanged('p1', UserPresence.online));
    await tester.pumpAndSettle();
    expect(tileOf(tester, 'jan').presence, RcPresence.online);
  });

  testWidgets('awatary: rozmówcy zawsze, pokoju tylko z własnym obrazem', (
    tester,
  ) async {
    rooms.current = [
      dm('jan', 'p1'),
      room('bez'),
      room(
        'z',
        details: const Room(id: 'z', type: RoomType.channel, avatarETag: 'e1'),
      ),
    ];
    await pumpList(tester);

    Uri? url(String title) => switch (tileOf(tester, title).avatarImage) {
      final ServerImage image => image.url,
      _ => null,
    };
    expect(url('jan')!.path, '/avatar/jan');
    expect(url('bez'), isNull);
    expect(url('z')!.path, '/avatar/room/z');
    expect(url('z')!.queryParameters['etag'], 'e1');
    // Dane logowania nie trafiają do adresu (poza web idą w cookie).
    expect(url('jan')!.query, isNot(contains('rc_token')));
    expect(tileOf(tester, 'bez').avatarName, 'bez');
  });

  testWidgets('awatar bez zdjęcia z tej nazwy, z której rysuje go serwer', (
    tester,
  ) async {
    rooms.current = [
      const RoomEntry(
        subscription: Subscription(
          id: 's-d',
          rid: 'p2$myId',
          type: RoomType.direct,
          name: 'jan.nowak',
          friendlyName: 'Jan Nowak',
        ),
        room: Room(id: 'p2$myId', type: RoomType.direct, uids: [myId, 'p2']),
      ),
      room(
        'k',
        sub: (s) => s.copyWith(name: 'kanal', friendlyName: 'Kanał'),
      ),
      room(
        'dysk',
        sub: (s) => s.copyWith(name: 'xyz123', friendlyName: 'Dyskusja'),
        details: const Room(
          id: 'dysk',
          type: RoomType.privateGroup,
          parentRoomId: 'k',
        ),
      ),
      room(
        'sierota',
        sub: (s) => s.copyWith(name: 'abc987', friendlyName: 'Bez rodzica'),
        details: const Room(
          id: 'sierota',
          type: RoomType.privateGroup,
          parentRoomId: 'nieznany',
        ),
      ),
    ];
    await pumpList(tester);

    // Rozmowa: login rozmówcy, pokój: nazwa systemowa. Dyskusja bez własnego obrazu
    // dostaje od serwera awatar pokoju nadrzędnego (`getRoomAndAvatarFile`).
    expect(tileOf(tester, 'jan.nowak').avatarName, 'jan.nowak');
    expect(tileOf(tester, 'Kanał').avatarName, 'kanal');
    expect(tileOf(tester, 'Dyskusja').avatarName, 'kanal');
    expect(tileOf(tester, 'Dyskusja').avatarImage, isNull);
    // Pokoju nadrzędnego nie ma na liście: zostaje nazwa dyskusji.
    expect(tileOf(tester, 'Bez rodzica').avatarName, 'Bez rodzica');
  });

  testWidgets(
    'dyskusja bez własnego obrazu pokazuje obraz pokoju nadrzędnego',
    (tester) async {
      rooms.current = [
        room(
          'k',
          sub: (s) => s.copyWith(name: 'kanal'),
          details: const Room(
            id: 'k',
            type: RoomType.channel,
            avatarETag: 'e9',
          ),
        ),
        room(
          'dysk',
          sub: (s) => s.copyWith(name: 'xyz123', friendlyName: 'Dyskusja'),
          details: const Room(
            id: 'dysk',
            type: RoomType.privateGroup,
            parentRoomId: 'k',
          ),
        ),
      ];
      await pumpList(tester);

      final image = tileOf(tester, 'Dyskusja').avatarImage! as ServerImage;
      expect(image.url.path, '/avatar/room/k');
      expect(image.url.queryParameters['etag'], 'e9');
    },
  );

  testWidgets('preferencje: rozszerzony widok z podglądem, bez awatarów', (
    tester,
  ) async {
    final at = DateTime.now();
    rooms.current = [
      room(
        'general',
        details: Room(
          id: 'general',
          type: RoomType.channel,
          lastMessageAt: at,
          lastMessage: Message(
            id: 'm1',
            rid: 'general',
            text: 'Cześć',
            author: const UserRef(id: 'p1', username: 'jan'),
            ts: at,
          ),
        ),
      ),
    ];
    await pumpList(
      tester,
      preferences: {
        'sidebarViewMode': 'extended',
        'sidebarDisplayAvatar': false,
      },
    );

    final t = tileOf(tester, 'general');
    expect(t.density, RcRoomTileDensity.extended);
    expect(t.preview, 'jan: Cześć');
    expect(t.time, isNotEmpty);
    expect(t.avatarName, isNull);

    await pumpList(tester, preferences: {'sidebarViewMode': 'condensed'});
    expect(tileOf(tester, 'general').density, RcRoomTileDensity.condensed);
    expect(tileOf(tester, 'general').preview, isNull);
  });

  testWidgets('opis dla czytnika: tytuł, wzmianka i liczba wiadomości', (
    tester,
  ) async {
    rooms.current = [
      room('general', sub: (s) => s.copyWith(unread: 3, userMentions: 1)),
      room('alert', sub: (s) => s.copyWith(alert: true)),
    ];
    await pumpList(tester, selectedRid: 'general');

    expect(
      tester.getSemantics(
        find.bySemanticsLabel(
          'general, Wzmianka o Tobie, 3 nieprzeczytane wiadomości',
        ),
      ),
      matchesSemantics(
        label: 'general, Wzmianka o Tobie, 3 nieprzeczytane wiadomości',
        isButton: true,
        isSelected: true,
        hasSelectedState: true,
        hasTapAction: true,
        // Przytrzymanie z czytnikiem ekranu otwiera menu pokoju.
        hasLongPressAction: true,
        hasFocusAction: true,
        isFocusable: true,
        hasEnabledState: true,
        isEnabled: true,
      ),
    );
    expect(tileOf(tester, 'alert').semanticLabel, 'alert, Nowe wiadomości');
  });

  testWidgets('szyfrowany pokój: klucz za tytułem i w opisie dla czytnika', (
    tester,
  ) async {
    RoomEntry secret(String rid, {required bool encrypted}) => room(
      rid,
      type: RoomType.privateGroup,
      details: Room(id: rid, type: RoomType.privateGroup, encrypted: encrypted),
    );
    rooms.current = [
      secret('tajny', encrypted: true),
      secret('jawny', encrypted: false),
    ];
    serverSettings = const ServerSettings({'E2E_Enable': true});
    await pumpList(tester);

    expect(tileOf(tester, 'tajny').titleIcon, RcIcons.key);
    expect(tileOf(tester, 'tajny').semanticLabel, 'tajny, Zaszyfrowany');
    expect(tileOf(tester, 'jawny').titleIcon, isNull);
    expect(tileOf(tester, 'jawny').semanticLabel, 'jawny');
  });

  testWidgets('szkic: ołówek zamiast klucza, podgląd i opis dla czytnika', (
    tester,
  ) async {
    rooms.current = [
      room(
        'tajny',
        type: RoomType.privateGroup,
        details: const Room(
          id: 'tajny',
          type: RoomType.privateGroup,
          encrypted: true,
        ),
      ),
      room('watki', sub: (s) => s.copyWith(threadDrafts: {'t1': 'z telefonu'})),
      room('pusty'),
    ];
    serverSettings = const ServerSettings({'E2E_Enable': true});
    final drafts = ComposerDrafts(rooms: Stream.value(rooms.current));
    addTearDown(drafts.close);
    await pumpList(
      tester,
      drafts: drafts,
      preferences: {'sidebarViewMode': 'extended'},
    );
    expect(tileOf(tester, 'pusty').titleIcon, isNull);
    expect(tileOf(tester, 'watki').titleIcon, RcIcons.pencil);
    expect(tileOf(tester, 'watki').preview, 'Szkic: z telefonu');
    expect(tileOf(tester, 'watki').semanticLabel, 'watki, Szkic w wątku');

    drafts.write('tajny', 'dwie\nlinie');
    await tester.pump();
    expect(tileOf(tester, 'tajny').titleIcon, RcIcons.pencil);
    expect(tileOf(tester, 'tajny').preview, 'Szkic: dwie linie');
    expect(tileOf(tester, 'tajny').semanticLabel, 'tajny, Zaszyfrowany, Szkic');
    drafts.write('tajny', '');
    await tester.pump();
    expect(tileOf(tester, 'tajny').titleIcon, RcIcons.key);
  });

  testWidgets('serwer bez E2EE: pokój z flagą nie ma klucza', (tester) async {
    rooms.current = [
      room(
        'tajny',
        type: RoomType.privateGroup,
        details: const Room(
          id: 'tajny',
          type: RoomType.privateGroup,
          encrypted: true,
        ),
      ),
    ];
    await pumpList(tester);

    expect(tileOf(tester, 'tajny').titleIcon, isNull);
  });

  testWidgets('klawiatura: strzałki między wierszami, Enter otwiera', (
    tester,
  ) async {
    rooms.current = [room('a'), room('b')];
    await pumpList(tester);

    // Tab: nagłówek grupy, potem pierwszy wiersz.
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();

    expect(opened, ['b']);

    await tester.tap(tile('a'));
    expect(opened, ['b', 'a']);
  });

  testWidgets('wczytywanie, błąd z ponowieniem, pusto, brak wyników', (
    tester,
  ) async {
    rooms.current = [];
    await pumpList(tester);
    expect(
      find.text('Nie należysz jeszcze do żadnego pokoju.'),
      findsOneWidget,
    );

    rooms.emit([room('general')]);
    list().search('xyz');
    await tester.pumpAndSettle();
    expect(find.text('Brak pokoi pasujących do „xyz”.'), findsOneWidget);

    rooms.fail(Exception('baza'));
    await tester.pumpAndSettle();
    expect(find.text('Nie udało się wczytać pokoi.'), findsOneWidget);
    await tester.tap(find.widgetWithText(RcButton, 'Spróbuj ponownie'));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  for (final scale in [1.5, 2.0]) {
    testWidgets('tekst ×$scale na 320 px bez przepełnienia', (tester) async {
      rooms.current = [
        room(
          'bardzo-dluga-nazwa-kanalu-ktora-sie-nie-miesci',
          sub: (s) => s.copyWith(unread: 120, userMentions: 1),
        ),
        dm('jan', 'p1'),
      ];
      for (final mode in ['condensed', 'medium', 'extended']) {
        await pumpList(
          tester,
          width: 320,
          textScale: scale,
          view: const Size(320, 640),
          preferences: {'sidebarViewMode': mode},
        );
        expect(tester.takeException(), isNull, reason: mode);
      }
    });
  }
}
