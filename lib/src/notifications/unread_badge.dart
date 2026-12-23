import 'package:flutter/foundation.dart';
import 'package:rc_core/rc_core.dart';

/// Suma nieprzeczytanych jak w kliencie web (`useUnread`): liczba to suma `unread` (wzmianki
/// i rozmowy bezpośrednie przy domyślnym `Unread_Count`), a pokoje z samym `alert` dają kropkę.
@immutable
final class UnreadSummary {
  const UnreadSummary({this.count = 0, this.alert = false});

  /// Licznik z pokoi otwartych na liście, bez archiwalnych i bez tych z `hideUnreadStatus`.
  /// Kropkę daje pokój z `alert`, o ile preferencja `unreadAlert` jest włączona.
  factory UnreadSummary.of(
    Iterable<RoomEntry> rooms, {
    UserPreferences preferences = UserPreferences.empty,
  }) {
    var count = 0;
    var alert = false;
    for (final room in rooms) {
      final s = room.subscription;
      if (!s.open || s.hideUnreadStatus || s.archived) continue;
      if (!s.alert && s.unread <= 0) continue;
      if (s.alert && preferences.unreadAlert) alert = true;
      if (s.unread > 0) count += s.unread;
    }
    return UnreadSummary(count: count, alert: alert);
  }

  static const none = UnreadSummary();

  /// Wzmianki i wiadomości w rozmowach bezpośrednich.
  final int count;

  /// Inne nieprzeczytane (kropka).
  final bool alert;

  bool get isEmpty => count == 0 && !alert;

  /// `12`, `999+`, `•` albo pusty tekst.
  String get label => count > 999
      ? '999+'
      : count > 0
      ? '$count'
      : alert
      ? '•'
      : '';

  /// Suma dwóch kont.
  UnreadSummary operator +(UnreadSummary other) =>
      UnreadSummary(count: count + other.count, alert: alert || other.alert);

  @override
  bool operator ==(Object other) =>
      other is UnreadSummary && other.count == count && other.alert == alert;

  @override
  int get hashCode => Object.hash(count, alert);

  @override
  String toString() => 'UnreadSummary($label)';
}

/// Tytuł okna albo karty z licznikiem, jak w kliencie web: `(3) flutchat`, `(•) flutchat`.
String unreadTitle(String title, UnreadSummary unread) =>
    unread.isEmpty ? title : '(${unread.label}) $title';

/// Liczniki wszystkich kont: każde konto podaje swój, wynik to suma.
class UnreadBadges extends ChangeNotifier
    implements ValueListenable<UnreadSummary> {
  final _byAccount = <String, UnreadSummary>{};
  UnreadSummary _value = UnreadSummary.none;

  @override
  UnreadSummary get value => _value;

  void set(String accountKey, UnreadSummary unread) {
    if (_byAccount[accountKey] == unread) return;
    _byAccount[accountKey] = unread;
    _update();
  }

  void remove(String accountKey) {
    if (_byAccount.remove(accountKey) != null) _update();
  }

  void _update() {
    final next = _byAccount.values.fold(UnreadSummary.none, (a, b) => a + b);
    if (next == _value) return;
    _value = next;
    notifyListeners();
  }
}
