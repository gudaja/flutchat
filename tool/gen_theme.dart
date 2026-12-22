// Generator palet motywów flutchat: docs/design/tokens.json -> Dart.
//
//   dart run tool/gen_theme.dart          zapisuje pliki
//   dart run tool/gen_theme.dart --check  tylko porównuje; kod 1 przy różnicy
//
// Uruchamiać z katalogu głównego repo. Specyfikacja: docs/design/wyglad-i-motywy.md
// (§2.1, §2.2, §2.4, WYG-01).
import 'dart:convert';
import 'dart:io';

const tokensPath = 'docs/design/tokens.json';
const mobileTokensPath = 'docs/design/tokens-mobile.json';
const colorsOut = 'packages/rc_ui/lib/src/theme/generated/rc_colors.g.dart';
const palettesOut = 'packages/rc_ui/lib/src/theme/generated/rc_palettes.g.dart';
const fieldsOut = 'packages/rc_ui/test/theme/generated/rc_colors_fields.g.dart';

const _header =
    '// GENEROWANE przez tool/gen_theme.dart z docs/design/tokens.json.\n'
    '// Nie edytować ręcznie; po zmianie tokenów: dart run tool/gen_theme.dart\n';

/// Kolejność kategorii jak w specyfikacji §2.2.
const _categories = [
  'surface-',
  'stroke-',
  'font-',
  'status-background-',
  'status-font-',
  'status-bullet-',
  'badge-',
  'shadow-',
];

/// Warianty przycisków: (pole Dart, nazwa w `raw.button`, nazwa w palecie CSS).
const buttonVariants = [
  ('primary', 'Primary', 'primary'),
  ('secondary', 'Secondary', 'secondary'),
  ('secondaryDanger', 'SecondaryDanger', 'secondary-danger'),
  ('danger', 'Danger', 'danger'),
  ('success', 'Success', 'success'),
];

/// Pola `RcButtonColors` i przyrostki kluczy `raw.button`.
const buttonStates = [
  ('background', 'Default'),
  ('backgroundHover', 'Hover'),
  ('backgroundPress', 'Press'),
  ('backgroundFocus', 'Focus'),
  ('backgroundKeyfocus', 'Keyfocus'),
  ('backgroundDisabled', 'Disabled'),
];

/// Tła motywu `black` brane z klienta mobilnego (tokens-mobile.json -> black).
const _blackSurfaces = [
  'surfaceLight',
  'surfaceTint',
  'surfaceRoom',
  'surfaceNeutral',
  'surfaceDisabled',
  'surfaceSelected',
];

Future<void> main(List<String> args) async {
  final check = args.contains('--check');
  final unknown = args.where((a) => a != '--check').toList();
  if (unknown.isNotEmpty) {
    stderr.writeln('gen_theme: nieznane argumenty: ${unknown.join(' ')}');
    exitCode = 2;
    return;
  }
  final root = Directory.current.path;
  if (!File('$root/$tokensPath').existsSync()) {
    stderr.writeln('gen_theme: uruchom z katalogu głównego repo ($tokensPath)');
    exitCode = 2;
    return;
  }
  final files = generateThemeFiles(root);
  final stale = <String>[];
  for (final MapEntry(key: path, value: content) in files.entries) {
    final file = File('$root/$path');
    final current = file.existsSync() ? file.readAsStringSync() : null;
    if (current == content) continue;
    stale.add(path);
    if (!check) {
      file.parent.createSync(recursive: true);
      file.writeAsStringSync(content);
    }
  }
  if (check && stale.isNotEmpty) {
    stderr.writeln(
      'gen_theme: nieaktualne pliki: ${stale.join(', ')}\n'
      'Uruchom: dart run tool/gen_theme.dart',
    );
    exitCode = 1;
    return;
  }
  stdout.writeln(
    check
        ? 'gen_theme: pliki aktualne'
        : 'gen_theme: zapisano ${stale.length} z ${files.length} plików',
  );
}

