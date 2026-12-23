import 'dart:async';

import 'package:flutchat/src/permissions/permissions.dart';
import 'package:flutchat/src/room_create/create_room_cubit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';

import '../helpers/room_admin_fakes.dart';

void main() {
  late FakeRoomOperations ops;
  late FakePermissions permissions;

  setUp(() {
    ops = FakeRoomOperations()..existingNames.add('zajety');
    permissions = FakePermissions();
  });

  CreateRoomCubit cubit({
    ServerSettings settings = const ServerSettings({}),
    StreamController<ServerSettings>? changes,
  }) {
    final created = CreateRoomCubit(
      operations: ops,
      me: adminMe,
      permissions: permissions,
      settings: settings,
      settingsChanges: changes?.stream,
      checkDelay: const Duration(milliseconds: 10),
    );
    addTearDown(created.close);
    return created;
  }

  /// Najpierw zaległe zdarzenia: zegar sprawdzenia nazwy ma ruszyć przed tym
  /// tutaj, wtedy kolejność zegarów nie zależy od obciążenia komputera.
  Future<void> settle() async {
    await pumpEventQueue();
    await Future<void>.delayed(const Duration(milliseconds: 30));
    await pumpEventQueue();
  }

  test('nazwa: pusta, zła bez serwera, potem wolna albo zajęta', () async {
    final create = cubit();
    expect(create.state.nameStatus, RoomNameStatus.empty);
    expect(create.state.private, isTrue, reason: 'domyślnie grupa prywatna');
    create.setName('zła nazwa');
    expect(create.state.nameStatus, RoomNameStatus.invalid);
    await settle();
    expect(ops.calls, isEmpty);

    create.setName('zajety');
    expect(create.state.nameStatus, RoomNameStatus.checking);
    await settle();
    expect(create.state.nameStatus, RoomNameStatus.taken);
    expect(create.state.canSubmit, isFalse);

    create.setName('wolny');
    await settle();
    expect(create.state.nameStatus, RoomNameStatus.available);
    expect(create.state.canSubmit, isTrue);
  });

  test('wyścig: odpowiedź dla starej nazwy jest odrzucana', () async {
    final slow = Completer<void>();
    ops.queuedGates['nameExists'] = [slow];
    final create = cubit()..setName('zajety');
    await settle();
    create.setName('wolny');
    await settle();
    expect(create.state.nameStatus, RoomNameStatus.available);
    slow.complete();
    await pumpEventQueue();
    expect(create.state.nameStatus, RoomNameStatus.available);
    expect(create.state.name, 'wolny');
  });

  test('błąd sprawdzenia: unknown, tworzenie i tak możliwe', () async {
    ops.errors['nameExists'] = const RcNetworkException('x');
    final create = cubit()..setName('nowy');
    await settle();
    expect(create.state.nameStatus, RoomNameStatus.unknown);
    expect(create.state.canSubmit, isTrue);
  });

  test('specjalne znaki dozwolone przez serwer', () async {
    final create = cubit(
      settings: const ServerSettings({
        'UI_Allow_room_names_with_special_chars': true,
      }),
    )..setName('zespół');
    expect(create.state.nameStatus, RoomNameStatus.checking);
  });

  test('zmiana wzorca nazw na serwerze sprawdza nazwę od nowa', () async {
    final changes = StreamController<ServerSettings>();
    addTearDown(changes.close);
    final create = cubit(changes: changes)..setName('zespół');
    expect(create.state.nameStatus, RoomNameStatus.invalid);
    changes.add(
      const ServerSettings({'UI_Allow_room_names_with_special_chars': true}),
    );
    await settle();
    expect(create.state.nameStatus, RoomNameStatus.available);
  });

  test(
    'utworzenie: żądanie z opcjami, broadcast wymusza tylko do odczytu',
    () async {
      final create = cubit()
        ..setName(' zespol ')
        ..setPrivate(private: false)
        ..setBroadcast(broadcast: true)
        ..setTopic('  Temat  ')
        ..addMember(const UserRef(id: 'u2', username: 'bob'))
        ..addMember(const UserRef(id: 'u2', username: 'bob'))
        ..addMember(const UserRef(id: 'me', username: 'ja'))
        ..addMember(const UserRef(id: 'u3', username: 'carol'))
        ..removeMember('u3');
      expect(create.state.effectiveReadOnly, isTrue);
      await settle();
      expect(await create.submit(), 'nowy');
      expect(create.state.createdRid, 'nowy');
      expect(
        ops.lastCreate,
        const CreateRoomRequest(
          name: 'zespol',
          readOnly: true,
          broadcast: true,
          topic: 'Temat',
          members: ['bob'],
        ),
      );
      expect(create.state.canSubmit, isFalse, reason: 'już utworzony');
    },
  );

  test(
    'serwer: zajęta i zła nazwa trafiają do nameStatus, reszta do failure',
    () async {
      final create = cubit()..setName('wolny');
      await settle();
      ops.errors['create'] = const RcApiException(
        'x',
        code: RoomErrorCodes.duplicateName,
      );
      expect(await create.submit(), isNull);
      expect(create.state.nameStatus, RoomNameStatus.taken);
      expect(create.state.submitting, isFalse);

      create.setName('inny');
      await settle();
      ops.errors['create'] = const RcApiException(
        'x',
        code: RoomErrorCodes.invalidName,
      );
      await create.submit();
      expect(create.state.nameStatus, RoomNameStatus.invalid);

      // Nazwa zajęta przez zarchiwizowany pokój (getValidRoomName serwera).
      create.setName('archiwalny');
      await settle();
      ops.errors['create'] = const RcApiException(
        'x',
        code: 'error-archived-duplicate-name',
      );
      await create.submit();
      expect(create.state.nameStatus, RoomNameStatus.taken);
      expect(create.state.failure, isNull);

      create.setName('trzeci');
      await settle();
      ops.errors['create'] = const RcNetworkException('x');
      await create.submit();
      expect(create.state.failure?.kind.name, 'network');
      expect(create.state.canSubmit, isTrue);
    },
  );

  test(
    'uprawnienia: bez create-p przełącza na kanał, bez obu nie wolno',
    () async {
      final create = cubit()..setName('wolny');
      await settle();
      permissions.set(permissionsWithout({'create-p'}));
      expect(create.state.private, isFalse);
      expect(create.state.allowed, isTrue);
      permissions.set(permissionsWithout({'create-p', 'create-c'}));
      expect(create.state.allowed, isFalse);
      expect(create.state.canSubmit, isFalse);
      expect(await create.submit(), isNull);
      expect(ops.calls.where((c) => c.startsWith('create')), isEmpty);
    },
  );

  test('szyfrowanie tylko dla grupy przy E2E_Enable', () async {
    final noE2e = cubit()..setEncrypted(encrypted: true);
    expect(noE2e.state.encrypted, isFalse);
    final create = cubit(settings: const ServerSettings({'E2E_Enable': true}))
      ..setEncrypted(encrypted: true);
    expect(create.state.encrypted, isTrue);
    create.setPrivate(private: false);
    expect(create.state.encrypted, isFalse);
  });

  test('E2E_Enabled_Default_PrivateRooms: grupa zaczyna szyfrowana', () {
    final create = cubit(
      settings: const ServerSettings({
        'E2E_Enable': true,
        'E2E_Enabled_Default_PrivateRooms': true,
      }),
    );
    expect(create.state.encrypted, isTrue);
    expect(create.encryptionForced, isFalse);
    create.setEncrypted(encrypted: false);
    expect(create.state.encrypted, isFalse);
    create
      ..setPrivate(private: false)
      ..setPrivate(private: true);
    expect(create.state.encrypted, isTrue);
    expect(cubit().state.encrypted, isFalse);
  });

  test('wymuszone szyfrowanie grup: nie da się wyłączyć', () {
    final create = cubit(
      settings: const ServerSettings({
        'E2E_Enable': true,
        'E2E_Force_Encryption_For_Private_Rooms': true,
      }),
    );
    expect(create.encryptionForced, isTrue);
    expect(create.state.encrypted, isTrue);
    create.setEncrypted(encrypted: false);
    expect(create.state.encrypted, isTrue);
    create.setPrivate(private: false);
    expect(create.state.encrypted, isFalse);
  });

  test('przed pobraniem uprawnień nie wolno tworzyć', () {
    final created = CreateRoomCubit(operations: ops, me: adminMe);
    addTearDown(created.close);
    expect(created.state.rules.permissions, Permissions.unknown);
    expect(created.state.allowed, isFalse);
  });
}
