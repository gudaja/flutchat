import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show mapEquals;
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/src/theme/rc_theme_tokens.dart';

/// Motyw własny (THM-03): kopia motywu wbudowanego [base] ze zmienionymi kolorami [colors]
/// (tylko różnice; brakujące tokeny biorą wartość z motywu bazowego).
///
/// Plik motywu (JSON, UTF-8, najwyżej [rcThemeFileMaxBytes] bajtów):
///
/// ```json
/// {
///   "format": "flutchat-theme",
///   "version": 1,
///   "name": "Mój motyw",
///   "base": "dark",
///   "colors": {"surface-room": "#101820", "button-primary-background": "#1d74f5cc"}
/// }
/// ```
///
/// Kolory to `#RRGGBB` albo `#RRGGBBAA` (przezroczystość na końcu, jak w CSS). Plik
/// z zewnątrz jest niezaufany: nieznany token, zły kolor, zła nazwa albo nowsza wersja
/// formatu dają [RcThemeFileException] z rodzajem błędu.
@immutable
final class RcCustomTheme {
  const RcCustomTheme({
    required this.id,
    required this.name,
    required this.base,
    this.colors = const {},
  });

  /// Identyfikator na urządzeniu (nie trafia do pliku).
  final String id;
  final String name;

  /// Motyw wbudowany ([rcCustomThemeBases]).
  final String base;

  /// Zmienione tokeny ([rcThemeTokensByName]).
  final Map<String, Color> colors;

  RcCustomTheme copyWith({
    String? id,
    String? name,
    String? base,
    Map<String, Color>? colors,
  }) => RcCustomTheme(
    id: id ?? this.id,
    name: name ?? this.name,
    base: base ?? this.base,
    colors: colors ?? this.colors,
  );

  /// Zawartość pliku motywu (bez [id]); kolory w kolejności tokenów.
  Map<String, Object?> toJson() => {
    'format': rcThemeFileFormat,
    'version': rcThemeFileVersion,
    'name': name,
    'base': base,
    'colors': {
      for (final token in rcThemeTokens)
        if (colors[token.name] case final color?) token.name: rcColorHex(color),
    },
  };

  /// Plik motywu do eksportu.
  String encode() => const JsonEncoder.withIndent('  ').convert(toJson());

  /// Motyw z pliku [bytes]; [id] nadaje urządzenie. Rzuca [RcThemeFileException].
  static RcCustomTheme decode(Uint8List bytes, {required String id}) {
    if (bytes.length > rcThemeFileMaxBytes) {
      throw const RcThemeFileException(RcThemeFileError.tooLarge);
    }
    final String text;
    try {
      text = utf8.decode(bytes);
    } on FormatException {
      throw const RcThemeFileException(RcThemeFileError.notJson);
    }
    return decodeText(text, id: id);
  }

  /// Jak [decode], dla tekstu.
  static RcCustomTheme decodeText(String text, {required String id}) {
    if (text.length > rcThemeFileMaxBytes) {
      throw const RcThemeFileException(RcThemeFileError.tooLarge);
    }
    final Object? json;
    try {
      // Znacznik kolejności bajtów z edytorów w Windows.
      json = jsonDecode(text.startsWith('﻿') ? text.substring(1) : text);
    } on FormatException {
      throw const RcThemeFileException(RcThemeFileError.notJson);
    }
    return fromJson(json, id: id);
  }

