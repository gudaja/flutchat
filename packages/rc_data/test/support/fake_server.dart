import 'dart:async';

import 'package:rc_core/rc_core.dart';

import 'fake_realtime.dart';

const testMe = Me(id: 'me', username: 'ja', name: 'Ja');
const other = UserRef(id: 'other', username: 'inny', name: 'Inny');
final meRef = UserRef(
  id: testMe.id,
  username: testMe.username,
  name: testMe.name,
);

Session testSession() => Session(
  baseUrl: Uri.parse('https://chat.example'),
  userId: testMe.id,
  authToken: 'token',
  me: testMe,
);

/// Błąd wstrzyknięty w wywołanie: przed wykonaniem operacji albo po niej.
typedef InjectedFailure = ({RcException error, bool afterApply});

DateTime ms(int value) =>
    DateTime.fromMillisecondsSinceEpoch(value, isUtc: true);

/// Serwer Rocket.Chat w pamięci, wierny tam, gdzie to ważne dla synchronizacji:
/// czasy z własnego zegara (mogą się powtarzać), ostry kursor `$gt` w zmianach
/// i usunięciach, kosz z `_deletedAt`, delta list z `updatedSince`, odmowa powtórzonego id.
class FakeServer implements RcRestApi {
  FakeServer({this.realtime});

  FakeRealtime? realtime;

  /// Zegar serwera w ms. [tick] przesuwa go o [step] (zero daje identyczne czasy).
  int clock = 1000000;
  int step = 1;

  DateTime tick() => ms(clock += step);

  /// Czas kolejnej zmiany tego samego dokumentu: zawsze późniejszy niż poprzednia wersja.
  /// Różne dokumenty mogą mieć identyczny czas.
  DateTime tickAfter(DateTime? previous) {
    final now = tick();
    if (previous != null && !now.isAfter(previous)) {
      return previous.add(const Duration(milliseconds: 1));
    }
    return now;
  }

  final messages = <String, Message>{};
  final trash = <String, ({String rid, DateTime deletedAt})>{};
  final subs = <String, Subscription>{};
  final removedSubs = <String, DateTime>{};
  final roomStore = <String, Room>{};
  final removedRooms = <String, DateTime>{};

  /// Dziennik wywołań: nazwa metody i najważniejsze argumenty.
  final calls = <String>[];

  /// Błędy do rzucenia przy kolejnych wywołaniach danej metody.
  final failures = <String, List<InjectedFailure>>{};

  /// Wywołania danej metody czekają na zakończenie tej przyszłości przed wykonaniem operacji.
  final gates = <String, Future<void>>{};

  /// Jak [gates], ale po wykonaniu operacji, przed odpowiedzią.
  final responseGates = <String, Future<void>>{};

  /// Błąd przy n-tym (od 1) wywołaniu metody.
  final failAt = <String, Map<int, RcException>>{};

  /// Wywoływane w trakcie każdego żądania, np. żeby coś zmienić na serwerze „w międzyczasie”.
  void Function(String method)? during;

  int _seq = 0;

  void fail(String method, RcException error, {bool afterApply = false}) =>
      (failures[method] ??= []).add((error: error, afterApply: afterApply));

  int count(String method) =>
      calls.where((c) => c == method || c.startsWith('$method ')).length;

  Future<T> _call<T>(String method, String args, T Function() action) async {
    calls.add(args.isEmpty ? method : '$method $args');
    final number = count(method);
    await Future<void>.delayed(Duration.zero);
    final gate = gates[method];
    if (gate != null) {
      await gate;
    }
    during?.call(method);
    final queue = failures[method];
    final failure = queue == null || queue.isEmpty ? null : queue.removeAt(0);
    if (failure != null && !failure.afterApply) {
      throw failure.error;
    }
    if (failAt[method]?[number] case final RcException error) {
      throw error;
    }
    final result = action();
    await Future<void>.delayed(Duration.zero);
    final responseGate = responseGates[method];
    if (responseGate != null) {
      await responseGate;
    }
    if (failure != null) {
      throw failure.error;
    }
    return result;
  }

