/// Operatory szukania lokalnego (SRCH-05), czysty Dart.
///
/// Składnia (polskie i angielskie nazwy działają zawsze, wielkość liter i ogonki w nazwie
/// operatora nie mają znaczenia):
///
/// | operator | znaczenie |
/// |---|---|
/// | `od:anna`, `from:@anna`, `od:"Anna Nowak"` | wiadomości osoby (nazwa użytkownika albo imię i nazwisko) |
/// | `w:general`, `in:#general`, `w:"zespół projektowy"` | w pokoju |
/// | `ma:plik`, `has:file` | z plikiem |
/// | `ma:link`, `has:link` | z odnośnikiem |
/// | `przed:2026-12-01`, `before:1.12.2026` | wysłane przed tym dniem |
/// | `po:2026-12-01`, `after:1-12-2026` | wysłane po tym dniu (od następnego) |
/// | `przypięte:`, `is:pinned`, `jest:przypięte` | tylko przypięte |
/// | `-słowo`, `-"dwa słowa"` | bez tego słowa albo frazy |
///
/// Daty: `RRRR-MM-DD` albo dzień, miesiąc i rok (`D.M.RRRR`, `D-M-RRRR`, `D/M/RRRR`, jak
/// w Rocket.Chat), a także `dziś`/`today` i `wczoraj`/`yesterday`. Nieznany operator jest
/// zwykłym tekstem, a niepełny (np. samo `od:` albo `przed:2026-1` w trakcie pisania) nie
/// zmienia wyników i nie daje błędu.
library;

/// Rodzaj operatora.
enum SearchOperator { author, room, hasFile, hasLink, before, after, pinned }

/// Fragment zapytania: słowo, fraza albo operator, z położeniem w tekście `[start, end)`.
final class SearchToken {
  const SearchToken({
    required this.start,
    required this.end,
    required this.source,
    this.operator,
    this.value = '',
    this.negated = false,
    this.complete = true,
  });

  final int start;
  final int end;

  /// Tekst fragmentu tak, jak go wpisano.
  final String source;

  /// Null: zwykły tekst (słowo albo fraza).
  final SearchOperator? operator;

  /// Wartość operatora bez cudzysłowu, `@` i `#`; dla tekstu: słowo albo treść frazy.
  final String value;

  /// Słowo albo fraza z minusem: wykluczenie.
  final bool negated;

  /// Operator z poprawną wartością. Niepełny nie zmienia wyników.
  final bool complete;

  bool get isText => operator == null;

  @override
  String toString() =>
      'SearchToken(${operator?.name ?? 'text'}${negated ? ' -' : ''} '
      '"$value" $start-$end${complete ? '' : ' niepełny'})';
}

/// Dzień kalendarza (bez strefy czasu): daty operatorów `przed:` i `po:`.
typedef SearchDay = ({int year, int month, int day});

/// Zapytanie po rozbiorze.
final class ParsedSearch {
  const ParsedSearch(this.source, this.tokens);

  final String source;
  final List<SearchToken> tokens;

  Iterable<SearchToken> _complete(SearchOperator op) =>
      tokens.where((t) => t.operator == op && t.complete);

  T? _last<T>(SearchOperator op, T Function(SearchToken) value) {
    final found = _complete(op);
    return found.isEmpty ? null : value(found.last);
  }

  /// Słowa i frazy do szukania (bez operatorów i wykluczeń), w składni [searchTerms]:
  /// frazy zostają w swoim cudzysłowie.
  String get text => [
    for (final t in tokens)
      if (t.isText && !t.negated) t.source,
  ].join(' ');

  /// Wykluczone słowa i frazy (bez minusa i cudzysłowu).
  List<String> get excluded => [
    for (final t in tokens)
      if (t.isText && t.negated && t.value.trim().isNotEmpty) t.value,
  ];

