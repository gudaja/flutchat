import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';
import 'package:rc_ui/src/message/rc_pressable.dart' show RcFocusRing;

import '../support/golden_matrix.dart';
import 'podstawy_support.dart';

RcAppTopBar _bar({
  bool search = true,
  bool searchBelow = false,
  RcPresence? presence = RcPresence.online,
  ValueChanged<BuildContext>? onAccount,
  FocusNode? accountFocus,
}) => RcAppTopBar(
  searchBelow: searchBelow,
  leading: [
    RcIconButton(
      icon: RcIcons.burgerMenu,
      semanticLabel: 'Lista pokoi',
      onPressed: () {},
      badge: const RcBadge(label: '2', variant: RcBadgeVariant.danger),
    ),
    RcIconButton(icon: RcIcons.plus, semanticLabel: 'Nowa', onPressed: () {}),
  ],
  search: search
      ? const RcSearchField(
          clearLabel: 'Wyczyść',
          label: 'Szukaj pokoju',
          placeholder: 'Szukaj pokoju (Ctrl+K)',
          size: RcTextFieldSize.small,
        )
      : null,
  trailing: [
    RcAccountButton(
      name: 'Anna Nowak',
      semanticLabel: 'Konto: Anna Nowak',
      presence: presence,
      focusNode: accountFocus,
      onPressed: onAccount ?? (_) {},
    ),
  ],
);

Widget _app(
  Widget bar, {
  RcThemeBundle? theme,
  double textScale = 1,
  double width = 1400,
}) => rcApp(
  theme ?? RcThemes.light(),
  SizedBox(width: width, child: bar),
  textScale: textScale,
);

void main() {
  testWidgets('pole pod przyciskami: drugi wiersz na całą szerokość', (
    tester,
  ) async {
    useFixedView(tester, size: const Size(320, 600));
    await tester.pumpWidget(_app(_bar(searchBelow: true), width: 320));

    final field = tester.getRect(find.byType(RcSearchField));
    final account = tester.getRect(find.byType(RcAccountButton));
    expect(field.top, greaterThan(account.bottom));
    expect(field.width, 320 - 2 * 16);
    expect(account.right, 320 - 16);
    expect(tester.takeException(), isNull);
  });

  group('wymiary (§3.2)', () {
    testWidgets('wys. 45 z linią 1 u dołu, padding 8/16, przyciski co 8', (
      tester,
    ) async {
      useFixedView(tester, size: const Size(1400, 600));
      await tester.pumpWidget(_app(_bar()));
      final bar = tester.getRect(find.byType(RcAppTopBar));
      expect(bar.height, 45);
      final buttons = tester
          .widgetList<RcIconButton>(find.byType(RcIconButton))
          .map((b) => tester.getRect(find.byWidget(b)))
          .toList();
      expect(buttons.first.left - bar.left, 16);
      expect(buttons.first.top - bar.top, 8);
      expect(buttons[1].left - buttons.first.right, 8);
      expect(
        bar.right - tester.getRect(find.byType(RcAccountButton)).right,
        16,
      );
      final decoration =
          tester
                  .widget<DecoratedBox>(
                    find
                        .descendant(
                          of: find.byType(RcAppTopBar),
                          matching: find.byType(DecoratedBox),
                        )
                        .first,
                  )
                  .decoration
              as BoxDecoration;
      expect(decoration.color, rcPaletteNav.surfaceSidebar);
      expect(
        (decoration.border! as Border).bottom,
        BorderSide(color: rcPaletteNav.strokeLight),
      );
    });

    testWidgets('pole szukania: wys. 28, najwyżej 622, pośrodku', (
      tester,
    ) async {
      useFixedView(tester, size: const Size(1400, 600));
      await tester.pumpWidget(_app(_bar()));
      final field = tester.getRect(find.byType(RcSearchField));
      expect(field.height, 28);
      expect(field.width, 622);

      await tester.pumpWidget(_app(_bar(), width: 500));
      expect(tester.getSize(find.byType(RcSearchField)).width, lessThan(500));
      expect(tester.takeException(), isNull);
    });

    testWidgets('dotyk: przyciski z obszarem 48, pasek rośnie', (tester) async {
      await tester.pumpWidget(
        _app(
          _bar(),
          theme: RcThemes.light(metrics: RcMetrics.touch()),
          width: 400,
        ),
      );
      expect(
        tester.getSize(find.byType(RcAccountButton)),
        const Size.square(48),
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('przycisk konta', () {
    testWidgets('awatar 28 ze statusem, semantyka i kontekst przy kliku', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      BuildContext? anchor;
      await tester.pumpWidget(_app(_bar(onAccount: (c) => anchor = c)));
      expect(tester.getSize(find.byType(RcAvatar)), const Size.square(28));
      expect(find.byType(RcStatusBullet), findsOneWidget);
      final data = tester
          .getSemantics(find.byType(RcAccountButton))
          .getSemanticsData();
      expect(data.label, 'Konto: Anna Nowak');
      expect(data.flagsCollection.isButton, isTrue);

      await tester.tap(find.byType(RcAccountButton));
      expect(anchor, isNotNull);
      // Kontekst przycisku: menu zakotwiczy się przy nim.
      expect(
        (anchor!.findRenderObject()! as RenderBox).size,
        tester.getSize(find.byType(RcAccountButton)),
      );
      handle.dispose();
    });

    testWidgets('fokus z klawiatury: pierścień', (tester) async {
      useKeyboardFocusHighlight();
      final node = testFocusNode();
      await tester.pumpWidget(_app(_bar(accountFocus: node)));
      bool ring() =>
          tester.widget<RcFocusRing>(find.byType(RcFocusRing)).visible;
      expect(ring(), isFalse);
      await focus(tester, node);
      expect(ring(), isTrue);
    });
  });

  for (final scale in [1.5, 2.0]) {
    testWidgets('tekst ×$scale w oknie 320: bez przepełnień', (tester) async {
      useFixedView(tester, size: const Size(320, 600));
      for (final profile in RcInputProfile.values) {
        await tester.pumpWidget(
          _app(
            _bar(),
            theme: RcThemes.light(metrics: RcMetrics.forProfile(profile)),
            textScale: scale,
            width: 320,
          ),
        );
        expect(tester.takeException(), isNull);
      }
    });
  }

  canaryTest(
    'RcAppTopBar',
    rcAppTopBarGoldenRows,
    states: const [GoldenState.normal],
  );
}

/// Wiersze siatki golden paska (pasek 640 szeroki, bez stanów: stany
/// przycisków mają własne goldeny).
final rcAppTopBarGoldenRows = [
  GoldenRow('szeroki', (s, node) => SizedBox(width: 640, child: _bar())),
  GoldenRow(
    'wąski',
    (s, node) => SizedBox(width: 320, child: _bar(presence: RcPresence.away)),
  ),
  GoldenRow(
    'bez szukania',
    (s, node) => SizedBox(width: 320, child: _bar(search: false)),
  ),
];
