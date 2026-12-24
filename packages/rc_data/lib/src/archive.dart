import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_data/src/archive_auto.dart';
import 'package:rc_data/src/db/database.dart';
import 'package:rc_data/src/local_store.dart';
import 'package:rc_data/src/repositories.dart' show guard;
import 'package:rc_data/src/request_budget.dart';
import 'package:rc_data/src/sync_config.dart';
import 'package:rc_data/src/sync_engine.dart';

/// Lokalne archiwum konta (ARC-01) i pobieranie historii w tle (ARC-02).
///
/// Ustawienie i zlecenia pobierania są w `server_cache` ([ArchiveKeys]), więc znikają
/// razem z danymi konta przy wylogowaniu. Pobieranie idzie po jednym żądaniu, z przerwą
/// [SyncConfig.archiveRequestDelay], czeka na połączenie i zwalnia po odmowie z powodu
/// limitu żądań. Zaczyna od dolnej granicy osi pokoju (oś i jej znaczniki zostają bez
/// zmian), więc pobrane wiadomości leżą pod osią, dopóki ta do nich nie dojdzie. Pokoje
/// z odpowiedziami w wątkach są potem uzgadniane z serwerem od znaczników zapisanych na
/// początku pobierania (`chat.syncMessages`: zmiany, nowe wiadomości i usunięcia), po każdym
/// połączeniu i co [SyncConfig.archiveReconcileInterval], pokój po pokoju w tym samym tempie.
///
/// Włączone archiwum samo zleca pobranie każdego pokoju konta (ARC-07, `archive_auto.dart`):
/// po starcie i po każdej zmianie subskrypcji, bez zaproszeń i pokoi wyłączonych przez
/// użytkownika ([ArchiveKeys.skip]). Pokoje pobiera od najbliższych utraty historii, a runda
/// uzgadniania pomija pokoje bez zmian od poprzedniej, nie dłużej niż
/// [SyncConfig.archiveFullCheckInterval].
class SyncedMessageArchive implements MessageArchive {
  SyncedMessageArchive({
    required this._store,
    required this._engine,
    required this._rest,
    required this._realtime,
    required this._config,
    required this._budget,
    required this._settings,
    required this._onError,
    this._onRestored,
    this._username,
  });

  final LocalStore _store;
  final SyncEngine _engine;
  final RcRestApi _rest;
  final RcRealtime _realtime;
  final SyncConfig _config;

  /// Limit żądań `chat.syncMessages` w tle, wspólny ze sprawdzaniem usunięć dla szukania.
  final RequestBudget _budget;
  final ServerSettings Function() _settings;
  final ErrorReporter _onError;

  /// Po zapisie przywróconych wiadomości (np. odtworzenie kluczy plików szyfrowanych).
  final void Function()? _onRestored;

  /// Nazwa użytkownika konta: nazwa rozmowy bezpośredniej z pliku archiwum bez niej.
  final String? _username;

  /// Zlecenia pobierania prowadzone przez to połączenie z bazą. Ustawienie i zlecenia są
  /// w bazie ([ArchiveKeys]), więc ich zmiany z innej karty przeglądarki działają od razu.
  final _jobs = <String, _Job>{};
  final _progressChanges =
      StreamController<ArchiveDownloadProgress>.broadcast();
  var _waitingForNetwork = false;
  var _paused = false;

  bool _running = false;
  Future<void>? _loop;
  Completer<void> _wake = Completer<void>();
  bool _reconcileDue = false;

  /// Pokoje czekające na uzgodnienie w bieżącej rundzie (po kolei, po jednym żądaniu).
  final _toReconcile = <String>[];
  bool _busy = false;
  Timer? _reconcileTimer;
  StreamSubscription<RealtimeStatus>? _status;

  /// Pokoje wyłączone przez użytkownika ([ArchiveKeys.skip]).
  final _excluded = <String>{};

  /// Koniec ostatniej pełnej rundy uzgadniania.
  DateTime? _checkedAt;

  /// Bieżąca runda uzgadniania: czy objęła wszystkie pokoje bez błędu.
  bool _round = false;
  bool _roundFailed = false;

  /// Kolejność pobierania ([planDownloads]) i chwila jej ułożenia.
  List<String>? _order;
  DateTime? _orderAt;

  /// Obejmowanie nowych pokoi: zmiany subskrypcji, zaplanowane i trwające sprawdzenie.
  StreamSubscription<Object?>? _subscriptionChanges;
  bool _enrollDue = false;
  Future<void>? _enrolling;

  /// Pokoje ze zleceniem, których wiadomości zmieniły się od ostatniego liczenia
  /// ([ArchiveDownloadProgress.messages]), i liczenie zaplanowane po
  /// [SyncConfig.archiveCountDelay].
  final _uncounted = <String>{};
  Timer? _countTimer;
  Future<void>? _counting;
  StreamSubscription<Set<String>?>? _messageChanges;

  /// Pętla czeka na pracę (a nie odstęp między żądaniami).
  bool _idleWaiting = false;

  /// Na zmianę pobieranie i uzgadnianie, gdy czekają oba.
  bool _alternate = false;

  /// Coś czekało na pobranie: po końcu pobierania runda uzgadniania potwierdza aktualność.
  bool _downloading = false;

  Future<void> _loaded = Future.value();

  /// Wczytuje zlecenia (przed startem synchronizacji).
  Future<void> load() => _loaded = _load();

  Future<void> _load() async {
    _store.retention = (room) => RetentionPolicy.of(room, _settings());
    for (final row in await _rows().get()) {
      if (row.id == ArchiveKeys.paused) _paused = true;
      if (row.id == ArchiveKeys.checked) {
        _checkedAt = _time(int.tryParse(row.value));
      }
      if (_skipRid(row.id) case final rid?) _excluded.add(rid);
      final rid = _jobRid(row.id);
      final job = _Job.decode(row.value);
      if (rid != null && job != null) _jobs[rid] = job;
    }
  }

