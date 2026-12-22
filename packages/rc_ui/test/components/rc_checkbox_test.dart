import 'dart:ui' show CheckedState, Tristate;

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

Finder get _box => find
    .descendant(of: find.byType(RcCheckbox), matching: find.byType(Container))
    .first;

BoxDecoration _decoration(WidgetTester tester) =>
    tester.widget<Container>(_box).decoration! as BoxDecoration;

class _Host extends StatefulWidget {
  const _Host({this.tristate = false, this.label, this.node});

  final bool tristate;
  final Widget? label;
  final FocusNode? node;

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  bool? value = false;

  @override
  Widget build(BuildContext context) => RcCheckbox(
    value: value,
    tristate: widget.tristate,
    label: widget.label,
    focusNode: widget.node,
    semanticLabel: widget.label == null ? 'Wyślij też do kanału' : null,
    onChanged: (v) => setState(() => value = v),
  );
}

bool? _value(WidgetTester tester) =>
    tester.widget<RcCheckbox>(find.byType(RcCheckbox)).value;

void main() {
  group('wymiary (§3.1)', () {
    testWidgets('20×20, promień 2, ramka 1 strokeDark', (tester) async {
      await tester.pumpWidget(_app(RcThemes.light(), const _Host()));
      expect(tester.getSize(_box), const Size(20, 20));
      final d = _decoration(tester);
      expect(d.borderRadius, BorderRadius.circular(2));
      final side = (d.border! as Border).top;
      expect(side.width, 1);
      expect(side.color, rcPaletteLight.strokeDark);
      expect(d.color, rcPaletteLight.surfaceLight);
    });

    testWidgets('dotyk: obszar trafienia 48', (tester) async {
      await tester.pumpWidget(
        _app(RcThemes.light(metrics: RcMetrics.touch()), const _Host()),
      );
      expect(tester.getSize(_box), const Size(20, 20));
      expect(tester.getSize(find.byType(RcCheckbox)), const Size(48, 48));
    });

    testWidgets('długa etykieta przy skali 1,5 zawija się bez przepełnienia', (
      tester,
    ) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(
        _app(
          RcThemes.light(),
          SizedBox(
            width: 150,
            child: _Host(
              label: Text(List.filled(6, 'Wyślij też do kanału').join(' ')),
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('zachowanie', () {
    testWidgets('dotknięcie, spacja i Enter przełączają', (tester) async {
      final node = FocusNode();
      addTearDown(node.dispose);
      await tester.pumpWidget(_app(RcThemes.light(), _Host(node: node)));
      await tester.tap(find.byType(RcCheckbox));
      await tester.pump();
      expect(_value(tester), isTrue);
      expect(_decoration(tester).color, rcPaletteLight.primary.background);
      expect(
        find.descendant(
          of: find.byType(RcCheckbox),
          matching: find.byType(CustomPaint),
        ),
        findsOneWidget,
      );
      node.requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();
      expect(_value(tester), isFalse);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(_value(tester), isTrue);
    });

    testWidgets('trzy stany: fałsz → prawda → pośredni → fałsz', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        _app(RcThemes.light(), const _Host(tristate: true)),
      );
      final seen = <bool?>[];
      for (var i = 0; i < 3; i++) {
        await tester.tap(find.byType(RcCheckbox));
        await tester.pump();
        seen.add(_value(tester));
        if (_value(tester) == null) {
          final data = tester
              .getSemantics(find.byType(RcCheckbox))
              .getSemanticsData();
          expect(data.flagsCollection.isChecked, CheckedState.mixed);
        }
      }
      expect(seen, [true, null, false]);
      handle.dispose();
    });

    testWidgets('kliknięcie etykiety przełącza, etykieta w semantyce', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        _app(RcThemes.light(), const _Host(label: Text('Wyślij też'))),
      );
      await tester.tap(find.text('Wyślij też'));
      await tester.pump();
      expect(_value(tester), isTrue);
      final data = tester
          .getSemantics(find.byType(RcCheckbox))
          .getSemanticsData();
      expect(data.label, 'Wyślij też');
      expect(data.flagsCollection.isChecked, CheckedState.isTrue);
      expect(data.flagsCollection.isEnabled, Tristate.isTrue);
      handle.dispose();
    });

    testWidgets('wyłączony: brak reakcji i kolory disabled', (tester) async {
      await tester.pumpWidget(
        _app(
          RcThemes.light(),
          const RcCheckbox(value: false, onChanged: null, semanticLabel: 'x'),
        ),
      );
      await tester.tap(find.byType(RcCheckbox), warnIfMissed: false);
      expect(_decoration(tester).color, rcPaletteLight.surfaceDisabled);
      expect(
        (_decoration(tester).border! as Border).top.color,
        rcPaletteLight.strokeLight,
      );
    });

    testWidgets('hover i fokus', (tester) async {
      final node = FocusNode();
      addTearDown(node.dispose);
      FocusManager.instance.highlightStrategy =
          FocusHighlightStrategy.alwaysTraditional;
      addTearDown(
        () => FocusManager.instance.highlightStrategy =
            FocusHighlightStrategy.automatic,
      );
      await tester.pumpWidget(_app(RcThemes.light(), _Host(node: node)));
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      await mouse.moveTo(tester.getCenter(_box));
      await tester.pump();
      expect(
        (_decoration(tester).border! as Border).top.color,
        rcPaletteLight.strokeExtraDark,
      );
      await mouse.moveTo(const Offset(700, 500));
      node.requestFocus();
      await tester.pump();
      await tester.pump();
      expect(
        _decoration(tester).boxShadow!.single.color,
        rcPaletteLight.shadowHighlight,
      );
      expect(
        (_decoration(tester).border! as Border).top.color,
        rcPaletteLight.strokeHighlight,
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
      rows: rcCheckboxGoldenRows,
    );
    final foreign = await foreignColors(tester, themeColors(canary));
    await cleanup();
    expect(foreign, isEmpty);
    final fixed = await colorsIgnoringTheme(
      tester,
      canary: canary,
      rows: rcCheckboxGoldenRows,
    );
    expect(fixed, isEmpty);
  });
}

/// Wiersze siatki golden pola wyboru (też dla testu kanarka).
final rcCheckboxGoldenRows = [
  for (final (label, value) in [
    ('zaznaczone', true),
    ('puste', false),
    ('pośrednie', null),
  ])
    GoldenRow(
      label,
      (s, node) => RcCheckbox(
        value: value,
        tristate: true,
        focusNode: node,
        semanticLabel: label,
        onChanged: s == GoldenState.disabled ? null : (_) {},
      ),
    ),
  GoldenRow(
    'z etykietą',
    (s, node) => RcCheckbox(
      value: false,
      focusNode: node,
      label: const Text('Wyślij też do kanału'),
      onChanged: s == GoldenState.disabled ? null : (_) {},
    ),
  ),
];
