import 'dart:async';

import 'package:rc_rest/rc_rest.dart';

/// Zegar sterowany z testu. Czas płynie tylko przez [elapse] albo, przy [autoElapse],
/// sam do najbliższego zaplanowanego timera (w mikrozadaniu, bez prawdziwego czekania).
class FakeRetryClock implements RetryClock {
  FakeRetryClock({this.autoElapse = true});

  final bool autoElapse;
  DateTime current = DateTime.utc(2026, 12, 22, 20, 47, 38);

  /// Wszystkie zaplanowane czekania, w kolejności.
  final scheduled = <Duration>[];
  final _timers = <_FakeTimer>[];

  /// Timery, które jeszcze nie wybiły i nie zostały odwołane.
  int get pending => _timers.where((t) => t.isActive).length;

  @override
  DateTime now() => current;

  @override
  Timer schedule(Duration delay, void Function() callback) {
    scheduled.add(delay);
    final timer = _FakeTimer(current.add(delay), callback);
    _timers.add(timer);
    if (autoElapse) {
      scheduleMicrotask(() {
        if (!timer.isActive) return;
        if (timer.due.isAfter(current)) current = timer.due;
        _fireDue();
      });
    }
    return timer;
  }

  /// Przesuwa czas i odpala timery, których termin minął.
  void elapse(Duration duration) {
    current = current.add(duration);
    _fireDue();
  }

  void _fireDue() {
    final due = _timers.where((t) => t.isActive && !t.due.isAfter(current));
    for (final timer in due.toList()) {
      timer.fire();
    }
    _timers.removeWhere((t) => !t.isActive);
  }
}

class _FakeTimer implements Timer {
  _FakeTimer(this.due, this._callback);

  final DateTime due;
  final void Function() _callback;
  bool _active = true;

  void fire() {
    if (!_active) return;
    _active = false;
    _callback();
  }

  @override
  void cancel() => _active = false;

  @override
  bool get isActive => _active;

  @override
  int get tick => 0;
}
