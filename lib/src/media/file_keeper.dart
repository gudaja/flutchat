import 'dart:async';

import 'package:flutchat/src/media/kept_files.dart';
import 'package:flutter/foundation.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_rest/rc_rest.dart';

/// Co robią kopie plików w tle.
enum KeeperActivity {
  /// Nic do zrobienia albo kopie wyłączone.
  idle,

  /// Kopiuje pliki.
  copying,

  /// Czeka na sieć bez limitu danych (urządzenie jest w sieci komórkowej).
  waitingForUnmetered,
}

/// Kopie plików archiwum w tle (ARC-03): przy włączonym archiwum i kopiach plików pobiera
/// po jednym pliku z wiadomości w bazie, od najnowszych, z przerwą [delay]. Nie pobiera w sieci
/// komórkowej (`metered`), plików większych niż limit pliku ani ponad limit miejsca: wtedy
/// najpierw usuwa kopie z najstarszych wiadomości, a gdy to za mało, pomija plik. Kopie
/// wiadomości, których nie ma już na urządzeniu (np. usuniętych ręcznie), usuwa. Wznawia się
/// samo: stan to kopie na dysku, więc po restarcie zaczyna od pierwszego brakującego pliku.
class FileKeeper {
  FileKeeper({
    required this._archive,
    required this._kept,
    required this._network,
    required this._urls,
    Stream<bool>? metered,
    this._changes,
    this.delay = const Duration(seconds: 2),
    this.interval = const Duration(minutes: 15),
    this.pageSize = 100,
  }) : _meteredChanges = metered;

  final MessageArchive _archive;
  final KeptFiles _kept;
  final RcMediaClient _network;
  final ServerMediaUrls _urls;
  final Stream<bool>? _meteredChanges;
  final Stream<Object?>? _changes;

  /// Przerwa między pobraniami.
  final Duration delay;

  /// Co ile przegląda wszystkie wiadomości (np. starsze pobrane przez archiwum); zmiana
  /// w bazie przegląda tylko najnowszą stronę.
  final Duration interval;
  final int pageSize;

  final activity = ValueNotifier(KeeperActivity.idle);

  bool _enabled = false;
  KeptFilesSettings _settings = const KeptFilesSettings();
  bool _metered = false;
  bool _running = false;
  bool _dirty = true;

  /// Następne przejście obejmuje wszystkie wiadomości, nie tylko najnowszą stronę.
  bool _full = true;
  Completer<void> _wake = Completer<void>();
  Future<void>? _loop;
  RcCancelToken? _current;
  Timer? _timer;
  final _subscriptions = <StreamSubscription<Object?>>[];

  /// Pliki, których nie da się skopiować w tym uruchomieniu (brak na serwerze, za duże).
  final _skipped = <String>{};

  KeptFilesSettings get settings => _settings;

  void start() {
    if (_running) return;
    _running = true;
    _subscriptions
      ..add(
        _archive.watchEnabled().listen((enabled) {
          _enabled = enabled;
          _poke();
        }, onError: (Object _) {}),
      )
      ..add(
        _archive.watchFileSettings().listen((settings) {
          if (settings != _settings) _skipped.clear();
          _settings = settings;
          _poke();
        }, onError: (Object _) {}),
      );
    if (_meteredChanges case final metered?) {
      _subscriptions.add(
        metered.listen((value) {
          _metered = value;
          if (value) _current?.cancel();
          _poke();
        }, onError: (Object _) {}),
      );
    }
    if (_changes case final changes?) {
      // Zmiana w bazie to zwykle nowa wiadomość: wystarczy najnowsza strona. Przejście po
      // wszystkich przy każdej wiadomości obciążałoby aplikację przy dużym archiwum.
      _subscriptions.add(
        changes.listen((_) => _poke(full: false), onError: (_) {}),
      );
    }
    _timer = Timer.periodic(interval, (_) => _poke());
    _loop = _run();
  }

  /// Przegląda wiadomości od nowa: wszystkie albo ([full] fałsz) najnowszą stronę.
  void _poke({bool full = true}) {
    _dirty = true;
    _full |= full;
    if (!_wake.isCompleted) _wake.complete();
  }

  Future<void> stop() async {
    if (!_running) return;
    _running = false;
    _timer?.cancel();
    _current?.cancel();
    // Bez czekania: odpięcie od usługi sieci systemu (connectivity_plus na Linuksie) potrafi
    // nie skończyć się nigdy, a na zatrzymanie czeka wylogowanie.
    for (final s in _subscriptions) {
      s.cancel().ignore();
    }
    _subscriptions.clear();
    if (!_wake.isCompleted) _wake.complete();
    await _loop;
  }

  /// Czy nic nie robi (do testów).
  bool get isIdle => !_dirty && !_busy;
  bool _busy = false;

  void _set(KeeperActivity value) {
    if (_running && activity.value != value) activity.value = value;
  }

  Future<void> _run() async {
    await _kept.load();
    while (_running) {
      if (!_dirty) {
        _set(
          _active && _metered
              ? KeeperActivity.waitingForUnmetered
              : KeeperActivity.idle,
        );
        _wake = Completer<void>();
        await _wake.future;
        continue;
      }
      _dirty = false;
      final full = _full;
      _full = false;
      _busy = true;
      try {
        await _forgetDeleted();
        await _fitLimit();
        if (_active && !_metered) await _pass(full: full);
      } on RcException catch (error) {
        debugPrint('Kopie plików: ${error.runtimeType}');
        // Sieć albo baza: kolejna próba po przerwie.
        _dirty = true;
        _full |= full;
        await _pause(delay * 15);
      } finally {
        _busy = false;
      }
    }
  }

