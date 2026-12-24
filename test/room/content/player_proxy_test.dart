@TestOn('linux')
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:flutchat/src/room/content/player_options_io.dart';
import 'package:flutter_test/flutter_test.dart';

/// Opcje odtwarzacza na prawdziwym mpv (ta sama biblioteka FFmpeg co libmpv w aplikacji):
/// zmienna `http_proxy` nie może kierować ruchu do 127.0.0.1 (pośrednik odtwarzacza) przez
/// pośrednika sieciowego.
void main() {
  final mpv = _which('mpv');
  final skip = mpv == null ? 'brak mpv' : null;

  test('http_proxy w środowisku nie przejmuje adresu 127.0.0.1', () async {
    // Plik WAV: 0,2 s ciszy.
    final wav = BytesBuilder()
      ..add('RIFF'.codeUnits)
      ..add(_le32(36 + 3200))
      ..add('WAVEfmt '.codeUnits)
      ..add(_le32(16))
      ..add([1, 0, 1, 0])
      ..add(_le32(8000))
      ..add(_le32(16000))
      ..add([2, 0, 16, 0])
      ..add('data'.codeUnits)
      ..add(_le32(3200))
      ..add(List.filled(3200, 0));
    final bytes = wav.takeBytes();
    final served = <String>[];
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((request) async {
      served.add(request.uri.path);
      request.response.headers.contentType = ContentType('audio', 'wav');
      request.response.add(bytes);
      await request.response.close();
    });
    final proxied = <String>[];
    final proxy = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(proxy.close);
    proxy.listen((client) {
      client.listen((data) {
        proxied.add(String.fromCharCodes(data).split('\r\n').first);
        client
          ..write('HTTP/1.1 502 Bad Gateway\r\nContent-Length: 0\r\n\r\n')
          ..destroy();
      });
    });
    final url = 'http://127.0.0.1:${server.port}/plik.wav';
    final environment = {'http_proxy': 'http://127.0.0.1:${proxy.port}'};

    Future<int> run(Map<String, String> options) async {
      final result = await Process.run(mpv!, [
        '--no-config',
        '--ytdl=no',
        '--vo=null',
        '--ao=null',
        for (final MapEntry(:key, :value) in options.entries) '--$key=$value',
        url,
      ], environment: environment).timeout(const Duration(seconds: 30));
      return result.exitCode;
    }

    // Bez opcji FFmpeg idzie przez pośrednika (to, przed czym chroni opcja).
    expect(await run(const {}), isNot(0));
    expect(proxied, isNotEmpty);
    proxied.clear();
    served.clear();

    expect(await run(playerOptions), 0);
    expect(proxied, isEmpty);
    expect(served, ['/plik.wav']);
  }, skip: skip);
}

List<int> _le32(int value) => [
  value & 0xff,
  (value >> 8) & 0xff,
  (value >> 16) & 0xff,
  (value >> 24) & 0xff,
];

String? _which(String name) {
  for (final dir in (Platform.environment['PATH'] ?? '').split(':')) {
    final file = File('$dir/$name');
    if (dir.isNotEmpty && file.existsSync()) return file.path;
  }
  return null;
}
