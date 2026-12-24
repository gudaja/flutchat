import 'dart:async';

import 'package:flutchat/src/room/content/playback.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:rc_ui/rc_ui.dart';

/// Odtwarzacz, który zamyka plik bez zwalniania siebie: kolejny [open] używa tego samego
/// rdzenia mpv i tej samej tekstury obrazu.
abstract interface class ReusablePlayback implements MediaPlayback {
  /// Zatrzymuje odtwarzanie i zamyka plik.
  Future<void> stop();
}

/// Jeden żywy odtwarzacz wideo dla wszystkich kafelków (poza przeglądarką). Każdy nowy
/// odtwarzacz z teksturą obrazu zostawiał pamięć natywną, której nie oddawało zwolnienie
/// (f37, f39: ok. 2–4 MB na uruchomienie filmu), więc kafelek dostaje [lease]: widok na
/// wspólny odtwarzacz. Kolejne [lease] odbiera go poprzedniemu, `dispose` widoku zamyka plik
/// ([ReusablePlayback.stop]), a odtwarzacz czeka na następny film. Po [idle] bez widoku
/// odtwarzacz jest zwalniany; po błędzie (np. rdzeń utknął) następny widok dostaje nowy.
/// Odtwarzacz, który nie jest [ReusablePlayback] (poza Linuksem), jest zwalniany razem
/// z widokiem: wtedy pilnuje tylko, żeby naraz był jeden.
final class SharedVideoPlayback {
  SharedVideoPlayback(this._create, {this.idle = const Duration(minutes: 1)});

  final MediaPlayback Function() _create;
  final Duration idle;

  MediaPlayback? _player;
  _Lease? _owner;
  Timer? _idle;

  /// Wspólny odtwarzacz (do testów).
  @visibleForTesting
  MediaPlayback? get player => _player;

  /// Widok na wspólny odtwarzacz; poprzedni widok przestaje nim sterować.
  MediaPlayback lease() {
    _idle?.cancel();
    _owner?._revoke();
    _owner = null;
    var player = _player;
    if (player != null &&
        (player.status.value.failed || player is! ReusablePlayback)) {
      unawaited(player.dispose());
      player = null;
    }
    player ??= _player = _create();
    return _owner = _Lease(this, player);
  }

  void _release(_Lease lease) {
    if (!identical(_owner, lease)) return;
    _owner = null;
    final player = lease._player;
    if (player is ReusablePlayback && !player.status.value.failed) {
      unawaited(player.stop());
    } else {
      _player = null;
      unawaited(player.dispose());
      return;
    }
    _idle = Timer(idle, () {
      if (_owner != null || !identical(_player, player)) return;
      _player = null;
      unawaited(player.dispose());
    });
  }
}

final class _Lease implements MediaPlayback {
  _Lease(this._pool, this._player) {
    _player.status.addListener(_sync);
  }

  final SharedVideoPlayback _pool;
  final MediaPlayback _player;
  final _status = ValueNotifier(const PlaybackStatus());
  bool _active = true;
  bool _opened = false;
  bool _disposed = false;

  void _sync() {
    if (_active && _opened) _status.value = _player.status.value;
  }

  /// Następny widok wziął odtwarzacz.
  void _revoke() {
    if (!_active) return;
    _active = false;
    _player.status.removeListener(_sync);
    if (!_disposed) {
      _status.value = _status.value.copyWith(playing: false, loading: false);
    }
  }

  @override
  ValueListenable<PlaybackStatus> get status => _status;

  @override
  Future<void> open(
    Uri url, {
    Map<String, String> headers = const {},
    bool play = true,
  }) async {
    if (!_active) return;
    _opened = true;
    _status.value = const PlaybackStatus(loading: true);
    // Prędkość zostaje w rdzeniu po poprzednim filmie.
    if (_player.status.value.rate != 1) await _player.setRate(1);
    if (!_active) return;
    await _player.open(url, headers: headers, play: play);
  }

  @override
  Future<void> play() async {
    if (_active) await _player.play();
  }

  @override
  Future<void> pause() async {
    if (_active) await _player.pause();
  }

  @override
  Future<void> seek(Duration position) async {
    if (_active) await _player.seek(position);
  }

  @override
  Future<void> setRate(double rate) async {
    if (_active) await _player.setRate(rate);
  }

  /// Obraz dopiero, gdy wczytał się plik tego widoku: wcześniej tekstura pokazywałaby
  /// ostatnią klatkę poprzedniego filmu.
  @override
  Widget video(BuildContext context) => ValueListenableBuilder(
    valueListenable: _status,
    builder: (context, status, _) => _active && status.duration > Duration.zero
        ? _player.video(context)
        : ColoredBox(color: RcColors.of(context).fontPureBlack),
  );

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    final active = _active;
    _revoke();
    if (active) _pool._release(this);
  }
}
