import 'package:rc_core/rc_core.dart';
import 'package:rc_data/rc_data.dart';
import 'package:test/test.dart';

import 'support/harness.dart';

/// Oś pokoju jest ciągła: wiadomości zapisane dalej niż pobrana historia (wiadomość
/// początkowa starego wątku, okno skoku) nie robią w niej luki. Skok do wiadomości otwiera
/// osobne okno, które łączy się z osią, gdy do niej dorośnie.
void main() {
  late Harness h;

  tearDown(() async {
    expect(h.errors, isEmpty);
    await h.dispose();
  });

  /// Pokój z [count] wiadomościami `w0`…, strona historii 5, strona zmian 3 z limitem 4.
  Future<List<Message>> room({int count = 30}) async {
    h = Harness(
      config: const SyncConfig(
        historyPageSize: 5,
        threadPageSize: 4,
        syncPageSize: 3,
        maxSyncPages: 4,
        retryDelay: Duration(milliseconds: 5),
        roomWatchWait: Duration(milliseconds: 5),
      ),
    );
    h.server.addRoom('r1');
    final posted = [for (var i = 0; i < count; i++) h.server.post('r1', 'w$i')];
    await h.connect();
    await h.messages.openRoom('r1');
    await h.idle();
    return posted;
  }

  List<String> texts(Iterable<Message> messages) => [
    for (final m in messages) m.text,
  ];

  group('oś bez luk', () {
    test('wiadomość początkowa starego wątku nie wchodzi na oś', () async {
      final posted = await room();
      h.server.post('r1', 'odpowiedź', threadId: posted[3].id);
      await h.idle();
      expect(await h.timelineTexts('r1'), ['w29', 'w28', 'w27', 'w26', 'w25']);

      await h.threads.openThread('r1', posted[3].id);
      await h.idle();
      // Rodzic jest w bazie (widok wątku go ma), ale nie na osi: inaczej pod w25 stałby w3.
      expect((await h.thread('r1', posted[3].id)).parent!.text, 'w3');
      expect(await h.timelineTexts('r1'), ['w29', 'w28', 'w27', 'w26', 'w25']);

      while (await h.messages.loadOlder('r1')) {}
      expect(await h.timelineTexts('r1'), [
        for (var i = 29; i >= 0; i--) 'w$i',
      ]);
    });

    test('stare odpowiedzi wątku nie przesuwają granicy osi', () async {
      final posted = await room();
      final old = posted[1];
      for (var i = 0; i < 3; i++) {
        h.server.post('r1', 'odp $i', threadId: posted[0].id);
      }
      await h.threads.openThread('r1', posted[0].id);
      await h.idle();
      // Zmiana starej wiadomości spoza osi: bez dziury (pomijana, wróci z historią).
      h.server.edit(old.id, 'stara po edycji');
      await h.idle();
      expect(await h.local(old.id), isNull);
      expect(await h.timelineTexts('r1'), ['w29', 'w28', 'w27', 'w26', 'w25']);
    });

    test('nieznana wiadomość starsza niż strona nie zostaje usunięta, tylko '
        'ukryta, a strona starsza zastępuje jej zakres', () async {
      final posted = await room();
      // Przerwa: w ciągu niej usunięto w10; lokalnie go nie ma, ale spróbujmy wstrzyknąć
      // jego starą wersję jak spóźnione zdarzenie: nie wchodzi przed granicę osi.
      h.server.remove(posted[10].id);
      h.realtime.emit(MessageChanged(posted[10]));
      await h.idle();
      expect(await h.local(posted[10].id), isNull);
      while (await h.messages.loadOlder('r1')) {}
      expect(texts(await h.timeline('r1')), [
        for (var i = 29; i >= 0; i--)
          if (i != 10) 'w$i',
      ]);
    });

    test('starsza strona usuwa ze swojego zakresu wiadomości, których nie '
        'ma już na serwerze', () async {
      final posted = await room();
      // Wiadomość z zakresu przyszłej strony trafia do bazy oknem skoku…
      final window = await h.operations.openWindow('r1', posted[22].id);
      await window.close();
      expect(await h.local(posted[21].id), isNotNull);
      // …a potem znika z serwera bez śladu w koszu (np. `_hidden`).
      h.server.messages.remove(posted[21].id);
      while (await h.messages.loadOlder('r1')) {}
      expect(await h.local(posted[21].id), isNull);
      expect(texts(await h.timeline('r1')), [
        for (var i = 29; i >= 0; i--)
          if (i != 21) 'w$i',
      ]);
    });
  });

  group('okno skoku', () {
    test('wiadomość na osi: okno od razu połączone, bez żądań', () async {
      final posted = await room();
      final before = h.server.count('history');
      final window = await h.operations.openWindow('r1', posted[27].id);
      final snapshot = await window.watch().first;
      expect(snapshot.joined, isTrue);
      expect(snapshot.messages, isEmpty);
      expect(h.server.count('history'), before);
      await window.close();
    });

    test('daleki skok: osobne okno, oś bez zmian, potem połączenie', () async {
      final posted = await room();
      final window = await h.operations.openWindow('r1', posted[8].id);
      var snapshot = await window.watch().first;
      expect(snapshot.joined, isFalse);
      expect(texts(snapshot.messages), ['w10', 'w9', 'w8', 'w7', 'w6']);
      expect(snapshot.hasOlder, isTrue);
      expect(snapshot.hasNewer, isTrue);
      // Oś pokoju zostaje ciągła mimo wiadomości okna w bazie.
      expect(await h.timelineTexts('r1'), ['w29', 'w28', 'w27', 'w26', 'w25']);

      expect(await window.loadOlder(), isTrue);
      snapshot = await window.watch().first;
      expect(texts(snapshot.messages).last, 'w2');

      var pages = 0;
      while (await window.loadNewer()) {
        pages++;
      }
      expect(pages, greaterThan(0));
      snapshot = await window.watch().first;
      expect(snapshot.joined, isTrue);
      // Oś sięga teraz starszego końca okna, bez luk.
      expect(await h.timelineTexts('r1'), [
        for (var i = 29; i >= 2; i--) 'w$i',
      ]);
      while (await h.messages.loadOlder('r1')) {}
      expect(await h.timelineTexts('r1'), [
        for (var i = 29; i >= 0; i--) 'w$i',
      ]);
      await window.close();
    });

    test(
      'pokój pobrany od nowa (zbyt duża luka): okno pobiera się od nowa',
      () async {
        final posted = await room();
        final window = await h.operations.openWindow('r1', posted[8].id);
        final recorder = Recorder(window.watch());
        await h.idle();
        expect(texts(recorder.values.last.messages), [
          'w10',
          'w9',
          'w8',
          'w7',
          'w6',
        ]);

        h.realtime.disconnect();
        h.server.edit(posted[9].id, 'w9 po edycji');
        for (var i = 0; i < 20; i++) {
          h.server.post('r1', 'nowa $i');
        }
        h.realtime.connect();
        await h.idle();
        expect(
          h.server.count('history'),
          greaterThan(2),
          reason: 'pokój od nowa',
        );
        final snapshot = recorder.values.last;
        expect(snapshot.joined, isFalse);
        expect(texts(snapshot.messages), [
          'w10',
          'w9 po edycji',
          'w8',
          'w7',
          'w6',
        ]);
        expect(snapshot.hasOlder, isTrue);
        expect(snapshot.hasNewer, isTrue);
        expect(
          recorder.values.where((s) => s.messages.isEmpty),
          isEmpty,
          reason: 'okno nie opustoszało na czas pobierania',
        );
        expect(await window.loadOlder(), isTrue);
        expect(texts((await window.watch().first).messages).last, 'w2');
        await recorder.cancel();
        await window.close();
      },
    );

    test('pokój od nowa, a wiadomość okna usunięta w luce: okno łączy się z osią', () async {
      final posted = await room();
      final window = await h.operations.openWindow('r1', posted[8].id);
      h.realtime.disconnect();
      // Usunięcie bez śladu w koszu (jak `_hidden`), więc zmiany go nie pokażą.
      h.server.messages.remove(posted[8].id);
      for (var i = 0; i < 20; i++) {
        h.server.post('r1', 'nowa $i');
      }
      h.realtime.connect();
      await h.idle();
      final snapshot = await window.watch().first;
      expect(snapshot.joined, isTrue);
      expect(snapshot.messages, isEmpty);
      await window.close();
    });

    test('okno sięgające osi łączy się od razu', () async {
      final posted = await room(count: 12);
      // Oś: w11…w7; okno wokół w5 (w7…w3) zachodzi na nią.
      final window = await h.operations.openWindow('r1', posted[5].id);
      final snapshot = await window.watch().first;
      expect(snapshot.joined, isTrue);
      expect(await h.timelineTexts('r1'), [
        for (var i = 11; i >= 3; i--) 'w$i',
      ]);
      await window.close();
    });

    test('zmiany i usunięcia na żywo widać w oknie', () async {
      final posted = await room();
      final window = await h.operations.openWindow('r1', posted[8].id);
      final recorder = Recorder(window.watch());
      h.server.edit(posted[9].id, 'w9 po edycji');
      h.server.remove(posted[7].id);
      await h.idle();
      expect(texts(recorder.values.last.messages), [
        'w10',
        'w9 po edycji',
        'w8',
        'w6',
      ]);
      await recorder.cancel();
      await window.close();
    });

    test('okno zastępuje swój zakres: znikają usunięte bez śladu', () async {
      final posted = await room();
      // Stara wiadomość w bazie (np. rodzic wątku), potem usunięta bez kosza.
      h.server.post('r1', 'odpowiedź', threadId: posted[8].id);
      await h.threads.openThread('r1', posted[9].id);
      await h.idle();
      expect(await h.local(posted[9].id), isNotNull);
      h.server.messages.remove(posted[9].id);
      final window = await h.operations.openWindow('r1', posted[8].id);
      expect(await h.local(posted[9].id), isNull);
      expect(texts((await window.watch().first).messages), [
        'w11',
        'w10',
        'w8',
        'w7',
        'w6',
      ]);
      await window.close();
    });

    test('nieznana wiadomość: RcException', () async {
      await room(count: 3);
      await expectLater(
        h.operations.openWindow('r1', 'brak'),
        throwsA(isA<RcException>()),
      );
    });

    test('pokój bez stanu synchronizacji najpierw dostaje oś', () async {
      h = Harness(
        config: const SyncConfig(
          historyPageSize: 5,
          retryDelay: Duration(milliseconds: 5),
        ),
      );
      h.server.addRoom('r1');
      final posted = [for (var i = 0; i < 20; i++) h.server.post('r1', 'w$i')];
      await h.connect();
      final window = await h.operations.openWindow('r1', posted[3].id);
      expect((await window.watch().first).joined, isFalse);
      expect(await h.timelineTexts('r1'), ['w19', 'w18', 'w17', 'w16', 'w15']);
      await window.close();
    });
  });
}
