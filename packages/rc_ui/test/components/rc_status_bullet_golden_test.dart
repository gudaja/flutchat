@Tags(['golden'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:rc_ui/rc_ui.dart';

import '../support/golden_matrix.dart';
import 'podstawy_support.dart';
import 'rc_status_bullet_test.dart' show rcStatusBulletGoldenRows;

void main() {
  // Kropka nie jest klikalna: profil dotykowy wygląda tak samo.
  goldenMatrixTests(
    'rc_status_bullet',
    rcStatusBulletGoldenRows,
    states: const [GoldenState.normal],
    profiles: const [RcInputProfile.desktop],
  );
}
