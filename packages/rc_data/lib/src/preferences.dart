import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_data/src/db/database.dart';
import 'package:rc_data/src/local_store.dart';
import 'package:rc_data/src/repositories.dart';
import 'package:rc_data/src/sync_engine.dart';

/// Preferencje użytkownika w tabeli `server_cache` (bez nowej wersji schematu): `kind` =
/// `user`, klucz `preferences`, wartość JSON preferencji z `/me`.
extension PreferencesStore on LocalStore {
  static const _kind = 'user';
  static const _key = 'preferences';

  Future<Json?> readPreferences() async {
    final row =
        await (db.select(db.serverCache)
              ..where((r) => r.kind.equals(_kind) & r.id.equals(_key)))
            .getSingleOrNull();
    if (row == null) return null;
    try {
      return switch (jsonDecode(row.value)) {
        final Json value => value,
        _ => null,
      };
    } on FormatException {
      return null;
    }
  }

  Future<void> savePreferences(Json preferences) async {
    if (isWiped) return;
    await db
        .into(db.serverCache)
        .insertOnConflictUpdate(
          ServerCacheCompanion.insert(
            kind: _kind,
            id: _key,
            value: jsonEncode(
              preferences,
              toEncodable: (item) => switch (item) {
                final DateTime date => date.toUtc().toIso8601String(),
                _ => null,
              },
            ),
          ),
        );
  }
}

/// [PreferencesRepository] na `/me`, `users.setPreferences`, `users.setStatus` i zdarzeniach
/// `userData` ([OwnUserChanged]).
///
/// - Startuje z preferencji sesji (logowanie zwraca `me`), potem z zapamiętanych w bazie.
/// - Po każdym wejściu w [RealtimeStatus.connected] pobiera `/me` od nowa: zmiany z czasu
///   przerwy nie przychodzą zdarzeniami.
/// - Zmiany własne widać od razu; zdarzenia z serwera zmieniają stan bazowy, a zmiany w
///   toku leżą na nim, dopóki serwer ich nie potwierdzi albo nie odrzuci.
/// - Potwierdzenie zmiany nie nadpisuje klucza, który w trakcie zmieniło zdarzenie (nowsza
///   zmiana, np. z innego urządzenia, albo zdarzenie tej zmiany).
/// - Pełny stan (`/me`, pamięć w bazie) mógł zostać odczytany przed zdarzeniami, które
///   przyszły w trakcie odczytu, więc po nim te zdarzenia są nakładane jeszcze raz.
class SyncedPreferences implements PreferencesRepository {
  SyncedPreferences({
    required this._rest,
    required this._realtime,
    required this._store,
    required Session session,
    required this._onError,
  }) : _server = UserPreferences(session.me.preferences),
       _serverStatus = OwnStatus(
         presence: session.me.status,
         text: session.me.statusText ?? '',
       ) {
    restored = _restore();
  }

  final RcRestApi _rest;
  final RcRealtime _realtime;
  final LocalStore _store;
  final ErrorReporter _onError;

  /// Kończy się po wczytaniu zapamiętanych preferencji; nigdy błędem.
  late final Future<void> restored;

  UserPreferences _server;
  OwnStatus _serverStatus;
  final _pending = <_PendingPreferences>[];
  OwnStatus? _pendingStatus;
  int _statusVersion = 0;
  bool _fresh = false;
  bool _forgotten = false;
  UserPreferences? _lastEmitted;
  OwnStatus? _lastStatus;
  final _preferencesChanges = StreamController<UserPreferences>.broadcast();
  final _statusChanges = StreamController<OwnStatus>.broadcast();
  StreamSubscription<RealtimeStatus>? _statusSubscription;
  StreamSubscription<RealtimeEvent>? _events;
  Future<void> _writes = Future.value();

  /// Zmiany stanu serwera od początku każdego trwającego odczytu pełnego stanu.
  final _reads = <List<_ServerChange>>[];

