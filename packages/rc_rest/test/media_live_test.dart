@Tags(['live'])
@Timeout(Duration(minutes: 3))
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_rest/rc_rest.dart';
import 'package:test/test.dart';

/// Pliki, awatary i emoji na żywym serwerze. Zmienne: `RC_URL`, `RC_TEST_PASSWORD`, opcjonalnie
/// `RC_USER` (domyślnie `alice`). Bez nich test się pomija.
///
/// Pisze wyłącznie we własnej grupie prywatnej (tworzonej na początku i usuwanej na końcu, razem
/// z plikami); pliki są generowane w teście. Tokenu nie wypisuje.
void main() {
  final env = Platform.environment;
  final url = env['RC_URL'];
  final password = env['RC_TEST_PASSWORD'];
  final user = env['RC_USER'] ?? 'alice';

  group(
    'live pliki',
    skip: url == null || password == null
        ? 'Brak RC_URL albo RC_TEST_PASSWORD'
        : null,
    () {
      final server = DioServerApi();
      late DioRestApi api;
      late Session session;
      late ServerMediaUrls urls;
      late DioMediaClient media;
      String? rid;
      late Message imageMessage;

      setUpAll(() async {
        final base = (await server.discover(url!)).baseUrl;
        session = await server.login(base, user: user, password: password!);
        api = DioRestApi(session);
        final settings = await server.publicSettings(base);
        urls = ServerMediaUrls.fromSettings(base, settings);
        media = DioMediaClient(session, urls, credentialsInQuery: false);
        final created = await _raw(session, 'groups.create', {
          'name': 'f3-pliki-live-${newRcId()}',
        });
        rid = (created['group']! as Json)['_id']! as String;
      });

      tearDownAll(() async {
        if (rid != null) {
          await _raw(session, 'groups.delete', {'roomId': rid});
        }
        await api.logout();
        api.close();
        media.close();
        server.close();
      });

      Future<List<int>> read(MediaResponse response) =>
          response.body.expand((c) => c).toList();

      test(
        'obraz z miniaturą: wysyłka z postępem, opis, pobranie z tokenem',
        () async {
          final png = _png(1200, 900);
          final progress = <int>[];
          final uploaded = await api.uploadMedia(
            rid!,
            fileName: 'duży ż.png',
            length: png.length,
            read: () => Stream.value(png),
            onProgress: (sent, total) => progress.add(sent),
          );
          expect(uploaded.url, startsWith('/file-upload/${uploaded.id}/'));
          expect(uploaded.serverTime, isNotNull);
          expect(progress, isNotEmpty);
          imageMessage = await api.confirmMedia(
            rid!,
            uploaded.id,
            text: 'wiadomość z obrazem',
            description: 'opis obrazka',
          );
          expect(imageMessage.text, 'wiadomość z obrazem');
          expect(imageMessage.files.map((f) => f.id), contains(uploaded.id));
          final attachment = imageMessage.attachments.single;
          expect(attachment.title, 'duży ż.png');
          expect(attachment.imageAlt, 'opis obrazka');
          expect(attachment.imageDimensions!.width, 480);
          expect(attachment.imagePreview, isNotEmpty);

          // Miniatura i oryginał z cookie (poza web), tak samo z tokenem w zapytaniu (web).
          final thumb = await media.open(urls.file(attachment.imageUrl!)!);
          expect(thumb.contentType, 'image/png');
          expect(_pngSize(await read(thumb)), (480, 360));
          final original = await media.open(urls.file(attachment.titleLink!)!);
          expect(await read(original), png);
          expect(original.fileName, 'duży ż.png');
          final web = DioMediaClient(session, urls, credentialsInQuery: true);
          addTearDown(web.close);
          expect(
            await read(await web.open(urls.file(attachment.titleLink!)!)),
            png,
          );

          // Wiadomość widać w zmianach pokoju od czasu serwera z wysyłki.
          final changes = await api.updatedMessages(
            rid!,
            cursor: '${uploaded.serverTime!.millisecondsSinceEpoch - 2000}',
          );
          expect(changes.updated.map((m) => m.id), contains(imageMessage.id));
        },
      );

      test('mały obraz w wątku i plik tekstowy', () async {
        final small = _png(64, 48);
        final file = await api.uploadMedia(
          rid!,
          fileName: 'maly.png',
          length: small.length,
          read: () => Stream.value(small),
        );
        final reply = await api.confirmMedia(
          rid!,
          file.id,
          threadId: imageMessage.id,
          description: 'w wątku',
        );
        expect(reply.threadId, imageMessage.id);
        expect(reply.attachments.single.imageUrl, contains(file.id));

        final text = utf8.encode('zażółć gęślą jaźń\n');
        final txt = await api.uploadMedia(
          rid!,
          fileName: 'notatka.txt',
          length: text.length,
          read: () => Stream.value(text),
        );
        final message = await api.confirmMedia(
          rid!,
          txt.id,
          description: 'opis pliku',
        );
        final attachment = message.attachments.single;
        expect(attachment.description, 'opis pliku');
        expect(attachment.imageUrl, isNull);
        final response = await media.open(urls.file(attachment.titleLink!)!);
        expect(utf8.decode(await read(response)), 'zażółć gęślą jaźń\n');
        expect(response.fileName, 'notatka.txt');
      });

      test('odmowa typu z czarnej listy przed potwierdzeniem', () async {
        final svg = utf8.encode('<svg xmlns="http://www.w3.org/2000/svg"/>');
        await expectLater(
          api.uploadMedia(
            rid!,
            fileName: 'a.svg',
            length: svg.length,
            read: () => Stream.value(svg),
          ),
          throwsA(
            isA<RcApiException>().having(
              (e) => e.code,
              'code',
              'error-invalid-file-type',
            ),
          ),
        );
      });

      test(
        'bez tokenu 403; obcy host i przekierowanie do niego bez tokenu',
        () async {
          final link = urls.file(imageMessage.attachments.single.titleLink!)!;
          final anonymous = DioMediaClient(
            session.copyWith(userId: 'brak', authToken: 'brak'),
            urls,
          );
          addTearDown(anonymous.close);
          await expectLater(
            anonymous.open(link),
            throwsA(isA<RcForbiddenException>()),
          );
          final plain = await Dio().getUri<List<int>>(
            link,
            options: Options(
              validateStatus: (_) => true,
              responseType: ResponseType.bytes,
            ),
          );
          expect(plain.statusCode, 403);

          // Obcy host: lokalny serwer HTTP na innym porcie zapisuje, co dostał.
          final seen = <HttpHeaders>[];
          final seenUris = <Uri>[];
          final foreign = await HttpServer.bind(
            InternetAddress.loopbackIPv4,
            0,
          );
          addTearDown(() => foreign.close(force: true));
          foreign.listen((request) {
            seen.add(request.headers);
            seenUris.add(request.uri);
            if (request.uri.path == '/przekieruj') {
              request.response
                ..statusCode = 302
                ..headers.set('location', '/obraz.png');
            } else {
              request.response
                ..headers.contentType = ContentType('image', 'png')
                ..add(_png(2, 2));
            }
            request.response.close();
          });
          final foreignBase = Uri.parse('http://127.0.0.1:${foreign.port}');
          expect(urls.isTrusted(foreignBase), isFalse);
          for (final client in [
            media,
            DioMediaClient(session, urls, credentialsInQuery: true),
          ]) {
            await read(await client.open(foreignBase.resolve('/przekieruj')));
          }
          expect(seen, hasLength(4));
          for (final headers in seen) {
            expect(headers.value('cookie'), isNull);
            expect(headers.value('x-auth-token'), isNull);
          }
          for (final uri in seenUris) {
            expect(uri.toString(), isNot(contains(session.authToken)));
            expect(uri.queryParameters, isNot(contains('rc_token')));
          }
        },
      );

      test(
        'awatary: zdjęcie tylko z danymi logowania, brak zdjęcia jako SVG',
        () async {
          // Własna grupa dostaje zdjęcie (data URL z wygenerowanego PNG).
          final png = _png(40, 40);
          await _raw(session, 'rooms.saveRoomSettings', {
            'rid': rid,
            'roomAvatar': 'data:image/png;base64,${base64.encode(png)}',
          });
          final roomAvatar = urls.roomAvatar(rid!, devicePixels: 64);
          final photo = await media.open(roomAvatar);
          expect(photo.contentType, isNot('image/svg+xml'));
          await read(photo);
          // Na serwerze testowym `Accounts_AvatarBlockUnauthenticatedAccess=true`: same nagłówki
          // X-Auth-Token nie wystarczą, serwer podaje obraz zastępczy.
          final headersOnly = await Dio().getUri<String>(
            roomAvatar,
            options: Options(
              headers: {
                'X-User-Id': session.userId,
                'X-Auth-Token': session.authToken,
              },
              validateStatus: (_) => true,
            ),
          );
          final blocked = (await server.publicSettings(session.baseUrl))
              .flag('Accounts_AvatarBlockUnauthenticatedAccess');
          if (blocked) {
            expect(headersOnly.headers.value('content-type'), contains('svg'));
          }
          // Użytkownik bez zdjęcia: SVG z inicjałem (bez format=png da się go rozpoznać).
          final none = await media.open(
            urls.userAvatar('f3-nieistniejacy-${newRcId()}'),
          );
          expect(none.contentType, 'image/svg+xml');
          expect(utf8.decode(await read(none)), contains('<svg'));
        },
      );

      test('emoji-custom.list: pełna lista i zmiany od czasu', () async {
        final all = await api.customEmojis();
        final since = await api.customEmojis(
          updatedSince: DateTime.now().toUtc(),
        );
        expect(since.updated, isEmpty);
        for (final emoji in all.updated) {
          expect(urls.customEmoji(emoji).path, startsWith('/emoji-custom/'));
        }
      });
    },
  );
}

