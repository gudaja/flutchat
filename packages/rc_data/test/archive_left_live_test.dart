/// ARC-11 na żywym serwerze: historia opuszczonego pokoju przy powrocie, przywrócenie pliku
/// na urządzeniu w innym stanie pokoju i opuszczony pokój bez żądań do serwera. ARC-12:
/// licznik pobranych po powrocie i wątek opuszczonego pokoju bez wiadomości początkowej.
///
/// `RC_URL=… RC_USER=… RC_USER2=… RC_TEST_PASSWORD=… dart test -t live
/// test/archive_left_live_test.dart`. RC_USER to konto aplikacji (wyrzucane z pokoju
/// i zapraszane z powrotem), RC_USER2 zakłada pokój i pisze. Bez zmiennych test jest
/// pomijany. Pokój `RC_PREFIX-arch-…` (domyślnie `f33a`) jest usuwany na końcu, także po
/// błędzie.
@Tags(['live'])
@Timeout(Duration(minutes: 6))
library;

import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_data/rc_data.dart';
import 'package:rc_data/src/local_store.dart' show decodeMessage;
import 'package:rc_realtime/rc_realtime.dart';
import 'package:rc_rest/rc_rest.dart';
import 'package:test/test.dart';

final _env = Platform.environment;
final _url = _env['RC_URL'];
final _password = _env['RC_TEST_PASSWORD'];
final _user1 = _env['RC_USER'] ?? 'alice';
final _user2 = _env['RC_USER2'] ?? 'bob';
final _prefix = _env['RC_PREFIX'] ?? 'f33a';

const _wait = Duration(seconds: 60);

/// Klient REST, który zapisuje żądania o wiadomości, wątki i pokoje.
class _CountingRest extends DioRestApi {
  _CountingRest(super.session);

  final calls = <String>[];

  @override
  Future<Room> room(String rid) {
    calls.add('room $rid');
    return super.room(rid);
  }

  @override
  Future<HistoryPage> history(
    String rid, {
    int count = 50,
    String? older,
    String? newer,
    String? aroundId,
  }) {
    calls.add('history $rid');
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
    calls.add('updated $rid');
    return super.updatedMessages(rid, cursor: cursor, count: count);
  }

  @override
  Future<Message?> message(String id) {
    calls.add('message $id');
    return super.message(id);
  }

  @override
  Future<MessagePage> threadMessages(
    String threadId, {
    int count = 50,
    int offset = 0,
    bool newestFirst = true,
  }) {
    calls.add('threadMessages $threadId');
    return super.threadMessages(
      threadId,
      count: count,
      offset: offset,
      newestFirst: newestFirst,
    );
  }

  @override
  Future<ThreadChanges> threadChanges(
    String threadId, {
    required DateTime since,
  }) {
    calls.add('threadChanges $threadId');
    return super.threadChanges(threadId, since: since);
  }

  @override
  Future<void> markRead(String rid, {bool includeThreads = false}) {
    calls.add('markRead $rid');
    return super.markRead(rid, includeThreads: includeThreads);
  }

  @override
  Future<void> readThread(String threadId) {
    calls.add('readThread $threadId');
    return super.readThread(threadId);
  }
}

/// Urządzenie konta aplikacji: własna sesja, baza w pamięci i połączenie na żywo.
final class _Device {
  _Device._(this.session, this.rest, this.realtime, this.account);

