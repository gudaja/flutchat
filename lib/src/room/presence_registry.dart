import 'package:rc_core/rc_core.dart';

/// Wspólny zbiór użytkowników, których obecność śledzimy.
///
/// [RcRealtime.watchPresence] zastępuje cały zbiór, więc kilka ekranów nie może wołać go
/// niezależnie. Każdy zgłasza swoich użytkowników tutaj i dostaje funkcję zwalniającą.
class PresenceRegistry {
  PresenceRegistry(this._realtime);

  final RcRealtime _realtime;
  final _counts = <String, int>{};

  Set<String> get watched => _counts.keys.toSet();

  /// Dodaje [userIds] do śledzonych. Zwraca funkcję, która je zwalnia (wywołanie drugi raz
  /// nic nie robi).
  void Function() watch(Set<String> userIds) {
    if (userIds.isEmpty) return () {};
    final ids = {...userIds};
    var added = false;
    for (final id in ids) {
      final count = _counts[id] ?? 0;
      _counts[id] = count + 1;
      added |= count == 0;
    }
    if (added) _realtime.watchPresence(watched);
    var released = false;
    return () {
      if (released) return;
      released = true;
      var removed = false;
      for (final id in ids) {
        final count = _counts[id]!;
        if (count == 1) {
          _counts.remove(id);
          removed = true;
        } else {
          _counts[id] = count - 1;
        }
      }
      if (removed) _realtime.watchPresence(watched);
    };
  }
}
