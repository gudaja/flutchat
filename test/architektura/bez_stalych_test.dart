import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'bez_stalych.dart';

/// Oczekiwane naruszenia z komentarzy `// oczekiwane: a,b` w próbce.
Set<String> _expected(String src) => {
  for (final (i, line) in src.split('\n').indexed)
    for (final m in RegExp(r'oczekiwane: ([\w,-]+)').allMatches(line))
      for (final id in m.group(1)!.split(',')) '${i + 1}:$id',
};

void main() {
  const probki = 'test/architektura/probki';

  test('próbka z naruszeniami: każde wykryte, nic ponad to', () {
    final src = File('$probki/naruszenia.dart.txt').readAsStringSync();
    final result = scanSource('naruszenia', src);
    final lastLine = src
        .split('\n')
        .indexWhere((l) => l.trim().endsWith('// rc-token-ok:'));
    final expected = {
      ..._expected(src),
      '${lastLine + 1}:wyjatek-bez-powodu',
      '${lastLine + 1}:textstyle',
    };
    expect(
      result.violations.map((v) => '${v.line}:${v.rule.id}').toSet(),
      expected,
    );
    expect(expected.length, greaterThan(20));
    expect(result.exceptions, isEmpty);
  });

  test('próbka dozwolona: komentarze, teksty i tokeny nie są naruszeniem', () {
    final src = File('$probki/dozwolone.dart.txt').readAsStringSync();
    final result = scanSource('dozwolone', src);
    expect(result.violations, isEmpty, reason: result.violations.join('\n'));
    expect(result.exceptions, hasLength(2));
  });

  test('komunikat: plik:linia: wzorzec → zamiennik', () {
    final r = scanSource('lib/x.dart', 'final c = Colors.red;\n');
    expect(
      r.violations.single.toString(),
      startsWith('lib/x.dart:1: Colors.… / CupertinoColors.… → RcColors.of'),
    );
  });

  test('usuwanie komentarzy i tekstów zachowuje linie', () {
    const src = "a // x\n/* y\n z */ b 'c\\'d' r'e\\' \"\"\"\nf\n\"\"\" g";
    final out = stripCommentsAndStrings(src);
    expect(out.split('\n'), hasLength(src.split('\n').length));
    // Zostaje tylko kod; przedrostek r surowego tekstu jest kodem.
    expect(out.replaceAll(RegExp(r'\s+'), ''), 'abrg');
  });

  test('zakres: bez motywu i plików generowanych', () {
    expect(isChecked('lib/main.dart'), isTrue);
    expect(
      isChecked('packages/rc_ui/lib/src/components/rc_button.dart'),
      isTrue,
    );
    expect(isChecked('packages/rc_ui/lib/src/theme/rc_metrics.dart'), isFalse);
    expect(isChecked('lib/x.g.dart'), isFalse);
    expect(isChecked('lib/README.md'), isFalse);
  });

  test('lib/ i packages/rc_ui/lib/ bez stałych; wyjątków najwyżej 10', () {
    final root = Directory.current.path;
    final result = scanDirs(root, ['lib', 'packages/rc_ui/lib']);
    expect(result.violations, isEmpty, reason: result.violations.join('\n'));
    expect(
      result.exceptions.length,
      lessThanOrEqualTo(maxExceptions),
      reason: 'wyjątki rc-token-ok:\n${result.exceptions.join('\n')}',
    );
  });
}
