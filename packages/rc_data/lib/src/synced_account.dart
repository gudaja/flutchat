import 'dart:async';

import 'package:drift/drift.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_data/src/custom_emoji_store.dart';
import 'package:rc_data/src/custom_emoji_sync.dart';
import 'package:rc_data/src/db/database.dart';
import 'package:rc_data/src/local_store.dart';
import 'package:rc_data/src/preferences.dart';
import 'package:rc_data/src/repositories.dart';
import 'package:rc_data/src/room_operations.dart';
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
class SyncedAccount
    implements AccountRepository, PermissionsCache, EmojiRepository {
  factory SyncedAccount({
    required Session session,
    required RcRestApi rest,
    required RcRealtime realtime,
    required ServerSettings settings,
    required QueryExecutor executor,
    SyncConfig config = const SyncConfig(),
    ErrorReporter? onError,
    String Function() newId = newRcId,
  }) {
    final report = onError ?? (_, _) {};
    final store = LocalStore(RcDatabase(executor));
    return SyncedAccount._(
      session: session,
      rest: rest,
      realtime: realtime,
      settings: settings,
      store: store,
      config: config,
      onError: report,
      newId: newId,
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
  }) : _onError = onError {
    cacheRestored = _restoreCache();
    _ready = Future.wait([
      _store
          .requeueUnsent(
            DateTime.now().millisecondsSinceEpoch -
                config.sendQueueMaxAge.inMilliseconds,
          )
          .catchError(onError),
      cacheRestored,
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

  /// Baza konta, do testów i diagnostyki.
  RcDatabase get database => _store.db;

  ServerSettings get settings => _settings;

  /// Czy nic nie trwa: synchronizacja, nakładanie zdarzeń, wysyłki ani zaplanowane ponowienia.
  bool get isIdle => _engine.isIdle && !_messages.retryScheduled;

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
    _engine.start();
  });

  @override
  Future<void> stop() => guard(() async {
    _messages.cancelRetry();
    await _emoji.stop();
    await _preferences.stop();
    await _engine.stop();
  });

  /// Usuwa też zapamiętane ustawienia i uprawnienia.
  @override
  Future<void> wipe() => guard(() async {
    _messages.cancelRetry();
    await _emoji.stop();
    await _preferences.stop();
    await _engine.stop();
    _engine.forgetRooms();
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

  /// Zamyka bazę. Po [wipe] aplikacja może potem usunąć jej plik.
  Future<void> close() async {
    _messages.cancelRetry();
    await _emoji.close();
    await _preferences.close();
    await _engine.stop();
    await _overlay.close();
    await _settingsChanges.close();
    await _persistence;
    await _store.close();
  }
}
