import 'dart:async';

import 'package:rc_core/rc_core.dart';
import 'package:rc_data/src/request_budget.dart';
import 'package:rc_data/src/sync_config.dart';
import 'package:rc_data/src/sync_engine.dart';

/// Sprawdza usunięcia w pokojach z wyników szukania (ARC-05). Wiadomość usunięta ręcznie
/// w pokoju, którego nikt nie obserwuje, zostałaby w bazie i w wynikach: zdarzenie
/// `deleteMessage` dociera tylko z pokoi obserwowanych.
///
/// Pokoje z najnowszych wyników idą pierwsze, po jednym żądaniu w ramach [RequestBudget]
/// (wspólnego z uzgadnianiem archiwum). Pokój sprawdzony w ciągu
/// [SyncConfig.deletionCheckFreshness] albo obserwowany na żywo jest pomijany. Bez
/// połączenia nic nie robi: wyniki z urządzenia zostają.
class DeletionCheck {
  DeletionCheck({
    required this._engine,
    required this._budget,
    required this._config,
    required this._onError,
    Duration Function()? clock,
  }) : _clock = clock ?? monotonicClock();

  final SyncEngine _engine;
  final RequestBudget _budget;
  final SyncConfig _config;
  final ErrorReporter _onError;
  final Duration Function() _clock;

  final _checked = <String, Duration>{};
  final _queue = <String>[];
  Future<void>? _loop;
  bool _sleeping = false;
  bool _closed = false;
  Completer<void> _wake = Completer<void>();

  /// Czy nic nie trwa poza czekaniem na limit żądań. Do testów.
  bool get isIdle => _loop == null || _sleeping;

  bool _skip(String rid) {
    final checked = _checked[rid];
    return _engine.isLive(rid) ||
        (checked != null &&
            _clock() - checked < _config.deletionCheckFreshness);
  }

  /// Dopisuje pokoje [rids] na początek kolejki.
  void check(Iterable<String> rids) {
    if (_closed || !_engine.isConnected) return;
    final due = [
      for (final rid in rids)
        if (!_skip(rid)) rid,
    ];
    if (due.isEmpty) return;
    _queue
      ..removeWhere(due.contains)
      ..insertAll(0, due);
    _loop ??= _run().whenComplete(() => _loop = null);
  }

  Future<void> _run() async {
    while (_queue.isNotEmpty && !_closed) {
      if (!_engine.isConnected) {
        _queue.clear();
        return;
      }
      final rid = _queue.first;
      if (_skip(rid)) {
        _queue.remove(rid);
        continue;
      }
      try {
        String? cursor;
        var pages = 0;
        do {
          if (!await _turn()) return;
          if (!_engine.isConnected) {
            _queue.clear();
            return;
          }
          cursor = await _engine.checkDeleted(rid, cursor: cursor);
        } while (cursor != null && ++pages < _config.maxSyncPages);
        _done(rid);
      } on RcRateLimitedException catch (error) {
        await _sleep(error.retryAfter ?? _config.archiveRateLimitWait);
      } on RcNetworkException {
        _queue.clear();
        return;
      } on RcException {
        // Odmowa serwera (np. brak dostępu): pokój do następnego terminu świeżości.
        _done(rid);
      } on Object catch (error, stackTrace) {
        _onError(error, stackTrace);
        _done(rid);
      }
    }
  }

  void _done(String rid) {
    _checked[rid] = _clock();
    _queue.remove(rid);
  }

  /// Czeka na miejsce w limicie żądań; fałsz po [close].
  Future<bool> _turn() async {
    while (!_closed) {
      final wait = _budget.reserve();
      if (wait == null) return true;
      await _sleep(wait);
    }
    return false;
  }

  Future<void> _sleep(Duration delay) async {
    _sleeping = true;
    _wake = Completer<void>();
    try {
      await Future.any([Future<void>.delayed(delay), _wake.future]);
    } finally {
      _sleeping = false;
    }
  }

  Future<void> close() async {
    _closed = true;
    _queue.clear();
    if (!_wake.isCompleted) _wake.complete();
    await _loop;
  }
}
