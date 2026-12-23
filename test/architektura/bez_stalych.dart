// Bramka „bez stałych” (docs/design/wyglad-i-motywy.md §2.10): kolory,
// rozmiary tekstu, odstępy, promienie i cienie w widżetach biorą się tylko
// z motywu. Dzięki temu zmiana motywu nie wymaga zmian w widżetach.
//
// Biblioteka bez zależności od Fluttera, używana przez testy w pakiecie
// głównym i w packages/rc_ui.
import 'dart:io';

/// Najwięcej wyjątków `// rc-token-ok: <powód>` w całym repo.
const maxExceptions = 10;

const _exceptionMarker = 'rc-token-ok:';

/// Reguła: nazwa, opis wzorca dla człowieka i zamiennik.
final class Rule {
  const Rule(this.id, this.pattern, this.replacement, this.find);

  final String id;
  final String pattern;
  final String replacement;

  /// Kolumny (przesunięcia w kodzie) naruszeń w kodzie bez komentarzy i tekstów.
  final Iterable<int> Function(String code) find;
}

final class Violation {
  const Violation(this.path, this.line, this.rule);

  final String path;
  final int line;
  final Rule rule;

  @override
  String toString() =>
      '$path:$line: ${rule.pattern} → ${rule.replacement} [${rule.id}]';
}

final class ScanResult {
  ScanResult(this.violations, this.exceptions);

  final List<Violation> violations;

  /// Linie z wyjątkiem `// rc-token-ok:` (ścieżka:linia).
  final List<String> exceptions;
}

Iterable<int> _regex(String code, String pattern) =>
    RegExp(pattern).allMatches(code).map((m) => m.start);

/// Wywołania [callee] z argumentami (zrównoważone nawiasy), dla których
/// [test] zwraca prawdę.
Iterable<int> _calls(
  String code,
  String callee,
  bool Function(String args) test,
) sync* {
  for (final m in RegExp(callee).allMatches(code)) {
    final args = _balancedArgs(code, m.end - 1);
    if (args != null && test(args)) yield m.start;
  }
}

/// Tekst między nawiasem otwierającym na pozycji [open] a pasującym zamykającym.
String? _balancedArgs(String code, int open) {
  var depth = 0;
  for (var i = open; i < code.length; i++) {
    final ch = code[i];
    if (ch == '(') depth++;
    if (ch == ')' && --depth == 0) return code.substring(open + 1, i);
  }
  return null;
}

/// [_balancedArgs] dla innych bramek (np. obszary_na_zywo.dart).
String? balancedArgs(String code, int open) => _balancedArgs(code, open);

/// [_withoutNested] dla innych bramek.
String withoutNested(String args) => _withoutNested(args);

/// Usuwa zagnieżdżone wywołania, np. `m.spacing(4)` -> `m.spacing`.
String _withoutNested(String args) {
  final b = StringBuffer();
  var depth = 0;
  for (final ch in args.split('')) {
    if (ch == '(') depth++;
    if (depth == 0) b.write(ch);
    if (ch == ')') depth--;
  }
  return b.toString();
}

/// Literał liczbowy różny od zera, który nie jest częścią identyfikatora.
final _nonZeroLiteral = RegExp(
  r'(?<![\w.$])(?:0*[1-9]\d*(?:\.\d+)?|0*\.\d*[1-9]\d*)',
);

final rules = <Rule>[
  Rule(
    'kolor',
    r'Color(0x…) / Color(<liczba>) / Color.from…(…) / HSLColor.from…',
    'RcColors.of(context).…',
    // Liczba dziesiętna i 0X to ta sama stała co 0x.
    (code) => _regex(
      code,
      r'\bColor\s*\(\s*\d|\bColor\s*\.\s*from(ARGB|RGBO)?\s*\('
      r'|\b(HSL|HSV)Color\s*\.\s*from',
    ),
  ),
  Rule(
    'colors',
    r'Colors.… / CupertinoColors.…',
    'RcColors.of(context).… (dozwolone tylko Colors.transparent)',
    (code) => _regex(
      code,
      r'(?<![\w$])(Cupertino)?Colors\s*\.\s*(?!transparent\b)\w+',
    ),
  ),
  Rule(
    'textstyle',
    'TextStyle(…) z fontSize: lub color:',
    'RcTypography.of(context).p2.copyWith(color: …)',
    (code) => _calls(
      code,
      r'\bTextStyle\s*\(',
      (args) =>
          RegExp(r'\b(fontSize|color)\s*:').hasMatch(_withoutNested(args)),
    ),
  ),
  Rule(
    'fontsize',
    'fontSize: <liczba>',
    'RcTypography',
    (code) => _regex(code, r'\bfontSize\s*:\s*[0-9.]'),
  ),
  Rule(
    'edgeinsets',
    'EdgeInsets.…(<liczba różna od 0>)',
    'RcMetrics.of(context).spacing(…), metrics.messagePadding',
    (code) => _calls(
      code,
      // lerp interpoluje odstępy z motywu; liczba to tylko postęp `t`.
      r'\bEdgeInsets(Directional)?\s*\.\s*(?!lerp\b)\w+\s*\(',
      (args) => _nonZeroLiteral.hasMatch(_withoutNested(args)),
    ),
  ),
  Rule(
    'sizedbox',
    'SizedBox(width:/height: <liczba>)',
    'RcMetrics.of(context).… (np. metrics.spacing(4))',
    (code) => _calls(
      code,
      r'\bSizedBox\s*\(',
      (args) =>
          RegExp(r'\b(width|height)\s*:\s*[0-9]*\.?[1-9]')
              .hasMatch(_withoutNested(args)),
    ),
  ),
  Rule(
    'radius',
    'BorderRadius.circular(<liczba>) / Radius.circular(<liczba>)',
    'RcMetrics.of(context).radiusMedium',
    (code) => _regex(
      code,
      r'\b(BorderRadius|Radius)\s*\.\s*circular\s*\(\s*[0-9]*\.?[1-9]',
    ),
  ),
  Rule(
    'boxshadow',
    'BoxShadow(…)',
    'RcShadows.of(context)',
    (code) => _regex(code, r'\bBoxShadow\s*\('),
  ),
];

