@Tags(['golden'])
library;

import 'package:flutter_test/flutter_test.dart';

import 'podstawy_support.dart';
import 'rc_icon_button_test.dart' show rcIconButtonGoldenRows;

void main() {
  goldenMatrixTests('rc_icon_button', rcIconButtonGoldenRows);
}