  static Future<_Device> open(
    DioServerApi server,
    Uri baseUrl,
    ServerSettings settings, {
    required bool keep,
    required String only,
  }) async {
    final session = await server.login(
      baseUrl,
      user: _user1,
      password: _password!,
    );
    final rest = _CountingRest(session);
    final realtime = DdpRealtime(session);
    final account = SyncedAccount(
      session: session,
      rest: rest,
      realtime: realtime,
      settings: settings,
      executor: NativeDatabase.memory(),
    );
    // Tylko pokój testu: `whenIdle` czekałoby na historię wszystkich pokoi konta, a praca
    // w tle ma mały limit żądań, więc na używanym koncie to wiele minut. Także bez [keep]:
    // przywrócenie pliku włącza zachowywanie.
    for (final room in (await rest.rooms()).updated) {
      if (room.id != only) {
        await account.archive.setRoomExcluded(room.id, excluded: true);
      }
    }
    if (keep) await account.archive.setEnabled(enabled: true);
    final connected = realtime.statusChanges.firstWhere(
      (s) => s == RealtimeStatus.connected,
    );
    await account.start();
    await connected.timeout(_wait);
    return _Device._(session, rest, realtime, account);
  }

  final Session session;
  final _CountingRest rest;
  final DdpRealtime realtime;
  final SyncedAccount account;

  MessageArchive get archive => account.archive;

  Future<List<LeftRoom>> left() => archive.watchLeftRooms().first;

  /// Wiadomości pokoju w bazie urządzenia.
  Future<List<Message>> stored(String rid) async {
    final rows = await (account.database.select(
      account.database.messages,
    )..where((m) => m.rid.equals(rid))).get();
    return [for (final row in rows) decodeMessage(row)];
  }

  Future<void> close() async {
    await account.close();
    await rest.logout().catchError((Object _) {});
    rest.close();
  }
}

