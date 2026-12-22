import 'package:flutter_test/flutter_test.dart';

import '../../../../test/architektura/bez_stalych.dart';

// Ta sama bramka co w pakiecie głównym, żeby `flutter test` w rc_ui też ją
// sprawdzał. Wzorce i próbki testuje test/architektura/bez_stalych_test.dart.
void main() {
  test('packages/rc_ui/lib bez kolorów i rozmiarów na sztywno', () {
    final result = scanDirs('../..', ['packages/rc_ui/lib']);
    expect(result.violations, isEmpty, reason: result.violations.join('\n'));
    expect(result.exceptions.length, lessThanOrEqualTo(maxExceptions));
  });
}
