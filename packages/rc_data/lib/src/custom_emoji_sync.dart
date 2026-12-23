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
///   pobranie (bez zapamiętanego czasu) zastępuje listę w całości. Tak samo pobranie po przerwie
///   dłuższej niż [maxIncrementalGap]: usunięcia serwer podaje z kosza, który trzyma wpisy
///   30 dni (indeks TTL `rocketchat__trash`), więc po dłuższej przerwie by przepadły.
/// - Zdarzenia [CustomEmojiChanged] i [CustomEmojiDeleted] nakłada od razu, a potem i tak
///   pobiera zmiany: pierwsze zdarzenie przy dodaniu nie ma `_id`, a zdarzenie z odświeżeniem
///   mogłyby się minąć.
/// - Odświeżenia idą po kolei; wywołanie w trakcie innego czeka na kolejne.
/// - Po [forget] i [close] nie wysyła już zapytań, a wyniki trwających ignoruje.
class CustomEmojiSync {
  CustomEmojiSync({
    required this.rest,
    required this.realtime,
    required this.store,
    required this.onError,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now {
    restored = _restore();
  }

  /// Najdłuższa przerwa (według zegara urządzenia), po której wystarczą zmiany; kosz serwera
  /// trzyma usunięcia 30 dni, reszta to zapas na różnicę zegarów.
  static const maxIncrementalGap = Duration(days: 25);

  final RcRestApi rest;
  final RcRealtime realtime;
  final LocalStore store;
  final ErrorReporter onError;
  final DateTime Function() _now;

  /// Kończy się po wczytaniu zapamiętanych; nigdy błędem.
  late final Future<void> restored;

  final _emojis = <String, CustomEmoji>{};
  DateTime? _syncedUntil;
  DateTime? _checkedAt;
  final _changes = StreamController<List<CustomEmoji>>.broadcast();
  StreamSubscription<RealtimeStatus>? _status;
  StreamSubscription<RealtimeEvent>? _events;
  Future<void>? _running;
  Future<void>? _pending;
  bool _forgotten = false;
  bool _closed = false;
  Future<void> _writes = Future.value();

  bool get _stopped => _forgotten || _closed;

  List<CustomEmoji> get current => List.unmodifiable(_emojis.values);

  /// Czy ktoś słucha zmian (dla testów: anulowany [watch] nie zostawia słuchacza).
  bool get hasWatchers => _changes.hasListener;

  Future<void> _restore() async {
    try {
      final stored = await store.readCustomEmoji();
      // Po wylogowaniu (albo zamknięciu) w trakcie odczytu dane konta nie wracają do pamięci.
      if (_stopped) return;
      // Świeże dane mogły już przyjść; zapamiętane ich nie zastępują.
      if (_syncedUntil == null && _emojis.isEmpty) {
        for (final emoji in stored.emojis) {
          _emojis[emoji.id] = emoji;
        }
        _syncedUntil = stored.syncedUntil;
        _checkedAt = stored.checkedAt;
        _emit();
      }
    } on Object catch (error, stackTrace) {
      if (!_stopped) onError(error, stackTrace);
    }
  }

  Stream<List<CustomEmoji>> watch() {
    late final StreamController<List<CustomEmoji>> controller;
    StreamSubscription<List<CustomEmoji>>? changes;
    var cancelled = false;
    controller = StreamController<List<CustomEmoji>>(
      onListen: () async {
        await restored;
        // Słuchacz mógł zrezygnować w trakcie wczytywania.
        if (controller.isClosed || cancelled) return;
        controller.add(current);
        changes = _changes.stream.listen(controller.add);
      },
      onCancel: () {
        cancelled = true;
        return changes?.cancel();
      },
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
      // Błąd po wylogowaniu albo zamknięciu (np. zamknięty klient) nikogo nie dotyczy.
      if (!_stopped) onError(error, stackTrace);
    }
  }

  /// Pobiera zmiany od ostatniego odświeżenia. Rzuca [RcException].
  ///
  /// W trakcie trwającego odświeżenia wszystkie wywołania czekają na jedno kolejne (zmiana
  /// mogła przyjść po wysłaniu trwającego zapytania).
  Future<void> refresh() {
    if (_stopped) return Future.value();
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
    if (_stopped) return;
    final checkedAt = _checkedAt;
    final startedAt = _now();
    final full =
        _syncedUntil == null ||
        checkedAt == null ||
        startedAt.difference(checkedAt) > maxIncrementalGap;
    final since = full ? null : _syncedUntil;
    final changes = await rest.customEmojis(
      updatedSince: since?.subtract(const Duration(milliseconds: 1)),
    );
    if (_stopped) return;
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
    _checkedAt = startedAt;
    _emit();
    _write(
      () => store.applyCustomEmoji(
        updated: changes.updated,
        removedIds: changes.removedIds,
        replaceAll: full,
        syncedUntil: until,
        checkedAt: startedAt,
      ),
    );
  }

  void _emit() {
    if (!_changes.isClosed) _changes.add(current);
  }

  void _write(Future<void> Function() write) {
    if (_closed) return;
    _writes = _writes.then((_) => write()).catchError(onError);
  }

  /// Zapomina wszystko (po wylogowaniu); wyniki trwających zapytań są ignorowane, a nowych
  /// (także odświeżenia czekającego na swoją kolej) już nie ma.
  void forget() {
    _forgotten = true;
    _emojis.clear();
    _syncedUntil = null;
    _checkedAt = null;
    _emit();
  }

  /// Kończy pracę przed zamknięciem bazy: czeka na zapisy, a odpowiedzi, które przyjdą później,
  /// niczego już nie zapisują.
  Future<void> close() async {
    _closed = true;
    await stop();
    await _writes;
    await _changes.close();
  }
}
