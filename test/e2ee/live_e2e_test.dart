/// Konto złożone przez aplikację (`openAccount`) na żywym serwerze z włączonym E2EE: start
/// klienta E2EE po ustawieniach, wymiana klucza pokoju, plik przez kolejkę wysyłek jako
/// szyfrogram i odczyt przez `MediaLoader` po sprawdzeniu skrótu, listy REST odszyfrowane.
///
/// Zmienne: `RC_E2E_URL` (serwer z `E2E_Enable=true`), `RC_E2E_ADMIN_USER`,
/// `RC_E2E_ADMIN_PASSWORD` (do zakładania jednorazowych kont `e2e-app-<czas>-*`, usuwanych na
/// końcu razem z pokojem). Bez nich test jest pomijany.
@Tags(['live-e2e'])
@Timeout(Duration(minutes: 4))
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutchat/src/e2ee/e2ee_files.dart';
import 'package:flutchat/src/media/media_source.dart';
import 'package:flutchat/src/media/upload_manager.dart';
import 'package:flutchat/src/session/account.dart';
import 'package:flutchat/src/session/open_account.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_e2ee/rc_e2ee.dart';
import 'package:rc_rest/rc_rest.dart';

final _env = Platform.environment;
final _url = _env['RC_E2E_URL'];
final _adminUser = _env['RC_E2E_ADMIN_USER'];
final _adminPassword = _env['RC_E2E_ADMIN_PASSWORD'];

const _wait = Duration(seconds: 60);

Future<void> _eventually(String what, Future<bool> Function() done) async {
  final deadline = DateTime.now().add(_wait);
  while (!await done()) {
    if (DateTime.now().isAfter(deadline)) {
      fail('$what: brak po ${_wait.inSeconds} s');
    }
    await Future<void>.delayed(const Duration(milliseconds: 200));
  }
}

