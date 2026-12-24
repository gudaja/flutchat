import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:intl/date_symbol_data_local.dart' show dateTimeSymbolMap;
import 'package:intl/date_time_patterns.dart' show dateTimePatternMap;
import 'package:intl/number_symbols_data.dart' show numberFormatSymbols;

/// Format „Ogólny” (General).
const generalFormat = 'General';

/// Krótka data w języku interfejsu (wbudowany format 14 Excela).
const localeShortDateFormat = '\u0000date';

/// Krótka data z godziną w języku interfejsu (wbudowany format 22 Excela).
const localeDateTimeFormat = '\u0000datetime';

/// Godzina w języku interfejsu (np. wartość czasu bez stylu w ods).
const localeTimeFormat = '\u0000time';

/// Separatory liczb, nazwy miesięcy i dni oraz formaty daty języka interfejsu. Tylko
/// wartości, więc można je przekazać do osobnego wątku.
@immutable
final class TableLocale {
  const TableLocale({
    required this.decimal,
    required this.group,
    required this.months,
    required this.shortMonths,
    required this.standaloneMonths,
    required this.standaloneShortMonths,
    required this.weekdays,
    required this.shortWeekdays,
    required this.am,
    required this.pm,
    required this.shortDate,
    required this.shortTime,
    required this.trueText,
    required this.falseText,
  });

  /// Dane języka [localeName] z `intl` (wartości logiczne jak w arkuszu tego języka).
  factory TableLocale.of(
    String localeName, {
    required String trueText,
    required String falseText,
  }) {
    final key = _localeKey(localeName);
    final base = _cache.putIfAbsent(key, () => _load(key));
    return TableLocale(
      decimal: base.decimal,
      group: base.group,
      months: base.months,
      shortMonths: base.shortMonths,
      standaloneMonths: base.standaloneMonths,
      standaloneShortMonths: base.standaloneShortMonths,
      weekdays: base.weekdays,
      shortWeekdays: base.shortWeekdays,
      am: base.am,
      pm: base.pm,
      shortDate: base.shortDate,
      shortTime: base.shortTime,
      trueText: trueText,
      falseText: falseText,
    );
  }

  final String decimal;
  final String group;

  /// Nazwy miesięcy w dacie z dniem (po polsku w dopełniaczu: „stycznia”).
  final List<String> months;
  final List<String> shortMonths;

  /// Nazwy miesięcy bez dnia („styczeń”).
  final List<String> standaloneMonths;
  final List<String> standaloneShortMonths;

  /// Dni tygodnia od niedzieli.
  final List<String> weekdays;
  final List<String> shortWeekdays;
  final String am;
  final String pm;

  /// Krótka data i godzina w składni formatów Excela.
  final String shortDate;
  final String shortTime;
  final String trueText;
  final String falseText;

  static final _cache = <String, TableLocale>{};

  static String _localeKey(String name) {
    final language = name.split(RegExp('[-_]')).first.toLowerCase();
    return numberFormatSymbols.containsKey(language) ? language : 'en';
  }

  static TableLocale _load(String key) {
    final numbers = numberFormatSymbols[key]!;
    final dates = dateTimeSymbolMap()[key] ?? dateTimeSymbolMap()['en']!;
    final patterns = dateTimePatternMap()[key] ?? dateTimePatternMap()['en']!;
    return TableLocale(
      decimal: numbers.DECIMAL_SEP,
      group: numbers.GROUP_SEP,
      months: dates.MONTHS,
      shortMonths: dates.SHORTMONTHS,
      standaloneMonths: dates.STANDALONEMONTHS,
      standaloneShortMonths: dates.STANDALONESHORTMONTHS,
      weekdays: dates.WEEKDAYS,
      shortWeekdays: dates.SHORTWEEKDAYS,
      am: dates.AMPMS.first,
      pm: dates.AMPMS.last,
      shortDate: icuToExcelFormat(patterns['yMd'] ?? 'y-MM-dd'),
      shortTime: icuToExcelFormat(patterns['jm'] ?? 'HH:mm'),
      trueText: 'TRUE',
      falseText: 'FALSE',
    );
  }
}

/// Wzorzec daty ICU (`d.MM.y`, `h:mm a`) w składni formatów Excela.
String icuToExcelFormat(String pattern) {
  final out = StringBuffer();
  var i = 0;
  while (i < pattern.length) {
    final ch = pattern[i];
    if (ch == "'") {
      final end = pattern.indexOf("'", i + 1);
      final text = end < 0
          ? pattern.substring(i + 1)
          : pattern.substring(i + 1, end);
      if (text.isEmpty) {
        out.write(r"\'");
      } else {
        out.write('"$text"');
      }
      i = end < 0 ? pattern.length : end + 1;
      continue;
    }
    var j = i;
    while (j < pattern.length && pattern[j] == ch) {
      j++;
    }
    final n = j - i;
    switch (ch) {
      case 'y':
        out.write(n == 2 ? 'yy' : 'yyyy');
      case 'M' || 'L':
        out.write(
          n >= 4
              ? 'mmmm'
              : n == 3
              ? 'mmm'
              : n == 2
              ? 'mm'
              : 'm',
        );
      case 'd':
        out.write(n >= 2 ? 'dd' : 'd');
      case 'E':
        out.write(n >= 4 ? 'dddd' : 'ddd');
      case 'H' || 'k' || 'h' || 'K':
        out.write(n >= 2 ? 'hh' : 'h');
      case 'm':
        out.write('mm');
      case 's':
        out.write('ss');
      case 'a':
        out.write('AM/PM');
      default:
        for (var k = 0; k < n; k++) {
          final c = pattern[i + k];
          out.write(RegExp('[A-Za-z0-9]').hasMatch(c) ? '\\$c' : c);
        }
    }
    i = j;
  }
  return out.toString();
}

