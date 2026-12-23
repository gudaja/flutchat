@Tags(['live'])
library;

import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_rest/rc_rest.dart';
import 'package:test/test.dart';

/// Test na żywym serwerze. Zmienne: `RC_URL`, `RC_TEST_PASSWORD` (hasło kont testowych),
/// opcjonalnie `RC_USER` i `RC_USER2` (domyślnie `alice` i `bob`). Bez nich test się pomija.
///
/// Dane seed tylko czyta (`flutchat-history`). Pisze wyłącznie we własnej grupie prywatnej,
/// którą tworzy na początku i usuwa na końcu.
void main() {
  final env = Platform.environment;
  final url = env['RC_URL'];
  final password = env['RC_TEST_PASSWORD'];
  final user1 = env['RC_USER'] ?? 'alice';
  final user2 = env['RC_USER2'] ?? 'bob';
  final skip = url == null || password == null
      ? 'Brak RC_URL albo RC_TEST_PASSWORD'
      : null;

  group('live', skip: skip, () {
    final server = DioServerApi();
    late Uri baseUrl;
    late DioRestApi alice;
    late DioRestApi bob;
    var aliceLoggedIn = false;
    var bobLoggedIn = false;
    String? groupId;
    var groupDeleted = false;

    late Message sent;
    late String cursorBeforeEdit;

    setUpAll(() async {
      baseUrl = (await server.discover(url!)).baseUrl;
      alice = DioRestApi(
        await server.login(baseUrl, user: user1, password: password!),
      );
      aliceLoggedIn = true;
      bob = DioRestApi(
        await server.login(baseUrl, user: user2, password: password),
      );
      bobLoggedIn = true;
      final created = await _raw(alice.session, 'groups.create', {
        'name': 'f1-rest-live-${newRcId()}',
        'members': [user2],
      });
      groupId = (created['group']! as Json)['_id']! as String;
    });

    tearDownAll(() async {
      if (groupId != null && !groupDeleted && aliceLoggedIn) {
        await _raw(alice.session, 'groups.delete', {'roomId': groupId});
      }
      if (aliceLoggedIn) await alice.logout();
      if (bobLoggedIn) await bob.logout();
      server.close();
    });

    test('wykrycie serwera i wszystkie strony ustawień publicznych', () async {
      final info = await server.discover(url!);
      expect(info.version, matches(RegExp(r'^\d+\.\d+')));
      final settings = await server.publicSettings(baseUrl);
      expect(settings.values.length, greaterThan(100));
      expect(settings.values, contains('Message_MaxAllowedSize'));
    });

    test('usługi zewnętrzne konta z hasłem: żadnych (GET me)', () async {
      final auth = DioExternalAuthApi();
      addTearDown(auth.close);
      final services = await auth.accountServices(alice.session);
      expect(services.external, isFalse);
      expect(services.named, isEmpty);
    });

    test('złe hasło to RcUnauthorizedException', () async {
      await expectLater(
        server.login(
          baseUrl,
          user: 'f1-rest-nieistniejacy',
          password: 'zle-haslo',
        ),
        throwsA(isA<RcUnauthorizedException>()),
      );
    });

    test('me i listy pokoi', () async {
      final me = await alice.me();
      expect(me.username, user1);
      final subs = await alice.subscriptions();
      final rooms = await alice.rooms();
      expect(subs.updated.map((s) => s.rid), contains(groupId));
      expect(rooms.updated.map((r) => r.name), contains('flutchat-history'));
      final room = await alice.room(groupId!);
      expect(room.type, RoomType.privateGroup);
    });

    for (final count in [50, 7]) {
      test('pełna historia flutchat-history wstecz (count $count)', () async {
        final rid = await _historyRoom(alice);
        final ids = <String>{};
        String? older;
        var pages = 0;
        do {
          final page = await alice.history(rid, count: count, older: older);
          ids.addAll(page.messages.map((m) => m.id));
          older = page.older;
          expect(++pages, lessThan(100));
        } while (older != null);
        expect(ids, _seedIds);
      });
    }

    test('pełna historia flutchat-history w przód', () async {
      final rid = await _historyRoom(alice);
      final ids = <String>{};
      String? newer = '0';
      var pages = 0;
      while (newer != null) {
        final page = await alice.history(rid, count: 9, newer: newer);
        ids.addAll(page.messages.map((m) => m.id));
        newer = page.newer;
        expect(++pages, lessThan(100));
      }
      expect(ids, _seedIds);
    });

    for (final count in [3, 7, 13]) {
      test('komplet zmian flutchat-history (count $count)', () async {
        final rid = await _historyRoom(alice);
        final ids = <String>{};
        var cursor = '0';
        var pages = 0;
        while (true) {
          final page = await alice.updatedMessages(
            rid,
            cursor: cursor,
            count: count,
          );
          ids.addAll(page.updated.map((m) => m.id));
          final next = page.next;
          if (next == null) break;
          expect(next, isNot(cursor), reason: 'strona bez postępu');
          cursor = next;
          expect(++pages, lessThan(100));
        }
        expect(ids, containsAll(_seedIds));
      });
    }

    test('wysyłka z własnym id', () async {
      final id = newRcId();
      sent = await alice.sendMessage(id: id, rid: groupId!, text: 'pierwsza');
      expect(sent.id, id);
      expect(sent.rid, groupId);
      expect(sent.author.id, alice.session.userId);
      expect(sent.text, 'pierwsza');
    });

    test('ponowienie z tym samym id zwraca zapisaną wiadomość', () async {
      final again = await alice.sendMessage(
        id: sent.id,
        rid: groupId!,
        text: 'pierwsza',
      );
      expect(again.id, sent.id);
      expect(again.ts, sent.ts);
      final page = await alice.history(groupId!);
      expect(page.messages.where((m) => m.id == sent.id), hasLength(1));
    });

    test('cudze id nie jest uznane za własną wysyłkę', () async {
      await expectLater(
        bob.sendMessage(id: sent.id, rid: groupId!, text: 'podszycie'),
        throwsA(isA<RcApiException>()),
      );
    });

    test('odpowiedź w wątku tylko z tshow trafia do historii pokoju', () async {
      final hidden = await alice.sendMessage(
        id: newRcId(),
        rid: groupId!,
        text: 'w wątku',
        threadId: sent.id,
      );
      final shown = await alice.sendMessage(
        id: newRcId(),
        rid: groupId!,
        text: 'w wątku i w kanale',
        threadId: sent.id,
        showInChannel: true,
      );
      expect(hidden.threadId, sent.id);
      expect(shown.showInChannel, isTrue);
      final ids = (await alice.history(groupId!)).messages.map((m) => m.id);
      expect(ids, contains(shown.id));
      expect(ids, isNot(contains(hidden.id)));
    });

    test('edycja', () async {
      final current = (await alice.message(sent.id))!;
      cursorBeforeEdit = '${current.updatedAt!.millisecondsSinceEpoch}';
      final edited = await alice.updateMessage(
        rid: groupId!,
        id: sent.id,
        text: 'poprawiona',
      );
      expect(edited.text, 'poprawiona');
      expect(edited.isEdited, isTrue);
    });

    test('reakcja dodana i zdjęta', () async {
      await alice.react(id: sent.id, emoji: ':thumbsup:', add: true);
      final withReaction = (await alice.message(sent.id))!;
      expect(withReaction.reactions[':thumbsup:']?.usernames, [user1]);
      await alice.react(id: sent.id, emoji: ':thumbsup:', add: false);
      final without = (await alice.message(sent.id))!;
      expect(without.reactions, isNot(contains(':thumbsup:')));
    });

    test('zmiany po kursorze', () async {
      final updated = <String, Message>{};
      String? next = cursorBeforeEdit;
      var pages = 0;
      while (next != null) {
        final page = await alice.updatedMessages(
          groupId!,
          cursor: next,
          count: 2,
        );
        for (final m in page.updated) {
          updated[m.id] = m;
        }
        next = page.next;
        expect(++pages, lessThan(20));
      }
      expect(updated[sent.id]?.text, 'poprawiona');
      expect(updated[sent.id]?.reactions, isEmpty);
    });

    test('usunięcie i usunięte po kursorze', () async {
      final doomed = await alice.sendMessage(
        id: newRcId(),
        rid: groupId!,
        text: 'do usunięcia',
      );
      final cursor = '${doomed.updatedAt!.millisecondsSinceEpoch - 1}';
      await alice.deleteMessage(rid: groupId!, id: doomed.id);
      expect(await alice.message(doomed.id), isNull);
      final deleted = <String>{};
      String? next = cursor;
      var pages = 0;
      while (next != null) {
        final page = await alice.deletedMessages(groupId!, cursor: next);
        deleted.addAll(page.deleted.map((d) => d.id));
        next = page.next;
        expect(++pages, lessThan(20));
      }
      expect(deleted, contains(doomed.id));
      await expectLater(
        alice.deleteMessage(rid: groupId!, id: doomed.id),
        throwsA(isA<RcApiException>()),
      );
    });

    test('usunięty rodzic wątku zostaje jako wiadomość systemowa rm', () async {
      await alice.deleteMessage(rid: groupId!, id: sent.id);
      final root = await alice.message(sent.id);
      expect(root?.systemType, 'rm');
      expect(root?.threadCount, 2);
    });

    test('odczyt, ulubione, ukrycie', () async {
      await bob.sendMessage(id: newRcId(), rid: groupId!, text: 'od boba');
      await alice.markUnread(groupId!);
      await alice.markRead(groupId!, includeThreads: true);
      await alice.setFavorite(groupId!, favorite: true);
      await alice.setFavorite(groupId!, favorite: false);
      await alice.hideRoom(groupId!);
      final sub = (await alice.subscriptions()).updated.singleWhere(
        (s) => s.rid == groupId,
      );
      expect(sub.open, isFalse);
      expect(sub.favorite, isFalse);
      expect(sub.unread, 0);
    });

    test('rozmowa bezpośrednia, wyszukiwanie, uprawnienia, obecność', () async {
      final dm = await alice.createDirectMessage([user2]);
      expect(dm.type, RoomType.direct);
      expect(dm.usernames, containsAll([user1, user2]));
      final found = await alice.spotlight(user2);
      expect(found.users.map((u) => u.username), contains(user2));
      final permissions = await alice.permissions();
      expect(permissions['delete-own-message'], contains('user'));
      final presence = await alice.presence({bob.session.userId});
      expect(presence.keys, [bob.session.userId]);
    });

    test(
      'licencja dla konta bez praw administratora, logo i wersja serwera',
      () async {
        // Serwer testowy działa bez licencji: endpoint odpowiada, moduły są puste.
        final license = await alice.license();
        expect(license.status, LicenseStatus.community);
        expect(license.modules, isEmpty);

        final info = await server.discover(url!);
        expect(info.versionSupport, ServerVersionSupport.supported);
        expect(info.name, isNotEmpty);
        final logo = info.logo!;
        expect(logo.url.toString(), startsWith(baseUrl.toString()));
        expect(logo.isSvg, logo.url.path.endsWith('.svg'));
        // Logo pod podanym adresem naprawdę istnieje.
        final image = await Dio().getUri<List<int>>(
          logo.url,
          options: Options(responseType: ResponseType.bytes),
        );
        expect(image.statusCode, 200);
        expect(image.data, isNotEmpty);
      },
    );

    test('brak dostępu do cudzej grupy', () async {
      final created = await _raw(bob.session, 'groups.create', {
        'name': 'f1-rest-live-${newRcId()}',
      });
      final rid = (created['group']! as Json)['_id']! as String;
      try {
        await expectLater(alice.history(rid), throwsA(isA<RcException>()));
      } finally {
        await _raw(bob.session, 'groups.delete', {'roomId': rid});
      }
    });

    test('usunięcie grupy i wylogowanie jednej sesji', () async {
      await _raw(alice.session, 'groups.delete', {'roomId': groupId});
      groupDeleted = true;
      await alice.logout();
      aliceLoggedIn = false;
      await expectLater(alice.me(), throwsA(isA<RcUnauthorizedException>()));
      // Druga sesja innego użytkownika działa dalej.
      expect((await bob.me()).username, user2);
    });
  });
}

final _seedIds = {
  for (var i = 1; i <= 130; i++) 'seedhist${i.toString().padLeft(4, '0')}',
};

Future<String> _historyRoom(DioRestApi api) async {
  final rooms = await api.rooms();
  return rooms.updated.singleWhere((r) => r.name == 'flutchat-history').id;
}

/// Żądanie spoza kontraktu (tworzenie i usuwanie grupy testowej).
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
