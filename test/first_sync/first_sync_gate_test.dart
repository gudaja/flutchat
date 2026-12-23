import 'dart:async';

import 'package:flutchat/src/first_sync/first_sync_gate.dart';
import 'package:flutchat/src/session/account.dart';
import 'package:flutchat/src/session/session_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import '../helpers/fakes.dart';
import '../login/entry_harness.dart';

/// Lista pokoi, która czeka na pierwszą synchronizację (jak `SyncedRoomRepository`).
class _PendingRooms extends FakeRoomRepository {
  final synced = StreamController<List<RoomEntry>>.broadcast();

  @override
  Stream<List<RoomEntry>> watchRooms({bool includeHidden = false}) =>
      synced.stream;
}

void main() {
  late _PendingRooms rooms;
  late FakeAccountRepository data;
  late StreamController<RealtimeStatus> status;
  late MockRealtime realtime;
  late Account account;
  late int logouts;

  setUp(() {
    rooms = _PendingRooms();
    data = FakeAccountRepository(rooms: rooms);
    status = StreamController<RealtimeStatus>.broadcast();
    realtime = MockRealtime();
    when(() => realtime.statusChanges).thenAnswer((_) => status.stream);
    when(() => realtime.events).thenAnswer((_) => const Stream.empty());
    when(realtime.reconnectNow).thenReturn(null);
    final api = MockRestApi();
    when(() => api.session).thenReturn(testSession());
    account = testAccount(api: api, realtime: realtime, data: data);
    logouts = 0;
  });

  Future<void> pump(
    WidgetTester tester, {
    Size size = const Size(800, 600),
    double textScale = 1,
  }) async {
    // Strumienie powstały w setUp; w strefie testu tworzymy je od nowa.
    rooms = _PendingRooms();
    data = FakeAccountRepository(rooms: rooms);
    status = StreamController<RealtimeStatus>.broadcast();
    when(() => realtime.statusChanges).thenAnswer((_) => status.stream);
    account = testAccount(api: account.api, realtime: realtime, data: data);
    setView(tester, size, textScale: textScale);
    final session = _LogoutCounter(() => logouts++);
    addTearDown(session.close);
    await tester.pumpWidget(
      testApp(
        BlocProvider<SessionCubit>.value(
          value: session,
          child: FirstSyncGate(
            account: account,
            child: const Text('lista pokoi'),
          ),
        ),
      ),
    );
  }

  final retry = find.widgetWithText(RcButton, 'Spróbuj ponownie');

  testWidgets('dane doszły: bez błędu, także po czasie', (tester) async {
    await pump(tester);
    rooms.synced.add(const []);
    await tester.pump();
    await tester.pump(const Duration(minutes: 1));
    expect(find.text('lista pokoi'), findsOneWidget);
    expect(retry, findsNothing);
  });

  testWidgets('brak połączenia przed danymi: błąd zamiast kręciołka', (
    tester,
  ) async {
    await pump(tester);
    expect(find.text('lista pokoi'), findsOneWidget);
    status.add(RealtimeStatus.waiting);
    await tester.pump();
    expect(find.text('Nie udało się pobrać danych konta'), findsOneWidget);
    expect(find.textContaining('chat.example.com'), findsOneWidget);
    expect(find.text('lista pokoi'), findsNothing);
  });

  testWidgets('za długo bez danych: błąd po czasie', (tester) async {
    await pump(tester);
    status.add(RealtimeStatus.connected);
    await tester.pump(firstSyncTimeout - const Duration(seconds: 1));
    expect(retry, findsNothing);
    await tester.pump(const Duration(seconds: 2));
    expect(retry, findsOneWidget);
  });

  testWidgets('Spróbuj ponownie: nowe połączenie i synchronizacja', (
    tester,
  ) async {
    await pump(tester);
    status.add(RealtimeStatus.waiting);
    await tester.pump();
    await tester.tap(retry);
    await tester.pump();
    verify(realtime.reconnectNow).called(1);
    expect(data.calls, ['stop', 'start']);
    expect(find.text('lista pokoi'), findsOneWidget);

    // Dane doszły: zostaje lista, a późniejszy brak połączenia już nie przeszkadza.
    rooms.synced.add(const []);
    await tester.pump();
    status.add(RealtimeStatus.waiting);
    await tester.pump(firstSyncTimeout * 2);
    expect(find.text('lista pokoi'), findsOneWidget);
  });

  testWidgets('dane w czasie błędu: lista wraca sama', (tester) async {
    await pump(tester);
    status.add(RealtimeStatus.waiting);
    await tester.pump();
    rooms.synced.add(const []);
    await tester.pump();
    expect(find.text('lista pokoi'), findsOneWidget);
  });

  testWidgets('Wyloguj', (tester) async {
    await pump(tester);
    status.add(RealtimeStatus.waiting);
    await tester.pump();
    await tester.tap(find.widgetWithText(RcButton, 'Wyloguj'));
    expect(logouts, 1);
  });

  for (final scale in [1.0, 2.0]) {
    testWidgets('wąsko 320, tekst ×$scale: bez przepełnień', (tester) async {
      await pump(tester, size: const Size(320, 480), textScale: scale);
      status.add(RealtimeStatus.waiting);
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(retry, findsOneWidget);
    });
  }
}

/// Sesja, która tylko liczy wylogowania.
class _LogoutCounter extends SessionCubit {
  _LogoutCounter(this._onLogout)
    : super(store: MemorySessionStore(), accountFactory: FakeAccounts().call);

  final VoidCallback _onLogout;

  @override
  Future<void> logOut() async => _onLogout();
}
