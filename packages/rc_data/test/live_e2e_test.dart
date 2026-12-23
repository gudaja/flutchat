/// Szyfrowanie end-to-end w całym koncie na żywym serwerze z włączonym E2EE: prawdziwe
/// `E2eClient` + `DioRestApi` + `DdpRealtime` + [SyncedAccount] dla każdego użytkownika.
///
/// Zmienne: `RC_E2E_URL` (serwer z `E2E_Enable=true`), `RC_E2E_ADMIN_USER`,
/// `RC_E2E_ADMIN_PASSWORD` (do zakładania jednorazowych kont `e2e-sync-<czas>-*`, usuwanych na
/// końcu razem z pokojami). Bez nich test jest pomijany.
///
/// Cały ruch każdego konta (REST i DDP) idzie przez pośrednika [LiveProxy], który go zapisuje;
/// żaden zapis nie może zawierać jawnej treści wiadomości z pokoju szyfrowanego. Wiadomość
/// kontrolna w zwykłym pokoju sprawdza, że zapis naprawdę widzi treść.
@Tags(['live-e2e'])
@TestOn('vm')
@Timeout(Duration(minutes: 8))
library;

import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_data/rc_data.dart';
import 'package:rc_data/src/local_store.dart' show decodeMessage;
import 'package:rc_e2ee/rc_e2ee.dart';
import 'package:rc_realtime/rc_realtime.dart';
import 'package:rc_rest/rc_rest.dart';
import 'package:test/test.dart';

import 'support/live_support.dart';

final _env = Platform.environment;
final _url = _env['RC_E2E_URL'];
final _adminUser = _env['RC_E2E_ADMIN_USER'];
final _adminPassword = _env['RC_E2E_ADMIN_PASSWORD'];

/// Jedno konto: urządzenie z bazą (w pamięci albo w pliku) i magazynem kluczy, który
/// przeżywa ponowne otwarcie (jak bezpieczny magazyn systemu).
final class _User {
  _User(this.username, this.session);

  final String username;
  final Session session;
  final store = MemoryE2eKeyStore();
  final traffic = Traffic();
  final errors = <String>[];
  final logs = <String>[];
  String? e2ePassword;

  late LiveProxy proxy;
  late DioRestApi api;
  late DdpRealtime realtime;
  late E2eClient client;
  late SyncedAccount account;
  bool _open = false;

  String get id => session.userId;

  /// Otwiera konto (bez startu). [file]: baza na dysku, inaczej w pamięci.
  Future<void> open({
    required Uri base,
    required ServerSettings settings,
    File? file,
  }) async {
    proxy = await LiveProxy.start(session.baseUrl, traffic: traffic);
    final viaProxy = session.copyWith(baseUrl: proxy.uri);
    api = DioRestApi(viaProxy);
    realtime = DdpRealtime(viaProxy, log: logs.add);
    client = E2eClient(
      api: api,
      store: store,
      settings: E2eSettings.fromValues(settings.values),
      requestRoomKey: realtime.requestE2eKey,
      secureContext: true,
      distributionInterval: const Duration(seconds: 1),
      logger: logs.add,
    );
    account = SyncedAccount(
      session: viaProxy,
      rest: api,
      realtime: realtime,
      settings: settings,
      executor: file == null ? NativeDatabase.memory() : NativeDatabase(file),
      onError: (error, stackTrace) => errors.add('$error\n$stackTrace'),
      e2ee: E2eClientCipher(client, api: api, siteUrl: base),
    );
    api.messageTransform = account.messageTransform;
    _open = true;
  }

  /// Start E2EE jak po zalogowaniu: nowe klucze (hasło zapamiętane w teście) albo klucze
  /// z magazynu.
  Future<void> startE2e() async {
    await client.start();
    if (client.state == E2eState.savePassword) {
      e2ePassword = client.passwordToSave;
      await client.confirmPasswordSaved();
    } else if (client.state == E2eState.enterPassword) {
      await client.enterPassword(e2ePassword!);
    }
    expect(client.state, E2eState.ready, reason: '$username: stan E2EE');
  }

  Future<void> start() async {
    await account.start();
    await startE2e();
  }