  // --- Operacje serwera (także „innych użytkowników”) ---

  void _emit(RealtimeEvent event) => realtime?.serverEvent(event);

  Room addRoom(String rid, {RoomType type = RoomType.channel, String? name}) {
    final now = tick();
    final room = Room(id: rid, type: type, name: name ?? rid, updatedAt: now);
    roomStore[rid] = room;
    removedRooms.remove(rid);
    _emit(RoomChanged(room));
    final sub = Subscription(
      id: 'sub-$rid',
      rid: rid,
      type: type,
      name: name ?? rid,
      joinedAt: now,
      updatedAt: now,
    );
    subs[sub.id] = sub;
    removedSubs.remove(sub.id);
    _emit(SubscriptionChanged(sub));
    return room;
  }

  void updateSubscription(
    String rid,
    Subscription Function(Subscription) change,
  ) {
    final sub = subs.values.firstWhere((s) => s.rid == rid);
    final updated = change(sub).copyWith(updatedAt: tickAfter(sub.updatedAt));
    subs[sub.id] = updated;
    _emit(SubscriptionChanged(updated));
  }

  /// Usuwa użytkownika z pokoju (jak `groups.kick`): pokój zostaje na serwerze.
  void kick(String rid) {
    final sub = subs.values.firstWhere((s) => s.rid == rid);
    subs.remove(sub.id);
    removedSubs[sub.id] = tick();
    _emit(SubscriptionRemoved(id: sub.id, rid: rid));
  }

  Message post(
    String rid,
    String text, {
    UserRef? author,
    String? id,
    String? threadId,
    bool showInChannel = false,
  }) {
    final now = tick();
    final message = Message(
      id: id ?? 'm${(++_seq).toString().padLeft(5, '0')}',
      rid: rid,
      text: text,
      ts: now,
      updatedAt: now,
      author: author ?? other,
      threadId: threadId,
      showInChannel: showInChannel,
    );
    messages[message.id] = message;
    _touchRoom(rid, now);
    _emit(MessageChanged(message));
    return message;
  }

  void _touchRoom(String rid, DateTime now) {
    final room = roomStore[rid];
    if (room != null) {
      roomStore[rid] = room.copyWith(
        lastMessageAt: now,
        updatedAt: tickAfter(room.updatedAt),
      );
      _emit(RoomChanged(roomStore[rid]!));
    }
  }

  Message edit(String id, String text) {
    final now = tickAfter(messages[id]!.updatedAt);
    final message = messages[id]!.copyWith(
      text: text,
      updatedAt: now,
      editedAt: now,
    );
    messages[id] = message;
    _emit(MessageChanged(message));
    return message;
  }

  Message toggleReactionOnServer(String id, String emoji, String username) {
    final message = messages[id]!;
    final reactions = {...message.reactions};
    final users = [...?reactions[emoji]?.usernames];
    if (!users.remove(username)) {
      users.add(username);
    }
    if (users.isEmpty) {
      reactions.remove(emoji);
    } else {
      reactions[emoji] = Reaction(usernames: users);
    }
    final updated = message.copyWith(
      reactions: reactions,
      updatedAt: tickAfter(message.updatedAt),
    );
    messages[id] = updated;
    _emit(MessageChanged(updated));
    return updated;
  }

  void remove(String id) {
    final message = messages.remove(id)!;
    trash[id] = (rid: message.rid, deletedAt: tick());
    _emit(MessageDeleted(message.rid, id));
  }

  /// Usunięcie wielu wiadomości naraz. Bez [withIds] zdarzenie podaje tylko kryteria.
  /// [sameTime]: jeden `_deletedAt` dla wszystkich, jak `rooms.cleanHistory`.
  void removeMany(
    String rid,
    List<String> ids, {
    bool withIds = true,
    bool sameTime = false,
  }) {
    final now = sameTime ? tick() : null;
    for (final id in ids) {
      messages.remove(id);
      trash[id] = (rid: rid, deletedAt: now ?? tick());
    }
    _emit(MessagesDeleted(rid, ids: withIds ? ids : const []));
  }

