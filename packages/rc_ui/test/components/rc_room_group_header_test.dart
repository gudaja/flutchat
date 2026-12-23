import 'dart:ui' show Tristate;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import '../support/golden_matrix.dart';
import 'nav_support.dart';
import 'podstawy_support.dart';

Widget _app(Widget header, {double textScale = 1, double width = 280}) => rcApp(
  RcThemes.light(),
  SizedBox(width: width, child: header),
  textScale: textScale,
);

void main() {
  testWidgets('wymiary: wys. 30, padding 4/12, tekst c1 fontHint', (
    tester,
  ) async {
    await tester.pumpWidget(_app(const RcRoomGroupHeader(title: 'Kanały')));
    expect(tester.getSize(find.byType(RcRoomGroupHeader)).height, 30);
    final text = tester.getRect(find.text('Kanały'));
    final header = tester.getRect(find.byType(RcRoomGroupHeader));
    expect(text.left - header.left, 12);
    final style = tester.widget<Text>(find.text('Kanały')).style!;
    expect(style.fontSize, 12);
    expect(style.height! * style.fontSize!, 16);
    expect(style.color, rcPaletteNav.fontHint);
  });

  testWidgets('bez onToggle: sam nagłówek, bez strzałki', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(_app(const RcRoomGroupHeader(title: 'Kanały')));
    expect(find.byType(Icon), findsNothing);
    final data = tester.getSemantics(find.text('Kanały')).getSemanticsData();
    expect(data.flagsCollection.isHeader, isTrue);
    expect(data.flagsCollection.isButton, isFalse);
    handle.dispose();
  });

  testWidgets('zwijanie: strzałka, stan dla czytnika, klik i Enter', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final node = testFocusNode();
    var expanded = true;
    await tester.pumpWidget(
      StatefulBuilder(
        builder: (context, setState) => _app(
          RcRoomGroupHeader(
            title: 'Kanały',
            expanded: expanded,
            focusNode: node,
            onToggle: () => setState(() => expanded = !expanded),
          ),
        ),
      ),
    );
    expect(find.byIcon(RcIcons.chevronDown), findsOneWidget);
    // Nagłówek to osobny węzeł w przycisku: jeden węzeł z obiema rolami przeglądarka
    // pokazuje jako sam nagłówek, bez stanu rozwinięcia.
    final heading = tester.getSemantics(find.text('Kanały'));
    expect(
      heading,
      isSemantics(label: 'Kanały', isHeader: true, isButton: false),
    );
    var data = heading.parent!.getSemanticsData();
    expect(data.flagsCollection.isHeader, isFalse);
    expect(data.flagsCollection.isButton, isTrue);
    expect(data.flagsCollection.isExpanded, Tristate.isTrue);

    await tester.tap(find.byType(RcRoomGroupHeader));
    await tester.pump();
    expect(expanded, isFalse);
    expect(find.byIcon(RcDirectionalIcons.chevronRight), findsOneWidget);
    data = tester.getSemantics(find.text('Kanały')).parent!.getSemanticsData();
    expect(data.flagsCollection.isExpanded, Tristate.isFalse);

    await focus(tester, node);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(expanded, isTrue);
    handle.dispose();
  });

  testWidgets('hover: tło surfaceHover nawigacji', (tester) async {
    await tester.pumpWidget(
      _app(RcRoomGroupHeader(title: 'Kanały', onToggle: () {})),
    );
    final mouse = await addMouse(tester);
    await mouse.moveTo(tester.getCenter(find.byType(RcRoomGroupHeader)));
    await tester.pump();
    final box = tester.widget<Container>(
      find.descendant(
        of: find.byType(RcRoomGroupHeader),
        matching: find.byType(Container),
      ),
    );
    expect((box.decoration! as BoxDecoration).color, rcPaletteNav.surfaceHover);
  });

  for (final scale in [1.5, 2.0]) {
    testWidgets('tekst ×$scale w oknie 320: bez przepełnień', (tester) async {
      await tester.pumpWidget(
        _app(
          RcRoomGroupHeader(
            title: 'Rozmowy bezpośrednie z bardzo długą nazwą',
            onToggle: () {},
          ),
          textScale: scale,
          width: 320,
        ),
      );
      expect(tester.takeException(), isNull);
      expect(
        tester.getSize(find.byType(RcRoomGroupHeader)).height,
        greaterThanOrEqualTo(30),
      );
    });
  }

  canaryTest('RcRoomGroupHeader', rcRoomGroupHeaderGoldenRows);
}

/// Wiersze siatki golden nagłówka grupy (pas 180, żeby pięć stanów
/// zmieściło się w widoku testu).
final rcRoomGroupHeaderGoldenRows = [
  GoldenRow(
    'rozwinięty',
    (s, node) => navStrip(
      RcRoomGroupHeader(
        title: 'Kanały',
        focusNode: node,
        onToggle: s == GoldenState.disabled ? null : () {},
      ),
      width: 180,
    ),
  ),
  GoldenRow(
    'zwinięty',
    (s, node) => navStrip(
      RcRoomGroupHeader(
        title: 'Rozmowy bezpośrednie',
        expanded: false,
        focusNode: node,
        onToggle: s == GoldenState.disabled ? null : () {},
      ),
      width: 180,
    ),
  ),
];