/// Wyświetlanie wartości według formatu komórki (składnia formatów Excela, także formaty
/// z ods przepisane na nią): liczby, procenty, waluty, ułamki, notacja naukowa, daty
/// i godziny (systemy dat [TableDates]).
final class CellFormatter {
  CellFormatter(this.locale, {this.dates = TableDates.excel1900});

  final TableLocale locale;

  /// Od którego dnia liczone są daty.
  final TableDates dates;

  final _parsed = <String, _Format>{};

  _Format _format(String code) => _parsed.putIfAbsent(code, () {
    final resolved = switch (code) {
      localeShortDateFormat => locale.shortDate,
      localeDateTimeFormat => '${locale.shortDate} ${locale.shortTime}',
      localeTimeFormat => locale.shortTime,
      _ => code,
    };
    return _Format.parse(resolved);
  });

  /// Czy [code] pokazuje datę albo godzinę.
  bool isDate(String code) => _format(code).sections.any((s) => s.isDate);

  /// Liczba [value] w formacie [code].
  String number(double value, String code) {
    if (value.isNaN || value.isInfinite) return '#NUM!';
    final format = _format(code);
    final section = format.forNumber(value);
    if (section == null) return general(value);
    if (section.literalOnly) {
      if (section.tokens.isEmpty && format.sections.length == 1) {
        return general(value);
      }
      return section.decorate(this, null);
    }
    if (section.isGeneral) {
      return section.decorate(
        this,
        general(section.autoSign ? value : value.abs()),
      );
    }
    if (section.isDate) {
      return _date(value, section) ?? general(value);
    }
    return _number(value, section);
  }

  /// Napis [text] w formacie [code] (sekcja tekstu z `@`).
  String text(String text, String code) {
    if (code == generalFormat || code == '@') return text;
    final section = _format(code).textSection;
    if (section == null) return text;
    final out = StringBuffer();
    for (final t in section.tokens) {
      if (t.kind == _K.at) {
        out.write(text);
      } else if (t.kind == _K.literal) {
        out.write(t.text);
      }
    }
    return out.toString();
  }

  /// Format ogólny: do 10 cyfr znaczących, bardzo duże i bardzo małe w notacji naukowej.
  String general(double value) {
    if (value == 0) return '0';
    final abs = value.abs();
    String s;
    if (abs >= 1e11 || abs < 1e-9) {
      s = value.toStringAsExponential(5);
      final e = s.indexOf('e');
      var mantissa = s.substring(0, e);
      if (mantissa.contains('.')) {
        mantissa = mantissa.replaceFirst(RegExp(r'0+$'), '');
        if (mantissa.endsWith('.')) {
          mantissa = mantissa.substring(0, mantissa.length - 1);
        }
      }
      var exponent = s.substring(e + 1);
      final sign = exponent.startsWith('-') ? '-' : '+';
      exponent = exponent.replaceFirst(RegExp('^[+-]'), '').padLeft(2, '0');
      s = '${mantissa}E$sign$exponent';
    } else if (value == value.truncateToDouble()) {
      s = value.toStringAsFixed(0);
    } else {
      s = double.parse(value.toStringAsPrecision(10)).toString();
      if (s.contains('e')) {
        s = value.toStringAsFixed(10).replaceFirst(RegExp(r'0+$'), '');
      }
      if (s.endsWith('.0')) s = s.substring(0, s.length - 2);
    }
    return s.replaceFirst('.', locale.decimal);
  }

  String _number(double value, _Section s) {
    var x = value.abs();
    final negative = s.autoSign && value < 0;
    for (var i = 0; i < s.percents; i++) {
      x *= 100;
    }
    for (var i = 0; i < s.scale; i++) {
      x /= 1000;
    }
    String numberText;
    String? exponentText;
    if (s.fraction != null) {
      numberText = _fraction(x, s);
    } else if (s.exponent != null) {
      var exponent = x == 0 ? 0 : (math.log(x) / math.ln10).floor();
      // Logarytm bywa o włos za mały albo za duży (1e15 daje 14,999…).
      if (x != 0 && x >= math.pow(10, exponent + 1)) exponent++;
      if (x != 0 && x < math.pow(10, exponent)) exponent--;
      final step = s.engineering;
      if (step > 1) exponent = (exponent / step).floor() * step;
      var mantissa = x == 0 ? 0.0 : x / math.pow(10, exponent);
      var digits = _digits(mantissa, s);
      // Mantysa zaokrąglona w górę do 10 (albo 1000 w zapisie inżynierskim): następny
      // wykładnik, np. 9,999 → 1,00E+01, a nie 10,00E+00.
      if (x != 0 &&
          double.parse(_plain(mantissa, s.decimals)) >=
              math.pow(10, step > 1 ? step : 1)) {
        exponent += step > 1 ? step : 1;
        mantissa = x / math.pow(10, exponent);
        digits = _digits(mantissa, s);
      }
      numberText = digits;
      final e = s.exponent!;
      final sign = exponent < 0 ? '-' : (e.plus ? '+' : '');
      exponentText =
          'E$sign${exponent.abs().toString().padLeft(e.digits, '0')}';
    } else {
      numberText = _digits(x, s);
    }
    final out = StringBuffer();
    if (negative && _nonZero(numberText)) out.write('-');
    var placed = false;
    // Ułamek zwykły to jeden napis: tekst między jego cyframi (spacja) już w nim jest.
    final first = s.fraction == null ? -1 : s.tokens.indexWhere(_isPlaceholder);
    final last = s.fraction == null
        ? -1
        : s.tokens.lastIndexWhere(_isPlaceholder);
    for (var k = 0; k < s.tokens.length; k++) {
      final t = s.tokens[k];
      switch (t.kind) {
        case _K.literal:
          if (k > first && k < last) continue;
          out.write(t.text);
        case _K.digit || _K.dot || _K.comma || _K.slash:
          if (!placed) {
            out.write(numberText);
            placed = true;
          }
        case _K.exponent:
          out.write(exponentText ?? '');
        case _K.percent:
          out.write('%');
        case _K.at || _K.date || _K.general:
          break;
      }
    }
    if (!placed) out.write(numberText);
    return out.toString();
  }