  List<Message> roomMessages(String rid) =>
      messages.values.where((m) => m.rid == rid).toList();

  // --- RcRestApi ---

  @override
  Session get session => testSession();

  @override
  Future<Me> me() async => testMe;

  @override
  Future<void> logout() async {}

  @override
  Future<Delta<Subscription>> subscriptions({DateTime? updatedSince}) => _call(
    'subscriptions',
    updatedSince?.millisecondsSinceEpoch.toString() ?? '',
    () {
      if (updatedSince == null) {
        return (updated: subs.values.toList(), removedIds: <String>[]);
      }
      return (
        updated: subs.values
            .where((s) => s.updatedAt!.isAfter(updatedSince))
            .toList(),
        removedIds: [
          for (final MapEntry(:key, :value) in removedSubs.entries)
            if (value.isAfter(updatedSince)) key,
        ],
      );
    },
  );

  @override
  Future<Delta<Room>> rooms({DateTime? updatedSince}) =>
      _call('rooms', updatedSince?.millisecondsSinceEpoch.toString() ?? '', () {
        final mine = {for (final s in subs.values) s.rid};
        final visible = roomStore.values.where((r) => mine.contains(r.id));
        if (updatedSince == null) {
          return (updated: visible.toList(), removedIds: <String>[]);
        }
        return (
          updated: visible
              .where((r) => r.updatedAt!.isAfter(updatedSince))
              .toList(),
          removedIds: [
            for (final MapEntry(:key, :value) in removedRooms.entries)
              if (value.isAfter(updatedSince)) key,
          ],
        );
      });

  @override
  Future<Room> room(String rid) => _call('room', rid, () => roomStore[rid]!);

  static int _byTsDesc(Message a, Message b) {
    final byTs = b.ts.compareTo(a.ts);
    return byTs != 0 ? byTs : b.id.compareTo(a.id);
  }

  /// Kursor starszej strony to `ts|id` najstarszej wiadomości. Następna strona zaczyna się od niej
  /// włącznie: kursor nie gubi wiadomości o identycznym czasie, ale powtarza jedną już pobraną.
  @override
  Future<HistoryPage> history(
    String rid, {
    int count = 50,
    String? older,
    String? newer,
    String? aroundId,
  }) => _call('history', '$rid ${older ?? ''}'.trim(), () {
    var list = roomMessages(rid)..sort(_byTsDesc);
    if (older != null) {
      final [tsText, id] = older.split('|');
      final ts = int.parse(tsText);
      list = list.where((m) {
        final t = m.ts.millisecondsSinceEpoch;
        return t < ts || (t == ts && m.id.compareTo(id) <= 0);
      }).toList();
    }
    final page = list.take(count.clamp(1, maxPageSize)).toList();
    final hasMore = list.length > page.length;
    final last = page.lastOrNull;
    return (
      messages: page,
      older: hasMore && last != null
          ? '${last.ts.millisecondsSinceEpoch}|${last.id}'
          : null,
      newer: null,
    );
  });

  /// Górny limit `count` na serwerze, jak w `DioRestApi`.
  static const maxPageSize = 100;

  /// Jak `DioRestApi` na serwerze: `$gt` po ms, rosnąco, najwyżej [maxPageSize] na stronę.
  /// `next` to czas ostatniego elementu strony minus 1 ms (kolejna strona powtarza granicę);
  /// gdy cała strona ma jeden czas tuż za kursorem, wychodzi równy kursorowi.
  static String? _next(List<int> times, int total, int pageLength) =>
      total > pageLength ? '${times.last - 1}' : null;