  /// Osoba z ostatniego `od:`; null: bez operatora.
  String? get author => _last(SearchOperator.author, (t) => t.value);

  /// Pokój z ostatniego `w:`; null: bez operatora.
  String? get room => _last(SearchOperator.room, (t) => t.value);

  bool get hasFile => _complete(SearchOperator.hasFile).isNotEmpty;
  bool get hasLink => _complete(SearchOperator.hasLink).isNotEmpty;
  bool get pinned => _complete(SearchOperator.pinned).isNotEmpty;

  /// Najwcześniejszy dzień z `przed:` (najwęższy zakres); null: bez operatora.
  SearchDay? get before => _day(SearchOperator.before, earliest: true);

  /// Najpóźniejszy dzień z `po:`; null: bez operatora.
  SearchDay? get after => _day(SearchOperator.after, earliest: false);

  SearchDay? _day(SearchOperator op, {required bool earliest}) {
    SearchDay? best;
    for (final t in _complete(op)) {
      final day = _dayValues[t]!;
      if (best == null || (_compare(day, best) < 0) == earliest) best = day;
    }
    return best;
  }

  /// Czy zapytanie coś ogranicza: tekst, wykluczenie albo pełny operator.
  bool get isEmpty =>
      text.trim().isEmpty &&
      excluded.isEmpty &&
      tokens.every((t) => t.isText || !t.complete);

  /// Pierwszy fragment obejmujący położenie [offset] (np. kursor na końcu słowa).
  SearchToken? tokenAt(int offset) {
    for (final t in tokens) {
      if (t.start <= offset && offset <= t.end) return t;
    }
    return null;
  }

  /// Tekst bez operatorów rodzaju [ops] (np. po wyborze tej samej rzeczy w filtrze).
  String without(Set<SearchOperator> ops) {
    final removed = [
      for (final t in tokens)
        if (ops.contains(t.operator)) t,
    ];
    if (removed.isEmpty) return source;
    final out = StringBuffer();
    var at = 0;
    for (final t in removed) {
      out.write(source.substring(at, t.start));
      at = t.end;
    }
    out.write(source.substring(at));
    return out.toString().replaceAll(RegExp(r'[ \t]{2,}'), ' ').trim();
  }
}

/// Wartości dat pełnych operatorów (bez dokładania pól do [SearchToken]).
final _dayValues = Expando<SearchDay>('dzień operatora');

int _compare(SearchDay a, SearchDay b) => a.year != b.year
    ? a.year.compareTo(b.year)
    : a.month != b.month
    ? a.month.compareTo(b.month)
    : a.day.compareTo(b.day);

/// Cudzysłowy otwierające i ich zamknięcia (jak w `searchTerms` szukania lokalnego).
const _quotes = {'"': '"', '„': '”', '“': '”', '«': '»', '”': '”'};

bool _space(String char) => char.trim().isEmpty;

/// Nazwa operatora bez ogonków i wielkości liter.
String _key(String name) {
  const from = 'ąćęłńóśźżĄĆĘŁŃÓŚŹŻ';
  const to = 'acelnoszzACELNOSZZ';
  final out = StringBuffer();
  for (final char in name.split('')) {
    final i = from.indexOf(char);
    out.write(i < 0 ? char : to[i]);
  }
  return out.toString().toLowerCase();
}

/// Nazwy operatorów: klucz bez ogonków.
const _names = {
  'od': _Kind.author,
  'from': _Kind.author,
  'w': _Kind.room,
  'in': _Kind.room,
  'ma': _Kind.has,
  'has': _Kind.has,
  'przed': _Kind.before,
  'before': _Kind.before,
  'po': _Kind.after,
  'after': _Kind.after,
  'przypiete': _Kind.pinnedFlag,
  'is': _Kind.state,
  'jest': _Kind.state,
};

enum _Kind { author, room, has, before, after, pinnedFlag, state }

