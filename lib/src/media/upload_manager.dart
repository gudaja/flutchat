import 'dart:async';

import 'package:flutchat/src/e2ee/e2ee_files.dart';
import 'package:flutchat/src/media/file_media_source.dart';
import 'package:flutchat/src/media/media_source.dart';
import 'package:flutchat/src/media/temp_files.dart';
import 'package:flutter/foundation.dart';
import 'package:rc_core/rc_core.dart';

/// Etap wysyłki pliku.
enum UploadPhase {
  /// Czeka na swoją kolej (w pokoju pliki idą po kolei).
  queued,

  /// Plik jest przesyłany (`rooms.media`); postęp w [UploadTask.sent].
  uploading,

  /// Plik jest na serwerze, trwa tworzenie wiadomości (`rooms.mediaConfirm`). Nie da się
  /// przerwać: wiadomość mogła już powstać.
  confirming,

  /// Nie wiadomo, czy wiadomość powstała (błąd sieci przy potwierdzeniu). Ponowienie najpierw
  /// sprawdza zmiany pokoju i potwierdza drugi raz tylko, gdy wiadomości nie ma.
  uncertain,

  /// Nie udało się; [UploadTask.error] mówi dlaczego. Ponowienie wysyła plik od nowa.
  failed,

  /// Przerwane przez użytkownika.
  cancelled,

  /// Wiadomość z plikiem powstała ([UploadTask.message]).
  done,

  /// Serwer nie przyjmie pliku ([UploadTask.rejection]); niczego nie wysłano.
  rejected,
}

/// Jedna wysyłka pliku; niezmienny obraz stanu.
@immutable
final class UploadTask {
  const UploadTask({
    required this.id,
    required this.rid,
    required this.fileName,
    required this.size,
    required this.mimeType,
    required this.phase,
    this.threadId,
    this.text,
    this.description,
    this.sent = 0,
    this.total = 0,
    this.error,
    this.rejection,
    this.message,
  });

  /// Id nadane przez klienta (nie id pliku na serwerze).
  final String id;
  final String rid;
  final String? threadId;
  final String fileName;
  final int size;

  /// Typ MIME, z jakim plik idzie na serwer.
  final String mimeType;
  final String? text;
  final String? description;
  final UploadPhase phase;

  /// Bajty wysłane i łączny rozmiar żądania (z nagłówkami części multipart).
  final int sent;
  final int total;
  final RcException? error;
  final UploadRejection? rejection;
  final Message? message;

  /// Postęp 0…1 przesyłania; null, gdy nieznany.
  double? get progress => switch (phase) {
    UploadPhase.uploading when total > 0 => sent / total,
    UploadPhase.confirming || UploadPhase.done => 1,
    _ => null,
  };

  bool get isActive =>
      phase == UploadPhase.queued ||
      phase == UploadPhase.uploading ||
      phase == UploadPhase.confirming;

  bool get canRetry =>
      phase == UploadPhase.failed ||
      phase == UploadPhase.uncertain ||
      phase == UploadPhase.cancelled;

  /// Przerwać można przed potwierdzeniem; po nim wiadomość mogła już powstać.
  bool get canCancel =>
      phase == UploadPhase.queued || phase == UploadPhase.uploading;

  UploadTask _copy({
    UploadPhase? phase,
    int? sent,
    int? total,
    RcException? error,
    bool clearError = false,
    Message? message,
  }) => UploadTask(
    id: id,
    rid: rid,
    threadId: threadId,
    fileName: fileName,
    size: size,
    mimeType: mimeType,
    text: text,
    description: description,
    phase: phase ?? this.phase,
    sent: sent ?? this.sent,
    total: total ?? this.total,
    error: clearError ? null : (error ?? this.error),
    rejection: rejection,
    message: message ?? this.message,
  );

  @override
  String toString() => 'UploadTask($id, $fileName, ${phase.name})';
}

