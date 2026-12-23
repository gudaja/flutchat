// Test na żywym serwerze z włączonym E2EE: dwóch (i trzech) użytkowników klientem Dart, cały
// ruch HTTP przechwycony i sprawdzony pod kątem jawnych danych.
//
// Zmienne: `RC_E2E_URL` (adres serwera z `E2E_Enable=true`), `RC_E2E_ADMIN_USER`,
// `RC_E2E_ADMIN_PASSWORD` (do zakładania własnych, jednorazowych kont `e2e-<czas>-*`).
// Bez nich test jest pomijany.
@Tags(['live-e2e'])
@TestOn('vm')
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_e2ee/rc_e2ee.dart';
import 'package:rc_e2ee/src/crypto.dart';
import 'package:rc_rest/rc_rest.dart';
import 'package:test/test.dart';

/// Zapisuje każde żądanie (adres i bajty ciała, także multipart) przed wysłaniem.
final class RecordingAdapter implements HttpClientAdapter {
  final _inner = IOHttpClientAdapter();
  final requests = <String>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    if (requestStream == null) {
      requests.add('${options.method} ${options.uri}');
      return _inner.fetch(options, null, cancelFuture);
    }
    final bytes = BytesBuilder(copy: false);
    final recorded = requestStream.transform(
      StreamTransformer<Uint8List, Uint8List>.fromHandlers(
        handleData: (chunk, sink) {
          bytes.add(chunk);
          sink.add(chunk);
        },
        handleDone: (sink) {
          requests.add(
            '${options.method} ${options.uri} '
            '${latin1.decode(bytes.takeBytes(), allowInvalid: true)}',
          );
          sink.close();
        },
      ),
    );
    return _inner.fetch(options, recorded, cancelFuture);
  }

  @override
  void close({bool force = false}) => _inner.close(force: force);
}

final class LiveUser {
  LiveUser(this.username, this.password, this.api, this.adapter);

  final String username;
  final String password;
  final DioRestApi api;
  final RecordingAdapter adapter;
  final store = MemoryE2eKeyStore();
  late E2eClient client;
  String e2ePassword = '';

  String get id => api.session.userId;
}

