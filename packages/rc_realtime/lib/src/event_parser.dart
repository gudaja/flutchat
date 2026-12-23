import 'package:rc_core/rc_core.dart';
import 'package:rc_realtime/src/ejson.dart';

/// Wynik rozpoznania ramki `changed` ze strumienia.
sealed class StreamItem {
  const StreamItem();
}

/// Zdarzenie do przekazania aplikacji bez zmian.
final class EventItem extends StreamItem {
  const EventItem(this.event);
  final RealtimeEvent event;
}

/// Surowy sygnał „pisze…” z `<rid>/user-activity`; wygaszaniem i filtrowaniem zajmuje się odbiorca.
final class TypingItem extends StreamItem {
  const TypingItem(
    this.rid,
    this.username, {
    required this.typing,
    this.threadId,
  });
  final String rid;
  final String username;
  final bool typing;
  final String? threadId;
}

/// Serwer wymusił wylogowanie (`<uid>/force_logout`).
final class ForceLogoutItem extends StreamItem {
  const ForceLogoutItem();
}

/// Zamienia ramkę `changed` na zdarzenie. Zwraca `null` dla zdarzeń, których nie obsługujemy.
///
/// Rzuca przy złym kształcie danych; wywołujący łapie wyjątek i pomija ramkę.
StreamItem? parseChanged(Map<String, Object?> frame) {
  final collection = frame['collection'];
  final fields = frame['fields'];
  if (collection is! String || fields is! Map<String, Object?>) return null;
  final eventName = fields['eventName'];
  final rawArgs = fields['args'];
  if (eventName is! String || rawArgs is! List<Object?>) return null;
  final args = ejsonDecode(rawArgs)! as List<Object?>;

  switch (collection) {
    case 'stream-room-messages':
      return _roomMessage(eventName, args);
    case 'stream-notify-room':
      return _notifyRoom(eventName, args);
    case 'stream-notify-user':
      return _notifyUser(eventName, args);
    case 'stream-notify-logged':
      return _notifyLogged(eventName, args);
    case 'stream-notify-all':
      return _notifyAll(eventName, args);
    case 'stream-apps':
      // Serwer wysyła jeden argument: listę `[klucz, argumenty]`.
      return switch (args) {
        [[final String key, ...], ...] => EventItem(AppsChanged(key)),
        _ => null,
      };
    case 'stream-user-presence':
      final uid = fields['uid'] ?? frame['id'];
      return uid is String ? _presence(uid, args) : null;
  }
  return null;
}

StreamItem? _roomMessage(String eventName, List<Object?> args) {
  if (args.isEmpty) return null;
  if (eventName == '__my_messages__' &&
      (args.length < 2 || _map(args[1])['roomParticipant'] != true)) {
    return null;
  }
  return EventItem(MessageChanged(Message.fromJson(_map(args.first))));
}

StreamItem? _notifyRoom(String eventName, List<Object?> args) {
  final (rid, event) = _split(eventName);
  switch (event) {
    case 'user-activity':
      final activities = args.length > 1 && args[1] is List<Object?>
          ? args[1]! as List<Object?>
          : const <Object?>[];
      final extras = args.length > 2
          ? _map(args[2])
          : const <String, Object?>{};
      return TypingItem(
        rid,
        args.first! as String,
        typing: activities.contains('user-typing'),
        threadId: extras['tmid'] as String?,
      );
    case 'deleteMessage':
      return EventItem(MessageDeleted(rid, _map(args.first)['_id']! as String));
    case 'videoconf':
      return switch (args) {
        [final String callId, ...] => EventItem(
          VideoConferenceChanged(rid, callId),
        ),
        _ => null,
      };
    case 'deleteMessageBulk':
      final query = _map(args.first);
      final ids = query['ids'];
      final ts = _map(query['ts']);
      final replace = query['replaceFileAttachmentsWith'];
      return EventItem(
        MessagesDeleted(
          query['rid'] as String? ?? rid,
          ids: ids is List<Object?>
              ? ids.whereType<String>().toList()
              : const [],
          filesOnly: query['filesOnly'] == true,
          replaceFilesWith: replace is Map<String, Object?>
              ? Attachment.fromJson(replace)
              : null,
          after: _date(ts[r'$gte'] ?? ts[r'$gt']),
          before: _date(ts[r'$lte'] ?? ts[r'$lt']),
          inclusive: ts.containsKey(r'$gte') || ts.containsKey(r'$lte'),
        ),
      );
  }
  return null;
}

