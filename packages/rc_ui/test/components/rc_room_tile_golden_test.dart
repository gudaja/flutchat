@Tags(['golden'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:rc_ui/rc_ui.dart';

import '../support/golden_matrix.dart';
import 'podstawy_support.dart';
import 'rc_room_tile_test.dart'
    show rcRoomTileGoldenRows, rcRoomTileGoldenStates;

void main() {
  // Jeden plik na gęstość: wszystkie trzy w jednej siatce nie mieszczą się
  // w widoku testu w profilu dotykowym.
  for (final density in RcRoomTileDensity.values) {
    goldenMatrixTests(
      'rc_room_tile/${density.name}',
      rcRoomTileGoldenRows(density),
      states: rcRoomTileGoldenStates,
    );
  }

  // §4.2: wiersz także przy uiScale 1,5.
  for (final id in ['light', 'dark']) {
    testWidgets('RcRoomTile: skala 1,5, $id', (tester) async {
      await expectGoldenMatrix(
        tester,
        component: 'rc_room_tile/skala_1_5',
        theme: RcThemes.byId(id, metrics: RcMetrics.desktop().scaled(1.5))!,
        rows: [
          for (final density in RcRoomTileDensity.values)
            rcRoomTileGoldenRows(density)[1],
        ],
        states: const [GoldenState.normal],
      );
    });
  }
}