/// Ścieżka względna -> treść wszystkich generowanych plików.
Map<String, String> generateThemeFiles(String root) {
  final tokens = _readJson('$root/$tokensPath');
  final mobile = _readJson('$root/$mobileTokensPath');
  final themes = _map(tokens['themes']);

  final light = _palette(_map(themes['light']));
  final dark = _palette(_map(themes['dark']));
  final highContrast = _palette(_map(themes['high-contrast']));
  // Navbar i sidebar mają zawsze paletę dark (MainLayoutStyleTags.tsx);
  // tokens.json przechowuje ją osobno jako `sidebar.palette`.
  final nav = _palette({
    'palette': _map(tokens['sidebar'])['palette'],
    'raw': _map(themes['dark'])['raw'],
  });
  final black = _black(
    dark,
    _map(_map(_map(mobile['themes'])['black'])['colors']),
  );

  return {
    colorsOut: _colorsClass(light),
    palettesOut: _palettes([
      ('rcPaletteLight', 'Motyw jasny (`light`).', light),
      ('rcPaletteDark', 'Motyw ciemny (`dark`).', dark),
      (
        'rcPaletteHighContrast',
        'Wysoki kontrast (`high-contrast`).',
        highContrast,
      ),
      (
        'rcPaletteBlack',
        'Czarny (AMOLED): `dark` z tłami z klienta mobilnego (§2.4).',
        black,
      ),
      (
        'rcPaletteNav',
        'Nawigacja w motywach light, dark i high-contrast (paleta dark).',
        nav,
      ),
    ]),
    fieldsOut: _fieldsFile(light),
  };
}

/// Paleta jednego motywu: pola `RcColors` i warianty przycisków.
final class Palette {
  Palette(this.fields, this.buttons);

  /// Nazwa pola Dart -> (token, hex).
  final Map<String, (String, String)> fields;

  /// Nazwa wariantu -> nazwa pola `RcButtonColors` -> hex.
  final Map<String, Map<String, String>> buttons;
}

Palette _palette(Map<String, Object?> theme) {
  final palette = _map(theme['palette']);
  final raw = _map(_map(theme['raw'])['button']);

  final byCategory = {for (final c in _categories) c: <String>[]};
  for (final token in palette.keys) {
    if (token.startsWith('button-')) continue;
    final category = _categories.firstWhere(
      token.startsWith,
      orElse: () => throw StateError('token bez kategorii: $token'),
    );
    byCategory[category]!.add(token);
  }
  final fields = <String, (String, String)>{
    for (final tokens in byCategory.values)
      for (final token in tokens)
        fieldName(token): (token, _string(palette[token])),
  };
  if (fields.length != 65) {
    throw StateError('oczekiwano 65 pól RcColors, jest ${fields.length}');
  }

  // Kolory przycisków bierzemy z `raw.button`, nie z palety CSS: w getPalette.ts
  // `button-background-secondary-danger-disabled` ma przez pomyłkę wartość
  // z przycisku danger (tokens.json -> $meta.quirks). To jedyna świadoma
  // różnica względem CSS oryginału.
  final buttons = <String, Map<String, String>>{};
  for (final (field, rawName, _) in buttonVariants) {
    buttons[field] = {
      for (final (state, suffix) in buttonStates)
        state: _string(raw['background$rawName$suffix']),
      'font': _string(raw['fontOn$rawName']),
      // W źródle brakuje przedrostka `font` przy secondary-danger.
      'fontDisabled': _string(
        raw['fontOn${rawName}Disabled'] ?? raw['on${rawName}Disabled'],
      ),
    };
  }
  return Palette(fields, buttons);
}

