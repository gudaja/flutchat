import 'package:flutchat/src/emoji/emoji_name_table.dart';
import 'package:flutter/foundation.dart';
import 'package:rc_core/emoji.dart';
import 'package:rc_core/rc_core.dart';

/// Emoji do pokazania: znak Unicode albo obrazek własnego emoji serwera.
sealed class EmojiGlyph {
  const EmojiGlyph();

  /// Kod bez dwukropków, pod którym emoji wstawia się do tekstu i reakcji.
  String get code;

  /// Kod z dwukropkami, np. `:smile:` (klucz reakcji).
  String get shortcode => ':$code:';
}

/// Emoji Unicode z tabeli `package:rc_core/emoji.dart`.
final class UnicodeEmojiGlyph extends EmojiGlyph {
  const UnicodeEmojiGlyph(this.emoji, {this._code});

  final Emoji emoji;
  final String? _code;

  String get char => emoji.char;

  /// Kod, pod którym katalog daje ten znak: zwykle `emoji.code`, a gdy ten kod zajmuje własne
  /// emoji serwera, kolejny kod znaku (np. `satisfied` dla 😆 przy własnym `laughing`).
  @override
  String get code => _code ?? emoji.code;

  @override
  bool operator ==(Object other) =>
      other is UnicodeEmojiGlyph && other.emoji.char == emoji.char;

  @override
  int get hashCode => emoji.char.hashCode;

  @override
  String toString() => 'UnicodeEmojiGlyph(${emoji.char})';
}

/// Własne emoji serwera z adresem obrazka (bez tokenu; obraz przez `AccountMedia.customEmoji`).
final class CustomEmojiGlyph extends EmojiGlyph {
  const CustomEmojiGlyph(this.emoji, this.url, {this._code});

  final CustomEmoji emoji;
  final Uri url;
  final String? _code;

  /// Kod, pod którym emoji znaleziono (nazwa albo alias).
  @override
  String get code => _code ?? emoji.name;

  @override
  bool operator ==(Object other) =>
      other is CustomEmojiGlyph &&
      other.emoji == emoji &&
      other.url == url &&
      other.code == code;

  @override
  int get hashCode => Object.hash(emoji, url, code);

  @override
  String toString() => 'CustomEmojiGlyph(:$code:)';
}

/// Wszystkie emoji dostępne na koncie: Unicode i własne serwera, z ostatnio używanymi.
///
/// Niezmienny obraz; nowy powstaje przy zmianie listy własnych emoji albo ostatnio używanych
/// (`EmojiCatalogCubit`). Własne emoji serwera ma pierwszeństwo przed Unicode przy tym samym
/// kodzie, jak w oryginale (web nadpisuje wpis `emoji.list`, mobile najpierw pyta o własne).
@immutable
final class EmojiCatalog {
  EmojiCatalog({
    List<CustomEmoji> custom = const [],
    List<String> recent = const [],
    this._imageUrl,
  }) : custom = List<CustomEmoji>.unmodifiable(
         <CustomEmoji>[...custom]..sort((a, b) => a.name.compareTo(b.name)),
       ),
       recentCodes = List<String>.unmodifiable(recent),
       _customByCode = {
         for (final emoji in custom)
           for (final code in emoji.codes) code: emoji,
       };

  /// Katalog bez konta: same emoji Unicode.
  static final unicodeOnly = EmojiCatalog();

  /// Najwięcej zapamiętanych ostatnio używanych.
  static const maxRecent = 30;

  /// Własne emoji serwera według nazwy.
  final List<CustomEmoji> custom;

  /// Ostatnio używane kody (bez dwukropków), od najnowszego.
  final List<String> recentCodes;

  /// Adres obrazka własnego emoji (`ServerMediaUrls.customEmoji`); bez niego własne emoji
  /// są pomijane.
  final Uri Function(CustomEmoji emoji)? _imageUrl;
  final Map<String, CustomEmoji> _customByCode;

  static final _colons = RegExp(r'^:+|:+$');

  static String _bare(String code) => code.trim().replaceAll(_colons, '');