/// Wartości `ma:`/`has:` i `jest:`/`is:` (bez ogonków).
const _hasValues = {
  'plik': SearchOperator.hasFile,
  'pliki': SearchOperator.hasFile,
  'file': SearchOperator.hasFile,
  'files': SearchOperator.hasFile,
  'link': SearchOperator.hasLink,
  'linki': SearchOperator.hasLink,
  'links': SearchOperator.hasLink,
  'odnosnik': SearchOperator.hasLink,
};
const _stateValues = {
  'przypiete': SearchOperator.pinned,
  'przypieta': SearchOperator.pinned,
  'pinned': SearchOperator.pinned,
};
const _flagValues = {'', 'tak', 'yes', 'true'};

/// Rozbiór zapytania na słowa, frazy i operatory. [today] rozstrzyga `dziś` i `wczoraj`.
ParsedSearch parseSearch(String source, {required SearchDay today}) {
  final tokens = <SearchToken>[];
  var i = 0;
  final n = source.length;

  /// Koniec frazy od cudzysłowu w [open]: po zamknięciu albo na końcu tekstu.
  (int end, String content, bool closed) phrase(int open) {
    final close = _quotes[source[open]]!;
    var j = open + 1;
    while (j < n) {
      final char = source[j];
      if (char == close || (close == '”' && char == '"')) {
        return (j + 1, source.substring(open + 1, j), true);
      }
      j++;
    }
    return (n, source.substring(open + 1), false);
  }

  /// Koniec słowa od [from]: do odstępu albo cudzysłowu.
  int word(int from) {
    var j = from;
    while (j < n && !_space(source[j]) && !_quotes.containsKey(source[j])) {
      j++;
    }
    return j;
  }

  while (i < n) {
    if (_space(source[i])) {
      i++;
      continue;
    }
    final start = i;
    final negated =
        source[i] == '-' &&
        i + 1 < n &&
        !_space(source[i + 1]) &&
        source[i + 1] != '-';
    final body = negated ? i + 1 : i;
    if (_quotes.containsKey(source[body])) {
      final (end, content, _) = phrase(body);
      tokens.add(
        SearchToken(
          start: start,
          end: end,
          source: source.substring(start, end),
          value: content,
          negated: negated,
        ),
      );
      i = end;
      continue;
    }
    final wordEnd = word(body);
    final text = source.substring(body, wordEnd);
    final colon = text.indexOf(':');
    final kind = !negated && colon > 0
        ? _names[_key(text.substring(0, colon))]
        : null;
    if (kind == null) {
      tokens.add(
        SearchToken(
          start: start,
          end: wordEnd,
          source: source.substring(start, wordEnd),
          value: text,
          negated: negated,
        ),
      );
      i = wordEnd;
      continue;
    }
    // Wartość: reszta słowa albo fraza w cudzysłowie zaraz po dwukropku.
    var end = wordEnd;
    var value = text.substring(colon + 1);
    var quotedOpen = false;
    if (value.isEmpty && wordEnd < n && _quotes.containsKey(source[wordEnd])) {
      final (phraseEnd, content, closed) = phrase(wordEnd);
      end = phraseEnd;
      value = content;
      quotedOpen = !closed;
    }
    final token = _operator(
      kind,
      value,
      start: start,
      end: end,
      source: source.substring(start, end),
      today: today,
      quotedOpen: quotedOpen,
    );
    tokens.add(token);
    i = end;
  }
  return ParsedSearch(source, List.unmodifiable(tokens));
}

