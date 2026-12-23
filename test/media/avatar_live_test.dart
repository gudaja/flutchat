/// Awatar bez zdjęcia rysowany przez `RcAvatar` ma ten sam kolor i inicjał co obraz
/// zastępczy serwera.
///
/// `RC_URL=http://127.0.0.1:3000 flutter test -t live test/media/avatar_live_test.dart`.
/// Tylko odczyt, bez logowania.
@Tags(['live'])
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

Future<(Color, String)> _serverLetters(Uri url) async {
  final client = HttpClient();
  try {
    final response = await (await client.getUrl(url)).close();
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

void main() {
  final url = Platform.environment['RC_URL'];
  final components = RcThemes.light().components;

  test(
    'kolor i inicjał jak w SVG serwera',
    skip: url == null ? 'Brak RC_URL' : null,
    () async {
      final base = Uri.parse(url!);
      // Różne długości (kolor to długość modulo 6), cyfra, podkreślenie, myślnik.
      final names = [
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
      ];
      for (final name in names) {
        final served = await _serverLetters(
          base.replace(path: '${base.path}/avatar/$name'),
        );
        expect(
          (RcAvatar.colorsFor(name, components).$1, RcAvatar.initialOf(name)),
          served,
          reason: name,
        );
      }
      // Pokój bez obrazu: z nazwy pokoju.
      final general = await _serverLetters(
        base.replace(path: '${base.path}/avatar/room/GENERAL'),
      );
      expect((
        RcAvatar.colorsFor('general', components).$1,
        RcAvatar.initialOf('general'),
      ), general);
    },
  );
}