StreamItem? _notifyUser(String eventName, List<Object?> args) {
  final (_, event) = _split(eventName);
  switch (event) {
    case 'subscriptions-changed':
      final data = _map(args[1]);
      if (args.first == 'removed') {
        return EventItem(
          SubscriptionRemoved(
            id: data['_id']! as String,
            rid: data['rid'] as String?,
          ),
        );
      }
      return EventItem(SubscriptionChanged(Subscription.fromJson(data)));
    case 'e2ekeyRequest':
      if (args case [final String rid, final String keyId, ...]
          when rid.isNotEmpty && keyId.isNotEmpty) {
        return EventItem(E2eKeyRequested(rid, keyId));
      }
      return null;
    case 'rooms-changed':
      final data = _map(args[1]);
      if (args.first == 'removed') {
        return EventItem(RoomRemoved(data['_id']! as String));
      }
      return EventItem(RoomChanged(Room.fromJson(data)));
    case 'notification':
      final data = _map(args.first);
      final payload = _map(data['payload']);
      final sender = payload['sender'];
      final message = _map(payload['message']);
      return EventItem(
        NotificationReceived(
          rid: payload['rid']! as String,
          title: data['title'] as String? ?? '',
          text: data['text'] as String? ?? '',
          // Serwer wysyła puste `_id` i `tmid` tam, gdzie ich nie ma (omnichannel).
          messageId: _text(payload['_id']),
          sender: sender is Map<String, Object?> && sender['_id'] is String
              ? UserRef.fromJson(sender)
              : null,
          threadId: _text(payload['tmid']),
          roomType: switch (payload['type']) {
            'c' => RoomType.channel,
            'p' => RoomType.privateGroup,
            'd' => RoomType.direct,
            'l' => RoomType.omnichannel,
            null => null,
            _ => RoomType.unknown,
          },
          messageText: message['msg'] as String?,
          messageType: _text(message['t']),
          audioNotificationValue: _text(payload['audioNotificationValue']),
        ),
      );
    case 'userData':
      final data = _map(args.first);
      if (data['type'] != 'updated') return null;
      final unset = data['unset'];
      return EventItem(
        OwnUserChanged({
          if (unset is Map<String, Object?>)
            for (final key in unset.keys) key: null,
          ..._map(data['diff']),
        }),
      );
    case 'force_logout':
      return const ForceLogoutItem();
    case 'message':
      return EventItem(EphemeralMessageReceived(_ephemeral(_map(args.first))));
    case 'uiInteraction':
      final interaction = UiKitServerInteraction.fromJson(args.first);
      return interaction == null
          ? null
          : EventItem(UiKitInteractionReceived(interaction));
    case 'video-conference':
      final data = args.isEmpty ? const <String, Object?>{} : _map(args.first);
      final params = _map(data['params']);
      final action = data['action'];
      final callId = params['callId'];
      final uid = params['uid'];
      final rid = params['rid'];
      if (action is! String ||
          callId is! String ||
          uid is! String ||
          rid is! String ||
          callId.isEmpty ||
          uid.isEmpty ||
          rid.isEmpty) {
        return null;
      }
      return EventItem(
        VideoConferenceSignal(
          action: action,
          callId: callId,
          uid: uid,
          rid: rid,
        ),
      );
  }
  return null;
}