  @override
  Future<MessageChangesPage> updatedMessages(
    String rid, {
    required String cursor,
    int count = 100,
  }) => _call('updatedMessages', '$rid $cursor', () {
    final from = int.parse(cursor);
    final list =
        roomMessages(rid)
            .where((m) => m.updatedAt!.millisecondsSinceEpoch > from)
            .toList()
          ..sort((a, b) {
            final byTime = a.updatedAt!.compareTo(b.updatedAt!);
            return byTime != 0 ? byTime : a.id.compareTo(b.id);
          });
    final page = list.take(count.clamp(1, maxPageSize)).toList();
    return (
      updated: page,
      deleted: const <({String id, DateTime deletedAt})>[],
      next: _next(
        [for (final m in page) m.updatedAt!.millisecondsSinceEpoch],
        list.length,
        page.length,
      ),
    );
  });

  @override
  Future<MessageChangesPage> deletedMessages(
    String rid, {
    required String cursor,
    int count = 100,
  }) => _call('deletedMessages', '$rid $cursor', () {
    final from = int.parse(cursor);
    final list =
        [
          for (final MapEntry(:key, :value) in trash.entries)
            if (value.rid == rid &&
                value.deletedAt.millisecondsSinceEpoch > from)
              (id: key, deletedAt: value.deletedAt),
        ]..sort((a, b) {
          final byTime = a.deletedAt.compareTo(b.deletedAt);
          return byTime != 0 ? byTime : a.id.compareTo(b.id);
        });
    final page = list.take(count.clamp(1, maxPageSize)).toList();
    return (
      updated: const <Message>[],
      deleted: page,
      next: _next(
        [for (final d in page) d.deletedAt.millisecondsSinceEpoch],
        list.length,
        page.length,
      ),
    );
  });

  @override
  Future<Message?> message(String id) =>
      _call('message', id, () => messages[id]);

  @override
  Future<Message> sendMessage({
    required String id,
    required String rid,
    required String text,
    String? threadId,
    bool showInChannel = false,
  }) => _call('sendMessage', '$rid $text', () {
    if (messages.containsKey(id) || trash.containsKey(id)) {
      throw const RcApiException(
        "Cannot read properties of undefined (reading 'u')",
        statusCode: 400,
      );
    }
    return post(
      rid,
      text,
      author: meRef,
      id: id,
      threadId: threadId,
      showInChannel: showInChannel,
    );
  });

  @override
  Future<Message> updateMessage({
    required String rid,
    required String id,
    required String text,
  }) => _call('updateMessage', id, () {
    if (!messages.containsKey(id)) {
      throw RcApiException('No message found with the id of "$id".');
    }
    return edit(id, text);
  });

  @override
  Future<void> deleteMessage({required String rid, required String id}) =>
      _call('deleteMessage', id, () {
        if (!messages.containsKey(id)) {
          throw RcApiException('No message found with the id of "$id".');
        }
        remove(id);
      });

  @override
  Future<void> react({
    required String id,
    required String emoji,
    required bool add,
  }) => _call('react', '$id $emoji $add', () {
    final message = messages[id];
    if (message == null) {
      throw RcApiException('No message found with the id of "$id".');
    }
    final has =
        message.reactions[emoji]?.usernames.contains(testMe.username) ?? false;
    if (has != add) {
      toggleReactionOnServer(id, emoji, testMe.username);
    }
  });

  @override
  Future<void> markRead(String rid, {bool includeThreads = false}) =>
      _call('markRead', rid, () {
        updateSubscription(
          rid,
          (s) => s.copyWith(alert: false, unread: 0, userMentions: 0),
        );
      });

  @override
  Future<void> markUnread(String rid) => _call('markUnread', rid, () {
    updateSubscription(rid, (s) => s.copyWith(alert: true));
  });

  @override
  Future<void> setFavorite(String rid, {required bool favorite}) =>
      _call('setFavorite', rid, () {
        updateSubscription(rid, (s) => s.copyWith(favorite: favorite));
      });

