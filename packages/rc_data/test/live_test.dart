/// Test całości na żywym serwerze: prawdziwe `DioRestApi` + `DdpRealtime` + [SyncedAccount]
/// na bazie w pamięci dla alice, bob działa przez REST.
///
/// `RC_URL=http://127.0.0.1:3000 RC_TEST_PASSWORD=… dart test -t live test/live_test.dart`,
/// opcjonalnie `RC_USER` i `RC_USER2` (domyślnie `alice` i `bob`). Bez zmiennych test jest pomijany.
///
/// Każdy scenariusz działa we własnych grupach prywatnych boba (`f2-sync-…`) z alice jako
/// członkiem; grupy są usuwane na końcu, także po błędzie. Przerwę w połączeniu robi lokalny
/// pośrednik TCP przed gniazdem DDP: zrywa połączenia i odrzuca nowe, a REST działa dalej.
/// Po każdym scenariuszu oś w bazie alice ma być równa pełnej historii z REST.
@Tags(['live'])
@Timeout(Duration(minutes: 4))
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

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

/// Domyślny limit czekania na zgodność. Ponowienie subskrypcji po limicie serwera trwa do 40 s.
const _wait = Duration(seconds: 60);

void main() {
  final skip = _url == null || _password == null
      ? 'Brak RC_URL albo RC_TEST_PASSWORD'
      : null;

  group('live', skip: skip, () {
    final serverApi = DioServerApi();
    late Uri baseUrl;
    late ServerSettings settings;
    Session? aliceSession;
    Session? bobSession;
    late DioRestApi aliceRest;
    late DioRestApi bobRest;
    final groups = <String>{};

    setUpAll(() async {
      baseUrl = (await serverApi.discover(_url!)).baseUrl;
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
    });

    tearDownAll(() async {
      // Sprzątanie najlepszym wysiłkiem: błąd jednego kroku nie blokuje pozostałych.
      for (final rid in groups.toList()) {
        await _deleteGroup(bobSession, rid, groups);
      }
      if (aliceSession != null) {
        await aliceRest.logout().catchError((Object _) {});
        aliceRest.close();
      }
      if (bobSession != null) {
        await bobRest.logout().catchError((Object _) {});
        bobRest.close();
      }
      serverApi.close();
    });

    /// Grupa boba z alice. Usuwana po teście, także po błędzie.
    Future<String> newGroup(String label) async {
      final created = await _raw(bobSession!, 'groups.create', {
        'name': 'f2-sync-$label-${newRcId().substring(0, 8).toLowerCase()}',
        'members': [_user1],
      });
      final rid = (created['group']! as Json)['_id']! as String;
      groups.add(rid);
      addTearDown(() => _deleteGroup(bobSession, rid, groups));
      return rid;
    }

    Future<_Alice> alice({
      Duration latency = Duration.zero,
      SyncConfig config = const SyncConfig(),
    }) async {
      final client = await _Alice.create(
        aliceSession!,
        aliceRest,
        settings,
        config: config,
      );
      client.proxy.latency = latency;
      addTearDown(client.dispose);
      await client.start();
      return client;
    }

    Future<Message> bobSends(
      String rid,
      String text, {
      String? threadId,
      bool showInChannel = false,
    }) => bobRest.sendMessage(
      id: newRcId(),
      rid: rid,
      text: text,
      threadId: threadId,
      showInChannel: showInChannel,
    );

    /// Otwarty wątek w bazie alice równy wszystkim odpowiedziom z REST.
    Future<void> threadInSync(
      _Alice a,
      String rid,
      String threadId,
    ) => _eventually('wątek $threadId', () async {
      final threads = a.account.threads;
      while (await threads.loadOlderReplies(rid, threadId)) {}
      final snapshot = await threads.watchThread(rid, threadId).first;
      final local = [
        for (final m in snapshot.replies)
          if (m.delivery == DeliveryStatus.sent) '${m.id} ${_shape(m)}',
      ];
      final page = await aliceRest.threadMessages(
        threadId,
        count: 100,
        newestFirst: false,
      );
      final remote = [for (final m in page.messages) '${m.id} ${_shape(m)}'];
      final parent = await aliceRest.message(threadId);
      if (snapshot.parent == null ||
          _shape(snapshot.parent!) != _shape(parent!)) {
        return 'rodzic: lokalnie ${snapshot.parent}, serwer $parent';
      }
      return '$local' == '$remote' ? null : 'lokalnie $local\nserwer $remote';
    }, logs: a.logs);

    /// Oś w bazie alice równa pełnej historii z REST.
    Future<void> inSync(_Alice a, String rid, {Duration timeout = _wait}) =>
        _eventually(
          'oś pokoju $rid',
          () => _timelineProblem(a, aliceRest, rid),
          timeout: timeout,
          logs: a.logs,
        );

    test(
      'wątek: odpowiedź przed otwarciem, strony, przerwa, liczniki',
      () async {
        final rid = await newGroup('watek');
        final parent = await bobSends(rid, 'rodzic');
        for (var i = 0; i < 5; i++) {
          await bobSends(rid, 'odpowiedź $i', threadId: parent.id);
        }
        final a = await alice(config: const SyncConfig(threadPageSize: 2));
        await a.account.messages.openRoom(rid);
        await inSync(a, rid);
        final threads = a.account.threads;

        // Odpowiedź na żywo przed otwarciem wątku: zapisana, ale wątek bez okna jej nie pokazuje.
        final early = await bobSends(
          rid,
          'przed otwarciem',
          threadId: parent.id,
        );
        await _eventually(
          'odpowiedź na żywo',
          () async => await a.local(early.id) == null ? 'brak' : null,
        );
        expect(
          (await threads.watchThread(rid, parent.id).first).loaded,
          isFalse,
        );
        await threads.openThread(rid, parent.id);
        addTearDown(() => threads.closeThread(rid, parent.id));
        await threadInSync(a, rid, parent.id);
        await inSync(a, rid);

        // Alice odpowiada (obserwuje wątek) i pokazuje odpowiedź na kanale.
        await a.account.messages.send(
          rid,
          'od alice',
          threadId: parent.id,
          showInChannel: true,
        );
        await threadInSync(a, rid, parent.id);
        await inSync(a, rid);

        // Przerwa: zmiany w wątku uzupełnia chat.syncThreadMessages.
        await a.cut();
        final replies = await aliceRest.threadMessages(parent.id);
        final edited = replies.messages.firstWhere((m) => m.author.id != a.me);
        await bobRest.updateMessage(rid: rid, id: edited.id, text: 'po edycji');
        final removed = replies.messages.lastWhere(
          (m) => m.author.id != a.me && m.id != edited.id,
        );
        await bobRest.deleteMessage(rid: rid, id: removed.id);
        await bobSends(rid, 'w przerwie', threadId: parent.id);
        await a.restore();
        await threadInSync(a, rid, parent.id);
        await inSync(a, rid);
        expect(a.rest.calls['threadChanges'], greaterThan(0));

        // Nieprzeczytany wątek z serwera, przeczytanie lokalnie od razu.
        await threads.closeThread(rid, parent.id);
        await bobSends(rid, 'nowa dla alice', threadId: parent.id);
        await _eventually('wątek nieprzeczytany', () async {
          final entry = await a.account.rooms.watchRoom(rid).first;
          return entry?.isThreadUnread(parent.id) ?? false
              ? null
              : '${entry?.subscription.unreadThreads}';
        });
        await threads.markThreadRead(rid, parent.id);
        expect(
          (await a.account.rooms.watchRoom(rid).first)!.isThreadUnread(
            parent.id,
          ),
          isFalse,
        );
        final subscription = (await aliceRest.subscriptions()).updated
            .firstWhere((s) => s.rid == rid);
        expect(subscription.unreadThreads, isNot(contains(parent.id)));

        // Przestaje obserwować: rodzic bez alice w `replies`, także lokalnie.
        await threads.setFollowing(parent.id, following: false);
        await _eventually('bez obserwowania', () async {
          final local = await a.local(parent.id);
          final remote = await aliceRest.message(parent.id);
          return remote!.threadParticipants.contains(a.me) ||
                  local!.threadParticipants.contains(a.me)
              ? 'nadal obserwuje'
              : null;
        });
        a.expectNoErrors();
      },
    );

    test('okno skoku: dawna wiadomość, potem połączenie z osią', () async {
      final rid = await newGroup('okno');
      final posted = [for (var i = 0; i < 16; i++) await bobSends(rid, 'w$i')];
      final a = await alice(config: const SyncConfig(historyPageSize: 4));
      await a.account.messages.openRoom(rid);
      await _eventually(
        'najnowsza strona',
        () async =>
            (await a.account.messages.watchTimeline(rid).first).length == 4
            ? null
            : 'oś',
      );

      final window = await a.account.operations.openWindow(rid, posted[2].id);
      addTearDown(window.close);
      var snapshot = await window.watch().first;
      expect(snapshot.joined, isFalse);
      expect(snapshot.messages.map((m) => m.id), contains(posted[2].id));
      // Oś pokoju nie ma luki: okno jest osobno.
      expect(
        (await a.account.messages.watchTimeline(rid).first).map((m) => m.text),
        ['w15', 'w14', 'w13', 'w12'],
      );
      // Na żywo w oknie: edycja wiadomości z okna.
      await bobRest.updateMessage(rid: rid, id: posted[2].id, text: 'w2 nowa');
      await _eventually('edycja w oknie', () async {
        final current = await window.watch().first;
        return current.messages.any((m) => m.text == 'w2 nowa') ? null : 'brak';
      });
      while (await window.loadNewer()) {}
      snapshot = await window.watch().first;
      expect(snapshot.joined, isTrue);
      final timeline = await a.account.messages.watchTimeline(rid).first;
      final texts = timeline.map((m) => m.text).toList();
      expect(texts.first, 'w15');
      expect(texts, contains('w2 nowa'));
      expect(texts.indexOf('w2 nowa'), texts.length - 1 - (texts.length - 14));
      await inSync(a, rid);
      a.expectNoErrors();
    });

    test(
      'operacje: gwiazdka, nieprzeczytane od wiadomości, dyskusja',
      () async {
        final rid = await newGroup('operacje');
        final message = await bobSends(rid, 'ważna');
        await bobSends(rid, 'dalsza');
        final a = await alice();
        await a.account.messages.openRoom(rid);
        await inSync(a, rid);
        await a.account.rooms.markRead(rid);
        final ops = a.account.operations;

        await ops.setStarred(message.id, starred: true);
        expect((await a.local(message.id))!.starred.map((u) => u.id), [a.me]);
        // Alice nie jest właścicielem: bez `pin-message`.
        await expectLater(
          ops.setPinned(message.id, pinned: true),
          throwsA(isA<RcForbiddenException>()),
        );
        expect((await a.local(message.id))!.pinned, isFalse);

        await ops.markUnreadFrom(message.id);
        await _eventually('nieprzeczytane od wiadomości', () async {
          final entry = await a.account.rooms.watchRoom(rid).first;
          final sub = entry!.subscription;
          // Serwer ustawia `ls` tuż przed wiadomością i `unread: 1` niezależnie od ich liczby.
          return sub.alert && sub.unread == 1 ? null : 'unread ${sub.unread}';
        });

        final discussion = await ops.createDiscussion(
          parentRid: rid,
          name: 'f2-sync-dyskusja-${newRcId().substring(0, 6).toLowerCase()}',
          parentMessageId: message.id,
          reply: 'zaczynam',
        );
        // Usunięcie grupy usuwa też jej dyskusje.
        expect(await a.roomIds(), contains(discussion));
        final room = (await a.account.rooms.watchRoom(discussion).first)!.room!;
        expect(room.parentRoomId, rid);
        await inSync(a, rid);
        final timeline = await a.account.messages.watchTimeline(rid).first;
        expect(
          timeline.any((m) => m.systemType == 'discussion-created'),
          isTrue,
        );
        await ops.setStarred(message.id, starred: false);
        await inSync(a, rid);
        a.expectNoErrors();
      },
    );

    test('wysyłka, odbiór, edycja, usunięcie i reakcja na żywo', () async {
      final rid = await newGroup('zywo');
      final first = await bobSends(rid, 'przed otwarciem');
      final a = await alice();
      await a.account.messages.openRoom(rid);
      await inSync(a, rid);
      final restCalls = a.rest.syncCalls;

      final mine = await a.account.messages.send(rid, 'od alice');
      final fromBob = await bobSends(rid, 'od boba');
      await bobRest.updateMessage(rid: rid, id: first.id, text: 'po edycji');
      await bobRest.react(id: fromBob.id, emoji: ':tada:', add: true);
      await a.account.messages.toggleReaction(fromBob.id, 'thumbsup');
      await a.account.messages.edit(mine, 'od alice po edycji');
      final toDelete = await bobSends(rid, 'do usunięcia');
      await _eventually(
        'usuwana dotarła',
        () async =>
            await a.local(toDelete.id) == null ? 'brak ${toDelete.id}' : null,
      );
      await bobRest.deleteMessage(rid: rid, id: toDelete.id);
      final ownDeleted = await a.account.messages.send(rid, 'moja usunięta');
      await _eventually(
        'moja wysłana',
        () async => (await a.local(ownDeleted))?.delivery == DeliveryStatus.sent
            ? null
            : 'wysyłana',
      );
      await a.account.messages.delete(ownDeleted);
      await inSync(a, rid);
      // Wszystko dotarło zdarzeniami: bez ponownego uzupełniania przez REST.
      expect(a.rest.syncCalls, restCalls);
      expect(a.connectedCount, 1);
      a.expectNoErrors();
    });

    test('wiadomość wysłana natychmiast po openRoom (12 pokoi)', () async {
      final rooms = [for (var i = 0; i < 12; i++) await newGroup('nat$i')];
      for (final rid in rooms) {
        await bobSends(rid, 'stara');
      }
      // Opóźnienie DDP jak w sieci komórkowej: subskrypcja pokoju rusza wyraźnie później,
      // niż kończy się pobranie przez REST.
      final a = await alice(latency: const Duration(milliseconds: 300));
      // Start obserwacji po czasie oczekiwania (np. limit serwera, gdy okno limitu na
      // użytkownika jest już częściowo zużyte) to jedno dodatkowe uzupełnienie.
      final openedAt = <String, DateTime>{};
      var late = 0;
      final events = a.realtime.events.listen((event) {
        if (event case RoomWatchStarted(:final rid)) {
          final since = DateTime.now().difference(openedAt[rid]!);
          if (since > const SyncConfig().roomWatchWait) late++;
        }
      });
      addTearDown(events.cancel);
      for (final (i, rid) in rooms.indexed) {
        openedAt[rid] = DateTime.now();
        final open = a.account.messages.openRoom(rid);
        // Wysyłka w oknie między pobraniem przez REST a startem subskrypcji pokoju.
        if (i.isEven) {
          await bobSends(rid, 'natychmiast $i');
          await open;
        } else {
          await open;
          await bobSends(rid, 'zaraz po otwarciu $i');
        }
      }
      for (final rid in rooms) {
        await inSync(a, rid);
      }
      // Zwykłe otwarcie to jedno uzupełnienie: najnowsza strona i nic więcej.
      expect(a.rest.count('history'), rooms.length);
      expect(a.rest.count('updatedMessages'), late);
      expect(a.connectedCount, 1);
      a.expectNoErrors();
    });

    test('przerwa: wysyłki, edycje i usunięcia, więcej niż strona', () async {
      final rid = await newGroup('przerwa');
      final early = [for (var i = 0; i < 5; i++) await bobSends(rid, 'w$i')];
      final a = await alice();
      await a.account.messages.openRoom(rid);
      await inSync(a, rid);

      await a.cut();
      final during = [
        for (var i = 0; i < 130; i++) await bobSends(rid, 'w przerwie $i'),
      ];
      await bobRest.updateMessage(rid: rid, id: early[0].id, text: 'w0 edycja');
      await bobRest.updateMessage(
        rid: rid,
        id: during[3].id,
        text: 'p3 edycja',
      );
      await bobRest.deleteMessage(rid: rid, id: early[1].id);
      await bobRest.deleteMessage(rid: rid, id: during[7].id);
      await bobRest.react(id: during[120].id, emoji: ':tada:', add: true);
      // REST działa także w przerwie: wysyłka alice dociera na serwer.
      final mine = await a.account.messages.send(rid, 'alice w przerwie');
      await _eventually(
        'wysyłka w przerwie',
        () async => (await a.local(mine))?.delivery == DeliveryStatus.sent
            ? null
            : 'wysyłana',
      );
      await a.restore();
      await inSync(a, rid);
      expect(a.rest.count('updatedMessages'), greaterThan(1));
      a.expectNoErrors();
    });

    test('wyrzucenie alice w przerwie: pokój znika z listy', () async {
      final kept = await newGroup('zostaje');
      final kicked = await newGroup('wyrzut');
      await bobSends(kicked, 'przed wyrzuceniem');
      final a = await alice();
      await _eventually(
        'oba pokoje na liście',
        () async => (await a.roomIds()).containsAll([kept, kicked])
            ? null
            : '${await a.roomIds()}',
      );
      await a.account.messages.openRoom(kicked);
      await inSync(a, kicked);

      await a.cut();
      await _raw(bobSession!, 'groups.kick', {
        'roomId': kicked,
        'userId': aliceSession!.userId,
      });
      await a.restore();
      await _eventually('pokój zniknął', () async {
        final ids = await a.roomIds();
        if (ids.contains(kicked)) return 'nadal na liście';
        if (await a.account.rooms.watchRoom(kicked).first != null) {
          return 'watchRoom nadal go zwraca';
        }
        return ids.contains(kept) ? null : 'zniknął też $kept';
      });
      await a.account.messages.closeRoom(kicked);
      a.expectNoErrors();
    });

    test('usunięcie rodzica wątku w przerwie (t: rm)', () async {
      final rid = await newGroup('watek');
      final parent = await bobSends(rid, 'rodzic');
      final a = await alice();
      await a.account.messages.openRoom(rid);
      await a.account.messages.send(rid, 'odpowiedź', threadId: parent.id);
      await bobSends(rid, 'odpowiedź boba', threadId: parent.id);
      await inSync(a, rid);
      await _eventually(
        'licznik wątku',
        () async => (await a.local(parent.id))?.threadCount == 2
            ? null
            : '${(await a.local(parent.id))?.threadCount}',
      );

      await a.cut();
      await bobRest.deleteMessage(rid: rid, id: parent.id);
      await a.restore();
      await inSync(a, rid);
      final local = (await a.local(parent.id))!;
      expect(local.systemType, 'rm');
      expect(local.text, '');
      a.expectNoErrors();
    });

    test('rooms.cleanHistory w przerwie dla ponad 100 wiadomości', () async {
      final rid = await newGroup('czystka');
      for (var i = 0; i < 120; i++) {
        await bobSends(rid, 'do czystki $i');
      }
      final keep = DateTime.now().toUtc();
      final a = await alice();
      await a.account.messages.openRoom(rid);
      await inSync(a, rid);

      await a.cut();
      final after = await bobSends(rid, 'po czystce');
      try {
        await _raw(bobSession!, 'rooms.cleanHistory', {
          'roomId': rid,
          'oldest': '2000-01-01T00:00:00.000Z',
          'latest': keep.add(const Duration(seconds: 1)).toIso8601String(),
          'inclusive': true,
        });
      } on _HttpError catch (e) {
        // ignore: avoid_print
        print('rooms.cleanHistory dla właściciela grupy: odmowa (${e.status})');
        markTestSkipped(
          'bob jako właściciel nie może wywołać rooms.cleanHistory',
        );
        await a.restore();
        return;
      }
      final remaining = await _fullHistory(aliceRest, rid);
      expect(remaining.keys, contains(after.id));
      expect(remaining.length, lessThan(5));
      await a.restore();
      await inSync(a, rid);
      a.expectNoErrors();
    });

    test('liczniki nieprzeczytanych i wzmianek', () async {
      final rid = await newGroup('liczniki');
      final a = await alice();
      await _eventually(
        'pokój na liście',
        () async => (await a.roomIds()).contains(rid) ? null : 'brak',
      );
      Future<String?> countersProblem() async {
        final remote = (await aliceRest.subscriptions()).updated.singleWhere(
          (s) => s.rid == rid,
        );
        final local =
            (await a.account.rooms.watchRoom(rid).first)!.subscription;
        String shape(Subscription s) =>
            'alert=${s.alert} unread=${s.unread} mentions=${s.userMentions} '
            'group=${s.groupMentions}';
        return shape(local) == shape(remote)
            ? null
            : 'lokalnie ${shape(local)}, serwer ${shape(remote)}';
      }

      await bobSends(rid, 'zwykła');
      await bobSends(rid, '@$_user1 wzmianka');
      await _eventually('liczniki po wiadomościach boba', () async {
        final problem = await countersProblem();
        if (problem != null) return problem;
        final s = (await a.account.rooms.watchRoom(rid).first)!.subscription;
        return s.userMentions > 0 && s.unread > 0 ? null : 'bez wzmianki: $s';
      });
      await a.account.rooms.markRead(rid);
      final s = (await a.account.rooms.watchRoom(rid).first)!.subscription;
      expect((s.unread, s.userMentions, s.alert), (0, 0, false));
      await _eventually('liczniki po markRead', countersProblem);
      a.expectNoErrors();
    });

    test(
      'watchRoom ponad limit subskrypcji: uzupełnienie bez ponownego połączenia',
      timeout: const Timeout(Duration(minutes: 4)),
      () async {
        // 16 pokoi = 48 subskrypcji `stream-notify-room` na jednym połączeniu, a serwer
        // przyjmuje 40 na 40 s: ostatnie pokoje nie dostają `deleteMessage` aż do ponowienia.
        const count = 16;
        final rooms = [for (var i = 0; i < count; i++) await newGroup('lim$i')];
        final toDelete = <String, Message>{};
        for (final rid in rooms) {
          toDelete[rid] = await bobSends(rid, 'zniknie');
          await bobSends(rid, 'zostanie');
        }
        final a = await alice();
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
          await bobRest.deleteMessage(rid: rid, id: toDelete[rid]!.id);
        }
        // Pokoje z działającą subskrypcją dostają usunięcie na żywo.
        Future<List<String>> stale() async => [
          for (final rid in rooms)
            if (await a.local(toDelete[rid]!.id) != null) rid,
        ];
        await _eventually('usunięcia na żywo', () async {
          final left = await stale();
          return left.length < count ? null : 'żadne nie dotarło';
        });
        final limited = await stale();
        expect(
          limited,
          isNotEmpty,
          reason: 'limit serwera nie zadziałał, scenariusz nic nie sprawdza',
        );
        expect(DateTime.now().difference(openedAt), lessThan(_wait));

        for (final rid in rooms) {
          await inSync(a, rid, timeout: const Duration(seconds: 90));
        }
        expect(started, containsAll(limited));
        expect(a.connectedCount, 1, reason: 'bez ponownego połączenia');
        // ignore: avoid_print
        print(
          'limit: ${limited.length} z $count pokoi uzupełnionych po '
          '${DateTime.now().difference(openedAt).inSeconds} s',
        );
        a.expectNoErrors();
      },
    );
  });
}

