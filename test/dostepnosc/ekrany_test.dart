// A11Y-01 i A11Y-05: przejście po ekranach i oknach aplikacji na atrapach.
//
// Na każdym ekranie, przy myszy (szerokie okno) i na dotyku (telefon):
// * każdy element do kliknięcia ma nazwę;
// * żadna nazwa nie powtarza tego samego wiersza (podwójne czytanie);
// * obszar trafienia ma co najmniej 24×24 przy myszy, a mniejszy cel ma wokół
//   siebie tyle miejsca, że koło o średnicy 24 nie zachodzi na inne cele
//   (WCAG 2.2, kryterium 2.5.8 z wyjątkiem odstępu); na dotyku 48×48.
//
// Pola tekstowe i przyciski w polach mają na dotyku wysokość pola jak w oryginale
// (40, w pasku nawigacji 28): sprawdzane są progiem 24, odstępstwo opisuje raport
// docs/raporty/f24-dostepnosc-i-rtl.md.
import 'dart:math' as math;

import 'package:flutchat/src/account_access/invite_flow.dart';
import 'package:flutchat/src/account_access/invite_link.dart';
import 'package:flutchat/src/app/routes.dart';
import 'package:flutchat/src/app_lock/app_lock_controller.dart';
import 'package:flutchat/src/app_lock/app_lock_store.dart';
import 'package:flutchat/src/app_lock/pin_hash.dart';
import 'package:flutchat/src/room/content/image_attachment.dart';
import 'package:flutchat/src/room/panels/room_panels.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import '../helpers/fakes.dart';
import '../helpers/profile_fakes.dart';
import '../helpers/room_admin_fakes.dart';
import '../helpers/team_fakes.dart';
import '../helpers/thread_fakes.dart';
import '../kierunek/rtl_app_harness.dart';
import '../room/fakes.dart' show message;

/// Ekrany z kontem: adres, opcjonalne działanie po otwarciu (okna, menu) i dane atrap.
typedef _Screen = ({
  String location,
  Future<void> Function(WidgetTester tester)? open,
  void Function(FakeAccounts accounts)? configure,
  void Function(MockServerApi api)? stubServer,
  Finder? shows,
  List<Session>? sessions,
  AppLockStore? lock,
});

_Screen _at(String location, [Future<void> Function(WidgetTester)? open]) =>
    _screen(location, open: open);

_Screen _screen(
  String location, {
  Future<void> Function(WidgetTester)? open,
  void Function(FakeAccounts accounts)? configure,
  void Function(MockServerApi api)? stubServer,
  Finder? shows,
  List<Session>? sessions,
  AppLockStore? lock,
}) => (
  location: location,
  open: open,
  configure: configure,
  stubServer: stubServer,
  shows: shows,
  sessions: sessions,
  lock: lock,
);

/// Zapis blokady bez prawdziwego skrótu (ekran blokady nie sprawdza tu kodu).
AppLockStore _lockedStore() => MemoryAppLockStore(
  AppLockRecord(
    pin: PinHash(salt: Uint8List(16), hash: Uint8List(32), iterations: 1),
  ),
);

/// Zwykły użytkownik serwera (rola `user`) z domyślnymi uprawnieniami i dyskusjami:
/// menu „Utwórz nowe” ma kanał i dyskusję.
final _creator = [
  Session(
    baseUrl: testServerUrl,
    userId: 'uAbC123',
    authToken: 'tajny-token',
    me: const Me(
      id: 'uAbC123',
      username: 'anna',
      name: 'Anna Nowak',
      roles: ['user'],
    ),
  ),
];

void _canCreate(FakeAccounts accounts) {
  final stub = accounts.stubApi;
  accounts.stubApi = (api) {
    stub?.call(api);
    when(api.permissions).thenAnswer(
      (_) async => {
        ...defaultPermissions.roles,
        'start-discussion': {'admin', 'user'},
      },
    );
  };
}