  @override
  Future<void> hideRoom(String rid) => _call('hideRoom', rid, () {
    updateSubscription(rid, (s) => s.copyWith(open: false));
  });

  @override
  Future<Room> createDirectMessage(List<String> usernames) =>
      _call('createDirectMessage', usernames.join(','), () {
        final rid = 'dm-${usernames.join('-')}';
        return roomStore[rid] ?? addRoom(rid, type: RoomType.direct);
      });

  @override
  Future<({List<UserRef> users, List<Room> rooms})> spotlight(String query) =>
      throw UnimplementedError();

  @override
  Future<Map<String, Set<String>>> permissions() => throw UnimplementedError();

  @override
  Future<ServerLicense> license() => throw UnimplementedError();

  @override
  Future<Map<String, UserPresence>> presence(Set<String> userIds) =>
      throw UnimplementedError();

  @override
  Future<void> setStatus(UserPresence status, {String? text}) =>
      throw UnimplementedError();

  @override
  Future<void> setPreferences(Json preferences) => throw UnimplementedError();

  // --- Pliki i emoji (f3-pliki) ---

  /// Własne emoji serwera z czasem zmiany i kosz z czasem usunięcia (porównanie ostre `$gt`).
  final emojis = <String, CustomEmoji>{};
  final emojiTrash = <String, DateTime>{};

  /// Dodaje albo zmienia emoji „w panelu administratora”. Bez zdarzenia na żywo.
  CustomEmoji putEmoji(
    String id,
    String name, {
    List<String> aliases = const [],
  }) {
    final emoji = CustomEmoji(
      id: id,
      name: name,
      aliases: aliases,
      extension: 'png',
      etag: 'e${clock + step}',
      updatedAt: tickAfter(emojis[id]?.updatedAt),
    );
    emojis[id] = emoji;
    emojiTrash.remove(id);
    return emoji;
  }

  void deleteEmoji(String id) {
    if (emojis.remove(id) != null) emojiTrash[id] = tick();
  }

  /// Zapytania o emoji (argument: `updatedSince` w ms albo pusty). Osobno od [calls], żeby
  /// testy synchronizacji wiadomości nie zależały od emoji; bez [during], żeby nie zmieniać
  /// przebiegu testów losowych. Błędy z [fail] i blokady z [gates] działają jak gdzie indziej.
  final emojiCalls = <String>[];

  @override
  Future<CustomEmojiChanges> customEmojis({DateTime? updatedSince}) async {
    emojiCalls.add(updatedSince?.millisecondsSinceEpoch.toString() ?? '');
    await Future<void>.delayed(Duration.zero);
    final gate = gates['customEmojis'];
    if (gate != null) await gate;
    final queue = failures['customEmojis'];
    if (queue != null && queue.isNotEmpty) throw queue.removeAt(0).error;
    final updated = [
      for (final emoji in emojis.values)
        if (updatedSince == null || emoji.updatedAt!.isAfter(updatedSince))
          emoji,
    ];
    final removed = [
      if (updatedSince != null)
        for (final MapEntry(:key, :value) in emojiTrash.entries)
          if (value.isAfter(updatedSince)) (id: key, at: value),
    ];
    DateTime? latest;
    for (final date in [
      ...updated.map((e) => e.updatedAt!),
      ...removed.map((r) => r.at),
    ]) {
      if (latest == null || date.isAfter(latest)) latest = date;
    }
    return (
      updated: updated,
      removedIds: [for (final r in removed) r.id],
      latest: latest,
    );
  }

  @override
  Future<UploadedFile> uploadMedia(
    String rid, {
    required String fileName,
    required int length,
    required Stream<List<int>> Function() read,
    String? mimeType,
    void Function(int sent, int total)? onProgress,
    RcCancelToken? cancel,
  }) => throw UnimplementedError();

  @override
  Future<Message> confirmMedia(
    String rid,
    String fileId, {
    String? text,
    String? description,
    String? threadId,
    String? fileName,
  }) => throw UnimplementedError();
}
