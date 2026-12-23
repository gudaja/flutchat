import 'dart:async';

import 'package:flutchat/src/room_create/user_picker_cubit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rc_core/rc_core.dart';

import '../helpers/fakes.dart';
import '../room/fakes.dart';

const _bob = UserRef(id: 'u2', username: 'bob');
const _bolek = UserRef(id: 'u3', username: 'bolek');
const _me = UserRef(id: 'me', username: 'ja');
const _member = UserRef(id: 'u4', username: 'borys');

void main() {
  late MockRestApi rest;

  setUp(() => rest = MockRestApi());

  UserPickerCubit cubit() {
    final created = UserPickerCubit(
      rest: rest,
      myId: 'me',
      excluded: const {'u4'},
      searchDelay: const Duration(milliseconds: 10),
    );
    addTearDown(created.close);
    return created;
  }

  Future<void> settle() =>
      Future<void>.delayed(const Duration(milliseconds: 30));

  test('podpowiedzi bez siebie, wykluczonych i wybranych', () async {
    when(() => rest.spotlight('@bo')).thenAnswer(
      (_) async => (users: [_bob, _bolek, _me, _member], rooms: <Room>[]),
    );
    final picker = cubit()..search('bo');
    expect(picker.state.searching, isTrue);
    await settle();
    expect(picker.state.suggestions.map((r) => r.user), [_bob, _bolek]);
    picker.select(Recipient.user(_bob));
    expect(picker.state.selectedUsers, [_bob]);
    expect(picker.state.suggestions.map((r) => r.user), [_bolek]);
    picker
      ..select(Recipient.user(_bob))
      ..select(Recipient.user(_me));
    expect(picker.state.selectedUsers, [_bob]);
    picker.unselect('u2');
    expect(picker.state.selected, isEmpty);
  });

  test('wyścig: wynik starego zapytania jest odrzucany', () async {
    final slow = Completer<({List<UserRef> users, List<Room> rooms})>();
    when(() => rest.spotlight('@b')).thenAnswer((_) => slow.future);
    when(() => rest.spotlight('@bol'))
        .thenAnswer((_) async => (users: [_bolek], rooms: <Room>[]));
    final picker = cubit()..search('b');
    await settle();
    picker.search('bol');
    await settle();
    expect(picker.state.suggestions.map((r) => r.user), [_bolek]);
    slow.complete((users: [_bob], rooms: <Room>[]));
    await pumpEventQueue();
    expect(picker.state.suggestions.map((r) => r.user), [_bolek]);
  });

  test('puste zapytanie czyści bez serwera; błąd w stanie', () async {
    final picker = cubit()..search('   ');
    await settle();
    verifyNever(() => rest.spotlight(any()));
    expect(picker.state.searching, isFalse);
    when(() => rest.spotlight(any())).thenThrow(const RcNetworkException('x'));
    picker.search('@x');
    await settle();
    expect(picker.state.failure?.kind.name, 'network');
    verify(() => rest.spotlight('@x')).called(1);
    picker.clear();
    expect(picker.state.query, '');
    expect(picker.state.failure, isNull);
  });

  test(
    'z pokojami: pokoje przed osobami, bez osoby z rozmową na liście',
    () async {
      final room = roomEntry(rid: 'bob', type: RoomType.direct);
      final team = roomEntry(rid: 'bocian');
      final picker = UserPickerCubit(
        rest: rest,
        myId: 'me',
        searchDelay: const Duration(milliseconds: 10),
        rooms: (query) => [
          for (final entry in [room, team])
            Recipient.room(entry, useRealName: false),
        ],
      );
      addTearDown(picker.close);
      when(() => rest.spotlight('@bo'))
          .thenAnswer((_) async => (users: [_bob, _bolek], rooms: <Room>[]));
      picker.search('bo');
      await settle();
      expect(picker.state.suggestions.map((r) => r.id), [
        'bob',
        'bocian',
        'u3',
      ]);
      picker.select(picker.state.suggestions.first);
      expect(picker.state.selected.single.rid, 'bob');
      expect(picker.state.selectedUsers, isEmpty);

      // Błąd serwera: pokoje zostają.
      when(() => rest.spotlight('@boc'))
          .thenThrow(const RcNetworkException('x'));
      picker.search('boc');
      await settle();
      expect(picker.state.suggestions.map((r) => r.id), ['bocian']);
      expect(picker.state.failure, isNotNull);
    },
  );
}
