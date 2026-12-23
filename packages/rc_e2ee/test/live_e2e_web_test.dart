// Zgodność z ORYGINALNYM klientem web Rocket.Chat (ten sam serwer, headless Chrome sterowany
// skryptem tool/web_interop.mjs): wiadomości, pliki i wejście hasłem w obie strony.
//
// Zmienne jak w live_e2e_test.dart oraz opcjonalnie `RC_E2E_NODE` (Node ≥ 22; domyślnie
// `node` z PATH), `PLAYWRIGHT_CORE` i `CHROME`. Bez nich test jest pomijany. Adres serwera
// musi być secure context dla przeglądarki (`http://localhost:…` albo HTTPS).
@Tags(['live-e2e'])
@TestOn('vm')
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_e2ee/rc_e2ee.dart';
import 'package:rc_e2ee/src/codec.dart';
import 'package:rc_e2ee/src/crypto.dart';
import 'package:rc_rest/rc_rest.dart';
import 'package:test/test.dart';

/// Proces Node z Playwright: polecenia JSON w liniach.
final class WebDriver {
  WebDriver._(this._process, this._lines);

  static Future<WebDriver> start(String node, String url) async {
    final script = File('tool/web_interop.mjs').absolute.path;
    final process = await Process.start(
      node,
      [script],
      environment: {'RC_E2E_URL': url},
    );
    final lines = StreamIterator(
      process.stdout.transform(utf8.decoder).transform(const LineSplitter()),
    );
    process.stderr.transform(utf8.decoder).listen((_) {});
    return WebDriver._(process, lines);
  }

  final Process _process;
  final StreamIterator<String> _lines;

  Future<Object?> call(String cmd, [Json args = const {}]) async {
    _process.stdin.writeln(jsonEncode({'cmd': cmd, ...args}));
    if (!await _lines.moveNext().timeout(const Duration(minutes: 3))) {
      throw StateError('Node zakończył pracę');
    }
    final reply = jsonDecode(_lines.current) as Json;
    if (reply['ok'] != true) throw StateError('web $cmd: ${reply['error']}');
    return reply['value'];
  }

  Future<void> quit() async {
    _process.stdin.writeln(jsonEncode({'cmd': 'quit'}));
    await _process.exitCode.timeout(
      const Duration(seconds: 20),
      onTimeout: () {
        _process.kill();
        return -1;
      },
    );
  }
}

