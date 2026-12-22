/// Wysyłki i obrazy na żywym serwerze przez warstwę aplikacji (`UploadManager`, `AccountMedia`).
///
/// `RC_URL=http://127.0.0.1:3000 RC_TEST_PASSWORD=… flutter test -t live test/media/live_test.dart`,
/// opcjonalnie `RC_USER` (domyślnie `alice`). Pisze tylko we własnej grupie, usuwanej na końcu.
@Tags(['live'])
@Timeout(Duration(minutes: 3))
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutchat/src/media/account_media.dart';
import 'package:flutchat/src/media/media_loader.dart';
import 'package:flutchat/src/media/media_source.dart';
import 'package:flutchat/src/media/upload_manager.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_rest/rc_rest.dart';

import '../helpers/png.dart';

/// Potwierdzenie dociera do serwera, ale klient dostaje błąd sieci (raz).
class _LosingConfirmApi extends DioRestApi {
  _LosingConfirmApi(super.session);

  bool lose = false;
  int confirms = 0;

  @override
  Future<Message> confirmMedia(
    String rid,
    String fileId, {
    String? text,
    String? description,
    String? threadId,
    String? fileName,
  }) async {
    confirms++;
    final message = await super.confirmMedia(
      rid,
      fileId,
      text: text,
      description: description,
      threadId: threadId,
      fileName: fileName,
    );
    if (lose) {
      lose = false;
      throw const RcNetworkException('symulowane zerwanie po potwierdzeniu');
    }
    return message;
  }
}

/// Liczy otwarcia, żeby sprawdzić pamięć podręczną.
class _CountingClient implements RcMediaClient {
  _CountingClient(this.inner);

  final RcMediaClient inner;
  final opened = <Uri>[];

  @override
  bool isTrusted(Uri url) => inner.isTrusted(url);

  @override
  Future<MediaResponse> open(Uri url, {RcCancelToken? cancel}) {
    opened.add(url);
    return inner.open(url, cancel: cancel);
  }
}

void main() {
  final env = Platform.environment;
  final url = env['RC_URL'];
  final password = env['RC_TEST_PASSWORD'];
  final user = env['RC_USER'] ?? 'alice';

  test(
    'wysyłka z niepewnym potwierdzeniem nie dubluje wiadomości; obrazy z pamięci konta',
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
      final api = _LosingConfirmApi(session);
      final created = await _post(session, 'groups.create', {
        'name': 'f3-pliki-app-${newRcId()}',
      });
      final rid = (created['group']! as Json)['_id']! as String;
      final cacheRoot = await Directory.systemTemp.createTemp(
        'flutchat_media_live',
      );
      final client = _CountingClient(
        DioMediaClient(session, ServerMediaUrls.fromSettings(base, settings)),
      );
      final media = AccountMedia(
        session: session,
        api: api,
        settings: () => settings,
        client: client,
        cacheRoot: cacheRoot.path,
        // Bez wiązania Fluttera (ono podmienia HTTP na atrapę), więc bez jego pamięci obrazów.
        clearImages: () {},
      );
      try {
        // Zwykła wysyłka i wysyłka z zerwanym potwierdzeniem.
        final uploads = media.uploads;
        final png = testPng(800, 600);
        final first = uploads.add(
          rid,
          BytesMediaSource('obraz.png', png),
          description: 'opis',
        );
        await _until(() => !_task(uploads, first.id).isActive);
        expect(_task(uploads, first.id).phase, UploadPhase.done);

        api.lose = true;
        final second = uploads.add(
          rid,
          BytesMediaSource('notatka.txt', utf8.encode('treść')),
        );
        await _until(() {
          final phase = _task(uploads, second.id).phase;
          return phase == UploadPhase.done || phase == UploadPhase.failed;
        });
        final done = _task(uploads, second.id);
        expect(done.phase, UploadPhase.done);
        expect(api.confirms, 2);

        final history = await api.history(rid);
        final withNote = history.messages.where(
          (m) => m.files.any((f) => f.name == 'notatka.txt'),
        );
        expect(withNote, hasLength(1));
        expect(withNote.single.id, done.message!.id);

        // Odrzucony typ nie idzie na serwer.
        final svg = uploads.add(
          rid,
          BytesMediaSource('a.svg', utf8.encode('<svg/>')),
        );
        expect(svg.rejection, UploadRejection.typeNotAllowed);

        // Miniatura przez AccountMedia: drugi odczyt z pamięci na dysku.
        final message = _task(uploads, first.id).message!;
        final thumb = media.urls.file(message.attachments.single.imageUrl!)!;
        final loaded = await media.loader.load(thumb);
        expect(loaded.bytes.sublist(1, 4), ascii.encode('PNG'));
        await media.loader.load(thumb);
        expect(client.opened.where((u) => u == thumb), hasLength(1));
        expect(
          cacheRoot.listSync(recursive: true).whereType<File>(),
          isNotEmpty,
        );
        for (final file
            in cacheRoot.listSync(recursive: true).whereType<File>()) {
          expect(file.path, isNot(contains(session.authToken)));
        }

        // Awatar bez zdjęcia.
        await expectLater(
          media.loader.load(
            media.urls.userAvatar('f3-nieistniejacy-${newRcId()}'),
            kind: ServerImageKind.avatar,
          ),
          throwsA(isA<AvatarPhotoMissing>()),
        );

        await media.wipe();
        expect(cacheRoot.listSync(recursive: true).whereType<File>(), isEmpty);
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