// --- Alice: konto z synchronizacją ---------------------------------------------

class _Alice {
  _Alice._(this.proxy, this.rest, this.realtime, this.logs, this.me);

  static Future<_Alice> create(
    Session session,
    RcRestApi rest,
    ServerSettings settings, {
    SyncConfig config = const SyncConfig(),
  }) async {
    final proxy = await _Proxy.start(session.baseUrl);
    final logs = <String>[];
    final realtime = DdpRealtime(
      // DDP przez pośrednika, który potrafi zerwać połączenie; REST bezpośrednio.
      session.copyWith(baseUrl: proxy.uri),
      log: logs.add,
    );
    final counting = _CountingRest(rest);
    final client = _Alice._(proxy, counting, realtime, logs, session.userId);
    client.account = SyncedAccount(
      session: session,
      rest: counting,
      realtime: realtime,
      settings: settings,
      executor: NativeDatabase.memory(),
      config: config,
      onError: (error, stackTrace) => client.errors.add('$error\n$stackTrace'),
    );
    client._statuses = realtime.statusChanges.listen(client.statuses.add);
    return client;
  }

  final _Proxy proxy;
  final _CountingRest rest;
  final DdpRealtime realtime;
  late final SyncedAccount account;
  final List<String> logs;
  final String me;
  final errors = <String>[];
  final statuses = <RealtimeStatus>[];
  StreamSubscription<RealtimeStatus>? _statuses;

