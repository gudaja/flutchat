import 'dart:async';

import 'package:flutchat/src/rooms/room_search_cubit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rc_core/rc_core.dart';

import '../helpers/fakes.dart';
import '../room/fakes.dart' show FakeClock;

typedef _Spotlight = ({List<UserRef> users, List<Room> rooms});

const _me = Me(id: 'uMe', username: 'ja', name: 'Jan Ja');
const _meRef = UserRef(id: 'uMe', username: 'ja', name: 'Jan Ja');
const _bob = UserRef(id: 'uBob', username: 'bob', name: 'Bob Kowal');
const _ewa = UserRef(id: 'uEwa', username: 'ewa', name: 'Ewa Lis');
const _noLogin = UserRef(id: 'uX', name: 'Bez Loginu');

final _general = testRoom('rGen', 'general');
final _dmEwa = testRoom(
  'rEwa',
  'ewa',
  friendlyName: 'Ewa Lis',
  type: RoomType.direct,
);

const _generalOnServer = Room(
  id: 'rGen',
  type: RoomType.channel,
  name: 'general',
);
const _bobs = Room(id: 'rBob', type: RoomType.channel, name: 'bob-fani');

void main() {
  late MockRestApi rest;
  late FakeRoomRepository rooms;
  late FakeClock clock;
  late List<String> queries;
  late List<RcCancelToken?> tokens;
  late List<Completer<_Spotlight>> answers;

  setUp(() {
    rest = MockRestApi();
    rooms = FakeRoomRepository()..current = [_general, _dmEwa];
    clock = FakeClock();
    queries = [];
    tokens = [];
    answers = [];
    when(() => rest.spotlight(any(), cancel: any(named: 'cancel')))
        .thenAnswer((invocation) {
          queries.add(invocation.positionalArguments.single as String);
          tokens.add(invocation.namedArguments[#cancel] as RcCancelToken?);
          final answer = Completer<_Spotlight>();
          answers.add(answer);
          return answer.future;
        });
  });

  Future<RoomSearchCubit> build() async {
    final cubit = RoomSearchCubit(
      account: FakeAccountRepository(rooms: rooms),
      rest: rest,
      me: _me,
      clock: clock,
    );
    addTearDown(cubit.close);
    await pumpEventQueue();
    return cubit;
  }

  Future<void> type(RoomSearchCubit cubit, String text) async {
    cubit.search(text);
    clock.advance(const Duration(milliseconds: 500));
    await pumpEventQueue();
  }

  test('serwer dopiero po przerwie w pisaniu, z całym tekstem', () async {
    final cubit = await build();
    cubit
      ..search('b')
      ..search('bo');
    clock.advance(const Duration(milliseconds: 499));
    expect(queries, isEmpty);
    expect(cubit.state.loading, isTrue);
    await type(cubit, 'bob');
    expect(queries, ['bob']);
  });

  test('pusty tekst albo sam przedrostek: bez serwera', () async {
    final cubit = await build();
    await type(cubit, '  ');
    await type(cubit, '@');
    expect(queries, isEmpty);
    expect(cubit.state, const RoomSearchState());
  });

  test('bez powtórzeń: pokoje z listy, rozmowy, które mam, i ja', () async {
    final cubit = await build();
    await type(cubit, 'e');
    answers.single.complete((
      users: [_meRef, _ewa, _bob, _noLogin],
      rooms: [_generalOnServer, _bobs],
    ));
    await pumpEventQueue();
    expect(cubit.state.items, const [
      ServerUserResult(_bob),
      ServerRoomResult(_bobs),
    ]);
    expect(cubit.state.loading, isFalse);
  });

  test('nowe zapytanie przerywa poprzednie, a spóźniona odpowiedź nic nie '
      'zmienia', () async {
    final cubit = await build();
    await type(cubit, 'bo');
    await type(cubit, 'xyz');
    expect(tokens.first!.isCancelled, isTrue);
    expect(tokens.last!.isCancelled, isFalse);

    answers.first.complete((users: [_bob], rooms: <Room>[]));
    await pumpEventQueue();
    expect(cubit.state.items, isEmpty);
    expect(cubit.state.loading, isTrue);
  });

  test('wyniki poprzedniego zapytania zostają, dopóki pasują do tekstu; '
      '@ i # zawężają', () async {
    final cubit = await build();
    await type(cubit, 'bo');
    answers.single.complete((users: [_bob], rooms: [_bobs]));
    await pumpEventQueue();

    cubit.search('bob');
    expect(cubit.state.items, const [
      ServerUserResult(_bob),
      ServerRoomResult(_bobs),
    ]);
    cubit.search('@bob');
    expect(cubit.state.items, const [ServerUserResult(_bob)]);
    cubit.search('#bob');
    expect(cubit.state.items, const [ServerRoomResult(_bobs)]);
    cubit.search('bobx');
    expect(cubit.state.items, isEmpty);
  });

  test('bez sieci: błąd serwera, bez wyników', () async {
    final cubit = await build();
    await type(cubit, 'bob');
    answers.single.completeError(const RcNetworkException('offline'));
    await pumpEventQueue();
    expect(cubit.state, const RoomSearchState(failed: true));
  });

  test('rozmowa założona w trakcie znika z wyników', () async {
    final cubit = await build();
    await type(cubit, 'bob');
    answers.single.complete((users: [_bob], rooms: <Room>[]));
    await pumpEventQueue();
    expect(cubit.state.items, const [ServerUserResult(_bob)]);

    rooms.emit([
      ...rooms.current,
      testRoom('rDmBob', 'bob', type: RoomType.direct),
    ]);
    await pumpEventQueue();
    expect(cubit.state.items, isEmpty);
  });

  // Jak `useSearchItems` oryginału: lokalne subskrypcje obejmują ukryte, a spotlight
  // pomija pokoje, do których należę, więc bez tego ukrytego pokoju nie da się znaleźć.
  test('ukryte pokoje też, z # i bez sieci', () async {
    final hidden = RoomEntry(
      subscription: testRoom(
        'rTaj',
        'tajna',
        type: RoomType.privateGroup,
      ).subscription.copyWith(open: false),
    );
    rooms.current = [_general, _dmEwa, hidden];
    final cubit = await build();
    await type(cubit, '#taj');
    answers.single.completeError(const RcNetworkException('offline'));
    await pumpEventQueue();
    expect(cubit.state.items, [HiddenRoomResult(hidden)]);
    expect(cubit.state.failed, isTrue);

    cubit.search('@taj');
    expect(cubit.state.items, isEmpty);
  });
}