/// Wysyłki plików całego konta: kolejka na pokój, stany, ponawianie i przerwanie.
///
/// Żyje tyle co konto, więc wyjście z pokoju i powrót nie przerywa wysyłek (ekran pokoju
/// patrzy przez `UploadsCubit`). W jednym pokoju pliki idą po kolei, różne pokoje równolegle.
///
/// Każdy plik: sprawdzenie zasad serwera ([FileUploadRules]) → `rooms.media` z postępem →
/// `rooms.mediaConfirm`. Potwierdzenie nie jest powtarzane na ślepo: po błędzie sieci zadanie
/// przechodzi w [UploadPhase.uncertain] i od razu sprawdza zmiany pokoju; ponowienie sprawdza je
/// jeszcze raz i potwierdza drugi raz tylko, gdy wiadomości z tym plikiem nie ma.
///
/// Z [UploadEncryption] plik do pokoju szyfrowanego jest szyfrowany tuż przed przesłaniem
/// (decyzja w chwili wysyłki, więc liczy się bieżący stan pokoju), a wiadomość ma treść tylko
/// w szyfrogramie. Pokój bez klucza: [UploadPhase.failed] z [RcE2eBlockedException].
///
/// Wysyłka przerwana przez sieć wznawia się sama, gdy wróci połączenie (`connection`): plik
/// idzie od nowa, a niepewne potwierdzenie najpierw sprawdza zmiany pokoju, więc nie powstaje
/// druga wiadomość. Wysyłki plików z dysku zapisane w `pending` wracają po restarcie
/// aplikacji, jeśli plik jeszcze jest.
///
/// Plik z aparatu albo galerii (własny katalog tymczasowy) jest usuwany, gdy wiadomość
/// powstanie i gdy użytkownik usunie wysyłkę z listy (`release`); zwykłych plików nie rusza.
class UploadManager {
  UploadManager({
    required this._api,
    required this._settings,
    this._newId = newRcId,
    this._encryption,
    Stream<RealtimeStatus>? connection,
    this._pending,
    Future<void> Function(String? path)? release,
  }) : _release = release ?? discardCapturedFile {
    _connection = connection?.listen(_onConnection);
    if (_pending != null) unawaited(_restore(_pending));
  }

  final RcRestApi _api;
  final ServerSettings Function() _settings;
  final String Function() _newId;
  final UploadEncryption? _encryption;
  final PendingUploadRepository? _pending;

  /// Zwolnienie pliku, którego wysyłka już go nie potrzebuje (domyślnie usuwa tylko pliki
  /// tymczasowe z aparatu).
  final Future<void> Function(String? path) _release;
  StreamSubscription<RealtimeStatus>? _connection;

  /// Czy połączenie było; zdarzenie `connected` po przerwie wznawia wysyłki.
  bool _online = false;

  /// Ile stron zmian pokoju przejrzeć, szukając wiadomości z plikiem.
  static const maxSearchPages = 20;

  final _tasks = <String, _Entry>{};
  final _changes = StreamController<void>.broadcast(sync: true);
  final _running = <String>{};
  bool _closed = false;

  /// Wszystkie wysyłki konta, w kolejności dodania.
  List<UploadTask> get tasks => [for (final e in _tasks.values) e.task];

  /// Wysyłki pokoju [rid]: najpierw bieżące, potem każda zmiana.
  Stream<List<UploadTask>> watch(String rid) {
    late final StreamController<List<UploadTask>> controller;
    StreamSubscription<void>? changes;
    List<UploadTask> current() => [
      for (final task in tasks)
        if (task.rid == rid) task,
    ];
    controller = StreamController<List<UploadTask>>(
      onListen: () {
        controller.add(current());
        changes = _changes.stream.listen((_) => controller.add(current()));
      },
      onCancel: () => changes?.cancel(),
    );
    return controller.stream;
  }

  /// Dodaje plik do kolejki pokoju. Plik, którego serwer nie przyjmie, od razu dostaje
  /// [UploadPhase.rejected]. [direct] oznacza rozmowę bezpośrednią (`FileUpload_Enabled_Direct`).
  UploadTask add(
    String rid,
    MediaSource source, {
    String? threadId,
    String? text,
    String? description,
    bool direct = false,
  }) {
    if (_closed) throw StateError('UploadManager zamknięty');
    final rejection = FileUploadRules.fromSettings(_settings()).check(
      fileName: source.name,
      size: source.length,
      mimeType: source.mimeType,
      direct: direct,
    );
    final task = UploadTask(
      id: _newId(),
      rid: rid,
      threadId: threadId,
      fileName: source.name,
      size: source.length,
      mimeType: effectiveMimeType(source.name, source.mimeType),
      text: _blankToNull(text),
      description: _blankToNull(description),
      phase: rejection == null ? UploadPhase.queued : UploadPhase.rejected,
      rejection: rejection,
    );
    // Odrzucone nie będzie wysyłane: bez trzymania treści (na web to bajty całego pliku).
    final entry = _tasks[task.id] = _Entry(
      task,
      rejection == null ? source : null,
    )..path = source is DiskMediaSource ? source.path : null;
    _save(entry);
    _notify();
    _pump(rid);
    return task;
  }

