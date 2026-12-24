// ARC-04: archiwum konta przeniesione na inne urządzenie (porcje bazy).

import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:rc_core/rc_core.dart';
import 'package:rc_data/rc_data.dart' show SyncConfig;
import 'package:rc_data/src/db/database.dart';
import 'package:test/test.dart';

import 'support/harness.dart';

const retention = <String, Object?>{
  'RetentionPolicy_Enabled': true,
  'RetentionPolicy_AppliesToChannels': true,
  'RetentionPolicy_TTL_Channels': 10000,
};

const maxAge = 10000;

const config = SyncConfig(
  retryDelay: Duration(milliseconds: 5),
  roomWatchWait: Duration(milliseconds: 50),
  archiveRequestDelay: Duration.zero,
  backgroundSyncRequests: 1000,
);

void main() {
  final harnesses = <Harness>[];

  Harness profile({FakeServer? server}) {
    final h = Harness(config: config, settings: retention, server: server);
    harnesses.add(h);
    return h;
  }

  tearDown(() async {
    for (final h in harnesses) {
      expect(h.errors, isEmpty);
      await h.dispose();
    }
    harnesses.clear();
  });

  Future<List<ArchiveBatch>> export(Harness h, {int size = 500}) async => [
    // Przez JSON, jak w pliku.
    await for (final batch in h.account.archive.exportBatches(size: size))
      ArchiveBatch.fromJson(
        jsonDecode(jsonEncode(batch.toJson())) as Map<String, Object?>,
      ),
  ];

  Future<int> restore(Harness h, List<ArchiveBatch> batches) async {
    var added = 0;
    for (final batch in batches) {
      added += await h.account.archive.restoreBatch(batch);
    }
    await h.idle();
    return added;
  }

  test('eksport z jednego profilu, przywrócenie na czystym: wiadomości, także '
      'zachowane przez archiwum, zostają po uzgodnieniu z serwerem', () async {
    final a = profile();
    a.server.addRoom('r1');
    for (final text in ['stara 1', 'stara 2', 'stara 3']) {
      a.server.post('r1', text);
    }
    await a.account.archive.setEnabled(enabled: true);
    await a.connect();
    await a.messages.openRoom('r1');
    await a.idle();
    a.server.clock += 2 * maxAge;
    final edited = a.server.post('r1', 'nowa');
    a.server.post('r1', 'ostatnia');
    await a.idle();
    a.server.prune('r1', before: ms(a.server.clock - maxAge));
    await a.idle();
    expect(a.server.roomMessages('r1'), hasLength(2));

    final batches = await export(a, size: 2);
    // Pokój, potem wiadomości porcjami po 2.
    expect([for (final b in batches) b.rooms.length], [1, 0, 0, 0]);
    expect([for (final b in batches) b.messages.length], [0, 2, 2, 1]);

    // Drugie urządzenie tego samego konta; pierwsze już nie działa.
    await a.dispose();
    harnesses.remove(a);
    // Zmiana na serwerze między eksportem a przywróceniem.
    a.server.edit(edited.id, 'nowa poprawiona');
    final b = profile(server: a.server);
    await b.connect();
    expect(await b.account.archive.watchEnabled().first, isFalse);
    expect(await restore(b, batches), 5);
    expect(await b.account.archive.watchEnabled().first, isTrue);
    // Uzgodnienie od znaczników z eksportu, bez otwierania pokoju.
    expect((await b.local(edited.id))!.text, 'nowa poprawiona');
    // Licznik pobranych od razu z bazy, nie od zera.
    expect((await b.account.archive.watchDownload().first).messages, 5);

    // Pokój jest w bazie, więc oś działa; uzgodnienie z koszem serwera ich nie usuwa.
    await b.messages.openRoom('r1');
    await b.idle();
    final timeline = await b.timeline('r1');
    expect(
      [for (final m in timeline) m.text],
      ['ostatnia', 'nowa poprawiona', 'stara 3', 'stara 2', 'stara 1'],
    );
    expect(
      [for (final m in timeline) m.archivedAt != null],
      [false, false, true, true, true],
    );
    final found = await b.account.search.search(
      const MessageSearchQuery(text: 'stara'),
    );
    expect(found.hits, hasLength(3));

    // Ponowne przywrócenie (wznowienie po przerwie) niczego nie zmienia.
    expect(await restore(b, batches), 0);
    expect(await b.stored('r1'), hasLength(5));
  });

  test('pokój niepobrany na pierwszym urządzeniu: automat pobiera po '
      'przywróceniu resztę jego historii', () async {
    final a = profile();
    a.server.addRoom('r1');
    a.server.addRoom('r2');
    for (var i = 0; i < 200; i++) {
      a.server.post('r1', 'r1 $i');
    }
    a.server.post('r2', 'r2');
    await a.connect();
    await a.account.archive.download(rids: {'r2'});
    await a.idle();
    await a.messages.openRoom('r1');
    await a.idle();
    expect((await a.stored('r1')).length, lessThan(200));
    final batches = await export(a);
    await a.dispose();
    harnesses.remove(a);

    final b = profile(server: a.server);
    await b.connect();
    await restore(b, batches);
    final progress = await b.account.archive.watchDownload().first;
    expect(progress.rooms.keys.toSet(), {'r1', 'r2'});
    expect(progress.done, isTrue);
    expect(await b.stored('r1'), hasLength(200));
  });

  test('nie nadpisuje nowszych danych i nie przywraca usuniętych ręcznie; '
      'nieodszyfrowaną zastępuje odszyfrowaną', () async {
    final a = profile();
    a.server.addRoom('r1');
    final x = a.server.post('r1', 'x');
    final y = a.server.post('r1', 'y');
    final z = a.server.post('r1', 'z');
    await a.connect();
    await a.messages.openRoom('r1');
    await a.idle();
    final batches = await export(a);

    // Drugie urządzenie tego samego konta; pierwsze już nie działa.
    await a.dispose();
    harnesses.remove(a);
    final b = profile(server: a.server);
    await b.connect();
    await b.messages.openRoom('r1');
    await b.idle();
    a.server.edit(x.id, 'x poprawione');
    a.server.remove(y.id);
    await b.idle();
    expect(await b.local(y.id), isNull);

    // Na tym urządzeniu z nie ma klucza, w eksporcie jest odszyfrowana.
    await (b.db.update(b.db.messages)..where((m) => m.id.equals(z.id))).write(
      MessagesCompanion(e2e: Value(E2eMessageState.waitingForKey.index)),
    );
    for (final batch in batches) {
      for (final row in batch.messages) {
        if (row['id'] != z.id) continue;
        final json = jsonDecode(row['json']! as String) as Map<String, Object?>;
        row['json'] = jsonEncode({...json, 'msg': 'z odszyfrowana'});
        row['e2e'] = E2eMessageState.encrypted.index;
      }
    }

    var added = 0;
    for (final batch in batches) {
      added += await b.account.archive.restoreBatch(batch);
    }
    expect(added, 1);
    // Sprawdzenie przed uzgodnieniem: atrapa serwera podaje z jawnie, więc potem ją nadpisze.
    expect((await b.local(z.id))!.text, 'z odszyfrowana');
    await b.idle();
    expect((await b.local(x.id))!.text, 'x poprawione');
    expect(await b.local(y.id), isNull);
  });

  test('w eksporcie nie ma tokenu ani kluczy plików szyfrowanych', () async {
    final a = profile();
    a.server.addRoom('r1');
    final m = a.server.post('r1', 'plik');
    a.server.messages[m.id] = m.copyWith(
      attachments: const [
        Attachment(
          type: 'file',
          title: 'tajny.pdf',
          titleLink: '/f',
          encryption: {'key': 'klucz-pliku', 'iv': 'iv'},
        ),
      ],
    );
    await a.connect();
    await a.messages.openRoom('r1');
    await a.idle();
    // Wiadomość odszyfrowana na urządzeniu: klucz pliku jest w jej treści.
    await (a.db.update(a.db.messages)..where((r) => r.id.equals(m.id))).write(
      MessagesCompanion(e2e: Value(E2eMessageState.encrypted.index)),
    );
    final local = (await a.local(m.id))!;
    expect(jsonEncode(local.toJson()), contains('klucz-pliku'));
    // Także ostatnia wiadomość pokoju, odszyfrowana.
    final room = jsonDecode(
      (await (a.db.select(
        a.db.rooms,
      )..where((r) => r.id.equals('r1'))).getSingle()).json,
    ) as Map<String, Object?>;
    await (a.db.update(a.db.rooms)..where((r) => r.id.equals('r1'))).write(
      RoomsCompanion(
        json: Value(jsonEncode({...room, 'lastMessage': local.toJson()})),
        lastMessageE2e: Value(E2eMessageState.encrypted.index),
      ),
    );

    final batches = await export(a);
    final text = jsonEncode([for (final b in batches) b.toJson()]);
    expect(text, contains('tajny.pdf'));
    expect(text, isNot(contains('klucz-pliku')));
    expect(text, isNot(contains(testSession().authToken)));

    // Po przywróceniu plik dalej jest szyfrowany, tylko bez klucza: aplikacja pokaże, że
    // jest niedostępny, zamiast brać szyfrogram z serwera za zwykły plik.
    final b = profile(server: a.server);
    await b.connect();
    // Przed uzgodnieniem: atrapa serwera podaje klucz jawnie.
    for (final batch in batches) {
      await b.account.archive.restoreBatch(batch);
    }
    final restored = (await b.local(m.id))!.attachments.single;
    expect(restored.title, 'tajny.pdf');
    expect(restored.encryption, isNotNull);
    expect(restored.encryption, isNot(contains('key')));
  });

  test('pokój szyfrowany: po przywróceniu klucze plików wracają z szyfrogramu, '
      'gdy urządzenie ma klucz pokoju; bez klucza treść zostaje', () async {
    const groupRetention = {
      ...retention,
      'RetentionPolicy_AppliesToGroups': true,
      'RetentionPolicy_TTL_Groups': maxAge,
    };
    late FakeCipher cipherA;
    final a = Harness(
      config: config,
      settings: groupRetention,
      e2ee: (server) => cipherA = FakeCipher(server),
    );
    harnesses.add(a);
    a.server.addRoom('r1', type: RoomType.privateGroup, encrypted: true);
    cipherA.keys['r1'] = 'k1';
    final m = a.server.postEncrypted(
      'r1',
      fakeEncrypt('k1', {
        'msg': 'plik',
        'attachments': [
          {
            'type': 'file',
            'title': 'tajny.pdf',
            'title_link': '/file-upload/F/tajny.pdf',
            'encryption': {'key': 'klucz-pliku', 'iv': 'iv'},
          },
        ],
      }),
    );
    await a.account.archive.setEnabled(enabled: true);
    await a.connect();
    await a.messages.openRoom('r1');
    await a.idle();
    await a.account.whenDecrypted();
    expect(
      (await a.local(m.id))!.attachments.single.encryption?['key'],
      'klucz-pliku',
    );
    final batches = await export(a);
    expect(
      jsonEncode([for (final b in batches) b.toJson()]),
      isNot(contains('klucz-pliku')),
    );
    // Serwer usunął wiadomość po terminie: zostaje tylko kopia z pliku.
    a.server.clock += 2 * maxAge;
    a.server.prune('r1', before: ms(a.server.clock - maxAge));

    Future<Harness> restored({required bool key}) async {
      late FakeCipher cipher;
      final h = Harness(
        config: config,
        settings: groupRetention,
        server: a.server,
        e2ee: (server) => cipher = FakeCipher(server),
      );
      harnesses.add(h);
      if (key) cipher.keys['r1'] = 'k1';
      await h.connect();
      await restore(h, batches);
      await h.account.whenDecrypted();
      await h.idle();
      return h;
    }

    final withKey = await restored(key: true);
    final file = (await withKey.local(m.id))!;
    expect(file.text, 'plik');
    expect(file.e2e, E2eMessageState.encrypted);
    expect(file.attachments.single.encryption?['key'], 'klucz-pliku');

    final withoutKey = await restored(key: false);
    final locked = (await withoutKey.local(m.id))!;
    expect(locked.text, 'plik');
    expect(locked.attachments.single.title, 'tajny.pdf');
    expect(locked.attachments.single.encryption, isNot(contains('key')));
  });
}
