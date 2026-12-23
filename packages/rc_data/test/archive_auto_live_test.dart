/// Automat archiwum (ARC-07) na żywym, jednorazowym serwerze.
///
/// Test włącza na czas próby `RetentionPolicy_Enabled` z zadaniem co minutę, ale bez objęcia
/// rodzajów pokoi (`RetentionPolicy_AppliesTo*` zostają wyłączone): serwer czyści wtedy tylko
/// pokoje z własną polityką, czyli pokoje testu. Na koniec przywraca ustawienia i usuwa
/// konto i pokoje.
///
/// `RC_AUTO_URL=… RC_AUTO_PASSWORD=… dart test -t live test/archive_auto_live_test.dart`,
/// opcjonalnie `RC_AUTO_ADMIN` (domyślnie `rcadmin`).
@Tags(['live'])
@Timeout(Duration(minutes: 9))
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_data/rc_data.dart';
import 'package:rc_data/src/local_store.dart' show decodeMessage;
import 'package:rc_realtime/rc_realtime.dart';
import 'package:rc_rest/rc_rest.dart';
import 'package:test/test.dart';

import 'support/live_support.dart';

final _env = Platform.environment;
final _url = _env['RC_AUTO_URL'];
final _password = _env['RC_AUTO_PASSWORD'];
final _admin = _env['RC_AUTO_ADMIN'] ?? 'rcadmin';

/// Tempo jak w aplikacji, tylko krótsze przerwy.
const _config = SyncConfig(
  archiveRequestDelay: Duration(milliseconds: 300),
  archiveRateLimitWait: Duration(seconds: 5),
  backgroundSyncRequests: 100,
);

/// Liczy żądania historii i uzgadniania z pokojem.
class _PerRoom extends CountingRest {
  _PerRoom(super.inner);

  final perRoom = <String>[];

  int of(String rid) => perRoom.where((c) => c.endsWith(' $rid')).length;

  @override
  Future<HistoryPage> history(
    String rid, {
    int count = 50,
    String? older,
    String? newer,
    String? aroundId,
  }) {
    perRoom.add('history $rid');
    return super.history(
      rid,
      count: count,
      older: older,
      newer: newer,
      aroundId: aroundId,
    );
  }

  @override
  Future<MessageChangesPage> updatedMessages(
    String rid, {
    required String cursor,
    int count = 100,
  }) {
    perRoom.add('updatedMessages $rid');
    return super.updatedMessages(rid, cursor: cursor, count: count);
  }
}

/// Konto z bazą w pliku (przeżywa „wyłączenie aplikacji”) i DDP przez pośrednika.
class _App {
  _App._(this.account, this.rest, this.proxy, this.realtime);

  static Future<_App> open(
    Session session,
    RcRestApi rest,
    ServerSettings settings,
    File file,
  ) async {
    final proxy = await LiveProxy.start(session.baseUrl);
    final realtime = DdpRealtime(session.copyWith(baseUrl: proxy.uri));
    final counting = _PerRoom(rest);
    final errors = <String>[];
    final account = SyncedAccount(
      session: session,
      rest: counting,
      realtime: realtime,
      settings: settings,
      executor: NativeDatabase(file),
      config: _config,
      onError: (error, stackTrace) => errors.add('$error'),
    );
    return _App._(account, counting, proxy, realtime)..errors = errors;
  }

  final SyncedAccount account;
  final _PerRoom rest;
  final LiveProxy proxy;
  final DdpRealtime realtime;
  late List<String> errors;

  Future<void> start() async {
    await account.start();
    await realtime.statusChanges
        .firstWhere((s) => s == RealtimeStatus.connected)
        .timeout(liveWait);
  }

  Future<Message?> local(String id) async {
    final db = account.database;
    final row = await (db.select(
      db.messages,
    )..where((m) => m.id.equals(id))).getSingleOrNull();
    return row == null ? null : decodeMessage(row);
  }

