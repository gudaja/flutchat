import 'package:flutter_test/flutter_test.dart';

import '../../../../test/architektura/kierunek.dart';

// Ta sama bramka co w pakiecie głównym, żeby `flutter test` w rc_ui też ją
// sprawdzał. Wzorce i próbki testuje test/architektura/kierunek_test.dart.
void main() {
  test('packages/rc_ui/lib bez stron ekranu na sztywno (RTL)', () {
    final result = scanDirectionDirs('../..', ['packages/rc_ui/lib']);
    expect(result.violations, isEmpty, reason: result.violations.join('\n'));
    expect(result.exceptions.length, lessThanOrEqualTo(maxDirectionExceptions));
  });
}
