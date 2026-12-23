// Bramka „obszar na żywo z container” (A11Y, NAP-43): `Semantics(liveRegion: …)` musi mieć
// w tych samych argumentach `container: true`. Bez tego węzeł zlewa się z przodkiem: czytnik
// ogłasza cały ekran (z polem, nagłówkiem albo listą) albo nic, a ogłaszacz na Linuksie
// (RcLiveRegionAnnouncer) pomija obszar rozlany.
//
// Biblioteka bez zależności od Fluttera, używana przez testy w pakiecie głównym
// i w packages/rc_ui.
import 'dart:io';

import 'bez_stalych.dart';

/// Linie (od 1) wywołań `Semantics(` z `liveRegion:` innym niż `false` bez `container: true`
/// wśród własnych argumentów (argumenty zagnieżdżonych wywołań się nie liczą).
List<int> liveRegionsWithoutContainer(String src) {
  final code = stripCommentsAndStrings(src);
  final lines = <int>[];
  for (final m in RegExp(r'(?<![\w$.])Semantics\s*\(').allMatches(code)) {
    final args = balancedArgs(code, m.end - 1);
    if (args == null) continue;
    final own = withoutNested(args);
    final live = RegExp(r'\bliveRegion\s*:(?!\s*false\b)').hasMatch(own);
    final container = RegExp(r'\bcontainer\s*:\s*true\b').hasMatch(own);
    if (live && !container) {
      lines.add('\n'.allMatches(code.substring(0, m.start)).length + 1);
    }
  }
  return lines;
}

/// Naruszenia `ścieżka:linia` w plikach `.dart` katalogów [dirs] (względem [root]),
/// z pominięciem plików generowanych i plików z [skip].
List<String> scanLiveRegions(
  String root,
  List<String> dirs, {
  Set<String> skip = const {},
}) {
  final found = <String>[];
  for (final dir in dirs) {
    final d = Directory('$root/$dir');
    if (!d.existsSync()) continue;
    final files = d.listSync(recursive: true).whereType<File>().toList()
      ..sort((a, b) => a.path.compareTo(b.path));
    for (final f in files) {
      final rel = f.path.substring(root.length + 1);
      if (!rel.endsWith('.dart') || rel.endsWith('.g.dart')) continue;
      if (skip.contains(rel)) continue;
      for (final line in liveRegionsWithoutContainer(f.readAsStringSync())) {
        found.add('$rel:$line');
      }
    }
  }
  return found;
}