  static bool _isPlaceholder(_Token t) =>
      t.kind == _K.digit || t.kind == _K.slash;

  static bool _nonZero(String text) => RegExp('[1-9]').hasMatch(text);

  static String _plain(double x, int decimals) => x.abs() < 1e21
      ? fixedDecimal(x, decimals)
      : x.toStringAsExponential(math.min(decimals, 20));

  /// Liczba [x] (bez znaku) według cyfr sekcji: zera wiodące, grupy tysięcy, miejsca
  /// po przecinku (`0` obowiązkowe, `#` i `?` opcjonalne).
  String _digits(double x, _Section s) {
    final fixed = _plain(x, s.decimals);
    if (fixed.contains('e')) return general(x);
    final dot = fixed.indexOf('.');
    var integer = dot < 0 ? fixed : fixed.substring(0, dot);
    var fraction = dot < 0 ? '' : fixed.substring(dot + 1);
    if (integer == '0' && s.minInteger == 0) integer = '';
    integer = integer.padLeft(s.minInteger, '0');
    if (s.grouping && integer.length > 3) {
      final b = StringBuffer();
      final first = integer.length % 3;
      if (first > 0) b.write(integer.substring(0, first));
      for (var i = first; i < integer.length; i += 3) {
        if (b.isNotEmpty) b.write(locale.group);
        b.write(integer.substring(i, i + 3));
      }
      integer = b.toString();
    }
    if (fraction.isNotEmpty) {
      var keep = fraction.length;
      while (keep > s.minDecimals && fraction[keep - 1] == '0') {
        keep--;
      }
      final spaces = s.spaceDecimals ? fraction.length - keep : 0;
      fraction = fraction.substring(0, keep) + ' ' * spaces;
    }
    if (!s.hasDot) return integer;
    return '$integer${locale.decimal}$fraction';
  }

  String _fraction(double x, _Section s) {
    final f = s.fraction!;
    var whole = f.whole ? x.truncateToDouble() : 0.0;
    var rest = x - whole;
    int numerator;
    int denominator;
    if (f.fixed > 0) {
      denominator = f.fixed;
      numerator = (rest * denominator).round();
    } else {
      final maxDen = math.pow(10, f.digits).toInt() - 1;
      var best = (n: 0, d: 1, err: rest);
      for (var d = 1; d <= maxDen; d++) {
        final n = (rest * d).round();
        final err = (rest - n / d).abs();
        if (err < best.err - 1e-12) best = (n: n, d: d, err: err);
        if (err == 0) break;
      }
      numerator = best.n;
      denominator = best.d;
    }
    if (f.whole && numerator == denominator) {
      whole += 1;
      numerator = 0;
    }
    rest = 0;
    final wholeText = f.whole
        ? (whole == 0 && numerator != 0 ? '' : whole.toStringAsFixed(0))
        : '';
    if (numerator == 0 && f.whole) return wholeText;
    final fractionText = '$numerator/$denominator';
    return wholeText.isEmpty ? fractionText : '$wholeText $fractionText';
  }