  /// Licznik zdarzeń i numer ostatniego, które zmieniło dany klucz, wszystkie preferencje
  /// albo status.
  int _eventCount = 0;
  final _touchedKeys = <String, int>{};
  int _replacedAt = 0;
  int _statusAt = 0;

  void _applyServer(_ServerChange change) {
    _server = change.preferences?.call(_server) ?? _server;
    _serverStatus = change.status?.call(_serverStatus) ?? _serverStatus;
    for (final log in _reads) {
      log.add(change);
    }
  }

  /// Odczytuje pełny stan przez [read], a po nim nakłada zmiany z czasu odczytu.
  Future<void> _rebase<T>(
    Future<T> Function() read,
    void Function(T value) replace,
  ) async {
    final log = <_ServerChange>[];
    _reads.add(log);
    final T value;
    try {
      value = await read();
    } finally {
      _reads.remove(log);
    }
    replace(value);
    for (final change in log) {
      _server = change.preferences?.call(_server) ?? _server;
      _serverStatus = change.status?.call(_serverStatus) ?? _serverStatus;
    }
  }

  Future<void> _restore() async {
    try {
      await _rebase(_store.readPreferences, (stored) {
        if (stored != null && !_fresh && !_forgotten) {
          _server = UserPreferences(stored);
        }
      });
      _emit();
    } on Object catch (error, stackTrace) {
      _onError(error, stackTrace);
    }
  }

  @override
  UserPreferences get preferences {
    var result = _server;
    for (final pending in _pending) {
      result = result.merge(pending.changes);
    }
    return result;
  }

  @override
  OwnStatus get status => _pendingStatus ?? _serverStatus;

  @override
  Stream<UserPreferences> watchPreferences() =>
      _watch(_preferencesChanges, () => preferences);

  @override
  Stream<OwnStatus> watchStatus() => _watch(_statusChanges, () => status);

  Stream<T> _watch<T>(StreamController<T> source, T Function() current) {
    late final StreamController<T> controller;
    StreamSubscription<T>? changes;
    controller = StreamController<T>(
      onListen: () {
        controller.add(current());
        changes = source.stream.listen(controller.add);
      },
      onCancel: () => changes?.cancel(),
    );
    return controller.stream.distinct();
  }

  void _emit() {
    final prefs = preferences;
    if (prefs != _lastEmitted && !_preferencesChanges.isClosed) {
      _lastEmitted = prefs;
      _preferencesChanges.add(prefs);
    }
    final current = status;
    if (current != _lastStatus && !_statusChanges.isClosed) {
      _lastStatus = current;
      _statusChanges.add(current);
    }
  }

  void start() {
    _statusSubscription ??= _realtime.statusChanges.listen((status) {
      if (status == RealtimeStatus.connected) unawaited(_refreshQuietly());
    });
    _events ??= _realtime.events.listen(_onEvent);
  }

  Future<void> stop() async {
    await _statusSubscription?.cancel();
    await _events?.cancel();
    _statusSubscription = null;
    _events = null;
  }

  void _onEvent(RealtimeEvent event) {
    if (event is! OwnUserChanged || _forgotten) return;
    final number = ++_eventCount;
    final changes = preferenceChanges(event.diff);
    if (changes != null) {
      if (changes.replace) _replacedAt = number;
      for (final key in changes.values.keys) {
        _touchedKeys[key] = number;
      }
      _applyServer(
        _ServerChange(
          preferences: (current) =>
              (changes.replace ? UserPreferences.empty : current).merge(
                changes.values,
              ),
        ),
      );
      _persist();
    }
    final diff = event.diff;
    if (diff.containsKey('status') || diff.containsKey('statusText')) {
      _statusAt = number;
      _applyServer(
        _ServerChange(
          status: (current) => OwnStatus(
            presence: diff.containsKey('status')
                ? presenceFromName(diff['status'])
                : current.presence,
            text: diff.containsKey('statusText')
                ? diff['statusText'] as String? ?? ''
                : current.text,
          ),
        ),
      );
    }
    _emit();
  }

  Future<void> _refreshQuietly() async {
    try {
      await refresh();
    } on Object catch (error, stackTrace) {
      if (error is! RcException) _onError(error, stackTrace);
    }
  }

