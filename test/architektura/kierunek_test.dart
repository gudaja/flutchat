import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'kierunek.dart';

/// Oczekiwane naruszenia z komentarzy `// oczekiwane: a,b` w próbce.
Set<String> _expected(String src) => {
  for (final (i, line) in src.split('\n').indexed)
    for (final m in RegExp(r'oczekiwane: ([\w,-]+)').allMatches(line))
      for (final id in m.group(1)!.split(',')) '${i + 1}:$id',
};

void main() {
  const probki = 'test/architektura/probki';

  test('próbka z naruszeniami kierunku: każde wykryte, nic ponad to', () {
    final src = File('$probki/kierunek_naruszenia.dart.txt').readAsStringSync();
    final result = scanDirection('naruszenia', src);
    final noReason = src
        .split('\n')
        .indexWhere((l) => l.trim() == '// rc-kierunek-ok:');
    final expected = {..._expected(src), '${noReason + 1}:wyjatek-bez-powodu'};
    expect(
      result.violations.map((v) => '${v.line}:${v.rule.id}').toSet(),
      expected,
    );
    expect(expected.map((e) => e.split(':').last).toSet(), {
      for (final r in directionRules) r.id,
      'wyjatek-bez-powodu',
    }, reason: 'próbka ma przykład każdej reguły');
  });

  test('próbka dozwolona: symetryczne, kierunkowe i wyjątki z powodem', () {
    final src = File('$probki/kierunek_dozwolone.dart.txt').readAsStringSync();
    final result = scanDirection('dozwolone', src);
    expect(result.violations, isEmpty, reason: result.violations.join('\n'));
    expect(result.exceptions, hasLength(2));
  });

  test('komunikat: plik:linia: wzorzec → zamiennik', () {
    final r = scanDirection('lib/x.dart', 'final a = Alignment.centerLeft;\n');
    expect(
      r.violations.single.toString(),
      'lib/x.dart:1: Alignment.centerLeft / topRight / … → '
      'AlignmentDirectional.centerStart / topEnd / … [alignment]',
    );
  });

  test('lib/ i packages/rc_ui/lib/ bez stron na sztywno; mało wyjątków', () {
    final root = Directory.current.path;
    final result = scanDirectionDirs(root, ['lib', 'packages/rc_ui/lib']);
    expect(result.violations, isEmpty, reason: result.violations.join('\n'));
    expect(
      result.exceptions.length,
      lessThanOrEqualTo(maxDirectionExceptions),
      reason: 'wyjątki rc-kierunek-ok:\n${result.exceptions.join('\n')}',
    );
  });
}
