import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

/// Wspólny zbiór użytkowników, których obecność śledzimy, z ich bieżącą obecnością.
///
/// [RcRealtime.watchPresence] zastępuje cały zbiór, więc kilka ekranów nie może wołać go
/// niezależnie. Każdy zgłasza swoich użytkowników tutaj i dostaje funkcję zwalniającą.
///
/// Serwer wysyła tylko zmiany obecności, więc stan początkowy (i po każdym ponownym
/// połączeniu) przychodzi z REST, chyba że ekran zna go już z odpowiedzi serwera (np. lista
/// członków). Obecność nieśledzonych użytkowników jest zapominana, bo przestaje być aktualna.
class PresenceRegistry {
  PresenceRegistry(this._realtime, {this._rest});

  final RcRealtime _realtime;
  final RcRestApi? _rest;
  final _counts = <String, int>{};
  final _values = <String, UserPresence>{};
  final _notifiers = <String, _PresenceNotifier>{};
  final _changes = StreamController<void>.broadcast(sync: true);
  StreamSubscription<RealtimeEvent>? _events;
  StreamSubscription<RealtimeStatus>? _status;
  bool _connected = false;
  bool _disposed = false;

  /// Użytkownicy czekający na pobranie obecności (jedno żądanie na kolejkę zadań).
  final _toFetch = <String>{};

  /// Zmienieni zdarzeniem w czasie trwającego pobrania: ich wynik z REST jest starszy.
  final _changedWhileFetching = <String>{};
  int _fetching = 0;

  Set<String> get watched => _counts.keys.toSet();

  /// Znana obecność śledzonych użytkowników.
  Map<String, UserPresence> get values => Map.unmodifiable(_values);

  /// Każda zmiana [values].
  Stream<void> get changes => _changes.stream;

  UserPresence? presenceOf(String userId) => _values[userId];

  /// Obecność [userId] do słuchania przez widżety; null, gdy nieznana.
  ///
  /// Rejestr zapomina powiadamiacz, gdy nikt go już nie słucha, a użytkownik nie jest
  /// śledzony. Bez tego każdy kiedykolwiek pokazany użytkownik zostawał w pamięci do
  /// końca sesji. Zapomniany powiadamiacz, którego ktoś trzymał i znowu słucha (np. widżet
  /// wziął go w tej samej klatce, w której inny przestał słuchać), wraca do rejestru albo,
  /// gdy jest już nowszy, idzie za nim: zmiany dochodzą do obu.
  ValueListenable<UserPresence?> listenable(String userId) =>
      _notifiers[userId] ??= _PresenceNotifier(this, userId);

  /// Liczba trzymanych powiadamiaczy (do sprawdzania, że nie rośnie).
  @visibleForTesting
  int get notifierCount => _notifiers.length;

  void _forget(String userId, _PresenceNotifier notifier) {
    if (_counts.containsKey(userId) || notifier.inUse) return;
    if (identical(_notifiers[userId], notifier)) _notifiers.remove(userId);
  }

  /// [notifier] dostał pierwszego słuchacza.
  void _attach(_PresenceNotifier notifier) {
    if (_disposed) return;
    final id = notifier.userId;
    final current = _notifiers[id];
    if (identical(current, notifier)) return;
    if (current == null) {
      _notifiers[id] = notifier;
    } else {
      notifier._following = current;
      current.addListener(notifier._follow);
    }
    // Nie w trakcie `addListener`: słuchacz (np. widżet w `initState`) nie spodziewa się
    // powiadomienia, zanim dodawanie się skończy.
    scheduleMicrotask(notifier._follow);
  }

  /// [notifier] stracił ostatniego słuchacza.
  void _detach(_PresenceNotifier notifier) {
    final following = notifier._following;
    if (following != null) {
      notifier._following = null;
      following.removeListener(notifier._follow);
      return;
    }
    _forget(notifier.userId, notifier);
  }

  /// Kończy słuchanie połączenia (zamknięcie konta).
  void dispose() {
    _disposed = true;
    _counts.clear();
    _toFetch.clear();
    _notifiers.clear();
    _stop();
    unawaited(_changes.close());
  }

  /// Dodaje [userIds] do śledzonych. [known] to obecność podana przez serwer przed chwilą
  /// (np. z listy członków): użyta dla tych, których jeszcze nie znamy, bez pytania serwera.
  /// Zwraca funkcję, która ich zwalnia (wywołanie drugi raz nic nie robi).
  void Function() watch(
    Set<String> userIds, {
    Map<String, UserPresence> known = const {},
  }) {
    if (userIds.isEmpty || _disposed) return () {};
    final ids = {...userIds};
    final added = <String>{};
    for (final id in ids) {
      final count = _counts[id] ?? 0;
      _counts[id] = count + 1;
      if (count == 0) added.add(id);
    }
    if (added.isNotEmpty) {
      _listen();
      _realtime.watchPresence(watched);
      var changed = false;
      for (final id in added) {
        final value = known[id];
        if (value != null && !_values.containsKey(id)) {
          changed |= _set(id, value);
        } else if (!_values.containsKey(id)) {
          _toFetch.add(id);
        }
      }
      if (changed) _notify();
      _scheduleFetch();
    }
    var released = false;
    return () {
      if (released || _disposed) return;
      released = true;
      final removed = <String>{};
      for (final id in ids) {
        final count = _counts[id]!;
        if (count == 1) {
          _counts.remove(id);
          removed.add(id);
        } else {
          _counts[id] = count - 1;
        }
      }
      if (removed.isEmpty) return;
      _realtime.watchPresence(watched);
      var changed = false;
      for (final id in removed) {
        _toFetch.remove(id);
        changed |= _set(id, null);
        if (_notifiers[id] case final notifier?) _forget(id, notifier);
      }
      if (changed) _notify();
      if (_counts.isEmpty) _stop();
    };
  }

