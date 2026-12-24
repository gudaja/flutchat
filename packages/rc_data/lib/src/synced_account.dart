import 'dart:async';

import 'package:drift/drift.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_data/src/archive.dart';
import 'package:rc_data/src/custom_emoji_store.dart';
import 'package:rc_data/src/custom_emoji_sync.dart';
import 'package:rc_data/src/db/database.dart';
import 'package:rc_data/src/device_store.dart';
import 'package:rc_data/src/e2ee/cipher.dart';
import 'package:rc_data/src/e2ee/e2e_messages.dart';
import 'package:rc_data/src/e2ee/e2e_sync.dart';
import 'package:rc_data/src/local_store.dart';
import 'package:rc_data/src/preferences.dart';
import 'package:rc_data/src/repositories.dart';
import 'package:rc_data/src/request_budget.dart';
import 'package:rc_data/src/room_operations.dart';
import 'package:rc_data/src/search/deletion_check.dart';
import 'package:rc_data/src/search/local_search.dart';
import 'package:rc_data/src/sync_config.dart';
import 'package:rc_data/src/sync_engine.dart';
import 'package:rc_data/src/threads.dart';

/// Zalogowane konto z lokalną bazą i synchronizacją.
///
/// Jedna baza na konto: aplikacja otwiera [QueryExecutor] (także na web) i przekazuje go tutaj.
/// Po utworzeniu wiadomości niewysłane z poprzedniego uruchomienia wracają do kolejki
/// ([DeliveryStatus.waiting]) i idą po połączeniu; starsze niż [SyncConfig.sendQueueMaxAge]
/// stają się nieudane.
///
/// Ostatnie ustawienia publiczne i role uprawnień są zapamiętywane w bazie konta. Po utworzeniu
/// konto wczytuje je w tle ([cacheRestored]); dopóki nie przyjdą świeże z serwera, obowiązują
/// zapamiętane, a gdy ich nie ma, `settings` z konstruktora.
///
/// Oprócz [AccountRepository] udostępnia [threads] i [operations] (osobne kontrakty z `rc_core`,
/// żeby atrapy samego [AccountRepository] nie musiały ich znać).
///
/// `newId` tworzy id wysyłanych wiadomości (domyślnie [newRcId]); testy podają generator
/// deterministyczny. `onError` dostaje błędy z pracy w tle, których nie da się zwrócić wywołującemu.
/// `sharedDatabase`: bazę zapisują też inne połączenia (karty przeglądarki), patrz [LocalStore].
///
/// Szyfrowanie end-to-end: `e2ee` (zwykle [E2eClientCipher]) odszyfrowuje wiadomości przed
/// zapisem, dostaje pola E2EE pokoi i subskrypcji i szyfruje wysyłane. Bez niego wiadomości
/// szyfrowane są nieodszyfrowane, a w pokoju szyfrowanym nic nie idzie jawnie. Aplikacja
/// podaje [messageTransform] klientowi REST, żeby listy spoza bazy były odszyfrowane tak samo.
class SyncedAccount
    implements
        AccountRepository,
        PermissionsCache,
        EmojiRepository,
        DraftRepository,
        PendingUploadRepository {
  factory SyncedAccount({
    required Session session,
    required RcRestApi rest,
    required RcRealtime realtime,
    required ServerSettings settings,
    required QueryExecutor executor,
    SyncConfig config = const SyncConfig(),
    ErrorReporter? onError,
    String Function() newId = newRcId,
    MessageCipher? e2ee,
    bool sharedDatabase = false,
    DateTime Function()? clock,
  }) {
    final report = onError ?? (_, _) {};
    final store = LocalStore(
      RcDatabase(executor),
      sharedDatabase: sharedDatabase,
    )..archivePageSize = config.historyPageSize;
    if (clock != null) store.now = clock;
    final cipher = e2ee ?? NoMessageCipher();
    store.e2e = E2eMessages(cipher, onError: report);
    return SyncedAccount._(
      session: session,
      rest: rest,
      realtime: realtime,
      settings: settings,
      store: store,
      config: config,
      onError: report,
      newId: newId,
      cipher: cipher,
    );
  }

  SyncedAccount._({
    required Session session,
    required RcRestApi rest,
    required RcRealtime realtime,
    required this._settings,
    required this._store,
    required SyncConfig config,
    required ErrorReporter onError,
    required String Function() newId,
    required this._cipher,
  }) : _onError = onError,
       _realtime = realtime {
    cacheRestored = _restoreCache();
    _ready = Future.wait([
      _store
          .requeueUnsent(
            DateTime.now().millisecondsSinceEpoch -
                config.sendQueueMaxAge.inMilliseconds,
          )
          .catchError(onError),
      cacheRestored,
      _e2eStarted.future,
      _archiveLoaded.future,
    ]);
    _engine = SyncEngine(
      rest: rest,
      realtime: realtime,
      store: _store,
      config: config,
      onSettingChanged: _onSettingChanged,
      onError: onError,
    );
    _emoji = CustomEmojiSync(
      rest: rest,
      realtime: realtime,
      store: _store,
      onError: onError,
    );
    _overlay = SubscriptionOverlay(_store, _engine, rest);
    rooms = SyncedRoomRepository(_store, _engine, rest, _overlay);
    messages = _messages = SyncedMessageRepository(
      store: _store,
      engine: _engine,
      rest: rest,
      session: session,
      ready: _ready,
      onError: onError,
      newId: newId,
      config: config,
      e2e: _store.e2e!,
    );
    _e2e = E2eSync(
      store: _store,
      messages: _store.e2e!,
      track: _engine.track,
      onError: onError,
      onKeysChanged: _messages.keysChanged,
    );
    _e2eStarted.complete(_e2e.start().catchError(onError));
    final budget = RequestBudget(
      requests: config.backgroundSyncRequests,
      window: config.backgroundSyncWindow,
    );
    _archive = SyncedMessageArchive(
      store: _store,
      engine: _engine,
      rest: rest,
      realtime: realtime,
      config: config,
      budget: budget,
      settings: () => _settings,
      onError: onError,
      // Klucze plików przywróconych wiadomości z pokoi szyfrowanych są w ich szyfrogramie.
      onRestored: () => _e2e.schedule(null),
      username: session.me.username,
    );
    _archiveLoaded.complete(_archive.load().catchError(onError));
    _deletions = DeletionCheck(
      engine: _engine,
      budget: budget,
      config: config,
      onError: onError,
    );
    _search = SyncedLocalSearch(
      store: _store,
      ready: _ready,
      config: config,
      onError: onError,
      onResults: _deletions.check,
    );
    threads = SyncedThreadRepository(
      store: _store,
      engine: _engine,
      rest: rest,
      session: session,
      ready: _ready,
    );
    operations = SyncedMessageOperations(
      store: _store,
      engine: _engine,
      rest: rest,
      session: session,
      ready: _ready,
    );
    roomOperations = SyncedRoomOperations(
      store: _store,
      engine: _engine,
      rest: rest,
      overlay: _overlay,
      ready: _ready,
    );
    _preferences = SyncedPreferences(
      rest: rest,
      realtime: realtime,
      store: _store,
      session: session,
      onError: onError,
    );
  }

  final LocalStore _store;
  final ErrorReporter _onError;
  final MessageCipher _cipher;
  final RcRealtime _realtime;
  late final E2eSync _e2e;
  final _e2eStarted = Completer<void>();
  late final SyncedMessageArchive _archive;
  final _archiveLoaded = Completer<void>();
  late final SyncedLocalSearch _search;
  late final DeletionCheck _deletions;
  late final SyncEngine _engine;
  late final CustomEmojiSync _emoji;
  late final SubscriptionOverlay _overlay;
  late final SyncedPreferences _preferences;
  late final SyncedMessageRepository _messages;
  late final Future<void> _ready;
  ServerSettings _settings;
  Map<String, Set<String>>? _permissions;

  /// Czy przyszły już świeże dane z serwera (wtedy zapamiętane ich nie zastępują).
  bool _freshSettings = false;
  bool _freshPermissions = false;

  /// Zapisy pamięci danych serwera, po kolei.
  Future<void> _persistence = Future.value();

  /// Kończy się po wczytaniu zapamiętanych ustawień i uprawnień. Nigdy nie kończy się błędem:
  /// błąd odczytu trafia do `onError`, a konto działa wtedy bez zapamiętanych danych.
  late final Future<void> cacheRestored;
  final _settingsChanges = StreamController<ServerSettings>.broadcast();

  @override
  late final RoomRepository rooms;

  @override
  late final MessageRepository messages;

  /// Wątki: okno odpowiedzi, doczytywanie, przeczytanie i obserwowanie.
  late final ThreadRepository threads;

  /// Przypinanie, gwiazdki, „nieprzeczytane od tej”, zgłoszenia, dyskusje i skok do wiadomości.
  late final MessageOperations operations;

  /// Otwarcie ukrytego, opuszczenie, tworzenie, dołączenie, informacje, członkowie, role,
  /// pliki, ustawienia i powiadomienia pokoju (f4-pokoje).
  late final RoomOperations roomOperations;

  /// Preferencje i własny status (f4-pokoje).
  PreferencesRepository get preferences => _preferences;

  /// Lokalne archiwum (ARC-01) i pobieranie historii w tle (ARC-02).
  MessageArchive get archive => _archive;

  /// Szukanie wiadomości w lokalnej bazie (SRCH-06).
  LocalMessageSearch get search => _search;

  /// Baza konta, do testów i diagnostyki.
  RcDatabase get database => _store.db;

  /// Odszyfrowanie E2EE dla klienta REST (`DioRestApi.messageTransform`): listy przypiętych,
  /// gwiazdek, wzmianek, wątków i wyszukiwania oraz pojedyncze wiadomości spoza bazy.
  MessagesTransform get messageTransform => _store.e2e!.process;

  /// Użytkownik zgodził się pisać jawnie w pokoju [rid], który przestał być szyfrowany
  /// (blokada [E2eSendBlockReason.encryptionDisabled]): wiadomości z tą blokadą idą jawnie,
  /// a edycja wiadomości szyfrowanej w tym pokoju jest jawna do końca pracy z kontem.
  Future<void> allowPlaintext(String rid) =>
      guard(() => _messages.allowPlaintext(rid));

  ServerSettings get settings => _settings;

  /// Czy nic nie trwa: synchronizacja, nakładanie zdarzeń, wysyłki ani zaplanowane ponowienia.
  bool get isIdle =>
      _engine.isIdle &&
      !_messages.retryScheduled &&
      _archive.isIdle &&
      _deletions.isIdle;

  /// Czeka na zaplanowane ponowienia odszyfrowania. Do testów.
  Future<void> whenDecrypted() => _e2e.idle();

  /// Czeka, aż [isIdle]. Do testów i diagnostyki.
  Future<void> whenIdle() async {
    await _ready;
    var calm = 0;
    while (calm < 3) {
      final idle = isIdle;
      calm = idle ? calm + 1 : 0;
      // Bez czekania na zegar: przebieg w testach zależy tylko od kolejności zdarzeń.
      await Future<void>.delayed(Duration.zero);
    }
  }

  Future<void> _restoreCache() async {
    try {
      final cached = await _store.readServerCache();
      if (!_freshSettings && cached.settings.isNotEmpty) {
        _setSettings(ServerSettings(cached.settings));
      }
      if (!_freshPermissions && cached.permissions != null) {
        _permissions = cached.permissions;
      }
    } on Object catch (error, stackTrace) {
      // Bez pamięci konto i tak działa; dane przyjdą po połączeniu.
      _onError(error, stackTrace);
    }
  }

  void _persist(Future<void> Function() write) {
    _persistence = _persistence.then((_) => write()).catchError(_onError);
  }

  void _onSettingChanged(String id, Object? value) {
    _setSettings(_settings.withValue(id, value));
    _persist(() => _store.saveSetting(id, value));
  }

  /// Podmienia ustawienia serwera, np. pobrane na nowo po przerwie w połączeniu, i zapamiętuje
  /// je na czas pracy bez sieci.
  void replaceSettings(ServerSettings settings) {
    _freshSettings = true;
    _setSettings(settings);
    _persist(() => _store.saveSettings(settings.values));
  }

  void _setSettings(ServerSettings settings) {
    _settings = settings;
    if (!_settingsChanges.isClosed) {
      _settingsChanges.add(_settings);
    }
  }

  @override
  Map<String, Set<String>>? get cachedPermissions => _permissions;

  @override
  void cachePermissions(Map<String, Set<String>> roles) {
    _freshPermissions = true;
    _permissions = roles;
    _persist(() => _store.savePermissions(roles));
  }

  @override
  Stream<ServerSettings> watchSettings() {
    late final StreamController<ServerSettings> controller;
    StreamSubscription<ServerSettings>? changes;
    controller = StreamController<ServerSettings>(
      onListen: () {
        controller.add(_settings);
        changes = _settingsChanges.stream.listen(controller.add);
      },
      onCancel: () => changes?.cancel(),
    );
    return controller.stream;
  }

  @override
  Future<void> start() => guard(() async {
    await _ready;
    _emoji.start();
    _preferences.start();
    _e2e.listen(_realtime);
    _engine.start();
    _archive.start();
    unawaited(_search.start());
  });

  @override
  Future<void> stop() => guard(() async {
    _messages.cancelRetry();
    await _emoji.stop();
    await _preferences.stop();
    await _e2e.unlisten();
    await _archive.stop();
    await _engine.stop();
    await _archive.stopped;
  });

  /// Usuwa też zapamiętane ustawienia i uprawnienia oraz klucze E2EE z urządzenia.
  @override
  Future<void> wipe() => guard(() async {
    _messages.cancelRetry();
    await _emoji.stop();
    await _preferences.stop();
    await _e2e.unlisten();
    await _archive.stop();
    await _engine.stop();
    await _archive.stopped;
    try {
      await _cipher.forgetKeys();
    } on Object catch (error, stackTrace) {
      _onError(error, stackTrace);
    }
    _store.e2e!.forget();
    _engine.forgetRooms();
    _archive.forget();
    _emoji.forget();
    _preferences.forget();
    _overlay.forget();
    _permissions = null;
    await _ready;
    await _store.wipe();
  });

  // --- Emoji (f3-pliki) ---

  /// Własne emoji serwera: zapamiętane w bazie konta, po każdym połączeniu uzupełniane
  /// przyrostowo i zmieniane zdarzeniami [CustomEmojiChanged] i [CustomEmojiDeleted].
  @override
  Stream<List<CustomEmoji>> watchCustomEmoji() => _emoji.watch();

  @override
  Future<void> refreshCustomEmoji() => guard(_emoji.refresh);

  @override
  Future<List<String>> recentEmoji() async {
    try {
      return await _store.readRecentEmoji();
    } on Object catch (error, stackTrace) {
      _onError(error, stackTrace);
      return const [];
    }
  }

  @override
  void saveRecentEmoji(List<String> codes) =>
      _persist(() => _store.saveRecentEmoji(List.of(codes)));

  // --- Szkice pól wiadomości ---

  @override
  Future<Map<String, StoredDraft>> readDrafts() async {
    try {
      return await _store.readDrafts();
    } on Object catch (error, stackTrace) {
      _onError(error, stackTrace);
      return const {};
    }
  }

  @override
  void saveDraft(String key, StoredDraft? draft) =>
      _persist(() => _store.saveDraft(key, draft));

  // --- Przerwane wysyłki plików ---

  @override
  Future<Map<String, Json>> readPendingUploads() async {
    try {
      return await _store.readPendingUploads();
    } on Object catch (error, stackTrace) {
      _onError(error, stackTrace);
      return const {};
    }
  }

  @override
  void savePendingUpload(String id, Json? upload) =>
      _persist(() => _store.savePendingUpload(id, upload));

  // --- Lista pobrań (SYS-09) ---

  /// Wpisy listy pobrań tego konta (JSON aplikacji po id); pusta po błędzie odczytu.
  Future<Map<String, Json>> readDownloads() async {
    try {
      return await _store.readDownloads();
    } on Object catch (error, stackTrace) {
      _onError(error, stackTrace);
      return const {};
    }
  }

  /// Zapisuje wpis [id] (null go usuwa), po kolei z innymi zapisami konta.
  void saveDownload(String id, Json? record) =>
      _persist(() => _store.saveDownload(id, record));

  /// Zamyka bazę. Po [wipe] aplikacja może potem usunąć jej plik.
  Future<void> close() async {
    _messages.cancelRetry();
    await _emoji.close();
    await _preferences.close();
    await _archive.stop();
    await _deletions.close();
    await _engine.stop();
    await _archive.close();
    await _search.close();
    await _e2e.close();
    await _cipher.close();
    await _overlay.close();
    await _settingsChanges.close();
    await _persistence;
    await _store.close();
  }
}