/// Zastępuje komentarze i literały tekstowe spacjami (z zachowaniem nowych
/// linii), żeby wzorce nie łapały opisów ani tekstów.
String stripCommentsAndStrings(String src) {
  final out = StringBuffer();
  var i = 0;
  void blank(int end) {
    for (; i < end && i < src.length; i++) {
      out.write(src[i] == '\n' ? '\n' : ' ');
    }
  }

  while (i < src.length) {
    final rest = src.substring(i, i + 3 > src.length ? src.length : i + 3);
    if (rest.startsWith('//')) {
      final end = src.indexOf('\n', i);
      blank(end < 0 ? src.length : end);
    } else if (rest.startsWith('/*')) {
      var depth = 0;
      var j = i;
      while (j < src.length) {
        if (src.startsWith('/*', j)) {
          depth++;
          j += 2;
        } else if (src.startsWith('*/', j)) {
          depth--;
          j += 2;
          if (depth == 0) break;
        } else {
          j++;
        }
      }
      blank(j);
    } else if (rest.startsWith("'''") || rest.startsWith('"""')) {
      final end = src.indexOf(rest, i + 3);
      blank(end < 0 ? src.length : end + 3);
    } else if (rest.startsWith("'") || rest.startsWith('"')) {
      final quote = rest[0];
      final raw = i > 0 && src[i - 1] == 'r';
      var j = i + 1;
      while (j < src.length && src[j] != quote && src[j] != '\n') {
        j += !raw && src[j] == r'\' ? 2 : 1;
      }
      blank(j + 1);
    } else {
      out.write(src[i]);
      i++;
    }
  }
  return out.toString();
}

/// Naruszenia i wyjątki w jednym pliku.
ScanResult scanSource(String path, String src) {
  final lines = src.split('\n');
  final exceptionLines = <int>{};
  final violations = <Violation>[];
  final exceptions = <String>[];
  for (final (i, line) in lines.indexed) {
    final at = line.indexOf('//');
    if (at < 0 || !line.substring(at).contains(_exceptionMarker)) continue;
    final reason = line
        .substring(line.indexOf(_exceptionMarker) + _exceptionMarker.length)
        .trim();
    if (reason.isEmpty) {
      violations.add(Violation(path, i + 1, _noReason));
    } else {
      exceptionLines.add(i + 1);
      exceptions.add('$path:${i + 1}');
    }
  }

  final code = stripCommentsAndStrings(src);
  final lineStarts = [0, for (final m in '\n'.allMatches(code)) m.end];
  int lineOf(int offset) {
    var lo = 0;
    var hi = lineStarts.length - 1;
    while (lo < hi) {
      final mid = (lo + hi + 1) >> 1;
      if (lineStarts[mid] <= offset) {
        lo = mid;
      } else {
        hi = mid - 1;
      }
    }
    return lo + 1;
  }

  for (final rule in rules) {
    for (final offset in rule.find(code)) {
      final line = lineOf(offset);
      if (!exceptionLines.contains(line)) {
        violations.add(Violation(path, line, rule));
      }
    }
  }
  violations.sort((a, b) => a.line.compareTo(b.line));
  return ScanResult(violations, exceptions);
}

final _noReason = Rule(
  'wyjatek-bez-powodu',
  '// rc-token-ok: bez powodu',
  '// rc-token-ok: <powód>',
  (_) => const [],
);

/// Czy plik podlega regule (poza motywem i plikami generowanymi).
bool isChecked(String relativePath) =>
    relativePath.endsWith('.dart') &&
    !relativePath.endsWith('.g.dart') &&
    !relativePath.startsWith('packages/rc_ui/lib/src/theme/');

/// Skanuje katalogi [dirs] (względem [root]) i zwraca łączny wynik.
ScanResult scanDirs(String root, List<String> dirs) {
  final violations = <Violation>[];
  final exceptions = <String>[];
  for (final dir in dirs) {
    final d = Directory('$root/$dir');
    if (!d.existsSync()) continue;
    final files = d.listSync(recursive: true).whereType<File>().toList()
      ..sort((a, b) => a.path.compareTo(b.path));
    for (final f in files) {
      final rel = f.path.substring(root.length + 1);
      if (!isChecked(rel)) continue;
      final r = scanSource(rel, f.readAsStringSync());
      violations.addAll(r.violations);
      exceptions.addAll(r.exceptions);
    }
  }
  return ScanResult(violations, exceptions);
}
