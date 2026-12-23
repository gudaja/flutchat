@Tags(['golden'])
library;

import 'package:flutter_test/flutter_test.dart';

import 'podstawy_support.dart';
import 'rc_server_bar_test.dart'
    show rcServerBarGoldenRows, rcServerBarGoldenStates;

void main() {
  goldenMatrixTests(
    'rc_server_bar',
    rcServerBarGoldenRows,
    states: rcServerBarGoldenStates,
  );
}
