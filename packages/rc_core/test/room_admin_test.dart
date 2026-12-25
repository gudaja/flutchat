import 'package:rc_core/rc_core.dart';
import 'package:test/test.dart';

void main() {
  group('RoomMember', () {
    test('z rooms.membersOrderedByRole: role, status, opis', () {
      final member = RoomMember.fromJson(const {
        '_id': 'u1',
        'username': 'alice',
        'name': 'Alicja',
        'status': 'busy',
        'statusText': 'Na spotkaniu',
        'subscription': {
          '_id': 's1',
          'roles': ['owner'],
        },
        'roles': ['owner', 'moderator'],
      });
      expect(member.id, 'u1');
      expect(member.user.username, 'alice');
      expect(member.status, UserPresence.busy);
      expect(member.statusText, 'Na spotkaniu');
      expect(member.roles, ['owner', 'moderator']);
      expect(member.hasRole(RoomRole.moderator), isTrue);
      expect(member.hasRole(RoomRole.leader), isFalse);
    });

    test(
      'role z subskrypcji, gdy brak pola roles; nieznany status offline',
      () {
        final member = RoomMember.fromJson(const {
          '_id': 'u2',
          'status': 'invisible',
          'statusText': '',
          'subscription': {
            'roles': ['leader'],
          },
        });
        expect(member.roles, ['leader']);
        expect(member.status, UserPresence.offline);
        expect(member.statusText, isNull);
      },
    );

    test('bez ról (im.members)', () {
      final member = RoomMember.fromJson(const {
        '_id': 'u3',
        'username': 'bob',
      });
      expect(member.roles, isEmpty);
      expect(member.copyWith(roles: ['owner']).hasRole(RoomRole.owner), isTrue);
    });
  });

  test('RoomFile z channels.files', () {
    final file = RoomFile.fromJson(const {
      '_id': 'f1',
      'name': 'obraz.png',
      'size': 1234,
      'type': 'image/png',
      'url': '/file-upload/f1/obraz.png',
      'uploadedAt': '2026-12-22T10:00:00.000Z',
      'userId': 'u1',
      'user': {'_id': 'u1', 'username': 'alice', 'name': 'Alicja'},
    });
    expect(file.isImage, isTrue);
    expect(file.size, 1234);
    expect(file.uploadedAt, DateTime.utc(2026, 12, 22, 10));
    expect(file.user?.username, 'alice');
    final bare = RoomFile.fromJson(const {'_id': 'f2', 'userId': 'u2'});
    expect(bare.name, '');
    expect(bare.user, const UserRef(id: 'u2'));
    expect(bare.isImage, isFalse);
  });

  test('RoomFile: rysunek CAD z typem image/ to nie obraz', () {
    for (final type in ['image/vnd.dwg', 'image/x-dwg', 'image/vnd.dxf']) {
      final file = RoomFile(id: 'f1', name: 'rzut', type: type);
      expect((file.isImage, file.isDrawing), (false, true), reason: type);
    }
    const photo = RoomFile(id: 'f2', name: 'a.png', type: 'image/png');
    expect((photo.isImage, photo.isDrawing), (true, false));
  });

  test('RoomFile: ścieżka względna zamiast pełnego adresu z Site_Url', () {
    // 9.1.2 zapisuje `url` z `Site_Url` z chwili wysyłki. Klient połączony pod innym
    // adresem (IP zamiast nazwy, inna nazwa za pośrednikiem) nie wysłałby tam tokenu.
    final file = RoomFile.fromJson(const {
      '_id': 'f1',
      'name': 'obraz.png',
      'path': '/file-upload/f1/obraz.png',
      'url': 'http://localhost:3100/file-upload/f1/obraz.png',
    });
    expect(file.url, '/file-upload/f1/obraz.png');
    expect(
      RoomFile.fromJson(const {
        '_id': 'f2',
        'url': 'http://localhost:3100/file-upload/f2/a.txt',
      }).url,
      'http://localhost:3100/file-upload/f2/a.txt',
    );
    // Ścieżka spoza `/` (np. `//obcy.host/…`) nie zastępuje adresu.
    expect(
      RoomFile.fromJson(const {
        '_id': 'f3',
        'path': '//obcy.host/x',
        'url': 'http://localhost:3100/file-upload/f3/a.txt',
      }).url,
      'http://localhost:3100/file-upload/f3/a.txt',
    );
  });

  test('RoomSettingsChange: tylko zmienione pola, typ jako c/p', () {
    expect(const RoomSettingsChange().isEmpty, isTrue);
    expect(
      const RoomSettingsChange(
        topic: '',
        private: true,
        readOnly: false,
      ).toJson(),
      {'roomTopic': '', 'readOnly': false, 'roomType': 'p'},
    );
    expect(const RoomSettingsChange(name: 'nowa', private: false).toJson(), {
      'roomName': 'nowa',
      'roomType': 'c',
    });
  });

  group('RoomNotificationSettings', () {
    test('wartości żądania to napisy', () {
      const settings = RoomNotificationSettings(
        disableNotifications: true,
        desktop: NotificationLevel.mentions,
        sound: 'chime',
      );
      expect(settings.toJson(), {
        'disableNotifications': '1',
        'muteGroupMentions': '0',
        'hideUnreadStatus': '0',
        'hideMentionStatus': '0',
        'desktopNotifications': 'mentions',
        'mobilePushNotifications': 'default',
        'emailNotifications': 'default',
        'audioNotificationValue': 'chime',
      });
    });

    test('z subskrypcji i z powrotem; default usuwa pole', () {
      const sub = Subscription(
        id: 's',
        rid: 'r',
        type: RoomType.channel,
        disableNotifications: true,
        muteGroupMentions: true,
        desktopNotifications: 'nothing',
        mobilePushNotifications: 'all',
        audioNotificationValue: 'default',
      );
      final settings = RoomNotificationSettings.of(sub);
      expect(settings.desktop, NotificationLevel.nothing);
      expect(settings.mobile, NotificationLevel.all);
      expect(settings.email, NotificationLevel.byDefault);
      expect(settings.sound, isNull);
      final changed = settings
          .copyWith(desktop: NotificationLevel.byDefault, sound: () => 'beep')
          .applyTo(sub);
      expect(changed.desktopNotifications, isNull);
      expect(changed.mobilePushNotifications, 'all');
      expect(changed.audioNotificationValue, 'beep');
      expect(changed.muteGroupMentions, isTrue);
    });

    test('nieznany poziom to byDefault', () {
      expect(NotificationLevel.parse('zzz'), NotificationLevel.byDefault);
      expect(NotificationLevel.parse(null), NotificationLevel.byDefault);
    });
  });

  test('Subscription i Room: nowe pola z JSON', () {
    final sub = Subscription.fromJson({
      '_id': 's',
      'rid': 'r',
      't': 'p',
      'muteGroupMentions': true,
      'desktopNotifications': 'mentions',
      'mobilePushNotifications': 'nothing',
      'emailNotifications': 'all',
      'audioNotificationValue': 'chime',
    });
    expect(sub.muteGroupMentions, isTrue);
    expect(sub.desktopNotifications, 'mentions');
    expect(sub.mobilePushNotifications, 'nothing');
    expect(sub.emailNotifications, 'all');
    expect(sub.audioNotificationValue, 'chime');
    final room = Room.fromJson({
      '_id': 'r',
      't': 'c',
      'joinCodeRequired': true,
    });
    expect(room.joinCodeRequired, isTrue);
    expect(Room.fromJson({'_id': 'r', 't': 'c'}).joinCodeRequired, isFalse);
  });

  test('MemberStatusFilter', () {
    expect(MemberStatusFilter.all.statuses, isEmpty);
    expect(MemberStatusFilter.online.statuses, ['online', 'away', 'busy']);
  });

  test('RoomRole z id', () {
    expect(RoomRole.fromId('moderator'), RoomRole.moderator);
    expect(RoomRole.fromId('admin'), isNull);
  });
}
