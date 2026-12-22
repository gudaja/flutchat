const _folded = {
  'ą': 'a', 'ć': 'c', 'ę': 'e', 'ł': 'l', 'ń': 'n', 'ó': 'o', 'ś': 's', //
  'ź': 'z', 'ż': 'z', 'á': 'a', 'à': 'a', 'â': 'a', 'ä': 'a', 'ã': 'a', //
  'å': 'a', 'ç': 'c', 'č': 'c', 'ď': 'd', 'é': 'e', 'è': 'e', 'ê': 'e', //
  'ë': 'e', 'ě': 'e', 'í': 'i', 'ì': 'i', 'î': 'i', 'ï': 'i', 'ñ': 'n', //
  'ň': 'n', 'ô': 'o', 'ö': 'o', 'ò': 'o', 'õ': 'o', 'ő': 'o', 'ø': 'o', //
  'ř': 'r', 'š': 's', 'ß': 'ss', 'ť': 't', 'ú': 'u', 'ù': 'u', 'û': 'u', //
  'ü': 'u', 'ű': 'u', 'ů': 'u', 'ý': 'y', 'ÿ': 'y', 'ž': 'z',
};

/// Postać tekstu do wyszukiwania: małe litery, bez polskich (i innych popularnych) znaków
/// diakrytycznych, więc „Łódź”, „łodz” i „LODZ” dają to samo.
String searchKey(String text) {
  final lower = text.toLowerCase();
  final out = StringBuffer();
  for (final rune in lower.runes) {
    final char = String.fromCharCode(rune);
    out.write(_folded[char] ?? char);
  }
  return out.toString();
}
