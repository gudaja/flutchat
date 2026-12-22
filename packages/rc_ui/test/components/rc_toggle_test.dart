import 'dart:ui' show SemanticsAction, Tristate;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import '../support/golden_matrix.dart';

Widget _app(RcThemeBundle theme, Widget child) => MaterialApp(
  theme: buildThemeData(theme),
  themeAnimationDuration: Duration.zero,
  home: Align(alignment: Alignment.topLeft, child: child),
);

/// Tor przełącznika (Container z dekoracją i paddingiem).
Finder get _track => find
    .descendant(of: find.byType(RcToggle), matching: find.byType(Container))
    .first;

Finder get _thumb => find
    .descendant(of: find.byType(RcToggle), matching: find.byType(Container))
    .last;

BoxDecoration _decoration(WidgetTester tester) =>
    tester.widget<Container>(_track).decoration! as BoxDecoration;

/// Przełącznik z własnym stanem, jak na ekranie.
class _Host extends StatefulWidget {
  const _Host({this.node});

  final FocusNode? node;

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  bool value = false;

  @override
  Widget build(BuildContext context) => RcToggle(
    value: value,
    focusNode: widget.node,
    semanticLabel: 'Prywatny',
    onChanged: (v) => setState(() => value = v),
  );
}

void main() {
  group('wymiary (§3.1)', () {
    testWidgets('tor 36×18, kółko 14 z odstępem 2', (tester) async {
      await tester.pumpWidget(_app(RcThemes.light(), const _Host()));
      expect(tester.getSize(_track), const Size(36, 18));
      expect(tester.getSize(_thumb), const Size(14, 14));
      expect(
        tester.getTopLeft(_thumb) - tester.getTopLeft(_track),
        const Offset(2, 2),
      );
      expect(tester.getSize(find.byType(RcToggle)), const Size(36, 18));

      await tester.tap(find.byType(RcToggle));
      await tester.pumpAndSettle();
      expect(
        tester.getTopLeft(_thumb) - tester.getTopLeft(_track),
        const Offset(20, 2),
      );
    });

    testWidgets('dotyk: obszar trafienia 48, wygląd bez zmian', (tester) async {
      await tester.pumpWidget(
        _app(RcThemes.light(metrics: RcMetrics.touch()), const _Host()),
      );
      expect(tester.getSize(_track), const Size(36, 18));
      expect(tester.getSize(find.byType(RcToggle)), const Size(48, 48));
      await tester.tapAt(
        tester.getTopLeft(find.byType(RcToggle)) + const Offset(2, 2),
      );
      await tester.pump();
      expect(tester.widget<RcToggle>(find.byType(RcToggle)).value, isTrue);
    });
  });

  group('zachowanie', () {
    testWidgets('dotknięcie, spacja i Enter przełączają', (tester) async {
      final node = FocusNode();
      addTearDown(node.dispose);
      await tester.pumpWidget(_app(RcThemes.light(), _Host(node: node)));
      bool value() => tester.widget<RcToggle>(find.byType(RcToggle)).value;
      await tester.tap(find.byType(RcToggle));
      await tester.pump();
      expect(value(), isTrue);
      node.requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();
      expect(value(), isFalse);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(value(), isTrue);
    });

    testWidgets('semantyka: przełącznik z etykietą i stanem', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(_app(RcThemes.light(), const _Host()));
      var data = tester.getSemantics(find.byType(RcToggle)).getSemanticsData();
      expect(data.label, 'Prywatny');
      expect(data.flagsCollection.isToggled, Tristate.isFalse);
      expect(data.hasAction(SemanticsAction.tap), isTrue);
      await tester.tap(find.byType(RcToggle));
      await tester.pump();
      data = tester.getSemantics(find.byType(RcToggle)).getSemanticsData();
      expect(data.flagsCollection.isToggled, Tristate.isTrue);
      handle.dispose();
    });

    testWidgets('wyłączony: brak reakcji i kolory disabled', (tester) async {
      await tester.pumpWidget(
        _app(RcThemes.light(), const RcToggle(value: true, onChanged: null)),
      );
      await tester.tap(find.byType(RcToggle), warnIfMissed: false);
      expect(
        _decoration(tester).color,
        rcPaletteLight.primary.backgroundDisabled,
      );
    });

    testWidgets('kolory: włączony, wyłączony, hover, fokus', (tester) async {
      final node = FocusNode();
      addTearDown(node.dispose);
      FocusManager.instance.highlightStrategy =
          FocusHighlightStrategy.alwaysTraditional;
      addTearDown(
        () => FocusManager.instance.highlightStrategy =
            FocusHighlightStrategy.automatic,
      );
      await tester.pumpWidget(_app(RcThemes.dark(), _Host(node: node)));
      const p = rcPaletteDark;
      expect(_decoration(tester).color, p.strokeDark);
      expect(
        (tester.widget<Container>(_thumb).decoration! as BoxDecoration).color,
        p.fontPureWhite,
      );
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      await mouse.moveTo(tester.getCenter(find.byType(RcToggle)));
      await tester.pump();
      expect(_decoration(tester).color, p.strokeExtraDark);
      await mouse.down(tester.getCenter(find.byType(RcToggle)));
      await mouse.up();
      await tester.pump();
      expect(_decoration(tester).color, p.primary.backgroundHover);
      await mouse.moveTo(const Offset(700, 500));
      await tester.pump();
      expect(_decoration(tester).color, p.primary.background);

      node.requestFocus();
      await tester.pump();
      await tester.pump();
      expect(_decoration(tester).boxShadow!.single.color, p.shadowHighlight);
    });

    testWidgets('bez animacji przy wyłączonych animacjach systemu', (
      tester,
    ) async {
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: _app(RcThemes.light(), const _Host()),
        ),
      );
      await tester.tap(find.byType(RcToggle));
      await tester.pump();
      expect(
        tester.getTopLeft(_thumb) - tester.getTopLeft(_track),
        const Offset(20, 2),
      );
    });
  });

  testWidgets('kanarek: na ekranie tylko kolory motywu (§2.10)', (
    tester,
  ) async {
    final canary = RcThemes.canary();
    final cleanup = await pumpGoldenMatrix(
      tester,
      theme: canary,
      rows: rcToggleGoldenRows,
    );
    final foreign = await foreignColors(tester, themeColors(canary));
    await cleanup();
    expect(foreign, isEmpty);
    final fixed = await colorsIgnoringTheme(
      tester,
      canary: canary,
      rows: rcToggleGoldenRows,
    );
    expect(fixed, isEmpty);
  });
}

/// Wiersze siatki golden przełącznika (też dla testu kanarka).
final rcToggleGoldenRows = [
  for (final value in [true, false])
    GoldenRow(
      value ? 'włączony' : 'wyłączony',
      (s, node) => RcToggle(
        value: value,
        focusNode: node,
        semanticLabel: 'Prywatny',
        onChanged: s == GoldenState.disabled ? null : (_) {},
      ),
    ),
];