  void _listen() {
    if (_events != null) return;
    _connected = false;
    _events = _realtime.events.listen(_onEvent);
    _status = _realtime.statusChanges.listen((status) {
      final was = _connected;
      _connected = status == RealtimeStatus.connected;
      if (_connected && !was) {
        // Zdarzenia z przerwy przepadły: wszyscy od nowa.
        _toFetch.addAll(_counts.keys);
        _scheduleFetch();
      }
    });
  }

  void _stop() {
    unawaited(_events?.cancel());
    unawaited(_status?.cancel());
    _events = null;
    _status = null;
    _connected = false;
  }

  void _onEvent(RealtimeEvent event) {
    if (event case PresenceChanged(:final userId, :final presence)
        when _counts.containsKey(userId)) {
      if (_fetching > 0) _changedWhileFetching.add(userId);
      _toFetch.remove(userId);
      if (_set(userId, presence)) _notify();
    }
  }

  bool _fetchScheduled = false;

  void _scheduleFetch() {
    if (_fetchScheduled || _toFetch.isEmpty || _rest == null) return;
    _fetchScheduled = true;
    scheduleMicrotask(() {
      _fetchScheduled = false;
      // Przed połączeniem nie pytamy: wejście w połączenie pobierze wszystkich naraz.
      if (!_connected || _toFetch.isEmpty) return;
      final ids = {..._toFetch};
      _toFetch.clear();
      unawaited(_fetch(ids));
    });
  }

  Future<void> _fetch(Set<String> ids) async {
    _fetching++;
    try {
      final loaded = await _rest!.presence(ids);
      var changed = false;
      for (final MapEntry(key: id, value: presence) in loaded.entries) {
        if (_counts.containsKey(id) && !_changedWhileFetching.contains(id)) {
          changed |= _set(id, presence);
        }
      }
      if (changed) _notify();
    } on RcException catch (error) {
      debugPrint('Obecność: ${error.runtimeType}');
    } finally {
      if (--_fetching == 0) _changedWhileFetching.clear();
    }
  }

  bool _set(String id, UserPresence? value) {
    if (_values[id] == value) return false;
    if (value == null) {
      _values.remove(id);
    } else {
      _values[id] = value;
    }
    _notifiers[id]?.value = value;
    return true;
  }

  void _notify() {
    if (!_changes.isClosed) _changes.add(null);
  }
}

/// Powiadamiacz, który mówi rejestrowi, gdy dostał pierwszego słuchacza i gdy odszedł
/// ostatni.
class _PresenceNotifier extends ValueNotifier<UserPresence?> {
  _PresenceNotifier(this._registry, this.userId)
    : super(_registry._values[userId]);

  final PresenceRegistry _registry;
  final String userId;

  /// Nowszy powiadamiacz tego użytkownika, za którym idzie ten (zapomniany przez rejestr,
  /// a znowu słuchany).
  _PresenceNotifier? _following;

  bool get inUse => hasListeners;

  /// Bieżąca obecność z rejestru (albo z nowszego powiadamiacza).
  void _follow() {
    if (!hasListeners) return;
    value = _following?.value ?? _registry._values[userId];
  }

  @override
  void addListener(VoidCallback listener) {
    final first = !hasListeners;
    super.addListener(listener);
    if (first) _registry._attach(this);
  }

  @override
  void removeListener(VoidCallback listener) {
    super.removeListener(listener);
    if (!hasListeners) _registry._detach(this);
  }
}

/// Obecność użytkownika na żywo: śledzi go, dopóki widżet jest w drzewie, a do tego czasu
/// pokazuje [initial] (np. stan z listy członków).
class LivePresence extends StatefulWidget {
  const LivePresence({
    required this.registry,
    required this.userId,
    required this.initial,
    required this.builder,
    super.key,
  });

  final PresenceRegistry registry;
  final String userId;
  final UserPresence? initial;
  final Widget Function(BuildContext context, UserPresence? presence) builder;

  @override
  State<LivePresence> createState() => _LivePresenceState();
}

class _LivePresenceState extends State<LivePresence> {
  void Function()? _release;

  @override
  void initState() {
    super.initState();
    _watch();
  }

  @override
  void didUpdateWidget(LivePresence old) {
    super.didUpdateWidget(old);
    if (old.userId != widget.userId || old.registry != widget.registry) {
      _release?.call();
      _watch();
    }
  }

  void _watch() {
    final initial = widget.initial;
    _release = widget.registry.watch({
      widget.userId,
    }, known: initial == null ? const {} : {widget.userId: initial});
  }

  @override
  void dispose() {
    _release?.call();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: widget.registry.listenable(widget.userId),
    builder: (context, presence, _) =>
        widget.builder(context, presence ?? widget.initial),
  );
}
