@Tags(['live'])
@Timeout(Duration(minutes: 3))
library;

import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_rest/rc_rest.dart';
import 'package:test/test.dart';

/// Pokoje, członkowie, role, ustawienia, pliki i powiadomienia na żywym serwerze. Zmienne jak
/// w `live_test.dart`: `RC_URL`, `RC_TEST_PASSWORD`, opcjonalnie `RC_USER` i `RC_USER2`.
///
/// Alice zakłada własny kanał `f4-pokoje-rest-…` z bobem. Testy idą po kolei na tym samym
/// kanale. Kanał jest usuwany na końcu, także po błędzie.
void main() {
  final env = Platform.environment;
  final url = env['RC_URL'];
  final password = env['RC_TEST_PASSWORD'];
  final user1 = env['RC_USER'] ?? 'alice';
  final user2 = env['RC_USER2'] ?? 'bob';
  final skip = url == null || password == null
      ? 'Brak RC_URL albo RC_TEST_PASSWORD'
      : null;

  group('live pokoje', skip: skip, () {
    final server = DioServerApi();
    DioRestApi? alice;
    DioRestApi? bob;
    final created = <String>[];
    late String rid;
    late String name;
    late String bobId;

    setUpAll(() async {
      final baseUrl = (await server.discover(url!)).baseUrl;
      alice = DioRestApi(
        await server.login(baseUrl, user: user1, password: password!),
      );
      bob = DioRestApi(
        await server.login(baseUrl, user: user2, password: password),
      );
      bobId = bob!.session.userId;
      name = 'f4-pokoje-rest-${newRcId().substring(0, 8).toLowerCase()}';
      final room = await alice!.createRoom(
        CreateRoomRequest(name: name, members: [user2], topic: 'Temat'),
      );
      created.add(room.id);
      rid = room.id;
    });

    tearDownAll(() async {
      // Najlepszym wysiłkiem: błąd jednego kroku nie blokuje pozostałych.
      for (final id in created) {
        await _raw(alice!.session, 'rooms.delete', {
          'roomId': id,
        }).catchError((Object _) => const <String, Object?>{});
      }
      await alice?.logout().catchError((Object _) {});
      await bob?.logout().catchError((Object _) {});
      alice?.close();
      bob?.close();
      server.close();
    });

    Future<String?> codeOf(Future<void> Function() action) async {
      try {
        await action();
        return null;
      } on RcApiException catch (e) {
        return e.code;
      } on RcForbiddenException catch (e) {
        return e.code;
      }
    }

    test('utworzenie, sprawdzenie nazwy, zła i zajęta nazwa', () async {
      final room = await alice!.room(rid);
      expect(room.type, RoomType.channel);
      expect(room.topic, 'Temat');
      expect(await alice!.roomNameExists(name), isTrue);
      expect(await alice!.roomNameExists('$name-nie'), isFalse);
      expect(
        await codeOf(() => alice!.createRoom(CreateRoomRequest(name: name))),
        RoomErrorCodes.duplicateName,
      );
      expect(
        await codeOf(
          () => alice!.createRoom(const CreateRoomRequest(name: 'zła nazwa')),
        ),
        RoomErrorCodes.invalidName,
      );
    });

    test('grupa prywatna tylko do odczytu z broadcast', () async {
      final group = await alice!.createRoom(
        CreateRoomRequest(
          name: '$name-p',
          private: true,
          broadcast: true,
          members: [user2],
        ),
      );
      created.add(group.id);
      expect(group.type, RoomType.privateGroup);
      final room = await alice!.room(group.id);
      expect(room.readOnly, isTrue, reason: 'broadcast wymusza readOnly');
      expect(room.broadcast, isTrue);
      final page = await alice!.roomMembers(group.id, RoomType.privateGroup);
      expect(page.total, 2);
    });

    test('członkowie: właściciel pierwszy, filtr i status[]', () async {
      final all = await alice!.roomMembers(rid, RoomType.channel);
      expect(all.total, 2);
      expect(all.members.first.user.username, user1);
      expect(all.members.first.roles, contains('owner'));
      final filtered = await alice!.roomMembers(
        rid,
        RoomType.channel,
        filter: user2.substring(0, 2),
      );
      expect(filtered.members.map((m) => m.user.username), [user2]);
      final anyStatus = await alice!.roomMembers(
        rid,
        RoomType.channel,
        statuses: const ['online', 'away', 'busy', 'offline'],
      );
      expect(anyStatus.total, 2);
      final none = await alice!.roomMembers(
        rid,
        RoomType.channel,
        statuses: const ['nie-ma-takiego'],
      );
      expect(none.total, 0, reason: 'status[] trafia do serwera');
      final paged = await alice!.roomMembers(
        rid,
        RoomType.channel,
        offset: 1,
        count: 1,
      );
      expect(paged.total, 2);
      expect(paged.members.single.user.username, user2);
    });

    test('role: nadanie, powtórka, odebranie', () async {
      Future<List<String>> bobRoles() async => (await alice!.roomMembers(
        rid,
        RoomType.channel,
        filter: user2,
      )).members.single.roles;
      for (final role in RoomRole.values) {
        await alice!.setRoomRole(
          rid,
          RoomType.channel,
          bobId,
          role,
          granted: true,
        );
      }
      expect(await bobRoles(), containsAll(['owner', 'moderator', 'leader']));
      expect(
        await codeOf(
          () => alice!.setRoomRole(
            rid,
            RoomType.channel,
            bobId,
            RoomRole.owner,
            granted: true,
          ),
        ),
        RoomErrorCodes.alreadyOwner,
      );
      for (final role in RoomRole.values) {
        await alice!.setRoomRole(
          rid,
          RoomType.channel,
          bobId,
          role,
          granted: false,
        );
      }
      expect(await bobRoles(), isEmpty);
    });

    test('ustawienia: zapis i odmowa dla nie-właściciela', () async {
      await alice!.saveRoomSettings(
        rid,
        const RoomSettingsChange(
          topic: 'Nowy temat',
          announcement: 'Ogłoszenie',
          description: 'Opis',
        ),
      );
      final room = await bob!.room(rid);
      expect(room.topic, 'Nowy temat');
      expect(room.announcement, 'Ogłoszenie');
      expect(room.description, 'Opis');
      expect(
        await codeOf(
          () => bob!.saveRoomSettings(
            rid,
            const RoomSettingsChange(topic: 'bob'),
          ),
        ),
        RoomErrorCodes.actionNotAllowed,
      );
      expect((await alice!.room(rid)).topic, 'Nowy temat');
    });

    test('lista: ukryj, otwórz, ulubiony i powiadomienia', () async {
      await bob!.hideRoom(rid);
      expect((await bob!.subscription(rid))!.open, isFalse);
      expect(
        await codeOf(() => bob!.hideRoom(rid)),
        RoomErrorCodes.alreadyHidden,
      );
      await bob!.openRoom(rid);
      await bob!.openRoom(rid);
      expect((await bob!.subscription(rid))!.open, isTrue);
      await bob!.setFavorite(rid, favorite: true);
      expect((await bob!.subscription(rid))!.favorite, isTrue);
      await bob!.setFavorite(rid, favorite: false);

      await bob!.saveRoomNotifications(
        rid,
        const RoomNotificationSettings(
          disableNotifications: true,
          hideUnreadStatus: true,
          desktop: NotificationLevel.mentions,
          mobile: NotificationLevel.nothing,
          email: NotificationLevel.nothing,
          sound: 'none',
        ),
      );
      final changed = (await bob!.subscription(rid))!;
      expect(changed.disableNotifications, isTrue);
      expect(changed.hideUnreadStatus, isTrue);
      expect(changed.desktopNotifications, 'mentions');
      expect(changed.mobilePushNotifications, 'nothing');
      expect(changed.emailNotifications, 'nothing');
      expect(changed.audioNotificationValue, 'none');
      expect(
        RoomNotificationSettings.of(changed).desktop,
        NotificationLevel.mentions,
      );
      await bob!.saveRoomNotifications(rid, const RoomNotificationSettings());
      final reset = (await bob!.subscription(rid))!;
      expect(reset.disableNotifications, isFalse);
      expect(reset.desktopNotifications, isNull);
      expect(reset.emailNotifications, isNull);
    });

    test('wyrzucenie, podgląd bez członkostwa i dołączenie z hasłem', () async {
      await alice!.kickFromRoom(rid, RoomType.channel, bobId);
      expect(await bob!.subscription(rid), isNull);
      await alice!.saveRoomSettings(
        rid,
        const RoomSettingsChange(joinCode: 'tajne-haslo'),
      );
      final room = await bob!.room(rid);
      expect(room.joinCodeRequired, isTrue);
      final preview = await bob!.history(rid, count: 5);
      expect(preview.messages, isNotEmpty, reason: 'historia bez członkostwa');
      expect(
        await codeOf(() => bob!.joinRoom(rid)),
        RoomErrorCodes.joinCodeRequired,
      );
      expect(
        await codeOf(() => bob!.joinRoom(rid, joinCode: 'złe')),
        RoomErrorCodes.joinCodeInvalid,
      );
      await bob!.joinRoom(rid, joinCode: 'tajne-haslo');
      expect(await bob!.subscription(rid), isNotNull);
      await alice!.saveRoomSettings(
        rid,
        const RoomSettingsChange(joinCode: ''),
      );
      expect((await bob!.room(rid)).joinCodeRequired, isFalse);
      await alice!.kickFromRoom(rid, RoomType.channel, bobId);
      await alice!.inviteToRoom(rid, RoomType.channel, bobId);
      expect(await bob!.subscription(rid), isNotNull);
    });

    test('pliki: od najnowszego, rodzaj i nazwa', () async {
      final png = base64.decode(_onePixelPng);
      final text = utf8.encode('notatka f4');
      for (final (fileName, bytes) in [
        ('obraz.png', png),
        ('notatka.txt', text),
      ]) {
        final uploaded = await alice!.uploadMedia(
          rid,
          fileName: fileName,
          length: bytes.length,
          read: () => Stream.value(bytes),
        );
        await alice!.confirmMedia(rid, uploaded.id);
      }
      final all = await bob!.roomFiles(rid, RoomType.channel);
      expect(all.total, 2);
      expect(all.files.map((f) => f.name), ['notatka.txt', 'obraz.png']);
      expect(all.files.last.isImage, isTrue);
      expect(all.files.first.user?.username, user1);
      final images = await bob!.roomFiles(
        rid,
        RoomType.channel,
        typeGroup: RoomFileType.image.typeGroup,
      );
      expect(images.files.map((f) => f.name), ['obraz.png']);
      final named = await bob!.roomFiles(rid, RoomType.channel, name: 'notat');
      expect(named.files.map((f) => f.name), ['notatka.txt']);
      final paged = await bob!.roomFiles(
        rid,
        RoomType.channel,
        offset: 1,
        count: 1,
      );
      expect(paged.total, 2);
      expect(paged.files.single.name, 'obraz.png');
    });

    test('opuszczenie: ostatni właściciel dostaje czytelny kod', () async {
      expect(
        await codeOf(() => alice!.leaveRoom(rid)),
        RoomErrorCodes.lastOwner,
      );
      await bob!.leaveRoom(rid);
      expect(await bob!.subscription(rid), isNull);
      expect(await alice!.subscription(rid), isNotNull);
    });
  });
}

/// PNG 1×1.
const _onePixelPng =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==';

/// Żądanie poza [RcRestApi] (usuwanie pokoi testowych).
Future<Json> _raw(Session session, String endpoint, Json body) async {
  final response = await Dio().postUri<String>(
    apiUri(session.baseUrl, endpoint),
    data: jsonEncode(body),
    options: Options(
      responseType: ResponseType.plain,
      headers: {
        'content-type': 'application/json',
        'X-User-Id': session.userId,
        'X-Auth-Token': session.authToken,
      },
    ),
  );
  return jsonDecode(response.data!) as Json;
}