  SimpleSelectStatement<$ServerCacheTable, ServerCacheRow> _rows() =>
      _store.db.select(_store.db.serverCache)
        ..where((r) => r.kind.equals(ArchiveKeys.kind));

  static String? _jobRid(String id) {
    final prefix = ArchiveKeys.job('');
    return id.startsWith(prefix) ? id.substring(prefix.length) : null;
  }

  static String? _skipRid(String id) {
    final prefix = ArchiveKeys.skip('');
    return id.startsWith(prefix) ? id.substring(prefix.length) : null;
  }

  static DateTime? _time(int? ms) =>
      ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);

  @override
  Stream<bool> watchEnabled() => _rows()
      .watch()
      .map((rows) => rows.any((r) => r.id == ArchiveKeys.enabled))
      .distinct();

  @override
  Future<void> setEnabled({required bool enabled}) => guard(() async {
    await _loaded;
    await _put(ArchiveKeys.enabled, enabled ? 'true' : null);
    if (enabled) {
      _scheduleEnroll();
    } else {
      // Wyłączone archiwum nie pobiera: pobrane zostają jak zwykła pamięć podręczna.
      await cancelDownload();
    }
  });

  @override
  Stream<Set<String>> watchExcluded() {
    Set<String>? last;
    return _rows()
        .watch()
        .map((rows) => {for (final row in rows) ?_skipRid(row.id)})
        .where((rids) {
          final same =
              last != null &&
              last!.length == rids.length &&
              last!.containsAll(rids);
          last = rids;
          return !same;
        });
  }

  @override
  Future<void> setRoomExcluded(String rid, {required bool excluded}) =>
      guard(() async {
        await _loaded;
        await _put(ArchiveKeys.skip(rid), excluded ? 'true' : null);
        if (excluded) {
          _excluded.add(rid);
          await cancelDownload(rids: {rid});
        } else {
          _excluded.remove(rid);
          _scheduleEnroll();
        }
      });

  @override
  Future<void> clearArchived() => guard(_store.clearArchived);

  @override
  Stream<List<LeftRoom>> watchLeftRooms() => _store.watchLeftRooms();

  @override
  Future<void> deleteLeftRoom(String rid) => guard(() async {
    if (await _store.isLeftRoom(rid)) await _store.forgetRoom(rid);
  });

  /// Przywracany plik: chwila zapisu i zamiana `archivedAt` wiadomości pokoi, które są tu
  /// w innym stanie niż w pliku ([LocalStore.restoreRows]).
  DateTime? _exportedAt;
  final _rewrite = <String, (int?, int?)>{};

  @override
  void beginRestore({DateTime? exportedAt}) {
    _exportedAt = exportedAt;
    _rewrite.clear();
  }

  @override
  Future<Set<String>> lockedFileMessages(Set<String> ids) =>
      guard(() => _store.lockedFileMessages(ids));

  @override
  Future<void> download({Set<String>? rids}) => guard(() async {
    await _loaded;
    final targets =
        rids ??
        {
          for (final row
              in await _store.db.select(_store.db.subscriptions).get())
            row.rid,
        };
    for (final rid in targets) {
      if (rids == null && _excluded.contains(rid)) continue;
      final current = _jobs[rid];
      if (current != null && !current.partial) continue;
      // Pokój z przywróconego pliku pobiera całą historię, a potem uzgadnia od znaczników
      // z pliku.
      final job = _Job()
        ..updated = current?.updated
        ..deleted = current?.deleted;
      _jobs[rid] = job;
      await _put(ArchiveKeys.job(rid), job.encode());
    }
    _emitProgress();
    _poke();
  });

  @override
  Future<void> cancelDownload({Set<String>? rids}) => guard(() async {
    await _loaded;
    // Także zlecenia innej karty przeglądarki: zapis postępu ich nie przywróci ([_save]).
    final targets =
        rids ??
        {
          ..._jobs.keys,
          for (final row in await _rows().get()) ?_jobRid(row.id),
        };
    for (final rid in targets) {
      _jobs.remove(rid);
      await _put(ArchiveKeys.job(rid), null);
    }
    // Bez zleceń nie ma czego wstrzymywać: następne pobieranie rusza od razu.
    if (rids == null) await _setPaused(paused: false);
    _emitProgress();
  });

  @override
  Future<void> setDownloadPaused({required bool paused}) => guard(() async {
    await _loaded;
    await _setPaused(paused: paused);
    _emitProgress();
    _poke();
  });

  Future<void> _setPaused({required bool paused}) async {
    _paused = paused;
    await _put(ArchiveKeys.paused, paused ? 'true' : null);
  }

  @override
  Future<LocalStorageUsage> usage() => guard(() async {
    final db = _store.db;
    final counts = await db
        .customSelect(
          'SELECT COUNT(*) AS messages, COUNT(archived_at) AS archived '
          'FROM messages',
          readsFrom: {db.messages},
        )
        .getSingle();
    Future<int> pragma(String name) async =>
        (await db.customSelect('PRAGMA $name').getSingle()).data.values.first
            as int;
    return LocalStorageUsage(
      messages: counts.read<int>('messages'),
      archived: counts.read<int>('archived'),
      bytes: await pragma('page_count') * await pragma('page_size'),
    );
  });

  @override
  Stream<KeptFilesSettings> watchFileSettings() => _rows().watch().map((rows) {
    final value = rows
        .where((r) => r.id == ArchiveKeys.files)
        .firstOrNull
        ?.value;
    return value == null
        ? const KeptFilesSettings()
        : KeptFilesSettings.fromJson(jsonDecode(value) as Map<String, Object?>);
  }).distinct();

  @override
  Future<void> setFileSettings(KeptFilesSettings settings) =>
      guard(() => _put(ArchiveKeys.files, jsonEncode(settings.toJson())));

  @override
  Future<MessagesPage> messagesWithFiles({String? next, int limit = 100}) =>
      guard(() => _store.messagesWithFiles(next: next, limit: limit));

  @override
  Future<Set<String>> missingMessages(Set<String> ids) =>
      guard(() => _store.missingMessages(ids));

  @override
  Stream<ArchiveBatch> exportBatches({int size = 500}) async* {
    await _loaded;
    final rooms = <Json>[];
    for (final room in await guard(_store.exportRooms)) {
      final job = _jobs[room.id];
      final sync = await guard(() => _store.roomSync(room.id));
      final updated = job?.updated ?? sync?.updatedCursor;
      final deleted = job?.deleted ?? sync?.deletedCursor ?? updated;
      rooms.add({
        'room': _exportedRoom(room),
        'updated': ?updated,
        'deleted': ?deleted,
        'downloaded':
            job != null &&
            !job.partial &&
            !job.once &&
            job.phase == ArchiveDownloadPhase.done,
      });
      if (rooms.length == size) {
        yield ArchiveBatch(rooms: [...rooms]);
        rooms.clear();
      }
    }
    if (rooms.isNotEmpty) yield ArchiveBatch(rooms: rooms);
    // Opuszczone pokoje przed wiadomościami: przywracanie wiadomości ich potrzebuje.
    final left = await guard(_store.exportLeft);
    if (left.isNotEmpty) yield ArchiveBatch(left: left);
    String? after;
    while (true) {
      final rows = await guard(() => _store.exportMessages(after, size));
      if (rows.isEmpty) return;
      yield ArchiveBatch(messages: [for (final row in rows) _exported(row)]);
      after = rows.last.id;
    }
  }

  /// Wiersz do eksportu: bez kluczy plików szyfrowanych (`encryption` w załącznikach
  /// odszyfrowanej wiadomości, także ostatniej wiadomości pokoju). Puste `encryption`
  /// zostaje: plik jest szyfrowany, więc bez klucza jest niedostępny, a nie zwykłym plikiem.
  static Json _exported(MessageRow row) {
    final json = row.toJson();
    if (row.e2e == null) return json;
    return json..['json'] = _withoutFileKeys(row.json);
  }

  static Json _exportedRoom(RoomRow row) {
    final json = row.toJson();
    if (row.lastMessageE2e == null) return json;
    return json..['json'] = _withoutFileKeys(row.json);
  }

  static String _withoutFileKeys(String source) {
    if (!source.contains('"encryption"')) return source;
    Object? strip(Object? value) => switch (value) {
      final Map<String, Object?> map => {
        for (final MapEntry(:key, :value) in map.entries)
          key: key == 'encryption' ? const <String, Object?>{} : strip(value),
      },
      final List<Object?> list => [for (final item in list) strip(item)],
      _ => value,
    };
    return jsonEncode(strip(jsonDecode(source)));
  }

  @override
  Future<int> restoreBatch(ArchiveBatch batch) => guard(() async {
    await _loaded;
    final rooms = [
      for (final entry in batch.rooms) RoomRow.fromJson(entry['room']! as Json),
    ];
    if (batch.left.isNotEmpty) {
      _rewrite.addAll(await _store.restoreLeft(batch.left));
    }
    if (rooms.isNotEmpty) {
      _rewrite.addAll(
        await _store.leaveRestored(
          rooms,
          at: (_exportedAt ?? _store.now()).millisecondsSinceEpoch,
          username: _username,
          jobs: {
            for (final entry in batch.rooms)
              if (_Job.restored(entry) case final job?)
                (entry['room']! as Json)['id']! as String: job.encode(),
          },
        ),
      );
    }
    final added = await _store.restoreRows(rooms, [
      for (final row in batch.messages) MessageRow.fromJson(row),
    ], archivedAt: _rewrite);
    // Przywrócone wiadomości mają zostać, także gdy serwer usunie je po terminie.
    if (batch.messages.isNotEmpty) {
      await _put(ArchiveKeys.enabled, 'true');
      _scheduleEnroll();
      _onRestored?.call();
      // Licznik pobranych od razu z przywróconymi (pokoje przyszły w porcji przed nimi).
      for (final rid in {
        for (final row in batch.messages) row['rid']! as String,
      }) {
        if (_jobs[rid] case final job?) {
          job.messages = await _store.roomMessageCount(rid);
          await _save(rid, job);
        }
      }
    }
    // Przywrócone pokoje są uzgadniane z serwerem od znaczników z eksportu jak pobrane:
    // zmiany i usunięcia z czasu między eksportem a przywróceniem.
    var jobs = false;
    for (final entry in batch.rooms) {
      final rid = (entry['room']! as Json)['id']! as String;
      final job = _Job.restored(entry);
      if (_jobs.containsKey(rid) || _rewrite.containsKey(rid) || job == null) {
        continue;
      }
      job.messages = await _store.roomMessageCount(rid);
      _jobs[rid] = job;
      await _put(ArchiveKeys.job(rid), job.encode());
      jobs = true;
    }
    if (jobs) {
      _reconcileDue = true;
      _emitProgress();
      _poke();
      _scheduleEnroll();
    }
    return added;
  });

  @override
  Stream<ArchiveDownloadProgress> watchDownload() async* {
    await _loaded;
    yield _progress;
    yield* _progressChanges.stream;
  }

  ArchiveDownloadProgress get _progress => ArchiveDownloadProgress(
    rooms: {
      for (final MapEntry(key: rid, value: job) in _jobs.entries)
        if (!job.partial && !job.once)
          rid: RoomDownloadProgress(
            rid: rid,
            phase: job.phase,
            messages: job.messages,
            threadsLeft: job.threads.length,
          ),
    },
    waitingForNetwork: _waitingForNetwork,
    paused: _paused,
    checkedAt: _checkedAt,
  );

  void _emitProgress() {
    if (!_progressChanges.isClosed) _progressChanges.add(_progress);
  }

  /// Czy pobieranie i uzgadnianie nic nie robią. Do testów.
  bool get isIdle =>
      !_running ||
      (_enrolling == null && !_busy && _paused) ||
      (_enrolling == null &&
          !_busy &&
          !(_reconcileDue && _jobs.isNotEmpty) &&
          _toReconcile.isEmpty &&
          _jobs.values.every((job) => job.phase == ArchiveDownloadPhase.done));

  // --- Praca w tle ---

  void start() {
    if (_running) return;
    _running = true;
    _reconcileDue = true;
    _status = _realtime.statusChanges.listen((status) {
      if (status == RealtimeStatus.connected) {
        _reconcileDue = true;
        _poke();
      }
    });
    _reconcileTimer = Timer.periodic(_config.archiveReconcileInterval, (_) {
      _reconcileDue = true;
      _poke();
    });
    _subscriptionChanges = _store.db
        .tableUpdates(TableUpdateQuery.onTable(_store.db.subscriptions))
        .listen((_) => _scheduleEnroll());
    _messageChanges = _store.messageChanges.listen(_messagesChanged);
    _loop = _run();
    _scheduleEnroll();
  }

  /// Zatrzymuje pracę w tle. Pętla czekająca na połączenie kończy się dopiero po
  /// zatrzymaniu synchronizacji, więc konto czeka na [stopped] po niej.
  Future<void> stop() async {
    if (!_running) return;
    _running = false;
    _reconcileTimer?.cancel();
    await _status?.cancel();
    await _subscriptionChanges?.cancel();
    _subscriptionChanges = null;
    await _messageChanges?.cancel();
    _countTimer?.cancel();
    _countTimer = null;
    _poke();
    await _enrolling;
    await _counting;
  }

  Future<void> get stopped => _loop ?? Future.value();

  /// Zapomina zlecenia (po usunięciu danych konta).
  void forget() {
    _jobs.clear();
    _paused = false;
    _excluded.clear();
    _checkedAt = null;
    _order = null;
  }

  Future<void> close() async {
    await stop();
    await stopped;
    await _progressChanges.close();
  }

  void _poke() {
    if (!_wake.isCompleted) _wake.complete();
  }

  /// Budzi pętlę czekającą na pracę, ale nie skraca odstępu między żądaniami.
  void _wakeIfIdle() {
    if (_idleWaiting) _poke();
  }

  /// Licznik pobranych mówi, ile wiadomości pokoju jest w bazie, także po uzgodnieniu,
  /// powrocie do pokoju i wiadomościach na żywo. Null (zapis innej karty przeglądarki)
  /// pomija: jej zlecenia liczy ona, a własne zapisy też przychodzą tu z pokojami.
  void _messagesChanged(Set<String>? rids) {
    if (rids == null) return;
    _uncounted.addAll(rids.where(_jobs.containsKey));
    if (_uncounted.isEmpty || !_running) return;
    _countTimer ??= Timer(_config.archiveCountDelay, () {
      _countTimer = null;
      _counting = _count();
    });
  }

  Future<void> _count() async {
    final rids = _uncounted.toList();
    _uncounted.clear();
    try {
      for (final rid in rids) {
        final job = _jobs[rid];
        if (job == null) continue;
        final count = await _store.roomMessageCount(rid);
        if (count == job.messages) continue;
        job.messages = count;
        await _save(rid, job);
      }
    } on Object catch (error, stackTrace) {
      if (!_store.isWiped) _onError(error, stackTrace);
    }
  }

  // --- Automat (ARC-07) ---

  /// Sprawdza wkrótce, czy włączone archiwum obejmuje wszystkie pokoje konta.
  void _scheduleEnroll() {
    if (!_running) return;
    _enrollDue = true;
    _enrolling ??= _enrollAll();
  }

  Future<void> _enrollAll() async {
    try {
      await _loaded;
      while (_enrollDue && _running) {
        _enrollDue = false;
        try {
          await _enroll();
        } on Object catch (error, stackTrace) {
          if (!_store.isWiped) _onError(error, stackTrace);
        }
      }
    } finally {
      _enrolling = null;
    }
  }

  /// Zleca pobranie pokoi konta, których jeszcze nie pobiera, i przestaje pobierać pokoje
  /// opuszczone, zaproszenia i pokoje wyłączone (także w innej karcie przeglądarki).
  Future<void> _enroll() async {
    if (_store.isWiped) return;
    final db = _store.db;
    final enabled =
        await (db.select(db.serverCache)..where(
              (r) =>
                  r.kind.equals(ArchiveKeys.kind) &
                  r.id.equals(ArchiveKeys.enabled),
            ))
            .getSingleOrNull() !=
        null;
    // Powrót do opuszczonego pokoju (ARC-09): zlecenie i znaczniki z chwili opuszczenia
    // scalają zachowaną historię z serwerem. Pokój wyłączony dostaje zlecenie tylko na
    // uzgodnienie czasu nieobecności ([_Job.once]). Zlecenie powstaje także po zatrzymaniu
    // archiwum w trakcie tej pętli: zdjęcie ochrony bez niego oddałoby zachowaną historię
    // zapominaniu, a zapisane czeka na następne uruchomienie.
    var rejoined = false;
    for (final rid in await _store.rejoinedRooms()) {
      _Job? job;
      await _store.takeRejoined(
        rid,
        job: enabled
            ? (info) => (job = _Job.rejoined(
                info,
                once: _excluded.contains(rid),
              )).encode()
            : null,
      );
      if (job case final job?) {
        _jobs[rid] = job;
        job.messages = await _store.roomMessageCount(rid);
        await _save(rid, job);
        // Zmiany i usunięcia z czasu nieobecności uzgadnia od razu, nie w następnej rundzie.
        if (!_toReconcile.contains(rid)) _toReconcile.add(rid);
        rejoined = true;
      }
    }
    if (rejoined) {
      _order = null;
      _emitProgress();
      _wakeIfIdle();
    }
    if (!enabled) return;
    final account = await accountRooms(
      _store,
      candidate: (rid) => !_jobs.containsKey(rid) && !_excluded.contains(rid),
    );
    final add = {
      for (final rid in account.rooms)
        if (!_jobs.containsKey(rid) &&
            !_excluded.contains(rid) &&
            !account.invites.contains(rid))
          rid,
    };
    // Bez listy pokoi z serwera brak subskrypcji nie znaczy, że pokój opuszczono.
    final listed = await _store.mark(MarkKeys.subscriptions) != null;
    final drop = {
      for (final MapEntry(key: rid, value: job) in _jobs.entries)
        if ((listed && !account.rooms.contains(rid)) ||
            account.invites.contains(rid) ||
            (_excluded.contains(rid) && !job.once))
          rid,
    };
    if (add.isNotEmpty) {
      // Wpisy innej karty przeglądarki zostają: tę pracę prowadzi ona.
      final rows = await _rows().get();
      final taken = <String>{};
      for (final row in rows) {
        if (_jobRid(row.id) case final rid?) taken.add(rid);
        if (_skipRid(row.id) case final rid?) {
          _excluded.add(rid);
          taken.add(rid);
        }
      }
      add.removeAll(taken);
      final jobs = {for (final rid in add) rid: _Job()};
      if (jobs.isNotEmpty && !_store.isWiped && _running) {
        await db.batch((batch) {
          batch.insertAll(db.serverCache, [
            for (final MapEntry(key: rid, value: job) in jobs.entries)
              ServerCacheCompanion.insert(
                kind: ArchiveKeys.kind,
                id: ArchiveKeys.job(rid),
                value: job.encode(),
              ),
          ], mode: InsertMode.insertOrIgnore);
        });
        _jobs.addAll(jobs);
        _order = null;
        _emitProgress();
        _wakeIfIdle();
      }
    }
    if (drop.isNotEmpty) await cancelDownload(rids: drop);
    // Pokoje z przywróconego pliku bez całej historii: automat pobiera resztę.
    final partial = {
      for (final MapEntry(key: rid, value: job) in _jobs.entries)
        if (job.partial && account.rooms.contains(rid)) rid,
    };
    if (partial.isNotEmpty) {
      _order = null;
      await download(rids: partial);
    }
  }

  /// Następny pokój do pobrania według kolejki ([planDownloads]), układanej na nowo po
  /// zmianie zleceń i co 10 minut (termin pokoju w toku tylko się przybliża).
  Future<(String, _Job)> _next(List<(String, _Job)> pending) async {
    if (pending.length == 1) return pending.first;
    final now = _store.now();
    var order = _order;
    final at = _orderAt;
    if (order == null ||
        at == null ||
        now.difference(at) > const Duration(minutes: 10)) {
      try {
        order = await planDownloads(_store, [for (final p in pending) p.$1]);
      } on Object catch (error, stackTrace) {
        if (!_store.isWiped) _onError(error, stackTrace);
        order = const [];
      }
      _order = order;
      _orderAt = now;
    }
    final byRid = {for (final p in pending) p.$1: p};
    for (final rid in order) {
      if (byRid[rid] case final next?) return next;
    }
    _order = null;
    return pending.first;
  }

  /// Runda uzgadniania najpierw bierze pokoje, którym najbliżej do usunięcia wiadomości
  /// przez serwer ([planDownloads]): po dłuższej przerwie (np. po starcie) to, co zaraz
  /// zniknie, jest uzgadniane, zanim zniknie.
  Future<void> _orderRound() async {
    if (_toReconcile.length < 2) return;
    try {
      final order = await planDownloads(_store, _toReconcile);
      _toReconcile
        ..clear()
        ..addAll(order);
    } on Object catch (error, stackTrace) {
      if (!_store.isWiped) _onError(error, stackTrace);
    }
  }

  /// Pełne sprawdzenie pokoju bez zmian ([_unchanged]) raz na
  /// [SyncConfig.archiveFullCheckInterval], po minięciu stałej dla pokoju pory w tym
  /// okresie: pokoje sprawdzone w jednej rundzie (np. pierwszej po starcie) rozkładają się
  /// na kolejne rundy, zamiast co dobę przychodzić naraz, i żaden nie jest sprawdzany
  /// częściej.
  bool _fullCheckDue(String rid, DateTime checked) {
    var hash = 0;
    for (final unit in rid.codeUnits) {
      hash = (hash * 31 + unit) & 0x3fffffff;
    }
    final interval = _config.archiveFullCheckInterval.inMilliseconds;
    final phase = hash % interval;
    int period(DateTime at) => (at.millisecondsSinceEpoch - phase) ~/ interval;
    return period(_store.now()) > period(checked);
  }

  /// Runda uzgadniania może pominąć pokój: nie ma znaczników (pobieranie nie ruszyło) albo
  /// od ostatniego uzgodnienia subskrypcja i pokój się nie zmieniły i nie minęła doba. Tylko
  /// po uzgodnieniu listy pokoi z serwerem w tym połączeniu.
  Future<bool> _unchanged(String rid) async {
    final job = _jobs[rid];
    if (job != null && job.once) return false;
    if (job == null || job.updated == null || job.deleted == null) return true;
    final seen = job.seen;
    final checked = _time(job.checkedAt);
    if (seen == null || checked == null || !_engine.roomListLive) return false;
    if (_fullCheckDue(rid, checked)) return false;
    return await roomFingerprint(_store, rid) == seen;
  }

  /// Po zdjęciu pokoju z rundy: koniec rundy bez błędów przy pobranych wszystkich pokojach
  /// zapisuje chwilę, w której historia była aktualna.
  Future<void> _reconciled(String rid, {bool failed = false}) async {
    _toReconcile.remove(rid);
    if (failed) _roundFailed = true;
    if (!_round || _toReconcile.isNotEmpty) return;
    _round = false;
    final complete =
        !_roundFailed &&
        _jobs.isNotEmpty &&
        _jobs.values.every((job) => job.phase == ArchiveDownloadPhase.done);
    _roundFailed = false;
    if (!complete) return;
    _checkedAt = _store.now();
    await _put(ArchiveKeys.checked, '${_checkedAt!.millisecondsSinceEpoch}');
    _emitProgress();
  }

  Future<void> _run() async {
    while (_running) {
      if (_reconcileDue) {
        _reconcileDue = false;
        final queued = _toReconcile.toSet();
        _toReconcile.addAll(_jobs.keys.where((rid) => !queued.contains(rid)));
        if (_toReconcile.isNotEmpty) {
          _round = true;
          await _orderRound();
        }
      }
      _toReconcile.removeWhere((rid) => !_jobs.containsKey(rid));
      final pending = [
        if (!_paused)
          for (final MapEntry(key: rid, value: job) in _jobs.entries)
            if (job.phase != ArchiveDownloadPhase.done) (rid, job),
      ];
      if (pending.isNotEmpty) {
        _downloading = true;
      } else if (_downloading && !_paused) {
        _downloading = false;
        _reconcileDue = true;
        continue;
      }
      if (pending.isEmpty && (_paused || _toReconcile.isEmpty)) {
        if (_round) await _reconciled('');
        _wake = Completer<void>();
        _idleWaiting = true;
        await _wake.future;
        _idleWaiting = false;
        continue;
      }
      // Długie pobieranie (np. setki pokoi) nie wstrzymuje uzgadniania pobranych.
      final both = pending.isNotEmpty && _toReconcile.isNotEmpty;
      if (both) _alternate = !_alternate;
      final download = pending.isNotEmpty && !(both && _alternate);
      final (rid, job) = download
          ? await _next(pending)
          : (_toReconcile.first, null);
      if (!download) {
        _busy = true;
        try {
          // Odcisk pokoju w bazie znaczy coś dopiero po uzgodnieniu listy pokoi.
          await _whenConnected();
          if (!_running) break;
          if (!_engine.roomListLive) {
            await _pause(_config.retryDelay);
            continue;
          }
          if (await _unchanged(rid)) {
            await _reconciled(rid);
            continue;
          }
        } finally {
          _busy = false;
        }
      }
      var delay = _config.archiveRequestDelay;
      _busy = true;
      try {
        await _whenConnected();
        if (!_running) break;
        if (job != null) {
          await _step(rid, job);
        } else {
          await _reconcile(rid);
          await _reconciled(rid);
        }
      } on RcRateLimitedException catch (error) {
        delay = error.retryAfter ?? _config.archiveRateLimitWait;
      } on RcNetworkException {
        // Spróbuje ponownie po połączeniu.
        delay = _config.retryDelay;
      } on RcException catch (error) {
        if (error is RcUnauthorizedException ||
            (error is RcApiException && (error.statusCode ?? 0) >= 500)) {
          // Chwilowa awaria serwera albo odnawiana sesja: ten sam krok później.
          delay = _config.archiveRateLimitWait;
        } else if (download) {
          // Odmowa serwera (np. brak dostępu do pokoju): ten pokój nie będzie pobierany.
          await _finish(rid);
        } else {
          await _reconciled(rid, failed: true);
        }
      } on Object catch (error, stackTrace) {
        _onError(error, stackTrace);
        if (download) {
          await _finish(rid);
        } else {
          await _reconciled(rid, failed: true);
        }
      } finally {
        _busy = false;
      }
      await _pause(delay);
    }
  }

  Future<void> _pause(Duration delay) async {
    if (delay == Duration.zero) {
      await Future<void>.delayed(Duration.zero);
      return;
    }
    _wake = Completer<void>();
    await Future.any([Future<void>.delayed(delay), _wake.future]);
  }

  Future<void> _whenConnected() async {
    if (_engine.isConnected) return;
    _waitingForNetwork = true;
    _emitProgress();
    try {
      await _engine.whenConnected();
    } on RcNetworkException {
      // Zatrzymanie synchronizacji: pętla kończy się po sprawdzeniu `_running`.
    } finally {
      _waitingForNetwork = false;
      _emitProgress();
    }
  }

  Future<void> _finish(String rid) async {
    final job = _jobs[rid];
    if (job == null) return;
    job
      ..phase = ArchiveDownloadPhase.done
      ..older = null
      ..threads.clear();
    await _save(rid, job);
  }

  /// Jeden krok pobierania pokoju: jedno żądanie.
  Future<void> _step(String rid, _Job job) async {
    if (!await _store.hasSubscription(rid) || await _store.isInvited(rid)) {
      // Pokój opuszczony albo zaproszenie bez odpowiedzi.
      await cancelDownload(rids: {rid});
      return;
    }
    switch (job.phase) {
      case ArchiveDownloadPhase.history when !job.started:
        await _engine.ensureRoomState(rid);
        final state = await _store.roomSync(rid);
        if (state == null) {
          await _finish(rid);
          return;
        }
        if (job.updated == null) {
          // Znaczniki od tej chwili: pokój bez zmian od niej nie wymaga uzgodnienia.
          job
            ..seen = await roomFingerprint(_store, rid)
            ..checkedAt = _store.now().millisecondsSinceEpoch;
        }
        job
          ..started = true
          // Pierwsza strona (z otwarcia pokoju albo pobrana teraz) też jest pobraną historią.
          ..messages = await _store.roomMessageCount(rid)
          ..older = state.hasOlder ? state.olderCursor : null
          ..updated ??= state.updatedCursor
          ..deleted ??= state.deletedCursor ?? state.updatedCursor;
        if (job.older == null) await _startThreads(rid, job);
      case ArchiveDownloadPhase.history:
        final older = job.older;
        final page = await _rest.history(
          rid,
          count: _config.archivePageSize,
          older: older,
        );
        await _store.upsertMessages(page.messages, fromHistory: true);
        // Z bazy, nie z sumy stron: strony zachodzą na siebie na styku, a odpowiedzi
        // pokazane też na kanale przychodzą drugi raz w wątku.
        job.messages = await _store.roomMessageCount(rid);
        final more =
            page.older != null &&
            page.older != older &&
            page.messages.isNotEmpty;
        job.older = more ? page.older : null;
        if (!more) await _startThreads(rid, job);
      case ArchiveDownloadPhase.threads:
        if (job.threads.isEmpty) {
          job.phase = ArchiveDownloadPhase.done;
          break;
        }
        final threadId = job.threads.first;
        final page = await _rest.threadMessages(
          threadId,
          count: _config.archivePageSize,
          offset: job.offset,
          newestFirst: false,
        );
        final replies = [
          for (final m in page.messages)
            if (m.rid == rid) m,
        ];
        await _store.upsertMessages(replies, fromHistory: true);
        job.messages = await _store.roomMessageCount(rid);
        final read = job.offset + page.messages.length;
        if (page.messages.length < _config.archivePageSize ||
            (page.total != null && read >= page.total!)) {
          job
            ..threads.removeAt(0)
            ..offset = 0;
        } else {
          job.offset = read;
        }
      case ArchiveDownloadPhase.done:
        return;
    }
    await _save(rid, job);
  }

  Future<void> _startThreads(String rid, _Job job) async {
    job
      ..phase = ArchiveDownloadPhase.threads
      ..offset = 0
      ..threads.clear()
      ..threads.addAll(await _store.threadParents(rid));
  }

  /// Uzgadnia pobrany pokój z serwerem od znaczników zlecenia. Dopisuje też wiadomości
  /// wysłane, gdy urządzenie nie miało połączenia (bez otwarcia pokoju nic innego ich nie
  /// pobierze, a serwer może je usunąć po terminie).
  Future<void> _reconcile(String rid) async {
    final job = _jobs[rid];
    var updated = job?.updated;
    var deleted = job?.deleted;
    if (job == null || ((updated == null || deleted == null) && !job.once)) {
      return;
    }
    if (!await _store.hasSubscription(rid) || await _store.isInvited(rid)) {
      await cancelDownload(rids: {rid});
      return;
    }
    if (updated == null || deleted == null) return _endOnce(rid);
    final seen = await roomFingerprint(_store, rid);
    final checkedAt = _store.now().millisecondsSinceEpoch;
    updated = await _changes(
      updated,
      (cursor) => _rest.updatedMessages(
        rid,
        cursor: cursor,
        count: _config.syncPageSize,
      ),
      (page) async {
        await _store.upsertMessages(page.updated, fromHistory: true);
        return [
          for (final m in page.updated)
            (m.updatedAt ?? m.ts).millisecondsSinceEpoch,
        ];
      },
    );
    await _pause(_config.archiveRequestDelay);
    deleted = await _changes(
      deleted,
      (cursor) => _rest.deletedMessages(
        rid,
        cursor: cursor,
        count: _config.syncPageSize,
      ),
      (page) async {
        await _store.tombstone(
          rid,
          page.deleted.map((d) => d.id),
          deletedAt: {for (final d in page.deleted) d.id: d.deletedAt},
        );
        return [
          for (final d in page.deleted) d.deletedAt.millisecondsSinceEpoch,
        ];
      },
    );
    job
      ..updated = updated
      ..deleted = deleted
      ..seen = seen
      ..checkedAt = checkedAt;
    await _save(rid, job);
    if (job.once) await _endOnce(rid);
  }

  /// Koniec zlecenia pokoju wyłączonego po powrocie ([_Job.once]). Najpierw stan
  /// synchronizacji pokoju: jego najnowsza strona zapomina odpowiedzi w wątkach bez okna
  /// tylko w pokoju bez zlecenia, a potem pokój ma znaczniki i jest jak każdy wyłączony.
  Future<void> _endOnce(String rid) async {
    await _engine.ensureRoomState(rid);
    await cancelDownload(rids: {rid});
  }

  /// Wszystkie strony `chat.syncMessages` od znacznika [from] z zakładką; zwraca nowy
  /// znacznik (najpóźniejszy czas zmiany).
  Future<int> _changes(
    int from,
    Future<MessageChangesPage> Function(String cursor) fetch,
    Future<List<int>> Function(MessageChangesPage page) apply,
  ) async {
    var newest = from;
    var cursor = '${from - _config.overlap.inMilliseconds}';
    while (await _turn()) {
      final page = await fetch(cursor);
      for (final time in await apply(page)) {
        if (time > newest) newest = time;
      }
      final next = page.next;
      if (next == null) break;
      // Grupa o jednym czasie większa niż strona: dalej od następnego ms.
      cursor = next == cursor ? '${(int.tryParse(cursor) ?? from) + 1}' : next;
      await _pause(_config.archiveRequestDelay);
    }
    return newest;
  }

  /// Czeka na miejsce w limicie żądań w tle; fałsz po zatrzymaniu.
  Future<bool> _turn() async {
    while (_running) {
      final wait = _budget.reserve();
      if (wait == null) return true;
      await _pause(wait);
    }
    return false;
  }

  /// Zapisuje postęp zlecenia, które jeszcze jest w bazie: anulowane (także w innej karcie
  /// przeglądarki) nie wraca, a to połączenie przestaje je prowadzić.
  Future<void> _save(String rid, _Job job) async {
    if (!identical(_jobs[rid], job) || _store.isWiped) return;
    final db = _store.db;
    final saved =
        await (db.update(db.serverCache)..where(
              (r) =>
                  r.kind.equals(ArchiveKeys.kind) &
                  r.id.equals(ArchiveKeys.job(rid)),
            ))
            .write(ServerCacheCompanion(value: Value(job.encode())));
    if (saved == 0) _jobs.remove(rid);
    _emitProgress();
  }

  Future<void> _put(String id, String? value) async {
    if (_store.isWiped) return;
    final db = _store.db;
    if (value == null) {
      await (db.delete(
        db.serverCache,
      )..where((r) => r.kind.equals(ArchiveKeys.kind) & r.id.equals(id))).go();
      return;
    }
    await db
        .into(db.serverCache)
        .insertOnConflictUpdate(
          ServerCacheCompanion.insert(
            kind: ArchiveKeys.kind,
            id: id,
            value: value,
          ),
        );
  }
}

