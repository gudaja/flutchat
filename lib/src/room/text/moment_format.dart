import 'package:intl/intl.dart';

/// Format daty serwera w zapisie moment.js (np. `Message_TimeFormat = LT`), zamieniony
/// na formatter z `intl`.
///
/// Obsługuje formaty lokalne (`LT`, `LTS`, `L`…`LLLL`, `l`…`llll`), znaczniki roku,
/// miesiąca, dnia, dnia tygodnia, godziny, minut, sekund, `A`/`a` i tekst w
/// `[nawiasach]`. Zapis z nieznanym znacznikiem jest odrzucany w całości, a wtedy
/// obowiązuje format zastępczy (format języka). Daty z `intl` wymagają wczytanych danych
/// języka; w aplikacji robi to `flutter_localizations`.
final class MomentFormat {
  /// [pattern] w zapisie moment.js; gdy pusty albo z nieznanym znacznikiem, obowiązuje
  /// [fallback] (też moment.js, np. `LT`), który musi być poprawny.
  factory MomentFormat(
    String pattern, {
    required String locale,
    required String fallback,
  }) {
    final segments = _parse(pattern.trim(), locale);
    if (segments != null) {
      return MomentFormat._(segments, isFallback: false);
    }
    final backup = _parse(fallback, locale);
    if (backup == null) {
      throw ArgumentError.value(fallback, 'fallback', 'nieznany format');
    }
    return MomentFormat._(backup, isFallback: true);
  }

  MomentFormat._(this._segments, {required this.isFallback});

  final List<_Segment> _segments;

  /// Prawda, gdy wzorca nie dało się użyć i obowiązuje format zastępczy.
  final bool isFallback;

  /// [wallClock] to czas ścienny: liczą się jego pola, a nie strefa obiektu.
  String format(DateTime wallClock) {
    final out = StringBuffer();
    for (final segment in _segments) {
      out.write(segment(wallClock));
    }
    return out.toString();
  }
}

typedef _Segment = String Function(DateTime time);

String _two(int value) => value.toString().padLeft(2, '0');

int _hour12(int hour) => hour % 12 == 0 ? 12 : hour % 12;

String _ordinal(int day, String locale) {
  if (!locale.startsWith('en')) return '$day.';
  final suffix = switch (day % 100) {
    11 || 12 || 13 => 'th',
    _ => switch (day % 10) {
      1 => 'st',
      2 => 'nd',
      3 => 'rd',
      _ => 'th',
    },
  };
  return '$day$suffix';
}

/// Formaty lokalne moment.js wyrażone szkieletami `intl` (format języka).
List<_Segment> _localized(String token, String locale) {
  _Segment skeleton(DateFormat format) => format.format;
  _Segment space() =>
      (_) => ' ';
  final time = skeleton(DateFormat.jm(locale));
  return switch (token) {
    'LT' => [time],
    'LTS' => [skeleton(DateFormat.jms(locale))],
    'L' || 'l' => [skeleton(DateFormat.yMd(locale))],
    'LL' => [skeleton(DateFormat.yMMMMd(locale))],
    'LLL' => [skeleton(DateFormat.yMMMMd(locale)), space(), time],
    'LLLL' => [skeleton(DateFormat.yMMMMEEEEd(locale)), space(), time],
    'll' => [skeleton(DateFormat.yMMMd(locale))],
    'lll' => [skeleton(DateFormat.yMMMd(locale)), space(), time],
    'llll' => [skeleton(DateFormat.yMMMEd(locale)), space(), time],
    _ => throw StateError(token),
  };
}

const _localizedTokens = {
  'LLLL', 'llll', 'LTS', 'LLL', 'lll', 'LT', 'LL', 'll', 'L', 'l', //
};

/// Znaczniki od najdłuższego, żeby `MMMM` nie zostało odczytane jako `MM` + `MM`.
const _tokens = [
  'LLLL', 'llll', 'YYYY', 'MMMM', 'dddd', 'LTS', 'LLL', 'lll', 'MMM', 'ddd', //
  'LT', 'LL', 'll', 'YY', 'MM', 'DD', 'Do', 'dd', 'HH', 'hh', 'mm', 'ss', //
  'L', 'l', 'M', 'D', 'd', 'H', 'h', 'm', 's', 'A', 'a',
];

final _letter = RegExp('[A-Za-z]');

/// Null, gdy wzorzec zawiera nieznany znacznik, niedomknięty nawias albo nie ma
/// żadnego znacznika (sam tekst nie jest formatem daty).
List<_Segment>? _parse(String pattern, String locale) {
  // moment.js odmienia nazwę miesiąca, gdy obok jest dzień miesiąca („22 grudnia”),
  // a bez dnia podaje mianownik („grudzień 2026”).
  final withDay = RegExp('D')
      .hasMatch(pattern.replaceAll(RegExp(r'\[[^\]]*\]'), ''));
  // Nazwy z danych języka, bo `DateFormat('MMMM')` to szkielet, który zawsze daje
  // mianownik.
  final symbols = DateFormat(null, locale).dateSymbols;
  final months = withDay ? symbols.MONTHS : symbols.STANDALONEMONTHS;
  final shortMonths = withDay
      ? symbols.SHORTMONTHS
      : symbols.STANDALONESHORTMONTHS;
  final segments = <_Segment>[];
  var tokens = 0;
  var i = 0;
  while (i < pattern.length) {
    final char = pattern[i];
    if (char == '[') {
      final end = pattern.indexOf(']', i + 1);
      if (end < 0) return null;
      final literal = pattern.substring(i + 1, end);
      segments.add((_) => literal);
      i = end + 1;
      continue;
    }
    if (!_letter.hasMatch(char)) {
      segments.add((_) => char);
      i++;
      continue;
    }
    final token = _tokens.where((t) => pattern.startsWith(t, i)).firstOrNull;
    if (token == null) return null;
    tokens++;
    i += token.length;
    if (_localizedTokens.contains(token)) {
      segments.addAll(_localized(token, locale));
      continue;
    }
    segments.add(switch (token) {
      'YYYY' => (t) => t.year.toString().padLeft(4, '0'),
      'YY' => (t) => _two(t.year % 100),
      'MMMM' => (t) => months[t.month - 1],
      'MMM' => (t) => shortMonths[t.month - 1],
      'MM' => (t) => _two(t.month),
      'M' => (t) => '${t.month}',
      'DD' => (t) => _two(t.day),
      'Do' => (t) => _ordinal(t.day, locale),
      'D' => (t) => '${t.day}',
      'dddd' => (t) => symbols.WEEKDAYS[t.weekday % 7],
      'ddd' || 'dd' => (t) => symbols.SHORTWEEKDAYS[t.weekday % 7],
      'd' => (t) => '${t.weekday % 7}',
      'HH' => (t) => _two(t.hour),
      'H' => (t) => '${t.hour}',
      'hh' => (t) => _two(_hour12(t.hour)),
      'h' => (t) => '${_hour12(t.hour)}',
      'mm' => (t) => _two(t.minute),
      'm' => (t) => '${t.minute}',
      'ss' => (t) => _two(t.second),
      's' => (t) => '${t.second}',
      'A' => (t) => t.hour < 12 ? 'AM' : 'PM',
      'a' => (t) => t.hour < 12 ? 'am' : 'pm',
      _ => throw StateError(token),
    });
  }
  return tokens == 0 ? null : segments;
}
