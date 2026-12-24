import 'package:flutchat/src/preview/drawing/drawing_model.dart';

/// Kody specjalne TEXT: `%%c` Ø (znak średnicy; ⌀ nie ma w krojach aplikacji), `%%d` °, `%%p` ±, `%%%` %, `%%nnn` znak o kodzie nnn,
/// `%%u`/`%%o`/`%%k` włączają i wyłączają podkreślenie, nadkreślenie i przekreślenie.
List<DrawingTextRun> parseTextValue(String value, {int maxLength = 10000}) {
  final text = value.length > maxLength ? value.substring(0, maxLength) : value;
  final runs = <DrawingTextRun>[];
  final buffer = StringBuffer();
  var underline = false, overline = false, strike = false;
  void flush() {
    if (buffer.isEmpty) return;
    runs.add(
      DrawingTextRun(
        buffer.toString(),
        underline: underline,
        overline: overline,
        strike: strike,
      ),
    );
    buffer.clear();
  }

  var i = 0;
  while (i < text.length) {
    if (text.startsWith('%%', i) && i + 2 < text.length) {
      final c = text[i + 2].toLowerCase();
      switch (c) {
        case 'c':
          buffer.write('Ø');
          i += 3;
          continue;
        case 'd':
          buffer.write('°');
          i += 3;
          continue;
        case 'p':
          buffer.write('±');
          i += 3;
          continue;
        case '%':
          buffer.write('%');
          i += 3;
          continue;
        case 'u':
          flush();
          underline = !underline;
          i += 3;
          continue;
        case 'o':
          flush();
          overline = !overline;
          i += 3;
          continue;
        case 'k':
          flush();
          strike = !strike;
          i += 3;
          continue;
      }
      // Do trzech cyfr bez kopiowania reszty tekstu (inaczej czas rósł z kwadratem
      // długości: tysiące takich napisów to kilkanaście sekund).
      var end = i + 2, code = 0;
      while (end < text.length && end < i + 5) {
        final d = text.codeUnitAt(end) - 0x30;
        if (d < 0 || d > 9) break;
        code = code * 10 + d;
        end++;
      }
      if (end > i + 2) {
        if (code > 0) buffer.writeCharCode(code);
        i = end;
        continue;
      }
    }
    final ch = text.codeUnitAt(i);
    // Znaki sterujące z pliku (^I, ^J zapisane już jako znaki) zamieniamy na spację.
    buffer.writeCharCode(ch < 0x20 ? 0x20 : ch);
    i++;
  }
  flush();
  return runs;
}

/// Stan formatowania MTEXT (zagnieżdżany nawiasami `{}`).
final class _MState {
  _MState();
  _MState.copy(_MState o)
    : color = o.color,
      height = o.height,
      bold = o.bold,
      italic = o.italic,
      underline = o.underline,
      overline = o.overline,
      strike = o.strike;

  int? color;
  double height = 1;
  bool bold = false, italic = false;
  bool underline = false, overline = false, strike = false;
}

