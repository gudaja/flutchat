import 'package:flutchat/src/e2ee/e2ee_cubit.dart';
import 'package:flutchat/src/e2ee/screens/e2ee_room.dart';
import 'package:flutchat/src/permissions/permissions.dart';
import 'package:flutchat/src/permissions/room_rules.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_e2ee/rc_e2ee.dart';
import 'package:rc_ui/rc_ui.dart';

import '../helpers/fakes.dart';
import '../helpers/focus_helpers.dart';
import '../room/fakes.dart';
import '../room/room_page_harness.dart';
import 'e2ee_fakes.dart';

const _e2eOn = ServerSettings({'E2E_Enable': true});

RoomPageDeps _deps({
  RoomType type = RoomType.privateGroup,
  bool encrypted = true,
  ServerSettings settings = _e2eOn,
  E2eeStatus status = const E2eeStatus(state: E2eState.ready),
  List<String> roles = const ['owner'],
  Map<String, Set<String>> permissions = const {
    'edit-room': {'owner'},
    'toggle-room-e2e-encryption': {'owner'},
  },
}) =>
    RoomPageDeps(
        rooms: [roomEntry(type: type, encrypted: encrypted, roles: roles)],
        messages: [message('m1', text: 'Odszyfrowana treść')],
        settings: settings,
      )
      ..e2ee = FakeE2eeCubit(status)
      ..permissions = permissions;

FakeE2eeCubit _cubit(RoomPageDeps deps) => deps.e2ee! as FakeE2eeCubit;

Future<void> _pump(WidgetTester tester, RoomPageDeps deps) async {
  setView(tester, const Size(1000, 700));
  await deps.start();
  await tester.pumpWidget(roomApp(deps));
  await tester.pumpAndSettle();
}

