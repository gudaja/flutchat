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
import 'dart:io';

import 'package:rc_core/rc_core.dart';
import 'package:rc_data/rc_data.dart';
import 'package:rc_rest/rc_rest.dart';
import 'package:test/test.dart';

import 'support/live_support.dart';

final _env = Platform.environment;
final _url = _env['RC_URL'];
final _password = _env['RC_TEST_PASSWORD'];
final _user1 = _env['RC_USER'] ?? 'alice';
final _user2 = _env['RC_USER2'] ?? 'bob';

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
        await deleteGroup(bobSession, rid, groups);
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
      final created = await rawPost(bobSession!, 'groups.create', {
        'name': 'f2-sync-$label-${newRcId().substring(0, 8).toLowerCase()}',
        'members': [_user1],
      });
      final rid = (created['group']! as Json)['_id']! as String;
      groups.add(rid);
      addTearDown(() => deleteGroup(bobSession, rid, groups));
      return rid;
    }

    Future<LiveClient> alice({
      Duration latency = Duration.zero,
      SyncConfig config = const SyncConfig(),
    }) async {
      final client = await LiveClient.create(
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
      LiveClient a,
      String rid,
      String threadId,
    ) => eventually('wątek $threadId', () async {
      final threads = a.account.threads;
      while (await threads.loadOlderReplies(rid, threadId)) {}
      final snapshot = await threads.watchThread(rid, threadId).first;
      final local = [
        for (final m in snapshot.replies)
          if (m.delivery == DeliveryStatus.sent) '${m.id} ${messageShape(m)}',
      ];
      final page = await aliceRest.threadMessages(
        threadId,
        count: 100,
        newestFirst: false,
      );
      final remote = [
        for (final m in page.messages) '${m.id} ${messageShape(m)}',
      ];
      final parent = await aliceRest.message(threadId);
      if (snapshot.parent == null ||
          messageShape(snapshot.parent!) != messageShape(parent!)) {
        return 'rodzic: lokalnie ${snapshot.parent}, serwer $parent';
      }
      return '$local' == '$remote' ? null : 'lokalnie $local\nserwer $remote';
    }, logs: a.logs);

    /// Oś w bazie alice równa pełnej historii z REST.
    Future<void> inSync(
      LiveClient a,
      String rid, {
      Duration timeout = liveWait,
    }) => eventually(
      'oś pokoju $rid',
      () => timelineProblem(a, aliceRest, rid),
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
        await eventually(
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
        await eventually('wątek nieprzeczytany', () async {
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
        await eventually('bez obserwowania', () async {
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
      await eventually(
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
      await eventually('edycja w oknie', () async {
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
        await eventually('nieprzeczytane od wiadomości', () async {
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
      await eventually(
        'usuwana dotarła',
        () async =>
            await a.local(toDelete.id) == null ? 'brak ${toDelete.id}' : null,
      );
      await bobRest.deleteMessage(rid: rid, id: toDelete.id);
      final ownDeleted = await a.account.messages.send(rid, 'moja usunięta');
      await eventually(
        'moja wysłana',
        () async => (await a.local(ownDeleted))?.delivery == DeliveryStatus.sent
            ? null
            : 'wysyłana',
      );
      await a.account.messages.delete(ownDeleted);
      await inSync(a, rid);
      // Wszystko dotarło zdarzeniami: bez ponownego uzupełniania przez REST. Chyba że serwer
      // ograniczył subskrypcje (limit na użytkownika, wspólny z innymi testami): wtedy
      // klient uzupełnia dane jeszcze raz i to jest poprawne.
      if (!a.logs.any((line) => line.contains('limit subskrypcji'))) {
        expect(a.rest.syncCalls, restCalls);
        expect(a.connectedCount, 1);
      }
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
      await eventually(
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
      await eventually(
        'oba pokoje na liście',
        () async => (await a.roomIds()).containsAll([kept, kicked])
            ? null
            : '${await a.roomIds()}',
      );
      await a.account.messages.openRoom(kicked);
      await inSync(a, kicked);

      await a.cut();
      await rawPost(bobSession!, 'groups.kick', {
        'roomId': kicked,
        'userId': aliceSession!.userId,
      });
      await a.restore();
      await eventually('pokój zniknął', () async {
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
      await eventually(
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
        await rawPost(bobSession!, 'rooms.cleanHistory', {
          'roomId': rid,
          'oldest': '2000-01-01T00:00:00.000Z',
          'latest': keep.add(const Duration(seconds: 1)).toIso8601String(),
          'inclusive': true,
        });
      } on HttpError catch (e) {
        // ignore: avoid_print
        print('rooms.cleanHistory dla właściciela grupy: odmowa (${e.status})');
        markTestSkipped(
          'bob jako właściciel nie może wywołać rooms.cleanHistory',
        );
        await a.restore();
        return;
      }
      final remaining = await fullHistory(aliceRest, rid);
      expect(remaining.keys, contains(after.id));
      expect(remaining.length, lessThan(5));
      await a.restore();
      await inSync(a, rid);
      a.expectNoErrors();
    });

    test('liczniki nieprzeczytanych i wzmianek', () async {
      final rid = await newGroup('liczniki');
      final a = await alice();
      await eventually(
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
      await eventually('liczniki po wiadomościach boba', () async {
        final problem = await countersProblem();
        if (problem != null) return problem;
        final s = (await a.account.rooms.watchRoom(rid).first)!.subscription;
        return s.userMentions > 0 && s.unread > 0 ? null : 'bez wzmianki: $s';
      });
      await a.account.rooms.markRead(rid);
      final s = (await a.account.rooms.watchRoom(rid).first)!.subscription;
      expect((s.unread, s.userMentions, s.alert), (0, 0, false));
      await eventually('liczniki po markRead', countersProblem);
      a.expectNoErrors();
    });
  });
}
