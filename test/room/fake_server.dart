import 'package:mocktail/mocktail.dart';
import 'package:rc_core/rc_core.dart';

import 'fakes.dart';

/// Serwer w pamięci za interfejsem [RcRestApi]: jeden użytkownik, pokoje, wiadomości, kosz.
///
/// Zmiany wiadomości i subskrypcji wysyła zdarzeniami przez [realtime], o ile ten jest
/// połączony i obserwuje pokój (własne wiadomości dochodzą zawsze). Przy [offline] każde
/// wywołanie kończy się [RcNetworkException]. Niewykorzystane metody kontraktu nie istnieją
/// ([Mock] zwróciłby null).
class FakeRestServer extends Mock implements RcRestApi {
  FakeRestServer(this.session, this.realtime);

  @override
  final Session session;
  final FakeRoomRealtime realtime;

  /// Czas serwera: rośnie o sekundę przy każdej zmianie.
  DateTime clock = t0.add(const Duration(hours: 2));
  bool offline = false;
  final calls = <String>[];

  final roomStore = <String, Room>{};
  final subscriptionStore = <String, Subscription>{};
  final messages = <String, Message>{};
  final trash = <String, ({String rid, DateTime deletedAt})>{};
  Map<String, Set<String>> permissionRoles = {};

  UserRef get meRef => UserRef(
    id: session.userId,
    username: session.me.username,
    name: session.me.name,
  );

  DateTime _tick() => clock = clock.add(const Duration(seconds: 1));

  T _call<T>(String name, T Function() action) {
    calls.add(name);
    if (offline) throw RcNetworkException('$name: brak sieci');
    return action();
  }

  void addRoom(Room room, Subscription subscription) {
    roomStore[room.id] = room.copyWith(updatedAt: _tick());
    subscriptionStore[room.id] = subscription.copyWith(updatedAt: clock);
  }

  /// Wiadomość zapisana na serwerze (np. od innego użytkownika), ze zdarzeniem.
  Message post(
    String rid,
    String text, {
    required UserRef author,
    String? id,
    DateTime? ts,
  }) {
    final now = _tick();
    final message = Message(
      id: id ?? 'srv${messages.length + trash.length}',
      rid: rid,
      text: text,
      ts: ts ?? now,
      updatedAt: now,
      author: author,
    );
    messages[message.id] = message;
    _event(MessageChanged(message));
    if (author.id != session.userId) {
      _updateSubscription(
        rid,
        (s) => s.copyWith(unread: s.unread + 1, alert: true),
      );
    }
    return message;
  }

  /// Usunięcie na serwerze, ze zdarzeniem.
  void remove(String id) {
    final message = messages.remove(id)!;
    trash[id] = (rid: message.rid, deletedAt: _tick());
    _event(MessageDeleted(message.rid, id));
  }

  void _updateSubscription(
    String rid,
    Subscription Function(Subscription) change,
  ) {
    final updated = change(subscriptionStore[rid]!)
        .copyWith(updatedAt: _tick());
    subscriptionStore[rid] = updated;
    _event(SubscriptionChanged(updated));
  }

  void _event(RealtimeEvent event) {
    if (realtime.status != RealtimeStatus.connected) return;
    final rid = switch (event) {
      MessageChanged(:final message) => message.rid,
      MessageDeleted(:final rid) => rid,
      _ => null,
    };
    final mine =
        event is MessageChanged && event.message.author.id == session.userId;
    if (rid != null && !realtime.watched.containsKey(rid) && !mine) return;
    realtime.emit(event);
  }

  List<Message> _roomMessages(String rid) =>
      messages.values.where((m) => m.rid == rid && m.threadId == null).toList()
        ..sort((a, b) {
          final byTs = b.ts.compareTo(a.ts);
          return byTs != 0 ? byTs : b.id.compareTo(a.id);
        });

  @override
  Future<Delta<Subscription>> subscriptions({DateTime? updatedSince}) async =>
      _call(
        'subscriptions',
        () => (
          updated: [
            for (final s in subscriptionStore.values)
              if (updatedSince == null || s.updatedAt!.isAfter(updatedSince)) s,
          ],
          removedIds: <String>[],
        ),
      );

  @override
  Future<Delta<Room>> rooms({DateTime? updatedSince}) async => _call(
    'rooms',
    () => (
      updated: [
        for (final r in roomStore.values)
          if (updatedSince == null || r.updatedAt!.isAfter(updatedSince)) r,
      ],
      removedIds: <String>[],
    ),
  );

  /// Kursor starszej strony to `ts|id` najstarszej wiadomości strony (włącznie).
  @override
  Future<HistoryPage> history(
    String rid, {
    int count = 50,
    String? older,
    String? newer,
    String? aroundId,
  }) async => _call('history${older == null ? '' : ' starsza'}', () {
    var list = _roomMessages(rid);
    if (older != null) {
      final [tsText, id] = older.split('|');
      final ts = int.parse(tsText);
      list = list.where((m) {
        final t = m.ts.millisecondsSinceEpoch;
        return t < ts || (t == ts && m.id.compareTo(id) <= 0);
      }).toList();
    }
    final page = list.take(count).toList();
    final last = page.lastOrNull;
    return (
      messages: page,
      older: list.length > page.length && last != null
          ? '${last.ts.millisecondsSinceEpoch}|${last.id}'
          : null,
      newer: null,
    );
  });

  @override
  Future<MessageChangesPage> updatedMessages(
    String rid, {
    required String cursor,
    int count = 100,
  }) async => _call('updatedMessages', () {
    final from = int.parse(cursor);
    return (
      updated: [
        for (final m in _roomMessages(rid).reversed)
          if (m.updatedAt!.millisecondsSinceEpoch > from) m,
      ],
      deleted: const <({String id, DateTime deletedAt})>[],
      next: null,
    );
  });

  @override
  Future<MessageChangesPage> deletedMessages(
    String rid, {
    required String cursor,
    int count = 100,
  }) async => _call('deletedMessages', () {
    final from = int.parse(cursor);
    return (
      updated: const <Message>[],
      deleted: [
        for (final MapEntry(:key, :value) in trash.entries)
          if (value.rid == rid && value.deletedAt.millisecondsSinceEpoch > from)
            (id: key, deletedAt: value.deletedAt),
      ],
      next: null,
    );
  });

  @override
  Future<Message?> message(String id) async =>
      _call('message', () => messages[id]);

  @override
  Future<Message> sendMessage({
    required String id,
    required String rid,
    required String text,
    String? threadId,
    bool showInChannel = false,
  }) async => _call('sendMessage', () {
    if (messages.containsKey(id)) {
      throw const RcApiException(
        "Cannot read properties of undefined (reading 'u')",
      );
    }
    return post(rid, text, author: meRef, id: id);
  });

  @override
  Future<Message> updateMessage({
    required String rid,
    required String id,
    required String text,
  }) async => _call('updateMessage', () {
    final now = _tick();
    final updated = messages[id]!.copyWith(
      text: text,
      updatedAt: now,
      editedAt: now,
      editedBy: meRef,
    );
    messages[id] = updated;
    _event(MessageChanged(updated));
    return updated;
  });

  @override
  Future<void> deleteMessage({required String rid, required String id}) async =>
      _call('deleteMessage', () => remove(id));

  @override
  Future<void> markRead(String rid, {bool includeThreads = false}) async =>
      _call(
        'markRead',
        () => _updateSubscription(
          rid,
          (s) => s.copyWith(unread: 0, alert: false, lastSeen: clock),
        ),
      );

  @override
  Future<Map<String, Set<String>>> permissions() async =>
      _call('permissions', () => permissionRoles);
}