void setView(WidgetTester tester, Size size, {double textScale = 1}) {
  tester.view
    ..devicePixelRatio = 1
    ..physicalSize = size;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

Finder _headerKey() => find.descendant(
  of: find.byType(RcRoomHeader),
  matching: find.byIcon(RcIcons.key),
);

Future<void> _openMore(WidgetTester tester) async {
  await tester.tap(find.bySemanticsLabel('Opcje'));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() => registerFallbackValue(Uri()));

  group('znak w nagłówku', () {
    testWidgets('pokój szyfrowany na serwerze z E2EE: klucz z podpowiedzią', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await _pump(tester, _deps());
      expect(_headerKey(), findsOneWidget);
      expect(find.byTooltip('Zaszyfrowany'), findsOneWidget);
      expect(
        tester.getSemantics(find.byTooltip('Zaszyfrowany')).tooltip,
        'Zaszyfrowany',
      );
      handle.dispose();
    });

    testWidgets('kanał zespołu: nazwa zespołu i klucz na 320 px, tekst 200%', (
      tester,
    ) async {
      final base = roomEntry(type: RoomType.privateGroup, encrypted: true);
      final deps = RoomPageDeps(
        rooms: [
          RoomEntry(
            subscription: base.subscription,
            room: base.room!.copyWith(teamId: 't1', teamMain: false),
          ),
          roomEntry(rid: 'tr', type: RoomType.privateGroup),
        ],
        settings: _e2eOn,
      )..e2ee = FakeE2eeCubit(const E2eeStatus(state: E2eState.ready));
      deps.teams.teams['t1'] = const Team(
        id: 't1',
        name: 'zespol-z-bardzo-dluga-nazwa-ktora-sie-nie-miesci',
        roomId: 'tr',
        private: true,
      );
      await deps.start();
      for (final scale in [1.0, 2.0]) {
        setView(tester, const Size(320, 640), textScale: scale);
        await tester.pumpWidget(roomApp(deps));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'tekst $scale');
        expect(_headerKey(), findsOneWidget);
        expect(
          find.textContaining('zespol-z-bardzo', findRichText: true),
          findsOneWidget,
        );
      }
    });

    testWidgets('bez E2E_Enable i w pokoju zwykłym bez klucza', (tester) async {
      await _pump(tester, _deps(settings: const ServerSettings({})));
      expect(_headerKey(), findsNothing);
      await _pump(tester, _deps(encrypted: false));
      expect(_headerKey(), findsNothing);
    });
  });

  group('pokój bez dostępu', () {
    testWidgets('bez hasła: ekran „podaj hasło”, po haśle rozmowa', (
      tester,
    ) async {
      final deps = _deps(
        status: const E2eeStatus(state: E2eState.enterPassword),
      );
      await _pump(tester, deps);
      expect(find.text('r1 jest szyfrowany'), findsOneWidget);
      expect(
        find.text('Podaj hasło szyfrowania end-to-end, żeby uzyskać dostęp'),
        findsOneWidget,
      );
      expect(find.byType(RcComposer), findsNothing);
      expect(find.text('Odszyfrowana treść'), findsNothing);

      await tester.tap(
        find.widgetWithText(RcButton, 'Podaj hasło szyfrowania'),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(
          of: find.byType(RcModal),
          matching: find.byType(TextField),
        ),
        testE2eePassword,
      );
      await tester.tap(find.text('Odblokuj'));
      await tester.pumpAndSettle();
      expect(find.byType(E2eeRoomBlockedView), findsNothing);
      expect(find.byType(RcComposer), findsOneWidget);
      expect(find.text('Odszyfrowana treść'), findsOneWidget);
    });

    testWidgets('niezapisane hasło: ekran „zapisz hasło” jak w oryginale', (
      tester,
    ) async {
      final deps = _deps(
        status: const E2eeStatus(
          state: E2eState.savePassword,
          passwordToSave: testE2eePassword,
        ),
      );
      await _pump(tester, deps);
      expect(
        find.text('Zapisz hasło szyfrowania end-to-end, żeby uzyskać dostęp'),
        findsOneWidget,
      );
      await tester.tap(
        find.widgetWithText(RcButton, 'Zapisz hasło szyfrowania'),
      );
      await tester.pumpAndSettle();
      expect(find.text(testE2eePassword), findsOneWidget);
      await tester.tap(find.text('Hasło zapisane'));
      await tester.pumpAndSettle();
      expect(find.byType(RcComposer), findsOneWidget);
    });

    testWidgets('czeka na klucz pokoju: „sprawdź później” i ponowna prośba', (
      tester,
    ) async {
      final deps = _deps();
      _cubit(deps).setRoom('r1', E2eRoomState.waitingKeys);
      await _pump(tester, deps);
      expect(find.text('Sprawdź później'), findsOneWidget);
      expect(
        find.textContaining('Musi być wtedy online inny członek'),
        findsOneWidget,
      );
      await tester.tap(find.text('Poproś ponownie o klucz'));
      await tester.pumpAndSettle();
      expect(_cubit(deps).calls, ['requestRoomKey:r1']);
      expect(find.text('Poproszono członków pokoju o klucz'), findsOneWidget);

      // Klucz przyszedł: rozmowa bez przeładowania.
      _cubit(deps).setRoom('r1', E2eRoomState.ready);
      await tester.pumpAndSettle();
      expect(find.text('Odszyfrowana treść'), findsOneWidget);
    });

    testWidgets('serwer przyjmuje jawne wiadomości: bez blokady', (
      tester,
    ) async {
      await _pump(
        tester,
        _deps(
          settings: const ServerSettings({
            'E2E_Enable': true,
            'E2E_Allow_Unencrypted_Messages': true,
          }),
          status: const E2eeStatus(state: E2eState.enterPassword),
        ),
      );
      expect(find.byType(E2eeRoomBlockedView), findsNothing);
      expect(find.byType(RcComposer), findsOneWidget);
    });

    testWidgets('pokój zwykły i konto bez E2EE: bez blokady', (tester) async {
      await _pump(
        tester,
        _deps(
          encrypted: false,
          status: const E2eeStatus(state: E2eState.enterPassword),
        ),
      );
      expect(find.byType(E2eeRoomBlockedView), findsNothing);
      final deps = _deps()..e2ee = null;
      await _pump(tester, deps);
      expect(find.byType(E2eeRoomBlockedView), findsNothing);
    });

    testWidgets('szyfrowanie wyłączone i znów włączone przy otwartym pokoju', (
      tester,
    ) async {
      // Strumień stanu klucza da się słuchać tylko raz: po powrocie szyfrowania
      // bramka i podpowiedź muszą wziąć nowy.
      const allowPlain = ServerSettings({
        'E2E_Enable': true,
        'E2E_Allow_Unencrypted_Messages': true,
      });
      for (final settings in [_e2eOn, allowPlain]) {
        final deps = _deps(settings: settings);
        _cubit(deps).setRoom('r1', E2eRoomState.waitingKeys);
        await _pump(tester, deps);
        deps.data.rooms.emit([roomEntry(type: RoomType.privateGroup)]);
        await tester.pumpAndSettle();
        expect(find.text('Odszyfrowana treść'), findsOneWidget);
        deps.data.rooms.emit([
          roomEntry(type: RoomType.privateGroup, encrypted: true),
        ]);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        if (settings == _e2eOn) {
          expect(find.text('Sprawdź później'), findsOneWidget);
        } else {
          expect(
            find.textContaining('nie jest jeszcze gotowe'),
            findsOneWidget,
          );
        }
      }
    });

    testWidgets('tekst 200% na 320 px bez przepełnień', (tester) async {
      final deps = _deps();
      _cubit(deps).setRoom('r1', E2eRoomState.waitingKeys);
      await deps.start();
      setView(tester, const Size(320, 640), textScale: 2);
      await tester.pumpWidget(roomApp(deps));
      await tester.pumpAndSettle();
      expect(find.text('Sprawdź później'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('podpowiedź nad polem wiadomości', () {
    const allowPlain = ServerSettings({
      'E2E_Enable': true,
      'E2E_Allow_Unencrypted_Messages': true,
    });
    const hint = 'Szyfrowanie tego pokoju nie jest jeszcze gotowe';

    testWidgets('serwer przyjmuje jawne, pokój bez klucza: podpowiedź, potem '
        'znika po kluczu', (tester) async {
      final deps = _deps(settings: allowPlain);
      _cubit(deps).setRoom('r1', E2eRoomState.waitingKeys);
      await _pump(tester, deps);
      expect(find.textContaining(hint), findsOneWidget);
      expect(find.byType(RcComposer), findsOneWidget);

      _cubit(deps).setRoom('r1', E2eRoomState.ready);
      await tester.pumpAndSettle();
      expect(find.textContaining(hint), findsNothing);
    });

    testWidgets(
      'bez zgody serwera na jawne i w pokoju zwykłym: bez podpowiedzi',
      (tester) async {
        final strict = _deps();
        _cubit(strict).setRoom('r1', E2eRoomState.establishing);
        await _pump(tester, strict);
        expect(find.textContaining(hint), findsNothing);

        final plain = _deps(settings: allowPlain, encrypted: false);
        _cubit(plain).setRoom('r1', E2eRoomState.disabled);
        await _pump(tester, plain);
        expect(find.textContaining(hint), findsNothing);
      },
    );

    testWidgets('tekst 200% na 320 px bez przepełnień', (tester) async {
      final deps = _deps(settings: allowPlain);
      _cubit(deps).setRoom('r1', E2eRoomState.waitingKeys);
      await deps.start();
      setView(tester, const Size(320, 640), textScale: 2);
      await tester.pumpWidget(roomApp(deps));
      await tester.pumpAndSettle();
      expect(find.textContaining(hint), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    test('warunki jak w oryginale: nie przy edycji ani bez prawa pisania', () {
      bool show({
        E2eRoomState? state = E2eRoomState.waitingKeys,
        bool editing = false,
        bool canPost = true,
        ServerSettings settings = allowPlain,
      }) => showE2eeUnencryptedHint(
        encrypted: true,
        settings: settings,
        roomState: state,
        editing: editing,
        canPost: canPost,
      );
      expect(show(), isTrue);
      expect(show(state: E2eRoomState.establishing), isTrue);
      expect(show(state: E2eRoomState.ready), isFalse);
      expect(show(state: E2eRoomState.disabled), isFalse);
      expect(show(state: null), isFalse);
      expect(show(editing: true), isFalse);
      expect(show(canPost: false), isFalse);
      expect(show(settings: _e2eOn), isFalse);
    });
  });

  group('włączanie i wyłączanie', () {
    testWidgets('wyłączenie z potwierdzeniem i komunikatem', (tester) async {
      final deps = _deps();
      await _pump(tester, deps);
      await _openMore(tester);
      await tester.tap(find.text('Wyłącz szyfrowanie E2E'));
      await tester.pumpAndSettle();
      expect(find.text('Wyłączyć szyfrowanie?'), findsOneWidget);
      expect(find.textContaining('osłabi prywatność'), findsOneWidget);
      expect(focusedButtonText(), 'Anuluj');
      await tester.tap(find.widgetWithText(RcButton, 'Anuluj'));
      await tester.pumpAndSettle();
      expect(_cubit(deps).calls, isEmpty);

      await _openMore(tester);
      await tester.tap(find.text('Wyłącz szyfrowanie E2E'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(RcButton, 'Wyłącz szyfrowanie'));
      await tester.pumpAndSettle();
      expect(_cubit(deps).calls, ['setRoomEncrypted:r1:false']);
      expect(
        find.text('Szyfrowanie end-to-end wyłączone w r1'),
        findsOneWidget,
      );
    });

    testWidgets('włączenie w pokoju zwykłym', (tester) async {
      final deps = _deps(encrypted: false);
      await _pump(tester, deps);
      await _openMore(tester);
      await tester.tap(find.text('Włącz szyfrowanie E2E'));
      await tester.pumpAndSettle();
      expect(find.text('Włączyć szyfrowanie?'), findsOneWidget);
      await tester.tap(find.widgetWithText(RcButton, 'Włącz szyfrowanie'));
      await tester.pumpAndSettle();
      expect(_cubit(deps).calls, ['setRoomEncrypted:r1:true']);
      expect(find.text('Szyfrowanie end-to-end włączone w r1'), findsOneWidget);
    });

    testWidgets('błąd serwera: wymuszone szyfrowanie', (tester) async {
      final deps = _deps();
      _cubit(deps).setEncryptedError = const RcApiException(
        'wymuszone',
        code: E2eErrorCodes.encryptedRoomsEnforced,
      );
      await _pump(tester, deps);
      await _openMore(tester);
      await tester.tap(find.text('Wyłącz szyfrowanie E2E'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(RcButton, 'Wyłącz szyfrowanie'));
      await tester.pumpAndSettle();
      expect(
        find.text('Serwer wymaga szyfrowania pokoi prywatnych.'),
        findsOneWidget,
      );
    });
  });

  group('reset klucza pokoju (NAP-25)', () {
    Future<void> openDisable(WidgetTester tester) async {
      await _openMore(tester);
      final item = find.text('Wyłącz szyfrowanie E2E');
      await tester.ensureVisible(item);
      await tester.pumpAndSettle();
      await tester.tap(item);
      await tester.pumpAndSettle();
    }

    testWidgets(
      'bez klucza pokoju: propozycja resetu, potwierdzenie, komunikat',
      (tester) async {
        final deps = _deps();
        _cubit(deps).setRoom('r1', E2eRoomState.waitingKeys);
        await _pump(tester, deps);
        await openDisable(tester);
        expect(find.text('Wyłączyć szyfrowanie?'), findsOneWidget);
        expect(find.textContaining('możesz zamiast tego'), findsOneWidget);
        await tester.tap(
          find.widgetWithText(RcButton, 'Zresetuj klucze szyfrowania pokoju'),
        );
        await tester.pumpAndSettle();
        expect(find.textContaining('nie można cofnąć'), findsOneWidget);
        expect(focusedButtonText(), 'Anuluj');
        expect(_cubit(deps).calls, isEmpty);
        await tester.tap(
          find.widgetWithText(RcButton, 'Zresetuj klucze szyfrowania'),
        );
        await tester.pumpAndSettle();
        expect(_cubit(deps).calls, ['resetRoomKey:r1']);
        expect(find.text('Klucze szyfrowania zresetowane'), findsOneWidget);
      },
    );

    testWidgets('320 px i tekst 200%: okna resetu bez przepełnienia', (
      tester,
    ) async {
      final deps = _deps();
      _cubit(deps).setRoom('r1', E2eRoomState.waitingKeys);
      await _pump(tester, deps);
      setView(tester, const Size(320, 640), textScale: 2);
      await tester.pumpAndSettle();
      await openDisable(tester);
      final offer = find.widgetWithText(
        RcButton,
        'Zresetuj klucze szyfrowania pokoju',
      );
      await tester.ensureVisible(offer);
      await tester.pumpAndSettle();
      await tester.tap(offer);
      await tester.pumpAndSettle();
      expect(find.textContaining('nie można cofnąć'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('anulowanie resetu niczego nie zmienia', (tester) async {
      final deps = _deps();
      _cubit(deps).setRoom('r1', E2eRoomState.waitingKeys);
      await _pump(tester, deps);
      await openDisable(tester);
      await tester.tap(
        find.widgetWithText(RcButton, 'Zresetuj klucze szyfrowania pokoju'),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(RcButton, 'Anuluj'));
      await tester.pumpAndSettle();
      expect(_cubit(deps).calls, isEmpty);
    });

    testWidgets('błąd serwera: komunikat z powodem', (tester) async {
      final deps = _deps();
      _cubit(deps)
        ..setRoom('r1', E2eRoomState.waitingKeys)
        ..resetRoomKeyError = const RcForbiddenException('brak');
      await _pump(tester, deps);
      await openDisable(tester);
      await tester.tap(
        find.widgetWithText(RcButton, 'Zresetuj klucze szyfrowania pokoju'),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.widgetWithText(RcButton, 'Zresetuj klucze szyfrowania'),
      );
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Nie udało się zresetować kluczy szyfrowania.'),
        findsOneWidget,
      );
    });

    testWidgets('z kluczem pokoju: samo wyłączenie, jak w web', (tester) async {
      final deps = _deps();
      _cubit(deps).setRoom('r1', E2eRoomState.ready);
      await _pump(tester, deps);
      await openDisable(tester);
      expect(find.textContaining('możesz zamiast tego'), findsNothing);
    });

    testWidgets('wymuszone szyfrowanie: tylko reset, bez wyłączania', (
      tester,
    ) async {
      final deps = _deps(
        settings: const ServerSettings({
          'E2E_Enable': true,
          'E2E_Force_Encryption_For_Private_Rooms': true,
        }),
      );
      _cubit(deps).setRoom('r1', E2eRoomState.waitingKeys);
      await _pump(tester, deps);
      await openDisable(tester);
      expect(find.widgetWithText(RcButton, 'Wyłącz szyfrowanie'), findsNothing);
      expect(
        find.widgetWithText(RcButton, 'Zresetuj klucze szyfrowania pokoju'),
        findsOneWidget,
      );
    });

    test('kiedy reset jest dostępny', () {
      RoomRules rules(RoomType type, {List<String> roles = const ['owner']}) =>
          RoomRules(
            me: testSession().me,
            entry: roomEntry(type: type, encrypted: true, roles: roles),
            permissions: const Permissions({
              'toggle-room-e2e-encryption': {'owner'},
            }),
          );
      bool can(
        RoomRules rules, {
        E2eState e2ee = E2eState.ready,
        E2eRoomState? room = E2eRoomState.waitingKeys,
        ServerSettings settings = _e2eOn,
      }) => canResetRoomKey(
        rules: rules,
        settings: settings,
        e2ee: e2ee,
        roomState: room,
      );
      expect(can(rules(RoomType.privateGroup)), isTrue);
      expect(
        can(rules(RoomType.privateGroup), room: E2eRoomState.error),
        isTrue,
      );
      expect(
        can(rules(RoomType.privateGroup), room: E2eRoomState.ready),
        isFalse,
      );
      expect(can(rules(RoomType.privateGroup, roles: const [])), isFalse);
      expect(can(rules(RoomType.direct, roles: const [])), isTrue);
      expect(
        can(rules(RoomType.privateGroup), e2ee: E2eState.enterPassword),
        isFalse,
      );
      expect(
        can(rules(RoomType.privateGroup), settings: const ServerSettings({})),
        isFalse,
      );
    });
  });

  group('kiedy akcja jest dostępna', () {
    RoomRules rules(
      RoomType type, {
      bool encrypted = false,
      List<String> roles = const ['owner'],
    }) => RoomRules(
      me: testSession().me,
      entry: roomEntry(type: type, encrypted: encrypted, roles: roles),
      permissions: const Permissions({
        'edit-room': {'owner'},
        'toggle-room-e2e-encryption': {'owner'},
      }),
    );

    bool can(
      RoomRules rules, {
      ServerSettings settings = _e2eOn,
      E2eState? state = E2eState.ready,
    }) =>
        canToggleRoomEncryption(rules: rules, settings: settings, e2ee: state);

    test('grupa prywatna z uprawnieniami, rozmowa każdemu', () {
      expect(can(rules(RoomType.privateGroup)), isTrue);
      expect(can(rules(RoomType.privateGroup, roles: const [])), isFalse);
      expect(can(rules(RoomType.direct, roles: const [])), isTrue);
    });

    test('kanał publiczny, serwer bez E2EE i konto bez klienta: nigdy', () {
      expect(can(rules(RoomType.channel)), isFalse);
      expect(
        can(rules(RoomType.privateGroup), settings: const ServerSettings({})),
        isFalse,
      );
      expect(can(rules(RoomType.privateGroup), state: null), isFalse);
    });

    test('włączenie tylko z gotowymi kluczami, wyłączenie zawsze', () {
      for (final state in [
        E2eState.enterPassword,
        E2eState.notStarted,
        E2eState.error,
      ]) {
        expect(can(rules(RoomType.privateGroup), state: state), isFalse);
        expect(
          can(rules(RoomType.privateGroup, encrypted: true), state: state),
          isTrue,
        );
      }
      expect(
        can(rules(RoomType.privateGroup), state: E2eState.savePassword),
        isTrue,
      );
    });

    test('wymuszone szyfrowanie grup: bez wyłączania', () {
      const forced = ServerSettings({
        'E2E_Enable': true,
        'E2E_Force_Encryption_For_Private_Rooms': true,
      });
      expect(
        can(rules(RoomType.privateGroup, encrypted: true), settings: forced),
        isFalse,
      );
      expect(
        can(rules(RoomType.direct, encrypted: true), settings: forced),
        isTrue,
      );
    });

    testWidgets('bez uprawnień nie ma akcji w menu', (tester) async {
      await _pump(tester, _deps(roles: const []));
      expect(find.bySemanticsLabel('Opcje'), findsWidgets);
      await _openMore(tester);
      expect(find.text('Wyłącz szyfrowanie E2E'), findsNothing);
    });
  });
}