  static String? _blankToNull(String? text) =>
      text == null || text.trim().isEmpty ? null : text;

  /// Przerywa wysyłkę przed potwierdzeniem. Fałsz, gdy już się nie da.
  bool cancel(String id) {
    final entry = _tasks[id];
    if (entry == null || !entry.task.canCancel) return false;
    entry.cancel?.cancel();
    _update(entry, entry.task._copy(phase: UploadPhase.cancelled));
    return true;
  }

  /// Ponawia nieudaną, przerwaną albo niepewną wysyłkę (kolejka pokoju). Gdy potwierdzenie mogło
  /// się udać (także po przerwaniu ponowienia niepewnej), najpierw sprawdza zmiany pokoju.
  bool retry(String id) {
    final entry = _tasks[id];
    if (entry == null || !entry.task.canRetry) return false;
    if (!entry.unsure) {
      entry
        ..uploaded = null
        ..encrypted = null
        ..searchFrom = null;
    }
    entry.retrying = true;
    _update(
      entry,
      entry.task._copy(phase: UploadPhase.queued, clearError: true, sent: 0),
    );
    _pump(entry.task.rid);
    return true;
  }

  /// Usuwa z listy zakończoną wysyłkę. Fałsz dla trwającej albo niepewnej (tę najpierw ponów,
  /// żeby się wyjaśniła; usunąć ją można dopiero po [cancel] albo zakończeniu).
  bool dismiss(String id) {
    final entry = _tasks[id];
    if (entry == null) return false;
    final phase = entry.task.phase;
    if (entry.task.isActive || phase == UploadPhase.uncertain) return false;
    _tasks.remove(id);
    _pending?.savePendingUpload(id, null);
    unawaited(_release(entry.path));
    _notify();
    return true;
  }

  /// Zatrzymuje kolejkę i przerywa przesyłanie plików. Potwierdzenia w toku kończą się same.
  Future<void> close() async {
    _closed = true;
    await _connection?.cancel();
    for (final entry in _tasks.values) {
      entry.cancel?.cancel();
    }
    await _changes.close();
  }

  /// Po wylogowaniu (po [close]): zwalnia pliki wysyłek, które już nie ruszą, czyli usuwa
  /// czekające zdjęcia z aparatu; wysyłki konta znikają razem z jego bazą.
  Future<void> releaseAll() async {
    for (final entry in _tasks.values) {
      await _release(entry.path);
    }
  }

  void _notify() {
    if (!_changes.isClosed) _changes.add(null);
  }

  void _update(_Entry entry, UploadTask task) {
    if (!identical(_tasks[task.id], entry)) return;
    final changed = entry.task.phase != task.phase;
    entry.task = task;
    if (task.phase == UploadPhase.done) {
      entry.source = null;
      if (changed) unawaited(_release(entry.path));
    }
    if (changed) _save(entry);
    _notify();
  }

  void _onConnection(RealtimeStatus status) {
    final online = status == RealtimeStatus.connected;
    if (online && !_online) _resume();
    _online = online;
  }

  /// Ponawia wysyłki przerwane przez sieć: nieudane z błędem sieci albo serwera i niepewne.
  void _resume() {
    for (final entry in [..._tasks.values]) {
      final task = entry.task;
      if (task.phase == UploadPhase.uncertain ||
          task.phase == UploadPhase.failed && _isTransient(task.error)) {
        retry(task.id);
      }
    }
  }

  /// Błąd, po którym ta sama wysyłka może się udać, gdy wróci sieć.
  static bool _isTransient(Object? error) => switch (error) {
    RcNetworkException() => true,
    RcApiException(:final statusCode) =>
      statusCode == null || statusCode >= 500,
    _ => false,
  };

