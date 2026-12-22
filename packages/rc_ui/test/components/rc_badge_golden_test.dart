@Tags(['golden'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:rc_ui/rc_ui.dart';

import '../support/golden_matrix.dart';
import 'podstawy_support.dart';
import 'rc_badge_test.dart' show rcBadgeGoldenRows;

void main() {
  // Badge nie jest klikalny: profil dotykowy wygląda tak samo.
  goldenMatrixTests(
    'rc_badge',
    rcBadgeGoldenRows,
    states: const [GoldenState.normal],
    profiles: const [RcInputProfile.desktop],
  );
}
