@Tags(['golden'])
library;

import 'package:flutter_test/flutter_test.dart';

import '../support/golden_matrix.dart';
import 'podstawy_support.dart';
import 'rc_room_header_test.dart' show rcRoomHeaderGoldenRows;

void main() {
  goldenMatrixTests(
    'rc_room_header',
    rcRoomHeaderGoldenRows,
    states: const [GoldenState.normal],
  );
}
