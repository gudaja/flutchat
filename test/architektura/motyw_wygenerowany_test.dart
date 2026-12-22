import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../tool/gen_theme.dart';

// Odpowiednik `dart run tool/gen_theme.dart --check` uruchamiany przez bramkę.
void main() {
  test('kod palet jest aktualny względem tokens.json', () {
    final root = Directory.current.path;
    for (final MapEntry(key: path, value: content) in generateThemeFiles(
      root,
    ).entries) {
      final file = File('$root/$path');
      expect(file.existsSync(), isTrue, reason: '$path nie istnieje');
      expect(
        file.readAsStringSync() == content,
        isTrue,
        reason: '$path nieaktualny: dart run tool/gen_theme.dart',
      );
    }
  });

  test('nazwy pól RcColors to camelCase nazw palety', () {
    expect(fieldName('surface-room'), 'surfaceRoom');
    expect(
      fieldName('status-background-warning-2'),
      'statusBackgroundWarning2',
    );
    expect(fieldName('badge-background-level-4'), 'badgeLevel4');
    expect(fieldName('shadow-elevation-2x'), 'shadowElevation2x');
  });
}
