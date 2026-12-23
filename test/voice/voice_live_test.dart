/// Nagranie głosowe wysłane istniejącą drogą wysyłki (`UploadManager`) na żywy serwer (MED-07):
/// serwer przyjmuje m4a (`audio/mp4`, aplikacje natywne) i webm/opus (`audio/webm`, przeglądarka)
/// i oznacza je jako dźwięk (`audio_url`, `audio_type`), więc oryginalny klient je odtworzy.
///
/// `RC_URL=http://127.0.0.1:3000 RC_TEST_PASSWORD=… flutter test -t live test/voice/voice_live_test.dart`,
/// opcjonalnie `RC_USER` (domyślnie `alice`). Pisze tylko we własnej grupie, usuwanej na końcu.
/// Mikrofonu nie ma: nagranie daje atrapa silnika z plikami z `test/fixtures/voice/`.
@Tags(['live'])
@Timeout(Duration(minutes: 2))
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutchat/src/media/account_media.dart';
import 'package:flutchat/src/media/upload_manager.dart';
import 'package:flutchat/src/voice/voice_recorder_cubit.dart';
import 'package:flutchat/src/voice/voice_recorder_engine.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_rest/rc_rest.dart';

import '../helpers/voice_fakes.dart';

void main() {
  final env = Platform.environment;
  final url = env['RC_URL'];
  final password = env['RC_TEST_PASSWORD'];
  final user = env['RC_USER'] ?? 'alice';

  test(
    'nagranie m4a i webm: wysyłka, załącznik dźwiękowy z typem',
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
      final settings = await serverApi.publicSettings(base);
      final api = DioRestApi(session);
      final created = await _post(session, 'groups.create', {
        'name': 'f7-nagrania-${newRcId()}',
      });
      final rid = (created['group']! as Json)['_id']! as String;
      final cacheRoot = await Directory.systemTemp.createTemp(
        'flutchat_voice_live',
      );
      final media = AccountMedia(
        session: session,
        api: api,
        settings: () => settings,
        client: DioMediaClient(
          session,
          ServerMediaUrls.fromSettings(base, settings),
        ),
        cacheRoot: cacheRoot.path,
        clearImages: () {},
      );
      try {
        expect(voiceRecordingAllowed(settings), isTrue);
        for (final (format, file) in [
          (VoiceFormat.m4a, 'glos.m4a'),
          (VoiceFormat.webm, 'glos.webm'),
        ]) {
          final engine = FakeVoiceEngine()
            ..format = format
            ..result = File('test/fixtures/voice/$file').readAsBytesSync();
          var now = DateTime(2026, 12, 23, 10);
          final cubit = VoiceRecorderCubit(
            engine,
            limits: VoiceLimits.of(settings),
            clock: () => now,
            ticks: (_) => const Stream.empty(),
          );
          await cubit.start();
          now = now.add(const Duration(seconds: 2));
          await cubit.stop();
          final recording = cubit.take()!;
          await cubit.close();

          final task = media.uploads.add(rid, recording.source);
          expect(task.rejection, isNull);
          await _until(() {
            final phase = _task(media.uploads, task.id).phase;
            return phase == UploadPhase.done || phase == UploadPhase.failed;
          });
          final done = _task(media.uploads, task.id);
          expect(done.phase, UploadPhase.done, reason: file);
          final attachment = done.message!.attachments.single;
          expect(attachment.audioUrl, isNotNull, reason: file);
          expect(attachment.audioType, format.mimeType, reason: file);
          expect(
            done.message!.files.single.name,
            endsWith('.${format.extension}'),
          );
        }
      } finally {
        await media.close();
        await _post(session, 'groups.delete', {'roomId': rid});
        await api.logout();
        api.close();
        serverApi.close();
        if (cacheRoot.existsSync()) await cacheRoot.delete(recursive: true);
      }
    },
  );
}

UploadTask _task(UploadManager manager, String id) =>
    manager.tasks.firstWhere((t) => t.id == id);

Future<void> _until(bool Function() condition) async {
  for (var i = 0; i < 300 && !condition(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }
  expect(condition(), isTrue, reason: 'przekroczony czas');
}

/// Żądanie REST bez klienta aplikacji (zakładanie i usuwanie własnej grupy).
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
    expect(
      response.statusCode,
      200,
      reason: '$endpoint: HTTP ${response.statusCode}',
    );
    return jsonDecode(text) as Json;
  } finally {
    http.close();
  }
}