void main() {
  // Dwa urządzenia w jednym procesie, każde z własną bazą w pamięci.
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  final skip = _url == null || _password == null
      ? 'Brak RC_URL albo RC_TEST_PASSWORD'
      : null;

  group('live historia opuszczonego pokoju (ARC-11)', skip: skip, () {
    final serverApi = DioServerApi();
    late Uri baseUrl;
    late ServerSettings settings;
    Session? ownerSession;
    late DioRestApi owner;
    late String appUserId;
    String? roomId;
    final devices = <_Device>[];
    late String parent;
    final replies = <String>[];
    final plain = <String>[];

    Future<_Device> device({required bool keep}) async {
      final d = await _Device.open(
        serverApi,
        baseUrl,
        settings,
        keep: keep,
        only: roomId!,
      );
      devices.add(d);
      return d;
    }

    /// Wiadomości pokoju na serwerze: oś i odpowiedzi w wątku.
    Future<Set<String>> serverIds() async {
      final ids = <String>{
        for (final m in (await owner.history(roomId!, count: 100)).messages)
          m.id,
      };
      for (final m in (await owner.threadMessages(
        parent,
        count: 100,
      )).messages) {
        ids.add(m.id);
      }
      return ids;
    }

    setUpAll(() async {
      baseUrl = (await serverApi.discover(_url!)).baseUrl;
      settings = await serverApi.publicSettings(baseUrl);
      ownerSession = await serverApi.login(
        baseUrl,
        user: _user2,
        password: _password!,
      );
      owner = DioRestApi(ownerSession!);
      final room = await owner.createRoom(
        CreateRoomRequest(
          name: '$_prefix-arch-${newRcId().substring(0, 8).toLowerCase()}',
          private: true,
          members: [_user1],
        ),
      );
      roomId = room.id;
      Future<Message> post(String text, {String? thread, bool tshow = false}) =>
          owner.sendMessage(
            id: newRcId(),
            rid: room.id,
            text: text,
            threadId: thread,
            showInChannel: tshow,
          );
      for (var i = 0; i < 6; i++) {
        plain.add((await post('zwykła $i')).id);
      }
      parent = (await post('początek wątku')).id;
      for (var i = 0; i < 3; i++) {
        replies.add((await post('odpowiedź $i', thread: parent)).id);
      }
      replies.add(
        (await post('odpowiedź na kanale', thread: parent, tshow: true)).id,
      );
    });

    tearDownAll(() async {
      for (final d in devices) {
        await d.close();
      }
      final session = ownerSession;
      if (session != null) {
        if (roomId case final rid?) {
          await _raw(session, 'rooms.delete', {
            'roomId': rid,
          }).catchError((Object _) => const <String, Object?>{});
        }
        await owner.logout().catchError((Object _) {});
        owner.close();
      }
      serverApi.close();
    });

    test('wyjście, opuszczony pokój bez żądań, powrót bez utraty wątku; plik '
        'przywrócony na urządzeniu w innym stanie pokoju', () async {
      final rid = roomId!;
      final a = await device(keep: true);
      appUserId = a.session.userId;
      await _eventually('pobranie pokoju', () async {
        final progress = await a.archive.watchDownload().first;
        final phase = progress.rooms[rid]?.phase;
        final stored = {for (final m in await a.stored(rid)) m.id};
        final missing = (await serverIds()).difference(stored);
        return phase == ArchiveDownloadPhase.done && missing.isEmpty
            ? null
            : '$phase, brak ${missing.length}';
      });

      // Wyjście (wyrzucenie): historia zostaje jako opuszczony pokój.
      await owner.kickFromRoom(rid, RoomType.privateGroup, appUserId);
      await _eventually('pokój w opuszczonych', () async {
        final left = await a.left();
        return left.any((r) => r.rid == rid) ? null : '${left.length}';
      });
      await a.account.whenIdle();

      // Punkt 4: oś, wątek (z rodzicem i bez niego w bazie) bez żądań do serwera.
      a.rest.calls.clear();
      await a.account.messages.openRoom(rid);
      await a.account.threads.openThread(rid, parent);
      await a.account.whenIdle();
      final thread = await a.account.threads.watchThread(rid, parent).first;
      expect(thread.parent?.id, parent);
      expect(thread.replies, hasLength(replies.length));
      expect(await a.account.threads.loadOlderReplies(rid, parent), isFalse);
      await a.account.threads.closeThread(rid, parent);
      final kept = await a.stored(rid);
      final first = kept.firstWhere((m) => m.id == plain.first);
      await (a.account.database.delete(
        a.account.database.messages,
      )..where((m) => m.id.equals(parent))).go();
      await a.account.threads.openThread(rid, parent);
      await a.account.whenIdle();
      final noParent = await a.account.threads.watchThread(rid, parent).first;
      expect(noParent.parent, isNull);
      expect(noParent.loaded, isTrue);
      // ARC-12: odpowiedzi z bazy są, choć wiadomości początkowej nie ma.
      expect(noParent.replies.map((m) => m.id), unorderedEquals(replies));
      await a.account.threads.closeThread(rid, parent);
      await a.account.messages.closeRoom(rid);
      expect([
        for (final c in a.rest.calls)
          if (c.contains(rid) || c.contains(parent) || c.contains(first.id)) c,
      ], isEmpty);

      // Zmiany w czasie nieobecności.
      await owner.deleteMessage(rid: rid, id: plain[1]);
      await owner.updateMessage(rid: rid, id: plain[2], text: 'zmieniona');
      final newer = await owner.sendMessage(
        id: newRcId(),
        rid: rid,
        text: 'w czasie nieobecności',
      );
      final lateReply = await owner.sendMessage(
        id: newRcId(),
        rid: rid,
        text: 'odpowiedź w czasie nieobecności',
        threadId: parent,
      );

      // Punkt 1: powrót. Historia (z wątkiem) zostaje i scala się z serwerem.
      await owner.inviteToRoom(rid, RoomType.privateGroup, appUserId);
      await _eventually('powrót i scalenie z serwerem', () async {
        final stored = await a.stored(rid);
        final ids = {for (final m in stored) m.id};
        final server = await serverIds();
        final left = await a.left();
        if (left.any((r) => r.rid == rid)) return 'wciąż opuszczony';
        if (ids.difference(server).isNotEmpty) {
          return 'nadmiar ${ids.difference(server)}';
        }
        if (server.difference(ids).isNotEmpty) {
          return 'brak ${server.difference(ids)}';
        }
        if (stored.any((m) => m.archivedAt != null)) return 'archiwalne';
        final edited = stored.firstWhere((m) => m.id == plain[2]);
        return edited.text == 'zmieniona' ? null : 'bez edycji';
      });
      // ARC-12: licznik pobranych po powrocie i uzgodnieniu to liczba wiadomości w bazie.
      await _eventually('licznik pobranych równy bazie', () async {
        final progress = await a.archive.watchDownload().first;
        final counted = progress.rooms[rid]?.messages;
        final stored = (await a.stored(rid)).length;
        return counted == stored ? null : 'licznik $counted, w bazie $stored';
      });
      final back = await a.stored(rid);
      expect(back.map((m) => m.id), containsAll([...replies, newer.id]));
      expect(back.map((m) => m.id), contains(lateReply.id));
      expect(back.map((m) => m.id), isNot(contains(plain[1])));

      // Punkt 3: plik z urządzenia, na którym pokój jest dołączony...
      final exportedAt = DateTime.now().toUtc();
      final file = [
        await for (final batch in a.archive.exportBatches())
          ArchiveBatch.fromJson(
            jsonDecode(jsonEncode(batch.toJson())) as Map<String, Object?>,
          ),
      ];
      await owner.kickFromRoom(rid, RoomType.privateGroup, appUserId);
      await _eventually('znów w opuszczonych', () async {
        final left = await a.left();
        return left.any((r) => r.rid == rid) ? null : '${left.length}';
      });

      // ...przywrócony na nowym urządzeniu, które do pokoju nie należy.
      final b = await device(keep: false);
      b.rest.calls.clear();
      b.archive.beginRestore(exportedAt: exportedAt);
      for (final batch in file) {
        await b.archive.restoreBatch(batch);
      }
      await b.account.whenIdle();
      final restored = (await b.left()).singleWhere((r) => r.rid == rid);
      expect(restored.fromFile, isTrue);
      expect(
        restored.leftAt.millisecondsSinceEpoch,
        exportedAt.millisecondsSinceEpoch,
      );
      expect(restored.messages, back.length);
      expect(
        restored.entry.title(useRealName: false),
        startsWith('$_prefix-arch-'),
      );
      final rooms = await b.account.rooms.watchRooms(includeHidden: true).first;
      expect(rooms.map((r) => r.rid), isNot(contains(rid)));
      expect(
        (await b.stored(rid)).every(
          (m) =>
              m.archivedAt?.millisecondsSinceEpoch ==
              exportedAt.millisecondsSinceEpoch,
        ),
        isTrue,
      );
      expect([
        for (final c in b.rest.calls)
          if (c.contains(rid)) c,
      ], isEmpty);

      // Odwrotnie: plik z opuszczonym pokojem na urządzeniu, które znów w nim jest.
      final leftFile = [
        await for (final batch in b.archive.exportBatches())
          ArchiveBatch.fromJson(
            jsonDecode(jsonEncode(batch.toJson())) as Map<String, Object?>,
          ),
      ];
      await owner.inviteToRoom(rid, RoomType.privateGroup, appUserId);
      await _eventually('powrót przed przywróceniem', () async {
        final left = await a.left();
        return left.any((r) => r.rid == rid) ? 'wciąż opuszczony' : null;
      });
      await a.account.whenIdle();
      a.archive.beginRestore(exportedAt: DateTime.now().toUtc());
      for (final batch in leftFile) {
        await a.archive.restoreBatch(batch);
      }
      await a.account.whenIdle();
      expect((await a.left()).map((r) => r.rid), isNot(contains(rid)));
      expect((await a.stored(rid)).where((m) => m.archivedAt != null), isEmpty);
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
    await Future<void>.delayed(const Duration(milliseconds: 300));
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