/// Wiadomość efemeryczna z `<uid>/message`. Serwer dokłada `_id`, `ts` i nadawcę
/// `rocket.cat`; brakujące pola uzupełniamy tak samo, żeby nie gubić komunikatu.
Message _ephemeral(Map<String, Object?> data) => Message.fromJson({
  '_id': 'ephemeral-${DateTime.now().microsecondsSinceEpoch}',
  'ts': DateTime.now().toUtc().toIso8601String(),
  'u': const {'_id': 'rocket.cat', 'username': 'rocket.cat'},
  ...data,
});

StreamItem? _notifyLogged(String eventName, List<Object?> args) {
  if (args.isEmpty) return null;
  switch (eventName) {
    case 'updateAvatar':
      final data = _map(args.first);
      return EventItem(
        AvatarChanged(
          username: data['username'] as String?,
          rid: data['rid'] as String?,
          etag: data['etag'] as String?,
        ),
      );
    // Przy dodaniu serwer wysyła dwa zdarzenia; pierwsze nie ma `_id` (wtedy emoji jest null).
    case 'updateEmojiCustom':
      final data = _map(_map(args.first)['emojiData']);
      return EventItem(CustomEmojiChanged(CustomEmoji.fromJson(data)));
    case 'deleteEmojiCustom':
      final data = _map(_map(args.first)['emojiData']);
      return EventItem(
        CustomEmojiDeleted(
          id: data['_id']! as String,
          name: data['name'] as String?,
        ),
      );
    // `[clientAction, {_id, roles, _updatedAt, …}]`: pełny dokument uprawnienia.
    case 'permissions-changed':
      if (args.length < 2) return null;
      final permission = _map(args[1]);
      final id = _text(permission['_id']);
      final roles = permission['roles'];
      if (id == null) return null;
      if (args.first == 'removed') {
        return EventItem(PermissionChanged(id, null));
      }
      if (roles is! List<Object?>) return null;
      return EventItem(PermissionChanged(id, {...roles.whereType<String>()}));
    // `{type: added|removed|changed, _id: rola, u: {_id, …}, scope?: rid}`; `changed`
    // dotyczy samej roli (nazwa, opis), nie użytkownika.
    case 'roles-change':
      final data = _map(args.first);
      final role = _text(data['_id']);
      final userId = _text(_map(data['u'])['_id']);
      final added = switch (data['type']) {
        'added' => true,
        'removed' => false,
        _ => null,
      };
      if (role == null || userId == null || added == null) return null;
      return EventItem(
        UserRoleChanged(
          userId: userId,
          role: role,
          added: added,
          scope: _text(data['scope']),
        ),
      );
  }
  return null;
}

StreamItem? _notifyAll(String eventName, List<Object?> args) {
  if (eventName != 'public-settings-changed' || args.length < 2) return null;
  final setting = _map(args[1]);
  return EventItem(
    ServerSettingChanged(
      setting['_id']! as String,
      args.first == 'removed' ? null : setting['value'],
    ),
  );
}

StreamItem? _presence(String uid, List<Object?> args) {
  final data = args.first! as List<Object?>;
  final code = (data[1]! as num).toInt();
  final text = data.length > 2 ? data[2] as String? : null;
  return EventItem(
    PresenceChanged(
      uid,
      code >= 0 && code < UserPresence.values.length
          ? UserPresence.values[code]
          : UserPresence.offline,
      statusText: text == null || text.isEmpty ? null : text,
    ),
  );
}

(String, String) _split(String eventName) {
  final slash = eventName.indexOf('/');
  return slash < 0
      ? (eventName, '')
      : (eventName.substring(0, slash), eventName.substring(slash + 1));
}

Map<String, Object?> _map(Object? value) =>
    value is Map<String, Object?> ? value : const {};

DateTime? _date(Object? value) => value is DateTime ? value : null;

/// Niepusty tekst albo null.
String? _text(Object? value) =>
    value is String && value.isNotEmpty ? value : null;