  Future<void> _pause(Duration time) async {
    _wake = Completer<void>();
    await Future.any([Future<void>.delayed(time), _wake.future]);
  }

  bool get _active =>
      _enabled && _pauses == 0 && _settings.mode != KeptFilesMode.off;

  int _pauses = 0;

  /// Bez nowych kopii na czas [action], np. przywracania kopii z pliku archiwum (ARC-04): to
  /// przywrócenie włącza archiwum, a kopie w tle pobierałyby z serwera te same pliki. Trwające
  /// pobranie jest przerywane i wraca w kolejnym przejściu.
  Future<T> paused<T>(Future<T> Function() action) async {
    _pauses++;
    _current?.cancel();
    try {
      return await action();
    } finally {
      _pauses--;
      if (_pauses == 0) _poke();
    }
  }

  /// Usuwa kopie wiadomości, których nie ma już na urządzeniu: usuniętych ręcznie, ze skasowanego
  /// pokoju albo z usuniętej historii opuszczonego (ARC-09).
  Future<void> _forgetDeleted() async {
    final byMessage = <String, List<String>>{};
    for (final file in _kept.entries) {
      (byMessage[file.messageId] ??= []).add(file.key);
    }
    if (byMessage.isEmpty) return;
    final deleted = await _archive.missingMessages(byMessage.keys.toSet());
    await _kept.remove([for (final id in deleted) ...byMessage[id]!]);
  }

  /// Usuwa kopie z najstarszych wiadomości, aż zmieszczą się w limicie.
  Future<void> _fitLimit({int? limit, int extra = 0, DateTime? before}) async {
    final max = limit ?? _settings.maxBytes;
    if (max == null) return;
    var total = _kept.totalBytes + extra;
    if (total <= max) return;
    final oldest = [
      for (final f in _kept.entries)
        if (before == null || f.ts.isBefore(before)) f,
    ]..sort((a, b) => a.ts.compareTo(b.ts));
    final gone = <String>[];
    for (final f in oldest) {
      if (total <= max) break;
      gone.add(f.key);
      total -= f.size;
    }
    await _kept.remove(gone);
  }

  /// Bajty kopii z wiadomości nie starszych niż [ts]: tych limit nie usunie dla pliku z [ts].
  int _newerBytes(DateTime ts) => _kept.entries
      .where((f) => !f.ts.isBefore(ts))
      .fold(0, (sum, f) => sum + f.size);

  /// Jedno przejście po wiadomościach z plikami od najnowszej ([full] fałsz: tylko najnowsza
  /// strona): kopiuje brakujące pliki.
  Future<void> _pass({required bool full}) async {
    String? next;
    do {
      final page = await _archive.messagesWithFiles(
        next: next,
        limit: pageSize,
      );
      for (final message in page.messages) {
        for (final link in keptLinks(message.attachments, _settings.mode)) {
          if (!_running || !_active || _metered) return;
          final url = _urls.file(link.link);
          if (url == null) continue;
          final key = ServerMediaUrls.cacheKey(url);
          if (_kept.has(key) || _skipped.contains(key)) continue;
          final room = _room(link.size, message.ts);
          if (room != null && room <= 0) {
            _skipped.add(key);
            continue;
          }
          await _copy(message, url, key, room);
          await Future<void>.delayed(delay);
        }
      }
      next = page.next;
    } while (full && next != null && _running);
  }

  /// Ile bajtów może mieć kopia pliku z wiadomości z [ts] (null: bez limitu); zero albo mniej:
  /// nie zmieści się.
  int? _room(int? size, DateTime ts) {
    final file = _settings.maxFileBytes;
    final all = _settings.maxBytes;
    if (size != null && file != null && size > file) return 0;
    final free = all == null ? null : all - _newerBytes(ts);
    if (size != null && free != null && size > free) return 0;
    return switch ((file, free)) {
      (null, null) => null,
      (final int f, null) => f,
      (null, final int a) => a,
      (final int f, final int a) => f < a ? f : a,
    };
  }

  Future<void> _copy(Message message, Uri url, String key, int? room) async {
    _set(KeeperActivity.copying);
    final cancel = _current = RcCancelToken();
    try {
      final response = await _network.open(url, cancel: cancel);
      final size = response.length;
      if (size != null && room != null && size > room) {
        _skipped.add(key);
        await response.body.listen(null).cancel();
        return;
      }
      if (size != null) {
        await _fitLimit(extra: size, before: message.ts);
      }
      await _kept.keep(
        KeptFile(
          key: key,
          messageId: message.id,
          rid: message.rid,
          ts: message.ts,
        ),
        response.body,
        maxBytes: room,
        contentType: response.contentType,
      );
      // Rozmiar nieznany przed pobraniem: limit dopiero teraz.
      if (size == null) await _fitLimit();
    } on KeptFileTooLarge {
      _skipped.add(key);
    } on RcCancelledException {
      // Sieć komórkowa, zmiana ustawień albo zamknięcie: plik wróci w kolejnym przejściu.
      _dirty = true;
      _full = true;
    } on RcApiException catch (error) {
      if (error.statusCode == 404 || error is RcForbiddenException) {
        _skipped.add(key);
      } else {
        rethrow;
      }
    } on RcForbiddenException {
      _skipped.add(key);
    } finally {
      _current = null;
    }
  }
}
