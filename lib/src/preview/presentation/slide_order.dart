import 'dart:math' as math;

import 'package:flutchat/src/preview/document/document_model.dart';

/// Prostokąt kształtu na slajdzie (jednostki pliku: EMU w pptx, setne milimetra w odp).
typedef SlideBox = ({double x, double y, double w, double h});

/// Kształt slajdu do ułożenia w kolejności czytania: położenie (null, gdy go nie ma
/// ani w kształcie, ani w układzie), kolejność w pliku i to, co dopisuje do treści.
final class SlideItem {
  SlideItem({required this.box, required this.order, required this.emit});

  final SlideBox? box;
  final int order;
  final void Function() emit;
}

/// Kształty w kolejności czytania: gdy każdy ma położenie, z góry na dół, a kształty
/// w jednym rzędzie w kierunku czytania ([rtl]: od prawej); inaczej kolejność z pliku.
///
/// Rząd tworzą kształty, których góra leży wyżej niż połowa wysokości najniższego
/// kształtu rzędu, licząc od góry rzędu. Dzięki temu dwie kolumny obok siebie są jednym
/// rzędem, a duży obraz tła nie wciąga do swojego rzędu tekstu pod nim.
List<SlideItem> readingOrder(List<SlideItem> items, {bool rtl = false}) {
  if (items.length < 2 || items.any((i) => i.box == null)) {
    return [...items]..sort((a, b) => a.order.compareTo(b.order));
  }
  final byTop = [...items]
    ..sort((a, b) {
      final c = a.box!.y.compareTo(b.box!.y);
      return c != 0 ? c : a.order.compareTo(b.order);
    });
  final out = <SlideItem>[];
  var row = <SlideItem>[];
  var rowTop = 0.0;
  var rowMinHeight = double.infinity;
  void flush() {
    row.sort((a, b) {
      final ax = rtl ? -(a.box!.x + a.box!.w) : a.box!.x;
      final bx = rtl ? -(b.box!.x + b.box!.w) : b.box!.x;
      var c = ax.compareTo(bx);
      if (c == 0) c = a.box!.y.compareTo(b.box!.y);
      return c != 0 ? c : a.order.compareTo(b.order);
    });
    out.addAll(row);
    row = [];
  }

  for (final item in byTop) {
    final box = item.box!;
    final h = math.max(box.h, 0.0);
    if (row.isNotEmpty && box.y < rowTop + math.min(rowMinHeight, h) / 2) {
      row.add(item);
      rowMinHeight = math.min(rowMinHeight, h);
      continue;
    }
    flush();
    row.add(item);
    rowTop = box.y;
    rowMinHeight = h;
  }
  flush();
  return out;
}

/// Liczniki numeracji jednego kształtu (poziomy 0–8): każdy poziom pamięta schemat i
/// ostatni numer. Akapit na płytszym poziomie zeruje głębsze, a akapit bez numeru
/// kończy numerację swojego poziomu.
final class SlideNumbering {
  final List<(String, int)?> _levels = List.filled(9, null);

  /// Numer następnego akapitu na poziomie [level] ze schematem [scheme] (null: akapit
  /// bez numeracji) i początkiem [startAt].
  int? next(int level, String? scheme, int startAt) {
    for (var k = level + 1; k < _levels.length; k++) {
      _levels[k] = null;
    }
    if (scheme == null) {
      _levels[level] = null;
      return null;
    }
    final last = _levels[level];
    final n = last != null && last.$1 == scheme ? last.$2 + 1 : startAt;
    _levels[level] = (scheme, n);
    return n;
  }
}

/// Znacznik numeru [n] w schemacie DrawingML `buAutoNum` (np. `arabicPeriod` → „3.”,
/// `alphaLcParenR` → „c)”, `romanUcParenBoth` → „(III)”). Nieznane schematy jak
/// `arabicPeriod`.
String autoNumberLabel(String scheme, int n) {
  final format = scheme.startsWith('alphaLc')
      ? DocNumberFormat.lowerLetter
      : scheme.startsWith('alphaUc')
      ? DocNumberFormat.upperLetter
      : scheme.startsWith('romanLc')
      ? DocNumberFormat.lowerRoman
      : scheme.startsWith('romanUc')
      ? DocNumberFormat.upperRoman
      : DocNumberFormat.decimal;
  final number = formatListNumber(n, format);
  if (scheme.endsWith('ParenBoth')) return '($number)';
  if (scheme.endsWith('ParenR')) return '$number)';
  if (scheme.endsWith('Plain')) return number;
  if (scheme.endsWith('Minus')) return '- $number -';
  return '$number.';
}

/// Czcionka znaku wypunktowania. W czcionkach symboli znak nie znaczy tego, co
/// w Unicode (np. „§” w Wingdings to kwadracik).
enum BulletFont { text, symbol, wingdings, otherSymbols }

/// Rodzaj czcionki [typeface] znaku wypunktowania.
BulletFont bulletFontOf(String? typeface) {
  final f = typeface?.toLowerCase() ?? '';
  if (f == 'symbol') return BulletFont.symbol;
  if (f.startsWith('wingdings')) return BulletFont.wingdings;
  if (f == 'webdings' || f == 'marlett' || f.startsWith('monotype sorts')) {
    return BulletFont.otherSymbols;
  }
  return BulletFont.text;
}

// Najczęstsze znaki wypunktowania z czcionek symboli (kod znaku w czcionce, także
// zapisany w obszarze prywatnym U+F0xx) i ich odpowiedniki w Unicode.
const _symbolBullets = {0x2D: '−', 0xA8: '♦', 0xAE: '→', 0xB7: '•', 0xDE: '⇒'};
const _wingdingsBullets = {
  0x6C: '●',
  0x6E: '■',
  0x71: '❑',
  0x75: '◆',
  0x76: '❖',
  0xA7: '▪',
  0xD8: '➢',
  0xFC: '✓',
};

/// Znak wypunktowania do pokazania. Znak z czcionki symboli zamieniony na
/// odpowiednik w Unicode, gdy jest znany, inaczej „•”; znak sterujący i znak
/// z obszaru prywatnego też „•”.
String bulletLabel(String char, {BulletFont font = BulletFont.text}) {
  if (char.isEmpty) return '•';
  final c = char.runes.first;
  if (font != BulletFont.text) {
    final code = c >= 0xF000 && c <= 0xF0FF ? c - 0xF000 : c;
    final known = switch (font) {
      BulletFont.symbol => _symbolBullets[code],
      BulletFont.wingdings => _wingdingsBullets[code],
      _ => null,
    };
    return known ?? '•';
  }
  if (c < 0x20 || (c >= 0xE000 && c <= 0xF8FF)) return '•';
  return String.fromCharCode(c);
}

/// Czy w tekście pierwszy silny znak jest pisany od prawej do lewej (hebrajski,
/// arabski).
bool startsRtl(String text) {
  for (final r in text.runes) {
    if ((r >= 0x0590 && r <= 0x08FF) ||
        (r >= 0xFB1D && r <= 0xFDFF) ||
        (r >= 0xFE70 && r <= 0xFEFF)) {
      return true;
    }
    if ((r >= 0x41 && r <= 0x5A) ||
        (r >= 0x61 && r <= 0x7A) ||
        (r >= 0xC0 && r < 0x0590)) {
      return false;
    }
  }
  return false;
}