Palette _black(Palette dark, Map<String, Object?> mobileBlack) {
  final fields = Map.of(dark.fields);
  void set(String field, String hex) =>
      fields[field] = (fields[field]!.$1, hex);
  for (final field in _blackSurfaces) {
    set(field, _string(mobileBlack[field]));
  }
  // W kliencie RN hover jest równy tłu (#000000), co na desktopie i web byłoby
  // niewidoczne; bierzemy surfaceDisabled tej samej palety (§2.4).
  set('surfaceHover', _string(mobileBlack['surfaceDisabled']));
  // Nawigacja w `black` też jest czarna (oszczędzanie energii na OLED).
  set('surfaceSidebar', _string(mobileBlack['surfaceRoom']));
  return Palette(fields, dark.buttons);
}

/// `surface-room` -> `surfaceRoom`; `badge-background-level-4` -> `badgeLevel4`.
String fieldName(String token) {
  final name = token.replaceFirst('badge-background-', 'badge-');
  final parts = name.split('-');
  return parts.first +
      parts.skip(1).map((p) => p[0].toUpperCase() + p.substring(1)).join();
}

String _colorsClass(Palette p) {
  final fields = p.fields.keys.toList();
  final buttons = buttonVariants.map((v) => v.$1).toList();
  final all = [...fields, ...buttons];
  final b = StringBuffer()
    ..write(_header)
    ..writeln("import 'package:material_ui/material_ui.dart';")
    ..writeln("import 'package:rc_ui/src/theme/rc_button_colors.dart';")
    ..writeln()
    ..writeln(
      '/// Kolory semantyczne motywu: 65 nazw palety fuselage w zapisie',
    )
    ..writeln('/// camelCase i 5 wariantów przycisków.')
    ..writeln('///')
    ..writeln('/// Widżety czytają je wyłącznie przez [RcColors.of].')
    ..writeln('@immutable')
    ..writeln('final class RcColors extends ThemeExtension<RcColors> {')
    ..writeln('  const RcColors({');
  for (final f in all) {
    b.writeln('    required this.$f,');
  }
  b
    ..writeln('  });')
    ..writeln()
    ..writeln('  /// Kolory z najbliższego [Theme].')
    ..writeln('  static RcColors of(BuildContext context) =>')
    ..writeln('      Theme.of(context).extension<RcColors>() ??')
    ..writeln(
      "      (throw FlutterError('Brak RcColors w motywie: użyj buildThemeData.'));",
    )
    ..writeln();
  for (final f in fields) {
    b
      ..writeln('  /// `${p.fields[f]!.$1}`')
      ..writeln('  final Color $f;');
  }
  for (final (field, _, css) in buttonVariants) {
    b
      ..writeln('  /// `button-*-$css`')
      ..writeln('  final RcButtonColors $field;');
  }
  b
    ..writeln()
    ..writeln('  @override')
    ..writeln('  RcColors copyWith({');
  for (final f in fields) {
    b.writeln('    Color? $f,');
  }
  for (final f in buttons) {
    b.writeln('    RcButtonColors? $f,');
  }
  b.writeln('  }) => RcColors(');
  for (final f in all) {
    b.writeln('    $f: $f ?? this.$f,');
  }
  b
    ..writeln('  );')
    ..writeln()
    ..writeln('  @override')
    ..writeln('  RcColors lerp(RcColors? other, double t) {')
    ..writeln('    if (other == null || identical(this, other)) return this;')
    ..writeln('    return RcColors(');
  for (final f in fields) {
    b.writeln('      $f: Color.lerp($f, other.$f, t)!,');
  }
  for (final f in buttons) {
    b.writeln('      $f: RcButtonColors.lerp($f, other.$f, t),');
  }
  b
    ..writeln('    );')
    ..writeln('  }')
    ..writeln()
    ..writeln('  @override')
    ..writeln('  bool operator ==(Object other) =>')
    ..writeln('      identical(this, other) ||')
    ..write('      other is RcColors');
  for (final f in all) {
    b.write(' &&\n          other.$f == $f');
  }
  b
    ..writeln(';')
    ..writeln()
    ..writeln('  @override')
    ..writeln('  int get hashCode => Object.hashAll([');
  for (final f in all) {
    b.writeln('    $f,');
  }
  b
    ..writeln('  ]);')
    ..writeln('}');
  return b.toString();
}

