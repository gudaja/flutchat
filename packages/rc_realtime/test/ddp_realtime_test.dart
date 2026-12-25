import 'package:rc_core/rc_core.dart';
import 'package:rc_realtime/rc_realtime.dart';
import 'package:test/test.dart';

import 'support/fakes.dart';

const _rid = '6b2ae13bdc182f7c26175416';
const _uid = 'HTvrmpuR8zmExoXdm';

/// Bez limitu na handshake, żeby liczyć same opóźnienia ponowień.
const _patient = DdpConfig(handshakeTimeout: Duration(hours: 1));

/// Bez własnych pingów, żeby cisza atrapy serwera nie zrywała połączenia w trakcie testu.
const _noPings = DdpConfig(idleTimeout: Duration(hours: 1));

Frame _tooManyRequests(int ms) => {
  'isClientSafe': true,
  'errorType': 'Meteor.Error',
  'error': 'too-many-requests',
  'reason': 'Error, too many requests.',
  'details': {'timeToReset': ms},
};

const Frame _unauthorized = {
  'isClientSafe': true,
  'errorType': 'Meteor.Error',
  'error': 401,
  'reason': 'User not found',
  'message': 'User not found [401]',
};

Set<String> _subKeys(List<Frame> subs) => {
  for (final f in subs) '${f['name']}|${(f['params']! as List<Object?>).first}',
};

Frame _activity(String username, List<String> activities, [Frame? extras]) => {
  'msg': 'changed',
  'collection': 'stream-notify-room',
  'id': 'id',
  'fields': {
    'eventName': '$_rid/user-activity',
    'args': [username, activities, extras ?? <String, Object?>{}],
  },
};

