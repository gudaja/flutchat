@Tags(['live'])
@Timeout(Duration(minutes: 3))
library;

import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_rest/rc_rest.dart';
import 'package:test/test.dart';

/// Wątki, dyskusje i rzadsze operacje na wiadomościach na żywym serwerze. Zmienne jak w
/// `live_test.dart`: `RC_URL`, `RC_TEST_PASSWORD`, opcjonalnie `RC_USER` i `RC_USER2`.
///
/// Bob zakłada własną grupę prywatną z alice (bob jest jej właścicielem, więc może przypinać).
/// Grupa i dyskusje są usuwane na końcu, także po błędzie.
void main() {
  final env = Platform.environment;
  final url = env['RC_URL'];
  final password = env['RC_TEST_PASSWORD'];
  final user1 = env['RC_USER'] ?? 'alice';
  final user2 = env['RC_USER2'] ?? 'bob';
  final skip = url == null || password == null
      ? 'Brak RC_URL albo RC_TEST_PASSWORD'
      : null;

  group('live wątki i operacje', skip: skip, () {
    final server = DioServerApi();
    DioRestApi? alice;
    DioRestApi? bob;
    String? rid;
    final discussions = <(DioRestApi, String)>[];

    late Message parent;
    final replies = <Message>[];

    setUpAll(() async {
      final baseUrl = (await server.discover(url!)).baseUrl;
      alice = DioRestApi(
        await server.login(baseUrl, user: user1, password: password!),
      );
      bob = DioRestApi(
        await server.login(baseUrl, user: user2, password: password),
      );
      final created = await _raw(bob!.session, 'groups.create', {
        'name': 'f3-watki-rest-${newRcId()}',
        'members': [user1],
      });
      rid = (created['group']! as Json)['_id']! as String;
      parent = await _send(alice!, rid!, 'rodzic wątku');
      for (var i = 0; i < 7; i++) {
        replies.add(
          await _send(bob!, rid!, 'odpowiedź $i', threadId: parent.id),
        );
      }
    });

    tearDownAll(() async {
      // Najlepszym wysiłkiem: błąd jednego kroku nie blokuje pozostałych.
      for (final (api, id) in discussions) {
        await _raw(api.session, 'groups.delete', {
          'roomId': id,
        }).catchError((Object _) => const <String, Object?>{});
      }
      if (rid != null) {
        await _raw(bob!.session, 'groups.delete', {
          'roomId': rid,
        }).catchError((Object _) => const <String, Object?>{});
      }
      await alice?.logout();
      await bob?.logout();
      alice?.close();
      bob?.close();
      server.close();
    });

    test('odpowiedzi stronami od najnowszej i od najstarszej', () async {
      final ids = <String>[];
      var offset = 0;
      int? total;
      do {
        final page = await alice!.threadMessages(
          parent.id,
          count: 3,
          offset: offset,
        );
        total = page.total;
        ids.addAll(page.messages.map((m) => m.id));
        offset += page.messages.length;
        expect(page.messages.every((m) => m.threadId == parent.id), isTrue);
      } while (offset < total!);
      expect(total, 7);
      expect(ids, replies.reversed.map((m) => m.id));
      final oldest = await alice!.threadMessages(
        parent.id,
        count: 2,
        newestFirst: false,
      );
      expect(oldest.messages.map((m) => m.id), [replies[0].id, replies[1].id]);
    });

    test('zmiany w wątku: edycja i usunięcie po czasie', () async {
      final before = (await alice!.message(replies[1].id))!;
      final since = before.updatedAt!.add(const Duration(milliseconds: 1));
      await bob!.updateMessage(
        rid: rid!,
        id: replies[2].id,
        text: 'poprawiona',
      );
      await bob!.deleteMessage(rid: rid!, id: replies[1].id);
      final changes = await alice!.threadChanges(parent.id, since: since);
      expect(changes.updated.map((m) => m.id), contains(replies[2].id));
      expect(changes.removed.map((r) => r.id), [replies[1].id]);
      expect(changes.removed.single.deletedAt, isNotNull);
      replies.removeAt(1);
    });

    test(
      'lista wątków, obserwowanie i nieprzeczytane zgodne z subskrypcją',
      () async {
        final all = await alice!.threads(rid!);
        expect(all.messages.map((m) => m.id), [parent.id]);
        expect(all.total, 1);
        expect(all.messages.single.threadCount, replies.length);
        // Alice zaczęła wątek, więc go obserwuje; odpowiedź boba ze wzmianką.
        await _send(bob!, rid!, '@$user1 zobacz', threadId: parent.id);
        var sub = await _subscription(alice!, rid!);
        expect(sub.unreadThreads, [parent.id]);
        expect(sub.unreadThreadMentions, [parent.id]);
        final unread = await alice!.threads(rid!, filter: ThreadFilter.unread);
        expect(unread.messages.map((m) => m.id), [parent.id]);
        await alice!.readThread(parent.id);
        sub = await _subscription(alice!, rid!);
        expect(sub.unreadThreads, isEmpty);
        expect(sub.unreadThreadMentions, isEmpty);
        expect(
          (await alice!.threads(rid!, filter: ThreadFilter.unread)).total,
          0,
        );

        await alice!.followThread(parent.id, follow: false);
        expect(
          (await alice!.message(parent.id))!.threadParticipants,
          isNot(contains(alice!.session.userId)),
        );
        expect(
          (await alice!.threads(rid!, filter: ThreadFilter.following)).total,
          0,
        );
        await alice!.followThread(parent.id, follow: true);
        expect(
          (await alice!.message(parent.id))!.threadParticipants,
          contains(alice!.session.userId),
        );
        final found = await alice!.threads(rid!, text: 'rodzic');
        expect(found.messages.map((m) => m.id), [parent.id]);
        expect((await alice!.threads(rid!, text: 'brak-takiego')).total, 0);
      },
    );

    test('przypinanie, gwiazdki, wzmianki i wyszukiwanie', () async {
      final target = await _send(bob!, rid!, 'do przypięcia');
      await expectLater(
        alice!.pinMessage(target.id, pinned: true),
        throwsA(isA<RcForbiddenException>()),
      );
      await bob!.pinMessage(target.id, pinned: true);
      expect((await alice!.message(target.id))!.pinned, isTrue);
      final pinned = await alice!.pinnedMessages(rid!);
      expect(pinned.messages.map((m) => m.id), [target.id]);
      expect(pinned.total, 1);
      await bob!.pinMessage(target.id, pinned: false);
      expect((await alice!.pinnedMessages(rid!)).total, 0);

      // Kolejność: przypięte od najstarszej wiadomości (serwer nie sortuje), niezależnie od
      // kolejności przypinania; gwiazdki od najnowszej.
      final older = await _send(bob!, rid!, 'starsza przypięta');
      final newer = await _send(bob!, rid!, 'nowsza przypięta');
      for (final message in [newer, older]) {
        await bob!.pinMessage(message.id, pinned: true);
        await alice!.starMessage(message.id, starred: true);
      }
      expect((await alice!.pinnedMessages(rid!)).messages.map((m) => m.id), [
        older.id,
        newer.id,
      ]);
      expect((await alice!.starredMessages(rid!)).messages.map((m) => m.id), [
        newer.id,
        older.id,
      ]);
      for (final message in [newer, older]) {
        await bob!.pinMessage(message.id, pinned: false);
        await alice!.starMessage(message.id, starred: false);
      }

      await alice!.starMessage(target.id, starred: true);
      expect((await alice!.message(target.id))!.starred.map((u) => u.id), [
        alice!.session.userId,
      ]);
      expect((await alice!.starredMessages(rid!)).messages.map((m) => m.id), [
        target.id,
      ]);
      await alice!.starMessage(target.id, starred: false);
      expect((await alice!.starredMessages(rid!)).total, 0);

      final mentioned = await alice!.mentionedMessages(rid!);
      expect(mentioned.messages.map((m) => m.text), ['@$user1 zobacz']);

      final first = await alice!.searchMessages(rid!, 'odpowiedź', count: 2);
      final second = await alice!.searchMessages(
        rid!,
        'odpowiedź',
        count: 2,
        offset: 2,
      );
      expect(first.total, isNull);
      expect(first.messages, hasLength(2));
      expect({
        ...first.messages.map((m) => m.id),
        ...second.messages.map((m) => m.id),
      }, hasLength(4));
      expect(first.messages.every((m) => m.threadId == parent.id), isTrue);
    });

    test('nieprzeczytane od wiadomości i zgłoszenie', () async {
      final own = await _send(alice!, rid!, 'moja');
      final theirs = await _send(bob!, rid!, 'od boba');
      await alice!.markRead(rid!);
      await expectLater(
        alice!.markUnreadFrom(own.id),
        throwsA(isA<RcForbiddenException>()),
      );
      await alice!.markUnreadFrom(theirs.id);
      final sub = await _subscription(alice!, rid!);
      expect(sub.alert, isTrue);
      expect(sub.lastSeen!.isBefore(theirs.ts), isTrue);
      await alice!.reportMessage(theirs.id, 'test f3-watki');
    });

    test('dyskusja z pokoju i z wiadomości', () async {
      final source = await _send(bob!, rid!, 'temat dyskusji');
      final fromMessage = await alice!.createDiscussion(
        parentRid: rid!,
        name: 'dyskusja z wiadomości',
        parentMessageId: source.id,
        reply: 'pierwsza w dyskusji',
        users: [user2],
      );
      discussions.add((alice!, fromMessage.id));
      expect(fromMessage.parentRoomId, rid);
      expect(fromMessage.friendlyName, 'dyskusja z wiadomości');
      final fromRoom = await bob!.createDiscussion(
        parentRid: rid!,
        name: 'dyskusja z pokoju',
      );
      discussions.add((bob!, fromRoom.id));
      final history = await alice!.history(rid!, count: 10);
      final tiles = history.messages
          .where((m) => m.systemType == 'discussion-created')
          .toList();
      expect(tiles.map((m) => m.discussionId), {fromRoom.id, fromMessage.id});
      final tile = tiles.firstWhere((m) => m.discussionId == fromMessage.id);
      expect(tile.text, 'dyskusja z wiadomości');
      expect(tile.discussionCount, 1);
      expect(tile.discussionLastMessageAt, isNotNull);
      final listed = await alice!.discussions(rid!);
      expect(listed.discussions.map((d) => d.id), {
        fromRoom.id,
        fromMessage.id,
      });
      expect(listed.total, 2);
      final found = await alice!.discussions(rid!, text: 'z pokoju');
      expect(found.discussions.map((d) => d.id), [fromRoom.id]);
    });
  });
}

Future<Message> _send(
  DioRestApi api,
  String rid,
  String text, {
  String? threadId,
}) => api.sendMessage(id: newRcId(), rid: rid, text: text, threadId: threadId);

Future<Subscription> _subscription(DioRestApi api, String rid) async =>
    (await api.subscriptions()).updated.singleWhere((s) => s.rid == rid);

/// Żądanie poza [RcRestApi] (zakładanie i usuwanie grup testowych).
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
