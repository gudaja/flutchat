import 'package:rc_core/rc_core.dart';
import 'package:rc_data/rc_data.dart';
import 'package:test/test.dart';

import 'support/harness.dart';

/// ARC-05: wiadomość usunięta w pokoju, którego nikt nie obserwuje, znika z bazy i z wyników
/// szukania po sprawdzeniu usunięć w pokojach z wyników.
void main() {
  late Harness h;

  tearDown(() async {
    expect(h.errors, isEmpty);
    await h.dispose();
  });

  Future<List<String>> texts(String text) async => [
    for (final hit in (await h.account.search.search(
      MessageSearchQuery(text: text),
    )).hits)
      hit.message.text,
  ];

  /// Pokoje pobrane przy otwarciu i zamknięte: zdarzenia z nich już nie docierają.
  Future<Map<String, Message>> closedRooms(List<String> rids) async {
    final posted = <String, Message>{};
    for (final rid in rids) {
      h.server.addRoom(rid);
      posted[rid] = h.server.post(rid, 'faktura $rid');
      h.server.post(rid, 'inna faktura $rid');
    }
    await h.connect();
    for (final rid in rids) {
      await h.messages.openRoom(rid);
      await h.idle();
      await h.messages.closeRoom(rid);
    }
    await h.idle();
    return posted;
  }

  test('usunięta ręcznie w nieobserwowanym pokoju znika po szukaniu', () async {
    h = Harness();
    final posted = await closedRooms(['r1']);
    h.server.remove(posted['r1']!.id);
    await h.idle();
    // Bez zdarzenia baza jeszcze jej nie zna: pierwsze szukanie ją pokazuje.
    final changes = Recorder(h.account.search.watchChanges());
    expect(await texts('faktura'), ['inna faktura r1', 'faktura r1']);
    await h.idle();
    expect(await h.local(posted['r1']!.id), isNull);
    expect(await texts('faktura'), ['inna faktura r1']);
    expect(changes.values, contains(equals({'r1'})));
    await changes.cancel();
  });

  test('pamięć świeżości: drugie szukanie nie pyta serwera', () async {
    h = Harness();
    await closedRooms(['r1']);
    await texts('faktura');
    await h.idle();
    final calls = h.server.count('deletedMessages');
    expect(calls, greaterThan(0));
    await texts('faktura');
    await h.idle();
    expect(h.server.count('deletedMessages'), calls);
  });

  test('pokój otwarty dostaje usunięcia na żywo: bez zapytań', () async {
    h = Harness();
    h.server.addRoom('r1');
    final first = h.server.post('r1', 'faktura');
    await h.connect();
    await h.messages.openRoom('r1');
    await h.idle();
    final calls = h.server.count('deletedMessages');
    h.server.remove(first.id);
    await h.idle();
    expect(await texts('faktura'), isEmpty);
    h.server.post('r1', 'faktura druga');
    await h.idle();
    expect(await texts('faktura'), ['faktura druga']);
    await h.idle();
    expect(h.server.count('deletedMessages'), calls);
  });

  test('bez sieci wyniki z urządzenia zostają', () async {
    h = Harness();
    final posted = await closedRooms(['r1']);
    h.realtime.disconnect();
    h.server.remove(posted['r1']!.id);
    final calls = h.server.count('deletedMessages');
    expect(await texts('faktura'), ['inna faktura r1', 'faktura r1']);
    await h.idle();
    expect(h.server.count('deletedMessages'), calls);
    expect(await h.local(posted['r1']!.id), isNotNull);
  });

  test('najwyżej tyle żądań, ile pozwala limit w tle', () async {
    const window = Duration(milliseconds: 300);
    h = Harness(
      config: const SyncConfig(
        retryDelay: Duration(milliseconds: 5),
        roomWatchWait: Duration(milliseconds: 50),
        backgroundSyncRequests: 1,
        backgroundSyncWindow: window,
      ),
    );
    final posted = await closedRooms(['r1', 'r2']);
    // Okno limitu po synchronizacji (bez żądań w tle) jest puste.
    await Future<void>.delayed(window);
    h.server.remove(posted['r1']!.id);
    h.server.remove(posted['r2']!.id);
    final times = <String, Duration>{};
    final watch = Stopwatch()..start();
    h.server.during = (method) {
      if (method == 'deletedMessages') {
        times['${times.length}'] = watch.elapsed;
      }
    };
    await texts('faktura');
    await Future<void>.delayed(window ~/ 3);
    expect(times, hasLength(1));
    while (times.length < 2) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    // Okno liczy się od rezerwacji miejsca, a pomiar od żądania, które na obciążonym
    // komputerze idzie później. Bez limitu odstęp to kilka milisekund.
    expect(times['1']! - times['0']!, greaterThanOrEqualTo(window * 0.5));
    await h.idle();
    expect(await texts('faktura'), ['inna faktura r2', 'inna faktura r1']);
  });

  test('po odmowie z powodu limitu serwera sprawdza ponownie', () async {
    h = Harness();
    final posted = await closedRooms(['r1']);
    h.server.remove(posted['r1']!.id);
    h.server.fail(
      'deletedMessages',
      const RcRateLimitedException(
        'za dużo',
        retryAfter: Duration(milliseconds: 20),
      ),
    );
    await texts('faktura');
    // Ponowienie idzie po 20 ms od odmowy; na obciążonym komputerze później.
    final end = DateTime.now().add(const Duration(seconds: 10));
    while (await h.local(posted['r1']!.id) != null &&
        DateTime.now().isBefore(end)) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    await h.idle();
    expect(await h.local(posted['r1']!.id), isNull);
  });

  test(
    'wiadomość usunięta przez serwer po terminie zostaje w archiwum',
    () async {
      h = Harness(
        settings: const {
          'RetentionPolicy_Enabled': true,
          'RetentionPolicy_AppliesToChannels': true,
          'RetentionPolicy_TTL_Channels': 10000,
        },
      );
      await h.account.archive.setEnabled(enabled: true);
      final posted = await closedRooms(['r1']);
      h.server.clock += 20000;
      // Zadanie serwera czyści pokój, którego nikt nie obserwuje.
      h.server.prune('r1', before: ms(h.server.clock - 10000));
      await texts('faktura');
      await h.idle();
      final kept = await h.local(posted['r1']!.id);
      expect(kept?.archivedAt, isNotNull);
    },
  );

  test('sprawdzenie i odświeżenie trafień: usunięte znikają, zmienione '
      'dostają nową treść, niepasujące wypadają', () async {
    h = Harness();
    h.server.addRoom('r1');
    final a = h.server.post('r1', 'faktura pierwsza');
    final b = h.server.post('r1', 'faktura druga');
    final c = h.server.post('r1', 'faktura trzecia');
    await h.connect();
    await h.messages.openRoom('r1');
    await h.idle();
    const query = MessageSearchQuery(text: 'faktura');
    final hits = (await h.account.search.search(query)).hits;
    h.server.remove(a.id);
    h.server.edit(b.id, 'faktura poprawiona');
    h.server.edit(c.id, 'rachunek');
    await h.idle();
    final fresh = await h.account.search.recheck(query, hits);
    expect([for (final hit in fresh) hit.message.text], ['faktura poprawiona']);
    expect(fresh.single.highlights, isNotEmpty);
  });
}
