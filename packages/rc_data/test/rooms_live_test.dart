/// Operacje na pokojach i preferencje przez [SyncedAccount] alice na żywym serwerze
/// (prawdziwe `DioRestApi` + `DdpRealtime`, baza w pamięci). Bob działa przez REST.
///
/// `RC_URL=http://127.0.0.1:3000 RC_TEST_PASSWORD=… dart test -t live test/rooms_live_test.dart`,
/// opcjonalnie `RC_USER` i `RC_USER2`. Bez zmiennych test jest pomijany.
///
/// Pokoje `f4-pokoje-data-…` są usuwane na końcu, także po błędzie. Zmienione preferencje i
/// opis statusu alice wracają do wartości sprzed testu.
@Tags(['live'])
@Timeout(Duration(minutes: 3))
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_data/rc_data.dart';
import 'package:rc_realtime/rc_realtime.dart';
import 'package:rc_rest/rc_rest.dart';
import 'package:test/test.dart';

final _env = Platform.environment;
final _url = _env['RC_URL'];
final _password = _env['RC_TEST_PASSWORD'];
final _user1 = _env['RC_USER'] ?? 'alice';
final _user2 = _env['RC_USER2'] ?? 'bob';

const _wait = Duration(seconds: 30);

void main() {
  final skip = _url == null || _password == null
      ? 'Brak RC_URL albo RC_TEST_PASSWORD'
      : null;

  group('live pokoje i preferencje', skip: skip, () {
    final serverApi = DioServerApi();
    late ServerSettings settings;
    Session? aliceSession;
    Session? bobSession;
    late DioRestApi aliceRest;
    late DioRestApi bobRest;
    final rooms = <String>{};
    late SyncedAccount account;
    DdpRealtime? realtime;
    final errors = <String>[];

    setUpAll(() async {
      final baseUrl = (await serverApi.discover(_url!)).baseUrl;
      settings = await serverApi.publicSettings(baseUrl);
      aliceSession = await serverApi.login(
        baseUrl,
        user: _user1,
        password: _password!,
      );
      aliceRest = DioRestApi(aliceSession!);
      bobSession = await serverApi.login(
        baseUrl,
        user: _user2,
        password: _password!,
      );
      bobRest = DioRestApi(bobSession!);
      realtime = DdpRealtime(aliceSession!);
      account = SyncedAccount(
        session: aliceSession!,
        rest: aliceRest,
        realtime: realtime!,
        settings: settings,
        executor: NativeDatabase.memory(),
        onError: (error, stackTrace) => errors.add('$error\n$stackTrace'),
      );
      final connected = realtime!.statusChanges.firstWhere(
        (s) => s == RealtimeStatus.connected,
      );
      await account.start();
      await connected.timeout(_wait);
    });

    tearDownAll(() async {
      // Najlepszym wysiłkiem: błąd jednego kroku nie blokuje pozostałych.
      for (final rid in rooms) {
        for (final session in [aliceSession, bobSession]) {
          if (session == null) continue;
          try {
            await _raw(session, 'rooms.delete', {'roomId': rid});
            break;
          } on Object catch (_) {}
        }
      }
      if (aliceSession != null) {
        await account.close();
        await aliceRest.logout().catchError((Object _) {});
        aliceRest.close();
      }
      if (bobSession != null) {
        await bobRest.logout().catchError((Object _) {});
        bobRest.close();
      }
      serverApi.close();
    });

    String newName(String label) =>
        'f4-pokoje-data-$label-${newRcId().substring(0, 8).toLowerCase()}';

    Future<RoomEntry?> local(String rid) async {
      for (final entry in await account.rooms.watchRooms().first) {
        if (entry.rid == rid) return entry;
      }
      return null;
    }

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

    test(
      'preferencje: zmiana z innego urządzenia na żywo, zapis i przywrócenie',
      () async {
        final prefs = account.preferences;
        await prefs.refresh();
        final before = prefs.preferences;
        final original = {
          PreferenceKeys.sidebarSortby:
              before.raw[PreferenceKeys.sidebarSortby] ?? 'activity',
          PreferenceKeys.sidebarGroupByType:
              before.raw[PreferenceKeys.sidebarGroupByType] ?? true,
        };
        addTearDown(() => aliceRest.setPreferences(original));
        final other = before.sortBy == RoomSortBy.alphabetical
            ? RoomSortBy.activity
            : RoomSortBy.alphabetical;

        // Inne urządzenie: zdarzenie userData z DDP.
        await aliceRest.setPreferences({
          PreferenceKeys.sidebarSortby: other.name,
        });
        await _eventually(
          'preferencja z userData',
          () async => prefs.preferences.sortBy == other
              ? null
              : '${prefs.preferences.sortBy}',
        );

        await prefs.updatePreferences({
          PreferenceKeys.sidebarGroupByType: !before.groupByType,
        });
        expect(prefs.preferences.groupByType, !before.groupByType);
        final me = await aliceRest.me();
        final server = UserPreferences(
          (me.settings['preferences'] as Json?) ?? const {},
        );
        expect(server.groupByType, !before.groupByType);
        expect(server.sortBy, other);

        await prefs.updatePreferences(original);
        expect(prefs.preferences.sortBy, before.sortBy);
        expect(prefs.preferences.groupByType, before.groupByType);
      },
    );

    test('opis statusu: zapis i zmiana z innego urządzenia', () async {
      final prefs = account.preferences;
      final before = prefs.status;
      addTearDown(
        () => aliceRest.setStatus(UserPresence.online, text: before.text),
      );
      await prefs.setStatus(UserPresence.online, text: 'f4 test');
      expect(prefs.status.text, 'f4 test');
      expect((await aliceRest.me()).statusText, 'f4 test');
      await aliceRest.setStatus(UserPresence.online, text: 'f4 z innego');
      await _eventually(
        'opis statusu z userData',
        () async =>
            prefs.status.text == 'f4 z innego' ? null : prefs.status.text,
      );
    });

    test(
      'własny pokój: ulubiony, ukryj, otwórz, nieprzeczytany, opuść',
      () async {
        final ops = account.roomOperations;
        final rid = await ops.create(
          CreateRoomRequest(
            name: newName('p'),
            private: true,
            members: [_user2],
          ),
        );
        rooms.add(rid);
        await _eventually(
          'nowy pokój na liście',
          () async => await local(rid) == null ? 'brak' : null,
        );

        // Zdarzenie poprzedniej operacji bywa w drodze i na chwilę wygrywa z nową zmianą.
        Future<void> becomes(String what, bool Function(RoomEntry?) ok) =>
            _eventually(
              what,
              () async => ok(await local(rid)) ? null : 'jeszcze nie',
            );

        await account.rooms.setFavorite(rid, favorite: true);
        await becomes('ulubiony', (e) => e!.subscription.favorite);
        expect((await aliceRest.subscription(rid))!.favorite, isTrue);

        await account.rooms.hide(rid);
        await becomes('ukryty', (e) => e == null);
        expect((await aliceRest.subscription(rid))!.open, isFalse);
        await ops.reopen(rid);
        await becomes('otwarty', (e) => e != null);
        expect((await aliceRest.subscription(rid))!.open, isTrue);

        // Oznaczyć jako nieprzeczytany można tylko pokój z cudzą wiadomością.
        await bobRest.sendMessage(id: newRcId(), rid: rid, text: 'od boba');
        await account.rooms.markRead(rid);
        await account.rooms.markUnread(rid);
        await becomes('nieprzeczytany', (e) => e!.subscription.alert);
        await account.rooms.markRead(rid);
        await becomes('przeczytany', (e) => !e!.subscription.alert);

        await ops.saveNotifications(
          rid,
          const RoomNotificationSettings(
            disableNotifications: true,
            desktop: NotificationLevel.mentions,
          ),
        );
        final notifications = await ops.notificationSettings(rid);
        expect(notifications.disableNotifications, isTrue);
        expect(notifications.desktop, NotificationLevel.mentions);
        expect(
          (await aliceRest.subscription(rid))!.desktopNotifications,
          'mentions',
        );

        // Ostatni właściciel: błąd, pokój wraca na listę.
        expect(await codeOf(() => ops.leave(rid)), RoomErrorCodes.lastOwner);
        expect(await local(rid), isNotNull);

        final members = await ops.members(rid);
        expect(members.total, 2);
        final bob = members.members.firstWhere(
          (m) => m.user.username == _user2,
        );
        await ops.setRole(rid, bob.user.id, RoomRole.owner, granted: true);
        await ops.leave(rid);
        expect(await local(rid), isNull);
        expect(await aliceRest.subscription(rid), isNull);
        expect(errors, isEmpty);
      },
    );

    test('podgląd kanału bez członkostwa i dołączenie z hasłem', () async {
      final room = await bobRest.createRoom(
        CreateRoomRequest(name: newName('c')),
      );
      final rid = room.id;
      rooms.add(rid);
      await bobRest.sendMessage(id: newRcId(), rid: rid, text: 'podgląd f4');
      await bobRest.saveRoomSettings(
        rid,
        const RoomSettingsChange(joinCode: 'tajne-f4'),
      );
      final ops = account.roomOperations;
      final fetched = await ops.fetchRoom(rid);
      expect(fetched.joinCodeRequired, isTrue);
      final history = await ops.previewHistory(rid);
      expect(history.messages.map((m) => m.text), contains('podgląd f4'));
      expect(await local(rid), isNull);

      expect(
        await codeOf(() => ops.join(rid, joinCode: 'złe')),
        RoomErrorCodes.joinCodeInvalid,
      );
      await ops.join(rid, joinCode: 'tajne-f4');
      await _eventually(
        'kanał po dołączeniu na liście',
        () async => await local(rid) == null ? 'brak' : null,
      );
      expect(errors, isEmpty);
    });
  });
}