  int get connectedCount =>
      statuses.where((s) => s == RealtimeStatus.connected).length;

  Future<void> start() async {
    await account.start();
    await _status(RealtimeStatus.connected);
  }

  Future<void> _status(RealtimeStatus wanted) => realtime.statusChanges
      .firstWhere((s) => s == wanted)
      .timeout(
        _wait,
        onTimeout: () => fail('Brak stanu $wanted. Log: ${logs.join('\n')}'),
      );

  /// Przerwa w sieci: zerwane gniazdo, kolejne próby odrzucane.
  Future<void> cut() async {
    proxy.cut();
    await _status(RealtimeStatus.waiting);
  }

  Future<void> restore() async {
    proxy.restore();
    realtime.reconnectNow();
    await _status(RealtimeStatus.connected);
  }

  Future<Message?> local(String id) async {
    final db = account.database;
    final row = await (db.select(
      db.messages,
    )..where((m) => m.id.equals(id))).getSingleOrNull();
    return row == null ? null : decodeMessage(row);
  }

  Future<Set<String>> roomIds() async => {
    for (final entry in await account.rooms.watchRooms().first) entry.rid,
  };

  void expectNoErrors() => expect(errors, isEmpty);

  Future<void> dispose() async {
    await _statuses?.cancel();
    await account.close();
    await proxy.close();
  }
}

