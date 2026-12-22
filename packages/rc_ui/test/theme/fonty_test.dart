import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('pubspec deklaruje Inter 400–800, pliki i licencja są w pakiecie', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    const files = {
      'Inter-Regular.ttf': null,
      'Inter-Medium.ttf': 500,
      'Inter-SemiBold.ttf': 600,
      'Inter-Bold.ttf': 700,
      'Inter-ExtraBold.ttf': 800,
    };
    for (final MapEntry(key: name, value: weight) in files.entries) {
      expect(File('fonts/$name').lengthSync(), greaterThan(100000));
      final entry = RegExp(
        '- asset: fonts/${RegExp.escape(name)}\n'
        '${weight == null ? '' : ' +weight: $weight\n'}',
      );
      expect(pubspec, contains(entry), reason: name);
    }
    expect(
      File('fonts/LICENSE-Inter.txt').readAsStringSync(),
      contains('SIL Open Font License, Version 1.1'),
    );
    final sums = File('fonts/SHA256SUMS').readAsLinesSync();
    expect(sums.map((l) => l.split('  ').last).toSet(), {
      ...files.keys,
      'LICENSE-Inter.txt',
    });
  });
}
