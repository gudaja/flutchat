@Tags(['golden'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:rc_ui/rc_ui.dart';

import '../support/golden_matrix.dart';
import 'podstawy_support.dart';
import 'rc_avatar_test.dart' show rcAvatarGoldenRows;

void main() {
  // Awatar nie jest klikalny: profil dotykowy wygląda tak samo.
  goldenMatrixTests(
    'rc_avatar',
    rcAvatarGoldenRows,
    states: const [GoldenState.normal],
    profiles: const [RcInputProfile.desktop],
  );
}
