import 'dart:async';

import 'package:flutchat/src/room_create/room_preview_cubit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';

import '../helpers/room_admin_fakes.dart';

Message _message(int i) => Message(
  id: 'm$i',
  rid: 'pub',
  text: 'wiadomość $i',
  ts: DateTime.utc(2026, 12, 22, 10, 59 - i),
  author: const UserRef(id: 'u2', username: 'bob'),
);

void main() {
  late RecordingRoomRepository rooms;
  late FakeRoomOperations ops;
  late FakePermissions permissions;

  setUp(() {
    rooms = RecordingRoomRepository();
    permissions = FakePermissions();
    ops = FakeRoomOperations()
      ..rooms['pub'] = const Room(id: 'pub', type: RoomType.channel, topic: 'T')
      ..history['pub'] = [for (var i = 0; i < 5; i++) _message(i)];
  });

  RoomPreviewCubit cubit() {
    final created = RoomPreviewCubit(
      rid: 'pub',
      rooms: rooms,
      operations: ops,
      me: adminMe,
      permissions: permissions,
      pageSize: 2,
    );
    addTearDown(created.close);
    return created;
  }

  List<String> ids(RoomPreviewCubit c) => [
    for (final m in c.state.messages) m.id,
  ];

  test('pokój i historia stronami, tylko do odczytu', () async {
    final preview = cubit();
    expect(preview.state.status, RoomPreviewStatus.loading);
    await pumpEventQueue();
    expect(preview.state.status, RoomPreviewStatus.ready);
    expect(preview.state.room?.topic, 'T');
    expect(ids(preview), ['m0', 'm1']);
    expect(preview.state.hasOlder, isTrue);
    expect(preview.state.rules.canJoin, isTrue);
    await preview.loadOlder();
    await preview.loadOlder();
    expect(ids(preview), ['m0', 'm1', 'm2', 'm3', 'm4']);
    expect(preview.state.hasOlder, isFalse);
    await preview.loadOlder();
    expect(
      ops.calls.where((c) => c.startsWith('previewHistory')),
      hasLength(3),
    );
  });

  test(
    'bez preview-c-room: informacje bez historii; prawo przychodzi później',
    () async {
      permissions.set(permissionsWithout({'preview-c-room'}));
      final preview = cubit();
      await pumpEventQueue();
      expect(preview.state.status, RoomPreviewStatus.ready);
      expect(preview.state.messages, isEmpty);
      expect(ops.calls.where((c) => c.startsWith('previewHistory')), isEmpty);
      permissions.set(defaultPermissions);
      await pumpEventQueue();
      expect(ids(preview), ['m0', 'm1']);
    },
  );

  test('pokój bez dostępu: failed', () async {
    ops.rooms.remove('pub');
    final preview = cubit();
    await pumpEventQueue();
    expect(preview.state.status, RoomPreviewStatus.failed);
    expect(preview.state.failure?.kind.name, 'forbidden');
  });

  test('dołączenie z hasłem: brak, złe, dobre', () async {
    ops.rooms['pub'] = const Room(
      id: 'pub',
      type: RoomType.channel,
      joinCodeRequired: true,
    );
    final preview = cubit();
    await pumpEventQueue();
    expect(preview.state.needsJoinCode, isTrue);
    ops.errors['join'] = const RcApiException(
      'x',
      code: RoomErrorCodes.joinCodeInvalid,
    );
    expect(await preview.join(joinCode: 'złe'), isFalse);
    expect(preview.state.wrongJoinCode, isTrue);
    expect(preview.state.joined, isFalse);
    expect(await preview.join(joinCode: ' tajne '), isTrue);
    expect(preview.state.joined, isTrue);
    expect(ops.calls, contains('join pub tajne'));
  });

  test('pokój pojawia się na liście (inne urządzenie): joined', () async {
    final preview = cubit();
    await pumpEventQueue();
    expect(preview.state.joined, isFalse);
    rooms.put(roomEntry('pub'));
    await pumpEventQueue();
    expect(preview.state.joined, isTrue);
    expect(preview.state.rules.isMember, isTrue);
    expect(await preview.join(), isTrue);
    expect(ops.calls.where((c) => c.startsWith('join')), isEmpty);
  });

  test('w trakcie dołączania drugie dołączenie nic nie wysyła', () async {
    final gate = Completer<void>();
    ops.gates['join'] = gate;
    final preview = cubit();
    await pumpEventQueue();
    final first = preview.join();
    await pumpEventQueue();
    expect(preview.state.joining, isTrue);
    expect(await preview.join(), isFalse);
    gate.complete();
    expect(await first, isTrue);
    expect(ops.calls.where((c) => c.startsWith('join')), hasLength(1));
  });
}
