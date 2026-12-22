import 'package:flutchat/src/permissions/permissions.dart';
import 'package:flutchat/src/permissions/room_rules.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';

import '../room/fakes.dart';

/// Domyślne role uprawnień serwera dla operacji z zadania f3-watki.
const defaults = Permissions({
  MessagePermissionIds.pinMessage: {'admin', 'owner', 'moderator'},
  MessagePermissionIds.startDiscussion: {'admin', 'user', 'guest'},
  MessagePermissionIds.startDiscussionOtherUser: {'admin', 'user', 'guest'},
});

const user = Me(id: meId, username: 'anna', roles: ['user']);

RoomRules rules({
  RoomEntry? entry,
  List<String> roomRoles = const [],
  MessageEditSettings settings = const MessageEditSettings(),
  Permissions permissions = defaults,
}) {
  final base = entry ?? roomEntry(roles: roomRoles);
  return RoomRules(
    me: user,
    entry: base,
    permissions: permissions,
    settings: settings,
  );
}

void main() {
  final own = message('own', author: me);
  final foreign = message('foreign');
  final system = message('sys', systemType: 'uj');
  final pending = message('p', author: me, delivery: DeliveryStatus.pending);

  test('ustawienia z serwera, domyślnie włączone', () {
    expect(
      MessageEditSettings.from(const ServerSettings({})),
      const MessageEditSettings(),
    );
    final off = MessageEditSettings.from(
      const ServerSettings({
        'Message_AllowPinning': false,
        'Message_AllowStarring': false,
        'Threads_enabled': false,
        'Discussion_enabled': false,
      }),
    );
    expect(
      off,
      const MessageEditSettings(
        allowPinning: false,
        allowStarring: false,
        threadsEnabled: false,
        discussionEnabled: false,
      ),
    );
  });

  group('przypinanie', () {
    test('właściciel pokoju z pin-message; zwykły użytkownik nie', () {
      expect(rules(roomRoles: ['owner']).canPin(foreign), isTrue);
      expect(rules().canPin(foreign), isFalse);
    });

    test('wyłączone ustawieniem, systemowa, niewysłana, archiwum: nie', () {
      final owner = rules(roomRoles: ['owner']);
      expect(
        rules(
          roomRoles: ['owner'],
          settings: const MessageEditSettings(allowPinning: false),
        ).canPin(foreign),
        isFalse,
      );
      expect(owner.canPin(system), isFalse);
      expect(owner.canPin(pending), isFalse);
      expect(
        rules(entry: roomEntry(roles: ['owner'], archived: true))
            .canPin(foreign),
        isFalse,
      );
    });
  });

  test('gwiazdka: każdy członek, chyba że wyłączone', () {
    expect(rules().canStar(foreign), isTrue);
    expect(rules().canStar(own), isTrue);
    expect(
      rules(settings: const MessageEditSettings(allowStarring: false))
          .canStar(foreign),
      isFalse,
    );
  });

  test('nieprzeczytane od wiadomości i zgłoszenie: tylko cudza', () {
    expect(rules().canMarkUnread(foreign), isTrue);
    expect(rules().canMarkUnread(own), isFalse);
    expect(rules().canReport(foreign), isTrue);
    expect(rules().canReport(own), isFalse);
  });

  test('odpowiedź w wątku: Threads_enabled i można pisać', () {
    expect(rules().canReplyInThread(foreign), isTrue);
    expect(
      rules(settings: const MessageEditSettings(threadsEnabled: false))
          .canReplyInThread(foreign),
      isFalse,
    );
    expect(
      rules(entry: roomEntry(readOnly: true)).canReplyInThread(foreign),
      isFalse,
    );
  });

  group('dyskusje', () {
    test('z uprawnieniem i włączone', () {
      expect(rules().canStartDiscussion, isTrue);
      expect(rules().canStartDiscussionFrom(foreign), isTrue);
      expect(
        rules(permissions: const Permissions({})).canStartDiscussion,
        isFalse,
      );
      expect(
        rules(settings: const MessageEditSettings(discussionEnabled: false))
            .canStartDiscussion,
        isFalse,
      );
    });

    test('nie w dyskusji i nie z odpowiedzi w wątku', () {
      final base = roomEntry();
      final discussion = RoomEntry(
        subscription: base.subscription,
        room: base.room!.copyWith(parentRoomId: 'rodzic'),
      );
      expect(rules(entry: discussion).canStartDiscussion, isFalse);
      expect(
        rules().canStartDiscussionFrom(message('t', threadId: 'p')),
        isFalse,
      );
    });
  });

  test('cytat: każda wysłana, nie systemowa', () {
    expect(rules().canQuote(foreign), isTrue);
    expect(rules().canQuote(system), isFalse);
    expect(rules().canQuote(pending), isFalse);
  });
}