  /// Zapamiętuje wysyłkę pliku z dysku, póki może jeszcze się udać; pozostałe usuwa.
  void _save(_Entry entry) {
    final pending = _pending;
    final path = entry.path;
    if (pending == null || path == null || _closed) return;
    final task = entry.task;
    final keep = switch (task.phase) {
      UploadPhase.queued ||
      UploadPhase.uploading ||
      UploadPhase.confirming ||
      UploadPhase.uncertain => true,
      UploadPhase.failed => _isTransient(task.error),
      _ => false,
    };
    final uploaded = entry.uploaded;
    pending.savePendingUpload(
      task.id,
      keep
          ? {
              'rid': task.rid,
              'tmid': ?task.threadId,
              'path': path,
              'name': task.fileName,
              'size': task.size,
              'type': task.mimeType,
              'text': ?task.text,
              'description': ?task.description,
              if (uploaded != null) ...{
                'fileId': uploaded.id,
                'fileUrl': uploaded.url,
                'serverTime': ?uploaded.serverTime?.millisecondsSinceEpoch,
              },
              'searchFrom': ?entry.searchFrom,
            }
          : null,
    );
  }

  /// Wysyłki sprzed restartu: plik, którego już nie ma albo się zmienił, przepada. Przesłany,
  /// a niepotwierdzony najpierw szukany jest w pokoju; gdy go nie ma, idzie od nowa (klucz
  /// pokoju szyfrowanego nie przeżywa restartu, więc to samo potwierdzenie byłoby jawne).
  Future<void> _restore(PendingUploadRepository pending) async {
    final stored = await pending.readPendingUploads();
    for (final MapEntry(key: id, value: json) in stored.entries) {
      if (_closed) return;
      if (_tasks.containsKey(id)) continue;
      final source = await _openStored(json);
      if (source == null) {
        pending.savePendingUpload(id, null);
        continue;
      }
      final fileId = json['fileId'];
      final fileUrl = json['fileUrl'];
      final serverTime = json['serverTime'];
      final uploaded = fileId is String && fileUrl is String
          ? UploadedFile(
              id: fileId,
              url: fileUrl,
              serverTime: serverTime is int
                  ? DateTime.fromMillisecondsSinceEpoch(serverTime, isUtc: true)
                  : null,
            )
          : null;
      final task = UploadTask(
        id: id,
        rid: json['rid']! as String,
        threadId: json['tmid'] as String?,
        fileName: json['name']! as String,
        size: source.length,
        mimeType: json['type']! as String,
        text: json['text'] as String?,
        description: json['description'] as String?,
        phase: uploaded == null ? UploadPhase.queued : UploadPhase.uncertain,
      );
      _tasks[id] = _Entry(task, source)
        ..path = source.path
        ..uploaded = uploaded
        ..unsure = uploaded != null
        ..restored = uploaded != null
        ..searchFrom = json['searchFrom'] as String?;
      _notify();
      if (uploaded == null) {
        _pump(task.rid);
      } else {
        retry(id);
      }
    }
  }

  static Future<DiskMediaSource?> _openStored(Json json) async {
    final path = json['path'];
    if (path is! String ||
        json['rid'] is! String ||
        json['name'] is! String ||
        json['type'] is! String) {
      return null;
    }
    try {
      final source = await fileMediaSource(path);
      return source is DiskMediaSource && source.length == json['size']
          ? source
          : null;
    } on Object {
      return null;
    }
  }

  /// Czy zadanie trzyma jeszcze źródło pliku (zakończone już nie).
  @visibleForTesting
  bool holdsSource(String id) => _tasks[id]?.source != null;

  /// Uruchamia kolejną wysyłkę pokoju, jeśli żadna w nim nie trwa.
  void _pump(String rid) {
    if (_closed || _running.contains(rid)) return;
    final next = _tasks.values
        .where((e) => e.task.rid == rid && e.task.phase == UploadPhase.queued)
        .firstOrNull;
    if (next == null) return;
    _running.add(rid);
    unawaited(
      _process(next).whenComplete(() {
        _running.remove(rid);
        _pump(rid);
      }),
    );
  }

