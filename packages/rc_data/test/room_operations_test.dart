import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';

import 'package:rc_core/rc_core.dart';
import 'package:test/test.dart';

import 'support/harness.dart';

/// Operacje na pokojach (f4-pokoje): zmiany lokalne od razu, wycofanie po błędzie, zgodność
/// z późniejszym zdarzeniem; tworzenie, dołączanie, członkowie, role, pliki, powiadomienia.
void main() {
  late Harness h;

  RoomOperations ops() => h.account.roomOperations;

  Future<RoomEntry?> entry(String rid) => h.rooms.watchRoom(rid).first;

  Future<List<String>> listed() async => [
    for (final e in await h.rooms.watchRooms().first) e.rid,
  ];

  Future<Subscription?> stored(String rid) async =>
      (await h.account.database.select(h.account.database.subscriptions).get())
          .where((row) => row.rid == rid)
          .map((row) => Subscription.fromJson(_decode(row.json)))
          .firstOrNull;

  setUp(() async {
    h = Harness();
    h.server
      ..addRoom('r1')
      ..addRoom('r2');
    await h.connect();
  });

  tearDown(() async {
    expect(h.errors, isEmpty);
    await h.dispose();
  });

  group('zmiana lokalna od razu', () {
    test('ulubiony widać przed odpowiedzią serwera, potem w bazie', () async {
      final gate = Completer<void>();
      h.server.gates['setFavorite'] = gate.future;
      final rooms = Recorder(h.rooms.watchRoom('r1'));
      await pumpEventQueue();
      final done = h.rooms.setFavorite('r1', favorite: true);
      await pumpEventQueue();
      expect(rooms.values.last!.subscription.favorite, isTrue);
      expect((await stored('r1'))!.favorite, isFalse, reason: 'baza czeka');
      gate.complete();
      await done;
      await h.idle();
      expect((await stored('r1'))!.favorite, isTrue);
      expect(rooms.values.last!.subscription.favorite, isTrue);
      // Bez mignięcia: od zmiany lokalnej wartość już się nie cofnęła.
      final values = [for (final e in rooms.values) e!.subscription.favorite];
      expect(values.skipWhile((f) => !f).every((f) => f), isTrue);
      await rooms.cancel();
    });

    test('błąd: zmiana znika, zdarzenie z międzyczasu zostaje', () async {
      final gate = Completer<void>();
      h.server
        ..gates['setFavorite'] = gate.future
        ..fail('setFavorite', const RcForbiddenException('nie'));
      final done = h.rooms.setFavorite('r1', favorite: true);
      await pumpEventQueue();
      expect((await entry('r1'))!.subscription.favorite, isTrue);
      // W trakcie operacji przychodzi nowa wiadomość (zdarzenie subskrypcji).
      h.server.updateSubscription('r1', (s) => s.copyWith(unread: 4));
      await pumpEventQueue();
      gate.complete();
      await expectLater(done, throwsA(isA<RcForbiddenException>()));
      final after = (await entry('r1'))!.subscription;
      expect(after.favorite, isFalse);
      expect(after.unread, 4);
    });

    test(
      'nowsze zdarzenie z innego urządzenia wygrywa z odpowiedzią',
      () async {
        final response = Completer<void>();
        h.server.responseGates['setFavorite'] = response.future;
        final done = h.rooms.setFavorite('r1', favorite: true);
        await pumpEventQueue();
        await pumpEventQueue();
        // Serwer już zapisał i rozesłał ulubiony, a inne urządzenie od razu go zdjęło.
        h.server.updateSubscription('r1', (s) => s.copyWith(favorite: false));
        await pumpEventQueue();
        response.complete();
        await done;
        await h.idle();
        expect((await stored('r1'))!.favorite, isFalse);
        expect((await entry('r1'))!.subscription.favorite, isFalse);
      },
    );

    test('kolejne kliknięcia idą po kolei, wygrywa ostatnie', () async {
      final gate = Completer<void>();
      h.server.gates['setFavorite'] = gate.future;
      final first = h.rooms.setFavorite('r1', favorite: true);
      final second = h.rooms.setFavorite('r1', favorite: false);
      await pumpEventQueue();
      expect((await entry('r1'))!.subscription.favorite, isFalse);
      gate.complete();
      await Future.wait([first, second]);
      await h.idle();
      expect(h.server.calls.where((c) => c.startsWith('setFavorite')), [
        'setFavorite r1',
        'setFavorite r1',
      ]);
      expect(h.server.subs['sub-r1']!.favorite, isFalse);
      expect((await entry('r1'))!.subscription.favorite, isFalse);
    });

    test('przeczytany i nieprzeczytany', () async {
      h.server.updateSubscription(
        'r1',
        (s) => s.copyWith(alert: true, unread: 3, userMentions: 2),
      );
      await h.idle();
      final gate = Completer<void>();
      h.server.gates['markRead'] = gate.future;
      final read = h.rooms.markRead('r1');
      await pumpEventQueue();
      var current = (await entry('r1'))!;
      expect(current.hasUnread, isFalse);
      expect(current.hasMention, isFalse);
      gate.complete();
      await read;
      h.server.fail('markUnread', const RcNetworkException('brak sieci'));
      await expectLater(
        h.rooms.markUnread('r1'),
        throwsA(isA<RcNetworkException>()),
      );
      current = (await entry('r1'))!;
      expect(current.hasUnread, isFalse);
      await h.rooms.markUnread('r1');
      expect((await entry('r1'))!.hasUnread, isTrue);
    });

    test('bez połączenia: zmiana widoczna od razu, na serwer po powrocie '
        'połączenia', () async {
      h.realtime.disconnect();
      await pumpEventQueue();
      final favorite = h.rooms.setFavorite('r1', favorite: true);
      final unread = h.rooms.markUnread('r2');
      final hidden = h.rooms.hide('r2');
      await pumpEventQueue();
      expect((await entry('r1'))!.subscription.favorite, isTrue);
      expect(await listed(), ['r1'], reason: 'ukryty od razu');
      expect(
        h.server.calls.where(
          (c) => c.startsWith('setFavorite') || c.startsWith('markUnread'),
        ),
        isEmpty,
        reason: 'czeka na połączenie',
      );
      h.realtime.connect();
      await Future.wait([favorite, unread, hidden]);
      await h.idle();
      expect(h.server.subs['sub-r1']!.favorite, isTrue);
      expect(h.server.subs['sub-r2']!.alert, isTrue);
      expect(h.server.subs['sub-r2']!.open, isFalse);
      expect((await stored('r1'))!.favorite, isTrue);
    });

    test('NAP-33: zmiany bez połączenia przetrwają ponowne uruchomienie; '
        'wygrywa ostatnia', () async {
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
      addTearDown(
        () => driftRuntimeOptions.dontWarnAboutMultipleDatabases = false,
      );
      final dir = Directory.systemTemp.createTempSync('rc-data-');
      addTearDown(() => dir.deleteSync(recursive: true));
      final file = File('${dir.path}/konto.sqlite');
      final first = Harness(executor: NativeDatabase(file));
      first.server
        ..addRoom('r1')
        ..addRoom('r2');
      await first.connect();
      first.realtime.disconnect();
      await pumpEventQueue();
      for (final change in [
        first.rooms.setFavorite('r1', favorite: true),
        first.rooms.setFavorite('r1', favorite: false),
        first.rooms.setFavorite('r1', favorite: true),
        first.rooms.markUnread('r2'),
        first.rooms.hide('r2'),
      ]) {
        // Zamknięcie aplikacji: czekające zmiany kończą się błędem albo nie kończą wcale.
        unawaited(change.then((_) {}, onError: (Object _) {}));
      }
      await pumpEventQueue();
      await first.account.stop();
      await first.dispose();
      final server = first.server;
      bool sent(String call) =>
          call.startsWith('setFavorite') ||
          call.startsWith('markUnread') ||
          call.startsWith('hideRoom');
      expect(server.calls.where(sent), isEmpty);

      final second = Harness(executor: NativeDatabase(file), server: server);
      addTearDown(second.dispose);
      await second.account.start();
      await pumpEventQueue();
      // Widać od razu, jeszcze bez połączenia.
      final r1 = await second.rooms.watchRoom('r1').first;
      expect(r1!.subscription.favorite, isTrue);
      expect(
        [for (final e in await second.rooms.watchRooms().first) e.rid],
        ['r1'],
      );
      second.realtime.connect();
      await second.idle();
      expect(server.subs['sub-r1']!.favorite, isTrue);
      expect(server.subs['sub-r2']!.alert, isTrue);
      expect(server.subs['sub-r2']!.open, isFalse);
      // Jedna zmiana ulubionego: tylko ostatnia przetrwała zamknięcie.
      expect(
        server.calls.where((c) => c.startsWith('setFavorite')),
        hasLength(1),
      );
      final left = await (second.db.select(
        second.db.serverCache,
      )..where((r) => r.kind.equals('room-pending'))).get();
      expect(left, isEmpty);
      expect(second.errors, isEmpty);
      expect(first.errors, isEmpty);
    });

    test('NAP-33: nieprzeczytany bez sieci, a potem pokój przeczytany na innym '
        'urządzeniu: nowszy stan serwera zostaje', () async {
      h.realtime.disconnect();
      await pumpEventQueue();
      final unread = h.rooms.markUnread('r1');
      await pumpEventQueue();
      expect((await entry('r1'))!.hasUnread, isTrue);
      // Inne urządzenie czyta pokój już po naszej zmianie (zdarzenie do nas nie doszło).
      final sub = h.server.subs['sub-r1']!;
      h.server.subs['sub-r1'] = sub.copyWith(
        alert: false,
        updatedAt: DateTime.now().toUtc().add(const Duration(minutes: 1)),
      );
      h.realtime.connect();
      await unread;
      await h.idle();
      expect(h.server.calls.where((c) => c.startsWith('markUnread')), isEmpty);
      expect((await entry('r1'))!.hasUnread, isFalse);
    });

    test('bez połączenia opuszczenie nie czeka: błąd od razu', () async {
      h.realtime.disconnect();
      h.server.fail('leaveRoom', const RcNetworkException('brak sieci'));
      await expectLater(ops().leave('r1'), throwsA(isA<RcNetworkException>()));
      expect(await listed(), containsAll(['r1', 'r2']));
    });

    test('zatrzymanie konta kończy czekającą zmianę błędem', () async {
      h.realtime.disconnect();
      await pumpEventQueue();
      final favorite = h.rooms.setFavorite('r1', favorite: true);
      await pumpEventQueue();
      final failed = expectLater(favorite, throwsA(isA<RcNetworkException>()));
      await h.account.stop();
      await failed;
      expect((await entry('r1'))!.subscription.favorite, isFalse);
    });

    test('nieprzeczytany, potem przeczytany: spóźnione zdarzenie pierwszej '
        'operacji nie przywraca nieprzeczytanego', () async {
      final rooms = Recorder(h.rooms.watchRoom('r1'));
      await pumpEventQueue();
      // Zdarzenia obu operacji są jeszcze w drodze, gdy odpowiedzi już przyszły.
      h.realtime.queueing = true;
      final unread = h.rooms.markUnread('r1');
      final read = h.rooms.markRead('r1');
      await Future.wait([unread, read]);
      final mark = rooms.values.length;
      h.realtime.flush();
      await h.idle();
      final after = [for (final e in rooms.values.skip(mark)) e!.hasUnread];
      expect(after, everyElement(isFalse));
      expect((await entry('r1'))!.hasUnread, isFalse);
      expect((await stored('r1'))!.alert, isFalse);
      await rooms.cancel();
    });

    test('przeczytany z nową wiadomością w trakcie: bez mignięcia licznika, '
        'nowsza zmiana z innego urządzenia zostaje', () async {
      h.server.updateSubscription(
        'r1',
        (s) => s.copyWith(alert: true, unread: 3),
      );
      await h.idle();
      final rooms = Recorder(h.rooms.watchRoom('r1'));
      await pumpEventQueue();
      final gate = Completer<void>();
      h.server.gates['markRead'] = gate.future;
      final read = h.rooms.markRead('r1');
      await pumpEventQueue();
      // Nowa wiadomość dociera, zanim serwer oznaczy pokój; zdarzenie przeczytania
      // przyjdzie dopiero po odpowiedzi.
      h.server.updateSubscription('r1', (s) => s.copyWith(unread: 4));
      await pumpEventQueue();
      h.realtime.queueing = true;
      gate.complete();
      await read;
      await pumpEventQueue();
      final values = [for (final e in rooms.values) e!.subscription.unread];
      expect(values.skipWhile((u) => u != 0), everyElement(0));
      expect((await entry('r1'))!.hasUnread, isFalse);
      h.realtime.flush();
      await h.idle();
      expect((await entry('r1'))!.hasUnread, isFalse);

      // Zmiana z innego urządzenia po operacji wygrywa z jej odpowiedzią.
      h.realtime.queueing = false;
      final response = Completer<void>();
      h.server.responseGates['setFavorite'] = response.future;
      final favorite = h.rooms.setFavorite('r1', favorite: true);
      await pumpEventQueue();
      await pumpEventQueue();
      h.server.updateSubscription('r1', (s) => s.copyWith(favorite: false));
      await pumpEventQueue();
      response.complete();
      await favorite;
      await h.idle();
      expect((await entry('r1'))!.subscription.favorite, isFalse);
      await rooms.cancel();
    });

    test(
      'ukryj: znika od razu, po błędzie wraca; już ukryty to nie błąd',
      () async {
        final gate = Completer<void>();
        h.server
          ..gates['hideRoom'] = gate.future
          ..fail('hideRoom', const RcNetworkException('brak sieci'));
        final hidden = h.rooms.hide('r1');
        await pumpEventQueue();
        expect(await listed(), ['r2']);
        gate.complete();
        await expectLater(hidden, throwsA(isA<RcNetworkException>()));
        expect(await listed(), unorderedEquals(['r1', 'r2']));

        // Ukryty na innym urządzeniu; zdarzenie jeszcze nie doszło.
        h.realtime.queueing = true;
        h.server
          ..updateSubscription('r1', (s) => s.copyWith(open: false))
          ..fail(
            'hideRoom',
            const RcApiException('x', code: RoomErrorCodes.alreadyHidden),
          );
        await h.rooms.hide('r1');
        expect(await listed(), ['r2']);
        expect(await entry('r1'), isNotNull, reason: 'ukryty, ale nasz');
      },
    );

    test('otwórz ponownie: ukryty wraca na listę od razu', () async {
      await h.rooms.hide('r1');
      await h.idle();
      expect(await listed(), ['r2']);
      final gate = Completer<void>();
      h.server.gates['openRoom'] = gate.future;
      final reopened = ops().reopen('r1');
      await pumpEventQueue();
      expect(await listed(), unorderedEquals(['r1', 'r2']));
      gate.complete();
      await reopened;
      await h.idle();
      expect((await stored('r1'))!.open, isTrue);
    });
  });

  group('opuszczenie', () {
    test(
      'znika od razu; ostatni właściciel: czytelny błąd i pokój wraca',
      () async {
        h.server.members['r1'] = {
          testMe.id: ['owner'],
          other.id: [],
        };
        final gate = Completer<void>();
        h.server.gates['leaveRoom'] = gate.future;
        final leaving = ops().leave('r1');
        await pumpEventQueue();
        expect(await listed(), ['r2']);
        gate.complete();
        await expectLater(
          leaving,
          throwsA(
            isA<RcApiException>().having(
              (e) => e.code,
              'code',
              RoomErrorCodes.lastOwner,
            ),
          ),
        );
        expect(await listed(), unorderedEquals(['r1', 'r2']));
      },
    );

    test('udane: pokój znika z bazy, także bez zdarzenia', () async {
      h.server.members['r1'] = {
        testMe.id: [],
        other.id: ['owner'],
      };
      h.realtime.queueing = true;
      await ops().leave('r1');
      expect(await listed(), ['r2']);
      expect(await entry('r1'), isNull);
      h.realtime.flush();
      await h.idle();
      expect(await entry('r1'), isNull);
    });
  });

  group('tworzenie i dołączanie', () {
    test('utworzony kanał jest od razu na liście', () async {
      h.realtime.queueing = true; // subskrypcja przychodzi z delty REST
      final rid = await ops().create(
        const CreateRoomRequest(name: 'nowy', readOnly: true, topic: 'Temat'),
      );
      final created = (await entry(rid))!;
      expect(created.room?.readOnly, isTrue);
      expect(created.room?.topic, 'Temat');
      expect(created.subscription.roles, ['owner']);
    });

    test('zajęta nazwa: kod błędu; nameExists', () async {
      expect(await ops().nameExists('r1'), isTrue);
      expect(await ops().nameExists('wolna'), isFalse);
      await expectLater(
        ops().create(const CreateRoomRequest(name: 'r1')),
        throwsA(
          isA<RcApiException>().having(
            (e) => e.code,
            'code',
            RoomErrorCodes.duplicateName,
          ),
        ),
      );
    });

    test(
      'podgląd bez członkostwa nic nie zapisuje; dołączenie z hasłem',
      () async {
        h.server
          ..roomStore['pub'] = const Room(id: 'pub', type: RoomType.channel)
          ..post('pub', 'pierwsza')
          ..post('pub', 'druga')
          ..joinCodes['pub'] = 'tajne';
        final page = await ops().previewHistory('pub', count: 10);
        expect(page.messages.map((m) => m.text), ['druga', 'pierwsza']);
        expect(await h.stored('pub'), isEmpty);
        expect(await entry('pub'), isNull);

        await expectLater(
          ops().join('pub'),
          throwsA(
            isA<RcApiException>().having(
              (e) => e.code,
              'code',
              RoomErrorCodes.joinCodeRequired,
            ),
          ),
        );
        await expectLater(
          ops().join('pub', joinCode: 'złe'),
          throwsA(
            isA<RcApiException>().having(
              (e) => e.code,
              'code',
              RoomErrorCodes.joinCodeInvalid,
            ),
          ),
        );
        h.realtime.queueing = true;
        await ops().join('pub', joinCode: 'tajne');
        expect(await entry('pub'), isNotNull);
      },
    );
  });

  group('informacje i ustawienia', () {
    test('fetchRoom zapisuje pokój, do którego należę', () async {
      h.server.roomStore['r1'] = h.server.roomStore['r1']!.copyWith(
        topic: 'Nowy temat',
        updatedAt: h.server.tick(),
      );
      h.server.roomStore['obcy'] = const Room(
        id: 'obcy',
        type: RoomType.channel,
      );
      final room = await ops().fetchRoom('r1');
      expect(room.topic, 'Nowy temat');
      expect((await entry('r1'))!.room?.topic, 'Nowy temat');
      await ops().fetchRoom('obcy');
      expect(
        await h.account.database.select(h.account.database.rooms).get(),
        hasLength(2),
      );
    });

    test('saveSettings: zmiana w bazie; odmowa leci dalej', () async {
      h.realtime.queueing = true;
      await ops().saveSettings(
        'r1',
        const RoomSettingsChange(topic: 'T', announcement: 'Ogłoszenie'),
      );
      final room = (await entry('r1'))!.room!;
      expect(room.topic, 'T');
      expect(room.announcement, 'Ogłoszenie');
      await ops().saveSettings('r1', const RoomSettingsChange());
      expect(h.server.count('saveRoomSettings'), 1);

      h.server.roomStore['r1'] = h.server.roomStore['r1']!.copyWith(
        broadcast: true,
      );
      await expectLater(
        ops().saveSettings('r1', const RoomSettingsChange(readOnly: false)),
        throwsA(isA<RcForbiddenException>()),
      );
    });
  });

  group('członkowie i role', () {
    setUp(() {
      h.server
        ..users['u3'] = const UserRef(id: 'u3', username: 'carol')
        ..members['r1'] = {
          testMe.id: ['owner'],
          other.id: [],
        };
    });

    test('strona, filtr i typ pokoju z bazy', () async {
      final page = await ops().members('r1', filter: 'inn', count: 10);
      expect(page.total, 1);
      expect(page.members.single.user.username, 'inny');
      expect(h.server.calls.last, 'roomMembers r1 channel inn 0');
      final all = await ops().members('r1');
      expect(all.members.first.hasRole(RoomRole.owner), isTrue);
    });

    test('nadanie i zabranie roli; powtórka nie jest błędem', () async {
      await ops().setRole('r1', other.id, RoomRole.moderator, granted: true);
      await ops().setRole('r1', other.id, RoomRole.moderator, granted: true);
      expect(h.server.members['r1']![other.id], ['moderator']);
      await ops().setRole('r1', other.id, RoomRole.moderator, granted: false);
      await ops().setRole('r1', other.id, RoomRole.moderator, granted: false);
      expect(h.server.members['r1']![other.id], isEmpty);
      await expectLater(
        ops().setRole('r1', 'nikt', RoomRole.owner, granted: true),
        throwsA(isA<RcApiException>()),
      );
    });

    test('własna rola zmienia subskrypcję zdarzeniem', () async {
      await ops().setRole('r1', testMe.id, RoomRole.leader, granted: true);
      await h.idle();
      expect((await entry('r1'))!.subscription.roles, ['owner', 'leader']);
    });

    test('dodanie i usunięcie członka', () async {
      await ops().invite('r1', ['u3']);
      expect(h.server.members['r1']!.keys, contains('u3'));
      await ops().kick('r1', 'u3');
      expect(h.server.members['r1']!.keys, isNot(contains('u3')));
    });

    test('pokój spoza bazy: typ z serwera', () async {
      h.server
        ..roomStore['g'] = const Room(id: 'g', type: RoomType.privateGroup)
        ..members['g'] = {other.id: []};
      await ops().members('g');
      expect(h.server.calls.last, 'roomMembers g privateGroup  0');
    });
  });

  test('pliki pokoju stronami', () async {
    h.server.files['r1'] = [
      for (var i = 0; i < 3; i++)
        RoomFile(id: 'f$i', name: 'plik$i.png', type: 'image/png'),
      const RoomFile(id: 't', name: 'notatka.txt', type: 'text/plain'),
    ];
    final images = await ops().files('r1', type: RoomFileType.image, count: 2);
    expect(images.total, 3);
    expect(images.files.map((f) => f.id), ['f0', 'f1']);
    final rest = await ops().files(
      'r1',
      type: RoomFileType.image,
      offset: 2,
      count: 2,
    );
    expect(rest.files.map((f) => f.id), ['f2']);
  });

  group('powiadomienia pokoju', () {
    test('od razu w subskrypcji, potem w bazie', () async {
      expect(
        await ops().notificationSettings('r1'),
        const RoomNotificationSettings(),
      );
      final gate = Completer<void>();
      h.server.gates['saveRoomNotifications'] = gate.future;
      const muted = RoomNotificationSettings(
        disableNotifications: true,
        desktop: NotificationLevel.mentions,
      );
      final saving = ops().saveNotifications('r1', muted);
      await pumpEventQueue();
      expect(await ops().notificationSettings('r1'), muted);
      expect((await entry('r1'))!.subscription.disableNotifications, isTrue);
      gate.complete();
      await saving;
      await h.idle();
      expect(RoomNotificationSettings.of((await stored('r1'))!), muted);
    });

    test('błąd: wraca poprzednie', () async {
      h.server.fail('saveRoomNotifications', const RcNetworkException('x'));
      await expectLater(
        ops().saveNotifications(
          'r1',
          const RoomNotificationSettings(hideUnreadStatus: true),
        ),
        throwsA(isA<RcNetworkException>()),
      );
      expect(
        await ops().notificationSettings('r1'),
        const RoomNotificationSettings(),
      );
    });
  });

  test('wipe zapomina zmiany w toku', () async {
    final gate = Completer<void>();
    h.server.gates['setFavorite'] = gate.future;
    final pending = h.rooms.setFavorite('r1', favorite: true);
    await pumpEventQueue();
    await h.account.wipe();
    gate.complete();
    await pending;
    expect(await h.rooms.watchRoom('r1').first, isNull);
  });
}

Json _decode(String json) => jsonDecode(json) as Json;