  Future<Message?> local(String id) async {
    final db = account.database;
    final row = await (db.select(
      db.messages,
    )..where((m) => m.id.equals(id))).getSingleOrNull();
    return row == null ? null : decodeMessage(row);
  }

  Future<List<Message>> timeline(String rid) =>
      account.messages.watchTimeline(rid).first;

  Future<void> close() async {
    if (!_open) return;
    _open = false;
    await account.close();
    await client.dispose();
    api.close();
    await proxy.close();
  }
}

void main() {
  final skip = _url == null || _adminUser == null || _adminPassword == null
      ? 'Brak RC_E2E_URL, RC_E2E_ADMIN_USER albo RC_E2E_ADMIN_PASSWORD'
      : null;

  group('live-e2e', skip: skip, () {
    final serverApi = DioServerApi();
    final random = Random.secure();
    final run = DateTime.now().millisecondsSinceEpoch.toRadixString(36);
    late Uri base;
    late ServerSettings settings;
    late Session admin;
    final users = <_User>[];
    final rooms = <String>{};

    /// Jawne treści z pokoi szyfrowanych: żadna nie może pojawić się w ruchu.
    final secrets = <String>[];
    var counter = 0;

    String secret(String label) {
      final text = 'JAWNE-$run-${++counter}-$label zażółć';
      secrets.add(text);
      return text;
    }

    String randomPassword() =>
        'Pw-${List.generate(16, (_) => random.nextInt(36).toRadixString(36)).join()}';

    Future<_User> createUser(String suffix) async {
      final username = 'e2e-sync-$run-$suffix';
      final password = randomPassword();
      await rawPost(admin, 'users.create', {
        'username': username,
        'name': 'E2E $suffix',
        'email': '$username@example.com',
        'password': password,
        'verified': true,
      });
      final session = await serverApi.login(
        base,
        user: username,
        password: password,
      );
      final user = _User(username, session);
      users.add(user);
      return user;
    }

    setUpAll(() async {
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
      base = (await serverApi.discover(_url!)).baseUrl;
      settings = await serverApi.publicSettings(base);
      expect(
        E2eSettings.fromValues(settings.values).enabled,
        isTrue,
        reason: 'serwer musi mieć E2E_Enable=true',
      );
      admin = await serverApi.login(
        base,
        user: _adminUser!,
        password: _adminPassword!,
      );
    });

    tearDownAll(() async {
      for (final user in users) {
        await user.close();
      }
      for (final rid in rooms) {
        await rawPost(admin, 'groups.delete', {
          'roomId': rid,
        }).catchError((Object _) => const <String, Object?>{});
      }
      for (final user in users) {
        await rawPost(admin, 'users.delete', {
          'userId': user.id,
          'confirmRelinquish': true,
        }).catchError((Object _) => const <String, Object?>{});
      }
      serverApi.close();
    });

    /// Żaden zapis ruchu żadnego konta nie zawiera jawnej treści.
    void expectNoPlaintext() {
      for (final user in users) {
        for (final text in secrets) {
          final found = user.traffic.containing(text);
          expect(
            found,
            isEmpty,
            reason: '${user.username}: jawna treść w ruchu: ${found.take(1)}',
          );
        }
      }
    }

    void expectNoErrors() {
      for (final user in users) {
        expect(user.errors, isEmpty, reason: user.username);
      }
    }

    Future<void> roomReady(_User user, String rid) => eventually(
      '${user.username}: klucz pokoju',
      () async => user.client.roomState(rid) == E2eRoomState.ready
          ? null
          : 'stan ${user.client.roomState(rid)}',
      logs: user.logs,
    );

    /// Wiadomość [id] u [user] odszyfrowana do [text].
    Future<void> sees(_User user, String id, String text) =>
        eventually('${user.username}: wiadomość $id', () async {
          final m = await user.local(id);
          if (m == null) return 'brak';
          if (m.text != text || m.e2e != E2eMessageState.encrypted) {
            return 'tekst "${m.text}", stan ${m.e2e}, wysyłka ${m.delivery}';
          }
          return null;
        }, logs: user.logs);

    Future<void> sent(_User user, String id) =>
        eventually('${user.username}: wysłanie $id', () async {
          final m = await user.local(id);
          return m?.delivery == DeliveryStatus.sent
              ? null
              : '${m?.delivery} ${m?.sendBlock}';
        }, logs: user.logs);

    late _User alice;
    late _User bob;
    late String rid;
    late String first;

    test('dwa konta w obie strony: wątek, kanał, edycja i listy', () async {
      alice = await createUser('alice');
      bob = await createUser('bob');
      for (final u in [alice, bob]) {
        await u.open(base: base, settings: settings);
        await u.start();
      }

      final created = await alice.api.createRoom(
        CreateRoomRequest(
          name: 'e2e-sync-$run',
          private: true,
          encrypted: true,
          members: [bob.username],
        ),
      );
      rid = created.id;
      rooms.add(rid);
      await roomReady(alice, rid);
      await roomReady(bob, rid);
      expect(bob.client.roomKeyId(rid), alice.client.roomKeyId(rid));
      for (final u in [alice, bob]) {
        await u.account.messages.openRoom(rid);
      }

      final t1 = secret('alice');
      first = await alice.account.messages.send(rid, t1);
      await sent(alice, first);
      await sees(bob, first, t1);
      expect((await alice.local(first))!.e2e, E2eMessageState.encrypted);

      final t2 = secret('odpowiedz');
      final reply = await bob.account.messages.send(
        rid,
        t2,
        threadId: first,
        showInChannel: true,
      );
      await sent(bob, reply);
      await sees(alice, reply, t2);
      expect((await alice.local(reply))!.showInChannel, isTrue);

      final t3 = secret('poprawka');
      await alice.account.messages.edit(first, t3);
      await sees(bob, first, t3);
      await eventually('edycja u boba', () async {
        final m = await bob.local(first);
        return m!.isEdited ? null : 'bez znacznika edycji';
      });

      // Serwer ma tylko szyfrogram.
      final raw = (await bob.api.rawMessage(first))!;
      expect(raw['t'], 'e2e');
      expect(raw['msg'], isNot(contains('JAWNE')));

      // Listy spoza bazy (wątek z REST) są odszyfrowane przez transformację klienta REST.
      final thread = await alice.api.threadMessages(first);
      expect(thread.messages.map((m) => m.text), contains(t2));

      // Kontrola: zapis ruchu widzi jawną treść w zwykłym pokoju.
      final plain = await alice.api.createRoom(
        CreateRoomRequest(
          name: 'e2e-sync-jawny-$run',
          private: true,
          members: [bob.username],
        ),
      );
      rooms.add(plain.id);
      final control = 'KONTROLA-$run';
      await alice.account.messages.send(plain.id, control);
      await eventually(
        'kontrola w ruchu',
        () async =>
            alice.traffic.containing(control).isNotEmpty &&
                bob.traffic.containing(control).isNotEmpty
            ? null
            : 'brak',
      );

      expectNoPlaintext();
      expectNoErrors();
    });

    test('nowy członek dostaje klucz i odszyfrowuje historię bez skoku osi', () async {
      final carol = await createUser('carol');
      await carol.open(base: base, settings: settings);
      await carol.start();
      await alice.api.inviteToRoom(rid, RoomType.privateGroup, carol.id);
      await eventually(
        'pokój u carol',
        () async =>
            (await carol.account.rooms.watchRooms().first).any(
              (e) => e.rid == rid,
            )
            ? null
            : 'brak',
      );
      await carol.account.messages.openRoom(rid);
      await roomReady(carol, rid);
      final edited = (await alice.local(first))!.text;
      await sees(carol, first, edited);
      // Oś carol jak u alice (bez odpowiedzi w wątku), w tej samej kolejności.
      await eventually('oś carol', () async {
        final mine = [for (final m in await carol.timeline(rid)) m.id];
        final theirs = [for (final m in await alice.timeline(rid)) m.id];
        return mine.join() == theirs.join() ? null : '$mine != $theirs';
      });
      final t = secret('carol');
      final id = await carol.account.messages.send(rid, t);
      await sees(alice, id, t);
      await sees(bob, id, t);
      expectNoPlaintext();
      expectNoErrors();
    });

    test(
      'rotacja klucza: nowe wiadomości nowym kluczem, stare dalej czytelne',
      () async {
        final before = alice.client.roomKeyId(rid);
        await alice.client.resetRoomKey(rid);
        final after = alice.client.roomKeyId(rid);
        expect(after, isNot(before));
        for (final u in users.where((u) => u != alice)) {
          await eventually(
            '${u.username}: nowy klucz',
            () async => u.client.roomKeyId(rid) == after
                ? null
                : '${u.client.roomKeyId(rid)} ${u.client.roomState(rid)}',
            logs: u.logs,
          );
        }
        final t = secret('po-rotacji');
        final id = await bob.account.messages.send(rid, t);
        await sees(alice, id, t);
        expect(
          (await bob.api.rawMessage(id))!['content'],
          containsPair('kid', after),
        );
        // Stara wiadomość z historii serwera (stary klucz) przez REST i transformację.
        final old = (await bob.api.message(first))!;
        expect(old.e2e, E2eMessageState.encrypted);
        expect(old.text, contains('poprawka'));
        expectNoPlaintext();
        expectNoErrors();
      },
    );

    test('zerwanie sieci z wiadomością w kolejce: po powrocie wysłana zaszyfrowana', () async {
      bob.proxy.cut();
      await bob.realtime.statusChanges
          .firstWhere((s) => s != RealtimeStatus.connected)
          .timeout(liveWait);
      final t = secret('kolejka');
      final id = await bob.account.messages.send(rid, t);
      await eventually('czeka', () async {
        final m = await bob.local(id);
        return m?.delivery == DeliveryStatus.waiting ? null : '${m?.delivery}';
      });
      bob.proxy.restore();
      bob.realtime.reconnectNow();
      await sent(bob, id);
      await sees(alice, id, t);
      expect((await alice.api.rawMessage(id))!['t'], 'e2e');
      expectNoPlaintext();
      expectNoErrors();
    });

    test('restart z bazą na dysku: kolejka czeka na E2EE, treść zostaje odszyfrowana', () async {
      final dir = await Directory.systemTemp.createTemp('rc_data_live_e2e');
      addTearDown(() => dir.delete(recursive: true));
      final file = File('${dir.path}/dave.sqlite');
      final dave = await createUser('dave');
      await dave.open(base: base, settings: settings, file: file);
      await dave.start();
      await alice.api.inviteToRoom(rid, RoomType.privateGroup, dave.id);
      await eventually(
        'pokój u dave',
        () async =>
            (await dave.account.rooms.watchRooms().first).any(
              (e) => e.rid == rid,
            )
            ? null
            : 'brak',
      );
      await dave.account.messages.openRoom(rid);
      await roomReady(dave, rid);
      final t1 = secret('przed-restartem');
      final m1 = await alice.account.messages.send(rid, t1);
      await sees(dave, m1, t1);

      // Bez sieci wiadomość czeka w kolejce; aplikacja się zamyka.
      dave.proxy.cut();
      final t2 = secret('w-kolejce-przez-restart');
      final queued = await dave.account.messages.send(rid, t2);
      await eventually('czeka', () async {
        final m = await dave.local(queued);
        return m?.delivery == DeliveryStatus.waiting ? null : '${m?.delivery}';
      });
      await dave.close();

      // Nowe uruchomienie: konto startuje przed E2EE (jak aplikacja po restarcie), sieć wraca.
      await dave.open(base: base, settings: settings, file: file);
      await dave.account.start();
      expect((await dave.local(m1))!.text, t1);
      await eventually('blokada do startu E2EE', () async {
        final m = await dave.local(queued);
        return m?.sendBlock == E2eSendBlockReason.notReady
            ? null
            : '${m?.delivery} ${m?.sendBlock}';
      });
      expect(
        await alice.api.rawMessage(queued),
        isNull,
        reason: 'wiadomość nie mogła wyjść przed startem E2EE',
      );
      await dave.startE2e();
      await sent(dave, queued);
      await sees(alice, queued, t2);
      expectNoPlaintext();
      expectNoErrors();

      // Wylogowanie usuwa klucze z urządzenia.
      await dave.account.wipe();
      expect(await dave.store.read(), isNull);
    });
  });
}