SearchToken _operator(
  _Kind kind,
  String raw, {
  required int start,
  required int end,
  required String source,
  required SearchDay today,
  required bool quotedOpen,
}) {
  SearchToken token(SearchOperator op, String value, {bool complete = true}) =>
      SearchToken(
        start: start,
        end: end,
        source: source,
        operator: op,
        value: value,
        complete: complete,
      );
  SearchToken plain() =>
      SearchToken(start: start, end: end, source: source, value: source);
  final key = _key(raw.trim());
  switch (kind) {
    case _Kind.author || _Kind.room:
      final prefix = kind == _Kind.author ? '@' : '#';
      final value = raw.trim().startsWith(prefix)
          ? raw.trim().substring(1).trim()
          : raw.trim();
      // Niezamknięty cudzysłów: nazwa jeszcze się pisze.
      return token(
        kind == _Kind.author ? SearchOperator.author : SearchOperator.room,
        value,
        complete: value.isNotEmpty && !quotedOpen,
      );
    case _Kind.has || _Kind.state:
      final values = kind == _Kind.has ? _hasValues : _stateValues;
      if (values[key] case final op?) return token(op, key);
      // Początek znanej wartości (np. `ma:pl`): niepełny, nie tekst.
      if (values.keys.any((v) => v.startsWith(key))) {
        return token(values.values.first, key, complete: false);
      }
      return plain();
    case _Kind.pinnedFlag:
      if (_flagValues.contains(key)) return token(SearchOperator.pinned, key);
      if ('tak'.startsWith(key) || 'yes'.startsWith(key)) {
        return token(SearchOperator.pinned, key, complete: false);
      }
      return plain();
    case _Kind.before || _Kind.after:
      final op = kind == _Kind.before
          ? SearchOperator.before
          : SearchOperator.after;
      final day = parseSearchDay(raw.trim(), today: today);
      if (day != null) {
        final t = token(op, raw.trim());
        _dayValues[t] = day;
        return t;
      }
      // Cyfry i separatory (data w trakcie pisania albo błędna) albo początek słowa
      // `dziś`/`wczoraj`: niepełny. Inny tekst jest zwykłym tekstem.
      final typing =
          RegExp(r'^[0-9./-]*$').hasMatch(key) ||
          _relativeDays.keys.any((w) => w.startsWith(key));
      return typing ? token(op, raw.trim(), complete: false) : plain();
  }
}

const _relativeDays = {
  'dzis': 0,
  'dzisiaj': 0,
  'today': 0,
  'wczoraj': 1,
  'yesterday': 1,
};

/// Dzień z wartości operatora daty albo null, gdy to nie jest poprawna data.
SearchDay? parseSearchDay(String value, {required SearchDay today}) {
  final key = _key(value);
  if (_relativeDays[key] case final back?) {
    final d = DateTime.utc(today.year, today.month, today.day - back);
    return (year: d.year, month: d.month, day: d.day);
  }
  int? y, m, d;
  if (RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})$').firstMatch(value)
      case final match?) {
    (y, m, d) = (
      int.parse(match[1]!),
      int.parse(match[2]!),
      int.parse(match[3]!),
    );
  } else if (RegExp(r'^(\d{1,2})([./-])(\d{1,2})\2(\d{4})$').firstMatch(value)
      case final match?) {
    (d, m, y) = (
      int.parse(match[1]!),
      int.parse(match[3]!),
      int.parse(match[4]!),
    );
  } else {
    return null;
  }
  if (y < 1970 || m < 1 || m > 12 || d < 1) return null;
  final date = DateTime.utc(y, m, d);
  // DateTime przenosi 31 lutego na marzec: taki dzień nie istnieje.
  if (date.month != m || date.day != d) return null;
  return (year: y, month: m, day: d);
}

/// Operator z wartością do wstawienia w pole: nazwa ze spacją w cudzysłowie.
String searchOperatorText(String name, String value) {
  final needsQuotes =
      value.isEmpty ||
      value.split('').any((c) => _space(c) || _quotes.containsKey(c));
  if (!needsQuotes) return '$name:$value';
  // Nazwa z prostym cudzysłowem: w «…», które go nie zamyka.
  return value.contains('"') && !value.contains('»')
      ? '$name:«$value»'
      : '$name:"${value.replaceAll('"', '')}"';
}
