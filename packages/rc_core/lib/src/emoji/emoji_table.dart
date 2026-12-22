import 'dart:collection';

import 'package:rc_core/src/emoji/emoji_data.g.dart';

/// Kategoria emoji, w kolejności z Unicode.
enum EmojiGroup {
  smileys,
  people,
  component,
  nature,
  food,
  travel,
  activities,
  objects,
  symbols,
  flags,
}

/// Emoji Unicode z kodami, które zna serwer.
final class Emoji {
  const Emoji._(this.char, this.codes, this.group, this.tones);

  final String char;

  /// Kody bez dwukropków; pierwszy jest właściwy dla reakcji i wstawiania do tekstu.
  final List<String> codes;

  /// Null dla znaków spoza kategorii (litery flag).
  final EmojiGroup? group;

  /// Warianty koloru skóry, od najjaśniejszego.
  final List<Emoji> tones;

  String get code => codes.first;

  @override
  String toString() => 'Emoji($char, :$code:)';
}

/// Wszystkie emoji Unicode znane serwerowi. Tabela powstaje przy pierwszym użyciu.
///
/// Kody pochodzą z zestawu JoyPixels, jak w oryginalnym kliencie; dodatkowo rozpoznawane są kody
/// używane na GitHubie.
abstract final class EmojiTable {
  static final _tables = _parse();

  /// Emoji bez wariantów koloru skóry, w kolejności z Unicode.
  static List<Emoji> get all => _tables.all;

  /// Znak dla kodu bez dwukropków, np. `thumbsup` → 👍. Null, gdy kod jest nieznany
  /// (np. własne emoji serwera).
  static String? charOf(String code) => _tables.byCode[code]?.char;

  /// Emoji dla kodu bez dwukropków.
  static Emoji? byCode(String code) => _tables.byCode[code];

  /// Emoji dla znaku; selektor wyglądu (U+FE0F) nie ma znaczenia.
  static Emoji? byChar(String char) => _tables.byChar[_bare(char)];

  static String _bare(String char) => char.replaceAll('\u{FE0F}', '');

  static ({
    List<Emoji> all,
    Map<String, Emoji> byCode,
    Map<String, Emoji> byChar,
  })
  _parse() {
    final all = <Emoji>[];
    final byCode = <String, Emoji>{};
    final byChar = <String, Emoji>{};

    void index(Emoji emoji) {
      for (final code in emoji.codes) {
        byCode.putIfAbsent(code, () => emoji);
      }
      byChar.putIfAbsent(_bare(emoji.char), () => emoji);
    }

    var tones = <Emoji>[];
    for (final row in emojiData.split('\n')) {
      final [group, char, names] = row.split('|');
      if (group == '-') {
        final tone = names.length == 1 ? int.tryParse(names) : null;
        final variant = Emoji._(
          char,
          List.unmodifiable(
            tone == null
                ? names.split(' ')
                : [for (final code in all.last.codes) '${code}_tone$tone'],
          ),
          all.last.group,
          const [],
        );
        tones.add(variant);
        index(variant);
        continue;
      }
      tones = <Emoji>[];
      final emoji = Emoji._(
        char,
        List.unmodifiable(names.split(' ')),
        group.isEmpty ? null : EmojiGroup.values[int.parse(group)],
        // Widok na listę uzupełnianą kolejnymi wierszami.
        UnmodifiableListView(tones),
      );
      all.add(emoji);
      index(emoji);
    }
    return (all: List.unmodifiable(all), byCode: byCode, byChar: byChar);
  }
}