/// Wątek z początkiem i odpowiedzią.
void _thread(FakeAccounts accounts) =>
    accounts.threads = FakeThreadRepository()
      ..snapshot = ThreadSnapshot(
        parent: message(
          'p1',
          text: 'Początek wątku',
        ).copyWith(threadCount: 1, threadParticipants: ['uBob456']),
        replies: [message('t1', threadId: 'p1', text: 'Odpowiedź w wątku')],
        hasOlder: false,
        loaded: true,
      );

/// Zaproszenie na serwer konta, sprawdzone; ekran jak po otwarciu linku.
Future<void> _openInvite(WidgetTester tester) async {
  final context = tester.element(find.byType(Navigator).first);
  context.read<InviteFlow>().start(
    InviteLink(
      server: testServerUrl,
      token: 'tok123',
      knownServer: testServerUrl,
    ),
    serverConfirmed: true,
  );
  GoRouter.of(context).go(Routes.invite);
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.tap(finder.first);
  await tester.pumpAndSettle();
}

Future<void> _openAccountMenu(WidgetTester tester) =>
    _tap(tester, find.byType(RcAccountButton));

Future<void> _openCreateMenu(WidgetTester tester) =>
    _tap(tester, find.bySemanticsLabel('Utwórz nowe'));

final _screens = <String, _Screen>{
  'lista pokoi': _at(Routes.rooms),
  'rozmowa': _at(Routes.room('r1')),
  'rozmowa bezpośrednia': _at(Routes.room('d1')),
  'informacje o pokoju': _at(Routes.roomPanel('r1', 'informacje')),
  'członkowie': _at(Routes.roomPanel('r1', 'czlonkowie')),
  'wątki': _at(Routes.roomPanel('r1', 'watki')),
  'dyskusje': _at(Routes.roomPanel('r1', 'dyskusje')),
  'pliki': _at(Routes.roomPanel('r1', 'pliki')),
  'szukanie w pokoju': _at(Routes.roomPanel('r1', 'szukaj')),
  'przypięte': _at(Routes.roomPanel('r1', 'przypiete')),
  'z gwiazdką': _at(Routes.roomPanel('r1', 'gwiazdki')),
  'wzmianki': _at(Routes.roomPanel('r1', 'wzmianki')),
  'powiadomienia pokoju': _at(Routes.roomPanel('r1', 'powiadomienia-pokoju')),
  'profil': _at(Routes.profile),
  'preferencje': _at(Routes.preferences),
  'bezpieczeństwo': _at(Routes.security),
  'historia urządzeń': _at(Routes.deviceHistory),
  'katalog': _at(Routes.directory),
  'szukanie wiadomości': _at(Routes.messageSearch),
  'menu konta': _at(Routes.rooms, _openAccountMenu),
  'okno wylogowania': _at(Routes.rooms, (tester) async {
    await _openAccountMenu(tester);
    await _tap(tester, find.text('Wyloguj'));
  }),
  'menu „Utwórz nowe”': _at(Routes.rooms, _openCreateMenu),
  'okno nowej rozmowy': _at(Routes.rooms, (tester) async {
    await _openCreateMenu(tester);
    await _tap(tester, find.text('Wiadomość bezpośrednia'));
  }),
  'wątek': _screen(
    Routes.roomPanel('r1', RoomPanelIds.thread, 'p1'),
    configure: _thread,
    shows: find.text('Odpowiedź w wątku'),
  ),
  'tworzenie kanału': _screen(
    Routes.rooms,
    open: (tester) async {
      await _openCreateMenu(tester);
      await _tap(tester, find.text('Kanał'));
    },
    sessions: _creator,
    configure: _canCreate,
    shows: find.text('Utwórz kanał'),
  ),
  'tworzenie dyskusji': _screen(
    Routes.rooms,
    open: (tester) async {
      await _openCreateMenu(tester);
      await _tap(tester, find.text('Dyskusja'));
    },
    sessions: _creator,
    configure: _canCreate,
    shows: find.text('Utwórz dyskusję'),
  ),
  'galeria': _screen(
    Routes.roomPanel('r1', RoomPanelIds.files),
    configure: (accounts) => accounts.roomOperations = FakeRoomOperations()
      ..fileLists['r1'] = [
        RoomFile(
          id: 'f1',
          name: 'zdjecie.png',
          size: 10,
          type: 'image/png',
          url: '/file-upload/f1/zdjecie.png',
          uploadedAt: DateTime.utc(2026, 12, 22, 10),
        ),
      ],
    open: (tester) => _tap(tester, find.text('zdjecie.png')),
    shows: find.byType(ImageViewer),
  ),
  'zaproszenie': _screen(
    Routes.rooms,
    stubServer: (api) =>
        when(() => api.validateInviteToken(any(), any()))
            .thenAnswer((_) async => true),
    open: _openInvite,
    shows: find.textContaining('Zaproszenie do pokoju na serwerze'),
  ),
  'moje zespoły': _screen(
    Routes.directory,
    configure: (accounts) => accounts.teams = FakeTeamsApi()
      ..mine = const [
        TeamSummary(
          id: 't1',
          name: 'projekt',
          roomId: 'tr1',
          channels: 2,
          members: 3,
        ),
      ],
    open: (tester) => _tap(tester, find.text('Moje zespoły')),
    shows: find.text('projekt'),
  ),
  'o programie': _at(Routes.about),
  'blokada aplikacji': _screen(
    Routes.rooms,
    lock: _lockedStore(),
    shows: find.text('Aplikacja zablokowana'),
  ),
  'zapomniany kod PIN': _screen(
    Routes.rooms,
    lock: _lockedStore(),
    open: (tester) => _tap(tester, find.text('Nie pamiętam kodu PIN')),
    shows: find.text('Nie pamiętasz kodu PIN?'),
  ),
  'kod wymagany przez serwer': _screen(
    Routes.rooms,
    lock: MemoryAppLockStore(),
    configure: (accounts) =>
        accounts.settings = const ServerSettings({'Force_Screen_Lock': true}),
    shows: find.text('Serwer wymaga blokady aplikacji'),
  ),
  'edytor motywu': _screen(
    Routes.preferences,
    open: (tester) => _tap(tester, find.text('Nowy motyw')),
    shows: find.text('Edytor motywu'),
  ),
};

