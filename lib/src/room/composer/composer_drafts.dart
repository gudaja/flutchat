import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:rc_core/rc_core.dart';

/// Klucz szkicu: pokój albo wątek w pokoju.
String draftKey(String rid, String? threadId) =>
    threadId == null ? rid : '$rid/$threadId';

/// Szkic na liście pokoi: tekst i czy to szkic w wątku.
typedef ListDraft = ({String text, bool thread});

/// Szkice pól wiadomości, osobno dla każdego pokoju i wątku ([draftKey]), jak `useDraft`
/// w Rocket.Chat 9.1.2: zapamiętane w bazie konta (wracają po restarcie, wylogowanie je
/// usuwa) i na serwerze (`rooms.saveDraft`), skąd widzą je inne urządzenia. Na serwer szkic
/// idzie z opóźnieniem po ostatniej zmianie i przy zamknięciu pola, nie po każdym znaku;
/// szkic z pokoju szyfrowanego nigdy.
///
/// Szkic zmieniony na innym urządzeniu wygrywa z tym z urządzenia: zapamiętany szkic pamięta,
/// od którego szkicu serwera wyszedł. Aplikacja tworzy jeden obiekt na konto.
class ComposerDrafts {
  ComposerDrafts({
    this._store,
    this._api,
    Stream<List<RoomEntry>>? rooms,
    this.saveDelay = const Duration(milliseconds: 300),
    this.serverDelay = const Duration(seconds: 3),
  }) {
    final roomsSeen = Completer<void>();
    _rooms = rooms?.listen((entries) {
      _onRooms(entries);
      if (!roomsSeen.isCompleted) roomsSeen.complete();
    }, onError: (Object _) {});
    if (rooms == null) roomsSeen.complete();
    ready = Future.wait([_load(), roomsSeen.future]).then((_) {
      _ready = true;
      _refreshMarks();
    });
  }

  /// Zapis w bazie po ostatniej zmianie.
  final Duration saveDelay;

  /// Zapis na serwerze po ostatniej zmianie.
  final Duration serverDelay;

  final DraftRepository? _store;
  final RcDraftsApi? _api;
  StreamSubscription<List<RoomEntry>>? _rooms;

  /// Kończy się po wczytaniu szkiców z bazy i pierwszej liście pokoi (szkice serwera).
  late final Future<void> ready;

  /// Do [ready] szkiców serwera jeszcze nie znamy, więc zapamiętany szkic nie przegrywa.
  bool _ready = false;

  final _local = <String, StoredDraft>{};
  var _server = <String, String>{};

  /// Pokoje szyfrowane i wszystkie znane z listy.
  var _encrypted = <String>{};
  var _known = <String>{};

  final _saveTimers = <String, Timer>{};
  final _serverTimers = <String, Timer>{};
  final _marks = <String, ValueNotifier<ListDraft?>>{};
  final _quotes = <String, List<String>>{};
  final _quotesAdded = StreamController<String>.broadcast(sync: true);
  bool _closed = false;

  Future<void> _load() async {
    final stored = await _store?.readDrafts() ?? const {};
    for (final MapEntry(:key, :value) in stored.entries) {
      // Zmiany sprzed wczytania są nowsze.
      _local.putIfAbsent(key, () => value);
    }
    _refreshMarks();
  }

  void _onRooms(List<RoomEntry> entries) {
    final server = <String, String>{};
    final encrypted = <String>{};
    for (final entry in entries) {
      final subscription = entry.subscription;
      final draft = subscription.draft;
      if (draft != null && draft.isNotEmpty) server[entry.rid] = draft;
      for (final MapEntry(:key, :value) in subscription.threadDrafts.entries) {
        if (value.isNotEmpty) server[draftKey(entry.rid, key)] = value;
      }
      if (entry.room?.encrypted ?? false) encrypted.add(entry.rid);
    }
    _server = server;
    _encrypted = encrypted;
    // Bez zapisanego pokoju nie wiadomo, czy jest szyfrowany.
    _known = {
      for (final entry in entries)
        if (entry.room != null) entry.rid,
    };
    _refreshMarks();
  }

  static String _ridOf(String key) => key.split('/').first;

  String _effective(String key) {
    final local = _local[key];
    final encrypted = _encrypted.contains(_ridOf(key));
    final server = encrypted ? null : _server[key];
    if (local == null) return server ?? '';
    if (encrypted || !_ready || local.base == server) return local.text;
    return server ?? '';
  }

