import 'package:flutchat/src/message_lists/discussion_list_cubit.dart';
import 'package:flutchat/src/message_lists/message_list_cubit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rc_core/rc_core.dart';

import '../helpers/fakes.dart';

void main() {
  late MockRestApi rest;

  setUp(() => rest = MockRestApi());

  List<Room> rooms(int from, int count) => [
    for (var i = from; i < from + count; i++)
      Room(id: 'd$i', type: RoomType.privateGroup, name: 'dyskusja-$i'),
  ];

  DiscussionListCubit cubit() {
    final created = DiscussionListCubit(
      rest: rest,
      rid: 'r1',
      pageSize: 2,
      searchDelay: const Duration(milliseconds: 10),
    );
    addTearDown(created.close);
    return created;
  }

  test('strony do łącznej liczby, bez powtórek', () async {
    when(() => rest.discussions('r1', count: 2))
        .thenAnswer((_) async => (discussions: rooms(0, 2), total: 3));
    when(() => rest.discussions('r1', count: 2, offset: 2))
        .thenAnswer((_) async => (discussions: rooms(1, 2), total: 3));
    final list = cubit();
    await list.refresh();
    expect(list.state.status, MessageListStatus.ready);
    expect(list.state.hasMore, isTrue);
    await list.loadMore();
    expect(list.state.discussions.map((d) => d.id), ['d0', 'd1', 'd2']);
    expect(list.state.hasMore, isFalse);
  });

  test('szukanie po chwili, z tekstem bez spacji na brzegach', () async {
    when(() => rest.discussions('r1', count: 2))
        .thenAnswer((_) async => (discussions: rooms(0, 2), total: 2));
    when(() => rest.discussions('r1', text: 'plan', count: 2))
        .thenAnswer((_) async => (discussions: rooms(5, 1), total: 1));
    final list = cubit();
    await list.refresh();
    list
      ..search('pl')
      ..search(' plan ');
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(list.state.discussions.map((d) => d.id), ['d5']);
    verifyNever(() => rest.discussions('r1', text: 'pl', count: 2));
  });

  test('błąd: stan z błędem, ponowienie', () async {
    when(() => rest.discussions('r1', count: 2))
        .thenThrow(const RcNetworkException('brak sieci'));
    final list = cubit();
    await list.refresh();
    expect(list.state.status, MessageListStatus.failed);
    expect(list.state.failure, isNotNull);
  });
}