/// Zlecenie pobierania pokoju.
class _Job {
  ArchiveDownloadPhase phase = ArchiveDownloadPhase.history;

  /// Kursor starszej strony historii skopiowany z osi przy starcie.
  bool started = false;
  String? older;

  /// Wątki do pobrania (pierwszy w toku od [offset]).
  final threads = <String>[];
  int offset = 0;

  /// Znaczniki uzgadniania (`chat.syncMessages`), czas serwera w ms.
  int? updated;
  int? deleted;

  /// Pobrane wiadomości (postęp).
  int messages = 0;

  /// Odcisk pokoju ([roomFingerprint]) i czas (ms) ostatniego uzgodnienia albo startu
  /// pobierania: runda uzgadniania pomija pokój bez zmian od tej chwili.
  String? seen;
  int? checkedAt;

  /// Pokój z przywróconego pliku bez całej historii: tylko uzgadnianie, poza postępem.
  bool partial = false;

  /// Pokój wyłączony z zachowywania, do którego użytkownik wrócił: jedno uzgodnienie czasu
  /// nieobecności (wiadomości zachowane przy opuszczeniu, w tym odpowiedzi w wątkach,
  /// zostają, a usunięte w tym czasie znikają), potem zlecenie znika. Poza postępem.
  bool once = false;