  /// Szkic do pokazania w polu.
  String read(String key) {
    final local = _local[key];
    if (local != null &&
        _ready &&
        !_encrypted.contains(_ridOf(key)) &&
        local.base != _server[key]) {
      // Na innym urządzeniu szkic zmieniono po naszym zapisie: obowiązuje ten z serwera.
      _local.remove(key);
      _save(key, now: true);
    }
    return _effective(key);
  }

  /// Zmiana tekstu pola.
  void write(String key, String text) {
    if (_closed) return;
    final rid = _ridOf(key);
    final base = _local.containsKey(key)
        ? _local[key]!.base
        : _encrypted.contains(rid)
        ? null
        : _server[key];
    if (text.isEmpty && base == null) {
      if (_local.remove(key) == null) return;
    } else {
      if (_local[key]?.text == text) return;
      _local[key] = (text: text, base: base);
    }
    if (_store != null) _save(key);
    if (_api != null) {
      _serverTimers.remove(key)?.cancel();
      _serverTimers[key] = Timer(serverDelay, () => flush(key));
    }
    _refreshMark(rid);
  }

  void _save(String key, {bool now = false}) {
    _saveTimers.remove(key)?.cancel();
    void save() => _store?.saveDraft(key, _local[key]);
    if (now) {
      save();
    } else {
      _saveTimers[key] = Timer(saveDelay, () {
        _saveTimers.remove(key);
        save();
      });
    }
  }

  /// Zapisuje szkic na serwerze od razu (pole się zamyka). Szkic z pokoju szyfrowanego
  /// albo nieznanego zostaje na urządzeniu.
  void flush(String key) {
    _serverTimers.remove(key)?.cancel();
    final api = _api;
    final local = _local[key];
    final rid = _ridOf(key);
    if (_closed ||
        api == null ||
        local == null ||
        local.text == (local.base ?? '') ||
        _encrypted.contains(rid) ||
        !_known.contains(rid)) {
      return;
    }
    final sent = local.text;
    final threadId = key.length > rid.length
        ? key.substring(rid.length + 1)
        : null;
    unawaited(
      api
          .saveDraft(rid, sent, threadId: threadId)
          .then((_) {
            final current = _local[key];
            if (_closed || current == null) return;
            final base = sent.isEmpty ? null : sent;
            if (current.text.isEmpty && base == null) {
              _local.remove(key);
            } else {
              _local[key] = (text: current.text, base: base);
            }
            _save(key, now: true);
          })
          .catchError((Object error) {
            // Zostaje na urządzeniu; następna zmiana albo zamknięcie pola spróbuje znowu.
            debugPrint('Szkic na serwerze: ${error.runtimeType}');
          }),
    );
  }

  /// Szkic pokoju albo jednego z jego wątków na liście pokoi; null bez szkicu.
  ValueListenable<ListDraft?> listDraft(String rid) =>
      _marks.putIfAbsent(rid, () => ValueNotifier(_listDraft(rid)));

  ListDraft? _listDraft(String rid) {
    final own = _effective(rid);
    if (own.isNotEmpty) return (text: own, thread: false);
    for (final key in {..._local.keys, ..._server.keys}) {
      if (key.startsWith('$rid/')) {
        final text = _effective(key);
        if (text.isNotEmpty) return (text: text, thread: true);
      }
    }
    return null;
  }

  void _refreshMark(String rid) => _marks[rid]?.value = _listDraft(rid);

  void _refreshMarks() {
    for (final rid in _marks.keys) {
      _refreshMark(rid);
    }
  }

  /// Cytat dla pola pokoju [rid] (np. „odpowiedz prywatnie”); pole go zabiera.
  void addQuote(String rid, String permalink) {
    final quotes = _quotes.putIfAbsent(rid, () => []);
    if (!quotes.contains(permalink)) quotes.add(permalink);
    _quotesAdded.add(rid);
  }

  /// Zabiera cytaty czekające na pole [key].
  List<String> takeQuotes(String key) => _quotes.remove(key) ?? const [];

  /// Klucze pól, dla których przybył cytat.
  Stream<String> get quotesAdded => _quotesAdded.stream;

  /// Zapisuje w bazie zmiany czekające na zapis; na serwer już nic nie idzie.
  Future<void> close() async {
    _closed = true;
    unawaited(_rooms?.cancel());
    for (final timer in _serverTimers.values) {
      timer.cancel();
    }
    for (final key in [..._saveTimers.keys]) {
      _save(key, now: true);
    }
    // Bez czekania: ekran znika dopiero po zamknięciu konta, a wstrzymany słuchacz nie może
    // zatrzymać wylogowania.
    unawaited(_quotesAdded.close());
    for (final mark in _marks.values) {
      mark.dispose();
    }
  }
}
