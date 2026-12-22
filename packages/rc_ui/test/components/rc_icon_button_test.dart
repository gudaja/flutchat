import 'dart:ui' show Tristate;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import '../support/golden_matrix.dart';
import 'podstawy_support.dart';

// Ikony testowe w jednym miejscu.
const _search = RcIcons.magnifier;
const _threads = RcIcons.balloons;

Finder get _visual => find
    .descendant(of: find.byType(RcIconButton), matching: find.byType(Container))
    .first;

BoxDecoration _decoration(WidgetTester tester) =>
    tester.widget<Container>(_visual).decoration! as BoxDecoration;

Color _iconColor(WidgetTester tester) =>
    tester.widget<Icon>(find.byType(Icon)).color!;

void main() {
  group('wymiary (§3.1)', () {
    testWidgets('zwykły 28 z ikoną 20, mały 20 z ikoną 16', (tester) async {
      for (final (size, box, icon) in [
        (RcIconButtonSize.normal, 28.0, 20.0),
        (RcIconButtonSize.small, 20.0, 16.0),
      ]) {
        await tester.pumpWidget(
          rcApp(
            RcThemes.light(),
            RcIconButton(
              icon: _search,
              semanticLabel: 'x',
              onPressed: () {},
              size: size,
            ),
          ),
        );
        expect(tester.getSize(_visual), Size.square(box));
        expect(tester.getSize(find.byType(RcIconButton)), Size.square(box));
        expect(tester.getSize(find.byType(Icon)), Size.square(icon));
        expect(_decoration(tester).borderRadius, BorderRadius.circular(4));
      }
    });

    testWidgets('dotyk: wygląd 28, obszar trafienia 48', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        rcApp(
          RcThemes.light(metrics: RcMetrics.touch()),
          RcIconButton(
            icon: _search,
            semanticLabel: 'x',
            onPressed: () => taps++,
          ),
        ),
      );
      expect(tester.getSize(_visual), const Size.square(28));
      expect(tester.getSize(find.byType(RcIconButton)), const Size.square(48));
      await tester.tapAt(
        tester.getTopLeft(find.byType(RcIconButton)) + const Offset(3, 3),
      );
      expect(taps, 1);
    });

    testWidgets('skala 1,5 powiększa przycisk i ikonę', (tester) async {
      await tester.pumpWidget(
        rcApp(
          RcThemes.light(metrics: RcMetrics.desktop().scaled(1.5)),
          RcIconButton(icon: _search, semanticLabel: 'x', onPressed: () {}),
        ),
      );
      expect(tester.getSize(_visual), const Size.square(42));
      expect(tester.getSize(find.byType(Icon)), const Size.square(30));
    });
  });

  group('stany → tokeny', () {
    testWidgets('domyślny, hover, wciśnięty, fokus', (tester) async {
      useKeyboardFocusHighlight();
      final node = testFocusNode();
      await tester.pumpWidget(
        rcApp(
          RcThemes.dark(),
          RcIconButton(
            icon: _search,
            semanticLabel: 'x',
            onPressed: () {},
            focusNode: node,
          ),
        ),
      );
      final v = rcPaletteDark.secondary;
      expect(_decoration(tester).color, Colors.transparent);
      expect(_iconColor(tester), v.font);

      final mouse = await addMouse(tester);
      await mouse.moveTo(tester.getCenter(find.byType(RcIconButton)));
      await tester.pump();
      expect(_decoration(tester).color, v.backgroundHover);
      await mouse.down(tester.getCenter(find.byType(RcIconButton)));
      await tester.pump();
      expect(_decoration(tester).color, v.backgroundPress);
      await mouse.up();
      await mouse.moveTo(const Offset(600, 600));
      await tester.pump();
      expect(_decoration(tester).color, Colors.transparent);

      await focus(tester, node);
      final d = _decoration(tester);
      expect(d.color, Colors.transparent);
      expect((d.border! as Border).top.color, rcPaletteDark.strokeHighlight);
      // Pierścień 2 px na zewnątrz ramki, bez cienia pod przezroczystym tłem.
      expect(d.boxShadow, isNull);
      final ring =
          (tester.widget<Container>(_visual).foregroundDecoration!
                      as BoxDecoration)
                  .border!
              as Border;
      expect(ring.top.color, rcPaletteDark.shadowHighlight);
      expect(ring.top.width, 2);
      expect(ring.top.strokeAlign, BorderSide.strokeAlignOutside);
    });

    testWidgets('aktywny: tło backgroundPress i zaznaczenie w semantyce', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        rcApp(
          RcThemes.light(),
          RcIconButton(
            icon: _threads,
            semanticLabel: 'Wątki',
            onPressed: () {},
            active: true,
          ),
        ),
      );
      expect(
        _decoration(tester).color,
        rcPaletteLight.secondary.backgroundPress,
      );
      final data = tester
          .getSemantics(find.byType(RcIconButton))
          .getSemanticsData();
      expect(data.flagsCollection.isSelected, Tristate.isTrue);
      handle.dispose();
    });

    testWidgets('wyłączony: ikona fontDisabled, bez reakcji', (tester) async {
      await tester.pumpWidget(
        rcApp(
          RcThemes.light(),
          const RcIconButton(
            icon: _search,
            semanticLabel: 'x',
            onPressed: null,
          ),
        ),
      );
      expect(_iconColor(tester), rcPaletteLight.secondary.fontDisabled);
      final mouse = await addMouse(tester);
      await mouse.moveTo(tester.getCenter(find.byType(RcIconButton)));
      await tester.pump();
      expect(_decoration(tester).color, Colors.transparent);
    });

    testWidgets('w RcNavScope kolory z palety nawigacji', (tester) async {
      await tester.pumpWidget(
        rcApp(
          RcThemes.light(),
          RcIconButton(icon: _search, semanticLabel: 'x', onPressed: () {}),
          nav: true,
        ),
      );
      expect(_iconColor(tester), rcPaletteNav.secondary.font);
    });
  });

  group('zachowanie', () {
    testWidgets('dotknięcie i Enter wywołują onPressed', (tester) async {
      var taps = 0;
      final node = testFocusNode();
      await tester.pumpWidget(
        rcApp(
          RcThemes.light(),
          RcIconButton(
            icon: _search,
            semanticLabel: 'x',
            onPressed: () => taps++,
            focusNode: node,
          ),
        ),
      );
      await tester.tap(find.byType(RcIconButton));
      await focus(tester, node);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      expect(taps, 2);
    });

    testWidgets('badge: środek na prawym górnym rogu ikony', (tester) async {
      await tester.pumpWidget(
        rcApp(
          RcThemes.light(),
          Padding(
            padding: const EdgeInsets.all(20),
            child: RcIconButton(
              icon: _threads,
              semanticLabel: 'Wątki',
              onPressed: () {},
              badge: const RcBadge(label: '3'),
            ),
          ),
        ),
      );
      final icon = tester.getRect(find.byType(Icon));
      expect(tester.getCenter(find.byType(RcBadge)), icon.topRight);
      // Badge nie zmienia wymiarów przycisku.
      expect(tester.getSize(_visual), const Size.square(28));
    });

    testWidgets('badge w RTL: środek na lewym górnym rogu ikony', (
      tester,
    ) async {
      await tester.pumpWidget(
        rcApp(
          RcThemes.light(),
          Directionality(
            textDirection: TextDirection.rtl,
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: RcIconButton(
                icon: _threads,
                semanticLabel: 'Wątki',
                onPressed: () {},
                badge: const RcBadge(label: '3'),
              ),
            ),
          ),
        ),
      );
      final icon = tester.getRect(find.byType(Icon));
      expect(tester.getCenter(find.byType(RcBadge)), icon.topLeft);
    });

    testWidgets('semantyka: etykieta przycisku razem z badge', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        rcApp(
          RcThemes.light(),
          RcIconButton(
            icon: _threads,
            semanticLabel: 'Wątki',
            onPressed: () {},
            badge: const RcBadge(label: '3', semanticLabel: '3 nowe'),
          ),
        ),
      );
      final data = tester
          .getSemantics(find.byType(RcIconButton))
          .getSemanticsData();
      expect(data.label, 'Wątki\n3 nowe');
      expect(data.flagsCollection.isButton, isTrue);
      handle.dispose();
    });
  });

  canaryTest('RcIconButton', rcIconButtonGoldenRows);
}

/// Wiersze siatki golden przycisku ikony (też dla testu kanarka).
final rcIconButtonGoldenRows = [
  for (final size in RcIconButtonSize.values)
    GoldenRow(
      size.name,
      (s, node) => RcIconButton(
        icon: _search,
        semanticLabel: 'x',
        size: size,
        onPressed: s == GoldenState.disabled ? null : () {},
        focusNode: node,
      ),
    ),
  GoldenRow(
    'active',
    (s, node) => RcIconButton(
      icon: _threads,
      semanticLabel: 'x',
      active: true,
      onPressed: s == GoldenState.disabled ? null : () {},
      focusNode: node,
    ),
  ),
  for (final (name, badge) in [
    ('badge', const RcBadge(label: '12', variant: RcBadgeVariant.danger)),
    ('badge small', const RcBadge.small(variant: RcBadgeVariant.primary)),
  ])
    GoldenRow(
      name,
      (s, node) => RcIconButton(
        icon: _threads,
        semanticLabel: 'x',
        badge: badge,
        onPressed: s == GoldenState.disabled ? null : () {},
        focusNode: node,
      ),
    ),
];