void main() {
  final env = Platform.environment;
  final url = env['RC_E2E_URL'];
  final adminUser = env['RC_E2E_ADMIN_USER'];
  final adminPassword = env['RC_E2E_ADMIN_PASSWORD'];
  final skip = url == null || adminUser == null || adminPassword == null
      ? 'Brak RC_E2E_URL, RC_E2E_ADMIN_USER albo RC_E2E_ADMIN_PASSWORD'
      : null;

  group('live-e2e', skip: skip, () {
    late Uri base;
    late Dio raw;
    late Map<String, String> adminAuth;
    late E2eSettings settings;
    final users = <String, LiveUser>{};
    final rooms = <String>[];
    final secrets = <String>[];
    final random = Random.secure();
    final run = DateTime.now().millisecondsSinceEpoch.toRadixString(36);

    String randomPassword() =>
        'Pw-${List.generate(16, (_) => random.nextInt(36).toRadixString(36)).join()}';

    Future<Json> adminPost(String endpoint, Json body) async {
      final response = await raw.post<Json>(
        '$base/api/v1/$endpoint',
        data: body,
        options: Options(headers: adminAuth),
      );
      return response.data!;
    }

    Future<LiveUser> createUser(String suffix) async {
      final username = 'e2e-$run-$suffix';
      final password = randomPassword();
      secrets.add(password);
      await adminPost('users.create', {
        'username': username,
        'name': 'E2E $suffix',
        'email': '$username@example.com',
        'password': password,
        'verified': true,
      });
      final adapter = RecordingAdapter();
      final dio = Dio()..httpClientAdapter = adapter;
      final session = await DioServerApi().login(
        base,
        user: username,
        password: password,
      );
      final user = LiveUser(
        username,
        password,
        DioRestApi(session, dio: dio),
        adapter,
      );
      user.client = E2eClient(
        api: user.api,
        store: user.store,
        settings: settings,
        secureContext: true,
        distributionInterval: Duration.zero,
      );
      users[suffix] = user;
      return user;
    }

    /// Pobiera pola E2EE pokoi z REST (zamiast zdarzeń DDP) i rozdaje klucze, aż [done].
    Future<void> settle(bool Function() done, {int rounds = 30}) async {
      for (var i = 0; i < rounds; i++) {
        for (final user in users.values) {
          if (!user.client.isReady) continue;
          for (final rid in rooms) {
            final sub = await user.api.subscriptionKeys(rid);
            if (sub == null) continue;
            user.client
              ..updateRoom(await user.api.roomInfo(rid))
              ..updateSubscription(sub);
          }
          await user.client.idle();
          await user.client.distributeKeys();
        }
        if (done()) return;
        await Future<void>.delayed(const Duration(milliseconds: 300));
      }
      fail('stan się nie ustalił');
    }

    Future<String> text(LiveUser user, Json raw) async {
      final result = await user.client.decryptMessage(raw);
      expect(
        result,
        isA<E2eDecrypted>(),
        reason: 'odszyfrowanie u ${user.username}',
      );
      return result.message['msg']! as String;
    }

    Future<Json> history(LiveUser user, String rid, String id) async =>
        (await user.api.rawMessage(id))!;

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
      final public = await DioServerApi().publicSettings(base);
      settings = E2eSettings.fromValues(public.values);
      expect(
        settings.enabled,
        isTrue,
        reason: 'serwer musi mieć E2E_Enable=true',
      );
    });

    tearDownAll(() async {
      for (final rid in rooms) {
        try {
          await adminPost('groups.delete', {'roomId': rid});
        } on DioException {
          // Pokój mógł zniknąć wcześniej.
        }
      }
      for (final user in users.values) {
        try {
          await adminPost('users.delete', {
            'userId': user.id,
            'confirmRelinquish': true,
          });
        } on DioException {
          // Konto testowe zostaje; nazwa ma znacznik czasu.
        }
      }
    });

    test(
      'dwóch użytkowników Dart, pełny przepływ, ruch bez jawnych danych',
      () async {
        final alice = await createUser('alice');
        final bob = await createUser('bob');
        for (final u in [alice, bob]) {
          await u.client.start();
          expect(u.client.state, E2eState.savePassword);
          u.e2ePassword = u.client.passwordToSave!;
          secrets.add(u.e2ePassword);
          await u.client.confirmPasswordSaved();
        }

        // Pokój szyfrowany: klucz tworzy pierwszy, drugi dostaje go przez kolejkę.
        final created = await alice.api.createRoom(
          CreateRoomRequest(
            name: 'e2e-$run-room',
            private: true,
            encrypted: true,
            members: [bob.username],
          ),
        );
        final rid = created.id;
        rooms.add(rid);
        await settle(
          () =>
              alice.client.roomState(rid) == E2eRoomState.ready &&
              bob.client.roomState(rid) == E2eRoomState.ready,
        );
        expect(alice.client.roomKeyId(rid), bob.client.roomKeyId(rid));

        // Wiadomości w obie strony, wątek, wzmianka, cytat, edycja.
        const t1 = 'JAWNE-1 Cześć Bob, zażółć 🔐';
        const t2 = 'JAWNE-2 Cześć Alicjo';
        secrets.addAll([
          t1,
          t2,
          'JAWNE-3',
          'JAWNE-4',
          'JAWNE-5',
          'JAWNE-6',
          'JAWNE-PLIK',
        ]);
        final m1 = (await alice.client.sendText(
          id: newRcId(),
          rid: rid,
          text: t1,
        ))!;
        expect(m1['msg'], '');
        expect(m1['t'], 'e2e');
        final m2 = (await bob.client.sendText(
          id: newRcId(),
          rid: rid,
          text: '$t2 @${alice.username}',
        ))!;
        expect(
          await text(bob, await history(bob, rid, m1['_id']! as String)),
          t1,
        );
        expect(
          await text(alice, await history(alice, rid, m2['_id']! as String)),
          '$t2 @${alice.username}',
        );
        final serverM2 = await history(alice, rid, m2['_id']! as String);
        expect(serverM2['mentions'], isA<List<Object?>>());
        expect(
          (serverM2['mentions']! as List).cast<Json>().map(
            (u) => u['username'],
          ),
          contains(alice.username),
        );

        final reply = (await bob.client.sendText(
          id: newRcId(),
          rid: rid,
          text: 'JAWNE-3 w wątku',
          threadId: m1['_id']! as String,
        ))!;
        expect(reply['tmid'], m1['_id']);
        expect(
          await text(alice, await history(alice, rid, reply['_id']! as String)),
          'JAWNE-3 w wątku',
        );

        final quoting = (await alice.client.sendText(
          id: newRcId(),
          rid: rid,
          text:
              '[ ]($base/group/e2e-$run-room?msg=${m2['_id']}) JAWNE-4 cytuję',
        ))!;
        final decryptedQuote = (await bob.client.decryptMessage(
          await history(bob, rid, quoting['_id']! as String),
        )).message;
        final withQuote = await attachQuotes(
          bob.client,
          decryptedQuote,
          siteUrl: base,
        );
        final quote = (withQuote['attachments']! as List).cast<Json>().single;
        expect(quote['text'], '$t2 @${alice.username}');

        await alice.client.editText(
          rid: rid,
          id: m1['_id']! as String,
          text: 'JAWNE-5 po edycji',
        );
        expect(
          await text(bob, await history(bob, rid, m1['_id']! as String)),
          'JAWNE-5 po edycji',
        );

        // Plik w obie strony, ze sprawdzeniem skrótu po pobraniu.
        final fileBytes = utf8.encode('JAWNE-PLIK treść pliku ' * 200);
        for (final (from, to) in [(alice, bob), (bob, alice)]) {
          final sent = await E2eFiles(from.client, from.api).send(
            rid,
            name: 'JAWNE-PLIK-${from.username}.txt',
            mimeType: 'text/plain',
            length: fileBytes.length,
            read: () => Stream.value(fileBytes),
            text: 'JAWNE-6 plik',
          );
          final received = (await to.client.decryptMessage(
            await history(to, rid, sent['_id']! as String),
          )).message;
          expect(received['msg'], 'JAWNE-6 plik');
          final attachment = (received['attachments']! as List)
              .cast<Json>()
              .single;
          final download = await Dio().get<List<int>>(
            '$base${attachment['title_link']}',
            options: Options(
              responseType: ResponseType.bytes,
              headers: {
                'X-User-Id': to.id,
                'X-Auth-Token': to.api.session.authToken,
              },
            ),
          );
          expect(download.data, isNot(fileBytes));
          final secret = await E2eFileSecret.fromJson(attachment);
          expect(await decryptFileBytes(download.data!, secret), fileBytes);
        }

        // Trzecia osoba: wejście do pokoju, klucz z kolejki, potem rotacja i stara historia.
        final carol = await createUser('carol');
        await carol.client.start();
        secrets.add(carol.client.passwordToSave!);
        await carol.client.confirmPasswordSaved();
        await alice.api.inviteToRoom(rid, RoomType.privateGroup, carol.id);
        await settle(() => carol.client.roomState(rid) == E2eRoomState.ready);
        expect(
          await text(carol, await history(carol, rid, m2['_id']! as String)),
          '$t2 @${alice.username}',
        );

        final oldKey = alice.client.roomKeyId(rid);
        await Future<void>.delayed(
          const Duration(seconds: 11),
        ); // blokada resetu po utworzeniu
        await alice.client.resetRoomKey(rid);
        expect(alice.client.roomKeyId(rid), isNot(oldKey));
        await settle(
          () =>
              bob.client.roomKeyId(rid) == alice.client.roomKeyId(rid) &&
              carol.client.roomKeyId(rid) == alice.client.roomKeyId(rid) &&
              bob.client.roomState(rid) == E2eRoomState.ready &&
              carol.client.roomState(rid) == E2eRoomState.ready,
        );
        final afterReset = (await carol.client.sendText(
          id: newRcId(),
          rid: rid,
          text: 'po rotacji',
        ))!;
        expect(
          await text(
            bob,
            await history(bob, rid, afterReset['_id']! as String),
          ),
          'po rotacji',
        );
        expect(
          await text(bob, await history(bob, rid, m2['_id']! as String)),
          '$t2 @${alice.username}',
        );

        // Wyjście członka: po kolejnej rotacji nie czyta nowych wiadomości.
        await alice.api.kickFromRoom(rid, RoomType.privateGroup, carol.id);
        carol.client.removeRoom(rid);
        await Future<void>.delayed(const Duration(seconds: 11));
        await alice.client.resetRoomKey(rid);
        await settle(
          () =>
              bob.client.roomKeyId(rid) == alice.client.roomKeyId(rid) &&
              bob.client.roomState(rid) == E2eRoomState.ready,
        );
        final secretAfterKick = (await bob.client.sendText(
          id: newRcId(),
          rid: rid,
          text: 'bez Carol',
        ))!;
        expect(
          await carol.client.decryptMessage(secretAfterKick),
          isA<E2eUndecryptable>(),
        );

        // Nowe urządzenie Boba: hasło E2E, stara historia z oldRoomKeys.
        final device = E2eClient(
          api: bob.api,
          store: MemoryE2eKeyStore(),
          settings: settings,
          secureContext: true,
          distributionInterval: Duration.zero,
        );
        await device.start();
        expect(device.state, E2eState.enterPassword);
        await expectLater(
          device.enterPassword('zle haslo'),
          throwsA(isA<E2eWrongPasswordException>()),
        );
        await device.enterPassword(bob.e2ePassword);
        device
          ..updateRoom(await bob.api.roomInfo(rid))
          ..updateSubscription((await bob.api.subscriptionKeys(rid))!);
        await device.idle();
        expect(device.roomState(rid), E2eRoomState.ready);
        expect(
          await device.decryptMessage(
            await history(bob, rid, m2['_id']! as String),
          ),
          isA<E2eDecrypted>(),
        );

        // Zmiana hasła E2E.
        const newPassword = 'Nowe-haslo-E2E-123';
        secrets.add(newPassword);
        await bob.client.changePassword(newPassword);
        final device2 = E2eClient(
          api: bob.api,
          store: MemoryE2eKeyStore(),
          settings: settings,
          secureContext: true,
        );
        await device2.start();
        await device2.enterPassword(newPassword);
        expect(device2.isReady, isTrue);
        await device2.dispose();

        // Wyłączenie i włączenie szyfrowania pokoju.
        await alice.client.setRoomEncrypted(rid, encrypted: false);
        expect(
          await alice.client.prepareText(rid, 'jawna'),
          isA<E2eSendPlain>(),
        );
        await alice.client.setRoomEncrypted(rid, encrypted: true);
        await settle(() => alice.client.roomState(rid) == E2eRoomState.ready);
        expect(
          await alice.client.prepareText(rid, 'x'),
          isA<E2eSendEncrypted>(),
        );

        // Ruch: żadna treść jawna, hasło E2E ani klucz prywatny.
        for (final u in [alice, bob, carol]) {
          final local = (await u.store.read())!;
          final jwk = jsonDecode(local.privateKey) as Json;
          secrets.addAll([
            for (final f in ['d', 'p', 'q']) jwk[f]! as String,
          ]);
        }
        final all = [for (final u in users.values) ...u.adapter.requests];
        expect(all.length, greaterThan(50));
        for (final request in all) {
          for (final secret in secrets) {
            expect(
              request.contains(secret),
              isFalse,
              reason: 'sekret w ${request.split(' ').take(2).join(' ')}',
            );
          }
        }
        stdout.writeln('live-e2e: sprawdzono ${all.length} żądań');
        await device.dispose();
      },
      timeout: const Timeout(Duration(minutes: 5)),
    );

    test('przegląd: tekst od /, rotacja przed subskrypcją, wyłączenie przez innego, '
        'podmieniony klucz publiczny, wylogowanie w trakcie startu', () async {
      final dave = await createUser('dave');
      final erin = await createUser('erin');
      final frank = await createUser('frank');
      for (final u in [dave, erin, frank]) {
        await u.client.start();
        u.e2ePassword = u.client.passwordToSave!;
        secrets.add(u.e2ePassword);
        await u.client.confirmPasswordSaved();
      }
      final created = await dave.api.createRoom(
        CreateRoomRequest(
          name: 'e2e-$run-przeglad',
          private: true,
          encrypted: true,
          members: [erin.username, frank.username],
        ),
      );
      final rid = created.id;
      rooms.add(rid);
      bool allReady(List<LiveUser> who) => who.every(
        (u) =>
            u.client.roomState(rid) == E2eRoomState.ready &&
            u.client.roomKeyId(rid) == dave.client.roomKeyId(rid),
      );
      await settle(() => allReady([dave, erin, frank]));

      // Tekst od / to wiadomość: idzie szyfrowana, edycja też.
      secrets.addAll(['JAWNE-SLASH-1', 'JAWNE-SLASH-2']);
      final slash = (await dave.client.sendText(
        id: newRcId(),
        rid: rid,
        text: '/JAWNE-SLASH-1 nie komenda',
      ))!;
      expect(slash['t'], 'e2e');
      final slashId = slash['_id']! as String;
      expect(
        await text(erin, await history(erin, rid, slashId)),
        '/JAWNE-SLASH-1 nie komenda',
      );
      expect(
        await dave.client.editText(
          rid: rid,
          id: slashId,
          text: '/JAWNE-SLASH-2',
        ),
        isTrue,
      );
      expect(
        await text(erin, await history(erin, rid, slashId)),
        '/JAWNE-SLASH-2',
      );

      // Rotacja po wyjściu Franka; Erin dostaje najpierw pokój (nowe e2eKeyId), a w pamięci
      // ma jeszcze starą subskrypcję z E2EKey.
      await dave.api.kickFromRoom(rid, RoomType.privateGroup, frank.id);
      await Future<void>.delayed(const Duration(seconds: 11));
      await dave.client.resetRoomKey(rid);
      erin.client.updateRoom(await erin.api.roomInfo(rid));
      await erin.client.idle();
      expect(erin.client.roomKeyId(rid), dave.client.roomKeyId(rid));
      expect(erin.client.roomState(rid), isNot(E2eRoomState.ready));
      expect(await erin.client.prepareText(rid, 'x'), isA<E2eSendBlocked>());
      await settle(() => allReady([dave, erin]));
      final afterKick = (await erin.client.sendText(
        id: newRcId(),
        rid: rid,
        text: 'po rotacji bez Franka',
      ))!;
      expect(
        await text(dave, await history(dave, rid, afterKick['_id']! as String)),
        'po rotacji bez Franka',
      );
      // Frank ma w pamięci stary klucz (nie wywołał removeRoom): nie czyta.
      expect(
        await frank.client.decryptMessage(afterKick),
        isA<E2eUndecryptable>(),
      );

      // Wyłączenie szyfrowania przez Dave'a: Erin nie przechodzi po cichu na jawne.
      await dave.client.setRoomEncrypted(rid, encrypted: false);
      expect(await dave.client.prepareText(rid, 'x'), isA<E2eSendPlain>());
      erin.client.updateRoom(await erin.api.roomInfo(rid));
      expect(
        await erin.client.prepareText(rid, 'x'),
        isA<E2eSendBlocked>().having(
          (b) => b.reason,
          'reason',
          E2eBlockReason.encryptionDisabled,
        ),
      );
      erin.client.allowPlaintext(rid);
      expect(await erin.client.prepareText(rid, 'x'), isA<E2eSendPlain>());
      await dave.client.setRoomEncrypted(rid, encrypted: true);
      await settle(() => allReady([dave, erin]));

      // Wylogowanie w trakcie startu nowego urządzenia: nic nie zostaje.
      final interruptedStore = MemoryE2eKeyStore();
      final interrupted = E2eClient(
        api: erin.api,
        store: interruptedStore,
        settings: settings,
        secureContext: true,
        distributionInterval: Duration.zero,
      );
      final starting = interrupted.start();
      await interrupted.stop();
      await starting;
      expect(interrupted.state, E2eState.disabled);
      expect(await interruptedStore.read(), isNull);

      // Serwer (tu: zapis z tokenem Erin) podaje obcy klucz publiczny przy prawdziwym
      // zaszyfrowanym kluczu prywatnym: nowe urządzenie odmawia.
      final local = (await erin.store.read())!;
      secrets.add((jsonDecode(local.privateKey) as Json)['d']! as String);
      final attacker = await UserKeyPair.generate();
      final stored = (await erin.api.fetchMyKeys()).privateKey!;
      await erin.api.setUserKeys(
        publicKey: attacker.publicKey,
        privateKey: stored,
        force: true,
      );
      final device = E2eClient(
        api: erin.api,
        store: MemoryE2eKeyStore(),
        settings: settings,
        secureContext: true,
        distributionInterval: Duration.zero,
      );
      await device.start();
      expect(device.state, E2eState.enterPassword);
      await expectLater(
        device.enterPassword(erin.e2ePassword),
        throwsA(isA<E2eFormatException>()),
      );
      expect(device.isReady, isFalse);
      await device.dispose();

      final all = [
        for (final u in [dave, erin, frank]) ...u.adapter.requests,
      ];
      for (final request in all) {
        for (final secret in secrets) {
          expect(
            request.contains(secret),
            isFalse,
            reason: 'sekret w ${request.split(' ').take(2).join(' ')}',
          );
        }
      }
      stdout.writeln('live-e2e przegląd: sprawdzono ${all.length} żądań');
    }, timeout: const Timeout(Duration(minutes: 5)));
  });
}
