import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

Map<String, Object?> _arb(String locale) =>
    jsonDecode(File('lib/l10n/app_$locale.arb').readAsStringSync())
        as Map<String, Object?>;

Set<String> _messages(Map<String, Object?> arb) =>
    arb.keys.where((key) => !key.startsWith('@')).toSet();

final _placeholder = RegExp(r'\{(\w+)[,}]');

void main() {
  final pl = _arb('pl');
  final en = _arb('en');

  test('polski i angielski mają te same klucze', () {
    expect(_messages(en), _messages(pl));
  });

  test('tłumaczenia używają tych samych parametrów', () {
    for (final key in _messages(pl)) {
      Set<String> params(Map<String, Object?> arb) => {
        for (final match in _placeholder.allMatches(arb[key]! as String))
          match.group(1)!,
      };
      expect(params(en), params(pl), reason: key);
    }
  });

  test('żaden tekst nie jest pusty', () {
    for (final arb in [pl, en]) {
      for (final key in _messages(arb)) {
        expect((arb[key]! as String).trim(), isNotEmpty, reason: key);
      }
    }
  });
}
