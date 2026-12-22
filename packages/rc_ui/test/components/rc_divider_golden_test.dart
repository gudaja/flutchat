@Tags(['golden'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:rc_ui/rc_ui.dart';

import '../support/golden_matrix.dart';
import 'podstawy_support.dart';
import 'rc_divider_test.dart' show rcDividerGoldenRows;

void main() {
  // Linia nie jest klikalna: profil dotykowy wygląda tak samo.
  goldenMatrixTests(
    'rc_divider',
    rcDividerGoldenRows,
    states: const [GoldenState.normal],
    profiles: const [RcInputProfile.desktop],
  );
}
