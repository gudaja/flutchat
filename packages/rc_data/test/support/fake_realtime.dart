import 'dart:async';
import 'dart:math';

import 'package:rc_core/rc_core.dart';

/// Ręcznie napisana atrapa połączenia na żywo.
///
/// Zdarzenia z serwera ([serverEvent]) docierają tylko w stanie `connected` i tylko dla
/// pokoi, których obserwacja ruszyła ([started]). W trybie [queueing] czekają w kolejce na
/// [flush], który może je przestawić i zdublować. Zerwanie połączenia gubi kolejkę.
///
/// Pokoje obserwowane przy wejściu w `connected` ruszają razem z nim, bez [RoomWatchStarted].
/// [watchRoom] w trakcie połączenia daje [RoomWatchStarted] w kolejnym mikrozadaniu, a przy
/// [delayWatch] dopiero po [startWatches] (jak subskrypcja odrzucona przez limit serwera).
class FakeRealtime implements RcRealtime {
  final _statusController = StreamController<RealtimeStatus>.broadcast(
    sync: true,
  );
  final _eventController = StreamController<RealtimeEvent>.broadcast(
    sync: true,
  );

  @override
  RealtimeStatus status = RealtimeStatus.stopped;

  /// Pokój i liczba wywołań [watchRoom] bez pary.
  final watched = <String, int>{};

  /// Pokoje, których zdarzenia docierają w bieżącym połączeniu.
  final started = <String>{};

  /// Obserwacja pokoju rusza dopiero po [startWatches].
  bool delayWatch = false;
  final calls = <String>[];

  /// Id zalogowanego użytkownika: jego wiadomości docierają ze wszystkich pokoi.
  String? ownUserId;

  bool queueing = false;
  final queue = <RealtimeEvent>[];

  /// Zdarzenia, które dotarły w bieżącym połączeniu, do późniejszego powtórzenia.
  final delivered = <RealtimeEvent>[];

  bool get hasListeners =>
      _statusController.hasListener || _eventController.hasListener;

  @override
  Stream<RealtimeStatus> get statusChanges {
    late final StreamController<RealtimeStatus> controller;
    StreamSubscription<RealtimeStatus>? subscription;
    controller = StreamController<RealtimeStatus>(
      sync: true,
      onListen: () {
        controller.add(status);
        subscription = _statusController.stream.listen(controller.add);
      },
      onCancel: () => subscription?.cancel(),
    );
    return controller.stream;
  }

  @override
  Stream<RealtimeEvent> get events => _eventController.stream;

  void setStatus(RealtimeStatus value) {
    if (value != RealtimeStatus.connected) {
      // Po zerwaniu zdarzenia starego połączenia przepadają i już nie wrócą.
      queue.clear();
      delivered.clear();
      started.clear();
    } else if (status != RealtimeStatus.connected) {
      started.addAll(watched.keys);
    }
    status = value;
    _statusController.add(value);
  }

  void connect() => setStatus(RealtimeStatus.connected);

  void disconnect() => setStatus(RealtimeStatus.waiting);

  /// Zdarzenie wprost do klienta, bez sprawdzania stanu.
  void emit(RealtimeEvent event) {
    delivered.add(event);
    _eventController.add(event);
  }

  static String? roomOf(RealtimeEvent event) => switch (event) {
    MessageChanged(:final message) => message.rid,
    MessageDeleted(:final rid) => rid,
    MessagesDeleted(:final rid) => rid,
    _ => null,
  };

  /// Zdarzenie wygenerowane przez serwer.
  void serverEvent(RealtimeEvent event) {
    if (status != RealtimeStatus.connected) {
      return;
    }
    final rid = roomOf(event);
    // Własne wiadomości przychodzą też z nieobserwowanych pokoi (`__my_messages__`).
    final mine =
        event is MessageChanged && event.message.author.id == ownUserId;
    if (rid != null && !started.contains(rid) && !mine) {
      return;
    }
    if (queueing) {
      queue.add(event);
    } else {
      emit(event);
    }
  }

  /// Dostarcza kolejkę, w razie potrzeby w losowej kolejności i z duplikatami.
  void flush({Random? random, double duplicates = 0}) {
    final events = List.of(queue);
    queue.clear();
    if (random != null) {
      events.shuffle(random);
    }
    for (final event in events) {
      emit(event);
      if (random != null && random.nextDouble() < duplicates) {
        emit(event);
      }
    }
  }

  @override
  void start() => calls.add('start');

  @override
  Future<void> stop() async {
    calls.add('stop');
    setStatus(RealtimeStatus.stopped);
  }

  @override
  void reconnectNow() => calls.add('reconnectNow');

  @override
  void watchRoom(String rid) {
    calls.add('watchRoom $rid');
    final count = watched[rid] = (watched[rid] ?? 0) + 1;
    if (count == 1 && status == RealtimeStatus.connected && !delayWatch) {
      scheduleMicrotask(() => _start(rid));
    }
  }

  /// Obserwacja pokoi czekających na start rusza teraz.
  void startWatches() => watched.keys.toList().forEach(_start);

  /// Pokoje obserwowane, których obserwacja jeszcze nie ruszyła.
  Iterable<String> get pendingWatches =>
      watched.keys.where((rid) => !started.contains(rid));

  void _start(String rid) {
    if (status != RealtimeStatus.connected ||
        !watched.containsKey(rid) ||
        !started.add(rid)) {
      return;
    }
    emit(RoomWatchStarted(rid));
  }

  @override
  void unwatchRoom(String rid) {
    calls.add('unwatchRoom $rid');
    final count = watched[rid];
    if (count == null) {
      throw StateError('unwatchRoom bez watchRoom: $rid');
    }
    if (count == 1) {
      watched.remove(rid);
      started.remove(rid);
    } else {
      watched[rid] = count - 1;
    }
  }

  @override
  void watchPresence(Set<String> userIds) {}

  @override
  void setTyping(String rid, {required bool typing, String? threadId}) {}

  @override
  void setActive({required bool active}) {}
}
