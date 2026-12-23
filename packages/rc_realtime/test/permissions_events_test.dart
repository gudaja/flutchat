import 'package:rc_core/rc_core.dart';
import 'package:rc_realtime/src/event_parser.dart';
import 'package:test/test.dart';

typedef Frame = Map<String, Object?>;

Frame _frame(String eventName, List<Object?> args) => {
  'msg': 'changed',
  'collection': 'stream-notify-logged',
  'id': 'id',
  'fields': {'eventName': eventName, 'args': args},
};

RealtimeEvent? _event(Frame frame) => switch (parseChanged(frame)) {
  EventItem(:final event) => event,
  _ => null,
};

/// Ramki uprawnień i ról z serwera 9.1.2 (zapisane na żywo przy `permissions.update`,
/// `channels.addModerator` i `roles.addUserToRole`; NAP-30).
void main() {
  test('permissions-changed: pełna lista ról uprawnienia', () {
    final event =
        _event(
              _frame('permissions-changed', [
                'updated',
                {
                  '_id': 'pin-message',
                  '_updatedAt': {r'$date': 1798032960849},
                  'roles': ['owner', 'moderator', 'admin', 'guest'],
                },
              ]),
            )!
            as PermissionChanged;
    expect(event.id, 'pin-message');
    expect(event.roles, {'owner', 'moderator', 'admin', 'guest'});
  });

  test('permissions-changed: usunięte uprawnienie i ramki niepełne', () {
    final removed =
        _event(
              _frame('permissions-changed', [
                'removed',
                {'_id': 'x-app-perm'},
              ]),
            )!
            as PermissionChanged;
    expect((removed.id, removed.roles), ('x-app-perm', null));
    expect(_event(_frame('permissions-changed', ['updated'])), isNull);
    expect(
      _event(
        _frame('permissions-changed', [
          'updated',
          {'_id': 'a'},
        ]),
      ),
      isNull,
    );
  });

  test('roles-change: rola globalna i rola w pokoju', () {
    final global =
        _event(
              _frame('roles-change', [
                {
                  'type': 'added',
                  '_id': 'bot',
                  'u': {'_id': 'U1', 'username': 'f16a'},
                },
              ]),
            )!
            as UserRoleChanged;
    expect(
      (global.userId, global.role, global.added, global.scope),
      ('U1', 'bot', true, null),
    );
    final room =
        _event(
              _frame('roles-change', [
                {
                  'type': 'removed',
                  '_id': 'moderator',
                  'u': {'_id': 'U1', 'username': 'f16a', 'name': 'F16 A'},
                  'scope': 'R1',
                },
              ]),
            )!
            as UserRoleChanged;
    expect((room.added, room.scope), (false, 'R1'));
    // `changed` to zmiana samej roli, nie przypisania.
    expect(
      _event(
        _frame('roles-change', [
          {'type': 'changed', '_id': 'bot'},
        ]),
      ),
      isNull,
    );
  });
}
