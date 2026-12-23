import 'package:rc_core/rc_core.dart';
import 'package:test/test.dart';

void main() {
  test('domyślny widok i pola sortowania jak w browseChannels', () {
    expect(DirectoryType.parse('users'), DirectoryType.users);
    expect(DirectoryType.parse('x'), DirectoryType.channels);
    expect(DirectoryType.users.sortFields, contains(DirectorySortField.email));
    expect(
      DirectoryType.channels.sortFields,
      isNot(contains(DirectorySortField.email)),
    );
    expect(
      DirectoryType.teams.sortFields,
      contains(DirectorySortField.lastMessage),
    );
  });

  test('parametr sort', () {
    expect(DirectorySort.byName.query, '{"name":1}');
    expect(
      const DirectorySort(DirectorySortField.createdAt).reversed.query,
      '{"createdAt":-1}',
    );
  });

  test('użytkownik z adresami tylko z uprawnieniem', () {
    final user = DirectoryUser.fromJson(const {
      '_id': 'u1',
      'createdAt': '2026-12-23T01:08:58.981Z',
      'username': 'anna',
      'emails': [
        {'address': 'a@example.com', 'verified': true},
      ],
      'name': 'Anna',
      'avatarETag': 'e1',
    });
    expect(user.emails, ['a@example.com']);
    expect(user.createdAt, DateTime.utc(2026, 12, 23, 1, 8, 58, 981));
    expect(DirectoryUser.fromJson(const {'_id': 'u2'}).emails, isEmpty);
  });

  test('kanał i zespół', () {
    final channel = DirectoryRoom.fromJson(const {
      '_id': 'r1',
      'fname': 'Kanał',
      'name': 'kanal',
      't': 'c',
      'usersCount': 3,
      'ts': '2026-12-23T01:08:59.054Z',
      'default': true,
      'lastMessage': {'ts': '2026-12-23T02:00:00.000Z'},
      'belongsTo': 'zespol',
    });
    expect(channel.title, 'Kanał');
    expect(channel.type, RoomType.channel);
    expect(channel.isDefault, isTrue);
    expect(channel.lastMessageAt, DateTime.utc(2026, 12, 23, 2));
    expect(channel.belongsTo, 'zespol');

    final team = DirectoryRoom.fromJson(const {
      '_id': 'r2',
      'name': 'zespol',
      't': 'p',
      'teamId': 't1',
      'teamMain': true,
      'roomsCount': 4,
    });
    expect(team.teamMain, isTrue);
    expect(team.roomsCount, 4);
    expect(team.title, 'zespol');
  });
}