/// Puste odpowiedzi serwera dla list w panelach, katalogu i profilu.
void _stubLists(MockRestApi api) {
  const page = (messages: <Message>[], total: 0);
  when(
    () => api.threads(
      any(),
      filter: any(named: 'filter'),
      text: any(named: 'text'),
      count: any(named: 'count'),
      offset: any(named: 'offset'),
    ),
  ).thenAnswer((_) async => page);
  for (final list in [
    api.pinnedMessages,
    api.starredMessages,
    api.mentionedMessages,
  ]) {
    when(
      () => list(
        any(),
        count: any(named: 'count'),
        offset: any(named: 'offset'),
      ),
    ).thenAnswer((_) async => page);
  }
  when(
    () => api.threadMessages(
      any(),
      count: any(named: 'count'),
      offset: any(named: 'offset'),
      newestFirst: any(named: 'newestFirst'),
    ),
  ).thenAnswer((_) async => page);
  when(
    () => api.searchMessages(
      any(),
      any(),
      count: any(named: 'count'),
      offset: any(named: 'offset'),
    ),
  ).thenAnswer((_) async => (messages: <Message>[], total: null));
  when(
    () => api.discussions(
      any(),
      count: any(named: 'count'),
      offset: any(named: 'offset'),
    ),
  ).thenAnswer((_) async => (discussions: <Room>[], total: 0));
  when(
    () => api.roomFiles(
      any(),
      any(),
      typeGroup: any(named: 'typeGroup'),
      name: any(named: 'name'),
      offset: any(named: 'offset'),
      count: any(named: 'count'),
    ),
  ).thenAnswer((_) async => (files: <RoomFile>[], total: 0));
  when(
    () => api.directory(
      any(),
      text: any(named: 'text'),
      sort: any(named: 'sort'),
      offset: any(named: 'offset'),
      count: any(named: 'count'),
    ),
  ).thenAnswer((_) async => (entries: <DirectoryEntry>[], total: 0));
  when(api.profile).thenAnswer((_) async => testProfile);
}

/// Węzeł do kliknięcia z prostokątem na ekranie.
typedef _Target = ({SemanticsNode node, Rect rect});

