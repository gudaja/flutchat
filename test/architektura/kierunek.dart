// Bramka „kierunek” (I18N-03): układ działa od lewej do prawej i od prawej do
// lewej bez zmian w widżetach. Odstępy, wyrównania, pozycje, ramki i ikony
// kierunkowe zależą od kierunku tekstu (start/end), a nie od stron ekranu.
//
// Wyjątek to komentarz `// rc-kierunek-ok: <powód>` w tej samej linii albo
// w linii nad naruszeniem, np. blok kodu i adresy zawsze od lewej.
//
// Biblioteka bez zależności od Fluttera, używana przez testy w pakiecie
// głównym i w packages/rc_ui.
import 'dart:io';

import 'bez_stalych.dart' show stripCommentsAndStrings;

/// Najwięcej wyjątków `// rc-kierunek-ok: <powód>` w całym repo.
const maxDirectionExceptions = 12;

const _marker = 'rc-kierunek-ok:';

/// Ikony, które w RTL trzeba odbić (strzałki, wstecz i dalej, odpowiedz,
/// wyślij). Odtwarzanie, zegar, logo i strzałki pionowe zostają bez zmian.
/// Odbite wersje są w `RcDirectionalIcons` (packages/rc_ui).
const directionalIconNames = {
  'arrowBack',
  'arrowForward',
  'arrowLeft',
  'arrowRight',
  'arrowBackUp',
  'arrowReturn',
  'arrowJump',
  'back',
  'balloonArrowLeft',
  'burgerArrowLeft',
  'chevronLeft',
  'chevronLeftBig',
  'chevronRight',
  'chevronRightBig',
  'exit',
  'jumpToMessage',
  'login',
  'reply',
  'replyDirectly',
  'send',
  'sendActive',
  'sendFilled',
  'teamArrowRight',
  'undo',
  'userArrowRight',
};

final class DirectionRule {
  const DirectionRule(this.id, this.pattern, this.replacement, this.find);

  final String id;
  final String pattern;
  final String replacement;

  /// Przesunięcia naruszeń w kodzie bez komentarzy i tekstów.
  final Iterable<int> Function(String code) find;
}

final class DirectionViolation {
  const DirectionViolation(this.path, this.line, this.rule);

  final String path;
  final int line;
  final DirectionRule rule;

  @override
  String toString() =>
      '$path:$line: ${rule.pattern} → ${rule.replacement} [${rule.id}]';
}

final class DirectionScan {
  DirectionScan(this.violations, this.exceptions);

  final List<DirectionViolation> violations;

