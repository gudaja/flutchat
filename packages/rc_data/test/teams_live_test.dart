/// Zamiana kanału w zespół i z powrotem z innej sesji: stan pokoju u członka ([SyncedAccount]
/// alice na prawdziwym `DioRestApi` + `DdpRealtime`). Bob zamienia przez REST.
///
/// `RC_URL=http://127.0.0.1:3000 RC_TEST_PASSWORD=… dart test -t live test/teams_live_test.dart`,
/// opcjonalnie `RC_USER` i `RC_USER2`. Bez zmiennych test jest pomijany.
///
/// Pokój `f14t-…` jest usuwany na końcu, także po błędzie.
@Tags(['live'])
@Timeout(Duration(minutes: 2))
library;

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

/// Dłużej niż okno limitów serwera (60 s): konto jest wspólne z innymi testami na żywo, a po
/// limicie klient ponawia subskrypcję i pobiera listę dopiero w następnym oknie.
const _wait = Duration(seconds: 75);

void main() {
  final skip = _url == null || _password == null
      ? 'Brak RC_URL albo RC_TEST_PASSWORD'
      : null;

  group('live zamiana zespołu', skip: skip, () {
    final serverApi = DioServerApi();
    Session? aliceSession;
    Session? bobSession;
    late DioRestApi aliceRest;
    late DioRestApi bobRest;
    late SyncedAccount account;
    String? rid;
    final errors = <String>[];

    setUpAll(() async {
      final baseUrl = (await serverApi.discover(_url!)).baseUrl;
      final settings = await serverApi.publicSettings(baseUrl);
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
      final realtime = DdpRealtime(aliceSession!);
      account = SyncedAccount(
        session: aliceSession!,
        rest: aliceRest,
        realtime: realtime,
        settings: settings,
        executor: NativeDatabase.memory(),
        onError: (error, stackTrace) => errors.add('$error\n$stackTrace'),
      );
      final connected = realtime.statusChanges.firstWhere(
        (s) => s == RealtimeStatus.connected,
      );
      await account.start();
      await connected.timeout(_wait);
    });

    tearDownAll(() async {
      if (rid case final rid? when bobSession != null) {
        try {
          await _raw(bobSession!, 'rooms.delete', {'roomId': rid});
        } on Object catch (_) {}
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

    Future<Room?> local(String rid) async =>
        (await account.rooms.watchRoom(rid).first)?.room;

    test(
      'otwarty pokój: zamiana w zespół i z powrotem w kanał widoczna u członka',
      () async {
        final name = 'f14t-${newRcId().substring(0, 8).toLowerCase()}';
        final room = await bobRest.createRoom(
          CreateRoomRequest(name: name, members: [_user1]),
        );
        final id = rid = room.id;
        await _eventually(
          'nowy kanał na liście',
          () async => await local(id) == null ? 'brak' : null,
        );
        await account.messages.openRoom(id);

        // Serwer ogłasza zmianę pokoju po `setTeamMainById`.
        await bobRest.convertToTeam(id, RoomType.channel);
        await _eventually('zespół u członka', () async {
          final room = await local(id);
          return room?.teamMain ?? false ? null : '${room?.teamId}';
        });
        final teamId = (await local(id))!.teamId!;

        // `Rooms.unsetTeamId` bez zdarzenia; tylko wiadomość systemowa.
        await bobRest.convertTeamToChannel(teamId);
        await _eventually('kanał u członka', () async {
          final room = await local(id);
          return room != null && !room.teamMain && room.teamId == null
              ? null
              : 'teamMain ${room?.teamMain}, teamId ${room?.teamId}';
        });
        expect(errors, isEmpty);
      },
    );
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

/// POST na `api/v1/<endpoint>` (usuwanie pokoju testowego).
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