/// Pośrednik TCP przed serwerem. [cut] zrywa połączenia i odrzuca nowe aż do [restore].
/// [latency] opóźnia dane od klienta do serwera (z zachowaniem kolejności).
class _Proxy {
  _Proxy._(this._server, this._target);

  static Future<_Proxy> start(Uri target) async {
    final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final proxy = _Proxy._(server, target);
    server.listen(proxy._accept);
    return proxy;
  }

  final ServerSocket _server;
  final Uri _target;
  bool _down = false;
  final _sockets = <Socket>{};
  Duration latency = Duration.zero;

  Uri get uri => _target.replace(host: '127.0.0.1', port: _server.port);

  Future<void> _accept(Socket client) async {
    if (_down) {
      client.destroy();
      return;
    }
    final Socket upstream;
    try {
      upstream = await Socket.connect(_target.host, _target.port);
    } on SocketException {
      client.destroy();
      return;
    }
    _sockets.addAll([client, upstream]);
    void close() {
      client.destroy();
      upstream.destroy();
      _sockets
        ..remove(client)
        ..remove(upstream);
    }

    var sent = Future<void>.value();
    client.listen(
      (data) {
        if (latency == Duration.zero) {
          upstream.add(data);
          return;
        }
        sent = sent.then(
          (_) => Future<void>.delayed(latency, () {
            if (_sockets.contains(upstream)) upstream.add(data);
          }),
        );
      },
      onDone: close,
      onError: (Object _) => close(),
    );
    upstream.listen(client.add, onDone: close, onError: (Object _) => close());
  }