  @override
  Future<void> refresh() => guard(() async {
    var replaced = false;
    await _rebase(_rest.me, (me) {
      if (_forgotten) return;
      replaced = _fresh = true;
      _server = UserPreferences(me.preferences);
      _serverStatus = OwnStatus(presence: me.status, text: me.statusText ?? '');
    });
    if (!replaced) return;
    _persist();
    _emit();
  });

  void _persist() {
    final values = _server.raw;
    _writes = _writes
        .then((_) => _store.savePreferences(values))
        .catchError(_onError);
  }

  @override
  Future<void> updatePreferences(Map<String, Object?> changes) =>
      guard(() async {
        if (changes.isEmpty) return;
        final pending = _PendingPreferences(Map.of(changes));
        final start = _eventCount;
        _pending.add(pending);
        _emit();
        try {
          await _rest.setPreferences(pending.changes);
          // Klucz zmieniony w trakcie zdarzeniem ma już wartość nowszą albo tę samą.
          final confirmed = _replacedAt > start
              ? const <String, Object?>{}
              : {
                  for (final MapEntry(:key, :value) in pending.changes.entries)
                    if ((_touchedKeys[key] ?? 0) <= start) key: value,
                };
          if (!_forgotten && confirmed.isNotEmpty) {
            _applyServer(
              _ServerChange(preferences: (current) => current.merge(confirmed)),
            );
            _persist();
          }
        } finally {
          _pending.remove(pending);
          _emit();
        }
      });

  @override
  Future<void> setStatus(UserPresence presence, {String? text}) =>
      guard(() async {
        final version = ++_statusVersion;
        final next = status.copyWith(presence: presence, text: text);
        final start = _eventCount;
        _pendingStatus = next;
        _emit();
        try {
          await _rest.setStatus(presence, text: text);
          // Zdarzenie statusu z czasu zmiany ma wartość nowszą albo tę samą.
          if (!_forgotten && _statusAt <= start) {
            _applyServer(_ServerChange(status: (_) => next));
          }
        } finally {
          // Tylko najnowsza zmiana zdejmuje swój stan w toku.
          if (version == _statusVersion) _pendingStatus = null;
          _emit();
        }
      });

  /// Zapomina wszystko (po wylogowaniu); kolejne wyniki z serwera są ignorowane.
  void forget() {
    _forgotten = true;
    _server = UserPreferences.empty;
    _serverStatus = const OwnStatus();
    _pending.clear();
    _pendingStatus = null;
    _emit();
  }

  Future<void> close() async {
    await stop();
    await _writes;
    await _preferencesChanges.close();
    await _statusChanges.close();
  }
}

/// Zmiana stanu serwera: preferencji, statusu albo obu.
final class _ServerChange {
  _ServerChange({this.preferences, this.status});

  final UserPreferences Function(UserPreferences)? preferences;
  final OwnStatus Function(OwnStatus)? status;
}

final class _PendingPreferences {
  _PendingPreferences(this.changes);

  final Json changes;
}

/// Zmiana preferencji w różnicy `userData`: klucze z kropkami
/// (`settings.preferences.sidebarSortby`) albo cały obiekt (`settings.preferences`,
/// `settings`). `replace`: `values` zastępują wszystkie preferencje. Null: bez zmian
/// preferencji.
({bool replace, Json values})? preferenceChanges(Json diff) {
  const prefix = 'settings.preferences.';
  Json? whole;
  final values = <String, Object?>{};
  for (final MapEntry(:key, :value) in diff.entries) {
    if (key.startsWith(prefix)) {
      values[key.substring(prefix.length)] = value;
    } else if (key == 'settings.preferences') {
      whole = value is Json ? value : const {};
    } else if (key == 'settings') {
      if (value case {'preferences': final Json prefs}) whole = prefs;
    }
  }
  if (whole != null) {
    return (replace: true, values: {...whole, ...values});
  }
  return values.isEmpty ? null : (replace: false, values: values);
}
