@Tags(['golden'])
library;

import 'package:flutter_test/flutter_test.dart';

import 'podstawy_support.dart';
import 'rc_room_group_header_test.dart' show rcRoomGroupHeaderGoldenRows;

void main() {
  goldenMatrixTests('rc_room_group_header', rcRoomGroupHeaderGoldenRows);
}