void main() {
  final skip = _url == null || _adminUser == null || _adminPassword == null
      ? 'Brak RC_E2E_URL, RC_E2E_ADMIN_USER albo RC_E2E_ADMIN_PASSWORD'
      : null;

  test('plik w pokoju szyfrowanym przez konto aplikacji', skip: skip, () async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    final serverApi = DioServerApi();
    final base = (await serverApi.discover(_url!)).baseUrl;
    final admin = DioRestApi(
      await serverApi.login(base, user: _adminUser!, password: _adminPassword!),
    );
    final run = DateTime.now().millisecondsSinceEpoch.toRadixString(36);
    final random = Random.secure();
    final accounts = <Account>[];
    final userIds = <String>[];
    String? rid;

    Future<Json> adminPost(String endpoint, Json body) async {
      final http = HttpClient();
      try {
        final request = await http.postUrl(apiUri(base, endpoint));
        request.headers
          ..contentType = ContentType.json
          ..set('X-User-Id', admin.session.userId)
          ..set('X-Auth-Token', admin.session.authToken);
        request.write(jsonEncode(body));
        final response = await request.close();
        final text = await response.transform(utf8.decoder).join();
        if (response.statusCode >= 300) {
          throw StateError('$endpoint: HTTP ${response.statusCode}');
        }
        return jsonDecode(text) as Json;
      } finally {
        http.close(force: true);
      }
    }

    Future<Account> user(String suffix) async {
      final username = 'e2e-app-$run-$suffix';
      final password =
          'Pw-${List.generate(16, (_) => random.nextInt(36).toRadixString(36)).join()}';
      final created = await adminPost('users.create', {
        'username': username,
        'name': 'E2E $suffix',
        'email': '$username@example.com',
        'password': password,
        'verified': true,
      });
      userIds.add((created['user']! as Json)['_id']! as String);
      final session = await serverApi.login(
        base,
        user: username,
        password: password,
      );
      final account = await openAccount(
        session,
        serverApi: serverApi,
        onTokenRejected: () => fail('Token odrzucony'),
        executor: NativeDatabase.memory(),
        e2eKeys: MemoryE2eKeyStore(),
      );
      accounts.add(account);
      await account.data.start();
      final e2ee = account.e2ee!;
      await _eventually(
        '$suffix: klucze E2EE',
        () async => e2ee.state.state == E2eState.savePassword,
      );
      expect(e2ee.state.passwordToSave, isNotEmpty);
      await e2ee.confirmPasswordSaved();
      expect(e2ee.state.state, E2eState.ready);
      return account;
    }

    try {
      final alice = await user('alice');
      final bob = await user('bob');
      final room = await alice.api.createRoom(
        CreateRoomRequest(
          name: 'e2e-app-$run',
          private: true,
          encrypted: true,
          members: [bob.session.me.username],
        ),
      );
      rid = room.id;
      for (final account in [alice, bob]) {
        await account.e2ee!
            .watchRoom(room.id)
            .firstWhere((s) => s == E2eRoomState.ready)
            .timeout(_wait);
        await account.data.messages.openRoom(room.id);
      }

      final plain = Uint8List.fromList(
        utf8.encode('JAWNY-PLIK-$run ${'x' * 5000}'),
      );
      final task = alice.media.uploads.add(
        room.id,
        BytesMediaSource('tajne-$run.txt', plain, mimeType: 'text/plain'),
        text: 'JAWNY-OPIS-$run',
      );
      await _eventually('wysyłka pliku', () async {
        final now = alice.media.uploads.tasks.firstWhere(
          (t) => t.id == task.id,
        );
        if (now.phase == UploadPhase.failed) fail('wysyłka: ${now.error}');
        return now.phase == UploadPhase.done;
      });
      final sent = alice.media.uploads.tasks
          .firstWhere((t) => t.id == task.id)
          .message!;
      expect(sent.text, 'JAWNY-OPIS-$run');
      expect(sent.e2e, E2eMessageState.encrypted);

      // Serwer ma tylko szyfrogram (wiadomość i nazwa pliku).
      final raw = (await (alice.api as RcE2eApi).rawMessage(sent.id))!;
      expect(raw['t'], 'e2e');
      expect(jsonEncode(raw), isNot(contains('JAWNY')));
      expect(jsonEncode(raw), isNot(contains('tajne-$run')));

      // Bob: wiadomość w bazie odszyfrowana, plik po sprawdzeniu skrótu.
      late Message received;
      await _eventually('wiadomość u boba', () async {
        final timeline = await bob.data.messages.watchTimeline(room.id).first;
        final found = timeline.where((m) => m.id == sent.id).firstOrNull;
        if (found == null || found.e2e != E2eMessageState.encrypted) {
          return false;
        }
        received = found;
        return true;
      });
      expect(received.text, 'JAWNY-OPIS-$run');
      final attachment = received.attachments.single;
      expect(attachment.title, 'tajne-$run.txt');
      final url = bob.media.urls.file(attachment.titleLink!)!;
      final secret = (await attachmentSecret(attachment))!;
      final media = await bob.media.loader.loadDecrypted(url, secret);
      expect(media.bytes, plain);
      final onServer = await bob.media.loader.load(url);
      expect(onServer.bytes, isNot(plain));
      expect(
        utf8.decode(onServer.bytes, allowMalformed: true),
        isNot(contains('JAWNY')),
      );

      // Lista plików pokoju: prawdziwa nazwa i klucz z odszyfrowanych metadanych.
      final files = await bob.api.roomFiles(room.id, RoomType.privateGroup);
      final listed = files.files.single;
      expect(listed.name, 'tajne-$run.txt');
      expect(listed.type, 'text/plain');
      final fromList = (await roomFileSecret(listed))!;
      expect(
        (await bob.media.loader.loadDecrypted(
          bob.media.urls.file(listed.url!)!,
          fromList,
        )).bytes,
        plain,
      );

      // Pojedyncza wiadomość z REST też odszyfrowana (transformacja klienta REST).
      final viaRest = (await bob.api.message(sent.id))!;
      expect(viaRest.text, 'JAWNY-OPIS-$run');
    } finally {
      for (final account in accounts) {
        await account.close();
      }
      if (rid != null) {
        await adminPost('groups.delete', {
          'roomId': rid,
        }).catchError((Object _) => const <String, Object?>{});
      }
      for (final id in userIds) {
        await adminPost('users.delete', {
          'userId': id,
          'confirmRelinquish': true,
        }).catchError((Object _) => const <String, Object?>{});
      }
      admin.close();
      serverApi.close();
    }
  });

  test(
    'odrzucony token przy niezapisanym haśle E2E: po ponownym logowaniu to samo hasło',
    skip: skip,
    () async {
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
      final serverApi = DioServerApi();
      final base = (await serverApi.discover(_url!)).baseUrl;
      final admin = DioRestApi(
        await serverApi.login(
          base,
          user: _adminUser!,
          password: _adminPassword!,
        ),
      );
      final run = DateTime.now().millisecondsSinceEpoch.toRadixString(36);
      final random = Random.secure();
      final username = 'e2e-app-$run-token';
      final password =
          'Pw-${List.generate(16, (_) => random.nextInt(36).toRadixString(36)).join()}';
      final keys = MemoryE2eKeyStore();
      String? userId;
      Account? account;

      Future<Json> post(Session session, String endpoint, Json body) async {
        final http = HttpClient();
        try {
          final request = await http.postUrl(apiUri(base, endpoint));
          request.headers
            ..contentType = ContentType.json
            ..set('X-User-Id', session.userId)
            ..set('X-Auth-Token', session.authToken);
          request.write(jsonEncode(body));
          final response = await request.close();
          final text = await response.transform(utf8.decoder).join();
          if (response.statusCode >= 300) {
            throw StateError('$endpoint: HTTP ${response.statusCode}');
          }
          return text.isEmpty ? const {} : jsonDecode(text) as Json;
        } finally {
          http.close(force: true);
        }
      }

      Future<Account> open(Session session, void Function() rejected) async {
        final opened = await openAccount(
          session,
          serverApi: serverApi,
          onTokenRejected: rejected,
          executor: NativeDatabase.memory(),
          e2eKeys: keys,
        );
        await opened.data.start();
        await _eventually(
          'klucze E2EE',
          () async => opened.e2ee!.state.state == E2eState.savePassword,
        );
        return opened;
      }

      try {
        final created = await post(admin.session, 'users.create', {
          'username': username,
          'name': 'E2E token',
          'email': '$username@example.com',
          'password': password,
          'verified': true,
        });
        userId = (created['user']! as Json)['_id']! as String;
        final first = await serverApi.login(
          base,
          user: username,
          password: password,
        );
        var rejections = 0;
        account = await open(first, () => rejections++);
        final toSave = account.e2ee!.state.passwordToSave!;

        // Sesja kończy się na serwerze (np. wylogowanie z innego miejsca), a użytkownik
        // jeszcze nie zapisał hasła: serwer ma klucz prywatny zaszyfrowany tylko nim.
        await post(first, 'logout', {});
        await expectLater(account.api.me(), throwsA(anything));
        await _eventually('odrzucony token', () async => rejections > 0);
        await Future<void>.delayed(const Duration(milliseconds: 200));
        // Porównanie bez wypisywania hasła w razie błędu.
        expect(
          (await keys.read())?.randomPassword == toSave,
          isTrue,
          reason: 'losowe hasło zostaje na urządzeniu',
        );
        await account.close();
        account = null;

        final second = await serverApi.login(
          base,
          user: username,
          password: password,
        );
        account = await open(second, () => fail('Token odrzucony'));
        expect(
          account.e2ee!.state.passwordToSave == toSave,
          isTrue,
          reason: 'to samo hasło do zapisania po ponownym logowaniu',
        );
      } finally {
        await account?.close();
        if (userId != null) {
          await post(admin.session, 'users.delete', {
            'userId': userId,
            'confirmRelinquish': true,
          }).catchError((Object _) => const <String, Object?>{});
        }
        admin.close();
        serverApi.close();
      }
    },
  );
}
