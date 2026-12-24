import 'dart:async';

import 'package:flutchat/src/notifications/notification_center.dart';
import 'package:flutchat/src/notifications/notification_hub.dart';
import 'package:flutchat/src/notifications/notification_models.dart';
import 'package:flutchat/src/notifications/notification_platform.dart';
import 'package:flutchat/src/notifications/notification_texts.dart';
import 'package:flutchat/src/notifications/unread_badge.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';

import '../helpers/notification_fakes.dart';

const _account = 'konto@serwer';
const _me = 'me';

RoomEntry _room(
  String rid, {
  RoomType type = RoomType.channel,
  bool alert = false,
  int unread = 0,
  DateTime? lastSeen,
}) => RoomEntry(
  subscription: Subscription(
    id: 's-$rid',
    rid: rid,
    type: type,
    name: rid,
    alert: alert,
    unread: unread,
    lastSeen: lastSeen,
  ),
);

NotificationReceived _event(
  String rid, {
  String id = 'm1',
  String sender = 'alice',
  String text = 'alice: *cześć*',
  String? threadId,
  String? messageText = 'cześć',
  RoomType? roomType = RoomType.channel,
}) => NotificationReceived(
  rid: rid,
  title: '#$rid',
  text: text,
  messageId: id,
  sender: UserRef(id: sender, username: sender),
  threadId: threadId,
  roomType: roomType,
  messageText: messageText,
);

final class _Harness {
  _Harness({
    FakeNotificationPlatform? platform,
    this.activity = AppActivity.hidden,
    NotificationOptions options = const NotificationOptions(),
    this._messages = const {},
    DateTime Function()? clock,
  }) : platform = platform ?? FakeNotificationPlatform(),
       options = ValueNotifier(options),
       activityValue = ValueNotifier(activity) {
    hub = NotificationHub(this.platform, log: logs.add, clock: clock);
    center = NotificationCenter(
      hub: hub,
      accountKey: _account,
      ownUserId: _me,
      ownUsername: () => ownUsername,
      serverLabel: () => serverLabel,
      muted: () => muted,
      events: events.stream,
      rooms: rooms.stream,
      preferences: preferences.stream,
      status: status.stream,
      sendReply: (rid, text, {threadId}) async =>
          replies.add((rid, text, threadId)),
      lookupMessage: (id) async {
        lookups.add(id);
        await lookupGate?.future;
        if (failLookup) throw StateError('brak sieci');
        return _messages[id];
      },
      options: this.options,
      activity: activityValue,
      sound: sound,
      drawAttention: () => attention++,
      locked: () => locked,
      log: logs.add,
    );
    center.banners.listen(banners.add);
  }

  /// Własna nazwa (może się zmienić w trakcie, NAP-15), nazwa serwera i wyciszenie (KS-06).
  String? ownUsername = 'ja';
  String? serverLabel;
  bool muted = false;

  /// Blokada aplikacji (PRF-08) ukrywa treść.
  bool locked = false;

  final FakeNotificationPlatform platform;
  final AppActivity activity;
  final ValueNotifier<NotificationOptions> options;
  final ValueNotifier<AppActivity> activityValue;
  final Map<String, Message> _messages;
  bool failLookup = false;

  /// Gdy ustawione, pobieranie wiadomości czeka na nie.
  Completer<void>? lookupGate;
  late final NotificationHub hub;
  late final NotificationCenter center;
  final events = StreamController<RealtimeEvent>(sync: true);
  final rooms = StreamController<List<RoomEntry>>(sync: true);
  final preferences = StreamController<UserPreferences>(sync: true);
  final status = StreamController<OwnStatus>(sync: true);
  final sound = RecordingSound();
  final banners = <InAppBanner>[];
  final replies = <(String, String, String?)>[];
  final lookups = <String>[];
  final logs = <String>[];
  int attention = 0;

  Future<void> init() => hub.initialize();

  Future<void> send(RealtimeEvent event) async {
    events.add(event);
    await center.idle;
    await pumpEventQueue();
  }

  Future<void> close() async {
    await center.close();
    await hub.close();
  }
}