/// Podstawowe formatowanie MTEXT: akapity (`\P`), twarda spacja (`\~`), znaki
/// `\\ \{ \}`, grupy `{}`, kolor (`\C`, `\c`), wysokość (`\H`), krój pogrubiony
/// i pochylony (`\f…|b1|i1`), podkreślenie (`\L`), nadkreślenie (`\O`), przekreślenie (`\K`),
/// ułamki (`\Sa^b;` jako „a/b”) i kody `%%`. Pozostałe kody (szerokość, odstępy, wyrównanie
/// akapitu) są pomijane razem z parametrami.
/// [height] to wysokość elementu (kod 40): `\H` bez `x` podaje wysokość bezwzględną.
List<DrawingTextRun> parseMText(
  String value, {
  double height = 1,
  int maxLength = 10000,
}) {
  final text = value.length > maxLength ? value.substring(0, maxLength) : value;
  final runs = <DrawingTextRun>[];
  final buffer = StringBuffer();
  final stack = <_MState>[];
  var state = _MState();

  void flush() {
    if (buffer.isEmpty) return;
    runs.add(
      DrawingTextRun(
        buffer.toString(),
        color: state.color,
        height: state.height,
        bold: state.bold,
        italic: state.italic,
        underline: state.underline,
        overline: state.overline,
        strike: state.strike,
      ),
    );
    buffer.clear();
  }

  void change(void Function() update) {
    flush();
    update();
  }

  /// Parametr kodu do `;` (albo do końca).
  String param(int from, void Function(int next) advance) {
    final end = text.indexOf(';', from);
    final stop = end < 0 ? text.length : end;
    advance(end < 0 ? text.length : end + 1);
    return text.substring(from, stop);
  }

  var i = 0;
  while (i < text.length) {
    final ch = text[i];
    if (ch == '{') {
      flush();
      stack.add(state);
      state = _MState.copy(state);
      i++;
      continue;
    }
    if (ch == '}') {
      flush();
      if (stack.isNotEmpty) state = stack.removeLast();
      i++;
      continue;
    }
    if (ch == '^' && i + 1 < text.length) {
      final next = text[i + 1];
      if (next == 'I') {
        buffer.write('\t');
        i += 2;
        continue;
      }
      if (next == 'J' || next == 'M') {
        buffer.write('\n');
        i += 2;
        continue;
      }
    }
    if (ch == '%' && text.startsWith('%%', i) && i + 2 < text.length) {
      final c = text[i + 2].toLowerCase();
      final symbol = switch (c) {
        'c' => 'Ø',
        'd' => '°',
        'p' => '±',
        '%' => '%',
        _ => null,
      };
      if (symbol != null) {
        buffer.write(symbol);
        i += 3;
        continue;
      }
    }
    if (ch != r'\' || i + 1 >= text.length) {
      final code = ch.codeUnitAt(0);
      buffer.write(code < 0x20 && code != 0x09 && code != 0x0A ? ' ' : ch);
      i++;
      continue;
    }
    final code = text[i + 1];
    switch (code) {
      case 'P' || 'N' || 'X':
        buffer.write('\n');
        i += 2;
      case '~':
        buffer.write(' ');
        i += 2;
      case r'\' || '{' || '}':
        buffer.write(code);
        i += 2;
      case 'L':
        change(() => state.underline = true);
        i += 2;
      case 'l':
        change(() => state.underline = false);
        i += 2;
      case 'O':
        change(() => state.overline = true);
        i += 2;
      case 'o':
        change(() => state.overline = false);
        i += 2;
      case 'K':
        change(() => state.strike = true);
        i += 2;
      case 'k':
        change(() => state.strike = false);
        i += 2;
      case 'C':
        final p = param(i + 2, (n) => i = n);
        final index = int.tryParse(p.trim());
        change(() {
          state.color = switch (index) {
            final v? when v >= 1 && v <= 255 => aciColor(v),
            _ => null,
          };
        });
      case 'c':
        final p = param(i + 2, (n) => i = n);
        final rgb = int.tryParse(p.trim());
        change(() => state.color = rgb == null ? null : rgb & 0xFFFFFF);
      case 'H':
        final p = param(i + 2, (n) => i = n).trim();
        final relative = p.endsWith('x') || p.endsWith('X');
        final v = double.tryParse(relative ? p.substring(0, p.length - 1) : p);
        if (v != null && v.isFinite && v > 0) {
          change(
            () => state.height = relative
                ? state.height * v
                : (height > 0 ? v / height : 1),
          );
        }
      case 'f' || 'F':
        final p = param(i + 2, (n) => i = n);
        final parts = p.split('|');
        change(() {
          for (final part in parts.skip(1)) {
            if (part == 'b1') state.bold = true;
            if (part == 'b0') state.bold = false;
            if (part == 'i1') state.italic = true;
            if (part == 'i0') state.italic = false;
          }
        });
      case 'S':
        final p = param(i + 2, (n) => i = n);
        final match = RegExp(r'^(.*?)[\^/#](.*)$').firstMatch(p);
        if (match == null) {
          buffer.write(p);
        } else {
          final top = match.group(1)!.trim();
          final bottom = match.group(2)!.trim();
          buffer.write(
            top.isEmpty ? bottom : (bottom.isEmpty ? top : '$top/$bottom'),
          );
        }
      case 'A' || 'Q' || 'T' || 'W' || 'p':
        param(i + 2, (n) => i = n);
      default:
        // Nieznany kod: zostaje znak po ukośniku.
        buffer.write(code);
        i += 2;
    }
  }
  flush();
  // Bez pustych akapitów na końcu.
  while (runs.isNotEmpty && runs.last.text.trim().isEmpty) {
    runs.removeLast();
  }
  return runs;
}
