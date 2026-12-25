import 'package:flutchat/src/notifications/notification_decision.dart';
import 'package:flutchat/src/notifications/notification_models.dart';
import 'package:rc_core/rc_core.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Do kiedy (czas wiadomości z serwera) konto dostało już powiadomienia o wiadomościach
/// z czasu przerwy w połączeniu; przetrwa restart, więc nic się nie powtarza.
abstract interface class MissedMessagesMark {
  DateTime? read();
  void write(DateTime upTo);
}

/// [MissedMessagesMark] w ustawieniach urządzenia, osobno dla każdego konta.
final class PrefsMissedMessagesMark implements MissedMessagesMark {
  PrefsMissedMessagesMark(this._prefs, String accountKey)
    : _key = 'notifications.missedUpTo.$accountKey';

  final SharedPreferences _prefs;
  final String _key;

  @override
  DateTime? read() => switch (_prefs.getInt(_key)) {
    final ms? => DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true),
    null => null,
  };

  @override
  void write(DateTime upTo) =>
      _prefs.setInt(_key, upTo.millisecondsSinceEpoch).ignore();
}

/// Ostatnie wiadomości pokoi przed przerwą w połączeniu (id pokoju → czas).
typedef MissedBaseline = Map<String, DateTime?>;

MissedBaseline missedBaseline(List<RoomEntry> rooms) => {
  for (final room in rooms) room.rid: room.room?.lastMessage?.ts,
};

/// Najwięcej powiadomień o wiadomościach z jednej przerwy w połączeniu: po długiej przerwie
/// tylko najnowsze pokoje.
const missedMessagesLimit = 3;

/// Pokoje z wiadomością z czasu przerwy, o której serwer powiadomiłby na żywo (powiadomień
/// z tego czasu klient nie dostał): od najnowszej, najwyżej [limit], z pominięciem pokoi
/// z [skip]. Na pokój jedna, ostatnia wiadomość.
///
/// Wiadomość jest z przerwy, gdy jest nowsza niż w [baseline] i niż [notifiedUpTo]. Pokój,
/// którego nie było w [baseline], liczy się tylko przy niepustym [baseline] (pierwsza
/// synchronizacja nowego konta to nie przerwa). Jak serwer (`sendNotificationsOnMessage`):
/// bez własnych, bez przeczytanych w międzyczasie (także na innym urządzeniu), poziom
/// powiadomień pokoju albo konta „nic” pomija, „wzmianki” wymaga rozmowy bezpośredniej albo
/// wzmianki, a odpowiedź w wątku (bez pokazania na kanale) wzmianki.
List<(RoomEntry, Message)> missedMessages({
  required List<RoomEntry> rooms,
  required MissedBaseline baseline,
  required String ownUserId,
  required UserPreferences preferences,
  DateTime? notifiedUpTo,
  Set<String> skip = const {},
  int limit = missedMessagesLimit,
}) {
  final out = <(RoomEntry, Message)>[];
  for (final room in rooms) {
    final last = room.room?.lastMessage;
    if (last == null || skip.contains(room.rid)) continue;
    if (!baseline.containsKey(room.rid) && baseline.isEmpty) continue;
    final before = baseline[room.rid];
    if (before != null && !last.ts.isAfter(before)) continue;
    if (notifiedUpTo != null && !last.ts.isAfter(notifiedUpTo)) continue;
    if (_worthNotifying(room, last, ownUserId, preferences)) {
      out.add((room, last));
    }
  }
  out.sort((a, b) => b.$2.ts.compareTo(a.$2.ts));
  return out.take(limit).toList();
}

bool _worthNotifying(
  RoomEntry room,
  Message last,
  String ownUserId,
  UserPreferences preferences,
) {
  final s = room.subscription;
  if (last.author.id == ownUserId || last.isSystem) return false;
  if (s.isInvite || !(s.alert || s.unread > 0)) return false;
  final mentioned =
      s.userMentions > 0 ||
      s.groupMentions > 0 ||
      last.mentions.any(
        (m) => m.id == ownUserId || m.id == 'all' || m.id == 'here',
      );
  final threadOnly = last.threadId != null && !last.showInChannel;
  if (threadOnly && !mentioned) return false;
  return switch (desktopLevel(s, preferences)) {
    NotificationLevel.nothing => false,
    NotificationLevel.mentions => room.type == RoomType.direct || mentioned,
    NotificationLevel.all || NotificationLevel.byDefault => true,
  };
}

/// Powiadomienie o wiadomości [last] z pokoju [room], jak od serwera: tytuł to pokój
/// (kanał i grupa z „#”), a w pokojach (nie w rozmowie bezpośredniej) treść poprzedza nadawca.
IncomingNotification missedNotification(
  RoomEntry room,
  Message last, {
  required String ownUserId,
}) {
  var text = last.text;
  if (text.trim().isEmpty) {
    text = last.attachments.map((a) => a.title).nonNulls.firstOrNull ?? '';
  }
  final sender = last.author.username;
  if (room.type != RoomType.direct && sender != null && sender.isNotEmpty) {
    text = '$sender: $text';
  }
  final name = room.title(useRealName: false);
  return IncomingNotification(
    rid: room.rid,
    title: switch (room.type) {
      // Serwer na żywo daje kanałom i grupom tytuł „#nazwa”.
      RoomType.channel || RoomType.privateGroup => '#$name',
      _ => name,
    },
    text: text,
    messageId: last.id,
    senderId: last.author.id,
    senderUsername: sender,
    threadId: last.threadId,
    showInChannel: last.threadId == null ? false : last.showInChannel,
    mentionsMe:
        room.subscription.userMentions > 0 ||
        room.subscription.groupMentions > 0 ||
        last.mentions.any(
          (m) => m.id == ownUserId || m.id == 'all' || m.id == 'here',
        ),
    roomType: room.type,
  );
}