Future<Json> _raw(Session session, String endpoint, Json body) async {
  final response = await Dio().postUri<Json>(
    apiUri(session.baseUrl, endpoint),
    data: body,
    options: Options(
      headers: {'X-User-Id': session.userId, 'X-Auth-Token': session.authToken},
    ),
  );
  return response.data!;
}

/// PNG RGB w jednym kolorze z gradientem w pierwszym wierszu (żeby nie był pusty).
Uint8List _png(int width, int height) {
  final raw = BytesBuilder();
  for (var y = 0; y < height; y++) {
    raw.addByte(0);
    for (var x = 0; x < width; x++) {
      raw.add([(x * 255 ~/ width) & 0xff, 30, (y * 255 ~/ height) & 0xff]);
    }
  }
  final header = ByteData(13)
    ..setUint32(0, width)
    ..setUint32(4, height)
    ..setUint8(8, 8)
    ..setUint8(9, 2);
  return (BytesBuilder()
        ..add([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
        ..add(_chunk('IHDR', header.buffer.asUint8List()))
        ..add(_chunk('IDAT', ZLibCodec().encode(raw.takeBytes())))
        ..add(_chunk('IEND', const [])))
      .takeBytes();
}

List<int> _chunk(String type, List<int> data) {
  final body = [...ascii.encode(type), ...data];
  final length = ByteData(4)..setUint32(0, data.length);
  final crc = ByteData(4)..setUint32(0, _crc32(body));
  return [...length.buffer.asUint8List(), ...body, ...crc.buffer.asUint8List()];
}

int _crc32(List<int> bytes) {
  var crc = 0xFFFFFFFF;
  for (final byte in bytes) {
    crc ^= byte;
    for (var k = 0; k < 8; k++) {
      crc = (crc & 1) != 0 ? (crc >> 1) ^ 0xEDB88320 : crc >> 1;
    }
  }
  return crc ^ 0xFFFFFFFF;
}

(int, int) _pngSize(List<int> png) {
  final data = ByteData.sublistView(Uint8List.fromList(png));
  return (data.getUint32(16), data.getUint32(20));
}