  String? _date(double value, _Section s) {
    // Excel nie pokazuje dat sprzed swojego początku; ods ma daty od roku 1.
    final lowest = dates == TableDates.ods ? -693593 : 0;
    if (value < lowest || value >= 2958466) return null;
    // Ujemny czas narastający (ods, np. saldo godzin): minus przed całością, a nie
    // godziny od tyłu z minutami od przodu (-0,01 dnia to -0:14:24, a nie 0:45:36).
    if (value < 0 &&
        s.tokens.any((t) => t.kind == _K.date && t.text.startsWith('['))) {
      final positive = _date(-value, s);
      return positive == null ? null : '-$positive';
    }
    final secondDecimals = s.secondDecimals;
    final scale = math.pow(10, secondDecimals).toInt();
    // Czas zaokrąglony do pokazywanej dokładności sekund.
    var days = value.floor();
    var ticks = ((value - days) * 86400 * scale).round();
    if (ticks >= 86400 * scale) {
      days++;
      ticks -= 86400 * scale;
    }
    final parts = _dateParts(days);
    if (parts == null) return null;
    final seconds = ticks ~/ scale;
    final sub = ticks % scale;
    final hour = seconds ~/ 3600;
    final minute = seconds % 3600 ~/ 60;
    final second = seconds % 60;
    final totalTicks = days * 86400 * scale + ticks;
    final hasDay = s.tokens.any(
      (t) => t.kind == _K.date && t.text.startsWith('d'),
    );
    final out = StringBuffer();
    final ampm = s.ampm;
    for (final t in s.tokens) {
      switch (t.kind) {
        case _K.literal:
          out.write(t.text);
        case _K.date:
          final code = t.text;
          switch (code) {
            case 'yy':
              out.write((parts.year % 100).toString().padLeft(2, '0'));
            case 'yyyy':
              out.write(parts.year.toString());
            case 'm':
              out.write(parts.month);
            case 'mm':
              out.write(parts.month.toString().padLeft(2, '0'));
            case 'mmm':
              out.write(
                (hasDay
                    ? locale.shortMonths
                    : locale.standaloneShortMonths)[parts.month - 1],
              );
            case 'mmmm':
              out.write(
                (hasDay ? locale.months : locale.standaloneMonths)[parts.month -
                    1],
              );
            case 'mmmmm':
              out.write(
                String.fromCharCode(
                  locale.standaloneMonths[parts.month - 1].runes.first,
                ),
              );
            case 'd':
              out.write(parts.day);
            case 'dd':
              out.write(parts.day.toString().padLeft(2, '0'));
            case 'ddd':
              out.write(locale.shortWeekdays[parts.weekday]);
            case 'dddd':
              out.write(locale.weekdays[parts.weekday]);
            case 'h' || 'hh':
              var h = hour;
              if (ampm != null) {
                h %= 12;
                if (h == 0) h = 12;
              }
              out.write(code == 'hh' ? h.toString().padLeft(2, '0') : '$h');
            case 'M' || 'MM':
              out.write(
                code == 'MM' ? minute.toString().padLeft(2, '0') : '$minute',
              );
            case 's' || 'ss':
              out.write(
                code == 'ss' ? second.toString().padLeft(2, '0') : '$second',
              );
            case '[h]' || '[hh]':
              out.write(_elapsed(totalTicks ~/ (3600 * scale), code));
            case '[m]' || '[mm]':
              out.write(_elapsed(totalTicks ~/ (60 * scale), code));
            case '[s]' || '[ss]':
              out.write(_elapsed(totalTicks ~/ scale, code));
            case 'AMPM':
              out.write(hour < 12 ? 'AM' : 'PM');
            case 'ampm':
              out.write(hour < 12 ? 'am' : 'pm');
            case 'AP':
              out.write(hour < 12 ? 'A' : 'P');
            case 'ap':
              out.write(hour < 12 ? 'a' : 'p');
            case 'frac':
              out.write(
                '${locale.decimal}${sub.toString().padLeft(secondDecimals, '0')}',
              );
          }
        case _K.at || _K.general:
          break;
        case _K.digit ||
            _K.dot ||
            _K.comma ||
            _K.percent ||
            _K.exponent ||
            _K.slash:
          if (t.text.isNotEmpty) out.write(t.text);
      }
    }
    return out.toString();
  }

  static String _elapsed(int value, String code) =>
      code.length == 4 ? value.toString().padLeft(2, '0') : '$value';

  /// Rok, miesiąc, dzień i dzień tygodnia (0 to niedziela) dnia [days] systemu dat.
  ({int year, int month, int day, int weekday})? _dateParts(int days) {
    if (dates != TableDates.excel1900) {
      final date =
          (dates == TableDates.ods
                  ? DateTime.utc(1899, 12, 30)
                  : DateTime.utc(1904))
              .add(Duration(days: days));
      return (
        year: date.year,
        month: date.month,
        day: date.day,
        weekday: date.weekday % 7,
      );
    }
    // Excel liczy 1900 jako rok przestępny: dzień 60 to 29 lutego 1900, którego nie było.
    if (days == 60) return (year: 1900, month: 2, day: 29, weekday: 3);
    if (days == 0) return (year: 1900, month: 1, day: 0, weekday: 6);
    final date = days < 60
        ? DateTime.utc(1899, 12, 31).add(Duration(days: days))
        : DateTime.utc(1899, 12, 30).add(Duration(days: days));
    return (
      year: date.year,
      month: date.month,
      day: date.day,
      weekday: date.weekday % 7,
    );
  }
}

/// [x] z [decimals] miejscami po kropce, zaokrąglone jak w Excelu i LibreOffice: od
/// liczby zapisanej 15 cyframi znaczącymi, połówki w górę. `toStringAsFixed` zaokrągla
/// wartość binarną, więc 2,675 (binarnie 2,67499…) dawało 2,67, a 0,285 jako procent 28%.
String fixedDecimal(double x, int decimals) {
  if (x == 0 || x.isNaN || x.isInfinite) return x.toStringAsFixed(decimals);
  final p = x.abs().toStringAsExponential(14);
  final e = p.indexOf('e');
  final digits = <int>[
    p.codeUnitAt(0) - 0x30,
    for (final c in p.substring(2, e).codeUnits) c - 0x30,
  ];
  // Cyfry przed kropką.
  var point = int.parse(p.substring(e + 1)) + 1;
  if (point < 0) {
    digits.insertAll(0, List.filled(-point, 0));
    point = 0;
  }
  final keep = point + decimals;
  if (keep < digits.length) {
    final up = digits[keep] >= 5;
    digits.length = keep;
    if (up) {
      var i = keep - 1;
      while (i >= 0 && digits[i] == 9) {
        digits[i--] = 0;
      }
      if (i >= 0) {
        digits[i]++;
      } else {
        digits.insert(0, 1);
        point++;
      }
    }
  } else {
    digits.addAll(List.filled(keep - digits.length, 0));
  }
  final integer = point == 0 ? '0' : digits.sublist(0, point).join();
  final fraction = digits.sublist(point).join();
  final sign = x < 0 ? '-' : '';
  return decimals > 0 ? '$sign$integer.$fraction' : '$sign$integer';
}