void main() {
  group('pokazywanie', () {
    test(
      'w tle: powiadomienie systemowe z czystym tekstem i danymi kliknięcia',
      () async {
        final h = _Harness();
        await h.init();
        h.rooms.add([_room('r1')]);
        await h.send(_event('r1'));

        final n = h.platform.shown.single;
        expect(n.title, '#r1');
        expect(n.body, 'alice: cześć');
        expect(n.id, notificationIdFor(_account, 'r1'));
        expect(n.allowReply, isTrue);
        expect(n.silent, isFalse, reason: 'dźwięk z preferencji gra system');
        expect(
          NotificationPayload.decode(n.payload),
          const NotificationTarget(
            accountKey: _account,
            rid: 'r1',
            messageId: 'm1',
          ),
        );
        expect(h.banners, isEmpty);
        expect(h.sound.played, isEmpty);
        await h.close();
      },
    );

    test(
      'na wierzchu: baner i dźwięk w aplikacji, bez powiadomienia systemowego',
      () async {
        final h = _Harness(activity: AppActivity.active);
        await h.init();
        await h.send(_event('r1'));
        expect(h.platform.shown, isEmpty);
        expect(h.banners.single.body, 'alice: cześć');
        expect(h.banners.single.senderUsername, 'alice');
        expect(h.sound.played.single.$1, 'chime');
        await h.close();
      },
    );

    test('ukryta treść', () async {
      final h = _Harness(options: const NotificationOptions(hideContent: true));
      await h.init();
      await h.send(_event('r1'));
      expect(
        h.platform.shown.single.body,
        NotificationTexts.polish.hiddenContent,
      );
      expect(h.platform.shown.single.title, '#r1');
      await h.close();
    });

    group('wiadomość szyfrowana end-to-end', () {
      NotificationReceived encrypted({RoomType type = RoomType.channel}) =>
          NotificationReceived(
            rid: 'r1',
            title: '#r1',
            text: type == RoomType.direct
                ? 'Encrypted message'
                : 'alice: Encrypted message',
            messageId: 'm1',
            sender: const UserRef(id: 'alice', username: 'alice'),
            roomType: type,
            messageText: 'szyfrogram',
            messageType: 'e2e',
          );

      Message message(E2eMessageState state, String text) => Message(
        id: 'm1',
        rid: 'r1',
        ts: DateTime.utc(2026, 12, 23),
        author: const UserRef(id: 'alice', username: 'alice'),
        text: text,
        systemType: 'e2e',
        e2e: state,
      );

      test('z podglądem treści: odszyfrowana treść z nadawcą', () async {
        final h = _Harness(
          messages: {'m1': message(E2eMessageState.encrypted, 'tajne *jutro*')},
        );
        await h.init();
        h.rooms.add([_room('r1')]);
        await h.send(encrypted());
        expect(h.platform.shown.single.body, 'alice: tajne jutro');
        expect(h.lookups, ['m1']);
        await h.close();
      });

      test('rozmowa bezpośrednia: bez prefiksu nadawcy', () async {
        final h = _Harness(
          messages: {'m1': message(E2eMessageState.encrypted, 'tajne')},
        );
        await h.init();
        h.rooms.add([_room('r1', type: RoomType.direct)]);
        await h.send(encrypted(type: RoomType.direct));
        expect(h.platform.shown.single.body, 'tajne');
        await h.close();
      });

      test(
        'ukryta treść: odszyfrowana treść nie trafia do powiadomienia',
        () async {
          final h = _Harness(
            options: const NotificationOptions(hideContent: true),
            messages: {'m1': message(E2eMessageState.encrypted, 'tajne')},
          );
          await h.init();
          h.rooms.add([_room('r1')]);
          await h.send(encrypted());
          // Wiadomość może być pobrana do decyzji (wzmianki nie widać w szyfrogramie), ale
          // jej treść nie jest pokazana.
          expect(
            h.platform.shown.single.body,
            NotificationTexts.polish.hiddenContent,
          );
          await h.close();
        },
      );

      test('bez klucza: tekst serwera, bez szyfrogramu', () async {
        final h = _Harness(
          messages: {'m1': message(E2eMessageState.waitingForKey, '')},
        );
        await h.init();
        h.rooms.add([_room('r1')]);
        await h.send(encrypted());
        expect(h.platform.shown.single.body, 'alice: Encrypted message');
        await h.close();
      });
    });

    test(
      'kolejna wiadomość z pokoju zastępuje poprzednią (to samo id)',
      () async {
        final h = _Harness();
        await h.init();
        await h.send(_event('r1', text: 'pierwsza'));
        await h.send(_event('r1', id: 'm2', text: 'druga'));
        await h.send(_event('r2', id: 'm3', text: 'inny pokój'));
        expect(h.platform.shown.map((n) => n.id).toList(), [
          notificationIdFor(_account, 'r1'),
          notificationIdFor(_account, 'r1'),
          notificationIdFor(_account, 'r2'),
        ]);
        expect(h.platform.visible.length, 2);
        expect(
          h.platform.visible[notificationIdFor(_account, 'r1')]!.body,
          'druga',
        );
        expect(h.platform.shown[1].count, 2);
        await h.close();
      },
    );

    test('powtórzone zdarzenie (ponowne połączenie) nie daje drugiego powiadomienia', () async {
      final h = _Harness();
      await h.init();
      await h.send(_event('r1'));
      await h.send(_event('r1'));
      expect(h.platform.shown, hasLength(1));
      await h.close();
    });

    test('własna wiadomość, zajęty i wyciszony pokój: nic', () async {
      final h = _Harness();
      await h.init();
      h.rooms.add([
        const RoomEntry(
          subscription: Subscription(
            id: 's',
            rid: 'cichy',
            type: RoomType.channel,
            disableNotifications: true,
          ),
        ),
      ]);
      await h.send(_event('r1', sender: _me));
      await h.send(_event('cichy', id: 'm2'));
      h.status.add(const OwnStatus(presence: UserPresence.busy));
      await h.send(_event('r1', id: 'm3'));
      expect(h.platform.shown, isEmpty);
      expect(h.banners, isEmpty);
      expect(h.lookups, isEmpty, reason: 'pominięte bez pobierania wiadomości');
      await h.close();
    });

    test(
      'brak usługi powiadomień: baner zamiast systemowego, bez wyjątku',
      () async {
        final h = _Harness(
          platform: FakeNotificationPlatform(available: false),
        );
        await h.init();
        await h.send(_event('r1'));
        expect(h.hub.permission.value, NotificationPermission.unavailable);
        expect(h.platform.shown, isEmpty);
        expect(h.banners, hasLength(1));
        await h.close();
      },
    );

    test(
      'usługa znika w trakcie pracy: banery, a po przerwie znowu systemowe',
      () async {
        var now = DateTime.utc(2026, 1, 1, 12);
        final platform = FakeNotificationPlatform()..failNextShow = true;
        final h = _Harness(platform: platform, clock: () => now);
        await h.init();
        await h.send(_event('r1'));
        await h.send(_event('r1', id: 'm2'));
        expect(h.banners, hasLength(2));
        expect(platform.shown, isEmpty);
        expect(
          h.hub.systemAvailable,
          isFalse,
          reason: 'bez prób przy każdej wiadomości',
        );

        // Demon wrócił (np. restart sesji powiadomień).
        now = now.add(const Duration(minutes: 1));
        expect(h.hub.systemAvailable, isTrue);
        await h.send(_event('r2', id: 'm3'));
        expect(platform.shown, hasLength(1));
        expect(h.banners, hasLength(2));
        expect(h.hub.permission.value, NotificationPermission.granted);
        await h.close();
      },
    );

    test('brak zgody: baner', () async {
      final h = _Harness(
        platform: FakeNotificationPlatform(
          permission: NotificationPermission.denied,
        ),
      );
      await h.init();
      await h.send(_event('r1'));
      expect(h.platform.shown, isEmpty);
      expect(h.banners, hasLength(1));
      await h.close();
    });
  });

  group('wątki i otwarta rozmowa', () {
    final reply = Message(
      id: 'm1',
      rid: 'r1',
      text: 'w wątku',
      ts: DateTime.utc(2026),
      author: const UserRef(id: 'alice'),
      threadId: 't1',
      mentions: const [UserRef(id: _me)],
    );

    test(
      'odpowiedź w otwartym wątku aktywnego okna: nic, bez pobierania',
      () async {
        final h = _Harness(
          activity: AppActivity.active,
          messages: {'m1': reply},
        );
        await h.init();
        h.center.setVisibleConversation(
          const VisibleConversation(
            'r1',
            threadId: 't1',
            timelineVisible: false,
          ),
        );
        await h.send(_event('r1', threadId: 't1'));
        expect(h.banners, isEmpty);
        expect(h.sound.played, isEmpty);
        expect(h.lookups, isEmpty, reason: 'wątek jest w zdarzeniu');
        await h.close();
      },
    );

    test(
      'odpowiedź w wątku: kliknięcie prowadzi do wątku i wiadomości',
      () async {
        final h = _Harness(messages: {'m1': reply});
        await h.init();
        await h.send(_event('r1', threadId: 't1', messageText: null));
        final target = NotificationPayload.decode(
          h.platform.shown.single.payload,
        )!;
        expect(target.threadId, 't1');
        expect(target.messageId, 'm1');
        expect(h.attention, 1, reason: 'wzmianka w tle zwraca uwagę');
        await h.close();
      },
    );

    test('wzmianka w treści zdarzenia: bez pobierania wiadomości', () async {
      final h = _Harness();
      await h.init();
      await h.send(_event('r1', messageText: '@ja zobacz'));
      await h.send(_event('r1', id: 'm2', messageText: 'bez wzmianki @jan'));
      await h.send(_event('r1', id: 'm3', messageText: 'do @all.'));
      expect(h.platform.shown, hasLength(3));
      expect(h.attention, 1, reason: '`@all.` to inna nazwa, jak na serwerze');
      expect(h.lookups, isEmpty);
      await h.close();
    });

    test(
      'zmiana własnej nazwy działa bez ponownego logowania (NAP-15)',
      () async {
        final h = _Harness();
        await h.init();
        h.ownUsername = 'nowa';
        await h.send(_event('r1', messageText: '@nowa zobacz'));
        await h.send(_event('r1', id: 'm2', messageText: '@ja stara nazwa'));
        expect(h.attention, 1);
        expect(h.lookups, isEmpty);
        await h.close();
      },
    );

    test('zwykła wiadomość w otwartym pokoju: bez pobierania', () async {
      final h = _Harness(activity: AppActivity.active);
      await h.init();
      h.center.setVisibleConversation(const VisibleConversation('r1'));
      await h.send(_event('r1', messageText: 'hej'));
      expect(h.lookups, isEmpty);
      expect(h.banners, isEmpty);
      await h.close();
    });

    test(
      'odpowiedź w wątku przy widocznej osi: `tshow` z pobranej wiadomości',
      () async {
        final shown = Message(
          id: 'm1',
          rid: 'r1',
          text: 'też na kanale',
          ts: DateTime.utc(2026),
          author: const UserRef(id: 'alice'),
          threadId: 't1',
          showInChannel: true,
        );
        final h = _Harness(
          activity: AppActivity.active,
          messages: {'m1': shown},
        );
        await h.init();
        h.center.setVisibleConversation(const VisibleConversation('r1'));
        await h.send(_event('r1', threadId: 't1', messageText: 'też'));
        expect(h.lookups, ['m1']);
        expect(h.banners, isEmpty, reason: 'widać ją na osi');

        h.center.setVisibleConversation(const VisibleConversation('r2'));
        await h.send(_event('r1', id: 'm2', threadId: 't1'));
        expect(h.lookups, [
          'm1',
        ], reason: 'w innym pokoju `tshow` nic nie zmienia');
        await h.close();
      },
    );

    test('wiadomości nie da się pobrać: odpowiedź w wątku to baner', () async {
      final h = _Harness(activity: AppActivity.active)..failLookup = true;
      await h.init();
      h.center.setVisibleConversation(const VisibleConversation('r1'));
      await h.send(_event('r1', threadId: 't1'));
      expect(h.lookups, ['m1']);
      expect(h.banners.single.target.threadId, 't1');
      await h.close();
    });

    test(
      'pokoju nie ma na liście: rozmowa bezpośrednia z typu w zdarzeniu',
      () async {
        final h = _Harness();
        await h.init();
        await h.send(
          _event('d1', roomType: RoomType.direct, messageText: 'hej'),
        );
        expect(h.platform.shown, hasLength(1));
        expect(h.attention, 1);
        await h.close();
      },
    );
  });

  group('przeczytane na innym urządzeniu w trakcie', () {
    final t0 = DateTime.utc(2026, 1, 1, 10);
    final t1 = DateTime.utc(2026, 1, 1, 10, 5);

    test('pokazywania: powiadomienie znika, gdy usługa skończy', () async {
      final h = _Harness();
      await h.init();
      h.rooms.add([_room('r1', alert: true, lastSeen: t0)]);
      final gate = h.platform.showGate = Completer<void>();
      h.events.add(_event('r1'));
      await pumpEventQueue();
      h.rooms.add([_room('r1', lastSeen: t1)]);
      gate.complete();
      await h.center.idle;
      await pumpEventQueue();
      expect(h.platform.shown, hasLength(1));
      expect(h.platform.visible, isEmpty);
      await h.close();
    });

    test('pobierania wiadomości: bez powiadomienia', () async {
      final h = _Harness(
        messages: {
          'm1': Message(
            id: 'm1',
            rid: 'r1',
            ts: DateTime.utc(2026),
            author: const UserRef(id: 'alice'),
          ),
        },
      );
      await h.init();
      h.rooms.add([_room('r1', alert: true, lastSeen: t0)]);
      final gate = h.lookupGate = Completer<void>();
      h.events.add(_event('r1', messageText: null));
      await pumpEventQueue();
      expect(h.lookups, ['m1']);
      h.rooms.add([_room('r1', alert: true, lastSeen: t1)]);
      gate.complete();
      await h.center.idle;
      await pumpEventQueue();
      expect(h.platform.shown, isEmpty);
      expect(h.banners, isEmpty);
      await h.close();
    });

    test('zanim pokój stał się nieprzeczytany na liście', () async {
      // Zdarzenie przyszło przed zmianą subskrypcji; potem od razu „przeczytane”
      // z nowszym `ls` (bez przejścia przez „nieprzeczytane”).
      final h = _Harness();
      await h.init();
      h.rooms.add([_room('r1', lastSeen: t0)]);
      await h.send(_event('r1'));
      expect(h.platform.visible, hasLength(1));
      h.rooms.add([_room('r1', lastSeen: t1)]);
      expect(h.platform.visible, isEmpty);
      await h.close();
    });
  });

  group('zamknięcie konta w trakcie pokazywania', () {
    test('wylogowanie: powiadomienie konta nie zostaje', () async {
      final h = _Harness();
      await h.init();
      final gate = h.platform.showGate = Completer<void>();
      h.events.add(_event('r1'));
      await pumpEventQueue();
      final closing = h.center.close(clearNotifications: true);
      gate.complete();
      await closing;
      await pumpEventQueue();
      expect(h.platform.shown, hasLength(1));
      expect(h.platform.visible, isEmpty);
      await h.hub.close();
    });

    test('zwykłe zamknięcie: powiadomienie zostaje do kliknięcia', () async {
      final h = _Harness();
      await h.init();
      final gate = h.platform.showGate = Completer<void>();
      h.events.add(_event('r1'));
      await pumpEventQueue();
      final closing = h.center.close();
      gate.complete();
      await closing;
      await pumpEventQueue();
      expect(h.platform.visible, hasLength(1));
      await h.hub.close();
    });
  });

  group('wiadomość usunięta', () {
    test('przed pokazaniem: bez powiadomienia z jej treścią', () async {
      // Bez nazwy użytkownika wzmianka jest nieznana, więc centrum pyta o wiadomość,
      // a serwer odpowiada, że jej nie ma.
      final h = _Harness();
      await h.init();
      await h.send(_event('r1', messageText: null));
      expect(h.lookups, ['m1']);
      expect(h.platform.shown, isEmpty);
      expect(h.banners, isEmpty);
      await h.close();
    });

    test('po pokazaniu: powiadomienie z jej treścią znika', () async {
      final h = _Harness();
      await h.init();
      h.rooms.add([_room('r1', alert: true)]);
      await h.send(_event('r1', messageText: 'ups'));
      expect(h.platform.visible, hasLength(1));
      await h.send(const MessageDeleted('r1', 'inna'));
      expect(h.platform.visible, hasLength(1));
      await h.send(const MessageDeleted('r1', 'm1'));
      expect(h.platform.visible, isEmpty);
      await h.close();
    });

    test('po pokazaniu: usunięcie zbiorcze', () async {
      final h = _Harness();
      await h.init();
      await h.send(_event('r1', messageText: 'ups'));
      await h.send(const MessagesDeleted('r1', ids: ['m0', 'm1']));
      expect(h.platform.visible, isEmpty);
      await h.close();
    });
  });

  group('usuwanie', () {
    test(
      'przeczytanie na innym urządzeniu usuwa powiadomienie pokoju',
      () async {
        final h = _Harness();
        await h.init();
        h.rooms.add([_room('r1')]);
        await h.send(_event('r1'));
        // Najpierw serwer oznacza pokój jako nieprzeczytany, potem drugi klient go czyta.
        h.rooms.add([_room('r1', alert: true, unread: 1)]);
        expect(h.platform.cancelled, isEmpty);
        h.rooms.add([_room('r1')]);
        await pumpEventQueue();
        expect(h.platform.cancelled, [notificationIdFor(_account, 'r1')]);
        await h.close();
      },
    );

    test(
      'lista bez nowej wiadomości (stan sprzed zdarzenia) nie usuwa',
      () async {
        final h = _Harness();
        await h.init();
        h.rooms.add([_room('r1')]);
        await h.send(_event('r1'));
        h.rooms.add([_room('r1'), _room('r2')]);
        await pumpEventQueue();
        expect(h.platform.cancelled, isEmpty);
        await h.close();
      },
    );

    test('wyjście z pokoju usuwa powiadomienie', () async {
      final h = _Harness();
      await h.init();
      h.rooms.add([_room('r1', alert: true)]);
      await h.send(_event('r1'));
      h.rooms.add([]);
      await pumpEventQueue();
      expect(h.platform.cancelled, [notificationIdFor(_account, 'r1')]);
      await h.close();
    });

    test('otwarcie pokoju na wierzchu usuwa jego powiadomienie', () async {
      final h = _Harness();
      await h.init();
      await h.send(_event('r1'));
      h.center.setVisibleConversation(const VisibleConversation('r1'));
      expect(h.platform.cancelled, isEmpty, reason: 'okno wciąż w tle');
      h.activityValue.value = AppActivity.active;
      await pumpEventQueue();
      expect(h.platform.cancelled, [notificationIdFor(_account, 'r1')]);
      await h.close();
    });

    test('wylogowanie usuwa powiadomienia konta', () async {
      final h = _Harness();
      await h.init();
      await h.send(_event('r1'));
      await h.center.close(clearNotifications: true);
      await pumpEventQueue();
      expect(h.platform.visible, isEmpty);
      await h.hub.close();
    });
  });

  group('zaproszenie do pokoju (RL-15)', () {
    RoomEntry invite(String rid, {RoomType type = RoomType.privateGroup}) {
      final room = _room(rid, type: type, unread: 1);
      return RoomEntry(
        subscription: room.subscription.copyWith(
          status: SubscriptionStatus.invited,
          inviter: const UserRef(id: 'u2', username: 'ewa', name: 'Ewa Nowak'),
          userMentions: 1,
        ),
      );
    }

    test(
      'nowe zaproszenie: powiadomienie z zapraszającym, bez treści pokoju',
      () async {
        final h = _Harness();
        await h.init();
        h.rooms.add([_room('r1')]);
        h.rooms.add([_room('r1'), invite('zespol')]);
        await h.center.idle;
        await pumpEventQueue();

        final n = h.platform.shown.single;
        expect(n.title, 'zespol');
        expect(n.body, 'Ewa Nowak zaprasza do rozmowy');
        expect(
          n.allowReply,
          isFalse,
          reason: 'bez odpowiedzi przed przyjęciem',
        );
        expect(
          NotificationPayload.decode(n.payload),
          const NotificationTarget(accountKey: _account, rid: 'zespol'),
        );
        expect(h.attention, 1);

        // Ta sama lista drugi raz (np. inna zmiana subskrypcji): bez powtórki.
        h.rooms.add([_room('r1'), invite('zespol')]);
        await h.center.idle;
        await pumpEventQueue();
        expect(h.platform.shown, hasLength(1));
        await h.close();
      },
    );

    test('zaproszenia z pierwszego wczytania listy: bez powiadomień', () async {
      final h = _Harness();
      await h.init();
      // Start z bazy i pierwsza synchronizacja świeżego konta (pusta lista przed nią).
      h.rooms.add([invite('stare')]);
      h.rooms.add([]);
      h.rooms.add([invite('stare'), invite('tez-stare')]);
      await h.center.idle;
      await pumpEventQueue();
      expect(h.platform.shown, isEmpty);
      await h.close();
    });

    test('wyciszony serwer: bez powiadomienia', () async {
      final h = _Harness()..muted = true;
      await h.init();
      h.rooms.add([_room('r1')]);
      h.rooms.add([_room('r1'), invite('a')]);
      await h.center.idle;
      await pumpEventQueue();
      expect(h.platform.shown, isEmpty);
      await h.close();
    });

    test('przyjęte na innym urządzeniu: powiadomienie znika', () async {
      final h = _Harness();
      await h.init();
      h.rooms.add([_room('r1')]);
      h.rooms.add([_room('r1'), invite('zespol')]);
      await h.center.idle;
      await pumpEventQueue();
      expect(h.platform.visible, hasLength(1));
      h.rooms.add([_room('r1'), _room('zespol', type: RoomType.privateGroup)]);
      await pumpEventQueue();
      expect(h.platform.cancelled, [notificationIdFor(_account, 'zespol')]);
      await h.close();
    });
  });

  group('kliknięcie i odpowiedź', () {
    test(
      'kliknięcie: przejście do pokoju, powiadomienie znika, okno się pokazuje',
      () async {
        var activated = 0;
        final platform = FakeNotificationPlatform();
        final hub = NotificationHub(platform, onActivate: () => activated++);
        final events = StreamController<RealtimeEvent>(sync: true);
        final center = NotificationCenter(
          hub: hub,
          accountKey: _account,
          ownUserId: _me,
          events: events.stream,
          rooms: const Stream.empty(),
          preferences: const Stream.empty(),
          status: const Stream.empty(),
          sendReply: (rid, text, {threadId}) async {},
          activity: ValueNotifier(AppActivity.hidden),
        );
        await hub.initialize();
        events.add(_event('r1'));
        await center.idle;
        final opened = <NotificationTarget>[];
        center.openRequests.listen(opened.add);
        platform.click(platform.shown.single);
        await pumpEventQueue();
        expect(opened.single.rid, 'r1');
        expect(activated, 1);
        expect(platform.visible, isEmpty);
        await center.close();
        await hub.close();
      },
    );

    test('szybka odpowiedź wysyła do pokoju i wątku', () async {
      final h = _Harness(
        messages: {
          'm1': Message(
            id: 'm1',
            rid: 'r1',
            ts: DateTime.utc(2026),
            author: const UserRef(id: 'alice'),
            threadId: 't1',
          ),
        },
      );
      await h.init();
      await h.send(_event('r1', threadId: 't1'));
      h.platform.reply(h.platform.shown.single, '  jasne  ');
      await pumpEventQueue();
      expect(h.replies, [('r1', 'jasne', 't1')]);
      expect(h.platform.visible, isEmpty);
      h.platform.reply(h.platform.shown.single, '   ');
      await pumpEventQueue();
      expect(h.replies, hasLength(1), reason: 'pusta odpowiedź nic nie wysyła');
      await h.close();
    });

    test(
      'przy blokadzie aplikacji odpowiedź z powiadomienia nic nie wysyła',
      () async {
        final h = _Harness();
        await h.init();
        final opened = <NotificationTarget>[];
        h.center.openRequests.listen(opened.add);
        await h.send(_event('r1'));
        // Powiadomienie sprzed blokady ma pole odpowiedzi.
        expect(h.platform.shown.single.allowReply, isTrue);
        h.locked = true;
        h.platform.reply(h.platform.shown.single, 'bez kodu');
        await pumpEventQueue();
        expect(h.replies, isEmpty);
        // Zamiast wysłania pokój otworzy się dopiero po odblokowaniu.
        expect(opened.single.rid, 'r1');

        await h.send(_event('r2', id: 'm2'));
        expect(h.platform.shown.last.allowReply, isFalse);
        await h.close();
      },
    );

    test(
      'start z powiadomienia: kliknięcie czeka na konto i na słuchacza',
      () async {
        const target = NotificationTarget(
          accountKey: _account,
          rid: 'r9',
          threadId: 't9',
          messageId: 'm9',
        );
        final platform = FakeNotificationPlatform(
          launch: NotificationResponse(
            payload: NotificationPayload.encode(target),
          ),
        );
        final hub = NotificationHub(platform);
        await hub.initialize();
        // Konto otwiera się dopiero po wczytaniu platformy.
        final center = NotificationCenter(
          hub: hub,
          accountKey: _account,
          ownUserId: _me,
          events: const Stream.empty(),
          rooms: const Stream.empty(),
          preferences: const Stream.empty(),
          status: const Stream.empty(),
          sendReply: (rid, text, {threadId}) async {},
        );
        await pumpEventQueue();
        expect(await center.openRequests.first, target);
        await center.close();
        await hub.close();
      },
    );

    test('kliknięcie powiadomienia innego konta nie trafia do tego', () async {
      final h = _Harness();
      await h.init();
      final opened = <NotificationTarget>[];
      h.center.openRequests.listen(opened.add);
      h.platform.respond(
        NotificationResponse(
          payload: NotificationPayload.encode(
            const NotificationTarget(accountKey: 'inne', rid: 'r1'),
          ),
        ),
      );
      h.platform.respond(const NotificationResponse(payload: 'śmieci'));
      await pumpEventQueue();
      expect(opened, isEmpty);
      await h.close();
    });

    test('dotknięcie banera', () async {
      final h = _Harness(activity: AppActivity.active);
      await h.init();
      await h.send(_event('r1'));
      final opened = <NotificationTarget>[];
      h.center.openRequests.listen(opened.add);
      h.center.openBanner(h.banners.single);
      await pumpEventQueue();
      expect(opened.single.rid, 'r1');
      await h.close();
    });
  });

  group('zamknięcie huba', () {
    test('w trakcie startu platformy: bez błędu po zamknięciu', () async {
      final platform = FakeNotificationPlatform()
        ..permissionGate = Completer<void>();
      final hub = NotificationHub(platform, log: (_) {});
      final starting = hub.initialize();
      await pumpEventQueue();
      await hub.close();
      platform.permissionGate!.complete();
      await expectLater(starting, completes);
      expect(
        await hub.show(
          const SystemNotification(id: 1, title: 't', body: 'b', payload: '{}'),
        ),
        isFalse,
      );
    });
  });

  group('zgoda', () {
    test('przeglądarka: bez działania użytkownika nie pyta', () async {
      final platform = FakeNotificationPlatform(
        permission: NotificationPermission.notDetermined,
        capabilities: const NotificationCapabilities(
          permissionNeedsUserGesture: true,
          asksPermission: true,
        ),
      );
      final hub = NotificationHub(platform);
      expect(
        await hub.askPermissionIfNeeded(),
        NotificationPermission.notDetermined,
      );
      expect(
        await hub.requestPermission(),
        NotificationPermission.notDetermined,
      );
      expect(platform.permissionRequests, 0);
      expect(
        await hub.requestPermission(userInitiated: true),
        NotificationPermission.granted,
      );
      expect(platform.permissionRequests, 1);
      expect(hub.systemAvailable, isTrue);
      await hub.close();
    });

    test('Android 13+, iOS, macOS: pyta po zalogowaniu, tylko raz', () async {
      final platform = FakeNotificationPlatform(
        permission: NotificationPermission.notDetermined,
        capabilities: const NotificationCapabilities(asksPermission: true),
      )..permissionAfterRequest = NotificationPermission.denied;
      final hub = NotificationHub(platform);
      expect(await hub.askPermissionIfNeeded(), NotificationPermission.denied);
      expect(await hub.askPermissionIfNeeded(), NotificationPermission.denied);
      expect(platform.permissionRequests, 1);
      await hub.close();
    });

    test('Linux i Windows: bez pytania', () async {
      final platform = FakeNotificationPlatform();
      final hub = NotificationHub(platform);
      expect(await hub.askPermissionIfNeeded(), NotificationPermission.granted);
      expect(platform.permissionRequests, 0);
      await hub.close();
    });
  });

  group('licznik', () {
    test('suma nieprzeczytanych konta z listy pokoi', () async {
      final h = _Harness();
      await h.init();
      h.rooms.add([
        _room('d', type: RoomType.direct, alert: true, unread: 2),
        _room('c', alert: true),
      ]);
      expect(h.center.unread.value, const UnreadSummary(count: 2, alert: true));
      h.preferences.add(const UserPreferences({'unreadAlert': false}));
      expect(h.center.unread.value, const UnreadSummary(count: 2));
      await h.close();
    });
  });

  group('wiele kont (KS-06)', () {
    test('tytuł mówi, z którego serwera jest powiadomienie', () async {
      final h = _Harness()..serverLabel = 'Firma';
      await h.init();
      await h.send(_event('r1'));
      expect(h.platform.shown.single.title, '#r1 · Firma');
      await h.close();
    });

    test('baner też ma nazwę serwera', () async {
      final h = _Harness(activity: AppActivity.active)..serverLabel = 'Firma';
      await h.init();
      await h.send(_event('r1'));
      expect(h.banners.single.title, '#r1 · Firma');
      await h.close();
    });

    test(
      'wyciszony serwer: bez powiadomień i dźwięku, licznik zostaje',
      () async {
        final h = _Harness()..muted = true;
        await h.init();
        h.rooms.add([_room('r1', unread: 2)]);
        await h.send(_event('r1', messageText: '@ja pilne'));
        expect(h.platform.shown, isEmpty);
        expect(h.banners, isEmpty);
        expect(h.attention, 0);
        expect(h.center.unread.value.count, 2);

        h.muted = false;
        await h.send(_event('r1', id: 'm2'));
        expect(h.platform.shown, hasLength(1));
        await h.close();
      },
    );
  });
}