  /// Czy [code] wskazuje na własne emoji serwera (a nie na znak Unicode).
  bool _shadowed(String code) =>
      _imageUrl != null && _customByCode.containsKey(code);

  /// Kod, pod którym [emoji] jest dostępne: pierwszy jego kod, który nie należy do własnego
  /// emoji serwera i w tabeli wskazuje na ten znak. Null, gdy wszystkie są zajęte.
  String? _unicodeCode(Emoji emoji) {
    for (final code in emoji.codes) {
      if (!_shadowed(code) && EmojiTable.byCode(code)?.char == emoji.char) {
        return code;
      }
    }
    return null;
  }

  UnicodeEmojiGlyph? _unicodeGlyph(Emoji emoji) {
    final code = _unicodeCode(emoji);
    return code == null ? null : UnicodeEmojiGlyph(emoji, code: code);
  }

  /// Emoji dla kodu (z dwukropkami albo bez); null, gdy nieznany. Własne emoji serwera ma
  /// pierwszeństwo; jego alias daje obrazek emoji, na które wskazuje. Dla każdego glifu z katalogu
  /// `resolve(glyph.code) == glyph`.
  EmojiGlyph? resolve(String code) {
    final bare = _bare(code);
    if (bare.isEmpty) return null;
    final custom = _customGlyph(bare);
    if (custom != null) return custom;
    final emoji = EmojiTable.byCode(bare);
    return emoji == null ? null : _unicodeGlyph(emoji);
  }

  CustomEmojiGlyph? _customGlyph(String code) {
    final emoji = _customByCode[code];
    final url = _imageUrl;
    if (emoji == null || url == null) return null;
    return CustomEmojiGlyph(emoji, url(emoji), code: code);
  }

  /// Znak Unicode dla kodu, gdy kod nie należy do własnego emoji serwera.
  String? charOf(String code) => switch (resolve(code)) {
    UnicodeEmojiGlyph(:final char) => char,
    _ => null,
  };

  /// Kod (bez dwukropków) dla znaku emoji, np. 👍 → `thumbsup`; null dla innych znaków i dla
  /// znaku, którego wszystkie kody zajmują własne emoji serwera. Kod zajęty przez własne emoji
  /// jest pomijany (reakcja nim dałaby obrazek, a nie ten znak).
  String? codeOf(String char) {
    final emoji = EmojiTable.byChar(char);
    return emoji == null ? null : _unicodeCode(emoji);
  }

  /// Ostatnio używane, które nadal istnieją.
  late final List<EmojiGlyph> recent = List.unmodifiable([
    for (final code in recentCodes) ?resolve(code),
  ]);

  /// Własne emoji serwera jako glify (dla zakładki w wyborze emoji).
  late final List<CustomEmojiGlyph> customGlyphs = List.unmodifiable([
    for (final emoji in custom) ?_customGlyph(emoji.name),
  ]);