  void cut() {
    _down = true;
    for (final socket in _sockets.toList()) {
      socket.destroy();
    }
    _sockets.clear();
  }

  void restore() => _down = false;

  Future<void> close() async {
    cut();
    await _server.close();
  }
}

/// Liczy wywołania REST (np. żeby sprawdzić, że zdarzenia dotarły bez uzupełniania).
class _CountingRest implements RcRestApi {
  _CountingRest(this._inner);

  final RcRestApi _inner;
  final calls = <String, int>{};

  int count(String method) => calls[method] ?? 0;

  /// Wywołania uzupełniające pokoje.
  int get syncCalls =>
      count('history') + count('updatedMessages') + count('deletedMessages');

  T _count<T>(String method, T Function() call) {
    calls[method] = count(method) + 1;
    return call();
  }

  @override
  Session get session => _inner.session;

  @override
  Future<Me> me() => _count('me', _inner.me);

  @override
  Future<void> logout() => _count('logout', _inner.logout);

  @override
  Future<Delta<Subscription>> subscriptions({DateTime? updatedSince}) => _count(
    'subscriptions',
    () => _inner.subscriptions(updatedSince: updatedSince),
  );

  @override
  Future<Delta<Room>> rooms({DateTime? updatedSince}) =>
      _count('rooms', () => _inner.rooms(updatedSince: updatedSince));

