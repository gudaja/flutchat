import 'dart:async';

import 'package:rc_core/rc_core.dart';
import 'package:rc_data/src/custom_emoji_store.dart';
import 'package:rc_data/src/local_store.dart';
import 'package:rc_data/src/sync_engine.dart';

/// Własne emoji serwera w bazie konta, uzupełniane przyrostowo.
///
/// - Po utworzeniu wczytuje zapamiętane ([restored]).
/// - Po każdym wejściu w [RealtimeStatus.connected] pobiera zmiany od ostatniego czasu serwera
///   (`emoji-custom.list?updatedSince`, cofnięte o 1 ms, bo serwer porównuje ostro). Pierwsze
///   pobranie (bez zapamiętanego czasu) zastępuje listę w całości.
/// - Zdarzenia [CustomEmojiChanged] i [CustomEmojiDeleted] nakłada od razu, a potem i tak
///   pobiera zmiany: pierwsze zdarzenie przy dodaniu nie ma `_id`, a zdarzenie z odświeżeniem
///   mogłyby się minąć.
/// - Odświeżenia idą po kolei; wywołanie w trakcie innego czeka na kolejne.
class CustomEmojiSync {
  CustomEmojiSync({
    required this.rest,
    required this.realtime,
    required this.store,
    required this.onError,
  }) {
    restored = _restore();
  }

  final RcRestApi rest;
  final RcRealtime realtime;
  final LocalStore store;
  final ErrorReporter onError;

  /// Kończy się po wczytaniu zapamiętanych; nigdy błędem.
  late final Future<void> restored;

  final _emojis = <String, CustomEmoji>{};
  DateTime? _syncedUntil;
  final _changes = StreamController<List<CustomEmoji>>.broadcast();
  StreamSubscription<RealtimeStatus>? _status;
  StreamSubscription<RealtimeEvent>? _events;
  Future<void>? _running;
  Future<void>? _pending;
  bool _forgotten = false;
  Future<void> _writes = Future.value();

  List<CustomEmoji> get current => List.unmodifiable(_emojis.values);

  Future<void> _restore() async {
    try {
      final stored = await store.readCustomEmoji();
      // Świeże dane mogły już przyjść; zapamiętane ich nie zastępują.
      if (_syncedUntil == null && _emojis.isEmpty) {
        for (final emoji in stored.emojis) {
          _emojis[emoji.id] = emoji;
        }
        _syncedUntil = stored.syncedUntil;
        _emit();
      }
    } on Object catch (error, stackTrace) {
      onError(error, stackTrace);
    }
  }

  Stream<List<CustomEmoji>> watch() {
    late final StreamController<List<CustomEmoji>> controller;
    StreamSubscription<List<CustomEmoji>>? changes;
    controller = StreamController<List<CustomEmoji>>(
      onListen: () async {
        await restored;
        if (controller.isClosed) return;
        controller.add(current);
        changes = _changes.stream.listen(controller.add);
      },
      onCancel: () => changes?.cancel(),
    );
    return controller.stream;
  }

  void start() {
    _status ??= realtime.statusChanges.listen((status) {
      if (status == RealtimeStatus.connected) unawaited(_refreshQuietly());
    });
    _events ??= realtime.events.listen(_onEvent);
  }

  Future<void> stop() async {
    await _status?.cancel();
    await _events?.cancel();
    _status = null;
    _events = null;
  }

  void _onEvent(RealtimeEvent event) {
    switch (event) {
      case CustomEmojiChanged(:final emoji?):
        _emojis[emoji.id] = emoji;
        _emit();
        _write(() => store.applyCustomEmoji(updated: [emoji]));
      case CustomEmojiDeleted(:final id):
        if (_emojis.remove(id) != null) _emit();
        _write(() => store.applyCustomEmoji(removedIds: [id]));
      case CustomEmojiChanged():
        break;
      default:
        return;
    }
    unawaited(_refreshQuietly());
  }

  Future<void> _refreshQuietly() async {
    try {
      await refresh();
    } on Object catch (error, stackTrace) {
      onError(error, stackTrace);
    }
  }

  /// Pobiera zmiany od ostatniego odświeżenia. Rzuca [RcException].
  ///
  /// W trakcie trwającego odświeżenia wszystkie wywołania czekają na jedno kolejne (zmiana
  /// mogła przyjść po wysłaniu trwającego zapytania).
  Future<void> refresh() {
    final running = _running;
    if (running != null) {
      return _pending ??= running
          .then<void>((_) {}, onError: (Object _) {})
          .then((_) {
            _pending = null;
            return refresh();
          });
    }
    final run = _run().whenComplete(() {
      _running = null;
    });
    _running = run;
    return run;
  }

  Future<void> _run() async {
    await restored;
    final since = _syncedUntil;
    final changes = await rest.customEmojis(
      updatedSince: since?.subtract(const Duration(milliseconds: 1)),
    );
    if (_forgotten) return;
    final full = since == null;
    if (full) _emojis.clear();
    for (final id in changes.removedIds) {
      _emojis.remove(id);
    }
    for (final emoji in changes.updated) {
      _emojis[emoji.id] = emoji;
    }
    final latest = changes.latest;
    final until = latest != null && (since == null || latest.isAfter(since))
        ? latest
        : since;
    _syncedUntil = until;
    _emit();
    _write(
      () => store.applyCustomEmoji(
        updated: changes.updated,
        removedIds: changes.removedIds,
        replaceAll: full,
        syncedUntil: until,
      ),
    );
  }

  void _emit() {
    if (!_changes.isClosed) _changes.add(current);
  }

  void _write(Future<void> Function() write) {
    _writes = _writes.then((_) => write()).catchError(onError);
  }

  /// Zapomina wszystko (po wylogowaniu); kolejne wyniki z serwera są ignorowane.
  void forget() {
    _forgotten = true;
    _emojis.clear();
    _syncedUntil = null;
    _emit();
  }

  Future<void> close() async {
    await stop();
    await _writes;
    await _changes.close();
  }
}
