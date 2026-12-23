@Tags(['live'])
@Timeout(Duration(minutes: 3))
library;

import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_rest/rc_rest.dart';
import 'package:test/test.dart';

/// Komendy slash na żywym serwerze. Zmienne jak w `live_test.dart`: `RC_URL`,
/// `RC_TEST_PASSWORD`, opcjonalnie `RC_USER`. Alice zakłada własną grupę, usuwaną na końcu
/// także po błędzie.
void main() {
  final env = Platform.environment;
  final url = env['RC_URL'];
  final password = env['RC_TEST_PASSWORD'];
  final user1 = env['RC_USER'] ?? 'alice';
  final skip = url == null || password == null
      ? 'Brak RC_URL albo RC_TEST_PASSWORD'
      : null;

  group('live komendy slash', skip: skip, () {
    final server = DioServerApi();
    DioRestApi? alice;
    String? rid;

    setUpAll(() async {
      final baseUrl = (await server.discover(url!)).baseUrl;
      alice = DioRestApi(
        await server.login(baseUrl, user: user1, password: password!),
      );
      final created = await _raw(alice!.session, 'groups.create', {
        'name': 'f6-komendy-rest-${newRcId()}',
      });
      rid = (created['group']! as Json)['_id']! as String;
    });

    tearDownAll(() async {
      if (rid != null) {
        await _raw(alice!.session, 'groups.delete', {
          'roomId': rid,
        }).catchError((Object _) => const <String, Object?>{});
      }
      await alice?.logout();
      alice?.close();
      server.close();
    });

    test('commands.list: wszystkie strony, z uprawnieniami', () async {
      final all = <SlashCommand>[];
      while (true) {
        final page = await alice!.commands(offset: all.length, count: 10);
        expect(page.appsLoaded, isTrue);
        all.addAll(page.commands);
        if (page.commands.isEmpty || all.length >= page.total) break;
      }
      final names = all.map((c) => c.command).toSet();
      expect(names, containsAll(['topic', 'invite', 'shrug', 'join']));
      expect(names.length, all.length, reason: 'strony bez powtórzeń');
      final archive = all.firstWhere((c) => c.command == 'archive');
      expect(archive.permissions, contains('archive-room'));
    });

    test('commands.run: komenda serwera zmienia temat pokoju', () async {
      await alice!.runCommand(
        SlashCommandCall(command: 'topic', params: 'temat f6', roomId: rid!),
      );
      final info = await _get(alice!.session, 'groups.info', {'roomId': rid!});
      expect((info['group']! as Json)['topic'], 'temat f6');
    });

    test('commands.run: nieznana komenda i zły wątek', () async {
      await expectLater(
        alice!.runCommand(
          SlashCommandCall(
            command: 'nie-ma-${newRcId()}',
            params: '',
            roomId: rid!,
          ),
        ),
        throwsA(
          isA<RcApiException>().having(
            (e) => e.message,
            'message',
            contains(CommandErrorMessages.notFound),
          ),
        ),
      );
      await expectLater(
        alice!.runCommand(
          SlashCommandCall(
            command: 'shrug',
            params: '',
            roomId: rid!,
            threadId: 'nie-ma-takiego',
          ),
        ),
        throwsA(
          isA<RcApiException>().having(
            (e) => e.message,
            'message',
            contains(CommandErrorMessages.invalidThread),
          ),
        ),
      );
    });

    test('commands.preview: komenda bez podglądu jest odrzucana', () async {
      await expectLater(
        alice!.commandPreview('topic', 'x', rid!),
        throwsA(isA<RcException>()),
      );
    });
  });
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

Future<Json> _get(Session session, String endpoint, Json query) async {
  final response = await Dio().getUri<String>(
    apiUri(session.baseUrl, endpoint).replace(queryParameters: query),
    options: Options(
      responseType: ResponseType.plain,
      headers: {'X-User-Id': session.userId, 'X-Auth-Token': session.authToken},
    ),
  );
  return jsonDecode(response.data!) as Json;
}
