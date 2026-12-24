import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:rc_core/rc_core.dart';

/// Stan wpisu listy pobrań.
enum DownloadState {
  running,
  done,
  failed,
  cancelled,

  /// Trwało, gdy aplikacja się zamknęła (po starcie widać je jako nieudane z ponowieniem).
  interrupted;

  bool get finished => this != running;

  /// Wpis, który można ponowić.
  bool get retryable =>
      this == failed || this == cancelled || this == interrupted;
}

/// Jedno pobranie na liście (SYS-09). Zapisany w bazie konta jako JSON.
@immutable
final class DownloadRecord {
  const DownloadRecord({
    required this.id,
    required this.link,
    required this.name,
    required this.startedAt,
    this.state = DownloadState.running,
    this.mimeType,
    this.size,
    this.received = 0,
    this.savedTo,
    this.endedAt,
    this.here = false,
    this.secret,
    this.corrupted = false,
  });

  final String id;

  /// Adres pliku na serwerze (do ponowienia i podglądu).
  final String link;
  final String name;
  final String? mimeType;

  /// Rozmiar podany przez serwer; null, gdy nieznany.
  final int? size;
  final int received;
  final DownloadState state;

  /// Gdzie zapisano plik (`file://`, `content://`); null przed zapisem i na web.
  final Uri? savedTo;
  final DateTime startedAt;
  final DateTime? endedAt;

  /// Telefon: plik pobrany do pamięci aplikacji i otwarty w innej aplikacji.
  final bool here;

  /// Klucz pliku z pokoju szyfrowanego (`encryption` i `hashes` z wiadomości, jak w bazie
  /// konta), do ponowienia po restarcie.
  final Json? secret;

  /// Ostatnie pobranie przerwał błąd odszyfrowania (plik uszkodzony albo podmieniony).
  final bool corrupted;

  DownloadRecord copyWith({
    DownloadState? state,
    int? received,
    int? size,
    Uri? savedTo,
    DateTime? endedAt,
    bool? corrupted,
  }) => DownloadRecord(
    id: id,
    link: link,
    name: name,
    mimeType: mimeType,
    size: size ?? this.size,
    received: received ?? this.received,
    state: state ?? this.state,
    savedTo: savedTo ?? this.savedTo,
    startedAt: startedAt,
    endedAt: endedAt ?? this.endedAt,
    here: here,
    secret: secret,
    corrupted: corrupted ?? this.corrupted,
  );

  Json toJson() => {
    'link': link,
    'name': name,
    'mime': ?mimeType,
    'size': ?size,
    'received': received,
    'state': state.name,
    'savedTo': ?savedTo?.toString(),
    'startedAt': startedAt.millisecondsSinceEpoch,
    'endedAt': ?endedAt?.millisecondsSinceEpoch,
    if (here) 'here': true,
    'secret': ?secret,
    if (corrupted) 'corrupted': true,
  };

  /// Null, gdy zapis jest niepełny albo obcy.
  static DownloadRecord? fromJson(String id, Json json) {
    final link = json['link'];
    final name = json['name'];
    final started = json['startedAt'];
    if (link is! String || name is! String || started is! int) return null;
    final state = DownloadState.values
        .where((s) => s.name == json['state'])
        .firstOrNull;
    final saved = json['savedTo'];
    final ended = json['endedAt'];
    final size = json['size'];
    final received = json['received'];
    final mime = json['mime'];
    final secret = json['secret'];
    return DownloadRecord(
      id: id,
      link: link,
      name: name,
      mimeType: mime is String ? mime : null,
      size: size is int && size >= 0 ? size : null,
      received: received is int && received >= 0 ? received : 0,
      state: state ?? DownloadState.failed,
      savedTo: saved is String ? Uri.tryParse(saved) : null,
      startedAt: DateTime.fromMillisecondsSinceEpoch(started, isUtc: true),
      endedAt: ended is int
          ? DateTime.fromMillisecondsSinceEpoch(ended, isUtc: true)
          : null,
      here: json['here'] == true,
      secret: secret is Json ? secret : null,
      corrupted: json['corrupted'] == true,
    );
  }
}

/// Gdzie lista pobrań konta leży na dysku (baza konta, `SyncedAccount`).
abstract interface class DownloadRecordStore {
  Future<Map<String, Json>> readDownloads();

  /// Zapis po kolei z innymi zapisami konta; null usuwa wpis.
  void saveDownload(String id, Json? record);
}

/// [DownloadRecordStore] w pamięci (testy, konto bez bazy).
final class MemoryDownloadRecordStore implements DownloadRecordStore {
  final records = <String, Json>{};

  @override
  Future<Map<String, Json>> readDownloads() async => Map.of(records);

  @override
  void saveDownload(String id, Json? record) {
    if (record == null) {
      records.remove(id);
    } else {
      records[id] = record;
    }
  }
}

