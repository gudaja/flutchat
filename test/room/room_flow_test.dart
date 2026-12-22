import 'package:drift/native.dart';
import 'package:flutchat/src/permissions/permissions_cubit.dart';
import 'package:flutchat/src/permissions/room_rules.dart';
import 'package:flutchat/src/room/composer_cubit.dart';
import 'package:flutchat/src/room/room_cubit.dart';
import 'package:flutchat/src/room/timeline.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_data/rc_data.dart';

import '../helpers/fakes.dart';
import 'fake_server.dart';
import 'fakes.dart';

/// `RoomCubit` i `ComposerCubit` na prawdziwym [SyncedAccount] z bazą w pamięci; sieć to
/// [FakeRestServer] i [FakeRoomRealtime].
void main() {
  late FakeRoomRealtime realtime;
  late FakeRestServer server;
  late SyncedAccount account;
  late PermissionsCubit permissions;
  late RoomCubit room;
  late ComposerCubit composer;
  late List<RoomActionFailure> failures;
  var ids = 0;

  final session = testSession();

  Future<void> idle() async {
    await account.whenIdle();
    await settle();
  }

  List<Message> shown() => [
    for (final item in room.state.items)
      if (item case MessageItem(:final message)) message,
  ];

  Message shownById(String id) => shown().singleWhere((m) => m.id == id);

  setUp(() async {
    ids = 0;
    realtime = FakeRoomRealtime()..status = RealtimeStatus.connecting;
    server = FakeRestServer(session, realtime)
      ..permissionRoles = {
        'delete-own-message': {'user'},
        'edit-message': {'admin'},
      }
      ..addRoom(
        const Room(id: 'r1', type: RoomType.channel, name: 'ogolny'),
        Subscription(
          id: 'sub-r1',
          rid: 'r1',
          type: RoomType.channel,
          name: 'ogolny',
          unread: 2,
          alert: true,
          roles: const ['user'],
          lastSeen: t0.add(const Duration(minutes: 67)),
        ),
      );
    for (var i = 0; i < 70; i++) {
      final ts = t0.add(Duration(minutes: i));
      final id = 'm${i.toString().padLeft(2, '0')}';
      server.messages[id] = Message(
        id: id,
        rid: 'r1',
        text: 'wiadomość $i',
        ts: ts,
        updatedAt: ts,
        author: bob,
      );
    }
    account = SyncedAccount(
      session: session,
      rest: server,
      realtime: realtime,
      settings: const ServerSettings({}),
      executor: NativeDatabase.memory(),
      newId: () => 'local${ids++}',
    );
    await account.start();
    realtime.setStatus(RealtimeStatus.connected);
    await idle();

    permissions = PermissionsCubit(rest: server, realtime: realtime);
    room = RoomCubit(
      account: account,
      realtime: realtime,
      session: session,
      rid: 'r1',
      permissions: permissions,
      clock: FakeClock(server.clock),
      toLocal: (instant) => instant.toUtc(),
    );
    composer = ComposerCubit(
      room: room,
      account: account,
      realtime: realtime,
      drafts: ComposerDrafts(),
    );
    failures = [];
    room.failures.listen(failures.add);
    await idle();
  });

  tearDown(() async {
    await composer.close();
    await room.close();
    await permissions.close();
    await account.close();
  });

  test(
    'otwarcie: najnowsza strona, separator nieprzeczytanych, obserwacja pokoju',
    () {
      expect(room.state.status, RoomStatus.ready);
      expect(shown(), hasLength(50));
      expect(shown().first.id, 'm69');
      final unread = room.state.items.indexWhere((i) => i is UnreadSeparator);
      expect(room.state.items[unread - 1].key, 'm68');
      expect(realtime.watched, {'r1': 1});
      expect(permissions.state.loaded, isTrue);
    },
  );

  test('starsza strona i początek historii', () async {
    await room.loadOlder();
    await idle();
    expect(shown(), hasLength(70));
    expect(shown().last.id, 'm00');
    expect(room.state.items.last, isA<DaySeparator>());
    expect(room.state.history, HistoryStatus.complete);
  });

  test('czytanie na dole oznacza pokój jako przeczytany raz', () async {
    room.setVisibility(onTop: true, appActive: true, atBottom: true);
    await idle();
    expect(server.calls.where((c) => c == 'markRead'), hasLength(1));
    expect(room.state.entry!.subscription.unread, 0);
    // Separator zostaje, mimo że serwer przesunął `ls`.
    expect(room.state.items.whereType<UnreadSeparator>(), hasLength(1));
  });

  test('wysyłka, odpowiedź serwera, edycja i usunięcie', () async {
    composer.setText('  cześć  ');
    expect(await composer.submit(), ComposerResult.sent);
    await settle();
    expect(shown().first.text, 'cześć');
    await idle();
    final sent = shownById('local0');
    expect(sent.delivery, DeliveryStatus.sent);
    expect(sent.updatedAt, isNotNull);
    expect(realtime.typing, [true, false]);

    expect(composer.editLast(), isTrue);
    expect(composer.state.editing?.id, 'local0');
    composer.setText('cześć wszystkim');
    expect(await composer.submit(), ComposerResult.edited);
    await idle();
    expect(shownById('local0').text, 'cześć wszystkim');
    expect(shownById('local0').isEdited, isTrue);

    expect(room.actionsFor(shownById('m69')), {MessageAction.react});
    expect(await room.delete('local0'), isTrue);
    await idle();
    expect(shown().map((m) => m.id), isNot(contains('local0')));
    expect(server.messages, isNot(contains('local0')));
    expect(failures, isEmpty);
  });

  test('cudza wiadomość na żywo, w grupie z poprzednią tego autora', () async {
    server.post(
      'r1',
      'na żywo',
      author: bob,
      ts: t0.add(const Duration(minutes: 70)),
    );
    await idle();
    final first = room.state.items.first as MessageItem;
    expect(first.message.text, 'na żywo');
    expect(first.continuation, isTrue);
  });

  test(
    'zerwanie połączenia: nieudana wysyłka, ponowienie i uzupełnienie luki',
    () async {
      realtime.emit(const TypingChanged('r1', 'bob', typing: true));
      expect(room.state.typing, ['bob']);

      realtime.setStatus(RealtimeStatus.waiting);
      server.offline = true;
      await settle();
      expect(room.state.typing, isEmpty);
      expect(room.state.connection, RealtimeStatus.waiting);

      composer.setText('bez sieci');
      await composer.submit();
      await idle();
      final failed = shownById('local0');
      expect(failed.delivery, DeliveryStatus.failed);
      expect(room.actionsFor(failed), {
        MessageAction.retry,
        MessageAction.discard,
      });

      // W czasie przerwy serwer dostał wiadomość i usunął inną; zdarzenia przepadły.
      server
        ..offline = false
        ..post('r1', 'w przerwie', author: ewa)
        ..remove('m69');
      realtime.setStatus(RealtimeStatus.connected);
      await idle();
      expect(shown().map((m) => m.text), contains('w przerwie'));
      expect(shown().map((m) => m.id), isNot(contains('m69')));

      expect(await room.retry('local0'), isTrue);
      await idle();
      expect(shownById('local0').delivery, DeliveryStatus.sent);
      expect(server.messages['local0']?.text, 'bez sieci');
    },
  );

  test('zamknięcie pokoju kończy jego obserwację', () async {
    await composer.close();
    await room.close();
    expect(realtime.watched, isEmpty);
  });

  test('pokój tylko do odczytu blokuje pole wiadomości', () async {
    final updated = server.roomStore['r1']!.copyWith(readOnly: true);
    realtime.emit(RoomChanged(updated));
    await idle();
    expect(composer.state.block, WriteBlock.readOnly);
  });
}