  @override
  Future<Room> room(String rid) => _count('room', () => _inner.room(rid));

  @override
  Future<HistoryPage> history(
    String rid, {
    int count = 50,
    String? older,
    String? newer,
    String? aroundId,
  }) => _count(
    older == null ? 'history' : 'historyOlder',
    () => _inner.history(
      rid,
      count: count,
      older: older,
      newer: newer,
      aroundId: aroundId,
    ),
  );

  @override
  Future<MessageChangesPage> updatedMessages(
    String rid, {
    required String cursor,
    int count = 100,
  }) => _count(
    'updatedMessages',
    () => _inner.updatedMessages(rid, cursor: cursor, count: count),
  );

  @override
  Future<MessageChangesPage> deletedMessages(
    String rid, {
    required String cursor,
    int count = 100,
  }) => _count(
    'deletedMessages',
    () => _inner.deletedMessages(rid, cursor: cursor, count: count),
  );

  @override
  Future<Message?> message(String id) =>
      _count('message', () => _inner.message(id));

  @override
  Future<Message> sendMessage({
    required String id,
    required String rid,
    required String text,
    String? threadId,
    bool showInChannel = false,
  }) => _count(
    'sendMessage',
    () => _inner.sendMessage(
      id: id,
      rid: rid,
      text: text,
      threadId: threadId,
      showInChannel: showInChannel,
    ),
  );

  @override
  Future<Message> updateMessage({
    required String rid,
    required String id,
    required String text,
  }) => _count(
    'updateMessage',
    () => _inner.updateMessage(rid: rid, id: id, text: text),
  );

  @override
  Future<void> deleteMessage({required String rid, required String id}) =>
      _count('deleteMessage', () => _inner.deleteMessage(rid: rid, id: id));

  @override
  Future<void> react({
    required String id,
    required String emoji,
    required bool add,
  }) => _count('react', () => _inner.react(id: id, emoji: emoji, add: add));

  @override
  Future<void> markRead(String rid, {bool includeThreads = false}) => _count(
    'markRead',
    () => _inner.markRead(rid, includeThreads: includeThreads),
  );

  @override
  Future<void> markUnread(String rid) =>
      _count('markUnread', () => _inner.markUnread(rid));

  @override
  Future<void> setFavorite(String rid, {required bool favorite}) =>
      _count('setFavorite', () => _inner.setFavorite(rid, favorite: favorite));

  @override
  Future<void> hideRoom(String rid) =>
      _count('hideRoom', () => _inner.hideRoom(rid));

  @override
  Future<Room> createDirectMessage(List<String> usernames) => _count(
    'createDirectMessage',
    () => _inner.createDirectMessage(usernames),
  );

  @override
  Future<({List<UserRef> users, List<Room> rooms})> spotlight(String query) =>
      _count('spotlight', () => _inner.spotlight(query));

  @override
  Future<Map<String, Set<String>>> permissions() =>
      _count('permissions', _inner.permissions);

  @override
  Future<ServerLicense> license() => _count('license', _inner.license);

  @override
  Future<Map<String, UserPresence>> presence(Set<String> userIds) =>
      _count('presence', () => _inner.presence(userIds));

  @override
  Future<void> setStatus(UserPresence status, {String? text}) =>
      _count('setStatus', () => _inner.setStatus(status, text: text));