Future<void> _eventually(
  String what,
  Future<String?> Function() problem, {
  Duration timeout = _wait,
}) async {
  final deadline = DateTime.now().add(timeout);
  while (true) {
    final last = await problem();
    if (last == null) return;
    if (DateTime.now().isAfter(deadline)) {
      fail('$what po ${timeout.inSeconds} s: $last');
    }
    await Future<void>.delayed(const Duration(milliseconds: 200));
  }
}

/// POST na `api/v1/<endpoint>` (usuwanie pokoi testowych).
Future<Json> _raw(Session session, String endpoint, Json body) async {
  final http = HttpClient();
  try {
    final request = await http.postUrl(apiUri(session.baseUrl, endpoint));
    request.headers
      ..contentType = ContentType.json
      ..set('X-User-Id', session.userId)
      ..set('X-Auth-Token', session.authToken);
    request.write(jsonEncode(body));
    final response = await request.close();
    final text = await response.transform(utf8.decoder).join();
    final json = text.isEmpty
        ? const <String, Object?>{}
        : jsonDecode(text) as Json;
    if (response.statusCode >= 300 || json['success'] == false) {
      throw StateError('HTTP ${response.statusCode}: $endpoint');
    }
    return json;
  } finally {
    http.close(force: true);
  }
}