/// Dzień daty [date] (UTC, z ułamkiem dnia) w systemie [dates].
double serialFromDate(
  DateTime date, [
  TableDates dates = TableDates.excel1900,
]) {
  final base = dates == TableDates.excel1904
      ? DateTime.utc(1904)
      : DateTime.utc(1899, 12, 30);
  final micros = date.difference(base).inMicroseconds;
  var serial = micros / Duration.microsecondsPerDay;
  // Od 1 stycznia do 28 lutego 1900 Excel ma o jeden dzień mniej (fikcyjny 29 lutego).
  if (dates == TableDates.excel1900 && serial < 61) serial -= 1;
  return serial;
}

/// Data ISO 8601 (`2024-01-05`, `2024-01-05T13:45:00`) jako dzień systemu [dates];
/// null, gdy napis nie jest datą albo system Excela jej nie obejmuje.
double? serialFromIso(String text, [TableDates dates = TableDates.excel1900]) {
  final t = text.trim();
  final m = RegExp(
    r'^(-?\d{4,})-(\d{2})-(\d{2})(?:[T ](\d{2}):(\d{2})(?::(\d{2})(?:\.(\d+))?)?)?(Z|[+-]\d{2}:?\d{2})?$',
  ).firstMatch(t);
  if (m == null) {
    final time = RegExp(r'^(\d{2}):(\d{2})(?::(\d{2})(?:\.(\d+))?)?$')
        .firstMatch(t);
    if (time == null) return null;
    final h = int.parse(time[1]!);
    final min = int.parse(time[2]!);
    final s = int.parse(time[3] ?? '0');
    final frac = double.tryParse('0.${time[4] ?? '0'}') ?? 0;
    return (h * 3600 + min * 60 + s + frac) / 86400;
  }
  final date = DateTime.utc(
    int.parse(m[1]!),
    int.parse(m[2]!),
    int.parse(m[3]!),
    int.parse(m[4] ?? '0'),
    int.parse(m[5] ?? '0'),
    int.parse(m[6] ?? '0'),
  );
  final frac = double.tryParse('0.${m[7] ?? '0'}') ?? 0;
  final serial = serialFromDate(date, dates) + frac / 86400;
  // Excel nie ma dni sprzed początku swojego systemu: taka data zostaje tekstem.
  if (dates != TableDates.ods &&
      serial < (dates == TableDates.excel1900 ? 1 : 0)) {
    return null;
  }
  return serial;
}

/// Od którego dnia liczone są daty zapisane jako liczby.
enum TableDates {
  /// Excel: dzień 1 to 1 stycznia 1900, z fikcyjnym 29 lutego 1900 (dzień 60).
  excel1900,

  /// Excel z dawnych wersji na Maca: dzień 0 to 1 stycznia 1904.
  excel1904,

  /// OpenDocument (i LibreOffice): dzień 0 to 30 grudnia 1899, bez fikcyjnego dnia,
  /// także daty wcześniejsze.
  ods,
}

/// Czas trwania ISO 8601 z ods (`PT13H45M00S`, `P1DT2H`) w dniach; null, gdy błędny.
double? daysFromIsoDuration(String text) {
  final m = RegExp(
    r'^(-)?P(?:(\d+(?:\.\d+)?)D)?(?:T(?:(\d+(?:\.\d+)?)H)?(?:(\d+(?:\.\d+)?)M)?(?:(\d+(?:\.\d+)?)S)?)?$',
  ).firstMatch(text.trim());
  if (m == null) return null;
  double part(int i) => double.tryParse(m[i] ?? '0') ?? 0;
  final days = part(2) + (part(3) * 3600 + part(4) * 60 + part(5)) / 86400;
  return m[1] == null ? days : -days;
}

/// Najdłuższy rozbierany kod formatu.
const _maxCodeLength = 1024;

enum _K {
  literal,
  digit,
  dot,
  comma,
  percent,
  exponent,
  slash,
  date,
  at,
  general,
}

final class _Token {
  _Token(this.kind, [this.text = '']);

  final _K kind;
  String text;
}

final class _Fraction {
  _Fraction({required this.whole, required this.digits, required this.fixed});

  final bool whole;
  final int digits;
  final int fixed;
}

final class _Section {
  _Section(this.tokens, {this.condition});

  final List<_Token> tokens;
  final bool Function(double)? condition;

  bool isDate = false;
  bool isText = false;
  bool isGeneral = false;

  /// Sekcja bez cyfr, daty i `General`: tylko jej tekst (np. „zero”).
  bool literalOnly = false;
  String? ampm;
  int secondDecimals = 0;

