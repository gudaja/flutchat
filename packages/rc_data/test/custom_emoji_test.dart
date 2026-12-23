import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_data/rc_data.dart';
import 'package:rc_data/src/custom_emoji_store.dart';
import 'package:rc_data/src/custom_emoji_sync.dart';
import 'package:rc_data/src/local_store.dart';
import 'package:test/test.dart';

import 'support/harness.dart';

/// Własne emoji serwera w bazie konta i ostatnio używane emoji.
void main() {
  late Directory dir;
  late File file;
  final opened = <Harness>[];

  setUp(() async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    dir = await Directory.systemTemp.createTemp('rc_data_emoji');
    file = File('${dir.path}/konto.sqlite');
  });

  tearDown(() async {
    for (final h in opened) {
      await h.dispose();
    }
    opened.clear();
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = false;
    await dir.delete(recursive: true);
  });

  Harness open({FakeServer? server}) {
    final h = Harness(executor: NativeDatabase(file), server: server);
    opened.add(h);
    return h;
  }

  Future<void> close(Harness h) async {
    opened.remove(h);
    expect(h.errors, isEmpty);
    await h.dispose();
  }

  Future<void> until(bool Function() condition) async {
    for (var i = 0; i < 200 && !condition(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 2));
    }
    expect(condition(), isTrue, reason: 'warunek nie został spełniony');
  }

  Set<String> names(List<CustomEmoji> list) => {for (final e in list) e.name};

  test('pierwsze połączenie pobiera wszystko, kolejne tylko zmiany', () async {
    final server = FakeServer()
      ..putEmoji('E1', 'parrot', aliases: ['papuga'])
      ..putEmoji('E2', 'kot');
    final h = open(server: server);
    final seen = Recorder(h.account.watchCustomEmoji());
    await h.connect();
    await until(() => seen.values.isNotEmpty && seen.values.last.length == 2);
    expect(server.emojiCalls, ['']);

    server
      ..putEmoji('E2', 'kot2')
      ..deleteEmoji('E1')
      ..putEmoji('E3', 'pies');
    final latest = server.emojis['E3']!.updatedAt!;
    h.realtime
      ..disconnect()
      ..connect();
    await until(() => names(seen.values.last).contains('pies'));
    expect(names(seen.values.last), {'kot2', 'pies'});
    // Zapytanie od czasu poprzedniego pobrania minus 1 ms (serwer porównuje ostro).
    final since = int.parse(server.emojiCalls.last);
    expect(server.emojiCalls, hasLength(2));
    expect(since, lessThan(latest.millisecondsSinceEpoch));
    await seen.cancel();
    await close(h);

    // Bez sieci: zapamiętane od pierwszej wartości, bez zapytania do serwera.
    final offline = FakeServer();
    final again = open(server: offline);
    final first = await again.account.watchCustomEmoji().first;
    expect(names(first), {'kot2', 'pies'});
    expect(offline.emojiCalls, isEmpty);

    // Kolejne pobranie po ponownym otwarciu jest przyrostowe.
    await again.account.refreshCustomEmoji();
    expect(offline.emojiCalls.single, isNotEmpty);
  });

  test('zdarzenia na żywo zmieniają listę i uzupełniają ją z serwera', () async {
    final server = FakeServer()..putEmoji('E1', 'parrot');
    final h = open(server: server);
    final seen = Recorder(h.account.watchCustomEmoji());
    await h.connect();
    await until(() => seen.values.isNotEmpty && seen.values.last.isNotEmpty);

    final added = server.putEmoji('E2', 'nowy');
    h.realtime.serverEvent(CustomEmojiChanged(added));
    await until(() => names(seen.values.last).contains('nowy'));

    // Pierwsze zdarzenie przy dodaniu nie ma `_id`: lista przychodzi z serwera.
    server.putEmoji('E3', 'trzeci');
    h.realtime.serverEvent(const CustomEmojiChanged(null));
    await until(() => names(seen.values.last).contains('trzeci'));

    server.deleteEmoji('E1');
    h.realtime.serverEvent(const CustomEmojiDeleted(id: 'E1', name: 'parrot'));
    await until(() => !names(seen.values.last).contains('parrot'));
    expect(names(seen.values.last), {'nowy', 'trzeci'});
    await until(() => server.emojiCalls.length >= 4);
    await seen.cancel();
    await close(h);

    final again = open(server: FakeServer());
    expect(names(await again.account.watchCustomEmoji().first), {
      'nowy',
      'trzeci',
    });
  });

  test('odświeżenia w trakcie innego czekają na jedno kolejne', () async {
    final server = FakeServer()..putEmoji('E1', 'a');
    final gate = Completer<void>();
    server.gates['customEmojis'] = gate.future;
    final h = open(server: server);
    final first = h.account.refreshCustomEmoji();
    await until(() => server.emojiCalls.length == 1);
    final waiting = [
      h.account.refreshCustomEmoji(),
      h.account.refreshCustomEmoji(),
      h.account.refreshCustomEmoji(),
    ];
    gate.complete();
    await first;
    await Future.wait(waiting);
    expect(server.emojiCalls.length, 2);
  });

  test('błąd odświeżenia trafia do wywołującego, lista zostaje', () async {
    final server = FakeServer()..putEmoji('E1', 'a');
    final h = open(server: server);
    await h.account.refreshCustomEmoji();
    server.fail('customEmojis', const RcNetworkException('brak sieci'));
    await expectLater(
      h.account.refreshCustomEmoji(),
      throwsA(isA<RcNetworkException>()),
    );
    expect(names(await h.account.watchCustomEmoji().first), {'a'});
  });

  test('wylogowanie usuwa emoji i ostatnio używane', () async {
    final server = FakeServer()..putEmoji('E1', 'a');
    final h = open(server: server);
    await h.account.refreshCustomEmoji();
    h.account.saveRecentEmoji(['smile', 'a']);
    await until(() => true);
    await h.account.wipe();
    expect(await h.account.watchCustomEmoji().first, isEmpty);
    expect(await h.account.recentEmoji(), isEmpty);
    await close(h);
    final again = open(server: FakeServer());
    expect(await again.account.watchCustomEmoji().first, isEmpty);
  });

  test('ostatnio używane są zapamiętane w bazie konta', () async {
    final h = open();
    expect(await h.account.recentEmoji(), isEmpty);
    h.account.saveRecentEmoji(['thumbsup', 'parrot', 'smile']);
    await close(h);
    final again = open();
    expect(await again.account.recentEmoji(), ['thumbsup', 'parrot', 'smile']);
  });

  group('CustomEmojiSync: wylogowanie, zamknięcie, długa przerwa', () {
    late LocalStore store;
    late FakeServer server;
    late List<Object> errors;
    final syncs = <CustomEmojiSync>[];

    setUp(() {
      store = LocalStore(RcDatabase(NativeDatabase.memory()));
      server = FakeServer();
      errors = [];
    });

    tearDown(() async {
      for (final sync in syncs) {
        await sync.close();
      }
      syncs.clear();
      await store.close();
    });

    CustomEmojiSync create({DateTime Function()? now}) {
      final sync = CustomEmojiSync(
        rest: server,
        realtime: FakeRealtime(),
        store: store,
        onError: (error, _) => errors.add(error),
        now: now,
      );
      syncs.add(sync);
      return sync;
    }

    Future<void> settle() async {
      for (var i = 0; i < 20; i++) {
        await Future<void>.delayed(Duration.zero);
      }
    }

    test('wylogowanie w trakcie wczytywania nie przywraca emoji', () async {
      await store.applyCustomEmoji(
        updated: [const CustomEmoji(id: 'E1', name: 'stare', extension: 'png')],
        syncedUntil: DateTime.utc(2026),
      );
      final sync = create()..forget();
      await sync.restored;
      expect(sync.current, isEmpty);
      expect(await sync.watch().first, isEmpty);
    });

    test('watch anulowany przed wczytaniem nie zostawia słuchacza', () async {
      final sync = create();
      final sub = sync.watch().listen((_) {});
      await sub.cancel();
      await sync.restored;
      await settle();
      expect(sync.hasWatchers, isFalse);
    });

    test(
      'po wylogowaniu odświeżenie czekające w kolejce nie wysyła zapytania',
      () async {
        final gate = Completer<void>();
        server
          ..putEmoji('E1', 'a')
          ..gates['customEmojis'] = gate.future;
        final sync = create();
        final running = sync.refresh();
        await until(() => server.emojiCalls.length == 1);
        final pending = sync.refresh();
        sync.forget();
        gate.complete();
        await running;
        await pending;
        await settle();
        expect(server.emojiCalls, hasLength(1));
        expect(sync.current, isEmpty);
      },
    );

    test(
      'zamknięcie w trakcie odświeżenia: bez zapisu i bez zapytań',
      () async {
        final gate = Completer<void>();
        server
          ..putEmoji('E1', 'a')
          ..gates['customEmojis'] = gate.future;
        final sync = create();
        syncs.remove(sync);
        final running = sync.refresh();
        await until(() => server.emojiCalls.length == 1);
        final pending = sync.refresh();
        await sync.close();
        await store.close();
        gate.complete();
        await running;
        await pending;
        await settle();
        expect(server.emojiCalls, hasLength(1));
        expect(errors, isEmpty);
        store = LocalStore(RcDatabase(NativeDatabase.memory()));
      },
    );

    test('po przerwie dłuższej niż kosz serwera pobiera pełną listę', () async {
      var now = DateTime.utc(2026, 12, 2);
      server
        ..putEmoji('E1', 'parrot')
        ..putEmoji('E2', 'kot');
      final sync = create(now: () => now);
      await sync.refresh();
      expect(server.emojiCalls, ['']);

      // Krótka przerwa: przyrostowo.
      now = now.add(const Duration(days: 10));
      await sync.refresh();
      expect(server.emojiCalls.last, isNotEmpty);

      // 45 dni bez aplikacji: usunięcie wypadło już z kosza serwera.
      server
        ..deleteEmoji('E1')
        ..emojiTrash.clear();
      now = now.add(const Duration(days: 45));
      await sync.refresh();
      expect(server.emojiCalls.last, '');
      expect(names(sync.current), {'kot'});

      // Czas ostatniego pobrania jest w bazie: po ponownym otwarciu znów przyrostowo.
      await sync.close();
      syncs.remove(sync);
      final again = create(now: () => now.add(const Duration(days: 1)));
      await again.refresh();
      expect(server.emojiCalls.last, isNotEmpty);
      expect(names(again.current), {'kot'});
      expect((await store.readCustomEmoji()).emojis.map((e) => e.id), ['E2']);
    });
  });
}