void main() {
  final env = Platform.environment;
  final url = env['RC_E2E_URL'];
  final adminUser = env['RC_E2E_ADMIN_USER'];
  final adminPassword = env['RC_E2E_ADMIN_PASSWORD'];
  final node = env['RC_E2E_NODE'] ?? 'node';
  final skip = url == null || adminUser == null || adminPassword == null
      ? 'Brak RC_E2E_URL, RC_E2E_ADMIN_USER albo RC_E2E_ADMIN_PASSWORD'
      : null;

  group('live-e2e web', skip: skip, () {
    late Uri base;
    late Dio raw;
    late Map<String, String> adminAuth;
    late E2eSettings settings;
    late WebDriver web;
    final created = <String>[];
    final rooms = <String>[];
    final random = Random.secure();
    final run = DateTime.now().millisecondsSinceEpoch.toRadixString(36);

    Future<Json> post(
      String endpoint,
      Json body,
      Map<String, String> auth,
    ) async => (await raw.post<Json>(
      '$base/api/v1/$endpoint',
      data: body,
      options: Options(headers: auth),
    )).data!;

    Future<(DioRestApi, String)> createUser(String suffix) async {
      final username = 'e2e-$run-$suffix';
      final password =
          'Pw-${List.generate(16, (_) => random.nextInt(36).toRadixString(36)).join()}';
      final user = await post('users.create', {
        'username': username,
        'name': 'E2E $suffix',
        'email': '$username@example.com',
        'password': password,
        'verified': true,
      }, adminAuth);
      created.add((user['user']! as Json)['_id']! as String);
      final session = await DioServerApi().login(
        base,
        user: username,
        password: password,
      );
      return (DioRestApi(session), username);
    }

    E2eClient client(DioRestApi api) => E2eClient(
      api: api,
      store: MemoryE2eKeyStore(),
      settings: settings,
      secureContext: true,
      distributionInterval: Duration.zero,
    );

    Future<void> feed(E2eClient c, DioRestApi api, String rid) async {
      final sub = await api.subscriptionKeys(rid);
      c.updateRoom(await api.roomInfo(rid));
      if (sub != null) c.updateSubscription(sub);
      await c.idle();
      await c.distributeKeys();
    }

    Future<List<Json>> history(DioRestApi api, String rid) async {
      final response = await raw.get<Json>(
        '$base/api/v1/groups.history',
        queryParameters: {'roomId': rid, 'count': 50},
        options: Options(
          headers: {
            'X-User-Id': api.session.userId,
            'X-Auth-Token': api.session.authToken,
          },
        ),
      );
      return (response.data!['messages']! as List).cast<Json>();
    }

    setUpAll(() async {
      base = Uri.parse(url!);
      raw = Dio();
      final login = await raw.post<Json>(
        '$base/api/v1/login',
        data: {'user': adminUser, 'password': adminPassword},
      );
      final data = login.data!['data']! as Json;
      adminAuth = {
        'X-User-Id': data['userId']! as String,
        'X-Auth-Token': data['authToken']! as String,
      };
      settings = E2eSettings.fromValues(
        (await DioServerApi().publicSettings(base)).values,
      );
      web = await WebDriver.start(node, url);
    });

    tearDownAll(() async {
      await web.quit();
      for (final rid in rooms) {
        await post('groups.delete', {
          'roomId': rid,
        }, adminAuth).catchError((_) => <String, Object?>{});
      }
      for (final id in created) {
        await post('users.delete', {
          'userId': id,
          'confirmRelinquish': true,
        }, adminAuth).catchError((_) => <String, Object?>{});
      }
    });

    test('klient Dart i oryginalny klient web w obie strony', () async {
      final (dartApi, dartName) = await createUser('dart');
      final (webApi, webName) = await createUser('web');

      // Klucze: Dart tworzy swoje, klient web swoje (własnym kodem, w przeglądarce).
      final dart = client(dartApi);
      await dart.start();
      final dartPassword = dart.passwordToSave!;
      await dart.confirmPasswordSaved();
      await web.call('open', {
        'session': 'web',
        'userId': webApi.session.userId,
        'token': webApi.session.authToken,
      });
      await web.call('waitState', {
        'session': 'web',
        'states': ['SAVE_PASSWORD', 'READY'],
      });
      final webPassword =
          (await web.call('randomPassword', {'session': 'web'}))! as String;
      expect(webPassword.split(' '), hasLength(12));
      expect(await web.call('savePassword', {'session': 'web'}), 'READY');

      // Pokój szyfrowany: klucz tworzy Dart, klient web przyjmuje go jako sugestię.
      final roomName = 'e2e-$run-web';
      final room = await dartApi.createRoom(
        CreateRoomRequest(
          name: roomName,
          private: true,
          encrypted: true,
          members: [webName],
        ),
      );
      final rid = room.id;
      rooms.add(rid);
      for (
        var i = 0;
        i < 20 && dart.roomState(rid) != E2eRoomState.ready;
        i++
      ) {
        await feed(dart, dartApi, rid);
      }
      expect(dart.roomState(rid), E2eRoomState.ready);
      await web.call('waitRoomReady', {'session': 'web', 'rid': rid});

      // Dart → web.
      const toWeb = 'Od Darta do web: zażółć gęślą jaźń 🔐';
      await dart.sendText(id: newRcId(), rid: rid, text: toWeb);
      await web.call('gotoRoom', {'session': 'web', 'name': roomName});
      await web.call('waitText', {'session': 'web', 'text': toWeb});

      // Web → Dart (kompozytor klienta web).
      const toDart = 'Od web do Darta: źdźbło';
      await web.call('send', {'session': 'web', 'text': toDart});
      final fromWeb = (await history(dartApi, rid)).firstWhere(
        (m) =>
            m['u'] is Json &&
            (m['u']! as Json)['username'] == webName &&
            m['t'] == 'e2e',
      );
      expect(fromWeb['msg'], '');
      final decrypted = await dart.decryptMessage(fromWeb);
      expect(decrypted, isA<E2eDecrypted>());
      expect(decrypted.message['msg'], toDart);

      // Plik web → Dart.
      final webFile = utf8.encode('Plik z przeglądarki ${'x' * 3000}');
      await web.call('upload', {
        'session': 'web',
        'name': 'z-przegladarki.txt',
        'contentBase64': base64.encode(webFile),
        'mimeType': 'text/plain',
      });
      Json? fileMessage;
      for (var i = 0; i < 20 && fileMessage == null; i++) {
        fileMessage = (await history(dartApi, rid))
            .where(
              (m) =>
                  m['file'] != null && (m['u']! as Json)['username'] == webName,
            )
            .firstOrNull;
        if (fileMessage == null) {
          await Future<void>.delayed(const Duration(milliseconds: 500));
        }
      }
      final webAttachment =
          ((await dart.decryptMessage(fileMessage!)).message['attachments']!
                  as List)
              .cast<Json>()
              .firstWhere((a) => a['encryption'] != null);
      expect(webAttachment['title'], 'z-przegladarki.txt');
      final download = await raw.get<List<int>>(
        '$base${webAttachment['title_link']}',
        options: Options(
          responseType: ResponseType.bytes,
          headers: {
            'X-User-Id': dartApi.session.userId,
            'X-Auth-Token': dartApi.session.authToken,
          },
        ),
      );
      final secret = await E2eFileSecret.fromJson(webAttachment);
      expect(await decryptFileBytes(download.data!, secret), webFile);

      // Plik Dart → web: klient web odszyfrowuje wiadomość i plik (algorytm enc.js).
      final dartFile = utf8.encode('Plik z Darta ${'y' * 5000}');
      final sentFile = await E2eFiles(dart, dartApi).send(
        rid,
        name: 'z-darta.txt',
        mimeType: 'text/plain',
        length: dartFile.length,
        read: () => Stream.value(dartFile),
        text: 'plik od Darta',
      );
      await web.call('waitText', {'session': 'web', 'text': 'z-darta.txt'});
      final read =
          (await web.call('readFile', {
                'session': 'web',
                'messageId': sentFile['_id'],
              }))!
              as Json;
      expect(read['msg'], 'plik od Darta');
      expect(read['title'], 'z-darta.txt');
      expect(read['sha256'], hex(await sha256(dartFile)));
      expect(read['expected'], read['sha256']);

      // Klient web: wejście hasłem utworzonym przez Darta (nowa przeglądarka konta Darta).
      await web.call('open', {
        'session': 'dart-in-web',
        'userId': dartApi.session.userId,
        'token': dartApi.session.authToken,
      });
      await web.call('waitState', {
        'session': 'dart-in-web',
        'states': ['ENTER_PASSWORD'],
      });
      expect(
        await web.call('enterPassword', {
          'session': 'dart-in-web',
          'password': dartPassword,
        }),
        anyOf('READY', 'SAVE_PASSWORD'),
      );
      await web.call('waitRoomReady', {'session': 'dart-in-web', 'rid': rid});
      await web.call('gotoRoom', {'session': 'dart-in-web', 'name': roomName});
      await web.call('waitText', {'session': 'dart-in-web', 'text': toDart});
      await web.call('close', {'session': 'dart-in-web'});

      // Dart: wejście hasłem utworzonym przez klienta web.
      final webInDart = client(webApi);
      await webInDart.start();
      expect(webInDart.state, E2eState.enterPassword);
      await webInDart.enterPassword(webPassword);
      await feed(webInDart, webApi, rid);
      expect(webInDart.roomState(rid), E2eRoomState.ready);
      expect((await webInDart.decryptMessage(fromWeb)).message['msg'], toDart);

      expect(await web.call('errors', {'session': 'web'}), isEmpty);
      expect(await web.call('httpErrors', {'session': 'web'}), isEmpty);

      // NAP-25: Dart zmienia klucz pokoju (`e2e.resetRoomKey`), rozdaje go czekającym,
      // a klient web czyta wiadomość zaszyfrowaną nowym kluczem.
      final oldKeyId = (await dartApi.roomInfo(rid)).e2eKeyId;
      await dart.resetRoomKey(rid);
      expect(dart.roomState(rid), E2eRoomState.ready);
      expect((await dartApi.roomInfo(rid)).e2eKeyId, isNot(oldKeyId));
      await feed(dart, dartApi, rid);
      await Future<void>.delayed(const Duration(seconds: 3));
      const afterReset = 'Po zmianie klucza pokoju: nowy klucz';
      await dart.sendText(id: newRcId(), rid: rid, text: afterReset);
      await web.call('waitText', {'session': 'web', 'text': afterReset});
      // Stara historia zostaje czytelna dla Darta (stary klucz lokalnie).
      expect((await dart.decryptMessage(fromWeb)).message['msg'], toDart);
      // Klient web 9.1.2 przyjmuje sugerowany klucz przy każdej zmianie listy
      // subskrypcji, więc po zmianie klucza drugie `acceptSuggestedGroupKey` dostaje
      // „brak klucza” i zostawia odrzuconą obietnicę („Object”). Innych błędów nie ma.
      final httpErrors =
          ((await web.call('httpErrors', {'session': 'web'}))! as List)
              .cast<String>();
      expect(
        httpErrors,
        everyElement(
          '400 /api/v1/e2e.acceptSuggestedGroupKey '
          'error-no-suggested-key-available',
        ),
      );
      expect(await web.call('errors', {'session': 'web'}), [
        for (final _ in httpErrors) 'Object',
      ]);
      await webInDart.dispose();
      await dart.dispose();
    }, timeout: const Timeout(Duration(minutes: 8)));
  });
}