  Future<int> stored(String rid) async {
    final db = account.database;
    return (await (db.select(
      db.messages,
    )..where((m) => m.rid.equals(rid))).get()).length;
  }

  Future<ArchiveDownloadProgress> progress() =>
      account.archive.watchDownload().first;

  Future<void> close() async {
    await account.close();
    await proxy.close();
  }
}

/// `api/v1/<endpoint>`, także ze ścieżką (`settings/<id>`).
Uri _api(Session session, String endpoint) => session.baseUrl.replace(
  pathSegments: [
    ...session.baseUrl.pathSegments.where((s) => s.isNotEmpty),
    'api',
    'v1',
    ...endpoint.split('/'),
  ],
);

/// Zapis ustawienia serwera (administrator, potwierdzenie hasłem jak w kliencie web).
Future<void> _setSetting(Session session, String id, Object? value) async {
  final http = HttpClient();
  try {
    final request = await http.postUrl(_api(session, 'settings/$id'));
    request.headers
      ..contentType = ContentType.json
      ..set('X-User-Id', session.userId)
      ..set('X-Auth-Token', session.authToken)
      ..set('x-2fa-method', 'password')
      ..set('x-2fa-code', sha256Hex(_password!));
    request.write(jsonEncode({'value': value}));
    final response = await request.close();
    await response.drain<void>();
    if (response.statusCode >= 300) {
      throw HttpError(response.statusCode, 'settings/$id');
    }
  } finally {
    http.close(force: true);
  }
}

/// GET na `api/v1/<endpoint>`.
Future<Json> rawGet(Session session, String endpoint) async {
  final http = HttpClient();
  try {
    final request = await http.getUrl(_api(session, endpoint));
    request.headers
      ..set('X-User-Id', session.userId)
      ..set('X-Auth-Token', session.authToken);
    final response = await request.close();
    final json =
        jsonDecode(await response.transform(utf8.decoder).join()) as Json;
    if (response.statusCode >= 300) {
      throw HttpError(response.statusCode, endpoint);
    }
    return json;
  } finally {
    http.close(force: true);
  }
}