  /// Znak minus dopisywany sam (sekcja bez osobnej sekcji liczb ujemnych).
  bool autoSign = true;
  int percents = 0;
  int scale = 0;
  int minInteger = 0;
  bool grouping = false;
  bool hasDot = false;
  int decimals = 0;
  int minDecimals = 0;
  bool spaceDecimals = false;
  ({bool plus, int digits})? exponent;
  int engineering = 1;
  _Fraction? fraction;

  String decorate(CellFormatter f, String? number) {
    final out = StringBuffer();
    var placed = false;
    for (final t in tokens) {
      if (t.kind == _K.literal) {
        out.write(t.text);
      } else if (t.kind == _K.general && !placed && number != null) {
        out.write(number);
        placed = true;
      }
    }
    if (!placed && number != null) out.write(number);
    return out.toString();
  }
}

final class _Format {
  _Format(this.sections);

  final List<_Section> sections;

  _Section? get textSection {
    for (final s in sections) {
      if (s.isText) return s;
    }
    return null;
  }

  static _Format parse(String code) {
    // Excel przyjmuje kody do 255 znaków. Dłuższy (wrogi plik) jest ogólnym: tekst
    // dosłowny był sklejany znak po znaku, czyli kwadratowo.
    final raw = _split(code.length > _maxCodeLength ? generalFormat : code);
    final sections = [for (final s in raw) _parseSection(s)];
    final numeric = sections.where((s) => !s.isText).toList();
    if (numeric.length >= 2 && numeric.every((s) => s.condition == null)) {
      numeric[1].autoSign = false;
    }
    return _Format(sections);
  }

  _Section? forNumber(double value) {
    final numeric = sections.where((s) => !s.isText).toList();
    if (numeric.isEmpty) return null;
    if (numeric.any((s) => s.condition != null)) {
      for (final s in numeric) {
        if (s.condition == null || s.condition!(value)) return s;
      }
      return numeric.last;
    }
    if (numeric.length == 1) return numeric.first;
    if (value < 0) return numeric[1];
    if (value == 0 && numeric.length >= 3) return numeric[2];
    return numeric.first;
  }

  static List<String> _split(String code) {
    final parts = <String>[];
    var start = 0;
    var i = 0;
    while (i < code.length) {
      final c = code[i];
      if (c == '"') {
        final end = code.indexOf('"', i + 1);
        i = end < 0 ? code.length : end + 1;
        continue;
      }
      if (c == r'\' || c == '_' || c == '*') {
        i += 2;
        continue;
      }
      if (c == '[') {
        final end = code.indexOf(']', i + 1);
        i = end < 0 ? code.length : end + 1;
        continue;
      }
      if (c == ';') {
        parts.add(code.substring(start, i));
        start = i + 1;
      }
      i++;
    }
    parts.add(
      code.substring(
        start,
        math.min(code.length, math.max(start, code.length)),
      ),
    );
    return parts;
  }

  static _Section _parseSection(String code) {
    final tokens = <_Token>[];
    bool Function(double)? condition;
    void literal(String text) {
      if (tokens.isNotEmpty && tokens.last.kind == _K.literal) {
        tokens.last.text += text;
      } else {
        tokens.add(_Token(_K.literal, text));
      }
    }

    var i = 0;
    final lower = code.toLowerCase();
    while (i < code.length) {
      final c = code[i];
      final l = lower[i];
      if (c == '"') {
        final end = code.indexOf('"', i + 1);
        literal(end < 0 ? code.substring(i + 1) : code.substring(i + 1, end));
        i = end < 0 ? code.length : end + 1;
      } else if (c == r'\') {
        if (i + 1 < code.length) literal(code[i + 1]);
        i += 2;
      } else if (c == '_') {
        // Odstęp szerokości znaku: tu zwykła spacja.
        literal(' ');
        i += 2;
      } else if (c == '*') {
        // Wypełnienie szerokości kolumny: pomijane.
        i += 2;
      } else if (c == '[') {
        final end = code.indexOf(']', i + 1);
        final inner = end < 0
            ? code.substring(i + 1)
            : code.substring(i + 1, end);
        i = end < 0 ? code.length : end + 1;
        final low = inner.toLowerCase();
        if (low == 'h' || low == 'm' || low == 's') {
          tokens.add(_Token(_K.date, '[$low]'));
        } else if (low == 'hh' || low == 'mm' || low == 'ss') {
          // `[mm]:ss`: co najmniej dwie cyfry (00:30).
          tokens.add(_Token(_K.date, '[$low]'));
        } else if (inner.startsWith(r'$')) {
          // Waluta [$€-407] (symbol przed myślnikiem) albo sam język [$-415].
          final dash = inner.indexOf('-');
          final symbol = dash < 0
              ? inner.substring(1)
              : inner.substring(1, dash);
          if (symbol.isNotEmpty) literal(symbol);
        } else if (RegExp(r'^(<=|>=|<>|<|>|=)\s*-?[\d.]+$').hasMatch(inner)) {
          condition = _condition(inner);
        }
        // Kolory ([Red], [Color10]) i inne znaczniki są pomijane.
      } else if (lower.startsWith('general', i)) {
        tokens.add(_Token(_K.general));
        i += 7;
      } else if (lower.startsWith('am/pm', i)) {
        // Wielkość liter jak w kodzie formatu (Excel i LibreOffice): AM/PM albo am/pm.
        tokens.add(_Token(_K.date, c == 'a' ? 'ampm' : 'AMPM'));
        i += 5;
      } else if (lower.startsWith('a/p', i)) {
        tokens.add(_Token(_K.date, c == 'a' ? 'ap' : 'AP'));
        i += 3;
      } else if (l == 'e' &&
          i + 1 < code.length &&
          (code[i + 1] == '+' || code[i + 1] == '-')) {
        tokens.add(_Token(_K.exponent, code[i + 1]));
        i += 2;
      } else if (l == 'y' ||
          l == 'm' ||
          l == 'd' ||
          l == 'h' ||
          l == 's' ||
          l == 'e') {
        var j = i;
        while (j < code.length && lower[j] == l) {
          j++;
        }
        final n = j - i;
        final String token;
        switch (l) {
          case 'y' || 'e':
            token = n <= 2 && l == 'y' ? 'yy' : 'yyyy';
          case 'm':
            token = n >= 5 ? 'mmmmm' : 'm' * n;
          case 'd':
            token = n >= 4 ? 'dddd' : 'd' * n;
          case 'h':
            token = n >= 2 ? 'hh' : 'h';
          default:
            token = n >= 2 ? 'ss' : 's';
        }
        tokens.add(_Token(_K.date, token));
        i = j;
      } else if (c == '0' || c == '#' || c == '?') {
        tokens.add(_Token(_K.digit, c));
        i++;
      } else if (c == '.') {
        tokens.add(_Token(_K.dot, '.'));
        i++;
      } else if (c == ',') {
        tokens.add(_Token(_K.comma, ','));
        i++;
      } else if (c == '%') {
        tokens.add(_Token(_K.percent, '%'));
        i++;
      } else if (c == '/') {
        tokens.add(_Token(_K.slash, '/'));
        i++;
      } else if (c == '@') {
        tokens.add(_Token(_K.at));
        i++;
      } else {
        literal(c);
        i++;
      }
    }
    final section = _Section(tokens, condition: condition);
    _analyze(section);
    return section;
  }

