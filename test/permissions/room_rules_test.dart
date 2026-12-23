import 'package:flutchat/src/permissions/permissions.dart';
import 'package:flutchat/src/permissions/room_rules.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';

import '../room/fakes.dart';

/// Domyślne role uprawnień serwera (research/01 §7.3).
const serverDefaults = Permissions({
  PermissionIds.editMessage: {'admin', 'owner', 'moderator'},
  PermissionIds.deleteMessage: {'admin', 'owner', 'moderator'},
  PermissionIds.deleteOwnMessage: {'admin', 'user'},
  PermissionIds.forceDeleteMessage: {'admin', 'owner'},
  PermissionIds.postReadonly: {'admin', 'owner', 'moderator'},
  PermissionIds.bypassTimeLimit: {'admin'},
});

const user = Me(id: meId, username: 'anna', roles: ['user']);
const admin = Me(id: meId, username: 'anna', roles: ['user', 'admin']);

RoomRules rules({
  Me who = user,
  RoomEntry? entry,
  Permissions? permissions,
  MessageEditSettings settings = const MessageEditSettings(),
}) => RoomRules(
  me: who,
  entry: entry ?? roomEntry(),
  permissions: permissions ?? serverDefaults,
  settings: settings,
);

void main() {
  final now = t0.add(const Duration(minutes: 30));
  final own = message('own', author: me);
  final foreign = message('foreign');

  group('Permissions', () {
    test('role uprawnienia ∩ (role użytkownika ∪ role w pokoju)', () {
      expect(
        serverDefaults.has(PermissionIds.editMessage, userRoles: ['user']),
        isFalse,
      );
      expect(
        serverDefaults.has(
          PermissionIds.editMessage,
          userRoles: ['user'],
          roomRoles: ['moderator'],
        ),
        isTrue,
      );
      expect(
        serverDefaults.has(PermissionIds.editMessage, userRoles: ['admin']),
        isTrue,
      );
      expect(serverDefaults.has('nieznane', userRoles: ['admin']), isFalse);
    });

    test('bez danych tylko podstawowe, niezależnie od ról', () {
      const unknown = Permissions.unknown;
      expect(unknown.loaded, isFalse);
      expect(
        unknown.has(PermissionIds.deleteOwnMessage, userRoles: const []),
        isTrue,
      );
      for (final id in [
        PermissionIds.editMessage,
        PermissionIds.deleteMessage,
        PermissionIds.forceDeleteMessage,
        PermissionIds.postReadonly,
        PermissionIds.bypassTimeLimit,
      ]) {
        expect(unknown.has(id, userRoles: ['admin']), isFalse, reason: id);
      }
    });

    test('równość po wartości', () {
      expect(
        const Permissions({
          'a': {'x', 'y'},
        }),
        const Permissions({
          'a': {'y', 'x'},
        }),
      );
      expect(
        const Permissions({
          'a': {'x'},
        }),
        isNot(
          const Permissions({
            'a': {'y'},
          }),
        ),
      );
      expect(const Permissions({}), isNot(Permissions.unknown));
    });
  });

  group('edycja', () {
    test('własna tak, cudza nie, moderator w pokoju też cudzą', () {
      expect(rules().canEdit(own, now), isTrue);
      expect(rules().canEdit(foreign, now), isFalse);
      expect(
        rules(entry: roomEntry(roles: ['moderator'])).canEdit(foreign, now),
        isTrue,
      );
    });

    test(
      'Message_AllowEditing: false blokuje własne, ale nie edit-message',
      () {
        const off = MessageEditSettings(allowEditing: false);
        expect(rules(settings: off).canEdit(own, now), isFalse);
        expect(rules(who: admin, settings: off).canEdit(foreign, now), isTrue);
      },
    );

    test('limit czasu, chyba że bypass-time-limit-edit-and-delete', () {
      const limit = MessageEditSettings(editBlock: Duration(minutes: 30));
      expect(
        rules(settings: limit)
            .canEdit(own, now.subtract(const Duration(seconds: 1))),
        isTrue,
      );
      expect(rules(settings: limit).canEdit(own, now), isFalse);
      expect(rules(who: admin, settings: limit).canEdit(own, now), isTrue);
    });

    test(
      'systemowa, wysyłana i nieudana nie; w pokoju zarchiwizowanym nie',
      () {
        expect(
          rules().canEdit(message('s', author: me, systemType: 'uj'), now),
          isFalse,
        );
        expect(
          rules().canEdit(
            message('p', author: me, delivery: DeliveryStatus.pending),
            now,
          ),
          isFalse,
        );
        expect(
          rules(entry: roomEntry(archived: true)).canEdit(own, now),
          isFalse,
        );
      },
    );
  });

  group('usuwanie', () {
    test('własna z delete-own-message, cudza z delete-message', () {
      expect(rules().canDelete(own, now), isTrue);
      expect(rules().canDelete(foreign, now), isFalse);
      expect(
        rules(entry: roomEntry(roles: ['moderator'])).canDelete(foreign, now),
        isTrue,
      );
      const noOwn = Permissions({
        PermissionIds.deleteOwnMessage: {'admin'},
      });
      expect(rules(permissions: noOwn).canDelete(own, now), isFalse);
    });

    test('Message_AllowDeleting: false blokuje własne, nie delete-message', () {
      const off = MessageEditSettings(allowDeleting: false);
      expect(rules(settings: off).canDelete(own, now), isFalse);
      expect(
        rules(
          entry: roomEntry(roles: ['moderator']),
          settings: off,
        ).canDelete(foreign, now),
        isTrue,
      );
    });

    test('limit czasu; force-delete-message omija limit i ustawienie', () {
      const limit = MessageEditSettings(
        allowDeleting: false,
        deleteBlock: Duration(minutes: 10),
      );
      const limitOnly = MessageEditSettings(deleteBlock: Duration(minutes: 10));
      expect(rules(settings: limitOnly).canDelete(own, now), isFalse);
      expect(
        rules(settings: limitOnly)
            .canDelete(own, t0.add(const Duration(minutes: 9))),
        isTrue,
      );
      expect(
        rules(
          entry: roomEntry(roles: ['owner']),
          settings: limit,
        ).canDelete(foreign, now),
        isTrue,
      );
    });

    test('bez danych o uprawnieniach tylko własne', () {
      final unknown = rules(permissions: Permissions.unknown, who: admin);
      expect(unknown.canDelete(own, now), isTrue);
      expect(unknown.canDelete(foreign, now), isFalse);
      expect(unknown.canEdit(foreign, now), isFalse);
    });

    test('nieudaną wysyłkę tylko ponowić albo porzucić', () {
      final failed = message('f', author: me, delivery: DeliveryStatus.failed);
      expect(rules().canDelete(failed, now), isFalse);
      expect(rules().canRetry(failed), isTrue);
      expect(rules().canDiscard(failed), isTrue);
      expect(rules().canRetry(own), isFalse);
    });
  });

  group('pisanie', () {
    test('powody blokady w kolejności pierwszeństwa', () {
      WriteBlock? block(RoomEntry entry, {Permissions? permissions}) =>
          rules(entry: entry, permissions: permissions).writeBlock;

      expect(block(roomEntry()), isNull);
      expect(
        block(roomEntry(archived: true, readOnly: true)),
        WriteBlock.archived,
      );
      expect(
        block(roomEntry(blocker: true, blocked: true)),
        WriteBlock.blockedByMe,
      );
      expect(block(roomEntry(blocked: true)), WriteBlock.blockedByOther);
      expect(block(roomEntry(readOnly: true)), WriteBlock.readOnly);
      expect(block(roomEntry(muted: ['anna'])), WriteBlock.muted);
      expect(
        block(roomEntry(readOnly: true, muted: ['anna'])),
        WriteBlock.readOnly,
      );
    });

    test('post-readonly pozwala pisać w pokoju tylko do odczytu', () {
      expect(
        rules(entry: roomEntry(readOnly: true, roles: ['owner'])).writeBlock,
        isNull,
      );
      expect(
        rules(
          entry: roomEntry(readOnly: true, roles: ['owner']),
          permissions: Permissions.unknown,
        ).writeBlock,
        WriteBlock.readOnly,
      );
    });

    test('lista unmuted pozwala pisać w pokoju tylko do odczytu', () {
      expect(
        rules(entry: roomEntry(readOnly: true, unmuted: ['anna'])).writeBlock,
        isNull,
      );
      expect(
        rules(entry: roomEntry(readOnly: true, unmuted: ['bob'])).writeBlock,
        WriteBlock.readOnly,
      );
    });

    test('bez danych o pokoju można pisać', () {
      expect(const RoomRules(me: user).canPost, isTrue);
      expect(rules(entry: roomEntry(withRoom: false)).canPost, isTrue);
    });
  });

  group('reakcje', () {
    test('w zwykłym pokoju tak, na wysyłanej i systemowej nie', () {
      expect(rules().canReact(foreign), isTrue);
      expect(rules().canReact(message('s', systemType: 'uj')), isFalse);
      expect(
        rules().canReact(message('p', delivery: DeliveryStatus.pending)),
        isFalse,
      );
    });

    test(
      'tylko do odczytu: gdy pokój pozwala na reakcje albo post-readonly',
      () {
        expect(
          rules(entry: roomEntry(readOnly: true)).canReact(foreign),
          isFalse,
        );
        expect(
          rules(entry: roomEntry(readOnly: true, reactWhenReadOnly: true))
              .canReact(foreign),
          isTrue,
        );
        expect(
          rules(entry: roomEntry(readOnly: true, roles: ['moderator']))
              .canReact(foreign),
          isTrue,
        );
      },
    );

    test('wyciszony, zarchiwizowany i zablokowany nie', () {
      for (final entry in [
        roomEntry(muted: ['anna']),
        roomEntry(muted: ['anna'], readOnly: true, reactWhenReadOnly: true),
        roomEntry(archived: true),
        roomEntry(blocked: true),
      ]) {
        expect(rules(entry: entry).canReact(foreign), isFalse);
      }
    });
  });

  test('ustawienia serwera z wartościami domyślnymi', () {
    expect(
      MessageEditSettings.from(const ServerSettings({})),
      const MessageEditSettings(),
    );
    expect(
      MessageEditSettings.from(
        const ServerSettings({
          'Message_AllowEditing': false,
          'Message_AllowEditing_BlockEditInMinutes': 5,
          'Message_AllowDeleting': false,
          'Message_AllowDeleting_BlockDeleteInMinutes': 7,
        }),
      ),
      const MessageEditSettings(
        allowEditing: false,
        editBlock: Duration(minutes: 5),
        allowDeleting: false,
        deleteBlock: Duration(minutes: 7),
      ),
    );
  });
}
