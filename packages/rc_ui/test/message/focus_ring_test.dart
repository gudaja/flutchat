import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/md.dart';
import 'package:rc_ui/rc_ui.dart';

import 'golden_rows.dart';
import 'support.dart';

// Pierścień fokusu ma być obrysem na zewnątrz elementu. Cień BoxShadow
// z rozproszeniem wypełnia też wnętrze, a przezroczyste miejsca elementu
// (pasy wokół obrazu, przezroczysty przycisk, przerwy w zakrytym spoilerze)
// pokazywały wtedy kolor pierścienia.

const _key = ValueKey('obraz');

Future<void> _pump(WidgetTester tester, Widget child) async {
  useView(tester);
  FocusManager.instance.highlightStrategy =
      FocusHighlightStrategy.alwaysTraditional;
  addTearDown(
    () => FocusManager.instance.highlightStrategy =
        FocusHighlightStrategy.automatic,
  );
  await tester.pumpWidget(
    messageApp(
      RepaintBoundary(
        key: _key,
        child: Builder(
          builder: (context) =>
              ColoredBox(color: RcColors.of(context).surfaceRoom, child: child),
        ),
      ),
      width: 300,
    ),
  );
}

Future<void> _tab(WidgetTester tester, [int times = 1]) async {
  for (var i = 0; i < times; i++) {
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
  }
  await tester.pump();
}

void main() {
  const light = rcPaletteLight;

  testWidgets('podgląd linku: pas wokół obrazu bez koloru fokusu', (
    tester,
  ) async {
    await _pump(
      tester,
      Builder(
        builder: (context) => RcLinkPreviewCard(
          url: 'https://flutter.dev',
          title: 'Flutter',
          // Obraz 2:1 w polu 300×191 zostawia pas nad i pod obrazem.
          image: previewImage(RcColors.of(context)),
          onTap: () {},
        ),
      ),
    );
    await _tab(tester);
    final card = tester.getRect(find.byType(RcLinkPreviewCard));
    expect(
      await pixelAt(tester, find.byKey(_key), card.topCenter.translate(0, 8)),
      light.surfaceRoom,
    );
  });

  testWidgets('dzwonek wątku: przezroczyste tło bez koloru fokusu', (
    tester,
  ) async {
    await _pump(
      tester,
      RcThreadSummaryRow(
        openLabel: 'Zobacz wątek',
        onOpen: () {},
        repliesLabel: '3',
        onToggleFollow: () {},
        followLabel: 'obserwuj',
      ),
    );
    await _tab(tester, 2);
    final bell = tester.getRect(
      find
          .descendant(
            of: find.bySemanticsLabel('obserwuj'),
            matching: find.byType(Container),
          )
          .first,
    );
    expect(
      await pixelAt(tester, find.byKey(_key), bell.centerLeft.translate(2, 0)),
      light.surfaceRoom,
    );
  });

  testWidgets('zakryty spoiler blokowy: przerwy bez koloru fokusu', (
    tester,
  ) async {
    await _pump(
      tester,
      RcMessageBody(
        blocks: const [
          MdSpoilerBlock([
            MdParagraph([MdText('a')]),
          ]),
        ],
        options: testOptions(),
      ),
    );
    await _tab(tester);
    final body = tester.getRect(find.byType(RcMessageBody));
    // Za krótkim zamaskowanym tekstem, w środku wysokości linii.
    expect(
      await pixelAt(
        tester,
        find.byKey(_key),
        body.centerRight.translate(-8, 0),
      ),
      light.surfaceRoom,
    );
  });
}
