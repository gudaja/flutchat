/// Scenariusz limitu subskrypcji na żywym serwerze, osobno od `live_test.dart`.
///
/// Czeka na okno limitu serwera (40 subskrypcji `stream-notify-room` na 40 s na połączenie),
/// więc trwa około 40–60 s. W osobnym pliku biegnie równolegle z resztą testów (`dart test`
/// uruchamia pliki współbieżnie). Konto z synchronizacją to drugi użytkownik (`RC_USER2`,
/// domyślnie bob), a pierwszy (alice) tylko pisze przez REST: serwer liczy też limit na
/// użytkownika (80 na 40 s dla nazwy strumienia), więc subskrypcje tego scenariusza nie
/// zabierają limitu alice z `live_test.dart`.
///
/// `RC_URL=http://127.0.0.1:3000 RC_TEST_PASSWORD=… dart test -t live test/live_limit_test.dart`.
@Tags(['live'])
@Timeout(Duration(minutes: 4))
library;

import 'dart:async';
import 'dart:io';

import 'package:rc_core/rc_core.dart';
import 'package:rc_rest/rc_rest.dart';
import 'package:test/test.dart';

import 'support/live_support.dart';

final _env = Platform.environment;
final _url = _env['RC_URL'];
final _password = _env['RC_TEST_PASSWORD'];
final _writer = _env['RC_USER'] ?? 'alice';
final _syncing = _env['RC_USER2'] ?? 'bob';

void main() {
  final skip = _url == null || _password == null
      ? 'Brak RC_URL albo RC_TEST_PASSWORD'
      : null;

  group('live', skip: skip, () {
    final serverApi = DioServerApi();
    late ServerSettings settings;
    Session? writerSession;
    Session? syncingSession;
    late DioRestApi writerRest;
    late DioRestApi syncingRest;
    final groups = <String>{};

    setUpAll(() async {
      final baseUrl = (await serverApi.discover(_url!)).baseUrl;
      settings = await serverApi.publicSettings(baseUrl);
      writerSession = await serverApi.login(
        baseUrl,
        user: _writer,
        password: _password!,
      );
      writerRest = DioRestApi(writerSession!);
      syncingSession = await serverApi.login(
        baseUrl,
        user: _syncing,
        password: _password!,
      );
      syncingRest = DioRestApi(syncingSession!);
    });

    tearDownAll(() async {
      for (final rid in groups.toList()) {
        await deleteGroup(writerSession, rid, groups);
      }
      for (final (session, rest) in [
        (writerSession, writerRest),
        (syncingSession, syncingRest),
      ]) {
        if (session != null) {
          await rest.logout().catchError((Object _) {});
          rest.close();
        }
      }
      serverApi.close();
    });

    /// Grupa piszącego z kontem synchronizowanym. Usuwana po teście, także po błędzie.
    Future<String> newGroup(String label) async {
      final created = await rawPost(writerSession!, 'groups.create', {
        'name': 'f2-sync-$label-${newRcId().substring(0, 8).toLowerCase()}',
        'members': [_syncing],
      });
      final rid = (created['group']! as Json)['_id']! as String;
      groups.add(rid);
      addTearDown(() => deleteGroup(writerSession, rid, groups));
      return rid;
    }

    Future<Message> writerSends(String rid, String text) =>
        writerRest.sendMessage(id: newRcId(), rid: rid, text: text);

    test('watchRoom ponad limit subskrypcji: uzupełnienie bez ponownego połączenia', () async {
      // 16 pokoi = 48 subskrypcji `stream-notify-room` na jednym połączeniu, a serwer
      // przyjmuje 40 na 40 s: ostatnie pokoje nie dostają `deleteMessage` aż do ponowienia.
      const count = 16;
      final rooms = [for (var i = 0; i < count; i++) await newGroup('lim$i')];
      final toDelete = <String, Message>{};
      for (final rid in rooms) {
        toDelete[rid] = await writerSends(rid, 'zniknie');
        await writerSends(rid, 'zostanie');
      }
      final a = await LiveClient.create(syncingSession!, syncingRest, settings);
      addTearDown(a.dispose);
      await a.start();
      final started = <String>[];
      final events = a.realtime.events.listen((event) {
        if (event is RoomWatchStarted) started.add(event.rid);
      });
      addTearDown(events.cancel);
      await Future.wait([
        for (final rid in rooms) a.account.messages.openRoom(rid),
      ]);
      final openedAt = DateTime.now();
      for (final rid in rooms) {
        await writerRest.deleteMessage(rid: rid, id: toDelete[rid]!.id);
      }
      // Pokoje z działającą subskrypcją dostają usunięcie na żywo.
      Future<List<String>> stale() async => [
        for (final rid in rooms)
          if (await a.local(toDelete[rid]!.id) != null) rid,
      ];
      await eventually('usunięcia na żywo', () async {
        final left = await stale();
        return left.length < count ? null : 'żadne nie dotarło';
      });
      final limited = await stale();
      expect(
        limited,
        isNotEmpty,
        reason: 'limit serwera nie zadziałał, scenariusz nic nie sprawdza',
      );
      expect(DateTime.now().difference(openedAt), lessThan(liveWait));

      for (final rid in rooms) {
        await eventually(
          'oś pokoju $rid',
          () => timelineProblem(a, syncingRest, rid),
          timeout: const Duration(seconds: 90),
          logs: a.logs,
        );
      }
      expect(started, containsAll(limited));
      expect(a.connectedCount, 1, reason: 'bez ponownego połączenia');
      // ignore: avoid_print
      print(
        'limit: ${limited.length} z $count pokoi uzupełnionych po '
        '${DateTime.now().difference(openedAt).inSeconds} s',
      );
      a.expectNoErrors();
    });
  });
}
