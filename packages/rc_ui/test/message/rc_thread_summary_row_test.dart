import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import '../support/golden_matrix.dart';
import 'golden_rows.dart';
import 'support.dart';

Widget _app(Widget child, {double width = 600}) => MaterialApp(
  theme: buildThemeData(RcThemes.light()),
  themeAnimationDuration: Duration.zero,
  home: Align(
    alignment: Alignment.topLeft,
    child: SizedBox(width: width, child: child),
  ),
);

void main() {
  const light = rcPaletteLight;

  testWidgets('otwarcie wątku, dzwonek i awatary z buildera', (tester) async {
    final handle = tester.ensureSemantics();
    final events = <String>[];
    await tester.pumpWidget(
      _app(
        RcThreadSummaryRow(
          openLabel: 'Zobacz wątek',
          onOpen: () => events.add('otwórz'),
          repliesLabel: '3 odpowiedzi, 21:39',
          following: true,
          onToggleFollow: () => events.add('dzwonek'),
          followLabel: 'Przestań obserwować',
          avatarsBuilder: (_) => const Text('awatary'),
        ),
      ),
    );
    expect(find.text('awatary'), findsOneWidget);
    expect(find.text('3 odpowiedzi, 21:39'), findsOneWidget);
    // Przycisk 28 (RcButton secondary, mały).
    expect(
      tester
          .getSize(
            find
                .descendant(
                  of: find.byType(RcButton),
                  matching: find.byType(Container),
                )
                .first,
          )
          .height,
      28,
    );
    await tester.tap(find.text('Zobacz wątek'));
    await tester.tap(find.bySemanticsLabel('Przestań obserwować'));
    expect(
      tester.getSemantics(find.bySemanticsLabel('Przestań obserwować')),
      matchesSemantics(
        label: 'Przestań obserwować',
        isButton: true,
        hasEnabledState: true,
        isEnabled: true,
        hasToggledState: true,
        isToggled: true,
        hasTapAction: true,
        hasFocusAction: true,
        isFocusable: true,
      ),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(events, ['otwórz', 'dzwonek', 'dzwonek']);
    handle.dispose();
  });

  testWidgets('kropka nieprzeczytanych w kolorze rodzaju, z etykietą', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    for (final (unread, color) in [
      (RcThreadUnread.mention, light.badgeLevel4),
      (RcThreadUnread.group, light.badgeLevel3),
      (RcThreadUnread.other, light.badgeLevel2),
    ]) {
      await tester.pumpWidget(
        _app(
          RcThreadSummaryRow(
            openLabel: 'o',
            onOpen: () {},
            repliesLabel: 'r',
            unread: unread,
            unreadLabel: 'nowe',
          ),
        ),
      );
      final dot = tester.widget<DecoratedBox>(
        find.descendant(
          of: find.bySemanticsLabel('nowe'),
          matching: find.byType(DecoratedBox),
        ),
      );
      expect((dot.decoration as BoxDecoration).color, color, reason: '$unread');
    }
    await tester.pumpWidget(
      _app(
        RcThreadSummaryRow(openLabel: 'o', onOpen: () {}, repliesLabel: 'r'),
      ),
    );
    expect(find.bySemanticsLabel('nowe'), findsNothing);
    handle.dispose();
  });

  testWidgets('wąsko i z tekstem ×1,5: zawija bez przepełnienia', (
    tester,
  ) async {
    useView(tester, textScale: 1.5);
    await tester.pumpWidget(
      _app(
        RcThreadSummaryRow(
          openLabel: 'Zobacz cały wątek z odpowiedziami',
          onOpen: () {},
          repliesLabel: '${'bardzo długi opis ' * 10}21:39',
          onToggleFollow: () {},
          followLabel: 'obserwuj',
          unread: RcThreadUnread.mention,
          avatarsBuilder: (_) => const SizedBox(width: 60, height: 20),
        ),
        width: 180,
      ),
    );
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(RcThreadSummaryRow)).width, 180);
  });

  testWidgets('kanarek: na ekranie tylko kolory motywu (§2.10)', (
    tester,
  ) async {
    final canary = RcThemes.canary();
    final cleanup = await pumpGoldenMatrix(
      tester,
      theme: canary,
      rows: threadSummaryGoldenRows,
    );
    final foreign = await foreignColors(tester, themeColors(canary));
    await cleanup();
    expect(foreign, isEmpty);
    expect(
      await colorsIgnoringTheme(
        tester,
        canary: canary,
        rows: threadSummaryGoldenRows,
      ),
      isEmpty,
    );
  });
}
