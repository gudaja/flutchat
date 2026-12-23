@Tags(['live'])
@Timeout(Duration(minutes: 3))
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_rest/rc_rest.dart';
import 'package:test/test.dart';

/// Stronicowanie `chat.syncMessages` przy masowych zmianach na żywym serwerze.
///
/// Zmienne: `RC_URL`, `RC_ADMIN_PASSWORD`, opcjonalnie `RC_ADMIN_USER` (domyślnie `rcadmin`).
/// Bez nich test się pomija. Administrator zakłada i usuwa tymczasowe konto `f12-sync-…`, które samo
/// zmienia nazwę (`Accounts_AllowUsernameChange`); ustawień serwera test nie zmienia. Pisze tylko we własnej grupie, usuwanej na końcu.
void main() {
  final env = Platform.environment;
  final url = env['RC_URL'];
  final adminPassword = env['RC_ADMIN_PASSWORD'];
  final adminUser = env['RC_ADMIN_USER'] ?? 'rcadmin';
  final skip = url == null || adminPassword == null
      ? 'Brak RC_URL albo RC_ADMIN_PASSWORD'
      : null;

  group('live synchronizacja zmian', skip: skip, () {
    final server = DioServerApi();
    late Session admin;
    late DioRestApi user;
    String? userId;
    String? groupId;
    final sent = <Message>[];

    setUpAll(() async {
      final baseUrl = (await server.discover(url!)).baseUrl;
      admin = await server.login(
        baseUrl,
        user: adminUser,
        password: adminPassword!,
      );
      final username = 'f12-sync-${_random(3)}';
      final password = 'Aa1!${_random(8)}';
      final created = await _raw(admin, 'users.create', {
        'username': username,
        'email': '$username@example.com',
        'name': 'F12 sync',
        'password': password,
        'verified': true,
        'requirePasswordChange': false,
        'sendWelcomeEmail': false,
      });
      userId = (created['user']! as Json)['_id']! as String;
      user = DioRestApi(
        await server.login(baseUrl, user: username, password: password),
      );
      final group = await _raw(user.session, 'groups.create', {
        'name': 'f12-sync-${_random(4)}',
      });
      groupId = (group['group']! as Json)['_id']! as String;
      for (var i = 0; i < 12; i++) {
        sent.add(
          await user.sendMessage(id: newRcId(), rid: groupId!, text: 'm$i'),
        );
      }
    });

    tearDownAll(() async {
      if (groupId != null) {
        await _raw(admin, 'rooms.delete', {
          'roomId': groupId,
        }).catchError((Object _) => const <String, Object?>{});
      }
      if (userId != null) {
        await _raw(admin, 'users.delete', {
          'userId': userId,
        }).catchError((Object _) => const <String, Object?>{});
      }
      await _raw(
        admin,
        'logout',
        const {},
      ).catchError((Object _) => const <String, Object?>{});
      server.close();
    });

    test(
      'zmiana nazwy nadaje wiadomościom jeden czas: strony po 3 nic nie gubią',
      () async {
        final before = sent
            .map((m) => m.updatedAt!.millisecondsSinceEpoch)
            .reduce(max);
        // `Messages.updateAllUsernamesByUserId`: jedno `updateMany`, jeden `_updatedAt`.
        // Zmiana przez administratora wymaga 2FA hasłem, więc konto zmienia nazwę samo.
        await _raw(user.session, 'users.updateOwnBasicInfo', {
          'data': {'username': 'f12-sync-${_random(3)}'},
        });
        final ids = <String>{};
        final times = <int>{};
        String? cursor = '$before';
        var pages = 0;
        while (cursor != null) {
          final page = await user.updatedMessages(
            groupId!,
            cursor: cursor,
            count: 3,
          );
          ids.addAll(page.updated.map((m) => m.id));
          times.addAll(
            page.updated.map((m) => m.updatedAt!.millisecondsSinceEpoch),
          );
          expect(page.next, isNot(cursor), reason: 'strona bez postępu');
          cursor = page.next;
          expect(++pages, lessThan(10));
        }
        expect(ids, containsAll(sent.map((m) => m.id)));
        // Bez tego test niczego by nie dowodził.
        expect(times.length, lessThan(sent.length - 3));
      },
    );

    test('usunięcia od najnowszej: strony po 2 nic nie gubią', () async {
      final doomed = sent.sublist(4);
      final latest = await user.message(sent.last.id);
      final cursor = '${latest!.updatedAt!.millisecondsSinceEpoch}';
      // Serwer sortuje usunięte po `_updatedAt` wiadomości, a kursor liczy z `_deletedAt`.
      for (final message in doomed.reversed) {
        await user.deleteMessage(rid: groupId!, id: message.id);
      }
      final deleted = <String>{};
      String? next = cursor;
      var pages = 0;
      while (next != null) {
        final page = await user.deletedMessages(
          groupId!,
          cursor: next,
          count: 2,
        );
        deleted.addAll(page.deleted.map((d) => d.id));
        next = page.next;
        expect(++pages, lessThan(10));
      }
      expect(deleted, containsAll(doomed.map((m) => m.id)));
    });
  });
}

String _random(int bytes) {
  final random = Random.secure();
  return [
    for (var i = 0; i < bytes; i++)
      random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ].join();
}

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
