import 'dart:async';

import 'package:drift/drift.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_data/src/db/database.dart';
import 'package:rc_data/src/local_store.dart';
import 'package:rc_data/src/repositories.dart';
import 'package:rc_data/src/sync_config.dart';
import 'package:rc_data/src/sync_engine.dart';

/// Zalogowane konto z lokalną bazą i synchronizacją.
///
/// Jedna baza na konto: aplikacja otwiera [QueryExecutor] (także na web) i przekazuje go tutaj.
/// Po utworzeniu wiadomości, które zostały w stanie [DeliveryStatus.pending] z poprzedniego
/// uruchomienia, przechodzą w [DeliveryStatus.failed].
///
/// `newId` tworzy id wysyłanych wiadomości (domyślnie [newRcId]); testy podają generator
/// deterministyczny. `onError` dostaje błędy z pracy w tle, których nie da się zwrócić wywołującemu.
class SyncedAccount implements AccountRepository {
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
  }) {
    _ready = _store.failPending().catchError(onError);
    _engine = SyncEngine(
      rest: rest,
      realtime: realtime,
      store: _store,
      config: config,
      onSettingChanged: _onSettingChanged,
      onError: onError,
    );
    rooms = SyncedRoomRepository(_store, _engine, rest);
    messages = SyncedMessageRepository(
      store: _store,
      engine: _engine,
      rest: rest,
      session: session,
      ready: _ready,
      onError: onError,
      newId: newId,
    );
  }

  final LocalStore _store;
  late final SyncEngine _engine;
  late final Future<void> _ready;
  ServerSettings _settings;
  final _settingsChanges = StreamController<ServerSettings>.broadcast();

  @override
  late final RoomRepository rooms;

  @override
  late final MessageRepository messages;

  /// Baza konta, do testów i diagnostyki.
  RcDatabase get database => _store.db;

  ServerSettings get settings => _settings;

  /// Czy nic nie trwa: synchronizacja, nakładanie zdarzeń, wysyłki ani zaplanowane ponowienia.
  bool get isIdle => _engine.isIdle;

  /// Czeka, aż [isIdle]. Do testów i diagnostyki.
  Future<void> whenIdle() async {
    await _ready;
    var calm = 0;
    while (calm < 3) {
      final idle = _engine.isIdle;
      calm = idle ? calm + 1 : 0;
      // Bez czekania na zegar: przebieg w testach zależy tylko od kolejności zdarzeń.
      await Future<void>.delayed(Duration.zero);
    }
  }

  void _onSettingChanged(String id, Object? value) =>
      replaceSettings(_settings.withValue(id, value));

  /// Podmienia ustawienia serwera, np. pobrane na nowo po przerwie w połączeniu.
  void replaceSettings(ServerSettings settings) {
    _settings = settings;
    if (!_settingsChanges.isClosed) {
      _settingsChanges.add(_settings);
    }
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
    _engine.start();
  });

  @override
  Future<void> stop() => guard(_engine.stop);

  @override
  Future<void> wipe() => guard(() async {
    await _engine.stop();
    _engine.forgetRooms();
    await _ready;
    await _store.wipe();
  });

  /// Zamyka bazę. Po [wipe] aplikacja może potem usunąć jej plik.
  Future<void> close() async {
    await _engine.stop();
    await _settingsChanges.close();
    await _store.close();
  }
}