  Future<void> _process(_Entry entry) async {
    final retrying = entry.retrying;
    entry.retrying = false;
    var uploaded = entry.uploaded;
    if (uploaded != null && retrying) {
      // Ponowienie niepewnego potwierdzenia: najpierw sprawdzamy, czy wiadomość już jest.
      _update(entry, entry.task._copy(phase: UploadPhase.confirming));
      try {
        final found = await _findMessage(
          entry.task,
          uploaded,
          entry.searchFrom,
        );
        if (found != null) {
          entry.unsure = false;
          _update(
            entry,
            entry.task._copy(phase: UploadPhase.done, message: found),
          );
          return;
        }
        if (entry.restored) {
          entry
            ..restored = false
            ..unsure = false
            ..uploaded = null;
          uploaded = null;
        }
      } on RcException catch (error) {
        _update(
          entry,
          entry.task._copy(phase: UploadPhase.uncertain, error: error),
        );
        return;
      }
    }
    if (uploaded == null) {
      final cancel = RcCancelToken();
      entry.cancel = cancel;
      _update(
        entry,
        entry.task._copy(phase: UploadPhase.uploading, sent: 0, total: 0),
      );
      try {
        final task = entry.task;
        final encrypted = await _encryption?.prepare(
          task.rid,
          name: task.fileName,
          mimeType: task.mimeType,
          length: task.size,
          read: entry.source!.openRead,
        );
        entry.encrypted = encrypted;
        if (entry.task.phase == UploadPhase.cancelled) return;
        uploaded = encrypted == null
            ? await _api.uploadMedia(
                task.rid,
                fileName: task.fileName,
                length: task.size,
                mimeType: task.mimeType,
                read: entry.source!.openRead,
                cancel: cancel,
                onProgress: (sent, total) => _progress(entry, sent, total),
              )
            : await _encryption!.upload(
                task.rid,
                encrypted,
                cancel: cancel,
                onProgress: (sent, total) => _progress(entry, sent, total),
              );
      } on RcException catch (error) {
        if (cancel.isCancelled || entry.task.phase == UploadPhase.cancelled) {
          _update(entry, entry.task._copy(phase: UploadPhase.cancelled));
        } else {
          _update(
            entry,
            entry.task._copy(phase: UploadPhase.failed, error: error),
          );
        }
        return;
      } finally {
        entry.cancel = null;
      }
      if (entry.task.phase == UploadPhase.cancelled) return;
      entry.uploaded = uploaded;
      _save(entry);
    }
    // Bez czasu serwera (web) początek szukania liczymy przed potwierdzeniem: później nowe
    // wiadomości mogłyby przesunąć go za wiadomość z plikiem.
    if (uploaded.serverTime == null && entry.searchFrom == null) {
      try {
        entry.searchFrom = await _searchStart(entry.task.rid, uploaded);
      } on RcException {
        // Policzymy przy szukaniu.
      }
    }
    await _confirm(entry, uploaded);
  }

  void _progress(_Entry entry, int sent, int total) {
    final task = entry.task;
    if (task.phase != UploadPhase.uploading) return;
    // Bez zalewu stanów: zmiana co najmniej o 1% albo koniec. Mniej niż dotąd oznacza wysyłanie
    // od nowa (np. po 429), więc też idzie od razu.
    final step = total ~/ 100;
    if (sent >= task.sent && sent < total && sent - task.sent < step) return;
    _update(entry, task._copy(sent: sent, total: total));
  }

  Future<void> _confirm(_Entry entry, UploadedFile uploaded) async {
    _update(entry, entry.task._copy(phase: UploadPhase.confirming));
    final task = entry.task;
    final encrypted = entry.encrypted;
    try {
      final message = encrypted == null
          ? await _api.confirmMedia(
              task.rid,
              uploaded.id,
              text: task.text,
              description: task.description,
              threadId: task.threadId,
            )
          : await _encryption!.confirm(
              task.rid,
              encrypted,
              uploaded,
              text: task.text,
              description: task.description,
              threadId: task.threadId,
            );
      entry
        ..uploaded = null
        ..encrypted = null
        ..unsure = false;
      _update(entry, task._copy(phase: UploadPhase.done, message: message));
    } on RcException catch (error) {
      if (_isRefusal(error)) {
        // Wyraźna odmowa serwera: wiadomość nie powstała. Ponowienie wyśle plik od nowa.
        entry
          ..uploaded = null
          ..encrypted = null
          ..unsure = false;
        _update(entry, task._copy(phase: UploadPhase.failed, error: error));
        return;
      }
      entry.unsure = true;
      _update(entry, task._copy(phase: UploadPhase.uncertain, error: error));
      // Od razu próbujemy się dowiedzieć; brak wiadomości zostawia stan niepewny.
      try {
        final found = await _findMessage(task, uploaded, entry.searchFrom);
        if (found != null) {
          entry
            ..uploaded = null
            ..unsure = false;
          _update(
            entry,
            entry.task._copy(phase: UploadPhase.done, message: found),
          );
        }
      } on RcException {
        // Zostaje niepewne; użytkownik ponowi.
      }
    }
  }