  /// Motyw z zdekodowanego JSON-a [json]. Rzuca [RcThemeFileException].
  static RcCustomTheme fromJson(Object? json, {required String id}) {
    if (json is! Map<String, Object?> || json['format'] != rcThemeFileFormat) {
      throw const RcThemeFileException(RcThemeFileError.notTheme);
    }
    final version = json['version'];
    if (version is! int || version < 1) {
      throw const RcThemeFileException(RcThemeFileError.notTheme);
    }
    if (version > rcThemeFileVersion) {
      throw const RcThemeFileException(RcThemeFileError.newerVersion);
    }
    final name = switch (json['name']) {
      final String name => rcCleanThemeName(name),
      _ => '',
    };
    if (name.isEmpty || name.length > rcThemeNameMaxLength) {
      throw const RcThemeFileException(RcThemeFileError.badName);
    }
    final base = json['base'] ?? 'light';
    if (base is! String || !rcCustomThemeBases.contains(base)) {
      throw RcThemeFileException(RcThemeFileError.badBase, '$base');
    }
    final raw = json['colors'] ?? const <String, Object?>{};
    if (raw is! Map<String, Object?>) {
      throw const RcThemeFileException(RcThemeFileError.notTheme);
    }
    final colors = <String, Color>{};
    for (final MapEntry(:key, :value) in raw.entries) {
      if (!rcThemeTokensByName.containsKey(key)) {
        throw RcThemeFileException(RcThemeFileError.unknownToken, key);
      }
      final color = value is String ? rcParseColorHex(value) : null;
      if (color == null) {
        throw RcThemeFileException(RcThemeFileError.badColor, key);
      }
      colors[key] = color;
    }
    return RcCustomTheme(
      id: id,
      name: name,
      base: base,
      colors: Map.unmodifiable(colors),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is RcCustomTheme &&
      other.id == id &&
      other.name == name &&
      other.base == base &&
      mapEquals(other.colors, colors);

  @override
  int get hashCode => Object.hash(
    id,
    name,
    base,
    Object.hashAllUnordered(colors.entries.map((e) => (e.key, e.value))),
  );

  @override
  String toString() => 'RcCustomTheme($id, $name, $base, ${colors.length})';
}

/// Znacznik formatu pliku motywu.
const rcThemeFileFormat = 'flutchat-theme';

/// Bieżąca wersja formatu pliku motywu.
const rcThemeFileVersion = 1;

/// Największy plik motywu (pełny motyw ze wszystkimi tokenami ma około 6 KiB).
const rcThemeFileMaxBytes = 64 * 1024;

/// Najdłuższa nazwa motywu własnego.
const rcThemeNameMaxLength = 60;

/// Motywy wbudowane, które można skopiować.
const rcCustomThemeBases = ['light', 'dark', 'high-contrast', 'black'];

/// Rodzaj błędu pliku motywu.
enum RcThemeFileError {
  /// Plik większy niż [rcThemeFileMaxBytes].
  tooLarge,

  /// To nie jest tekst JSON.
  notJson,

  /// JSON bez znacznika formatu albo o złej budowie.
  notTheme,

  /// Plik z nowszej wersji aplikacji.
  newerVersion,

  /// Brak nazwy albo za długa.
  badName,

  /// Nieznany motyw bazowy (szczegół: wartość).
  badBase,

  /// Nieznany token (szczegół: nazwa).
  unknownToken,

  /// Zły kolor (szczegół: nazwa tokenu).
  badColor,
}

/// Błąd pliku motywu; [detail] wskazuje token albo wartość.
final class RcThemeFileException implements Exception {
  const RcThemeFileException(this.error, [this.detail]);

  final RcThemeFileError error;
  final String? detail;

  @override
  String toString() =>
      'RcThemeFileException(${error.name}${detail == null ? '' : ', $detail'})';
}

/// Nazwa bez znaków sterujących i odstępów na końcach.
String rcCleanThemeName(String name) =>
    name.replaceAll(RegExp(r'[\u0000-\u001F\u007F-\u009F]'), '').trim();

/// Kolor jako `#rrggbb` albo `#rrggbbaa`, gdy nie jest całkiem nieprzezroczysty.
String rcColorHex(Color color) {
  String hex(double v) =>
      (v * 255).round().clamp(0, 255).toRadixString(16).padLeft(2, '0');
  final rgb = '#${hex(color.r)}${hex(color.g)}${hex(color.b)}';
  return color.a >= 1 ? rgb : '$rgb${hex(color.a)}';
}

/// Kolor z `#rrggbb` albo `#rrggbbaa` (wielkość liter bez znaczenia); null: zły zapis.
Color? rcParseColorHex(String text) {
  final match = RegExp(r'^#([0-9a-fA-F]{6})([0-9a-fA-F]{2})?$')
      .firstMatch(text.trim());
  if (match == null) return null;
  final rgb = int.parse(match[1]!, radix: 16);
  final alpha = match[2] == null ? 0xFF : int.parse(match[2]!, radix: 16);
  return Color((alpha << 24) | rgb);
}
