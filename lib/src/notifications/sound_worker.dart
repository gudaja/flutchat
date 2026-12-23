import 'dart:async';
import 'dart:isolate';

import 'package:flutter/foundation.dart';

/// Odtworzenie jednego dźwięku (np. odtwarzacz media_kit).
abstract interface class SoundEngine {
  /// Kończy się, gdy odtwarzacz przyjął dźwięk.
  Future<void> play(String url, double volume);
}

/// Tworzy [SoundEngine] w izolacie, który będzie z niego korzystał. Musi to być funkcja
/// najwyższego poziomu albo statyczna, bo trafia do innego izolatu.
typedef SoundEngineFactory = SoundEngine Function();

/// Dźwięki po kolei na jednym odtwarzaczu: następny zaczyna się dopiero, gdy poprzedni
/// skończył `play`, a z czekających zostaje tylko najnowszy (w serii wzmianek nie gra
/// zaległa kolejka, tylko ostatni dźwięk). Bez tego dwa konta naraz przeplatały na wspólnym
/// odtwarzaczu głośność i plik dwóch dźwięków.
final class SerialSoundQueue {
  SerialSoundQueue(this._createEngine, {this.onDone});

  final SoundEngineFactory _createEngine;

  /// Wywoływane z numerem zagranego żądania; pominięte (starsze) mają mniejsze numery.
  final void Function(int id)? onDone;

  SoundEngine? _engine;
  ({int id, String url, double volume})? _next;
  bool _busy = false;

  void add(int id, String url, double volume) {
    _next = (id: id, url: url, volume: volume);
    if (!_busy) unawaited(_drain());
  }

  Future<void> _drain() async {
    _busy = true;
    for (var request = _next; request != null; request = _next) {
      _next = null;
      try {
        await (_engine ??= _createEngine()).play(request.url, request.volume);
      } on Object catch (error) {
        debugPrint('Dźwięk powiadomienia: ${error.runtimeType}');
      }
      onDone?.call(request.id);
    }
    _busy = false;
  }
}

/// Dźwięki powiadomień w osobnym izolacie ([isolated]) albo w bieżącym.
///
/// Odtwarzacz media_kit woła libmpv także synchronicznie (np. przy tworzeniu odtwarzacza
/// i ustawianiu opcji). Gdy rdzeń mpv utknie w wyjściu dźwięku (na Linuksie: PipeWire bez
/// serwera albo serwer, który nie odpowiada), takie wywołanie czeka bez końca. W izolacie
/// głównym zatrzymałoby to wątek interfejsu i całą aplikację; w osobnym izolacie milkną tylko
/// dźwięki.
///
/// Gdy odtwarzacz nie przyjął dźwięku przez [stuckAfter], kolejne dźwięki idą do [fallback]
/// (dźwięk systemu), a zablokowany izolat zostaje porzucony.
final class SoundWorker {
  SoundWorker(
    this._createEngine, {
    required this.isolated,
    required this.fallback,
    this.stuckAfter = const Duration(seconds: 10),
  });

  final SoundEngineFactory _createEngine;
  final bool isolated;
  final void Function() fallback;
  final Duration stuckAfter;

  final _clock = Stopwatch()..start();
  int _sent = 0;
  int _done = 0;
  Duration? _waitingSince;
  bool _stuck = false;

  SerialSoundQueue? _inline;
  ReceivePort? _replies;
  Isolate? _isolate;
  SendPort? _worker;
  (int, String, double)? _early;

  /// Czy odtwarzacz przestał odpowiadać i dźwięki idą do [fallback].
  bool get stuck => _stuck;

  /// Czy odtwarzacz ma jeszcze nieprzyjęte dźwięki.
  @visibleForTesting
  bool get busy => _waitingSince != null;

  void play(String url, double volume) {
    final since = _waitingSince;
    if (!_stuck && since != null && _clock.elapsed - since > stuckAfter) {
      debugPrint(
        'Dźwięk powiadomienia: odtwarzacz nie odpowiada, dźwięk systemu',
      );
      _stuck = true;
    }
    if (_stuck) {
      fallback();
      return;
    }
    final id = ++_sent;
    _waitingSince ??= _clock.elapsed;
    if (!isolated) {
      (_inline ??= SerialSoundQueue(
        _createEngine,
        onDone: _onDone,
      )).add(id, url, volume);
      return;
    }
    if (_worker case final worker?) {
      worker.send((id, url, volume));
      return;
    }
    _early = (id, url, volume);
    if (_replies == null) unawaited(_spawn());
  }

  void _onDone(int id) {
    if (id > _done) _done = id;
    // Postęp: czas liczy się od nowa, a bez zaległych żądań nie liczy się wcale.
    _waitingSince = _done >= _sent ? null : _clock.elapsed;
  }

  Future<void> _spawn() async {
    final replies = _replies = ReceivePort();
    replies.listen((message) {
      switch (message) {
        case final SendPort port:
          _worker = port;
          if (_early case final early?) port.send(early);
          _early = null;
        case final int id:
          _onDone(id);
        case _:
          // Nieobsłużony błąd w izolacie (onError): dalej tylko dźwięk systemu.
          debugPrint('Dźwięk powiadomienia: błąd izolatu');
          _stuck = true;
      }
    });
    try {
      _isolate = await Isolate.spawn(
        _workerMain,
        (_createEngine, replies.sendPort),
        onError: replies.sendPort,
        debugName: 'dźwięki powiadomień',
      );
    } on Object catch (error) {
      debugPrint('Dźwięk powiadomienia: bez izolatu (${error.runtimeType})');
      _stuck = true;
    }
  }

  /// Dla testów: zamyka izolat i port.
  void dispose() {
    _isolate?.kill(priority: Isolate.immediate);
    _replies?.close();
  }
}

void _workerMain((SoundEngineFactory, SendPort) args) {
  final (createEngine, replies) = args;
  final requests = ReceivePort();
  final queue = SerialSoundQueue(createEngine, onDone: replies.send);
  requests.listen((message) {
    final (id, url, volume) = message as (int, String, double);
    queue.add(id, url, volume);
  });
  replies.send(requests.sendPort);
}
