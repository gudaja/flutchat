// Czasy odszyfrowania 1000 wiadomości. Zwykłe (nieszyfrowane) wiadomości przechodzą przez
// klienta bez pracy kryptograficznej, więc zwykłe pokoje nie zwalniają.
@TestOn('vm')
library;

import 'dart:io';

import 'package:rc_core/rc_core.dart';
import 'package:rc_e2ee/rc_e2ee.dart';
import 'package:test/test.dart';

import 'support/clients.dart';
import 'support/fake_server.dart';

void main() {
  test('1000 wiadomości: szyfrowane i zwykłe', () async {
    final server = FakeE2eServer();
    final (alice, _) = await readyClient(server, 'alice');
    final (bob, _) = await readyClient(server, 'bob');
    server.createRoom('r1', ['alice', 'bob']);
    await syncAll(server, {'alice': alice, 'bob': bob});

    final encrypted = <Json>[];
    for (var i = 0; i < 1000; i++) {
      encrypted.add(
        (await alice.sendText(
          id: 'm$i',
          rid: 'r1',
          text: 'Wiadomość numer $i z odrobiną treści, żeby nie była pusta 🔐',
        ))!,
      );
    }
    final plain = [
      for (var i = 0; i < 1000; i++)
        {
          '_id': 'p$i',
          'rid': 'zwykly',
          'msg': 'Zwykła wiadomość $i',
          'ts': '2026-12-23T00:00:00.000Z',
          'u': {'_id': 'alice', 'username': 'alice'},
        },
    ];

    // Rozgrzewka (JIT, import kluczy).
    await bob.decryptMessages(encrypted.take(20));
    await bob.decryptMessages(plain.take(20));

    final e2e = Stopwatch()..start();
    final results = await bob.decryptMessages(encrypted);
    e2e.stop();
    final sequential = Stopwatch()..start();
    for (final m in encrypted) {
      await bob.decryptMessage(m);
    }
    sequential.stop();
    final normal = Stopwatch()..start();
    final plainResults = await bob.decryptMessages(plain);
    normal.stop();

    expect(results.whereType<E2eDecrypted>(), hasLength(1000));
    expect(plainResults.whereType<E2eNotEncrypted>(), hasLength(1000));
    stdout.writeln(
      'Odszyfrowanie 1000 wiadomości E2EE: ${e2e.elapsedMilliseconds} ms '
      '(równolegle), ${sequential.elapsedMilliseconds} ms (po kolei); '
      '1000 zwykłych przez klienta E2EE: ${normal.elapsedMicroseconds} µs',
    );
    // Progi z dużym zapasem, tylko przeciw rażącym regresjom.
    expect(e2e.elapsed, lessThan(const Duration(seconds: 10)));
    expect(normal.elapsed, lessThan(const Duration(milliseconds: 200)));
  });
}