void main() {
  final skip = _url == null || _password == null
      ? 'Brak RC_AUTO_URL albo RC_AUTO_PASSWORD'
      : null;

  test(
    'włączenie bez „Pobierz”, nowe pokoje, wiadomości przy zamkniętej '
    'aplikacji, wyłączony pokój, brak sieci, restart w trakcie i '
    'czyszczenie po terminie',
    skip: skip,
    () async {
      final serverApi = DioServerApi();
      final random = Random.secure();
      String token(int n) =>
          List.generate(n, (_) => random.nextInt(36).toRadixString(36)).join();
      final run = token(6);
      final base = (await serverApi.discover(_url!)).baseUrl;
      final admin = await serverApi.login(
        base,
        user: _admin,
        password: _password!,
      );
      final bob = DioRestApi(admin);
      final dir = await Directory.systemTemp.createTemp('rc_auto_live');
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
      final file = File('${dir.path}/konto.sqlite');
      final groups = <String>{};
      String? userId;
      final saved = <String, Object?>{};
      _App? app;

      Future<void> setting(String id, Object? value) async {
        if (!saved.containsKey(id)) {
          final json = await rawGet(admin, 'settings/$id');
          saved[id] = json['value'];
        }
        await _setSetting(admin, id, value);
      }

      addTearDown(() async {
        await app?.close();
        for (final rid in groups) {
          for (final endpoint in ['groups.delete', 'im.delete']) {
            try {
              await rawPost(admin, endpoint, {'roomId': rid});
              break;
            } on Object {
              // Inny rodzaj pokoju albo już usunięty.
            }
          }
        }
        if (userId case final id?) {
          await rawPost(admin, 'users.delete', {
            'userId': id,
            'confirmRelinquish': true,
          }).catchError((Object _) => const <String, Object?>{});
        }
        for (final MapEntry(:key, :value) in saved.entries) {
          await _setSetting(admin, key, value);
        }
        bob.close();
        serverApi.close();
        driftRuntimeOptions.dontWarnAboutMultipleDatabases = false;
        await dir.delete(recursive: true);
      });

      // Czyszczenie po terminie tylko w pokojach z własną polityką (patrz opis pliku).
      await setting('RetentionPolicy_Enabled', true);
      await setting('RetentionPolicy_Advanced_Precision', true);
      await setting('RetentionPolicy_Advanced_Precision_Cron', '* * * * *');

      final username = 'f26-auto-$run';
      final password = 'Pw-${token(16)}';
      final created = await rawPost(admin, 'users.create', {
        'username': username,
        'name': 'Automat $run',
        'email': '$username@example.com',
        'password': password,
        'verified': true,
      });
      userId = (created['user']! as Json)['_id']! as String;
      final user = await serverApi.login(
        base,
        user: username,
        password: password,
      );
      final rest = DioRestApi(user);
      addTearDown(rest.close);
      final settings = await serverApi.publicSettings(base);

      Future<String> group(String label) async {
        final json = await rawPost(admin, 'groups.create', {
          'name': 'f26-auto-$run-$label',
          'members': [username],
        });
        final rid = (json['group']! as Json)['_id']! as String;
        groups.add(rid);
        return rid;
      }

      Future<Message> send(String rid, String text) =>
          bob.sendMessage(id: newRcId(), rid: rid, text: text);

      final watch = Stopwatch()..start();
      void log(String step) =>
          // ignore: avoid_print
          print('ARC-07 na żywo ${watch.elapsed}: $step');

      // Historia sprzed włączenia: grupa z 3 stronami i grupa z wątkiem.
      final g1 = await group('stara');
      final old = [for (var i = 0; i < 230; i++) await send(g1, 'g1 $i')];
      final g2 = await group('watek');
      final parent = await send(g2, 'rodzic');
      for (var i = 0; i < 5; i++) {
        await bob.sendMessage(
          id: newRcId(),
          rid: g2,
          text: 'odp $i',
          threadId: parent.id,
        );
      }
      log('pokoje gotowe');

      Future<void> all(String what, _App app, Map<String, int> expected) =>
          eventually(what, () async {
            final progress = await app.progress();
            for (final MapEntry(key: rid, value: count) in expected.entries) {
              final stored = await app.stored(rid);
              if (stored < count) return '$rid: $stored z $count, $progress';
            }
            return null;
          }, timeout: const Duration(minutes: 2));

      // 1. Samo włączenie, bez „Pobierz”.
      app = await _App.open(user, rest, settings, file);
      await app.account.archive.setEnabled(enabled: true);
      await app.start();
      await all('pobranie po włączeniu', app, {g1: 230, g2: 6});
      expect((await app.progress()).rooms.keys, containsAll([g1, g2]));
      log('włączenie pobrało pokoje');

      // 2. Nowy pokój i nowa rozmowa bezpośrednia.
      final g3 = await group('nowa');
      await send(g3, 'w nowej');
      final dm = await app.account.rooms.openDirectMessage([_admin]);
      groups.add(dm);
      await send(dm, 'w rozmowie');
      await all('nowe pokoje', app, {g3: 1, dm: 1});
      log('nowy pokój i rozmowa bezpośrednia');

      // 3. Wiadomości i pokój przy zamkniętej aplikacji.
      await app.close();
      app = null;
      final closed = await send(g1, 'przy zamkniętej');
      final g4 = await group('dodana-bez-aplikacji');
      await send(g4, 'w dodanej');
      app = await _App.open(user, rest, settings, file);
      await app.start();
      await eventually(
        'wiadomość przy zamkniętej',
        () async => await app!.local(closed.id) == null ? 'brak' : null,
      );
      await all('pokój dodany bez aplikacji', app, {g4: 1});
      log('po starcie są wiadomości wysłane przy zamkniętej');

      // 4. Wyłączony pokój nie jest pobierany ani uzgadniany.
      await app.account.archive.setRoomExcluded(g3, excluded: true);
      final g3Calls = app.rest.of(g3);
      final skipped = await send(g3, 'po wyłączeniu');
      app.proxy.cut();
      await Future<void>.delayed(const Duration(seconds: 1));
      app.proxy.restore();
      app.realtime.reconnectNow();
      await app.account.whenIdle();
      expect(app.rest.of(g3), g3Calls);
      expect(await app.local(skipped.id), isNull);
      expect((await app.progress()).rooms.keys, isNot(contains(g3)));
      log('wyłączony pokój pominięty');

      // 5. Brak sieci: wiadomość z przerwy trafia po połączeniu.
      app.proxy.cut();
      await app.realtime.statusChanges
          .firstWhere((s) => s != RealtimeStatus.connected)
          .timeout(liveWait);
      final offline = await send(g2, 'bez sieci');
      app.proxy.restore();
      app.realtime.reconnectNow();
      await eventually(
        'wiadomość z przerwy w sieci',
        () async => await app!.local(offline.id) == null ? 'brak' : null,
      );
      log('wiadomość z przerwy w sieci');

      // 6. Restart w trakcie pobierania dużego pokoju (historia powstaje przy zamkniętej
      // aplikacji, inaczej pokój jest objęty od razu, a nowe wiadomości zbiera uzgadnianie).
      await app.close();
      app = null;
      final g5 = await group('duza');
      for (var i = 0; i < 350; i++) {
        await send(g5, 'g5 $i');
      }
      app = await _App.open(user, rest, settings, file);
      await app.start();
      await eventually('start pobierania dużej', () async {
        final p = (await app!.progress()).rooms[g5];
        return p != null && p.messages >= 100 ? null : '$p';
      }, timeout: const Duration(minutes: 2));
      final before = (await app.progress()).rooms[g5]!;
      expect(before.phase, isNot(ArchiveDownloadPhase.done));
      await app.close();
      app = await _App.open(user, rest, settings, file);
      await app.start();
      await all('dokończenie dużej', app, {g5: 350});
      // Bez pobierania od nowa: 350 wiadomości to 4 strony po 100.
      expect(app.rest.of(g5), lessThan(4));
      log('restart w trakcie: dokończone od miejsca przerwania');

      // 7. Czyszczenie po terminie w g1: wiadomości zostają na urządzeniu.
      await rawPost(admin, 'rooms.saveRoomSettings', {
        'rid': g1,
        'retentionEnabled': true,
        'retentionOverrideGlobal': true,
        'retentionMaxAge': 0.001,
      });
      await eventually('czyszczenie na serwerze', () async {
        final remote = await fullHistory(rest, g1);
        final left = old.where((m) => remote.containsKey(m.id)).length;
        return left == 0 ? null : 'na serwerze $left';
      }, timeout: const Duration(minutes: 4));
      // Czyszczenie nieotwartego pokoju widać w rundzie uzgadniania (tu: po połączeniu).
      final room = await rest.room(g1);
      log('pokój po czyszczeniu: _updatedAt ${room.updatedAt}');
      app.proxy.cut();
      await Future<void>.delayed(const Duration(seconds: 1));
      app.proxy.restore();
      app.realtime.reconnectNow();
      await eventually('archiwum', () async {
        var archived = 0;
        for (final m in old) {
          final local = await app!.local(m.id);
          if (local == null) return 'zginęła ${m.text}';
          if (local.archivedAt != null) archived++;
        }
        return archived == old.length ? null : 'oznaczone $archived';
      }, timeout: const Duration(minutes: 2));
      log('usunięte po terminie zostają');
      expect(app.errors, isEmpty);
      await app.close();
      app = null;
    },
    timeout: const Timeout(Duration(minutes: 9)),
  );
}
