import 'package:material_ui/material_ui.dart';

/// Kierunek tekstu z pierwszego silnego znaku (reguły P2 i P3 algorytmu
/// dwukierunkowego Unicode), jak `dir="auto"` w HTML. Null: brak silnego
/// znaku (same cyfry, znaki przestankowe, emoji), wtedy obowiązuje kierunek
/// otoczenia.
///
/// Pomija treść między izolatorami (U+2066…U+2069), tak jak `dir="auto"`
/// pomija elementy z własnym `dir`.
TextDirection? rcFirstStrongDirection(String text) {
  var isolates = 0;
  for (final rune in text.runes) {
    if (rune >= 0x2066 && rune <= 0x2068) {
      isolates++;
      continue;
    }
    if (rune == 0x2069) {
      if (isolates > 0) isolates--;
      continue;
    }
    if (isolates > 0) continue;
    if (_isRtlStrong(rune)) return TextDirection.rtl;
    if (_isLtrStrong(rune)) return TextDirection.ltr;
  }
  return null;
}

/// Czy [text] ma choć jeden silny znak w kierunku [direction].
bool rcHasStrong(String text, TextDirection direction) {
  final test = direction == TextDirection.rtl ? _isRtlStrong : _isLtrStrong;
  return text.runes.any(test);
}

/// Znaki izolacji Unicode (jak `<bdi>` w HTML).
abstract final class RcBidiMarks {
  /// FIRST STRONG ISOLATE: kierunek wstawki z jej pierwszego silnego znaku.
  static const fsi = '\u2068';

  /// LEFT-TO-RIGHT ISOLATE: wstawka zawsze od lewej (adresy, kod).
  static const lri = '\u2066';

  /// POP DIRECTIONAL ISOLATE: koniec wstawki.
  static const pdi = '\u2069';
}

/// Nazwa (osoby, pokoju, pliku) jako wstawka do tekstu w kierunku
/// [direction], jak `<bdi>` w oryginale: znaki przestankowe, cyfry i nawiasy
/// nazwy nie mieszają się z otaczającym zdaniem.
///
/// Znaki izolacji dodajemy tylko, gdy nazwa ma silne znaki przeciwnego
/// kierunku niż otoczenie; inaczej zmieniałyby tekst bez zmiany wyglądu
/// (kopiowanie, porównania w testach, czytnik ekranu).
String rcBidiIsolate(String name, TextDirection direction) {
  final opposite = direction == TextDirection.rtl
      ? TextDirection.ltr
      : TextDirection.rtl;
  if (!rcHasStrong(name, opposite)) return name;
  return '${RcBidiMarks.fsi}$name${RcBidiMarks.pdi}';
}

/// Tekst zawsze od lewej do prawej (adres, kod) jako wstawka w akapicie
/// od prawej do lewej. W akapicie od lewej bez zmian.
String rcLtrIsolate(String text, TextDirection direction) =>
    direction == TextDirection.rtl
    ? '${RcBidiMarks.lri}$text${RcBidiMarks.pdi}'
    : text;

/// Litery pism od prawej do lewej: hebrajskie, arabskie, syryjskie, tāna,
/// N'Ko, samarytańskie, mandajskie i ich formy prezentacyjne.
bool _isRtlStrong(int r) =>
    (r >= 0x0590 && r <= 0x08FF && !_isRtlNeutral(r)) ||
    (r >= 0xFB1D && r <= 0xFDFF) ||
    (r >= 0xFE70 && r <= 0xFEFE) ||
    (r >= 0x10800 && r <= 0x10FFF) ||
    (r >= 0x1E800 && r <= 0x1EFFF);

/// Znaki w blokach hebrajskim i arabskim, które nie są silne: znaki
/// diakrytyczne (NSM), cyfry arabskie (AN) i separatory.
bool _isRtlNeutral(int r) =>
    (r >= 0x0591 && r <= 0x05BD) ||
    (r >= 0x0610 && r <= 0x061A) ||
    (r >= 0x064B && r <= 0x065F) ||
    (r >= 0x0660 && r <= 0x066C) ||
    r == 0x0670 ||
    (r >= 0x06D6 && r <= 0x06ED && r != 0x06E5 && r != 0x06E6) ||
    (r >= 0x06F0 && r <= 0x06F9);

/// Silne znaki od lewej: litery łacińskie, greckie, cyrylica, pisma Azji
/// i inne litery spoza bloków RTL. Cyfry, spacje, znaki przestankowe,
/// symbole i emoji są neutralne albo słabe.
bool _isLtrStrong(int r) {
  if ((r >= 0x41 && r <= 0x5A) || (r >= 0x61 && r <= 0x7A)) return true;
  if (r < 0xC0) return r == 0xAA || r == 0xB5 || r == 0xBA;
  if (r == 0xD7 || r == 0xF7) return false;
  if (r <= 0x02B8) return true;
  // Znaki łączące, symbole modyfikujące.
  if (r < 0x0370) return false;
  // Grecki, cyrylica, ormiański; bez greckiego pytajnika, kropki w górze
  // i cyrylickich znaków łączących.
  if (r < 0x0590) {
    return r != 0x037E && r != 0x0387 && (r < 0x0483 || r > 0x0489);
  }
  if (r <= 0x08FF) return false;
  // Interpunkcja ogólna, symbole, strzałki, ramki, emoji: neutralne.
  if (r >= 0x2000 && r <= 0x2BFF) return false;
  if (r >= 0x2E00 && r <= 0x2E7F) return false;
  if (r >= 0x3000 && r <= 0x303F) return false;
  if (r >= 0xFB1D && r <= 0xFEFF) return false;
  if (r >= 0xFF00 && r <= 0xFF20) return false;
  if (r >= 0xFE00 && r <= 0xFE0F) return false;
  if (r >= 0x10800 && r <= 0x10FFF) return false;
  if (r >= 0x1E800 && r <= 0x1EFFF) return false;
  if (r >= 0x1F000 && r <= 0x1FAFF) return false;
  if (r >= 0xE0000) return false;
  return true;
}

/// Kierunek poddrzewa z pierwszego silnego znaku [text] (jak `dir="auto"`);
/// bez silnego znaku zostaje kierunek otoczenia.
class RcAutoDirection extends StatelessWidget {
  const RcAutoDirection({required this.text, required this.child, super.key});

  final String text;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final ambient = Directionality.of(context);
    final direction = rcFirstStrongDirection(text) ?? ambient;
    if (direction == ambient) return child;
    return Directionality(textDirection: direction, child: child);
  }
}
