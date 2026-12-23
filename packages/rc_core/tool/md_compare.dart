// Porównuje md z parsera z md nagranym na serwerze (plik par z `tool/md_corpus.py record`).
//
//   dart run tool/md_compare.dart /tmp/pary.json [plik_różnic.json]
//
// Wypisuje liczbę zgodnych par i każdą różnicę (tekst, md serwera, md parsera). Kod wyjścia 1,
// gdy jest choć jedna różnica poza tekstami, na których skończył się budżet kroków.
import 'dart:convert';
import 'dart:io';

import 'package:rc_core/src/md/markdown_parser.dart' show parseMarkdownDetailed;

void main(List<String> args) {
  final pairs = (jsonDecode(File(args[0]).readAsStringSync()) as List<Object?>)
      .cast<Map<String, Object?>>();
  final diffs = <Map<String, Object?>>[];
  var exhausted = 0;
  for (final pair in pairs) {
    final msg = pair['msg']! as String;
    final ts = DateTime.parse(pair['ts']! as String);
    final result = parseMarkdownDetailed(
      msg,
      now: () => ts,
      localTimeIsUtc: true,
    );
    if (_deepEquals(result.md, pair['md'])) continue;
    if (result.exhausted) {
      exhausted++;
      continue;
    }
    diffs.add({'msg': msg, 'server': pair['md'], 'parser': result.md});
  }
  stdout.writeln(
    'par: ${pairs.length}, zgodnych: ${pairs.length - diffs.length - exhausted}, '
    'różnic: ${diffs.length}, ponad budżetem: $exhausted',
  );
  for (final d in diffs) {
    stdout
      ..writeln('---')
      ..writeln(jsonEncode(d['msg']))
      ..writeln('serwer: ${jsonEncode(d['server'])}')
      ..writeln('parser: ${jsonEncode(d['parser'])}');
  }
  if (args.length > 1) {
    File(args[1]).writeAsStringSync(jsonEncode(diffs));
  }
  exitCode = diffs.isEmpty ? 0 : 1;
}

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
