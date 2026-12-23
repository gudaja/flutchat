import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'obszary_na_zywo.dart';

void main() {
  test('obszar na żywo bez container jest naruszeniem', () {
    const src = '''
Semantics(liveRegion: true, child: Text(a));
Semantics(
  liveRegion: error,
  label: x,
  child: Semantics(container: true, child: Text(b)),
);
Semantics(container: true, liveRegion: true, child: Text(c));
Semantics(liveRegion: false, child: Text(d));
Semantics(container: true, child: Semantics(liveRegion: true, child: e));
Semantics(liveRegion: true, container: heading, child: f);
// Semantics(liveRegion: true)
final s = 'Semantics(liveRegion: true)';
MergeSemantics(child: Text(g));
''';
    expect(liveRegionsWithoutContainer(src), [1, 2, 9, 10]);
  });

  test('lib/ i packages/rc_ui/lib/: obszary na żywo z container', () {
    final root = Directory.current.path;
    final found = scanLiveRegions(root, ['lib', 'packages/rc_ui/lib']);
    expect(found, isEmpty, reason: found.join('\n'));
  });
}