  /// Emoji, których kod pasuje do [query] (bez dwukropków, bez wielkości liter), a za nimi
  /// emoji Unicode, których nazwa z [names] pasuje do niego (bez wielkości liter i znaków
  /// diakrytycznych: „usmiech” znajduje „uśmiechnięta twarz”).
  ///
  /// Kolejność: kod równy zapytaniu, kod zaczynający się od niego, słowo kodu (po `_`)
  /// zaczynające się od niego, kod zawierający je; potem tak samo dla nazw (słowa po spacji,
  /// dywizie albo dwukropku). W każdej grupie najpierw ostatnio używane, potem własne serwera,
  /// potem Unicode. Każde emoji raz (pod najlepiej pasującym kodem albo nazwą).
  List<EmojiGlyph> search(
    String query, {
    int limit = 50,
    List<EmojiNameTable> names = const [],
  }) {
    final q = _bare(query).toLowerCase();
    if (q.isEmpty || limit <= 0) return const [];
    final recentRank = {for (final (i, code) in recentCodes.indexed) code: i};
    final found = <({int rank, int recent, int order, EmojiGlyph glyph})>[];

    // Glif (z adresem obrazka) powstaje tylko dla pasującego kodu.
    void consider(String code, EmojiGlyph? Function() build, int order) {
      final rank = _matchRank(code.toLowerCase(), q);
      if (rank == null) return;
      final glyph = build();
      if (glyph == null) return;
      final recent = recentRank[glyph.code] ?? recentCodes.length;
      found.add((rank: rank, recent: recent, order: order, glyph: glyph));
    }

    var order = 0;
    if (_imageUrl != null) {
      for (final emoji in custom) {
        for (final code in emoji.codes) {
          consider(code, () => _customGlyph(code), order++);
        }
      }
    }
    for (final emoji in EmojiTable.all) {
      UnicodeEmojiGlyph? glyph;
      for (final code in emoji.codes) {
        // Kod zajęty przez własne emoji serwera wskazuje na nie, a nie na Unicode.
        if (_shadowed(code)) continue;
        consider(code, () => glyph ??= _unicodeGlyph(emoji), 100000 + order++);
      }
    }
    final folded = foldEmojiQuery(q);
    for (final table in names) {
      for (final emoji in EmojiTable.all) {
        final name = table.foldedNameOf(emoji.char);
        final rank = name == null ? null : _nameRank(name, folded);
        if (rank == null) continue;
        final glyph = _unicodeGlyph(emoji);
        if (glyph == null) continue;
        final recent = recentRank[glyph.code] ?? recentCodes.length;
        found.add((
          rank: rank,
          recent: recent,
          order: 200000 + order++,
          glyph: glyph,
        ));
      }
    }
    found.sort((a, b) {
      final byRank = a.rank.compareTo(b.rank);
      if (byRank != 0) return byRank;
      if (a.recent != b.recent) return a.recent.compareTo(b.recent);
      return a.order.compareTo(b.order);
    });
    final result = <EmojiGlyph>[];
    final used = <Object>{};
    for (final item in found) {
      final glyph = item.glyph;
      final identity = switch (glyph) {
        UnicodeEmojiGlyph(:final emoji) => emoji.char,
        CustomEmojiGlyph(:final emoji) => emoji.id,
      };
      if (!used.add(identity)) continue;
      result.add(glyph);
      if (result.length >= limit) break;
    }
    return result;
  }

  static int? _matchRank(String code, String query) {
    if (code == query) return 0;
    if (code.startsWith(query)) return 1;
    if (code.contains('_$query')) return 2;
    if (code.contains(query)) return 3;
    return null;
  }

  static final _nameWord = RegExp(r'[\s:,\-]');

  /// Jak [_matchRank], ale dla nazwy (po [foldEmojiQuery]) i zawsze za kodami.
  static int? _nameRank(String name, String query) {
    if (name == query) return 4;
    if (name.startsWith(query)) return 5;
    final at = name.indexOf(query);
    if (at < 0) return null;
    for (var i = at; i >= 0; i = name.indexOf(query, i + 1)) {
      if (i > 0 && _nameWord.hasMatch(name[i - 1])) return 6;
    }
    return 7;
  }

  /// Katalog z [code] na początku ostatnio używanych.
  EmojiCatalog withUsed(String code) {
    final bare = _bare(code);
    if (bare.isEmpty) return this;
    return copyWith(
      recent: [
        bare,
        ...recentCodes.where((c) => c != bare),
      ].take(maxRecent).toList(),
    );
  }

  EmojiCatalog copyWith({List<CustomEmoji>? custom, List<String>? recent}) =>
      EmojiCatalog(
        custom: custom ?? this.custom,
        recent: recent ?? recentCodes,
        imageUrl: _imageUrl,
      );

  @override
  bool operator ==(Object other) =>
      other is EmojiCatalog &&
      listEquals(other.custom, custom) &&
      listEquals(other.recentCodes, recentCodes);

  @override
  int get hashCode =>
      Object.hash(Object.hashAll(custom), Object.hashAll(recentCodes));
}

/// Czy zmienił się wygląd emoji w treści: własne emoji serwera. Ostatnio używane zmieniają
/// się przy każdym użyciu emoji, a treść od nich nie zależy.
bool customEmojiChanged(EmojiCatalog previous, EmojiCatalog current) =>
    !listEquals(previous.custom, current.custom);
