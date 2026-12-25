/// Test na żywym serwerze: `RC_URL=http://127.0.0.1:3000 RC_TEST_PASSWORD=… dart test -t live`.
///
/// Dwie sesje (alice i bob z danych seed) w nowym, własnym kanale: wiadomość, edycja,
/// usunięcie, „pisze…”, obecność, zerwanie połączenia i powrót. Kanał i tokeny są
/// usuwane na końcu. Bez zmiennych środowiskowych test jest pomijany.
@Tags(['live'])
@Timeout(Duration(minutes: 3))
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:rc_core/rc_core.dart';
import 'package:rc_realtime/rc_realtime.dart';
import 'package:test/test.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'support/slow_proxy.dart';

final _url = Platform.environment['RC_URL'];
final _password = Platform.environment['RC_TEST_PASSWORD'];
const _wait = Duration(seconds: 20);

/// Minimalny klient REST tylko do przygotowania testu.
class _Rest {
  _Rest(this.base);

  final Uri base;
  final _http = HttpClient();
  String? userId;
  String? token;

  Future<Map<String, Object?>> call(
    String method,
    String path, [
    Map<String, Object?>? body,
  ]) async {
    final request = await _http.openUrl(method, base.resolve('api/v1/$path'));
    request.headers.contentType = ContentType.json;
    if (token != null) {
      request.headers
        ..set('X-Auth-Token', token!)
        ..set('X-User-Id', userId!);
    }
    if (body != null) request.write(jsonEncode(body));
    final response = await request.close();
    final text = await response.transform(utf8.decoder).join();
    final json = jsonDecode(text) as Map<String, Object?>;
    if (response.statusCode >= 300) {
      // Bez treści żądania: mogłaby zawierać hasło.
      throw StateError(
        '$method $path: ${response.statusCode} ${json['error']}',
      );
    }
    return json;
  }

  Future<Session> login(String user, String password) async {
    final json = await call('POST', 'login', {
      'user': user,
      'password': password,
    });
    final data = json['data']! as Map<String, Object?>;
    userId = data['userId']! as String;
    token = data['authToken']! as String;
    return Session(
      baseUrl: base,
      userId: userId!,
      authToken: token!,
      me: Me.fromJson(data['me']! as Map<String, Object?>),
    );
  }

  Future<void> close() async {
    if (token != null) {
      try {
        await call('POST', 'logout');
      } on Object catch (_) {
        // Sprzątanie najlepszym wysiłkiem.
      }
    }
    _http.close(force: true);
  }
}

/// Klient z zapisem zdarzeń i dostępem do bieżącego kanału.
class _Client {
  _Client(Session session) {
    realtime = DdpRealtime(
      session,
      channelFactory: (uri) {
        final channel = WebSocketChannel.connect(uri);
        channels.add(channel);
        return channel;
      },
      log: (message) => logs.add('${DateTime.now()} $message'),
    );
    realtime.events.listen(events.add);
    realtime.statusChanges.listen(statuses.add);
  }

  late final DdpRealtime realtime;
  final channels = <WebSocketChannel>[];
  final events = <RealtimeEvent>[];
  final statuses = <RealtimeStatus>[];
  final logs = <String>[];

  /// Pierwsze pasujące zdarzenie od pozycji [from] (domyślnie od początku).
  Future<T> next<T extends RealtimeEvent>(
    bool Function(T event) test, {
    int from = 0,
  }) {
    final already = events.skip(from).whereType<T>().where(test);
    if (already.isNotEmpty) return Future.value(already.first);
    return realtime.events
        .where((e) => e is T && test(e))
        .cast<T>()
        .first
        .timeout(_wait, onTimeout: () => fail('Brak zdarzenia $T. Log: $logs'));
  }

