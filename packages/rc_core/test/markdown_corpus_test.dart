import 'dart:convert';
import 'dart:io';

import 'package:rc_core/md.dart';
import 'package:rc_core/src/md/markdown_parser.dart' show parseMarkdownDetailed;
import 'package:test/test.dart';

/// Korpus nagrany na serwerze testowym (Rocket.Chat 9.1.2) skryptem `tool/md_corpus.py`:
/// tekst, `msg` po zapisie (serwer domyka niedomknięty blok kodu), znacznik czasu i `md`.
///
/// `md_fuzz_regressions.json` to pary z losowego korpusu (`tool/md_fuzz.py`), które wykryły
/// błąd parsera; pole `found` mówi, jaki.
///
/// Serwer działa w strefie UTC, a czas bez strefy (`<t:10:00>`) liczy od bieżącej daty UTC,
/// dlatego parser dostaje `now` równe chwili wysłania i `localTimeIsUtc`.
void main() {
  final pairs = [
    for (final name in ['md_corpus.json', 'md_fuzz_regressions.json'])
      ...(jsonDecode(
        File('test/fixtures/$name').readAsStringSync(),
      ) as List<Object?>).cast<Map<String, Object?>>(),
  ];

  test('korpus ma co najmniej 300 par', () {
    expect(pairs.length, greaterThanOrEqualTo(300));
  });

  final mismatches = <String>[];
  // Teksty patologiczne, na których skończył się budżet kroków: parser oddaje je jako zwykły
  // tekst, a serwer (bez limitu) rozkłada dalej. To zamierzona różnica.
  final exhausted = <String>[];
  for (final pair in pairs) {
    final msg = pair['msg']! as String;
    final ts = DateTime.parse(pair['ts']! as String);
    final result = parseMarkdownDetailed(
      msg,
      // Opcje domyślne to ustawienia serwera testowego (i domyślne 9.1.2).
      now: () => ts,
      localTimeIsUtc: true,
    );
    if (!_deepEquals(result.md, pair['md'])) {
      (result.exhausted ? exhausted : mismatches).add(msg);
    }
  }

  test('parser daje to samo md co serwer', () {
    expect(mismatches.map(_short), isEmpty);
  });

  test('różnice tylko na tekstach patologicznych ponad budżetem', () {
    expect(exhausted.map(_short), ['${'*a' * 60}…']);
  });

  test('bloki z parsera i z md serwera są równe', () {
    for (final pair in pairs) {
      final msg = pair['msg']! as String;
      if (mismatches.contains(msg) || exhausted.contains(msg)) continue;
      final ts = DateTime.parse(pair['ts']! as String);
      expect(
        parseMd(
          markdownToMd(msg, now: () => ts, localTimeIsUtc: true),
          source: msg,
        ),
        parseMd(pair['md'] as List<Object?>?, source: msg),
        reason: msg,
      );
    }
  });
}

String _short(String text) =>
    text.length > 120 ? '${text.substring(0, 120)}…' : text;

bool _deepEquals(Object? a, Object? b) {
  if (a is Map && b is Map) {
    if (a.length != b.length) return false;
    for (final key in a.keys) {
      if (!b.containsKey(key) || !_deepEquals(a[key], b[key])) return false;
    }
    return true;
  }
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!_deepEquals(a[i], b[i])) return false;
    }
    return true;
  }
  if (a is num && b is num) return a == b;
  return a == b;
}
