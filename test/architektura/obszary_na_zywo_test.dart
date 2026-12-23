import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'obszary_na_zywo.dart';

/// Pliki, które równolegle zmienia inny zespół (historia na urządzeniu); `container: true`
/// dopisze ten zespół. Każdy nowy wpis wymaga powodu w komentarzu.
const liveRegionExceptions = {
  // Inny zespół zmienia te pliki (historia na urządzeniu).
  'lib/src/local_search/device_history_page.dart',
  // Inny zespół zmienia te pliki (historia na urządzeniu).
  'lib/src/local_search/device_history_rooms.dart',
};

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
    final found = scanLiveRegions(root, [
      'lib',
      'packages/rc_ui/lib',
    ], skip: liveRegionExceptions);
    expect(found, isEmpty, reason: found.join('\n'));
  });
}