/// Uchwyt trwającego pobrania, przez który lista je przerywa.
abstract interface class DownloadHandle {
  void cancel();
}

/// Pobrania jednego konta: trwające, zakończone i nieudane, zapisane w bazie konta. Po
/// starcie trwające z poprzedniego uruchomienia stają się przerwane ([DownloadState.interrupted]).
/// Postęp zmienia się tylko w pamięci; na dysk trafia początek i koniec pobrania.
final class DownloadLog extends ChangeNotifier {
  DownloadLog({this.store, DateTime Function()? now})
    : _now = now ?? DateTime.now;

  final DownloadRecordStore? store;
  final DateTime Function() _now;
  final _records = <String, DownloadRecord>{};
  final _live = <String, DownloadHandle>{};
  Future<void>? _loading;
  int _sequence = 0;
  bool _disposed = false;

  /// Wpisy od najnowszego.
  List<DownloadRecord> get records =>
      _records.values.toList()
        ..sort((a, b) => b.startedAt.compareTo(a.startedAt));

  int get running =>
      _records.values.where((r) => r.state == DownloadState.running).length;

  DownloadRecord? operator [](String id) => _records[id];

  /// Wczytuje zapisane wpisy (raz). Wpisy dodane wcześniej w tym uruchomieniu zostają.
  Future<void> load() => _loading ??= _load();

  Future<void> _load() async {
    final saved = await store?.readDownloads() ?? const {};
    for (final MapEntry(:key, :value) in saved.entries) {
      if (_records.containsKey(key)) continue;
      var record = DownloadRecord.fromJson(key, value);
      if (record == null) {
        // Obcy albo uszkodzony zapis nie wróci: znika z bazy.
        store?.saveDownload(key, null);
        continue;
      }
      if (record.state == DownloadState.running) {
        record = record.copyWith(state: DownloadState.interrupted);
        store?.saveDownload(key, record.toJson());
      }
      _records[key] = record;
    }
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void _put(DownloadRecord record, {bool persist = true}) {
    _records[record.id] = record;
    if (persist) store?.saveDownload(record.id, record.toJson());
    _notify();
  }

  /// Nowe pobranie (albo ponowienie wpisu [replaces]); zwraca id wpisu.
  String started({
    required DownloadHandle handle,
    required String link,
    required String name,
    String? mimeType,
    int? size,
    bool here = false,
    Json? secret,
    String? replaces,
  }) {
    var id = replaces;
    if (id == null || !_records.containsKey(id)) {
      // Licznik zaczyna od zera po każdym starcie: id nie może trafić na stary wpis.
      do {
        id = '${_now().microsecondsSinceEpoch}-${_sequence++}';
      } while (_records.containsKey(id));
    }
    _live[id] = handle;
    _put(
      DownloadRecord(
        id: id,
        link: link,
        name: name,
        mimeType: mimeType,
        size: size,
        startedAt: _now().toUtc(),
        here: here,
        secret: secret,
      ),
    );
    return id;
  }

  void progress(String id, int received, int? total) {
    final record = _records[id];
    if (record == null || record.state != DownloadState.running) return;
    _put(record.copyWith(received: received, size: total), persist: false);
  }

  void _end(String id, DownloadState state, {Uri? savedTo, bool? corrupted}) {
    _live.remove(id);
    final record = _records[id];
    if (record == null) return;
    _put(
      record.copyWith(
        state: state,
        // Serwer bez długości (albo kopia z pamięci podręcznej): rozmiar z pobranych bajtów.
        size: state == DownloadState.done && record.size == null
            ? record.received
            : null,
        savedTo: savedTo,
        endedAt: _now().toUtc(),
        corrupted: corrupted ?? false,
      ),
    );
  }

  void finished(String id, {Uri? savedTo}) =>
      _end(id, DownloadState.done, savedTo: savedTo);

  void failed(String id, {bool corrupted = false}) =>
      _end(id, DownloadState.failed, corrupted: corrupted);

  void cancelled(String id) => _end(id, DownloadState.cancelled);

  /// Pobranie, z którego nic nie wyszło (np. zamknięte okno zapisu): bez wpisu.
  void discard(String id) {
    _live.remove(id);
    if (_records.remove(id) != null) {
      store?.saveDownload(id, null);
      _notify();
    }
  }

  /// Przerywa trwające pobranie wpisu [id].
  void cancel(String id) => _live[id]?.cancel();

  /// Usuwa wpis z listy (pliku na dysku nie rusza); trwające pobranie przerywa.
  void remove(String id) {
    _live.remove(id)?.cancel();
    if (_records.remove(id) != null) {
      store?.saveDownload(id, null);
      _notify();
    }
  }

  /// Usuwa z listy wszystkie zakończone wpisy (także nieudane).
  void clearFinished() {
    for (final record in records) {
      if (record.state.finished) remove(record.id);
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
