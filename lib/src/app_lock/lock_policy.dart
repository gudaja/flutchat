import 'package:flutter/foundation.dart';
import 'package:rc_core/rc_core.dart';

/// Czasy blokady do wyboru, w sekundach: jak `defaultAutoLockOptions` aplikacji mobilnej
/// Rocket.Chat (od razu, 1, 5, 15, 30 minut, godzina).
const lockTimeouts = [0, 60, 300, 900, 1800, 3600];

/// Czas blokady, gdy użytkownik go nie wybrał (`DEFAULT_AUTO_LOCK` oryginału).
const defaultLockTimeout = 1800;

/// Ile błędnych prób przechodzi bez przerwy.
const freeAttempts = 4;

/// Przerwa po [failures] kolejnych błędnych próbach: pierwsze [freeAttempts] bez przerwy,
/// potem 30 s, minuta, 5 minut, 15 minut i odtąd godzina po każdej próbie. Licznik
/// przetrwa ponowne uruchomienie (zapisany razem ze skrótem kodu).
Duration retryDelay(int failures) {
  final over = failures - freeAttempts;
  if (over <= 0) return Duration.zero;
  const steps = [
    Duration(seconds: 30),
    Duration(minutes: 1),
    Duration(minutes: 5),
    Duration(minutes: 15),
  ];
  return over <= steps.length ? steps[over - 1] : const Duration(hours: 1);
}

/// Wymóg blokady z ustawień publicznych serwera (`Force_Screen_Lock`,
/// `Force_Screen_Lock_After`), jak w aplikacji mobilnej Rocket.Chat.
@immutable
final class ServerLockRule {
  const ServerLockRule({required this.force, required this.afterSeconds});

  static ServerLockRule fromSettings(ServerSettings settings) => ServerLockRule(
    force: settings.flag('Force_Screen_Lock'),
    afterSeconds: settings.integer('Force_Screen_Lock_After'),
  );

  /// Serwer wymaga blokady: nie da się jej wyłączyć, a bez kodu trzeba go ustawić.
  final bool force;

  /// Najdłuższy czas blokady w sekundach; obowiązuje tylko z [force] i gdy jest dodatni
  /// (0 znaczy „domyślny czas aplikacji”).
  final int afterSeconds;

  /// Najdłuższy dozwolony czas blokady; null: bez ograniczenia.
  int? get maxTimeout => force && afterSeconds > 0 ? afterSeconds : null;

  @override
  bool operator ==(Object other) =>
      other is ServerLockRule &&
      other.force == force &&
      other.afterSeconds == afterSeconds;

  @override
  int get hashCode => Object.hash(force, afterSeconds);

  @override
  String toString() => 'ServerLockRule($force, $afterSeconds)';
}

/// Połączone wymogi wszystkich otwartych kont: najsurowszy wygrywa.
@immutable
final class LockRequirement {
  const LockRequirement({this.forced = false, this.maxTimeout, this.servers});

  static LockRequirement combine(Map<String, ServerLockRule> rules) {
    final forcing = [
      for (final MapEntry(:key, :value) in rules.entries)
        if (value.force) key,
    ];
    final limits = rules.values.map((r) => r.maxTimeout).nonNulls;
    return LockRequirement(
      forced: forcing.isNotEmpty,
      maxTimeout: limits.isEmpty
          ? null
          : limits.reduce((a, b) => a < b ? a : b),
      servers: forcing.isEmpty ? null : List.unmodifiable(forcing),
    );
  }

  /// Któryś serwer wymaga blokady.
  final bool forced;

  /// Najkrótszy z czasów narzuconych przez serwery, w sekundach.
  final int? maxTimeout;

  /// Klucze kont, których serwery wymagają blokady.
  final List<String>? servers;

  /// Czas blokady po uwzględnieniu wymogów: wybór użytkownika, ale nie dłuższy niż serwer.
  int effectiveTimeout(int chosen) {
    final max = maxTimeout;
    return max != null && max < chosen ? max : chosen;
  }

  @override
  bool operator ==(Object other) =>
      other is LockRequirement &&
      other.forced == forced &&
      other.maxTimeout == maxTimeout &&
      listEquals(other.servers, servers);

  @override
  int get hashCode =>
      Object.hash(forced, maxTimeout, Object.hashAll(servers ?? const []));
}
