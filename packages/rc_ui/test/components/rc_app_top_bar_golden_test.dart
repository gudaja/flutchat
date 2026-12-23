@Tags(['golden'])
library;

import 'package:flutter_test/flutter_test.dart';

import '../support/golden_matrix.dart';
import 'podstawy_support.dart';
import 'rc_app_top_bar_test.dart' show rcAppTopBarGoldenRows;

void main() {
  goldenMatrixTests(
    'rc_app_top_bar',
    rcAppTopBarGoldenRows,
    states: const [GoldenState.normal],
  );
}