bool _tappable(SemanticsData data) =>
    data.hasAction(SemanticsAction.tap) ||
    data.hasAction(SemanticsAction.longPress);

Rect _globalRect(SemanticsNode node) {
  var rect = node.rect;
  for (SemanticsNode? n = node; n != null; n = n.parent) {
    if (n.transform case final transform?) {
      rect = MatrixUtils.transformRect(transform, rect);
    }
  }
  return rect;
}

/// Czy prostokąt dotyka krawędzi [outer] (przewinięty częściowo poza widok).
bool _atEdge(Rect rect, Rect outer) =>
    rect.left - outer.left < 0.001 ||
    outer.right - rect.right < 0.001 ||
    rect.top - outer.top < 0.001 ||
    outer.bottom - rect.bottom < 0.001;

/// Czy obszar na żywo (bez `container`) rozlał się na węzeł z polem tekstowym, nagłówkiem
/// albo przyciskiem: czytnik ogłaszałby wtedy przy każdej zmianie cały ekran.
bool _tooWide(SemanticsNode live) {
  var found = false;
  void visit(SemanticsNode node) {
    final data = node.getSemanticsData();
    if (data.flagsCollection.isTextField ||
        data.flagsCollection.isHeader ||
        (node != live && data.flagsCollection.isButton)) {
      found = true;
    }
    if (!found) {
      node.visitChildren((child) {
        visit(child);
        return !found;
      });
    }
  }

  visit(live);
  return found;
}

/// Problemy dostępności na bieżącym ekranie.
List<String> _audit(WidgetTester tester, {required bool touch}) {
  final problems = <String>[];
  final targets = <_Target>[];
  final view = tester.view;
  final viewRect = Offset.zero & (view.physicalSize / view.devicePixelRatio);
  // Pola tekstowe z przyciskami w środku (np. „Pokaż hasło”): na dotyku jak pole.
  final fields = [
    for (final e in find.byType(RcTextField).evaluate())
      tester.getRect(find.byWidget(e.widget)).inflate(1),
  ];

  void visit(SemanticsNode node) {
    node.visitChildren((child) {
      visit(child);
      return true;
    });
    if (node.isMergedIntoParent || node.isInvisible) return;
    final data = node.getSemanticsData();
    if (data.flagsCollection.isHidden) return;
    if (data.flagsCollection.isLiveRegion && _tooWide(node)) {
      problems.add(
        'obszar na żywo obejmuje pole, nagłówek albo przycisk: $node',
      );
    }
    final lines = data.label.split('\n').where((l) => l.trim().isNotEmpty);
    if (lines.length != lines.toSet().length) {
      problems.add('podwójne czytanie: "${data.label}"');
    }
    if (!_tappable(data)) return;
    if (data.label.isEmpty &&
        data.tooltip.isEmpty &&
        !data.flagsCollection.isTextField) {
      problems.add('bez nazwy: $node');
    }
    if (data.flagsCollection.isLink) return;
    final rect = _globalRect(node);
    // Cel przycięty przez przewijany obszar albo okno: jak w MinimumTapTargetGuideline.
    for (SemanticsNode? n = node.parent; n != null; n = n.parent) {
      if (n.flagsCollection.hasImplicitScrolling &&
          _atEdge(rect, _globalRect(n))) {
        return;
      }
    }
    if (_atEdge(rect, viewRect)) return;
    targets.add((node: node, rect: rect));
  }

  for (final renderView in tester.binding.renderViews) {
    visit(renderView.owner!.semanticsOwner!.rootSemanticsNode!);
  }

  const wcag = 24.0;
  bool small(Rect r, double min) =>
      r.width < min - precisionErrorTolerance ||
      r.height < min - precisionErrorTolerance;

  for (final target in targets) {
    final data = target.node.getSemanticsData();
    final rect = target.rect;
    final lenient =
        data.flagsCollection.isTextField ||
        fields.any(
          (f) => f.contains(rect.topLeft) && f.contains(rect.bottomRight),
        );
    final min = touch && !lenient ? 48.0 : wcag;
    if (!small(rect, min)) continue;
    final name = data.label.isEmpty ? data.tooltip : data.label;
    if (touch && !lenient) {
      problems.add('cel ${rect.size} < 48×48: "$name"');
      continue;
    }
    // Wyjątek odstępu z 2.5.8: koło o średnicy 24 wokół środka małego celu nie
    // zachodzi na inne cele ani na koła innych małych celów.
    final center = rect.center;
    final crowded = targets.where((other) {
      if (identical(other, target)) return false;
      final o = other.rect;
      if (o.contains(center) || rect.contains(o.center)) return false;
      final dx = math.max(0, math.max(o.left - center.dx, center.dx - o.right));
      final dy = math.max(0, math.max(o.top - center.dy, center.dy - o.bottom));
      if (math.sqrt(dx * dx + dy * dy) < wcag / 2) return true;
      return small(o, wcag) && (o.center - center).distance < wcag;
    });
    if (crowded.isNotEmpty) {
      problems.add(
        'cel ${rect.size} < 24×24 bez odstępu: "$name" '
        '(obok "${crowded.first.node.getSemanticsData().label}")',
      );
    }
  }
  return problems;
}