  static bool Function(double) _condition(String inner) {
    final m = RegExp(r'^(<=|>=|<>|<|>|=)\s*(-?[\d.]+)$').firstMatch(inner)!;
    final limit = double.tryParse(m[2]!) ?? 0;
    return switch (m[1]) {
      '<=' => (v) => v <= limit,
      '>=' => (v) => v >= limit,
      '<>' => (v) => v != limit,
      '<' => (v) => v < limit,
      '>' => (v) => v > limit,
      _ => (v) => v == limit,
    };
  }

  static void _analyze(_Section s) {
    final tokens = s.tokens;
    // „e” w formacie liczby to wykładnik (0.00E+00), nie rok: poprawka po tokenizacji.
    final hasDigits = tokens.any((t) => t.kind == _K.digit);
    s.isText = tokens.any((t) => t.kind == _K.at);
    final dateTokens = tokens.where((t) => t.kind == _K.date).toList();
    s.isDate = dateTokens.isNotEmpty && !s.isText;
    s.isGeneral = tokens.any((t) => t.kind == _K.general);
    s.literalOnly = !hasDigits && !s.isDate && !s.isText && !s.isGeneral;
    if (s.isDate) {
      // „m” po godzinie albo przed sekundami to minuty.
      for (var k = 0; k < dateTokens.length; k++) {
        final t = dateTokens[k];
        if (t.text != 'm' && t.text != 'mm') continue;
        final before = k > 0 ? dateTokens[k - 1].text : '';
        final after = k + 1 < dateTokens.length ? dateTokens[k + 1].text : '';
        if (before == 'h' ||
            before == 'hh' ||
            before == '[h]' ||
            before == '[hh]' ||
            after == 's' ||
            after == 'ss') {
          t.text = t.text == 'mm' ? 'MM' : 'M';
        }
      }
      if (dateTokens.any(
        (t) => const {'ampm', 'AMPM', 'ap', 'AP'}.contains(t.text),
      )) {
        s.ampm = 'ampm';
      }
      // Ułamek sekund: „ss.00”.
      for (var k = 0; k < tokens.length; k++) {
        if (tokens[k].kind != _K.dot) continue;
        var j = k + 1;
        while (j < tokens.length &&
            tokens[j].kind == _K.digit &&
            tokens[j].text == '0') {
          j++;
        }
        if (j > k + 1) {
          s.secondDecimals = j - k - 1;
          tokens[k] = _Token(_K.date, 'frac');
          tokens.removeRange(k + 1, j);
        } else {
          tokens[k] = _Token(_K.literal, '.');
        }
      }
      // Cyfry i inne znaki liczby w formacie daty są dosłowne.
      for (var k = 0; k < tokens.length; k++) {
        final t = tokens[k];
        if (t.kind == _K.digit || t.kind == _K.comma || t.kind == _K.slash) {
          tokens[k] = _Token(_K.literal, t.text);
        } else if (t.kind == _K.percent) {
          tokens[k] = _Token(_K.literal, '%');
        }
      }
      return;
    }
    if (s.isGeneral || s.literalOnly) return;
    // Liczba: części całkowita, ułamkowa, wykładnik, ułamek zwykły.
    final slash = tokens.indexWhere((t) => t.kind == _K.slash);
    if (slash >= 0) {
      _fractionOf(s, slash);
      return;
    }
    var seenDot = false;
    var seenExponent = false;
    var lastDigit = -1;
    for (var k = 0; k < tokens.length; k++) {
      final t = tokens[k];
      switch (t.kind) {
        case _K.digit:
          lastDigit = k;
          if (seenExponent) {
            final e = s.exponent!;
            s.exponent = (plus: e.plus, digits: e.digits + 1);
          } else if (seenDot) {
            s.decimals++;
            if (t.text == '0') s.minDecimals = s.decimals;
            if (t.text == '?') s.spaceDecimals = true;
          } else {
            if (t.text == '0') s.minInteger++;
          }
        case _K.dot:
          if (!seenDot && !seenExponent) {
            seenDot = true;
            s.hasDot = true;
          } else {
            tokens[k] = _Token(_K.literal, '.');
          }
        case _K.comma:
          break;
        case _K.percent:
          s.percents++;
        case _K.exponent:
          seenExponent = true;
          s.exponent = (plus: t.text == '+', digits: 0);
        case _K.literal || _K.slash || _K.date || _K.at || _K.general:
          break;
      }
    }
    // Przecinki: między cyframi części całkowitej to grupy, po ostatniej cyfrze (przed
    // kropką albo na końcu) dzielą przez 1000.
    final firstDigit = tokens.indexWhere((t) => t.kind == _K.digit);
    final dotAt = tokens.indexWhere((t) => t.kind == _K.dot);
    final integerEnd = dotAt >= 0 ? dotAt : (lastDigit + 1);
    for (var k = 0; k < tokens.length; k++) {
      if (tokens[k].kind != _K.comma) continue;
      final digitBefore = k > firstDigit && firstDigit >= 0;
      var digitAfter = false;
      for (var j = k + 1; j < integerEnd && j < tokens.length; j++) {
        if (tokens[j].kind == _K.digit) {
          digitAfter = true;
          break;
        }
      }
      if (digitBefore && digitAfter && k < integerEnd) {
        s.grouping = true;
      } else if (digitBefore && !digitAfter) {
        s.scale++;
      } else {
        tokens[k] = _Token(_K.literal, ',');
      }
    }
    if (s.exponent != null) {
      var integerDigits = 0;
      var hash = false;
      for (var k = 0; k < tokens.length; k++) {
        final t = tokens[k];
        if (t.kind == _K.dot || t.kind == _K.exponent) break;
        if (t.kind == _K.digit) {
          integerDigits++;
          if (t.text == '#') hash = true;
        }
      }
      if (hash && integerDigits > 1) s.engineering = integerDigits;
      if (s.minInteger == 0) s.minInteger = 1;
      // Cyfry wykładnika wypisuje sam wykładnik.
      final e = tokens.indexWhere((t) => t.kind == _K.exponent);
      for (var k = e + 1; k < tokens.length; k++) {
        if (tokens[k].kind == _K.digit) tokens[k] = _Token(_K.literal);
      }
    }
  }

