/// Awatar bez zdjęcia rysowany przez `RcAvatar` ma ten sam kolor i inicjał co obraz
/// zastępczy serwera.
///
/// `RC_URL=http://127.0.0.1:3000 RC_TEST_PASSWORD=… flutter test -t live
/// test/media/avatar_live_test.dart`, opcjonalnie `RC_USER` (domyślnie `alice`).
/// Pyta z danymi logowania w cookie, jak aplikacja: bez nich serwer z blokadą
/// awatarów rysuje inicjał z samego adresu. Zakłada własną grupę i dyskusję, usuwane
/// na końcu.
@Tags(['live'])
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_rest/rc_rest.dart';
import 'package:rc_ui/rc_ui.dart';

Future<(Color, String)> _serverLetters(Session session, String path) async {
  final client = HttpClient();
  try {
    final base = session.baseUrl;
    final request = await client.getUrl(
      base.replace(path: '${base.path}$path'.replaceAll('//', '/')),
    );
    request.headers.set(
      'cookie',
      'rc_uid=${session.userId}; rc_token=${session.authToken}',
    );
    final response = await request.close();
    final svg = await response.transform(utf8.decoder).join();
    expect(response.headers.contentType?.mimeType, 'image/svg+xml');
    final fill = RegExp('<rect[^>]*fill="#([0-9A-Fa-f]{6})"').firstMatch(svg)!;
    final text = RegExp(
      r'<text[^>]*>\s*(.*?)\s*</text>',
      dotAll: true,
    ).firstMatch(svg)!;
    return (
      Color(0xFF000000 | int.parse(fill.group(1)!, radix: 16)),
      text.group(1)!,
    );
  } finally {
    client.close();
  }
}

/// Żądanie REST bez klienta aplikacji (zakładanie i usuwanie własnych pokoi).
Future<Json> _post(Session session, String endpoint, Json body) async {
  final http = HttpClient();
  try {
    final request = await http.postUrl(apiUri(session.baseUrl, endpoint));
    request.headers
      ..set('X-User-Id', session.userId)
      ..set('X-Auth-Token', session.authToken)
      ..contentType = ContentType.json;
    request.write(jsonEncode(body));
    final response = await request.close();
    final text = await response.transform(utf8.decoder).join();
    expect(response.statusCode, 200, reason: '$endpoint: $text');
    return jsonDecode(text) as Json;
  } finally {
    http.close();
  }
}

void main() {
  final env = Platform.environment;
  final url = env['RC_URL'];
  final password = env['RC_TEST_PASSWORD'];
  final user = env['RC_USER'] ?? 'alice';
  final components = RcThemes.light().components;

  (Color, String) drawn(String name) =>
      (RcAvatar.colorsFor(name, components).$1, RcAvatar.initialOf(name));

  test(
    'kolor i inicjał jak w SVG serwera',
    skip: url == null || password == null
        ? 'Brak RC_URL albo RC_TEST_PASSWORD'
        : null,
    () async {
      final serverApi = DioServerApi();
      final base = (await serverApi.discover(url!)).baseUrl;
      final session = await serverApi.login(
        base,
        user: user,
        password: password!,
      );
      String? group;
      String? discussion;
      try {
        // Różne długości (kolor to długość modulo 6), cyfra, podkreślenie, myślnik.
        for (final name in [
          'a',
          'ab',
          'abc',
          'abcd',
          'alice',
          'abcdef',
          'bob',
          'xyz-abc',
          '123',
          '_x',
          'flutchat-test-nobody',
        ]) {
          expect(
            await _serverLetters(session, '/avatar/$name'),
            drawn(name),
            reason: name,
          );
        }

        // Pokój bez obrazu: z nazwy, nie z identyfikatora (24 znaki, kolor 0). Długość
        // nazwy daje inny kolor niż identyfikator.
        final name = 'r-avatar-${newRcId().substring(0, 4)}';
        final created = await _post(session, 'groups.create', {'name': name});
        group = (created['group']! as Json)['_id']! as String;
        expect(
          await _serverLetters(session, '/avatar/room/$group'),
          drawn(name),
        );
        expect(drawn(name), isNot(drawn(group)));

        // Dyskusja bez obrazu: awatar pokoju nadrzędnego.
        final made = await _post(session, 'rooms.createDiscussion', {
          'prid': group,
          't_name': 'Qwerty',
        });
        discussion = (made['discussion']! as Json)['_id']! as String;
        expect(
          await _serverLetters(session, '/avatar/room/$discussion'),
          drawn(name),
        );
      } finally {
        if (discussion != null) {
          await _post(session, 'rooms.delete', {'roomId': discussion});
        }
        if (group != null) {
          await _post(session, 'groups.delete', {'roomId': group});
        }
        final rest = DioRestApi(session);
        await rest.logout();
        rest.close();
        serverApi.close();
      }
    },
  );
}