void main() {
  group('adres', () {
    test('http daje ws, https daje wss, podkatalog i port zostają', () {
      expect(
        DdpRealtime.websocketUri(Uri.parse('http://127.0.0.1:3000')),
        Uri.parse('ws://127.0.0.1:3000/websocket'),
      );
      expect(
        DdpRealtime.websocketUri(Uri.parse('https://chat.example.com/rc/')),
        Uri.parse('wss://chat.example.com/rc/websocket'),
      );
    });
  });

  group('kolejność i stany', () {
    test('connect jest pierwszą ramką, dopiero po otwarciu gniazda', () async {
      final h = Harness()..realtime.start();
      await h.pump();
      expect(h.channel.uri, Uri.parse('ws://rc.example.test/websocket'));
      expect(h.channel.sentRaw, isEmpty);
      h.channel.open();
      await h.pump();
      expect(h.channel.sent, [
        {
          'msg': 'connect',
          'version': '1',
          'support': ['1', 'pre2', 'pre1'],
        },
      ]);
    });

    test(
      'ping przed connected zostaje bez odpowiedzi, po nim dostaje pong',
      () async {
        final h = Harness()..realtime.start();
        await h.pump();
        h.channel
          ..open()
          ..receive({'msg': 'server_id', 'server_id': '0'})
          ..receive({'msg': 'ping'});
        await h.pump();
        expect(h.channel.sent.map((f) => f['msg']), ['connect']);

        h.channel.receive({'msg': 'connected', 'session': 's'});
        await h.pump();
        h.channel
          ..receive({'msg': 'ping', 'id': 'abc'})
          ..receive({'msg': 'ping'});
        await h.pump();
        final pongs = h.channel.sent.where((f) => f['msg'] == 'pong').toList();
        expect(pongs, [
          {'msg': 'pong', 'id': 'abc'},
          {'msg': 'pong'},
        ]);
      },
    );

    test(
      'connect, login tokenem, subskrypcje; connected po ostatniej odpowiedzi',
      () async {
        final h = Harness()..realtime.start();
        await h.pump();
        await h.handshake();
        expect(h.realtime.status, RealtimeStatus.connecting);
        final afterConnect = h.channel.sent.skip(1).toList();
        expect(afterConnect, hasLength(1));
        expect(afterConnect.single['method'], 'login');
        expect(afterConnect.single['params'], [
          {'resume': 'token-123'},
        ]);
        expect(
          h.channel.subs(),
          isEmpty,
          reason: 'subskrypcje dopiero po login',
        );

        await h.answerLogin();
        final subs = h.channel.subs();
        expect(_subKeys(subs), {
          'stream-notify-user|$_uid/subscriptions-changed',
          'stream-notify-user|$_uid/rooms-changed',
          'stream-notify-user|$_uid/notification',
          'stream-notify-user|$_uid/userData',
          'stream-notify-user|$_uid/force_logout',
          'stream-notify-user|$_uid/message',
          'stream-notify-user|$_uid/uiInteraction',
          'stream-notify-user|$_uid/e2ekeyRequest',
          'stream-notify-user|$_uid/video-conference',
          'stream-notify-logged|updateAvatar',
          'stream-notify-logged|updateEmojiCustom',
          'stream-notify-logged|deleteEmojiCustom',
          'stream-notify-logged|permissions-changed',
          'stream-notify-logged|roles-change',
          'stream-notify-all|public-settings-changed',
          'stream-apps|apps',
        });
        expect(subs.first['params'], [
          '$_uid/subscriptions-changed',
          {'useCollection': false, 'args': <Object?>[]},
        ]);
        expect(h.realtime.status, RealtimeStatus.connecting);

        // Wszystkie poza jedną gotowe: nadal łączymy.
        h.push({
          'msg': 'ready',
          'subs': [for (final f in subs.skip(1)) f['id']],
        });
        await h.pump();
        expect(h.realtime.status, RealtimeStatus.connecting);

        // Odrzucenie też kończy oczekiwanie.
        h.push({
          'msg': 'nosub',
          'id': subs.first['id'],
          'error': {'error': 'not-allowed', 'message': '[not-allowed]'},
        });
        await h.pump();
        expect(h.realtime.status, RealtimeStatus.connected);
        expect(h.statuses, [
          RealtimeStatus.stopped,
          RealtimeStatus.connecting,
          RealtimeStatus.connected,
        ]);
      },
    );

    test('nowy słuchacz statusChanges dostaje najpierw stan bieżący', () async {
      final h = Harness();
      await h.connect();
      expect(await h.realtime.statusChanges.first, RealtimeStatus.connected);
    });

    test('stop zamyka gniazdo i daje stopped; start łączy od nowa', () async {
      final h = Harness();
      await h.connect();
      await h.realtime.stop();
      await h.pump();
      expect(h.realtime.status, RealtimeStatus.stopped);
      expect(h.channel.sinkClosed, isTrue);
      expect(h.channel.sinkCloseCode, 1000);
      h.realtime.start();
      await h.pump();
      expect(h.channels, hasLength(2));
      expect(h.realtime.status, RealtimeStatus.connecting);
    });
  });

  group('zerwanie i ponawianie', () {
    test('zamknięcie gniazda: waiting, po opóźnieniu nowe gniazdo i te same subskrypcje', () async {
      final h = Harness()..realtime.watchRoom(_rid);
      await h.connect();
      final first = h.channel;
      final firstSubs = _subKeys(first.subs());
      expect(firstSubs, contains('stream-room-messages|$_rid'));

      first.serverClose(4000);
      await h.pump();
      expect(h.realtime.status, RealtimeStatus.waiting);
      expect(h.channels, hasLength(1));

      await h.clock.elapse(const Duration(milliseconds: 999));
      expect(h.channels, hasLength(1), reason: 'pierwsze opóźnienie to 1 s');
      await h.clock.elapse(const Duration(milliseconds: 1));
      expect(h.channels, hasLength(2));
      expect(h.realtime.status, RealtimeStatus.connecting);

      await h.handshake();
      await h.answerLogin();
      expect(_subKeys(h.channel.subs()), firstSubs);
      await h.readyAll();
      expect(h.realtime.status, RealtimeStatus.connected);
      expect(h.statuses, [
        RealtimeStatus.stopped,
        RealtimeStatus.connecting,
        RealtimeStatus.connected,
        RealtimeStatus.waiting,
        RealtimeStatus.connecting,
        RealtimeStatus.connected,
      ]);
    });

    test('ramki i zamknięcie starego gniazda są ignorowane', () async {
      final h = Harness()..realtime.watchRoom(_rid);
      await h.connect();
      final old = h.channel;
      // Sprawdzenie pingiem bez odpowiedzi: nowe gniazdo od razu.
      h.realtime.reconnectNow();
      await h.clock.elapse(const Duration(seconds: 2));
      expect(h.channels, hasLength(2));
      await h.connect();

      old
        ..receive({
          'msg': 'changed',
          'collection': 'stream-notify-room',
          'id': 'id',
          'fields': {
            'eventName': '$_rid/deleteMessage',
            'args': [
              {'_id': 'stale'},
            ],
          },
        })
        ..receive({'msg': 'ping', 'id': 'old'})
        ..serverClose(1005);
      await h.pump();
      expect(h.events, isEmpty);
      expect(old.sent.where((f) => f['msg'] == 'pong'), isEmpty);
      expect(h.realtime.status, RealtimeStatus.connected);
    });

    test('opóźnienia rosną dwukrotnie do 30 s', () async {
      final h = Harness()..realtime.start();
      final delays = <int>[];
      for (var i = 0; i < 7; i++) {
        await h.pump();
        h.channel.serverClose(1006);
        await h.pump();
        expect(h.realtime.status, RealtimeStatus.waiting);
        final before = h.channels.length;
        var waited = 0;
        while (h.channels.length == before) {
          await h.clock.elapse(const Duration(milliseconds: 100));
          waited += 100;
        }
        delays.add(waited);
      }
      expect(delays, [1000, 2000, 4000, 8000, 16000, 30000, 30000]);
    });

    test('opóźnienie jest rozrzucone o ±20% i nie przekracza 30 s', () async {
      for (final (value, expected) in [(0.0, 800), (0.999, 1200)]) {
        final h = Harness(random: value)..realtime.start();
        await h.pump();
        h.channel.serverClose(1006);
        await h.pump();
        await h.clock.elapse(Duration(milliseconds: expected - 1));
        expect(h.channels, hasLength(1));
        await h.clock.elapse(const Duration(milliseconds: 1));
        expect(h.channels, hasLength(2));
      }
      final h = Harness(random: 0.999, config: _patient)..realtime.start();
      for (var i = 0; i < 8; i++) {
        await h.pump();
        h.channel.serverClose(1006);
        await h.clock.elapse(const Duration(seconds: 30));
      }
      expect(h.channels, hasLength(9), reason: 'nigdy dłużej niż 30 s');
    });

    test('po udanym połączeniu opóźnienie wraca do 1 s', () async {
      final h = Harness(config: _patient)..realtime.start();
      for (var i = 0; i < 3; i++) {
        await h.pump();
        h.channel.serverClose(1006);
        await h.clock.elapse(const Duration(seconds: 30));
      }
      await h.connect();
      h.channel.serverClose(1006);
      await h.clock.elapse(const Duration(seconds: 1));
      expect(h.realtime.status, RealtimeStatus.connecting);
    });

    test('gniazdo, które się nie otworzyło, to waiting', () async {
      final h = Harness()..realtime.start();
      await h.pump();
      h.channel.failOpen(Exception('connection refused'));
      await h.pump();
      expect(h.realtime.status, RealtimeStatus.waiting);
    });

    test('brak connected w 10 s, brak odpowiedzi na login w 15 s, na subskrypcje w 30 s', () async {
      final h = Harness(config: _noPings)..realtime.start();
      await h.pump();
      h.channel.open();
      await h.clock.elapse(const Duration(seconds: 10));
      expect(h.realtime.status, RealtimeStatus.waiting);

      await h.clock.elapse(const Duration(seconds: 1));
      await h.handshake();
      await h.clock.elapse(const Duration(seconds: 14));
      expect(h.realtime.status, RealtimeStatus.connecting);
      await h.clock.elapse(const Duration(seconds: 1));
      expect(h.realtime.status, RealtimeStatus.waiting);

      await h.clock.elapse(const Duration(seconds: 3));
      await h.handshake();
      await h.answerLogin();
      await h.clock.elapse(const Duration(seconds: 30));
      expect(h.realtime.status, RealtimeStatus.waiting);
    });

    test('gniazdo otwierane 25 s nie przerywa łączenia; nieotwarte w 30 s to waiting', () async {
      final h = Harness()..realtime.start();
      await h.pump();
      await h.clock.elapse(const Duration(seconds: 25));
      expect(h.realtime.status, RealtimeStatus.connecting);
      h.channel.open();
      await h.pump();
      expect(h.channel.sent.single['msg'], 'connect');

      h.channel.serverClose(1006);
      await h.clock.elapse(const Duration(seconds: 1));
      expect(h.channels, hasLength(2));
      await h.clock.elapse(const Duration(milliseconds: 29999));
      expect(h.realtime.status, RealtimeStatus.connecting);
      await h.clock.elapse(const Duration(milliseconds: 1));
      expect(h.realtime.status, RealtimeStatus.waiting);
      expect(h.logs.last, contains('nie otworzyło się'));
      expect(h.channels.last.sinkClosed, isTrue);
    });

    test('limit na connected liczony od wysłania connect, wydłużony o czas otwarcia', () async {
      final h = Harness()..realtime.start();
      await h.pump();
      await h.clock.elapse(const Duration(seconds: 6));
      h.channel.open();
      await h.pump();
      // 10 s + 6 s otwierania od wysłania connect.
      await h.clock.elapse(const Duration(milliseconds: 15999));
      expect(h.realtime.status, RealtimeStatus.connecting);
      await h.clock.elapse(const Duration(milliseconds: 1));
      expect(h.realtime.status, RealtimeStatus.waiting);
      expect(h.logs.last, contains('brak odpowiedzi na connect'));
    });

    test('odpowiedź na connect po 12 s przy otwarciu trwającym 6 s: połączenie zostaje', () async {
      final h = Harness()..realtime.start();
      await h.pump();
      await h.clock.elapse(const Duration(seconds: 6));
      h.channel.open();
      await h.clock.elapse(const Duration(seconds: 12));
      h.channel.receive({'msg': 'connected', 'session': 'sess'});
      await h.pump();
      await h.answerLogin();
      await h.readyAll();
      expect(h.realtime.status, RealtimeStatus.connected);
      expect(h.channels, hasLength(1));
    });

    test(
      'ping i sprawdzenie gniazda czekają co najmniej dwa zmierzone okrążenia',
      () async {
        final h = Harness()..realtime.start();
        await h.pump();
        h.channel.open();
        await h.clock.elapse(const Duration(seconds: 8));
        h.channel.receive({'msg': 'connected', 'session': 'sess'});
        await h.pump();
        await h.answerLogin();
        await h.readyAll();
        expect(h.realtime.status, RealtimeStatus.connected);

        h.realtime.reconnectNow();
        await h.clock.elapse(const Duration(milliseconds: 15999));
        expect(h.channels, hasLength(1));
        await h.clock.elapse(const Duration(milliseconds: 1));
        expect(h.channels, hasLength(2));

        await h.handshake();
        await h.answerLogin();
        await h.readyAll();
        // Szybkie okrążenie: znów zwykłe 2 s.
        h.realtime.reconnectNow();
        await h.clock.elapse(const Duration(seconds: 2));
        expect(h.channels, hasLength(3));
      },
    );

    test('cisza 12 s: ping z id; brak pong w 8 s zrywa połączenie', () async {
      final h = Harness();
      await h.connect();
      await h.clock.elapse(const Duration(seconds: 11));
      expect(h.channel.sent.where((f) => f['msg'] == 'ping'), isEmpty);
      await h.clock.elapse(const Duration(seconds: 1));
      final ping = h.channel.sent.lastWhere((f) => f['msg'] == 'ping');
      h.push({'msg': 'pong', 'id': ping['id']});
      await h.clock.elapse(const Duration(seconds: 12));
      expect(h.channel.sent.where((f) => f['msg'] == 'ping'), hasLength(2));
      await h.clock.elapse(const Duration(seconds: 7));
      expect(h.realtime.status, RealtimeStatus.connected);
      await h.clock.elapse(const Duration(seconds: 1));
      expect(h.realtime.status, RealtimeStatus.waiting);
    });

    test('po powrocie z tła znów krótka cisza', () async {
      var background = true;
      final h = Harness(inBackground: () => background);
      await h.connect();
      await h.clock.elapse(const Duration(seconds: 20));
      expect(h.channel.sent.where((f) => f['msg'] == 'ping'), isEmpty);
      background = false;
      h.realtime.reconnectNow();
      await h.pump();
      final ping = h.channel.sent.lastWhere((f) => f['msg'] == 'ping');
      h.push({'msg': 'pong', 'id': ping['id']});
      await h.clock.elapse(const Duration(seconds: 12));
      expect(h.channel.sent.where((f) => f['msg'] == 'ping'), hasLength(2));
    });

    test('w tle: cisza 35 s i 10 s na pong', () async {
      final h = Harness(inBackground: () => true);
      await h.connect();
      await h.clock.elapse(const Duration(seconds: 34));
      expect(h.channel.sent.where((f) => f['msg'] == 'ping'), isEmpty);
      await h.clock.elapse(const Duration(seconds: 1));
      final ping = h.channel.sent.lastWhere((f) => f['msg'] == 'ping');
      expect(ping['id'], isA<String>());

      h.push({'msg': 'pong', 'id': ping['id']});
      await h.clock.elapse(const Duration(seconds: 34));
      expect(h.channel.sent.where((f) => f['msg'] == 'ping'), hasLength(1));
      await h.clock.elapse(const Duration(seconds: 1));
      expect(h.channel.sent.where((f) => f['msg'] == 'ping'), hasLength(2));
      await h.clock.elapse(const Duration(seconds: 9));
      expect(h.realtime.status, RealtimeStatus.connected);
      await h.clock.elapse(const Duration(seconds: 1));
      expect(h.realtime.status, RealtimeStatus.waiting);
    });

    test('ruch od serwera odsuwa własny ping', () async {
      final h = Harness();
      await h.connect();
      for (var i = 0; i < 10; i++) {
        await h.clock.elapse(const Duration(seconds: 11));
        h.push({'msg': 'ping'});
      }
      await h.pump();
      expect(h.channel.sent.where((f) => f['msg'] == 'ping'), isEmpty);
      expect(h.realtime.status, RealtimeStatus.connected);
    });
  });

  group('reconnectNow', () {
    test('w czasie czekania łączy od razu', () async {
      final h = Harness();
      await h.connect();
      h.channel.serverClose(1006);
      await h.pump();
      expect(h.realtime.status, RealtimeStatus.waiting);
      h.realtime.reconnectNow();
      await h.pump();
      expect(h.channels, hasLength(2));
      expect(h.realtime.status, RealtimeStatus.connecting);
    });

    test(
      'przy żywym gnieździe najpierw ping; pong utrzymuje połączenie',
      () async {
        final h = Harness();
        await h.connect();
        h.realtime.reconnectNow();
        await h.pump();
        final ping = h.channel.sent.last;
        expect(ping['msg'], 'ping');
        h.push({'msg': 'pong', 'id': ping['id']});
        await h.clock.elapse(const Duration(seconds: 5));
        expect(h.channels, hasLength(1));
        expect(h.realtime.status, RealtimeStatus.connected);
      },
    );

    test('brak pong w 2 s: nowe gniazdo bez czekania', () async {
      final h = Harness();
      await h.connect();
      h.realtime.reconnectNow();
      await h.clock.elapse(const Duration(milliseconds: 1999));
      expect(h.channels, hasLength(1));
      await h.clock.elapse(const Duration(milliseconds: 1));
      expect(h.channels, hasLength(2));
      expect(h.channels.first.sinkClosed, isTrue);
      expect(h.realtime.status, RealtimeStatus.connecting);
      expect(h.statuses, isNot(contains(RealtimeStatus.waiting)));
    });

    test('NAP-40: częste wywołania nie zasypują serwera próbami', () async {
      final h = Harness();
      await h.connect();
      h.channel.serverClose(1006);
      await h.pump();
      h.realtime.reconnectNow();
      await h.pump();
      expect(h.channels, hasLength(2));
      // Druga próba od razu pada (sieć jeszcze nie wróciła).
      h.channel.serverClose(1006);
      await h.pump();
      for (var i = 0; i < 7; i++) {
        h.realtime.reconnectNow();
        await h.clock.elapse(const Duration(milliseconds: 250));
      }
      // Wywołania same nie zaczynają prób; kolejna przychodzi po zwykłym opóźnieniu (2 s).
      expect(h.channels, hasLength(2));
      await h.clock.elapse(const Duration(milliseconds: 250));
      expect(h.channels, hasLength(3));
      // Trzecia też pada: kolejne opóźnienie to 4 s, a wymuszona próba czeka tylko do
      // 3 s od początku poprzedniej.
      h.channel.serverClose(1006);
      await h.pump();
      h.realtime.reconnectNow();
      await h.clock.elapse(const Duration(milliseconds: 2999));
      expect(h.channels, hasLength(3));
      await h.clock.elapse(const Duration(milliseconds: 1));
      expect(h.channels, hasLength(4));
    });

    test(
      'NAP-40: limit logowań serwera obowiązuje także wymuszoną próbę',
      () async {
        final h = Harness()..realtime.start();
        await h.pump();
        await h.handshake();
        await h.answerLogin(error: _tooManyRequests(9887));
        h.realtime.reconnectNow();
        await h.clock.elapse(const Duration(seconds: 5));
        h.realtime.reconnectNow();
        await h.pump();
        expect(h.channels, hasLength(1));
        await h.clock.elapse(const Duration(milliseconds: 4887 + 250));
        expect(h.channels, hasLength(2));
      },
    );

    test(
      'NAP-40: otwieranie gniazda jeszcze bez sieci zaczyna się od nowa',
      () async {
        final h = Harness()..realtime.start();
        await h.pump();
        // Gniazdo się nie otwiera (pakiety giną); po 3 s można zacząć od nowa.
        await h.clock.elapse(const Duration(seconds: 1));
        h.realtime.reconnectNow();
        await h.pump();
        expect(h.channels, hasLength(1));
        await h.clock.elapse(const Duration(seconds: 2));
        h.realtime.reconnectNow();
        await h.pump();
        expect(h.channels, hasLength(2));
        expect(h.channels.first.sinkClosed, isTrue);
        await h.handshake();
        await h.answerLogin();
        await h.readyAll();
        expect(h.realtime.status, RealtimeStatus.connected);
      },
    );

    test('NAP-40: kolejne wywołania nie odsuwają końca sprawdzenia', () async {
      final h = Harness();
      await h.connect();
      h.realtime.reconnectNow();
      await h.clock.elapse(const Duration(milliseconds: 1500));
      h.realtime.reconnectNow();
      await h.clock.elapse(const Duration(milliseconds: 500));
      expect(h.channels, hasLength(2));
      expect(
        h.channels.first.sent.where((f) => f['msg'] == 'ping'),
        hasLength(1),
      );
    });

    test('po stop i przy złym tokenie nic nie robi', () async {
      final h = Harness()..realtime.reconnectNow();
      await h.pump();
      expect(h.channels, isEmpty);
      h.realtime.start();
      await h.pump();
      await h.handshake();
      await h.answerLogin(error: _unauthorized);
      h.realtime.reconnectNow();
      await h.clock.elapse(const Duration(minutes: 5));
      expect(h.channels, hasLength(1));
    });
  });

  group('logowanie', () {
    test(
      'odrzucony token: unauthorized, gniazdo zamknięte, bez dalszych prób',
      () async {
        final h = Harness()..realtime.start();
        await h.pump();
        await h.handshake();
        await h.answerLogin(error: _unauthorized);
        expect(h.realtime.status, RealtimeStatus.unauthorized);
        expect(h.channel.sinkClosed, isTrue);
        expect(h.channel.subs(), isEmpty);
        await h.clock.elapse(const Duration(minutes: 10));
        expect(h.channels, hasLength(1));
        expect(h.clock.activeTimers, isEmpty);
      },
    );

    test('403 (wygasła sesja) też jest unauthorized', () async {
      final h = Harness()..realtime.start();
      await h.pump();
      await h.handshake();
      await h.answerLogin(error: {'error': 403, 'reason': 'expired'});
      expect(h.realtime.status, RealtimeStatus.unauthorized);
    });

    test('chwilowy błąd logowania to waiting i kolejna próba', () async {
      final h = Harness()..realtime.start();
      await h.pump();
      await h.handshake();
      await h.answerLogin(error: {'error': 500, 'reason': 'Internal'});
      expect(h.realtime.status, RealtimeStatus.waiting);
      await h.clock.elapse(const Duration(seconds: 1));
      expect(h.channels, hasLength(2));
    });

    test('limit logowań: czekamy co najmniej timeToReset', () async {
      final h = Harness()..realtime.start();
      await h.pump();
      await h.handshake();
      await h.answerLogin(error: _tooManyRequests(9887));
      expect(h.realtime.status, RealtimeStatus.waiting);
      await h.clock.elapse(const Duration(milliseconds: 9887));
      expect(h.channels, hasLength(1));
      await h.clock.elapse(const Duration(milliseconds: 250));
      expect(h.channels, hasLength(2));
    });
  });

  group('subskrypcje', () {
    test(
      'too-many-requests: connected, ponowienie dopiero po timeToReset',
      () async {
        final h = Harness(config: _noPings)..realtime.watchRoom(_rid);
        h.realtime.start();
        await h.pump();
        await h.handshake();
        await h.answerLogin();
        final subs = h.channel.subs();
        final limited = subs.firstWhere(
          (f) => f['name'] == 'stream-notify-room',
        );
        h.push({
          'msg': 'nosub',
          'id': limited['id'],
          'error': _tooManyRequests(39827),
        });
        h.push({
          'msg': 'ready',
          'subs': [
            for (final f in subs)
              if (f != limited) f['id'],
          ],
        });
        await h.pump();
        expect(h.realtime.status, RealtimeStatus.connected);

        await h.clock.elapse(const Duration(milliseconds: 39827));
        expect(h.channel.subs(), hasLength(subs.length));
        await h.clock.elapse(const Duration(milliseconds: 250));
        final retried = h.channel.subs().last;
        expect(retried['params'], limited['params']);
        expect(retried['id'], isNot(limited['id']));
      },
    );

    test(
      'watchRoom liczy wywołania; unsub dopiero po ostatnim unwatchRoom',
      () async {
        final h = Harness();
        await h.connect();
        final base = h.channel.subs().length;
        h.realtime
          ..watchRoom(_rid)
          ..watchRoom(_rid);
        await h.pump();
        final roomSubs = h.channel.subs().skip(base).toList();
        expect(_subKeys(roomSubs), {
          'stream-room-messages|$_rid',
          'stream-notify-room|$_rid/user-activity',
          'stream-notify-room|$_rid/deleteMessage',
          'stream-notify-room|$_rid/deleteMessageBulk',
          'stream-notify-room|$_rid/videoconf',
        });
        expect(h.realtime.status, RealtimeStatus.connected);
        await h.readyAll();

        h.realtime.unwatchRoom(_rid);
        await h.pump();
        expect(h.channel.sent.where((f) => f['msg'] == 'unsub'), isEmpty);

        h.realtime.unwatchRoom(_rid);
        await h.pump();
        expect(
          {
            for (final f in h.channel.sent.where((f) => f['msg'] == 'unsub'))
              f['id'],
          },
          {for (final f in roomSubs) f['id']},
        );

        // Po zerwaniu pokój nie wraca.
        h.channel.serverClose(1006);
        await h.clock.elapse(const Duration(seconds: 1));
        await h.handshake();
        await h.answerLogin();
        expect(h.channel.subs(), hasLength(base));
      },
    );

    group('RoomWatchStarted', () {
      List<RoomWatchStarted> started(Harness h) =>
          h.events.whereType<RoomWatchStarted>().toList();

      List<Frame> roomSubs(Harness h, String rid) => [
        for (final f in h.channel.subs())
          if ((f['params']! as List<Object?>).first.toString().startsWith(rid))
            f,
      ];

      test('watchRoom w connected: po ostatnim ready, raz', () async {
        final h = Harness();
        await h.connect();
        h.realtime.watchRoom(_rid);
        await h.pump();
        final subs = roomSubs(h, _rid);
        expect(subs, hasLength(5));
        h.push({
          'msg': 'ready',
          'subs': [for (final f in subs.skip(1)) f['id']],
        });
        await h.pump();
        expect(started(h), isEmpty);
        h.push({
          'msg': 'ready',
          'subs': [subs.first['id']],
        });
        await h.pump();
        expect(started(h).map((e) => e.rid), [_rid]);

        // Kolejne watchRoom tego samego pokoju niczego nie zakłada ani nie ogłasza.
        h.realtime.watchRoom(_rid);
        await h.readyAll();
        expect(started(h), hasLength(1));
        expect(h.statuses.last, RealtimeStatus.connected);
      });

      test('subskrypcje założone przed connected i po ponownym połączeniu: bez zdarzenia', () async {
        final h = Harness()..realtime.watchRoom(_rid);
        await h.connect();
        h.channel.serverClose(1006);
        await h.clock.elapse(const Duration(seconds: 1));
        await h.connect();
        // watchRoom w trakcie zakładania subskrypcji (przed connected).
        h.channel.serverClose(1006);
        await h.clock.elapse(const Duration(seconds: 2));
        await h.handshake();
        await h.answerLogin();
        h.realtime.watchRoom('inny');
        await h.readyAll();
        expect(h.realtime.status, RealtimeStatus.connected);
        expect(started(h), isEmpty);
      });

      test(
        'limit przy zakładaniu: zdarzenie dopiero po udanym ponowieniu',
        () async {
          final h = Harness()..realtime.watchRoom(_rid);
          h.realtime.start();
          await h.pump();
          await h.handshake();
          await h.answerLogin();
          final subs = h.channel.subs();
          final limited = roomSubs(h, _rid).last;
          h.push({
            'msg': 'nosub',
            'id': limited['id'],
            'error': _tooManyRequests(1000),
          });
          h.push({
            'msg': 'ready',
            'subs': [
              for (final f in subs)
                if (f != limited) f['id'],
            ],
          });
          await h.pump();
          expect(h.realtime.status, RealtimeStatus.connected);
          expect(started(h), isEmpty);

          await h.clock.elapse(const Duration(milliseconds: 1250));
          final retried = h.channel.subs().last;
          expect(retried['params'], limited['params']);
          expect(started(h), isEmpty);
          // Ponowienie znów trafia na limit: dalej bez zdarzenia.
          h.push({
            'msg': 'nosub',
            'id': retried['id'],
            'error': _tooManyRequests(1000),
          });
          await h.clock.elapse(const Duration(milliseconds: 1250));
          expect(started(h), isEmpty);
          h.push({
            'msg': 'ready',
            'subs': [h.channel.subs().last['id']],
          });
          await h.pump();
          expect(started(h).map((e) => e.rid), [_rid]);
          // Subskrypcja pokoju nie zmienia stanu połączenia.
          expect(h.statuses.last, RealtimeStatus.connected);
          expect(
            h.statuses.where((s) => s == RealtimeStatus.connected),
            hasLength(1),
          );
        },
      );

      test('limit po watchRoom w connected: zdarzenie po ponowieniu', () async {
        final h = Harness();
        await h.connect();
        h.realtime.watchRoom(_rid);
        await h.pump();
        final subs = roomSubs(h, _rid);
        h.push({
          'msg': 'nosub',
          'id': subs[1]['id'],
          'error': _tooManyRequests(5000),
        });
        h.push({
          'msg': 'ready',
          'subs': [
            for (final f in subs)
              if (f != subs[1]) f['id'],
          ],
        });
        await h.pump();
        expect(started(h), isEmpty);
        await h.clock.elapse(const Duration(milliseconds: 5250));
        await h.readyAll();
        expect(started(h).map((e) => e.rid), [_rid]);
      });

      test('porzucony pokój i stare gniazdo: bez zdarzenia', () async {
        final h = Harness();
        await h.connect();
        // Porzucony przed odpowiedzią serwera.
        h.realtime.watchRoom(_rid);
        await h.pump();
        final abandoned = roomSubs(h, _rid);
        h.realtime.unwatchRoom(_rid);
        h.push({
          'msg': 'ready',
          'subs': [for (final f in abandoned) f['id']],
        });
        await h.pump();
        expect(started(h), isEmpty);

        // Porzucony w trakcie czekania na ponowienie po limicie.
        h.realtime.watchRoom(_rid);
        await h.pump();
        final limited = roomSubs(h, _rid).skip(5).toList();
        expect(limited, hasLength(5));
        for (final f in limited) {
          h.push({
            'msg': 'nosub',
            'id': f['id'],
            'error': _tooManyRequests(1000),
          });
        }
        await h.pump();
        h.realtime.unwatchRoom(_rid);
        await h.clock.elapse(const Duration(seconds: 2));
        await h.readyAll();
        expect(started(h), isEmpty);

        // Gniazdo zerwane przed odpowiedzią: nowe zakłada pokój przed connected.
        h.realtime.watchRoom(_rid);
        await h.pump();
        h.channel.serverClose(1006);
        await h.clock.elapse(const Duration(seconds: 1));
        await h.connect();
        expect(roomSubs(h, _rid), hasLength(5));
        expect(started(h), isEmpty);
      });
    });

    test(
      'subskrypcje użytkownika ponowione po limicie: jedno ponowne connected',
      () async {
        final h = Harness();
        h.realtime.start();
        await h.pump();
        await h.handshake();
        await h.answerLogin();
        final subs = h.channel.subs();
        final limited = [
          for (final f in subs)
            if ('${(f['params']! as List<Object?>).first}'.startsWith('$_uid/'))
              f,
        ].take(3).toList();
        expect(limited, hasLength(3));
        // Serwer podaje coraz krótszy czas, więc ponowienia rozjeżdżają się o kilka ms.
        for (final (i, f) in limited.indexed) {
          h.push({
            'msg': 'nosub',
            'id': f['id'],
            'error': _tooManyRequests(3000 + 100 * i),
          });
        }
        h.push({
          'msg': 'ready',
          'subs': [
            for (final f in subs)
              if (!limited.contains(f)) f['id'],
          ],
        });
        await h.pump();
        const connected = [
          RealtimeStatus.stopped,
          RealtimeStatus.connecting,
          RealtimeStatus.connected,
        ];
        expect(h.statuses, connected);
        await h.clock.elapse(const Duration(milliseconds: 3250));
        for (final f in limited) {
          final retried = h.channel.subs().last;
          expect(retried['params'], f['params']);
          h.push({
            'msg': 'ready',
            'subs': [retried['id']],
          });
          await h.pump();
          await h.clock.elapse(const Duration(milliseconds: 100));
        }
        expect(h.statuses, connected);
        await h.clock.elapse(const Duration(milliseconds: 500));
        expect(h.statuses, [
          ...connected,
          RealtimeStatus.connecting,
          RealtimeStatus.connected,
        ]);
        expect(h.events.whereType<RoomWatchStarted>(), isEmpty);
      },
    );

    test(
      'unwatchRoom w trakcie zakładania nie blokuje stanu connected',
      () async {
        final h = Harness()..realtime.watchRoom(_rid);
        h.realtime.start();
        await h.pump();
        await h.handshake();
        await h.answerLogin();
        h.push({
          'msg': 'ready',
          'subs': [
            for (final f in h.channel.subs())
              if (!(f['params']! as List<Object?>).first.toString().startsWith(
                _rid,
              ))
                f['id'],
          ],
        });
        await h.pump();
        expect(h.realtime.status, RealtimeStatus.connecting);
        h.realtime.unwatchRoom(_rid);
        await h.pump();
        expect(h.realtime.status, RealtimeStatus.connected);
      },
    );
  });

  group('zdarzenia', () {
    test('niezrozumiała ramka nie przerywa strumienia', () async {
      final h = Harness()..realtime.watchRoom(_rid);
      await h.connect();
      h.channel
        ..receiveRaw('to nie jest json')
        ..receiveRaw([1, 2, 3])
        ..receiveRaw('[1,2]')
        ..receive({
          'msg': 'changed',
          'collection': 'stream-room-messages',
          'id': 'id',
          'fields': {
            'eventName': _rid,
            'args': [
              {'_id': 'bez-pol'},
            ],
          },
        })
        ..receive({
          'msg': 'changed',
          'collection': 'stream-notify-room',
          'id': 'id',
          'fields': {'eventName': '$_rid/deleteMessage', 'args': 'zly'},
        })
        ..receive({'msg': 'nieznana'})
        ..receive({
          'msg': 'changed',
          'collection': 'stream-notify-room',
          'id': 'id',
          'fields': {
            'eventName': '$_rid/deleteMessage',
            'args': [
              {'_id': 'ok'},
            ],
          },
        });
      await h.pump();
      expect(h.events, hasLength(1));
      final event = h.events.single as MessageDeleted;
      expect((event.rid, event.id), (_rid, 'ok'));
      expect(h.realtime.status, RealtimeStatus.connected);
    });

    test('force_logout sprawdza token nowym połączeniem', () async {
      final h = Harness();
      await h.connect();
      h.push({
        'msg': 'changed',
        'collection': 'stream-notify-user',
        'id': 'id',
        'fields': {'eventName': '$_uid/force_logout', 'args': <Object?>[]},
      });
      await h.clock.elapse(const Duration(seconds: 1));
      await h.handshake();
      await h.answerLogin(error: _unauthorized);
      expect(h.realtime.status, RealtimeStatus.unauthorized);
    });
  });

  group('pisze…: odbiór', () {
    test('start, odświeżenie bez powtórki, wygaszenie po 15 s', () async {
      final h = Harness()..realtime.watchRoom(_rid);
      await h.connect();
      h.push(_activity('r-ddp-u2', ['user-typing']));
      await h.pump();
      expect(h.events, hasLength(1));
      final start = h.events.single as TypingChanged;
      expect(
        (start.rid, start.username, start.typing, start.threadId),
        (_rid, 'r-ddp-u2', true, null),
      );

      await h.clock.elapse(const Duration(seconds: 10));
      h.push(_activity('r-ddp-u2', ['user-typing']));
      await h.clock.elapse(const Duration(seconds: 14));
      expect(
        h.events,
        hasLength(1),
        reason: 'odświeżenie przedłuża, nie powtarza',
      );
      await h.clock.elapse(const Duration(seconds: 1));
      expect(h.events, hasLength(2));
      expect((h.events.last as TypingChanged).typing, isFalse);
    });

    test('pusta lista kończy pisanie; inna aktywność to nie pisanie', () async {
      final h = Harness()..realtime.watchRoom(_rid);
      await h.connect();
      h
        ..push(_activity('r-ddp-u2', ['user-typing']))
        ..push(_activity('r-ddp-u2', []))
        ..push(_activity('r-ddp-u2', []))
        ..push(_activity('r-ddp-u3', ['user-recording']));
      await h.pump();
      expect(h.events.cast<TypingChanged>().map((e) => e.typing), [
        true,
        false,
      ]);
    });

    test('własny użytkownik jest pomijany, wątek ma threadId', () async {
      final h = Harness(useRealName: true)..realtime.watchRoom(_rid);
      await h.connect();
      h
        ..push(_activity('r-ddp-u1', ['user-typing']))
        ..push(_activity('DDP u1', ['user-typing']))
        ..push(_activity('r-ddp-u2', ['user-typing'], {'tmid': 'thread1'}));
      await h.pump();
      final event = h.events.single as TypingChanged;
      expect((event.username, event.threadId), ('r-ddp-u2', 'thread1'));
    });

    test('zerwanie połączenia i unwatchRoom gaszą wskaźniki', () async {
      final h = Harness()..realtime.watchRoom(_rid);
      await h.connect();
      h.push(_activity('r-ddp-u2', ['user-typing']));
      await h.pump();
      h.channel.serverClose(1006);
      await h.pump();
      expect(h.events.cast<TypingChanged>().map((e) => e.typing), [
        true,
        false,
      ]);

      await h.clock.elapse(const Duration(seconds: 1));
      await h.connect();
      h.push(_activity('r-ddp-u2', ['user-typing']));
      await h.pump();
      h.realtime.unwatchRoom(_rid);
      await h.pump();
      expect(h.events.cast<TypingChanged>().map((e) => e.typing), [
        true,
        false,
        true,
        false,
      ]);
    });
  });

  group('pisze…: wysyłanie', () {
    List<Frame> typingWrites(Harness h) => [
      for (final f in h.channel.sent)
        if (f['method'] == 'stream-notify-room') f,
    ];

    test(
      'start po 500 ms, odświeżenie co 5 s, stop po setTyping(false)',
      () async {
        final h = Harness(config: _noPings);
        await h.connect();
        h.realtime.setTyping(_rid, typing: true);
        await h.clock.elapse(const Duration(milliseconds: 499));
        expect(typingWrites(h), isEmpty);
        await h.clock.elapse(const Duration(milliseconds: 1));
        expect(typingWrites(h).single['params'], [
          '$_rid/user-activity',
          'r-ddp-u1',
          ['user-typing'],
          <String, Object?>{},
        ]);

        for (var i = 0; i < 4; i++) {
          h.realtime.setTyping(_rid, typing: true);
          await h.clock.elapse(const Duration(seconds: 1));
        }
        // Start poszedł po 0,5 s, więc odświeżenie po 5,5 s.
        await h.clock.elapse(const Duration(milliseconds: 999));
        expect(typingWrites(h), hasLength(1));
        await h.clock.elapse(const Duration(milliseconds: 1));
        expect(typingWrites(h), hasLength(2), reason: 'odświeżenie po 5 s');

        h.realtime.setTyping(_rid, typing: false);
        await h.pump();
        expect(typingWrites(h).last['params'], [
          '$_rid/user-activity',
          'r-ddp-u1',
          <Object?>[],
          <String, Object?>{},
        ]);
        // Po stopie nic już nie idzie.
        await h.clock.elapse(const Duration(seconds: 20));
        expect(typingWrites(h), hasLength(3));
      },
    );

    test('krótki wpis nic nie wysyła; 15 s bez pisania wysyła stop', () async {
      final h = Harness();
      await h.connect();
      h.realtime
        ..setTyping(_rid, typing: true)
        ..setTyping(_rid, typing: false);
      await h.clock.elapse(const Duration(seconds: 1));
      expect(typingWrites(h), isEmpty);

      h.realtime.setTyping(_rid, typing: true, threadId: 'thread1');
      await h.clock.elapse(const Duration(seconds: 15));
      final writes = typingWrites(h);
      expect(writes.first['params'], [
        '$_rid/user-activity',
        'r-ddp-u1',
        ['user-typing'],
        {'tmid': 'thread1'},
      ]);
      expect((writes.last['params']! as List<Object?>)[2], isEmpty);
      expect(writes, hasLength(4), reason: 'start, 2 odświeżenia, stop');
    });

    test('przy UI_Use_Real_Name podpisuje się nazwiskiem', () async {
      final h = Harness(useRealName: true);
      await h.connect();
      h.realtime.setTyping(_rid, typing: true);
      await h.clock.elapse(const Duration(milliseconds: 500));
      expect((typingWrites(h).single['params']! as List<Object?>)[1], 'DDP u1');
    });
  });

  group('obecność', () {
    List<Frame> presenceSubs(Harness h) => [
      for (final f in h.channel.subs())
        if (f['name'] == 'stream-user-presence') f,
    ];

    test('zmiany listy zbierane przez 2 s w jedną subskrypcję', () async {
      final h = Harness();
      await h.connect();
      h.realtime.watchPresence({'a', 'b'});
      await h.clock.elapse(const Duration(seconds: 1));
      h.realtime.watchPresence({'b', 'c'});
      await h.clock.elapse(const Duration(seconds: 1));
      expect(presenceSubs(h).single['params'], [
        '',
        {
          'added': ['b', 'c'],
          'removed': <Object?>[],
        },
      ]);
      await h.readyAll();
      h.realtime.watchPresence({'c', 'd'});
      await h.clock.elapse(const Duration(seconds: 2));
      expect(presenceSubs(h).last['params'], [
        '',
        {
          'added': ['d'],
          'removed': ['b'],
        },
      ]);
      // Kolejne suby serwer od razu kończy nosub bez błędu.
      h.push({'msg': 'nosub', 'id': presenceSubs(h).last['id']});
      await h.clock.elapse(const Duration(seconds: 5));
      expect(presenceSubs(h), hasLength(2));
    });

    test('po zerwaniu cała lista od nowa, przed stanem connected', () async {
      final h = Harness()..realtime.watchPresence({'a', 'b'});
      await h.connect();
      expect(presenceSubs(h), hasLength(1));
      h.channel.serverClose(1006);
      await h.clock.elapse(const Duration(seconds: 1));
      await h.handshake();
      await h.answerLogin();
      expect(
        ((presenceSubs(h).single['params']! as List<Object?>)[1]!
            as Frame)['added'],
        unorderedEquals(['a', 'b']),
      );
      expect(h.realtime.status, RealtimeStatus.connecting);
      await h.readyAll();
      expect(h.realtime.status, RealtimeStatus.connected);
    });

    test('limit przy zmianie listy: ponowienie po timeToReset', () async {
      final h = Harness();
      await h.connect();
      h.realtime.watchPresence({'a'});
      await h.clock.elapse(const Duration(seconds: 2));
      h.push({
        'msg': 'nosub',
        'id': presenceSubs(h).single['id'],
        'error': _tooManyRequests(5000),
      });
      await h.clock.elapse(const Duration(milliseconds: 5249));
      expect(presenceSubs(h), hasLength(1));
      await h.clock.elapse(const Duration(milliseconds: 1));
      expect(presenceSubs(h), hasLength(2));
    });

    test('zdarzenie obecności', () async {
      final h = Harness()..realtime.watchPresence({'Rvpd7myyTobRNp26D'});
      await h.connect();
      h.push({
        'msg': 'changed',
        'collection': 'stream-user-presence',
        'id': 'Rvpd7myyTobRNp26D',
        'fields': {
          'uid': 'Rvpd7myyTobRNp26D',
          'args': [
            ['r-ddp-u2', 3, 'focus', 'manual', null],
          ],
          'eventName': 'Rvpd7myyTobRNp26D',
        },
      });
      await h.pump();
      final event = h.events.single as PresenceChanged;
      expect(
        (event.userId, event.presence, event.statusText),
        ('Rvpd7myyTobRNp26D', UserPresence.busy, 'focus'),
      );
    });

    test(
      'setActive: away/online po 1 s; po powrocie połączenia away od razu',
      () async {
        final h = Harness();
        await h.connect();
        List<Object?> calls() => [
          for (final f in h.channel.sent)
            if ('${f['method']}'.startsWith('UserPresence:')) f['method'],
        ];
        h.realtime.setActive(active: false);
        await h.clock.elapse(const Duration(milliseconds: 999));
        expect(calls(), isEmpty);
        await h.clock.elapse(const Duration(milliseconds: 1));
        expect(calls(), ['UserPresence:away']);

        h.realtime
          ..setActive(active: true)
          ..setActive(active: false);
        await h.clock.elapse(const Duration(seconds: 2));
        expect(calls(), ['UserPresence:away'], reason: 'bez zmiany netto');

        h.channel.serverClose(1006);
        await h.clock.elapse(const Duration(seconds: 1));
        await h.handshake();
        await h.answerLogin();
        expect(calls(), ['UserPresence:away']);
        h.realtime.setActive(active: true);
        await h.clock.elapse(const Duration(seconds: 1));
        expect(calls(), ['UserPresence:away', 'UserPresence:online']);
      },
    );
  });

  group('stop', () {
    test('nie zostawia timerów w żadnym stanie', () async {
      // Połączony, z pisaniem, obecnością w kolejce, ponowieniem suba i cudzym wskaźnikiem.
      final h = Harness()..realtime.watchRoom(_rid);
      h.realtime.start();
      await h.pump();
      await h.handshake();
      await h.answerLogin();
      final subs = h.channel.subs();
      h.push({
        'msg': 'nosub',
        'id': subs.last['id'],
        'error': _tooManyRequests(40000),
      });
      await h.readyAll();
      h
        ..push(_activity('r-ddp-u2', ['user-typing']))
        ..realtime.setTyping(_rid, typing: true)
        ..realtime.watchPresence({'x'})
        ..realtime.setActive(active: false);
      await h.clock.elapse(const Duration(seconds: 1));
      expect(h.clock.activeTimers, isNotEmpty);
      await h.realtime.stop();
      expect(h.clock.activeTimers, isEmpty);
      // Stop wysyła koniec pisania przed zamknięciem.
      expect(
        h.channel.sent
            .where((f) => f['method'] == 'stream-notify-room')
            .last['params'],
        ['$_rid/user-activity', 'r-ddp-u1', <Object?>[], <String, Object?>{}],
      );

      // W czasie czekania na ponowienie.
      final waiting = Harness()..realtime.start();
      await waiting.pump();
      waiting.channel.serverClose(1006);
      await waiting.pump();
      expect(waiting.realtime.status, RealtimeStatus.waiting);
      await waiting.realtime.stop();
      expect(waiting.clock.activeTimers, isEmpty);
      await waiting.clock.elapse(const Duration(minutes: 1));
      expect(waiting.channels, hasLength(1));

      // W trakcie łączenia.
      final connecting = Harness()..realtime.start();
      await connecting.pump();
      connecting.channel.open();
      await connecting.realtime.stop();
      expect(connecting.clock.activeTimers, isEmpty);
      expect(connecting.realtime.status, RealtimeStatus.stopped);
    });
  });
}
