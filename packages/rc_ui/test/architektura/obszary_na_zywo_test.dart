import 'package:flutter_test/flutter_test.dart';

import '../../../../test/architektura/obszary_na_zywo.dart';

// Ta sama bramka co w pakiecie głównym, żeby `flutter test` w rc_ui też ją
// sprawdzał. Wzorzec testuje test/architektura/obszary_na_zywo_test.dart.
void main() {
  test('packages/rc_ui/lib: obszary na żywo z container', () {
    final found = scanLiveRegions('../..', ['packages/rc_ui/lib']);
    expect(found, isEmpty, reason: found.join('\n'));
  });
}