  /// Linie z wyjątkiem (ścieżka:linia).
  final List<String> exceptions;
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

/// Argumenty najwyższego poziomu (bez dzielenia na przecinkach w nawiasach).
List<String> _topLevelArgs(String args) {
  final out = <String>[];
  var depth = 0;
  var start = 0;
  for (var i = 0; i < args.length; i++) {
    final ch = args[i];
    if ('([{'.contains(ch)) depth++;
    if (')]}'.contains(ch)) depth--;
    if (ch == ',' && depth == 0) {
      out.add(args.substring(start, i).trim());
      start = i + 1;
    }
  }
  final last = args.substring(start).trim();
  if (last.isNotEmpty) out.add(last);
  return out;
}

String _norm(String s) => s.replaceAll(RegExp(r'\s+'), '');

/// Wartość nazwanego argumentu [name] najwyższego poziomu albo null.
String? _named(List<String> args, String name) {
  for (final a in args) {
    final m = RegExp('^$name\\s*:(.*)\$', dotAll: true).firstMatch(a);
    if (m != null) return _norm(m.group(1)!);
  }
  return null;
}

Iterable<int> _calls(
  String code,
  String callee,
  bool Function(List<String> args) test,
) sync* {
  for (final m in RegExp(callee).allMatches(code)) {
    final args = _balancedArgs(code, m.end - 1);
    if (args != null && test(_topLevelArgs(args))) yield m.start;
  }
}

/// Lewa i prawa strona podane i różne (równe są symetryczne, więc dozwolone).
bool _asymmetric(List<String> args, String left, String right) {
  final l = _named(args, left);
  final r = _named(args, right);
  return (l != null || r != null) && l != r;
}

final directionRules = <DirectionRule>[
  DirectionRule(
    'edgeinsets-only',
    'EdgeInsets.only(left:/right:)',
    'EdgeInsetsDirectional.only(start:/end:)',
    (code) => _calls(
      code,
      r'\bEdgeInsets\s*\.\s*only\s*\(',
      (args) => _asymmetric(args, 'left', 'right'),
    ),
  ),
  DirectionRule(
    'edgeinsets-ltrb',
    'EdgeInsets.fromLTRB(l, …, r, …) z l ≠ r',
    'EdgeInsetsDirectional.fromSTEB(start, …, end, …)',
    (code) => _calls(
      code,
      r'\bEdgeInsets\s*\.\s*fromLTRB\s*\(',
      (args) => args.length == 4 && _norm(args[0]) != _norm(args[2]),
    ),
  ),
  DirectionRule(
    'alignment',
    'Alignment.centerLeft / topRight / …',
    'AlignmentDirectional.centerStart / topEnd / …',
    (code) =>
        RegExp(r'(?<![\w$])Alignment\s*\.\s*(top|center|bottom)(Left|Right)\b')
            .allMatches(code)
            .map((m) => m.start),
  ),
  DirectionRule(
    'textalign',
    'TextAlign.left / TextAlign.right',
    'TextAlign.start / TextAlign.end',
    (code) =>
        RegExp(r'\bTextAlign\s*\.\s*(left|right)\b')
            .allMatches(code)
            .map((m) => m.start),
  ),
  DirectionRule(
    'positioned',
    'Positioned(left:/right:) z różnymi stronami',
    'PositionedDirectional(start:/end:)',
    (code) => _calls(
      code,
      r'(?<![\w$])Positioned\s*\(',
      (args) => _asymmetric(args, 'left', 'right'),
    ),
  ),
  DirectionRule(
    'borderradius',
    'BorderRadius.only(topLeft:…) / BorderRadius.horizontal(left:/right:)',
    'BorderRadiusDirectional.only(topStart:…) / .horizontal(start:/end:)',
    (code) => [
      ..._calls(
        code,
        r'(?<![\w$])BorderRadius\s*\.\s*only\s*\(',
        (args) =>
            _named(args, 'topLeft') != _named(args, 'topRight') ||
            _named(args, 'bottomLeft') != _named(args, 'bottomRight'),
      ),
      ..._calls(
        code,
        r'(?<![\w$])BorderRadius\s*\.\s*horizontal\s*\(',
        (args) => _asymmetric(args, 'left', 'right'),
      ),
    ],
  ),
  DirectionRule(
    'border',
    'Border(left:/right:) z różnymi stronami',
    'BorderDirectional(start:/end:)',
    (code) => _calls(
      code,
      r'(?<![\w$])Border\s*\(',
      (args) => _asymmetric(args, 'left', 'right'),
    ),
  ),
  DirectionRule(
    'textdirection',
    'textDirection: TextDirection.ltr/rtl na sztywno',
    'Directionality.of(context) albo wyjątek (kod, adresy)',
    (code) =>
        RegExp(r'\btextDirection\s*:\s*TextDirection\s*\.\s*(ltr|rtl)\b')
            .allMatches(code)
            .map((m) => m.start),
  ),
  DirectionRule(
    'ikona',
    'RcIcons.<ikona kierunkowa> (strzałka, wstecz, odpowiedz, wyślij)',
    'RcDirectionalIcons.… (odbita w RTL)',
    (code) =>
        RegExp('\\bRcIcons\\s*\\.\\s*(${directionalIconNames.join('|')})\\b')
            .allMatches(code)
            .map((m) => m.start),
  ),
];

final _noReason = DirectionRule(
  'wyjatek-bez-powodu',
  '// rc-kierunek-ok: bez powodu',
  '// rc-kierunek-ok: <powód>',
  (_) => const [],
);

/// Naruszenia i wyjątki w jednym pliku. Wyjątek w linii obejmuje tę linię
/// i następną.
DirectionScan scanDirection(String path, String src) {
  final lines = src.split('\n');
  final allowed = <int>{};
  final violations = <DirectionViolation>[];
  final exceptions = <String>[];
  for (final (i, line) in lines.indexed) {
    final at = line.indexOf('//');
    if (at < 0 || !line.substring(at).contains(_marker)) continue;
    final reason = line
        .substring(line.indexOf(_marker) + _marker.length)
        .trim();
    if (reason.isEmpty) {
      violations.add(DirectionViolation(path, i + 1, _noReason));
    } else {
      allowed.addAll({i + 1, i + 2});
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

  for (final rule in directionRules) {
    for (final offset in rule.find(code)) {
      final line = lineOf(offset);
      if (!allowed.contains(line)) {
        violations.add(DirectionViolation(path, line, rule));
      }
    }
  }
  violations.sort((a, b) => a.line.compareTo(b.line));
  return DirectionScan(violations, exceptions);
}

/// Czy plik podlega regule: kod Dart poza plikami generowanymi.
bool isDirectionChecked(String relativePath) =>
    relativePath.endsWith('.dart') && !relativePath.endsWith('.g.dart');

/// Skanuje katalogi [dirs] (względem [root]) i zwraca łączny wynik.
DirectionScan scanDirectionDirs(String root, List<String> dirs) {
  final violations = <DirectionViolation>[];
  final exceptions = <String>[];
  for (final dir in dirs) {
    final d = Directory('$root/$dir');
    if (!d.existsSync()) continue;
    final files = d.listSync(recursive: true).whereType<File>().toList()
      ..sort((a, b) => a.path.compareTo(b.path));
    for (final f in files) {
      final rel = f.path.substring(root.length + 1);
      if (!isDirectionChecked(rel)) continue;
      final r = scanDirection(rel, f.readAsStringSync());
      violations.addAll(r.violations);
      exceptions.addAll(r.exceptions);
    }
  }
  return DirectionScan(violations, exceptions);
}
