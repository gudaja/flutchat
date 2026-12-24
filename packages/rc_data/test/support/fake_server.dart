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
  final trash =
      <String, ({String rid, DateTime deletedAt, String? threadId})>{};
  final subs = <String, Subscription>{};
  final removedSubs = <String, DateTime>{};
  final roomStore = <String, Room>{};
  final removedRooms = <String, DateTime>{};

  /// Zalogowany użytkownik z `/me` (preferencje, status).
  Me meValue = testMe;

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

  Room addRoom(
    String rid, {
    RoomType type = RoomType.channel,
    String? name,
    bool encrypted = false,
  }) {
    final now = tick();
    final room = Room(
      id: rid,
      type: type,
      name: name ?? rid,
      updatedAt: now,
      encrypted: encrypted,
      e2eKeyId: encrypted ? 'k1' : null,
    );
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

  /// Usuwa pokój z serwera (`rooms.delete`, także usunięcie zespołu): najpierw subskrypcje,
  /// potem wiadomości i pokój, jak `deleteRoom` serwera 9.1.2. Bez [roomEvent] zdarzenie
  /// usunięcia pokoju nie dociera (użytkownik nie należał już do pokoju).
  void deleteRoom(String rid, {bool roomEvent = true}) {
    for (final sub in subs.values.where((s) => s.rid == rid).toList()) {
      subs.remove(sub.id);
      removedSubs[sub.id] = tick();
      _emit(SubscriptionRemoved(id: sub.id, rid: rid));
    }
    messages.removeWhere((_, m) => m.rid == rid);
    roomStore.remove(rid);
    removedRooms[rid] = tick();
    if (roomEvent) _emit(RoomRemoved(rid));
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
    if (threadId != null) {
      _touchParent(threadId, now, message.author.id);
    }
    _emit(MessageChanged(message));
    return message;
  }

  /// Jak serwer: odpowiedź zmienia rodzica (`tcount`, `tlm`, `replies`) i zdarzenie rodzica
  /// przychodzi przed zdarzeniem odpowiedzi.
  void _touchParent(String threadId, DateTime now, String authorId) {
    final parent = messages[threadId];
    if (parent == null) {
      return;
    }
    final updated = parent.copyWith(
      threadCount: _replyCount(threadId),
      threadLastReplyAt: now,
      threadParticipants: {...parent.threadParticipants, authorId}.toList(),
      updatedAt: tickAfter(parent.updatedAt),
    );
    messages[threadId] = updated;
    _emit(MessageChanged(updated));
  }

  int _replyCount(String threadId) =>
      messages.values.where((m) => m.threadId == threadId).length;

  void _touchRoom(String rid, DateTime now) {
    final room = roomStore[rid];
    if (room != null) {
      final last = messages.values
          .where((m) => m.rid == rid && m.ts == now)
          .lastOrNull;
      roomStore[rid] = room.copyWith(
        lastMessageAt: now,
        updatedAt: tickAfter(room.updatedAt),
        lastMessage: last ?? room.lastMessage,
      );
      _emit(RoomChanged(roomStore[rid]!));
    }
  }

  /// Zmienia pola pokoju (np. szyfrowanie) jak `rooms.saveRoomSettings`.
  Room changeRoom(String rid, Room Function(Room) change) {
    final room = roomStore[rid]!;
    final updated = change(room).copyWith(updatedAt: tickAfter(room.updatedAt));
    roomStore[rid] = updated;
    _emit(RoomChanged(updated));
    return updated;
  }

  /// Wiadomość szyfrowana E2EE: `t: e2e`, pusty `msg`, szyfrogram w `content`.
  Message postEncrypted(
    String rid,
    Json content, {
    UserRef? author,
    String? id,
    String? threadId,
    bool showInChannel = false,
  }) {
    final now = tick();
    final message = Message(
      id: id ?? 'm${(++_seq).toString().padLeft(5, '0')}',
      rid: rid,
      ts: now,
      updatedAt: now,
      author: author ?? other,
      systemType: 'e2e',
      e2eContent: content,
      threadId: threadId,
      showInChannel: showInChannel,
    );
    messages[message.id] = message;
    _touchRoom(rid, now);
    if (threadId != null) {
      _touchParent(threadId, now, message.author.id);
    }
    _emit(MessageChanged(message));
    return message;
  }

  /// Edycja wiadomości szyfrowanej: nowy szyfrogram.
  Message editEncrypted(String id, Json content) {
    final now = tickAfter(messages[id]!.updatedAt);
    final message = messages[id]!.copyWith(
      e2eContent: content,
      updatedAt: now,
      editedAt: now,
    );
    messages[id] = message;
    _emit(MessageChanged(message));
    return message;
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

  /// Usunięcie jak na serwerze: rodzic wątku z odpowiedziami zostaje jako `t: rm` bez treści
  /// (zdarzenie zmiany), odpowiedź zmniejsza `tcount` rodzica.
  void remove(String id) {
    final existing = messages[id]!;
    if (_replyCount(id) > 0) {
      final removed = existing.copyWith(
        text: '',
        systemType: 'rm',
        updatedAt: tickAfter(existing.updatedAt),
      );
      messages[id] = removed;
      _emit(MessageChanged(removed));
      return;
    }
    final message = messages.remove(id)!;
    trash[id] = (
      rid: message.rid,
      deletedAt: tick(),
      threadId: message.threadId,
    );
    _emit(MessageDeleted(message.rid, id));
    _countChanged(message.rid);
    final threadId = message.threadId;
    final parent = threadId == null ? null : messages[threadId];
    if (threadId != null && parent != null) {
      final updated = parent.copyWith(
        threadCount: _replyCount(threadId),
        updatedAt: tickAfter(parent.updatedAt),
      );
      messages[threadId] = updated;
      _emit(MessageChanged(updated));
    }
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
      final message = messages.remove(id);
      trash[id] = (
        rid: rid,
        deletedAt: now ?? tick(),
        threadId: message?.threadId,
      );
    }
    _emit(MessagesDeleted(rid, ids: withIds ? ids : const []));
    _countChanged(rid);
  }

  /// Jak serwer 9.1: usunięcie wiadomości zmienia licznik `msgs`, więc i `_updatedAt` pokoju
  /// (edycja i reakcja starszej wiadomości pokoju nie zmieniają).
  void _countChanged(String rid) {
    final room = roomStore[rid];
    if (room == null) return;
    // Czas usunięcia, bez przesuwania zegara atrapy.
    roomStore[rid] = room.copyWith(updatedAt: ms(clock));
    _emit(RoomChanged(roomStore[rid]!));
  }

  /// Czyszczenie jak zadanie polityki przechowywania serwera 9.1.2 (`cronPruneMessages`):
  /// usuwa wiadomości pokoju o `ts` nie późniejszym niż [before] (bez [keep]) i wysyła
  /// `deleteMessageBulk` z kryteriami od roku 1. Z [filesOnly] wiadomości zostają, a pliki
  /// zastępuje załącznik „plik usunięty” (bez zmiany `_updatedAt`, jak na serwerze).
  List<String> prune(
    String rid, {
    required DateTime before,
    bool filesOnly = false,
    bool Function(Message m)? keep,
  }) {
    final ids = [
      for (final m in roomMessages(rid))
        if (!m.ts.isAfter(before) && !(keep?.call(m) ?? false)) m.id,
    ];
    const replacement = Attachment(
      type: 'removed-file',
      color: '#fd745e',
      text: '_Plik usunięty przez politykę przechowywania_',
    );
    final now = tick();
    for (final id in ids) {
      if (filesOnly) {
        final m = messages[id]!;
        messages[id] = m.copyWith(
          files: const [],
          attachments: [
            for (final a in m.attachments)
              if (a.type == 'file') replacement else a,
          ],
        );
      } else {
        final m = messages.remove(id)!;
        trash[id] = (rid: rid, deletedAt: now, threadId: m.threadId);
      }
    }
    _emit(
      MessagesDeleted(
        rid,
        ids: ids,
        filesOnly: filesOnly,
        replaceFilesWith: filesOnly ? replacement : null,
        after: DateTime.utc(1),
        before: before,
        inclusive: true,
      ),
    );
    return ids;
  }

  List<Message> roomMessages(String rid) =>
      messages.values.where((m) => m.rid == rid).toList();

  // --- RcRestApi ---

  @override
  Session get session => testSession();

  /// Poza dziennikiem [calls] (pobierają je preferencje po każdym połączeniu, co nie
  /// dotyczy testów synchronizacji); [meError] udaje błąd.
  @override
  Future<Me> me() async {
    meCalls++;
    await Future<void>.delayed(Duration.zero);
    if (meError case final RcException error) throw error;
    final value = meValue;
    if (meGate case final Future<void> gate) await gate;
    return value;
  }

  int meCalls = 0;
  RcException? meError;

  /// Wstrzymuje odpowiedź `/me`; odpowiedź ma stan z chwili odczytu, czyli sprzed bramki.
  Future<void>? meGate;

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

  /// Jak `rooms.info` 9.1.2: pokoju nie ma, to 400 `error-room-not-found`.
  @override
  Future<Room> room(String rid) => _call('room', rid, () {
    final room = roomStore[rid];
    if (room == null) {
      throw const RcApiException(
        'room not found',
        code: RoomErrorCodes.notFound,
        statusCode: 400,
      );
    }
    return room;
  });

  static int _byTsDesc(Message a, Message b) {
    final byTs = b.ts.compareTo(a.ts);
    return byTs != 0 ? byTs : b.id.compareTo(a.id);
  }

  /// Oś pokoju jak `rooms.history?showThreadMessages=false`: bez odpowiedzi poza kanałem.
  List<Message> timelineMessages(String rid) => [
    for (final m in roomMessages(rid))
      if (m.threadId == null || m.showInChannel) m,
  ];

  static String _cursor(Message m) => '${m.ts.millisecondsSinceEpoch}|${m.id}';

  /// -1, 0 albo 1: położenie [m] względem kursora `ts|id` w porządku osi (od najstarszej).
  static int _compareToCursor(Message m, String cursor) {
    final [tsText, id] = cursor.split('|');
    final byTs = m.ts.millisecondsSinceEpoch.compareTo(int.parse(tsText));
    return byTs != 0 ? byTs : m.id.compareTo(id);
  }

  /// Kursor starszej strony to `ts|id` najstarszej wiadomości, nowszej: najnowszej. Następna
  /// strona zaczyna się od niej włącznie: kursor nie gubi wiadomości o identycznym czasie, ale
  /// powtarza jedną już pobraną. `aroundId`: połowa strony nowszych, wiadomość i starsze;
  /// nieznana wiadomość to błąd jak 404 serwera. Odpowiedź w wątku poza kanałem jest na
  /// stronie `aroundId`, choć zwykle jej nie ma (jak na serwerze).
  @override
  Future<HistoryPage> history(
    String rid, {
    int count = 50,
    String? older,
    String? newer,
    String? aroundId,
  }) => _call(
    'history',
    '$rid ${older ?? ''}${newer == null ? '' : 'newer $newer'}'
            '${aroundId == null ? '' : 'around $aroundId'}'
        .trim(),
    () {
      final size = count.clamp(1, maxPageSize);
      final target = aroundId == null ? null : messages[aroundId];
      if (aroundId != null && (target == null || target.rid != rid)) {
        throw const RcApiException('Message not found', statusCode: 404);
      }
      final all = [
        ...timelineMessages(rid),
        if (target != null && target.threadId != null && !target.showInChannel)
          target,
      ]..sort(_byTsDesc);
      if (target != null) {
        final index = all.indexOf(target);
        final newerCount = size ~/ 2;
        final start = (index - newerCount).clamp(0, all.length);
        final page = all.skip(start).take(size).toList();
        final end = start + page.length;
        return (
          messages: page,
          older: end < all.length ? _cursor(page.last) : null,
          newer: start > 0 ? _cursor(page.first) : null,
        );
      }
      if (newer != null) {
        final after = all.reversed
            .where((m) => _compareToCursor(m, newer) >= 0)
            .toList();
        final page = after.take(size).toList();
        return (
          messages: page.reversed.toList(),
          older: page.isEmpty ? null : _cursor(page.first),
          newer: after.length > page.length ? _cursor(page.last) : null,
        );
      }
      var list = all;
      if (older != null) {
        list = list.where((m) => _compareToCursor(m, older) <= 0).toList();
      }
      final page = list.take(size).toList();
      final hasMore = list.length > page.length;
      final last = page.lastOrNull;
      return (
        messages: page,
        older: hasMore && last != null ? _cursor(last) : null,
        newer: null,
      );
    },
  );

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
  Future<({List<UserRef> users, List<Room> rooms})> spotlight(
    String query, {
    RcCancelToken? cancel,
  }) => throw UnimplementedError();

  @override
  Future<Map<String, Set<String>>> permissions() => throw UnimplementedError();

  @override
  Future<ServerLicense> license() => throw UnimplementedError();

  @override
  Future<Map<String, UserPresence>> presence(Set<String> userIds) =>
      throw UnimplementedError();

  /// Jak serwer: zmiana idzie zdarzeniem `userData` ([OwnUserChanged]).
  @override
  Future<void> setStatus(UserPresence status, {String? text}) =>
      _call('setStatus', '${status.name} ${text ?? ''}'.trim(), () {
        meValue = meValue.copyWith(
          status: status,
          statusText: text ?? meValue.statusText,
        );
        _emit(OwnUserChanged({'status': status.name, 'statusText': ?text}));
      });

  /// Jak serwer: zapis kluczy bez sprawdzania wartości, zdarzenie z kluczami z kropkami.
  @override
  Future<void> setPreferences(Json preferences) =>
      _call('setPreferences', preferences.keys.join(','), () {
        meValue = meValue.copyWith(
          settings: {
            ...meValue.settings,
            'preferences': {...meValue.preferences, ...preferences},
          },
        );
        _emit(
          OwnUserChanged({
            for (final MapEntry(:key, :value) in preferences.entries)
              'settings.preferences.$key': value,
          }),
        );
      });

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

  // --- Wątki, dyskusje i operacje na wiadomościach ---

  List<Message> threadReplies(String threadId) =>
      messages.values.where((m) => m.threadId == threadId).toList()
        ..sort((a, b) {
          final byTs = a.ts.compareTo(b.ts);
          return byTs != 0 ? byTs : a.id.compareTo(b.id);
        });

  @override
  Future<MessagePage> threadMessages(
    String threadId, {
    int count = 50,
    int offset = 0,
    bool newestFirst = true,
  }) => _call('threadMessages', '$threadId $offset', () {
    var list = threadReplies(threadId);
    if (newestFirst) {
      list = list.reversed.toList();
    }
    return (
      messages: list
          .skip(offset < 0 ? 0 : offset)
          .take(count.clamp(1, maxPageSize))
          .toList(),
      total: list.length,
    );
  });

  /// Jak serwer: zmienione po `_updatedAt`, usunięte po czasie usunięcia, bez stron.
  @override
  Future<ThreadChanges> threadChanges(
    String threadId, {
    required DateTime since,
  }) => _call(
    'threadChanges',
    '$threadId ${since.millisecondsSinceEpoch}',
    () => (
      updated: [
        for (final m in threadReplies(threadId))
          if (m.updatedAt!.isAfter(since)) m,
      ],
      removed: [
        for (final MapEntry(:key, :value) in trash.entries)
          if (value.threadId == threadId && value.deletedAt.isAfter(since))
            (id: key, deletedAt: value.deletedAt),
      ],
    ),
  );

  @override
  Future<MessagePage> threads(
    String rid, {
    ThreadFilter filter = ThreadFilter.all,
    String? text,
    int count = 25,
    int offset = 0,
  }) => throw UnimplementedError();

  /// Wątki przeczytane przez [readThread].
  final readThreads = <String>[];

  @override
  Future<void> readThread(String threadId) => _call('readThread', threadId, () {
    readThreads.add(threadId);
    final rid = messages[threadId]?.rid;
    if (rid != null) {
      updateSubscription(
        rid,
        (s) => s.copyWith(
          unreadThreads: [...s.unreadThreads]..remove(threadId),
          unreadThreadMentions: [...s.unreadThreadMentions]..remove(threadId),
          unreadThreadGroupMentions: [...s.unreadThreadGroupMentions]
            ..remove(threadId),
        ),
      );
    }
  });

  @override
  Future<void> followThread(String threadId, {required bool follow}) =>
      _call('followThread', '$threadId $follow', () {
        final parent = messages[threadId]!;
        final participants = [...parent.threadParticipants]..remove(testMe.id);
        if (follow) {
          participants.add(testMe.id);
        }
        final updated = parent.copyWith(
          threadParticipants: participants,
          updatedAt: tickAfter(parent.updatedAt),
        );
        messages[threadId] = updated;
        _emit(MessageChanged(updated));
      });

  @override
  Future<void> pinMessage(String messageId, {required bool pinned}) =>
      _call('pinMessage', '$messageId $pinned', () {
        final message = messages[messageId]!;
        final updated = message.copyWith(
          pinned: pinned,
          updatedAt: tickAfter(message.updatedAt),
        );
        messages[messageId] = updated;
        _emit(MessageChanged(updated));
      });

  @override
  Future<void> starMessage(String messageId, {required bool starred}) =>
      _call('starMessage', '$messageId $starred', () {
        final message = messages[messageId]!;
        final updated = message.copyWith(
          starred: [
            for (final u in message.starred)
              if (u.id != testMe.id) u,
            if (starred) UserRef(id: testMe.id),
          ],
          updatedAt: tickAfter(message.updatedAt),
        );
        messages[messageId] = updated;
        _emit(MessageChanged(updated));
      });

  @override
  Future<void> markUnreadFrom(String messageId) =>
      _call('markUnreadFrom', messageId, () {
        final message = messages[messageId]!;
        if (message.author.id == testMe.id) {
          throw const RcForbiddenException(
            'Not allowed',
            code: 'error-action-not-allowed',
          );
        }
        updateSubscription(
          message.rid,
          (s) => s.copyWith(
            alert: true,
            unread: 1,
            lastSeen: message.ts.subtract(const Duration(milliseconds: 1)),
          ),
        );
      });

  final reports = <String>[];

  @override
  Future<void> reportMessage(String messageId, String description) =>
      _call('reportMessage', messageId, () {
        reports.add('$messageId $description');
      });

  @override
  Future<MessagePage> pinnedMessages(
    String rid, {
    int count = 25,
    int offset = 0,
  }) => throw UnimplementedError();

  @override
  Future<MessagePage> starredMessages(
    String rid, {
    int count = 25,
    int offset = 0,
  }) => throw UnimplementedError();

  @override
  Future<MessagePage> mentionedMessages(
    String rid, {
    int count = 25,
    int offset = 0,
  }) => throw UnimplementedError();

  @override
  Future<MessagePage> searchMessages(
    String rid,
    String text, {
    int count = 25,
    int offset = 0,
  }) => throw UnimplementedError();

  @override
  Future<Room> createDiscussion({
    required String parentRid,
    required String name,
    String? parentMessageId,
    String? reply,
    List<String> users = const [],
  }) => _call('createDiscussion', '$parentRid $name', () {
    final rid = 'd-${roomStore.length}';
    final room = addRoom(rid, type: RoomType.privateGroup, name: name);
    final discussion = room.copyWith(
      parentRoomId: parentRid,
      friendlyName: name,
    );
    roomStore[rid] = discussion;
    return discussion;
  });

  @override
  Future<DiscussionPage> discussions(
    String rid, {
    int count = 25,
    int offset = 0,
  }) => _call('discussions', rid, () {
    final all = [
      for (final room in roomStore.values)
        if (room.parentRoomId == rid) room,
    ];
    return (
      discussions: all.skip(offset).take(count).toList(),
      total: all.length,
    );
  });

  // --- Pokoje, członkowie i preferencje (zadanie f4-pokoje) ---

  /// Członkowie pokoi (`rid` → id użytkownika → role) i znani użytkownicy.
  final members = <String, Map<String, List<String>>>{};
  final users = <String, UserRef>{other.id: other, testMe.id: meRef};

  /// Hasła pokoi (`joinCode`).
  final joinCodes = <String, String>{};

  /// Pliki pokoi, od najnowszego.
  final files = <String, List<RoomFile>>{};

  Subscription? _subscriptionOf(String rid) =>
      subs.values.where((s) => s.rid == rid).firstOrNull;

  /// Jak serwer: operacja na nieistniejącym pokoju to błąd.
  void _requireRoom(String rid) {
    if (!roomStore.containsKey(rid)) {
      throw const RcApiException(
        'Room not found',
        code: 'error-room-not-found',
      );
    }
  }

  @override
  Future<void> openRoom(String rid) => _call('openRoom', rid, () {
    updateSubscription(rid, (s) => s.copyWith(open: true));
  });

  /// Ostatni właściciel nie może wyjść, jak na serwerze.
  @override
  Future<void> leaveRoom(String rid) => _call('leaveRoom', rid, () {
    final roles = members[rid] ?? const {};
    final owners = [
      for (final MapEntry(:key, :value) in roles.entries)
        if (value.contains('owner')) key,
    ];
    if (owners.length == 1 && owners.single == testMe.id) {
      throw const RcApiException(
        'You are the last owner. [error-you-are-last-owner]',
        code: RoomErrorCodes.lastOwner,
        statusCode: 400,
      );
    }
    members[rid]?.remove(testMe.id);
    kick(rid);
  });

  @override
  Future<void> joinRoom(String rid, {String? joinCode}) =>
      _call('joinRoom', rid, () {
        _requireRoom(rid);
        final code = joinCodes[rid];
        if (code != null && (joinCode == null || joinCode.isEmpty)) {
          throw const RcApiException(
            'Code required',
            code: RoomErrorCodes.joinCodeRequired,
          );
        }
        if (code != null && code != joinCode) {
          throw const RcApiException(
            'Invalid code',
            code: RoomErrorCodes.joinCodeInvalid,
          );
        }
        if (_subscriptionOf(rid) != null) return;
        final room = roomStore[rid]!;
        final now = tick();
        final sub = Subscription(
          id: 'sub-$rid',
          rid: rid,
          type: room.type,
          name: room.name ?? rid,
          joinedAt: now,
          updatedAt: now,
        );
        subs[sub.id] = sub;
        removedSubs.remove(sub.id);
        (members[rid] ??= {})[testMe.id] = [];
        _emit(SubscriptionChanged(sub));
      });

  @override
  Future<Room> createRoom(CreateRoomRequest request) =>
      _call('createRoom', request.name, () {
        if (roomStore.values.any((r) => r.name == request.name)) {
          throw const RcApiException(
            'exists',
            code: RoomErrorCodes.duplicateName,
          );
        }
        final rid = 'new-${request.name}';
        addRoom(
          rid,
          type: request.private ? RoomType.privateGroup : RoomType.channel,
          name: request.name,
        );
        final room = roomStore[rid]!.copyWith(
          readOnly: request.readOnly || request.broadcast,
          broadcast: request.broadcast,
          topic: request.topic,
          usersCount: 1 + request.members.length,
        );
        roomStore[rid] = room;
        members[rid] = {
          testMe.id: ['owner'],
        };
        updateSubscription(rid, (s) => s.copyWith(roles: ['owner']));
        return room;
      });

  @override
  Future<bool> roomNameExists(String name) => _call(
    'roomNameExists',
    name,
    () => roomStore.values.any((r) => r.name == name),
  );

  @override
  Future<Subscription?> subscription(String rid) =>
      _call('subscription', rid, () => _subscriptionOf(rid));

  @override
  Future<void> saveRoomSettings(String rid, RoomSettingsChange change) =>
      _call('saveRoomSettings', rid, () {
        _requireRoom(rid);
        final room = roomStore[rid]!;
        if (room.broadcast &&
            (change.readOnly != null || change.reactWhenReadOnly != null)) {
          throw const RcForbiddenException(
            'not allowed',
            code: RoomErrorCodes.actionNotAllowed,
          );
        }
        final updated = room.copyWith(
          name: change.name ?? room.name,
          topic: change.topic ?? room.topic,
          announcement: change.announcement ?? room.announcement,
          description: change.description ?? room.description,
          readOnly: change.readOnly ?? room.readOnly,
          reactWhenReadOnly: change.reactWhenReadOnly ?? room.reactWhenReadOnly,
          type: switch (change.private) {
            true => RoomType.privateGroup,
            false => RoomType.channel,
            null => room.type,
          },
          joinCodeRequired: switch (change.joinCode) {
            null => room.joinCodeRequired,
            final code => code.isNotEmpty,
          },
          updatedAt: tickAfter(room.updatedAt),
        );
        if (change.joinCode case final code?) {
          if (code.isEmpty) {
            joinCodes.remove(rid);
          } else {
            joinCodes[rid] = code;
          }
        }
        roomStore[rid] = updated;
        _emit(RoomChanged(updated));
      });

  @override
  Future<MemberPage> roomMembers(
    String rid,
    RoomType type, {
    String filter = '',
    List<String> statuses = const [],
    int offset = 0,
    int count = 50,
  }) => _call('roomMembers', '$rid ${type.name} $filter $offset', () {
    final all =
        [
            for (final MapEntry(:key, :value)
                in (members[rid] ?? const {}).entries)
              RoomMember(
                user: users[key] ?? UserRef(id: key),
                roles: value,
              ),
          ].where((m) {
            final needle = filter.toLowerCase();
            return needle.isEmpty ||
                (m.user.username ?? '').toLowerCase().contains(needle) ||
                (m.user.name ?? '').toLowerCase().contains(needle);
          }).toList()
          ..sort((a, b) {
            final byOwner =
                (b.hasRole(RoomRole.owner) ? 1 : 0) -
                (a.hasRole(RoomRole.owner) ? 1 : 0);
            return byOwner != 0
                ? byOwner
                : (a.user.username ?? '').compareTo(b.user.username ?? '');
          });
    return (members: all.skip(offset).take(count).toList(), total: all.length);
  });

  @override
  Future<void> setRoomRole(
    String rid,
    RoomType type,
    String userId,
    RoomRole role, {
    required bool granted,
  }) => _call('setRoomRole', '$rid $userId ${role.id} $granted', () {
    final roles = members[rid]?[userId];
    if (roles == null) {
      throw const RcApiException('not in room', code: 'error-user-not-in-room');
    }
    if (granted == roles.contains(role.id)) {
      throw RcApiException(
        'already',
        code: granted
            ? 'error-user-already-${role.id}'
            : 'error-user-not-${role.id}',
      );
    }
    granted ? roles.add(role.id) : roles.remove(role.id);
    if (userId == testMe.id) {
      updateSubscription(rid, (s) => s.copyWith(roles: List.of(roles)));
    }
  });

  @override
  Future<void> inviteToRoom(String rid, RoomType type, String userId) =>
      _call('inviteToRoom', '$rid $userId', () {
        _requireRoom(rid);
        (members[rid] ??= {})[userId] ??= [];
      });

  @override
  Future<void> kickFromRoom(String rid, RoomType type, String userId) =>
      _call('kickFromRoom', '$rid $userId', () {
        members[rid]?.remove(userId);
      });

  @override
  Future<FilePage> roomFiles(
    String rid,
    RoomType type, {
    String? typeGroup,
    String? name,
    int offset = 0,
    int count = 50,
  }) => _call('roomFiles', '$rid ${type.name} ${typeGroup ?? ''} $offset', () {
    final all = [
      for (final file in files[rid] ?? const <RoomFile>[])
        if ((typeGroup == null ||
                (file.type ?? '').startsWith('$typeGroup/')) &&
            (name == null || file.name.contains(name)))
          file,
    ];
    return (files: all.skip(offset).take(count).toList(), total: all.length);
  });

  @override
  Future<void> saveRoomNotifications(
    String rid,
    RoomNotificationSettings settings,
  ) => _call('saveRoomNotifications', rid, () {
    updateSubscription(rid, settings.applyTo);
  });

  // --- Profil, 2FA, katalog i zaproszenia (zadanie f5-profil): synchronizacja ich nie używa ---

  @override
  Future<UserProfile> profile() => throw UnimplementedError();

  @override
  Future<UserProfile> updateProfile(
    ProfileChange change, {
    TwoFactorCode? twoFactor,
  }) => throw UnimplementedError();

  @override
  Future<bool> usernameAvailable(String username) => throw UnimplementedError();

  @override
  Future<void> setAvatarFromFile({
    required String fileName,
    required int length,
    required Stream<List<int>> Function() read,
    String? mimeType,
    void Function(int sent, int total)? onProgress,
    RcCancelToken? cancel,
  }) => throw UnimplementedError();

  @override
  Future<void> setAvatarFromUrl(Uri url) => throw UnimplementedError();

  @override
  Future<void> resetAvatar() => throw UnimplementedError();

  @override
  Future<TotpSetup> enableTotp({TwoFactorCode? twoFactor}) =>
      throw UnimplementedError();

  @override
  Future<List<String>> verifyTotp(String code, {TwoFactorCode? twoFactor}) =>
      throw UnimplementedError();

  @override
  Future<bool> disableTotp(String code) => throw UnimplementedError();

  @override
  Future<List<String>> regenerateBackupCodes(String code) =>
      throw UnimplementedError();

  @override
  Future<int> backupCodesRemaining() => throw UnimplementedError();

  @override
  Future<void> enableEmailTwoFactor() => throw UnimplementedError();

  @override
  Future<void> disableEmailTwoFactor({TwoFactorCode? twoFactor}) =>
      throw UnimplementedError();

  @override
  Future<DirectoryPage> directory(
    DirectoryType type, {
    String text = '',
    DirectorySort sort = DirectorySort.byName,
    int offset = 0,
    int count = 25,
  }) => throw UnimplementedError();

  @override
  Future<Invite> createInvite(String rid, {int days = 1, int maxUses = 0}) =>
      throw UnimplementedError();

  @override
  Future<InviteRoom> useInvite(String token) => throw UnimplementedError();
}