void main() {
  setUpAll(() {
    registerFallbackValue(Uri());
    registerFallbackValue(ThreadFilter.all);
    registerFallbackValue(DirectoryType.values.first);
    registerFallbackValue(DirectorySort.byName);
    registerFallbackValue(RoomType.channel);
  });

  for (final (profile, platform, size) in [
    ('mysz', TargetPlatform.linux, rtlWide),
    ('dotyk', TargetPlatform.android, rtlNarrow),
  ]) {
    final touch = platform == TargetPlatform.android;

    Future<void> check(
      WidgetTester tester,
      Future<void> Function() body,
    ) async {
      debugDefaultTargetPlatformOverride = platform;
      final semantics = tester.ensureSemantics();
      try {
        await body();
        final problems = _audit(tester, touch: touch);
        expect(problems, isEmpty, reason: problems.join('\n'));
      } finally {
        semantics.dispose();
        debugDefaultTargetPlatformOverride = null;
      }
    }

    for (final MapEntry(key: name, value: screen) in _screens.entries) {
      testWidgets('$name ($profile): nazwy, podwójne czytanie, cele', (
        tester,
      ) async {
        await check(tester, () async {
          final store = screen.lock;
          final lock = store == null ? null : AppLockController(store: store);
          await lock?.load();
          await pumpRtlApp(
            tester,
            size: size,
            direction: TextDirection.ltr,
            initialLocation: screen.location,
            stubApi: _stubLists,
            stubServer: screen.stubServer,
            configure: screen.configure,
            sessions: screen.sessions,
            appLock: lock,
          );
          await screen.open?.call(tester);
          if (screen.shows case final shows?) {
            expect(shows, findsAtLeastNWidgets(1));
          }
        });
      });
    }

    for (final (name, next) in [
      ('wybór serwera', null),
      ('logowanie', 'logowanie'),
      ('rejestracja', 'Załóż konto'),
      ('reset hasła', 'Nie pamiętasz hasła?'),
    ]) {
      testWidgets('$name ($profile): nazwy, podwójne czytanie, cele', (
        tester,
      ) async {
        await check(tester, () async {
          await pumpRtlApp(
            tester,
            size: size,
            direction: TextDirection.ltr,
            initialLocation: Routes.server,
            sessions: const [],
            stubServer: (api) {
              when(() => api.discover(any()))
                  .thenAnswer((_) async => testServer);
              when(() => api.publicSettings(any())).thenAnswer(
                (_) async => const ServerSettings({
                  'Accounts_RegistrationForm': 'Public',
                  'Accounts_PasswordReset': true,
                }),
              );
            },
          );
          if (next == null) return;
          await tester.enterText(
            find.byType(TextField).first,
            'chat.example.com',
          );
          await tester.testTextInput.receiveAction(TextInputAction.go);
          await tester.pumpAndSettle();
          if (next != 'logowanie') await _tap(tester, find.text(next));
        });
      });
    }
  }
}