  @override
  Future<void> setPreferences(Json preferences) =>
      _count('setPreferences', () => _inner.setPreferences(preferences));

  // --- Pliki i emoji (f3-pliki) ---

  @override
  Future<UploadedFile> uploadMedia(
    String rid, {
    required String fileName,
    required int length,
    required Stream<List<int>> Function() read,
    String? mimeType,
    void Function(int sent, int total)? onProgress,
    RcCancelToken? cancel,
  }) => _count(
    'uploadMedia',
    () => _inner.uploadMedia(
      rid,
      fileName: fileName,
      length: length,
      read: read,
      mimeType: mimeType,
      onProgress: onProgress,
      cancel: cancel,
    ),
  );

  @override
  Future<Message> confirmMedia(
    String rid,
    String fileId, {
    String? text,
    String? description,
    String? threadId,
    String? fileName,
  }) => _count(
    'confirmMedia',
    () => _inner.confirmMedia(
      rid,
      fileId,
      text: text,
      description: description,
      threadId: threadId,
      fileName: fileName,
    ),
  );

  @override
  Future<CustomEmojiChanges> customEmojis({DateTime? updatedSince}) => _count(
    'customEmojis',
    () => _inner.customEmojis(updatedSince: updatedSince),
  );

  // --- Wątki, dyskusje i operacje na wiadomościach ---

  @override
  Future<MessagePage> threadMessages(
    String threadId, {
    int count = 50,
    int offset = 0,
    bool newestFirst = true,
  }) => _count(
    'threadMessages',
    () => _inner.threadMessages(
      threadId,
      count: count,
      offset: offset,
      newestFirst: newestFirst,
    ),
  );

  @override
  Future<ThreadChanges> threadChanges(
    String threadId, {
    required DateTime since,
  }) => _count(
    'threadChanges',
    () => _inner.threadChanges(threadId, since: since),
  );

  @override
  Future<MessagePage> threads(
    String rid, {
    ThreadFilter filter = ThreadFilter.all,
    String? text,
    int count = 25,
    int offset = 0,
  }) => _count(
    'threads',
    () => _inner.threads(
      rid,
      filter: filter,
      text: text,
      count: count,
      offset: offset,
    ),
  );

  @override
  Future<void> readThread(String threadId) =>
      _count('readThread', () => _inner.readThread(threadId));

  @override
  Future<void> followThread(String threadId, {required bool follow}) => _count(
    'followThread',
    () => _inner.followThread(threadId, follow: follow),
  );

  @override
  Future<void> pinMessage(String messageId, {required bool pinned}) =>
      _count('pinMessage', () => _inner.pinMessage(messageId, pinned: pinned));

  @override
  Future<void> starMessage(String messageId, {required bool starred}) => _count(
    'starMessage',
    () => _inner.starMessage(messageId, starred: starred),
  );

  @override
  Future<void> markUnreadFrom(String messageId) =>
      _count('markUnreadFrom', () => _inner.markUnreadFrom(messageId));

  @override
  Future<void> reportMessage(String messageId, String description) => _count(
    'reportMessage',
    () => _inner.reportMessage(messageId, description),
  );

  @override
  Future<MessagePage> pinnedMessages(
    String rid, {
    int count = 25,
    int offset = 0,
  }) => _count(
    'pinnedMessages',
    () => _inner.pinnedMessages(rid, count: count, offset: offset),
  );

  @override
  Future<MessagePage> starredMessages(
    String rid, {
    int count = 25,
    int offset = 0,
  }) => _count(
    'starredMessages',
    () => _inner.starredMessages(rid, count: count, offset: offset),
  );

  @override
  Future<MessagePage> mentionedMessages(
    String rid, {
    int count = 25,
    int offset = 0,
  }) => _count(
    'mentionedMessages',
    () => _inner.mentionedMessages(rid, count: count, offset: offset),
  );

  @override
  Future<MessagePage> searchMessages(
    String rid,
    String text, {
    int count = 25,
    int offset = 0,
  }) => _count(
    'searchMessages',
    () => _inner.searchMessages(rid, text, count: count, offset: offset),
  );

  @override
  Future<Room> createDiscussion({
    required String parentRid,
    required String name,
    String? parentMessageId,
    String? reply,
    List<String> users = const [],
  }) => _count(
    'createDiscussion',
    () => _inner.createDiscussion(
      parentRid: parentRid,
      name: name,
      parentMessageId: parentMessageId,
      reply: reply,
      users: users,
    ),
  );

  // --- Pokoje, członkowie i preferencje (zadanie f4-pokoje) ---

  @override
  Future<void> openRoom(String rid) =>
      _count('openRoom', () => _inner.openRoom(rid));

  @override
  Future<void> leaveRoom(String rid) =>
      _count('leaveRoom', () => _inner.leaveRoom(rid));

  @override
  Future<void> joinRoom(String rid, {String? joinCode}) =>
      _count('joinRoom', () => _inner.joinRoom(rid, joinCode: joinCode));

  @override
  Future<Room> createRoom(CreateRoomRequest request) =>
      _count('createRoom', () => _inner.createRoom(request));

  @override
  Future<bool> roomNameExists(String name) =>
      _count('roomNameExists', () => _inner.roomNameExists(name));

  @override
  Future<Subscription?> subscription(String rid) =>
      _count('subscription', () => _inner.subscription(rid));

