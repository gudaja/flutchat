import 'dart:async';

import 'package:flutchat/src/room_info/room_info_cubit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';

import '../helpers/room_admin_fakes.dart';

void main() {
  late RecordingRoomRepository rooms;
  late FakeRoomOperations ops;
  late FakePermissions permissions;

  setUp(() {
    rooms = RecordingRoomRepository();
    ops = FakeRoomOperations();
    permissions = FakePermissions();
  });

  RoomInfoCubit cubit({StreamController<ServerSettings>? settings}) {
    final created = RoomInfoCubit(
      rid: 'r1',
      rooms: rooms,
      operations: ops,
      me: adminMe,
      permissions: permissions,
      settings: settings?.stream,
    );
    addTearDown(created.close);
    return created;
  }

  test('ładowanie, potem pokój z rooms.info i z bazy', () async {
    final gate = Completer<void>();
    ops
      ..gates['fetchRoom'] = gate
      ..rooms['r1'] = Room(
        id: 'r1',
        type: RoomType.channel,
        topic: 'Temat',
        description: 'Opis',
        announcement: 'Ogłoszenie',
        usersCount: 5,
        joinCodeRequired: true,
        updatedAt: DateTime.utc(2026, 12, 22, 10),
      );
    final info = cubit();
    await pumpEventQueue();
    expect(info.state.status, RoomInfoStatus.loading);
    gate.complete();
    await pumpEventQueue();
    expect(info.state.status, RoomInfoStatus.ready);
    expect(info.state.room?.topic, 'Temat');
    expect(info.state.room?.joinCodeRequired, isTrue);
    expect(info.state.rules.isMember, isFalse);

    // Nowsza wersja z bazy (zdarzenie) wygrywa, hasło zostaje z rooms.info.
    rooms.put(
      roomEntry(
        'r1',
        roles: ['owner'],
        room: Room(
          id: 'r1',
          type: RoomType.channel,
          topic: 'Nowszy',
          updatedAt: DateTime.utc(2026, 12, 22, 11),
        ),
      ),
    );
    await pumpEventQueue();
    expect(info.state.room?.topic, 'Nowszy');
    expect(info.state.room?.joinCodeRequired, isTrue);
    expect(info.state.room?.usersCount, 5);
    expect(info.state.rules.canEdit, isTrue);
  });

  test('błąd rooms.info: bez pokoju w bazie failed, z pokojem ready', () async {
    final info = cubit();
    await pumpEventQueue();
    expect(info.state.status, RoomInfoStatus.failed);
    expect(info.state.failure?.code, 'error-not-allowed');

    rooms.put(roomEntry('r1'));
    await pumpEventQueue();
    expect(info.state.status, RoomInfoStatus.ready);
    await info.refresh();
    expect(info.state.status, RoomInfoStatus.ready);
    expect(info.state.failure, isNotNull);
  });

  test('spóźniona odpowiedź starszego odświeżenia jest odrzucana', () async {
    final first = Completer<void>();
    final second = Completer<void>();
    ops
      ..queuedGates['fetchRoom'] = [
        Completer<void>()..complete(),
        first,
        second,
      ]
      ..rooms['r1'] = const Room(id: 'r1', type: RoomType.channel, topic: 'A');
    final info = cubit();
    await pumpEventQueue();
    final older = info.refresh();
    await pumpEventQueue();
    ops.rooms['r1'] = const Room(id: 'r1', type: RoomType.channel, topic: 'B');
    final newer = info.refresh();
    second.complete();
    await newer;
    expect(info.state.room?.topic, 'B');
    first.complete();
    await older;
    expect(info.state.room?.topic, 'B');
  });

  test(
    'operacje na liście: wywołania, stan akcji, błąd i ponowienie',
    () async {
      rooms.put(roomEntry('r1', roles: ['owner']));
      ops.rooms['r1'] = const Room(id: 'r1', type: RoomType.channel);
      final info = cubit();
      await pumpEventQueue();

      final gate = Completer<void>();
      rooms.gates['setFavorite:true'] = gate;
      final favorite = info.toggleFavorite();
      await pumpEventQueue();
      expect(info.state.action, RoomInfoAction.favorite);
      gate.complete();
      expect(await favorite, isTrue);
      expect(info.state.action, isNull);

      rooms.errors['hide'] = const RcNetworkException('x');
      expect(await info.hide(), isFalse);
      expect(info.state.failedAction, RoomInfoAction.hide);
      expect(info.state.actionFailure?.kind.name, 'network');
      info.clearActionFailure();
      expect(info.state.actionFailure, isNull);

      expect(await info.markRead(), isTrue);
      expect(await info.markUnread(), isTrue);
      expect(await info.reopen(), isTrue);
      expect(rooms.calls, [
        'setFavorite:true r1',
        'hide r1',
        'markRead r1',
        'markUnread r1',
      ]);
      expect(ops.calls, contains('reopen r1'));
    },
  );

  test(
    'opuszczenie: ostatni właściciel to czytelny błąd, potem sukces',
    () async {
      rooms.put(roomEntry('r1', roles: ['owner']));
      final info = cubit();
      await pumpEventQueue();
      ops.errors['leave'] = const RcApiException(
        'last owner',
        code: RoomErrorCodes.lastOwner,
      );
      expect(await info.leave(), isFalse);
      expect(info.state.isLastOwnerFailure, isTrue);
      expect(info.state.left, isFalse);
      expect(await info.leave(), isTrue);
      expect(info.state.left, isTrue);
      expect(info.state.isLastOwnerFailure, isFalse);
    },
  );

  test('zapis ustawień odświeża pokój; pusta zmiana nic nie wysyła', () async {
    rooms.put(roomEntry('r1', roles: ['owner']));
    ops.rooms['r1'] = const Room(id: 'r1', type: RoomType.channel, topic: 'A');
    final info = cubit();
    await pumpEventQueue();
    expect(await info.save(const RoomSettingsChange()), isTrue);
    expect(ops.calls.where((c) => c.startsWith('saveSettings')), isEmpty);
    expect(await info.save(const RoomSettingsChange(topic: 'B')), isTrue);
    expect(info.state.fetched?.topic, 'B');
    ops.errors['saveSettings'] = const RcForbiddenException(
      'nie',
      code: RoomErrorCodes.actionNotAllowed,
    );
    expect(await info.save(const RoomSettingsChange(readOnly: true)), isFalse);
    expect(info.state.failedAction, RoomInfoAction.save);
    expect(info.state.actionFailure?.code, RoomErrorCodes.actionNotAllowed);
  });

  test('częściowy błąd zapisu (serwer zapisał temat, nazwa zajęta): pokój z serwera', () async {
    rooms.put(roomEntry('r1', roles: ['owner']));
    ops.rooms['r1'] = const Room(
      id: 'r1',
      type: RoomType.channel,
      name: 'stara',
      topic: 'A',
    );
    final info = cubit();
    await pumpEventQueue();
    expect(info.state.room?.topic, 'A');
    // Serwer zapisuje pola po kolei: temat przeszedł, nazwa nie.
    ops.errors['saveSettings'] = const RcApiException(
      'zajęta',
      code: RoomErrorCodes.duplicateName,
    );
    ops.rooms['r1'] = ops.rooms['r1']!.copyWith(topic: 'B');
    expect(
      await info.save(const RoomSettingsChange(topic: 'B', name: 'zajeta')),
      isFalse,
    );
    expect(info.state.actionFailure?.code, RoomErrorCodes.duplicateName);
    expect(info.state.room?.topic, 'B');
    expect(info.state.room?.name, 'stara');
  });

  test('powiadomienia z subskrypcji i zapis', () async {
    rooms.put(
      const RoomEntry(
        subscription: Subscription(
          id: 's',
          rid: 'r1',
          type: RoomType.channel,
          disableNotifications: true,
          desktopNotifications: 'mentions',
        ),
      ),
    );
    final info = cubit();
    await pumpEventQueue();
    expect(info.state.notifications.disableNotifications, isTrue);
    expect(info.state.notifications.desktop, NotificationLevel.mentions);
    expect(
      await info.saveNotifications(const RoomNotificationSettings()),
      isTrue,
    );
    expect(ops.notifications['r1'], const RoomNotificationSettings());
  });

  test('uprawnienia i ustawienia serwera zmieniają reguły na żywo', () async {
    rooms.put(roomEntry('r1'));
    final settings = StreamController<ServerSettings>();
    addTearDown(settings.close);
    final info = cubit(settings: settings);
    await pumpEventQueue();
    expect(info.state.rules.canFavorite, isTrue);
    expect(info.state.rules.canLeave, isTrue);
    settings.add(const ServerSettings({'Favorite_Rooms': false}));
    await pumpEventQueue();
    expect(info.state.rules.canFavorite, isFalse);
    permissions.set(permissionsWithout({'leave-c'}));
    expect(info.state.rules.canLeave, isFalse);
  });

  test('po zamknięciu bez emisji', () async {
    final gate = Completer<void>();
    ops
      ..gates['fetchRoom'] = gate
      ..rooms['r1'] = const Room(id: 'r1', type: RoomType.channel);
    final info = cubit();
    await pumpEventQueue();
    await info.close();
    gate.complete();
    await pumpEventQueue();
    expect(info.state.status, RoomInfoStatus.loading);
  });
}
