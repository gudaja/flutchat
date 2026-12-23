import 'dart:async';

import 'package:flutchat/src/app/failures.dart';
import 'package:flutchat/src/catalog/catalog_cubit.dart';
import 'package:flutchat/src/permissions/permissions.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';

import '../helpers/profile_fakes.dart';
import '../helpers/room_admin_fakes.dart' show FakePermissions;
import '../room/fakes.dart' show FakeClock;

DirectoryRoom _room(int i) =>
    DirectoryRoom(id: 'r$i', type: RoomType.channel, name: 'kanal$i');

const _withEmails = Permissions({
  viewFullOtherUserInfo: {'admin'},
});

void main() {
  late FakeProfileRest rest;
  late FakeClock clock;
  late FakePermissions permissions;

  setUp(() {
    rest = FakeProfileRest()
      ..onDirectory = (type, text, sort, offset, count) => (
        entries: [
          for (var i = offset; i < (offset + count).clamp(0, 30); i++) _room(i),
        ],
        total: 30,
      );
    clock = FakeClock();
    permissions = FakePermissions(_withEmails);
  });

  Future<CatalogCubit> start({
    ServerSettings? settings,
    List<String> roles = const ['user'],
  }) async {
    final cubit = CatalogCubit(
      rest: rest,
      permissions: permissions,
      userRoles: roles,
      settings: settings,
      clock: clock,
      pageSize: 20,
    );
    addTearDown(cubit.close);
    await pumpEventQueue();
    return cubit;
  }

  test('domyślny widok z ustawień, strony i koniec listy', () async {
    final cubit = await start(
      settings: const ServerSettings({
        'Accounts_Directory_DefaultView': 'teams',
      }),
    );
    expect(cubit.state.type, DirectoryType.teams);
    expect(cubit.state.entries, hasLength(20));
    expect(cubit.state.hasMore, isTrue);
    expect(rest.directoryCalls.single.sort, DirectorySort.byName);

    await cubit.loadMore();
    expect(cubit.state.entries, hasLength(30));
    expect(cubit.state.hasMore, isFalse);
    await cubit.loadMore();
    expect(rest.directoryCalls.map((c) => c.offset), [0, 20]);
  });

  test('tekst po opóźnieniu, tylko ostatni', () async {
    final cubit = await start();
    cubit
      ..setText('a')
      ..setText('ab');
    clock.advance(const Duration(milliseconds: 299));
    expect(rest.directoryCalls, hasLength(1));
    cubit.setText('abc ');
    clock.advance(const Duration(milliseconds: 300));
    await pumpEventQueue();
    expect(rest.directoryCalls.map((c) => c.text), ['', 'abc ']);
    // Sama spacja na końcu nie zmienia zapytania.
    cubit.setText('abc');
    clock.advance(const Duration(seconds: 1));
    expect(rest.directoryCalls, hasLength(2));
  });

  test('następna strona w czasie opóźnienia wyszukiwania czeka', () async {
    final cubit = await start();
    cubit.setText('kanal1');
    await cubit.loadMore();
    // Strona nowego zapytania doklejona do wyników starego mieszałaby listy.
    expect(rest.directoryCalls, hasLength(1));
    expect(cubit.state.entries, hasLength(20));
    clock.advance(const Duration(milliseconds: 300));
    await pumpEventQueue();
    expect(rest.directoryCalls.last.text, 'kanal1');
    expect(rest.directoryCalls.last.offset, 0);
  });

  test(
    'przesunięcie wyników między stronami: bez duplikatów i pętli',
    () async {
      final cubit = await start();
      expect(cubit.state.entries, hasLength(20));
      // Na serwerze przybyło 20 pokoi przed już pobranymi: następna strona to same powtórki.
      final rooms = [
        for (var i = 100; i < 120; i++) _room(i),
        for (var i = 0; i < 30; i++) _room(i),
      ];
      rest.onDirectory = (type, text, sort, offset, count) => (
        entries: rooms.skip(offset).take(count).toList(),
        total: rooms.length,
      );
      await cubit.loadMore();
      await cubit.loadMore();
      final ids = cubit.state.entries.map((e) => e.id).toList();
      expect(ids.toSet(), hasLength(ids.length), reason: 'bez powtórek');
      expect(ids, hasLength(30));
      expect(rest.directoryCalls.map((c) => c.offset), [0, 20, 40]);
      expect(cubit.state.hasMore, isFalse);
    },
  );

  test('pusta strona kończy listę mimo nieaktualnej liczby wyników', () async {
    final cubit = await start();
    // Pokoje usunięte między stronami: serwer podaje jeszcze starą liczbę.
    rest.onDirectory = (type, text, sort, offset, count) =>
        (entries: const <DirectoryEntry>[], total: 30);
    await cubit.loadMore();
    expect(cubit.state.hasMore, isFalse);
    await cubit.loadMore();
    expect(rest.directoryCalls, hasLength(2));
  });

  test('spóźniona odpowiedź na stare zapytanie jest pomijana', () async {
    final slow = Completer<DirectoryPage>();
    final cubit = await start();
    rest.onDirectory = (type, text, sort, offset, count) =>
        type == DirectoryType.users
        ? slow.future
        : (entries: [_room(99)], total: 1);
    cubit
      ..setType(DirectoryType.users)
      ..setType(DirectoryType.channels);
    await pumpEventQueue();
    slow.complete((entries: [_room(1), _room(2)], total: 2));
    await pumpEventQueue();
    expect(cubit.state.type, DirectoryType.channels);
    expect(cubit.state.entries, [_room(99)]);
    expect(cubit.state.loading, isFalse);
  });

  test('sortowanie: pola rodzaju, odwracanie, zmiana rodzaju', () async {
    final cubit = await start();
    cubit.toggleSort(DirectorySortField.usersCount);
    expect(
      cubit.state.sort,
      const DirectorySort(DirectorySortField.usersCount),
    );
    cubit.toggleSort(DirectorySortField.usersCount);
    expect(cubit.state.sort.ascending, isFalse);
    cubit.setSort(const DirectorySort(DirectorySortField.username));
    expect(cubit.state.sort.field, DirectorySortField.usersCount);
    cubit.setType(DirectoryType.users);
    expect(cubit.state.sort, DirectorySort.byName);
    await pumpEventQueue();
    expect(rest.directoryCalls.last.type, DirectoryType.users);
  });

  test(
    'e-mail tylko z uprawnieniem; utrata uprawnienia zmienia sortowanie',
    () async {
      final user = await start();
      expect(user.state.canSeeEmails, isFalse);
      user
        ..setType(DirectoryType.users)
        ..setSort(const DirectorySort(DirectorySortField.email));
      expect(user.state.sort, DirectorySort.byName);

      final admin = await start(roles: ['user', 'admin']);
      admin
        ..setType(DirectoryType.users)
        ..setSort(const DirectorySort(DirectorySortField.email));
      expect(admin.state.sort.field, DirectorySortField.email);
      permissions.set(const Permissions({}));
      expect(admin.state.canSeeEmails, isFalse);
      expect(admin.state.sort, DirectorySort.byName);
    },
  );

  test('błąd i ponowienie strony', () async {
    final cubit = await start();
    final handler = rest.onDirectory!;
    rest.onDirectory = (_, _, _, _, _) => throw const RcNetworkException('x');
    await cubit.loadMore();
    expect(cubit.state.failure, const Failure(FailureKind.network));
    expect(cubit.state.entries, hasLength(20));
    rest.onDirectory = handler;
    await cubit.retry();
    expect(cubit.state.failure, isNull);
    expect(cubit.state.entries, hasLength(30));
  });
}
