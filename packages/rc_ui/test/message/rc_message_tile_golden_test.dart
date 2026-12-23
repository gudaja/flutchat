@Tags(['golden'])
library;

import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import '../components/podstawy_support.dart';
import '../support/golden_matrix.dart';
import 'tile_rows.dart';

const _interactive = [GoldenState.normal, GoldenState.hover, GoldenState.focus];

void main() {
  goldenMatrixTests('rc_message_tile', tileGoldenRows, states: _interactive);
  goldenMatrixTests(
    'rc_message_tile_stany',
    tileStateGoldenRows,
    states: _interactive,
  );
  goldenMatrixTests(
    'rc_system_message_tile',
    systemTileGoldenRows,
    states: const [GoldenState.normal, GoldenState.focus],
  );
  goldenMatrixTests(
    'rc_message_hover_toolbar',
    toolbarGoldenRows,
    states: const [GoldenState.normal, GoldenState.hover],
    profiles: const [RcInputProfile.desktop],
  );
  goldenMatrixTests(
    'rc_message_dividers',
    dividerGoldenRows,
    states: const [GoldenState.normal],
  );

  // Wycinki o wymiarach wzorców (docs/design/wzorce) do porównania kolorów
  // skryptem tool/design/porownaj_wzorzec.py.
  for (final id in ['light', 'dark']) {
    Future<void> crop(
      WidgetTester tester,
      String file,
      Size size,
      Widget child, {
      Offset? hover,
    }) async {
      useFixedView(tester);
      debugDisableShadows = false;
      addTearDown(() => debugDisableShadows = true);
      await tester.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: buildThemeData(RcThemes.byId(id)!),
          home: Align(
            alignment: Alignment.topLeft,
            child: Builder(
              builder: (context) => RepaintBoundary(
                key: const ValueKey('wzorzec'),
                child: SizedBox.fromSize(
                  size: size,
                  child: ColoredBox(
                    color: RcColors.of(context).surfaceRoom,
                    // Material daje styl tekstu jak w aplikacji.
                    child: Material(
                      type: MaterialType.transparency,
                      child: Overlay.wrap(child: child),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      if (hover != null) {
        final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
        await mouse.addPointer(location: hover);
        addTearDown(mouse.removePointer);
        await tester.pump();
      }
      await expectLater(
        find.byKey(const ValueKey('wzorzec')),
        matchesGoldenFile('../goldens/$file'),
      );
    }

    testWidgets('RcMessageTile: wycinek wiadomosc, $id', (tester) async {
      await crop(
        tester,
        'rc_message_tile/wzorzec_$id.png',
        const Size(1120, 52),
        testTile(roles: const []),
      );
    });

    testWidgets('RcMessageTile: wycinek wiadomosc-sekwencyjna, $id', (
      tester,
    ) async {
      await crop(
        tester,
        'rc_message_tile/wzorzec-sekwencyjna_$id.png',
        const Size(1120, 84),
        Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            testTile(text: 'Wiadomość historyczna 117'),
            testTile(sequential: true, text: 'Wiadomość historyczna 120'),
          ],
        ),
      );
    });

    testWidgets('RcMessageHoverToolbar: wycinek pasek-akcji, $id', (
      tester,
    ) async {
      // Wiersz w najechanym stanie od y = 31, pasek 24 wyżej i 20 od końca
      // wiersza, jak na wycinku 187×48.
      await crop(
        tester,
        'rc_message_hover_toolbar/wzorzec_$id.png',
        const Size(187, 48),
        Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              left: 196 - 400,
              top: 31,
              width: 400,
              child: testTile(roles: const []),
            ),
          ],
        ),
        hover: const Offset(100, 44),
      );
    });

    testWidgets('RcDayDivider: wycinek separator-dnia, $id', (tester) async {
      await crop(
        tester,
        'rc_message_dividers/wzorzec-dnia_$id.png',
        const Size(1120, 36),
        const RcDayDivider(label: 'December 22nd, 2026'),
      );
    });

    testWidgets('RcUnreadDivider: wycinek separator-nieprzeczytanych, $id', (
      tester,
    ) async {
      await crop(
        tester,
        'rc_message_dividers/wzorzec-nieprzeczytanych_$id.png',
        const Size(1120, 23),
        const Padding(
          padding: EdgeInsets.only(top: 3),
          child: RcUnreadDivider(label: 'unread messages'),
        ),
      );
    });
  }
}