  /// Czy po tym błędzie wiadomość na pewno nie powstała: odpowiedź 4xx (odmowa, brak prawa,
  /// nieważny token, limit). Błąd sieci, 5xx i nieczytelna odpowiedź 2xx (wiadomość mogła
  /// powstać) to stan niepewny.
  static bool _isRefusal(RcException error) => switch (error) {
    RcNetworkException() => false,
    // Blokada E2EE przed wysłaniem potwierdzenia: wiadomość nie powstała.
    RcE2eBlockedException() => true,
    RcApiException(:final statusCode?) => statusCode >= 400 && statusCode < 500,
    RcApiException() => false,
    RcForbiddenException() ||
    RcUnauthorizedException() ||
    RcRateLimitedException() ||
    RcTwoFactorRequiredException() ||
    RcNotAServerException() => true,
  };

  /// Wiadomość z plikiem [uploaded] w zmianach pokoju; null, gdy jej nie ma. Rzuca
  /// [RcException], gdy nie wiadomo (błąd albo zmian więcej niż [maxSearchPages] stron).
  ///
  /// Od czasu serwera z odpowiedzi `rooms.media` (minus 2 s zapasu); gdy go nie ma (web nie
  /// udostępnia nagłówka `Date`), od [from] policzonego przed potwierdzeniem albo od najstarszej
  /// z najnowszych wiadomości pokoju. Zmiany pokoju obejmują też odpowiedzi w wątkach.
  Future<Message?> _findMessage(
    UploadTask task,
    UploadedFile uploaded, [
    String? from,
  ]) async {
    var cursor = uploaded.serverTime == null && from != null
        ? from
        : await _searchStart(task.rid, uploaded);
    for (var page = 0; page < maxSearchPages; page++) {
      final changes = await _api.updatedMessages(task.rid, cursor: cursor);
      for (final message in changes.updated) {
        if (_hasFile(message, uploaded.id)) return message;
      }
      final next = changes.next;
      if (next == null || next == cursor) return null;
      cursor = next;
    }
    throw const RcApiException(
      'chat.syncMessages: wiadomości z plikiem nie ma w $maxSearchPages stronach zmian',
    );
  }

  Future<String> _searchStart(String rid, UploadedFile uploaded) async {
    final time = uploaded.serverTime;
    if (time != null) {
      return '${time.millisecondsSinceEpoch - 2000}';
    }
    final page = await _api.history(rid);
    if (page.messages.isEmpty) return '0';
    final oldest = page.messages
        .map((m) => (m.updatedAt ?? m.ts).millisecondsSinceEpoch)
        .reduce((a, b) => a < b ? a : b);
    return '${oldest - 1}';
  }

  static bool _hasFile(Message message, String fileId) =>
      message.files.any((f) => f.id == fileId) ||
      message.attachments.any((a) => a.fileId == fileId);
}

final class _Entry {
  _Entry(this.task, this.source);

  UploadTask task;

  /// Treść do wysłania; null, gdy zadanie już jej nie potrzebuje (wysłane albo odrzucone).
  MediaSource? source;

  /// Plik już na serwerze, jeszcze bez potwierdzonej wiadomości.
  UploadedFile? uploaded;

  /// Szyfrogram i metadane pliku do pokoju szyfrowanego (do potwierdzenia [uploaded]).
  EncryptedUpload? encrypted;

  /// Potwierdzenie [uploaded] mogło się udać (stan niepewny, także po przerwaniu jego ponowienia):
  /// ponowienie najpierw szuka wiadomości i nie wysyła pliku od nowa.
  bool unsure = false;

  /// Początek szukania wiadomości bez czasu serwera, policzony przed potwierdzeniem.
  String? searchFrom;
  RcCancelToken? cancel;

  /// Kolejne przetworzenie to ponowienie przez użytkownika.
  bool retrying = false;

  /// Plik z dysku, z którego wysyłka wraca po restarcie aplikacji.
  String? path;

  /// [uploaded] sprzed restartu, bez danych szyfrowania: potwierdzić go nie wolno.
  bool restored = false;
}