String _palettes(List<(String, String, Palette)> palettes) {
  final b = StringBuffer()
    ..write(_header)
    ..writeln("import 'package:material_ui/material_ui.dart';")
    ..writeln("import 'package:rc_ui/src/theme/generated/rc_colors.g.dart';")
    ..writeln("import 'package:rc_ui/src/theme/rc_button_colors.dart';");
  for (final (name, doc, p) in palettes) {
    b
      ..writeln()
      ..writeln('/// $doc')
      ..writeln('const $name = RcColors(');
    for (final MapEntry(key: f, value: (_, hex)) in p.fields.entries) {
      b.writeln('  $f: ${_color(hex)},');
    }
    for (final MapEntry(key: variant, value: states) in p.buttons.entries) {
      b.writeln('  $variant: RcButtonColors(');
      for (final MapEntry(key: state, value: hex) in states.entries) {
        b.writeln('    $state: ${_color(hex)},');
      }
      b.writeln('  ),');
    }
    b.writeln(');');
  }
  return b.toString();
}

String _fieldsFile(Palette p) {
  final b = StringBuffer()
    ..write(_header)
    ..writeln(
      '// Opis pól RcColors dla testów (copyWith, lerp, zgodność z tokenami).',
    )
    ..writeln("import 'package:material_ui/material_ui.dart';")
    ..writeln("import 'package:rc_ui/rc_ui.dart';")
    ..writeln()
    ..writeln('typedef RcColorField = ({')
    ..writeln('  String name,')
    ..writeln('  String token,')
    ..writeln('  Color Function(RcColors) get,')
    ..writeln('  RcColors Function(RcColors, Color) set,')
    ..writeln('});')
    ..writeln()
    ..writeln('typedef RcButtonVariant = ({')
    ..writeln('  String name,')
    ..writeln('  String raw,')
    ..writeln('  String css,')
    ..writeln('  RcButtonColors Function(RcColors) get,')
    ..writeln('  RcColors Function(RcColors, RcButtonColors) set,')
    ..writeln('});')
    ..writeln()
    ..writeln('final List<RcColorField> rcColorFields = [');
  for (final MapEntry(key: f, value: (token, _)) in p.fields.entries) {
    b.writeln(
      "  (name: '$f', token: '$token', get: (c) => c.$f, "
      'set: (c, v) => c.copyWith($f: v)),',
    );
  }
  b
    ..writeln('];')
    ..writeln()
    ..writeln('final List<RcButtonVariant> rcButtonVariants = [');
  for (final (f, raw, css) in buttonVariants) {
    b.writeln(
      "  (name: '$f', raw: '$raw', css: '$css', get: (c) => c.$f, "
      'set: (c, v) => c.copyWith($f: v)),',
    );
  }
  b.writeln('];');
  return b.toString();
}

/// `#rrggbb` albo `#rrggbbaa` -> `Color(0xAARRGGBB)`.
String _color(String hex) {
  final match = RegExp(r'^#([0-9a-f]{6})([0-9a-f]{2})?$').firstMatch(hex);
  if (match == null) throw FormatException('zły kolor: $hex');
  final alpha = match.group(2) ?? 'ff';
  return 'Color(0x${(alpha + match.group(1)!).toUpperCase()})';
}

Map<String, Object?> _readJson(String path) =>
    _map(jsonDecode(File(path).readAsStringSync()));

Map<String, Object?> _map(Object? value) => switch (value) {
  final Map<String, Object?> m => m,
  _ => throw FormatException('oczekiwano obiektu JSON, jest: $value'),
};

String _string(Object? value) => switch (value) {
  final String s => s,
  _ => throw FormatException('oczekiwano tekstu, jest: $value'),
};
