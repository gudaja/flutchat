import 'dart:async';

import 'package:flutchat/src/room/presence_registry.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rc_core/rc_core.dart';

import '../helpers/fakes.dart';

void main() {
  late MockRestApi rest;
  late MockRealtime realtime;
  late StreamController<RealtimeEvent> events;
  late StreamController<RealtimeStatus> status;
  late PresenceRegistry registry;

  setUpAll(() => registerFallbackValue(<String>{}));

  setUp(() {
    rest = MockRestApi();
    realtime = MockRealtime();
    events = StreamController.broadcast();
    status = StreamController.broadcast();
    when(() => realtime.events).thenAnswer((_) => events.stream);
    when(() => realtime.statusChanges).thenAnswer((_) => status.stream);
    when(() => rest.presence(any())).thenAnswer((_) async => {});
    registry = PresenceRegistry(realtime, rest: rest);
  });

  tearDown(() async {
    await events.close();
    await status.close();
  });

  group('pamięć (f37)', () {
    testWidgets(
      'karty użytkowników otwierane po kolei nie zostawiają powiadamiaczy',
      (tester) async {
        // Jak przewijanie listy członków albo otwieranie kart: każdy użytkownik na chwilę.
        for (var i = 0; i < 50; i++) {
          await tester.pumpWidget(
            Directionality(
              textDirection: TextDirection.ltr,
              child: LivePresence(
                key: ValueKey(i),
                registry: registry,
                userId: 'u$i',
                initial: UserPresence.online,
                builder: (context, presence) => Text('$presence'),
              ),
            ),
          );
        }
        expect(registry.notifierCount, 1);
        expect(registry.watched, {'u49'});

        await tester.pumpWidget(const SizedBox());
        expect(registry.notifierCount, 0);
        expect(registry.watched, isEmpty);
      },
    );

    test(
      'powiadamiacz słuchany po zwolnieniu zostaje do odejścia słuchacza',
      () {
        final release = registry.watch({'a'}, known: {'a': UserPresence.away});
        final listenable = registry.listenable('a');
        void listener() {}
        listenable.addListener(listener);

        release();
        expect(registry.notifierCount, 1);
        expect(listenable.value, isNull);

        listenable.removeListener(listener);
        expect(registry.notifierCount, 0);
      },
    );

    test('powiadamiacz śledzonego użytkownika zostaje bez słuchaczy', () {
      registry.watch({'a'}, known: {'a': UserPresence.away});
      final listenable = registry.listenable('a');
      void listener() {}
      listenable.addListener(listener);
      listenable.removeListener(listener);

      expect(registry.notifierCount, 1);
      expect(registry.listenable('a'), same(listenable));
      expect(listenable.value, UserPresence.away);
    });

    test('f39: powiadamiacz trzymany między removeListener a addListener dalej dostaje zmiany', () async {
      final listenable = registry.listenable('a');
      void listener() {}
      listenable
        ..addListener(listener)
        // Rejestr go zapomina (nikt nie słucha, „a” nie jest śledzony)…
        ..removeListener(listener)
        // …a trzymający słucha dalej tego samego obiektu.
        ..addListener(listener);

      final release = registry.watch({'a'}, known: {'a': UserPresence.away});
      expect(listenable.value, UserPresence.away);
      expect(registry.listenable('a'), same(listenable));

      release();
      listenable.removeListener(listener);
      expect(registry.notifierCount, 0);
    });

    test('f39: dwa widżety w jednej klatce: stary i nowy powiadamiacz dostają zmiany', () async {
      void first() {}
      void second() {}
      final old = registry.listenable('a');
      old
        ..addListener(first)
        ..removeListener(first);
      // Drugi widżet wziął powiadamiacz po zapomnieniu, a pierwszy znowu słucha starego.
      final fresh = registry.listenable('a');
      expect(fresh, isNot(same(old)));
      fresh.addListener(second);
      old.addListener(first);

      final release = registry.watch({'a'}, known: {'a': UserPresence.busy});
      expect(fresh.value, UserPresence.busy);
      expect(old.value, UserPresence.busy);
      events.add(const PresenceChanged('a', UserPresence.online));
      await pumpEventQueue();
      expect(old.value, UserPresence.online);

      release();
      old.removeListener(first);
      fresh.removeListener(second);
      await pumpEventQueue();
      expect(registry.notifierCount, 0);
    });

    test('zamknięcie kończy słuchanie połączenia, a późne zwolnienie nic nie psuje', () async {
      final release = registry.watch({'a', 'b'});
      await pumpEventQueue();
      expect(events.hasListener, isTrue);
      expect(status.hasListener, isTrue);

      registry.dispose();
      await pumpEventQueue();
      expect(events.hasListener, isFalse);
      expect(status.hasListener, isFalse);

      // Lista pokoi zamyka się po koncie i zwalnia swoich rozmówców.
      release();
      expect(registry.watch({'c'}), isA<void Function()>());
      expect(events.hasListener, isFalse);
    });
  });
}