  /// Czeka na strumień powiadomień. Po serii testów na tym samym koncie serwer ogranicza
  /// subskrypcje i strumień rusza dopiero po ponowieniu; wcześniejsze zdarzenia przepadają.
  Future<void> notificationsReady() async {
    bool has(String text) => logs.any((l) => l.contains(text));
    final limit = DateTime.now().add(_wait);
    while (has('limit subskrypcji stream-notify-user') &&
        !has('/notification działa po ponowieniu')) {
      if (DateTime.now().isAfter(limit)) {
        fail('Strumień powiadomień nie ruszył. Log: $logs');
      }
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
  }

  Future<void> status(RealtimeStatus wanted) => realtime.statusChanges
      .firstWhere((s) => s == wanted)
      .timeout(_wait, onTimeout: () => fail('Brak stanu $wanted. Log: $logs'));
}

void main() {
  final skip = _url == null || _password == null
      ? 'Brak RC_URL lub RC_TEST_PASSWORD'
      : null;

  test(
    'dwie sesje: wiadomości, pisanie, obecność, zerwanie i powrót',
    () async {
      final base = Uri.parse(_url!.endsWith('/') ? _url! : '$_url/');
      final aliceRest = _Rest(base);
      final bobRest = _Rest(base);
      addTearDown(aliceRest.close);
      addTearDown(bobRest.close);
      final aliceSession = await aliceRest.login('alice', _password!);
      final bobSession = await bobRest.login('bob', _password!);

      final stamp = DateTime.now().millisecondsSinceEpoch;
      final created = await aliceRest.call('POST', 'channels.create', {
        'name': 'f1rt-live-$stamp',
        'members': ['bob'],
      });
      final rid =
          (created['channel']! as Map<String, Object?>)['_id']! as String;
      addTearDown(
        () => aliceRest.call('POST', 'channels.delete', {'roomId': rid}),
      );

      final alice = _Client(aliceSession);
      final bob = _Client(bobSession);
      addTearDown(alice.realtime.stop);
      addTearDown(bob.realtime.stop);
      alice.realtime
        ..watchRoom(rid)
        ..start();
      bob.realtime
        ..watchRoom(rid)
        ..watchPresence({aliceSession.userId})
        ..start();
      await Future.wait([
        alice.status(RealtimeStatus.connected),
        bob.status(RealtimeStatus.connected),
      ]);

      // Wiadomość.
      final sent = await aliceRest.call('POST', 'chat.sendMessage', {
        'message': {'rid': rid, 'msg': 'live $stamp'},
      });
      final messageId =
          (sent['message']! as Map<String, Object?>)['_id']! as String;
      final received = await bob.next<MessageChanged>(
        (e) => e.message.id == messageId,
      );
      expect(received.message.text, 'live $stamp');
      expect(received.message.author.username, 'alice');

      // Edycja.
      await aliceRest.call('POST', 'chat.update', {
        'roomId': rid,
        'msgId': messageId,
        'text': 'edited $stamp',
      });
      final edited = await bob.next<MessageChanged>(
        (e) => e.message.id == messageId && e.message.isEdited,
      );
      expect(edited.message.text, 'edited $stamp');

      // Usunięcie.
      await aliceRest.call('POST', 'chat.delete', {
        'roomId': rid,
        'msgId': messageId,
      });
      final deleted = await bob.next<MessageDeleted>((e) => e.id == messageId);
      expect(deleted.rid, rid);

      // „Pisze…”: bob widzi alice, alice nie widzi samej siebie.
      alice.realtime.setTyping(rid, typing: true);
      await bob.next<TypingChanged>(
        (e) => e.rid == rid && e.username == 'alice' && e.typing,
      );
      alice.realtime.setTyping(rid, typing: false);
      await bob.next<TypingChanged>(
        (e) => e.rid == rid && e.username == 'alice' && !e.typing,
      );
      expect(
        alice.events.whereType<TypingChanged>().where(
          (e) => e.username == 'alice',
        ),
        isEmpty,
      );

      // Obecność: status ręczny alice widzi bob. Status przywracamy na końcu.
      addTearDown(
        () => aliceRest.call('POST', 'users.setStatus', {
          'status': 'online',
          'message': '',
        }),
      );
      var mark = bob.events.length;
      await aliceRest.call('POST', 'users.setStatus', {
        'status': 'busy',
        'message': 'f1rt $stamp',
      });
      final busy = await bob.next<PresenceChanged>(
        (e) =>
            e.userId == aliceSession.userId && e.presence == UserPresence.busy,
        from: mark,
      );
      expect(busy.statusText, 'f1rt $stamp');
      mark = bob.events.length;
      await aliceRest.call('POST', 'users.setStatus', {
        'status': 'online',
        'message': '',
      });
      await bob.next<PresenceChanged>(
        (e) =>
            e.userId == aliceSession.userId &&
            e.presence == UserPresence.online,
        from: mark,
      );

      // Zerwanie połączenia boba i powrót z odtworzonymi subskrypcjami.
      final before = bob.statuses.length;
      final waiting = bob.status(RealtimeStatus.waiting);
      await bob.channels.last.sink.close();
      await waiting;
      await bob.status(RealtimeStatus.connected);
      expect(bob.channels, hasLength(2));
      expect(bob.statuses.skip(before), [
        RealtimeStatus.waiting,
        RealtimeStatus.connecting,
        RealtimeStatus.connected,
      ]);

      final after = await aliceRest.call('POST', 'chat.sendMessage', {
        'message': {'rid': rid, 'msg': 'po powrocie $stamp'},
      });
      final afterId =
          (after['message']! as Map<String, Object?>)['_id']! as String;
      await bob.next<MessageChanged>((e) => e.message.id == afterId);

      // Obecność też wróciła po ponownym połączeniu.
      mark = bob.events.length;
      await aliceRest.call('POST', 'users.setStatus', {
        'status': 'away',
        'message': '',
      });
      await bob.next<PresenceChanged>(
        (e) =>
            e.userId == aliceSession.userId && e.presence == UserPresence.away,
        from: mark,
      );
    },
    skip: skip,
  );

  test('powiadomienie: wątek, typ pokoju i treść z serwera', () async {
    final base = Uri.parse(_url!.endsWith('/') ? _url! : '$_url/');
    final aliceRest = _Rest(base);
    final bobRest = _Rest(base);
    addTearDown(aliceRest.close);
    addTearDown(bobRest.close);
    final aliceSession = await aliceRest.login('alice', _password!);
    await bobRest.login('bob', _password!);

    final stamp = DateTime.now().millisecondsSinceEpoch;
    final created = await aliceRest.call('POST', 'groups.create', {
      'name': 'f5p-live-$stamp',
      'members': ['bob'],
    });
    final rid = (created['group']! as Map<String, Object?>)['_id']! as String;
    addTearDown(() => aliceRest.call('POST', 'groups.delete', {'roomId': rid}));

    final alice = _Client(aliceSession);
    addTearDown(alice.realtime.stop);
    alice.realtime.start();
    await alice.status(RealtimeStatus.connected);
    await alice.notificationsReady();

    final root = await aliceRest.call('POST', 'chat.sendMessage', {
      'message': {'rid': rid, 'msg': 'wątek $stamp'},
    });
    final tmid = (root['message']! as Map<String, Object?>)['_id']! as String;

    final plain = await bobRest.call('POST', 'chat.sendMessage', {
      'message': {'rid': rid, 'msg': '@alice zwykła $stamp'},
    });
    final plainId =
        (plain['message']! as Map<String, Object?>)['_id']! as String;
    final first = await alice.next<NotificationReceived>(
      (e) => e.messageId == plainId,
    );
    expect(first.rid, rid);
    expect(first.threadId, isNull);
    expect(first.roomType, RoomType.privateGroup);
    expect(first.messageText, '@alice zwykła $stamp');
    expect(first.text, 'bob: @alice zwykła $stamp');
    expect(first.sender?.username, 'bob');

    final reply = await bobRest.call('POST', 'chat.sendMessage', {
      'message': {'rid': rid, 'msg': 'w wątku $stamp', 'tmid': tmid},
    });
    final replyId =
        (reply['message']! as Map<String, Object?>)['_id']! as String;
    final inThread = await alice.next<NotificationReceived>(
      (e) => e.messageId == replyId,
    );
    expect(inThread.threadId, tmid);
    expect(inThread.messageType, isNull);
  }, skip: skip);

  test('komenda slash: wiadomość efemeryczna strumieniem <uid>/message', () async {
    final base = Uri.parse(_url!.endsWith('/') ? _url! : '$_url/');
    final aliceRest = _Rest(base);
    addTearDown(aliceRest.close);
    final aliceSession = await aliceRest.login('alice', _password!);

    final stamp = DateTime.now().millisecondsSinceEpoch;
    final created = await aliceRest.call('POST', 'groups.create', {
      'name': 'f6-komendy-rt-$stamp',
    });
    final rid = (created['group']! as Map<String, Object?>)['_id']! as String;
    addTearDown(() => aliceRest.call('POST', 'groups.delete', {'roomId': rid}));

    final alice = _Client(aliceSession);
    addTearDown(alice.realtime.stop);
    alice.realtime.start();
    await alice.status(RealtimeStatus.connected);

    // Zaproszenie nieistniejącej osoby: serwer odpowiada tylko komunikatem dla mnie.
    // Komunikat przychodzi raz, a przy wielu testach naraz serwer odkłada subskrypcje
    // (limit na użytkownika), więc komendę powtarzamy, aż subskrypcja zadziała.
    bool mine(EphemeralMessageReceived e) => e.message.rid == rid;
    final limit = Stopwatch()..start();
    while (!alice.events.whereType<EphemeralMessageReceived>().any(mine) &&
        limit.elapsed < const Duration(seconds: 75)) {
      await aliceRest.call('POST', 'commands.run', {
        'command': 'invite',
        'params': '@nie-ma-$stamp',
        'roomId': rid,
      });
      await Future<void>.delayed(const Duration(seconds: 2));
    }
    final ephemeral = await alice.next<EphemeralMessageReceived>(mine);
    expect(ephemeral.message.author.username, 'rocket.cat');
    expect(ephemeral.message.text, contains('nie-ma-$stamp'));
    expect(ephemeral.message.ts.isUtc, isTrue);
  }, skip: skip);

  test('RTT 5 s przez wolnego pośrednika: connected za pierwszym razem, '
      'wiadomość w obserwowanym pokoju dochodzi', () async {
    final base = Uri.parse(_url!.endsWith('/') ? _url! : '$_url/');
    final aliceRest = _Rest(base);
    addTearDown(aliceRest.close);
    final aliceSession = await aliceRest.login('alice', _password!);

    final stamp = DateTime.now().millisecondsSinceEpoch;
    final created = await aliceRest.call('POST', 'groups.create', {
      'name': 'f12-wolna-siec-$stamp',
    });
    final rid = (created['group']! as Map<String, Object?>)['_id']! as String;
    addTearDown(() => aliceRest.call('POST', 'groups.delete', {'roomId': rid}));

    final slow = await SlowProxy.start(base, rtt: const Duration(seconds: 5));
    addTearDown(slow.close);
    final alice = _Client(aliceSession.copyWith(baseUrl: slow.baseUrl));
    addTearDown(alice.realtime.stop);
    alice.realtime
      ..watchRoom(rid)
      ..start();
    await alice.realtime.statusChanges
        .firstWhere((s) => s == RealtimeStatus.connected)
        .timeout(
          const Duration(seconds: 60),
          onTimeout: () => fail('Brak connected. Log: ${alice.logs}'),
        );
    expect(slow.accepted, 1, reason: 'Log: ${alice.logs}');
    expect(alice.statuses, isNot(contains(RealtimeStatus.waiting)));

    final sent = await aliceRest.call('POST', 'chat.sendMessage', {
      'message': {'rid': rid, 'msg': 'wolna sieć $stamp'},
    });
    final messageId =
        (sent['message']! as Map<String, Object?>)['_id']! as String;
    final received = await alice.next<MessageChanged>(
      (e) => e.message.id == messageId,
    );
    expect(received.message.text, 'wolna sieć $stamp');
    expect(slow.accepted, 1);
  }, skip: skip);
}
