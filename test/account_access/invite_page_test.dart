import 'package:flutchat/src/account_access/invite_flow.dart';
import 'package:flutchat/src/account_access/invite_link.dart';
import 'package:flutchat/src/account_access/invite_page.dart';
import 'package:flutchat/src/links/server_address.dart';
import 'package:flutchat/src/server/server_cubit.dart';
import 'package:flutchat/src/session/session_cubit.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import '../helpers/fakes.dart';
import '../login/entry_harness.dart';

final foreignUrl = Uri.parse('https://obcy.example.org:8443/rc');

final knownInvite = InviteLink(
  server: testServerUrl,
  token: 'tok123',
  knownServer: testServerUrl,
);
final foreignInvite = InviteLink(server: foreignUrl, token: 'tok123');

/// Adres tak, jak stoi w zdaniu (bez łamania wiersza po `/`).
final foreignHost = serverLabelInline(foreignUrl);

const room = InviteRoom(rid: 'r9', type: RoomType.channel, name: 'projekt');

void main() {
  setUpAll(() => registerFallbackValue(Uri()));

  late MockServerApi api;
  late FakeAccounts accounts;
  late InviteFlow flow;
  late List<String> events;

  setUp(() {
    api = MockServerApi();
    accounts = FakeAccounts();
    events = [];
    when(() => api.validateInviteToken(any(), any()))
        .thenAnswer((_) async => true);
    when(() => api.discover(any())).thenAnswer((invocation) async {
      final address = invocation.positionalArguments.first as String;
      return ServerInfo(baseUrl: Uri.parse(address), version: '9.1');
    });
  });

  /// Klient REST pierwszego (jedynego) konta.
  MockRestApi rest() => accounts.created.single.api as MockRestApi;

  Future<void> pump(
    WidgetTester tester, {
    InviteLink? link,
    bool serverConfirmed = false,
    Session? session,
    Size size = const Size(800, 900),
    double textScale = 1,
  }) async {
    setView(tester, size, textScale: textScale);
    final sessions = SessionCubit(
      store: MemorySessionStore([?session]),
      accountFactory: accounts.call,
    );
    await sessions.restore();
    // Zamknięcie otwartego konta czekałoby na zegary, których po teście nikt nie przesunie
    // (jak w innych testach z kontem, np. `new_chat_harness`).
    if (session == null) addTearDown(sessions.close);
    final server = ServerCubit(api);
    flow = InviteFlow(api: api);
    if (link != null) flow.start(link, serverConfirmed: serverConfirmed);
    addTearDown(server.close);
    addTearDown(flow.close);
    await tester.pumpWidget(
      testApp(
        MultiBlocProvider(
          providers: [
            BlocProvider.value(value: sessions),
            BlocProvider.value(value: server),
            BlocProvider.value(value: flow),
          ],
          child: InvitePage(
            onSignIn: () => events.add('logowanie'),
            onRegister: (token) => events.add('rejestracja $token'),
            onJoined: (room) => events.add('pokój ${room.rid}'),
            onClose: () => events.add('zamknij'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Po dołączeniu kręciołek zostaje do przejścia do pokoju, więc bez `pumpAndSettle`.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Finder button(String text) => find.widgetWithText(RcButton, text);

  group('sprawdzenie', () {
    testWidgets('obcy serwer: pytanie z adresem, do zgody nic nie idzie', (
      tester,
    ) async {
      await pump(tester, link: foreignInvite);
      expect(
        find.textContaining('$foreignHost, którego nie ma'),
        findsOneWidget,
      );
      verifyNever(() => api.validateInviteToken(any(), any()));

      await tester.tap(button('Sprawdź zaproszenie'));
      await tester.pumpAndSettle();
      verify(() => api.validateInviteToken(foreignUrl, 'tok123')).called(1);
      expect(
        find.text('Zaproszenie do pokoju na serwerze $foreignHost jest ważne.'),
        findsOneWidget,
      );
    });

    testWidgets('zgoda z okna linku: bez drugiego pytania', (tester) async {
      await pump(tester, link: foreignInvite, serverConfirmed: true);
      expect(button('Sprawdź zaproszenie'), findsNothing);
      expect(button('Zaloguj się i dołącz'), findsOneWidget);
    });

    testWidgets('nieważne: komunikat, Zamknij kończy zaproszenie', (
      tester,
    ) async {
      when(() => api.validateInviteToken(any(), any()))
          .thenAnswer((_) async => false);
      await pump(tester, link: knownInvite);
      expect(
        find.text(
          'Zaproszenie jest nieważne, wygasło albo zostało już wykorzystane.',
        ),
        findsOneWidget,
      );
      await tester.tap(button('Zamknij'));
      await tester.pump();
      expect(events, ['zamknij']);
      expect(flow.state.accept, isNull);
    });

    testWidgets('błąd sieci: ponowienie sprawdza jeszcze raz', (tester) async {
      when(() => api.validateInviteToken(any(), any()))
          .thenThrow(const RcNetworkException('offline'));
      await pump(tester, link: knownInvite);
      expect(
        find.textContaining('Nie udało się sprawdzić zaproszenia.'),
        findsOneWidget,
      );
      when(() => api.validateInviteToken(any(), any()))
          .thenAnswer((_) async => true);
      await tester.tap(button('Spróbuj ponownie'));
      await tester.pumpAndSettle();
      expect(button('Zaloguj się i dołącz'), findsOneWidget);
    });

    testWidgets('Esc rezygnuje', (tester) async {
      await pump(tester, link: foreignInvite);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      expect(events, ['zamknij']);
    });

    testWidgets('adres bez zaproszenia', (tester) async {
      await pump(tester);
      expect(
        find.text(
          'Zaproszenie jest nieważne, wygasło albo zostało już wykorzystane.',
        ),
        findsOneWidget,
      );
      await tester.tap(button('Zamknij'));
      expect(events, ['zamknij']);
    });
  });

  group('bez konta', () {
    testWidgets('logowanie: najpierw serwer zaproszenia, potem dołączenie', (
      tester,
    ) async {
      await pump(tester, link: foreignInvite, serverConfirmed: true);
      await tester.tap(button('Zaloguj się i dołącz'));
      await tester.pumpAndSettle();
      verify(() => api.discover(foreignUrl.toString())).called(1);
      expect(events, ['logowanie']);
      expect(flow.state.joinAfterLogin, isTrue);
    });

    testWidgets('rejestracja z tokenem zaproszenia', (tester) async {
      await pump(tester, link: knownInvite);
      await tester.tap(button('Załóż konto i dołącz'));
      await tester.pumpAndSettle();
      expect(events, ['rejestracja tok123']);
    });

    testWidgets('serwer nie odpowiada: komunikat zamiast logowania', (
      tester,
    ) async {
      when(() => api.discover(any()))
          .thenThrow(const RcNetworkException('offline'));
      await pump(tester, link: knownInvite);
      await tester.tap(button('Zaloguj się i dołącz'));
      await tester.pumpAndSettle();
      expect(events, isEmpty);
      expect(
        find.text('Brak połączenia z serwerem. Sprawdź adres i sieć.'),
        findsOneWidget,
      );
    });
  });

  group('z kontem', () {
    testWidgets('na serwerze zaproszenia: Dołącz otwiera pokój', (
      tester,
    ) async {
      accounts.rooms.current = [testRoom('r9', 'projekt')];
      await pump(tester, link: knownInvite, session: testSession());
      when(() => rest().useInvite(any())).thenAnswer((_) async => room);
      await tester.tap(button('Dołącz'));
      await settle(tester);
      verify(() => rest().useInvite('tok123')).called(1);
      expect(events, ['pokój r9']);
    });

    testWidgets('pokój otwiera się, gdy dojdzie z synchronizacją', (
      tester,
    ) async {
      await pump(tester, link: knownInvite, session: testSession());
      when(() => rest().useInvite(any())).thenAnswer((_) async => room);
      await tester.tap(button('Dołącz'));
      await settle(tester);
      expect(events, isEmpty);
      expect(find.text('Dołączanie…'), findsOneWidget);
      accounts.rooms.emit([testRoom('r9', 'projekt')]);
      await settle(tester);
      expect(events, ['pokój r9']);
    });

    testWidgets('pokój nie doszedł: po czasie otwiera się i tak', (
      tester,
    ) async {
      await pump(tester, link: knownInvite, session: testSession());
      when(() => rest().useInvite(any())).thenAnswer((_) async => room);
      await tester.tap(button('Dołącz'));
      await tester.pump(const Duration(seconds: 9));
      expect(events, isEmpty);
      await tester.pump(const Duration(seconds: 2));
      expect(events, ['pokój r9']);
    });

    testWidgets('po zalogowaniu z zaproszenia dołącza sam', (tester) async {
      accounts.rooms.current = [testRoom('r9', 'projekt')];
      await pump(tester, session: testSession());
      when(() => rest().useInvite(any())).thenAnswer((_) async => room);
      flow
        ..start(knownInvite)
        ..joinAfterLogin();
      await settle(tester);
      verify(() => rest().useInvite('tok123')).called(1);
      expect(events, ['pokój r9']);
    });

    testWidgets('na innym serwerze: jasny komunikat, bez dołączania', (
      tester,
    ) async {
      await pump(
        tester,
        link: foreignInvite,
        serverConfirmed: true,
        session: testSession(),
      );
      expect(
        find.textContaining(
          'bieżące konto jest na chat.example.com. Aplikacja obsługuje jedno konto naraz',
        ),
        findsOneWidget,
      );
      expect(button('Dołącz'), findsNothing);
      expect(button('Zaloguj się i dołącz'), findsNothing);
      expect(button('Zamknij'), findsOneWidget);
    });

    testWidgets('blokada w pokoju', (tester) async {
      await pump(tester, link: knownInvite, session: testSession());
      when(() => rest().useInvite(any())).thenThrow(
        const RcApiException(
          'banned',
          code: AccountAccessErrorCodes.userBanned,
        ),
      );
      await tester.tap(button('Dołącz'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Masz blokadę w tym pokoju, więc nie możesz do niego dołączyć.',
        ),
        findsOneWidget,
      );
      expect(events, isEmpty);
    });

    testWidgets('błąd dołączenia: ponowienie dołącza jeszcze raz', (
      tester,
    ) async {
      accounts.rooms.current = [testRoom('r9', 'projekt')];
      await pump(tester, link: knownInvite, session: testSession());
      when(() => rest().useInvite(any()))
          .thenThrow(const RcNetworkException('offline'));
      await tester.tap(button('Dołącz'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Nie udało się dołączyć do pokoju.'),
        findsOneWidget,
      );
      when(() => rest().useInvite(any())).thenAnswer((_) async => room);
      await tester.tap(button('Spróbuj ponownie'));
      await settle(tester);
      verify(() => rest().useInvite('tok123')).called(2);
      verify(() => api.validateInviteToken(any(), any())).called(1);
      expect(events, ['pokój r9']);
    });
  });

  for (final scale in [1.0, 2.0]) {
    testWidgets('wąskie okno 320, tekst ×$scale: bez przepełnień', (
      tester,
    ) async {
      await pump(
        tester,
        link: foreignInvite,
        size: const Size(320, 640),
        textScale: scale,
      );
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(button('Sprawdź zaproszenie'));
      await tester.tap(button('Sprawdź zaproszenie'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }
}
