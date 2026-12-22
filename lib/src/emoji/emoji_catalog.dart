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
  const UnicodeEmojiGlyph(this.emoji);

  final Emoji emoji;

  String get char => emoji.char;

  @override
  String get code => emoji.code;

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

  static String _bare(String code) =>
      code.trim().replaceAll(RegExp(r'^:+|:+$'), '');

  /// Emoji dla kodu (z dwukropkami albo bez); null, gdy nieznany. Własne emoji serwera ma
  /// pierwszeństwo; jego alias daje obrazek emoji, na które wskazuje.
  EmojiGlyph? resolve(String code) {
    final bare = _bare(code);
    if (bare.isEmpty) return null;
    final custom = _customGlyph(bare);
    if (custom != null) return custom;
    final emoji = EmojiTable.byCode(bare);
    return emoji == null ? null : UnicodeEmojiGlyph(emoji);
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

  /// Kod (bez dwukropków) dla znaku emoji, np. 👍 → `thumbsup`; null dla innych znaków.
  String? codeOf(String char) => EmojiTable.byChar(char)?.code;

  /// Ostatnio używane, które nadal istnieją.
  List<EmojiGlyph> get recent => [
    for (final code in recentCodes) ?resolve(code),
  ];

  /// Własne emoji serwera jako glify (dla zakładki w wyborze emoji).
  List<CustomEmojiGlyph> get customGlyphs => [
    for (final emoji in custom) ?_customGlyph(emoji.name),
  ];

  /// Emoji, których kod pasuje do [query] (bez dwukropków, bez wielkości liter).
  ///
  /// Kolejność: kod równy zapytaniu, kod zaczynający się od niego, słowo kodu (po `_`)
  /// zaczynające się od niego, kod zawierający je. W każdej grupie najpierw ostatnio używane,
  /// potem własne serwera, potem Unicode. Każde emoji raz (pod najlepiej pasującym kodem).
  List<EmojiGlyph> search(String query, {int limit = 50}) {
    final q = _bare(query).toLowerCase();
    if (q.isEmpty || limit <= 0) return const [];
    final recentRank = {for (final (i, code) in recentCodes.indexed) code: i};
    final found = <({int rank, int order, EmojiGlyph glyph})>[];

    void consider(String code, EmojiGlyph Function() glyph, int order) {
      final rank = _matchRank(code.toLowerCase(), q);
      if (rank != null) found.add((rank: rank, order: order, glyph: glyph()));
    }

    var order = 0;
    for (final emoji in custom) {
      for (final code in emoji.codes) {
        final glyph = _customGlyph(code);
        if (glyph == null) continue;
        consider(code, () => glyph, order++);
      }
    }
    for (final emoji in EmojiTable.all) {
      for (final code in emoji.codes) {
        // Kod zajęty przez własne emoji serwera wskazuje na nie, a nie na Unicode.
        if (_customByCode.containsKey(code) && _imageUrl != null) continue;
        consider(code, () => UnicodeEmojiGlyph(emoji), 100000 + order++);
      }
    }
    found.sort((a, b) {
      final byRank = a.rank.compareTo(b.rank);
      if (byRank != 0) return byRank;
      final ra = recentRank[a.glyph.code] ?? recentCodes.length;
      final rb = recentRank[b.glyph.code] ?? recentCodes.length;
      if (ra != rb) return ra.compareTo(rb);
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