  @override
  Future<void> saveRoomSettings(String rid, RoomSettingsChange change) =>
      _count('saveRoomSettings', () => _inner.saveRoomSettings(rid, change));

  @override
  Future<MemberPage> roomMembers(
    String rid,
    RoomType type, {
    String filter = '',
    List<String> statuses = const [],
    int offset = 0,
    int count = 50,
  }) => _count(
    'roomMembers',
    () => _inner.roomMembers(
      rid,
      type,
      filter: filter,
      statuses: statuses,
      offset: offset,
      count: count,
    ),
  );

  @override
  Future<void> setRoomRole(
    String rid,
    RoomType type,
    String userId,
    RoomRole role, {
    required bool granted,
  }) => _count(
    'setRoomRole',
    () => _inner.setRoomRole(rid, type, userId, role, granted: granted),
  );

  @override
  Future<void> inviteToRoom(String rid, RoomType type, String userId) =>
      _count('inviteToRoom', () => _inner.inviteToRoom(rid, type, userId));

  @override
  Future<void> kickFromRoom(String rid, RoomType type, String userId) =>
      _count('kickFromRoom', () => _inner.kickFromRoom(rid, type, userId));

  @override
  Future<FilePage> roomFiles(
    String rid,
    RoomType type, {
    String? typeGroup,
    String? name,
    int offset = 0,
    int count = 50,
  }) => _count(
    'roomFiles',
    () => _inner.roomFiles(
      rid,
      type,
      typeGroup: typeGroup,
      name: name,
      offset: offset,
      count: count,
    ),
  );

  @override
  Future<void> saveRoomNotifications(
    String rid,
    RoomNotificationSettings settings,
  ) => _count(
    'saveRoomNotifications',
    () => _inner.saveRoomNotifications(rid, settings),
  );
}

// --- Porównanie z REST -----------------------------------------------------------

/// Pełna historia pokoju (oś, bez odpowiedzi w wątkach) z REST: id → kształt.
Future<Map<String, String>> _fullHistory(RcRestApi rest, String rid) async {
  final all = <String, String>{};
  String? older;
  var pages = 0;
  do {
    final page = await rest.history(rid, count: 100, older: older);
    for (final m in page.messages) {
      all[m.id] = _shape(m);
    }
    older = page.messages.isEmpty ? null : page.older;
    if (++pages > 50) throw StateError('za dużo stron historii');
  } while (older != null);
  return all;
}

String _shape(Message m) {
  final reactions = [
    for (final e in m.reactions.entries)
      '${e.key}:${([...e.value.usernames]..sort()).join(',')}',
  ]..sort();
  return [
    m.systemType ?? '-',
    m.text,
    m.updatedAt?.millisecondsSinceEpoch,
    m.editedAt?.millisecondsSinceEpoch,
    'tcount=${m.threadCount}',
    reactions.join(' '),
  ].join(' | ');
}

Future<String?> _timelineProblem(_Alice a, RcRestApi rest, String rid) async {
  while (await a.account.messages.loadOlder(rid)) {}
  final timeline = await a.account.messages.watchTimeline(rid).first;
  final unsent = [
    for (final m in timeline)
      if (m.delivery != DeliveryStatus.sent) '${m.text} (${m.delivery.name})',
  ];
  if (unsent.isNotEmpty) return 'niewysłane: $unsent';
  final local = {for (final m in timeline) m.id: _shape(m)};
  final remote = await _fullHistory(rest, rid);
  final problems = <String>[
    for (final id in remote.keys)
      if (!local.containsKey(id)) 'brak $id: ${remote[id]}',
    for (final id in local.keys)
      if (!remote.containsKey(id)) 'nadmiar $id: ${local[id]}',
    for (final id in remote.keys)
      if (local.containsKey(id) && local[id] != remote[id])
        'różnica $id: lokalnie ${local[id]}, serwer ${remote[id]}',
  ];
  return problems.isEmpty ? null : problems.take(10).join('\n');
}

/// Czeka, aż [problem] zwróci null; po [timeout] test pada z ostatnim opisem.
Future<void> _eventually(
  String what,
  Future<String?> Function() problem, {
  Duration timeout = _wait,
  List<String>? logs,
}) async {
  final deadline = DateTime.now().add(timeout);
  while (true) {
    final last = await problem();
    if (last == null) return;
    if (DateTime.now().isAfter(deadline)) {
      fail(
        '$what po ${timeout.inSeconds} s: $last'
        '${logs == null ? '' : '\nLog DDP:\n${logs.join('\n')}'}',
      );
    }
    await Future<void>.delayed(const Duration(milliseconds: 200));
  }
}

// --- Żądania spoza kontraktu -----------------------------------------------------

class _HttpError implements Exception {
  _HttpError(this.status, this.message);
  final int status;
  final String message;

  @override
  String toString() => 'HTTP $status: $message';
}

/// POST na `api/v1/<endpoint>`. Treść żądania nie trafia do błędów (mogłaby zawierać dane konta).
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
      throw _HttpError(response.statusCode, '$endpoint: ${json['error']}');
    }
    return json;
  } finally {
    http.close(force: true);
  }
}

Future<void> _deleteGroup(Session? bob, String rid, Set<String> groups) async {
  if (bob == null || !groups.remove(rid)) return;
  try {
    await _raw(bob, 'groups.delete', {'roomId': rid});
  } on Object catch (error) {
    // ignore: avoid_print
    print('Nie udało się usunąć grupy $rid: $error');
  }
}