  String encode() => jsonEncode({
    'phase': phase.name,
    'started': started,
    'older': older,
    'threads': threads,
    'offset': offset,
    'updated': updated,
    'deleted': deleted,
    'messages': messages,
    'seen': seen,
    'checkedAt': checkedAt,
    'partial': partial,
    'once': once,
  });

  /// Zlecenie po powrocie do opuszczonego pokoju ([LocalStore.takeRejoined]): to sprzed
  /// opuszczenia, a bez niego nowe ze znacznikami uzgadniania z chwili opuszczenia (zmiany
  /// i usunięcia z czasu nieobecności).
  static _Job rejoined(Json info, {bool once = false}) {
    int? time(String key) => (info[key] as num?)?.toInt();
    final job = switch (info['job']) {
      final String value => decode(value),
      _ => null,
    };
    final result = (job ?? _Job())
      ..seen = null
      ..updated ??= time('updated')
      ..deleted ??= time('deleted') ?? time('updated');
    if (!once) return result;
    return result
      ..once = true
      ..partial = false
      ..phase = ArchiveDownloadPhase.done
      ..started = true
      ..older = null
      ..threads.clear();
  }

  /// Zlecenie pokoju z pliku archiwum: uzgadnianie od znaczników z eksportu (zmiany
  /// i usunięcia z czasu między eksportem a przywróceniem). Pokój niepobrany na tamtym
  /// urządzeniu ma tylko jego wiadomości: jest uzgadniany, ale „Pobierz” pobierze jego
  /// historię. Null bez znaczników.
  static _Job? restored(Json entry) {
    final updated = (entry['updated'] as num?)?.toInt();
    final deleted = (entry['deleted'] as num?)?.toInt();
    if (updated == null || deleted == null) return null;
    return _Job()
      ..phase = ArchiveDownloadPhase.done
      ..started = true
      ..updated = updated
      ..deleted = deleted
      ..partial = entry['downloaded'] != true;
  }

  static _Job? decode(String value) {
    try {
      final json = jsonDecode(value) as Map<String, Object?>;
      return _Job()
        ..phase = ArchiveDownloadPhase.values.firstWhere(
          (p) => p.name == json['phase'],
          orElse: () => ArchiveDownloadPhase.history,
        )
        ..started = json['started'] == true
        ..older = json['older'] as String?
        ..threads.addAll((json['threads'] as List<Object?>? ?? []).cast())
        ..offset = (json['offset'] as num?)?.toInt() ?? 0
        ..updated = (json['updated'] as num?)?.toInt()
        ..deleted = (json['deleted'] as num?)?.toInt()
        ..messages = (json['messages'] as num?)?.toInt() ?? 0
        ..seen = json['seen'] as String?
        ..checkedAt = (json['checkedAt'] as num?)?.toInt()
        ..partial = json['partial'] == true
        ..once = json['once'] == true;
    } on Object {
      return null;
    }
  }
}
