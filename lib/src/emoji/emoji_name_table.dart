/// Nazwy emoji w jednym języku, z zasobu `assets/emoji/names_<język>.txt`
/// (emojibase-data, `tool/gen_emoji_names.py`).
final class EmojiNameTable {
  EmojiNameTable._(this._names);

  /// Tabela z treści zasobu: wiersze `znak<TAB>nazwa`; nazwa `~reszta` to wariant koloru
  /// skóry: `<nazwa emoji z wiersza bez ~>: reszta`.
  factory EmojiNameTable.parse(String text) {
    final names = <String, String>{};
    var base = '';
    for (final line in text.split('\n')) {
      final tab = line.indexOf('\t');
      if (tab <= 0) continue;
      final char = _bare(line.substring(0, tab));
      var name = line.substring(tab + 1);
      if (name.startsWith('~')) {
        name = '$base: ${name.substring(1)}';
      } else {
        base = name;
      }
      names.putIfAbsent(char, () => name);
    }
    return EmojiNameTable._(names);
  }

  static final empty = EmojiNameTable._(const {});

  final Map<String, String> _names;
  final _folded = <String, String>{};

  bool get isEmpty => _names.isEmpty;

  /// Nazwa emoji, np. 👋 → „machająca dłoń”; selektor wyglądu (U+FE0F) nie ma znaczenia.
  String? nameOf(String char) => _names[_bare(char)];

  /// Nazwa do porównań w wyszukiwaniu: [foldEmojiQuery] z [nameOf].
  String? foldedNameOf(String char) {
    final key = _bare(char);
    final cached = _folded[key];
    if (cached != null) return cached;
    final name = _names[key];
    return name == null ? null : _folded[key] = foldEmojiQuery(name);
  }

  static String _bare(String char) => char.replaceAll('\u{FE0F}', '');
}

const _plain = {
  'ą': 'a',
  'ć': 'c',
  'ę': 'e',
  'ł': 'l',
  'ń': 'n',
  'ó': 'o',
  'ś': 's',
  'ź': 'z',
  'ż': 'z',
  'á': 'a',
  'à': 'a',
  'â': 'a',
  'ä': 'a',
  'ã': 'a',
  'å': 'a',
  'ç': 'c',
  'č': 'c',
  'é': 'e',
  'è': 'e',
  'ê': 'e',
  'ë': 'e',
  'ě': 'e',
  'í': 'i',
  'î': 'i',
  'ï': 'i',
  'ñ': 'n',
  'ô': 'o',
  'ö': 'o',
  'õ': 'o',
  'ř': 'r',
  'š': 's',
  'ú': 'u',
  'ù': 'u',
  'û': 'u',
  'ü': 'u',
  'ý': 'y',
  'ž': 'z',
};

final _accented = RegExp('[${_plain.keys.join()}]');

/// Tekst do porównań bez wielkości liter i znaków diakrytycznych: „Uśmiech” → „usmiech”.
String foldEmojiQuery(String text) =>
    text.toLowerCase().replaceAllMapped(_accented, (m) => _plain[m[0]!]!);