  static void _fractionOf(_Section s, int slash) {
    // Mianownik: cyfry po ukośniku (stała liczba albo miejsca), licznik przed nim,
    // część całkowita przed spacją.
    var k = slash + 1;
    final denominator = StringBuffer();
    while (k < s.tokens.length && s.tokens[k].kind == _K.digit) {
      denominator.write(s.tokens[k].text);
      k++;
    }
    var fixed = 0;
    if (k == slash + 1 &&
        k < s.tokens.length &&
        s.tokens[k].kind == _K.literal) {
      // Stały mianownik (`# ?/8`, `# ?/100`): cyfry 1–9 są w formacie tekstem, a zera
      // cyframi formatu, więc mianownik bywa rozbity na kilka elementów.
      final digits = StringBuffer();
      var j = k;
      while (j < s.tokens.length) {
        final t = s.tokens[j];
        if (t.kind == _K.digit && t.text == '0' && digits.isNotEmpty) {
          digits.write('0');
          j++;
          continue;
        }
        if (t.kind != _K.literal) break;
        final lead = RegExp(r'^\d+').firstMatch(t.text)?[0] ?? '';
        if (lead.isEmpty) break;
        digits.write(lead);
        if (lead.length < t.text.length) {
          t.text = t.text.substring(lead.length);
          break;
        }
        j++;
      }
      final value = digits.isEmpty ? null : int.tryParse(digits.toString());
      if (value != null && value > 0) {
        fixed = value;
        s.tokens
          ..removeRange(k, j)
          ..insert(k, _Token(_K.digit, digits.toString()));
      }
    }
    final den = denominator.toString();
    if (fixed == 0) {
      final value = int.tryParse(den) ?? 0;
      if (value > 0 && RegExp(r'^[1-9]\d*$').hasMatch(den)) fixed = value;
    }
    var j = slash - 1;
    while (j >= 0 && s.tokens[j].kind == _K.digit) {
      j--;
    }
    final whole =
        j >= 0 && s.tokens.sublist(0, j + 1).any((t) => t.kind == _K.digit);
    s.fraction = _Fraction(
      whole: whole,
      digits: den.isEmpty ? 1 : math.min(den.length, 3),
      fixed: fixed,
    );
  }
}

/// Czy format [code] pokazuje datę albo godzinę.
bool isDateFormatCode(String code) {
  if (code == localeShortDateFormat ||
      code == localeDateTimeFormat ||
      code == localeTimeFormat) {
    return true;
  }
  return _Format.parse(code).sections.any((s) => s.isDate);
}
