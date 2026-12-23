import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import 'podstawy_support.dart';

Future<void> _pump(
  WidgetTester tester,
  String? text, {
  double width = 400,
  double textScale = 1,
}) => tester.pumpWidget(
  rcApp(
    RcThemes.light(),
    SizedBox(
      width: width,
      child: RcTypingIndicator(text: text),
    ),
    textScale: textScale,
  ),
);

void main() {
  testWidgets('wysokość 20 z tekstem i bez', (tester) async {
    await _pump(tester, 'anna pisze…');
    expect(tester.getSize(find.byType(RcTypingIndicator)).height, 20);
    await _pump(tester, null);
    expect(tester.getSize(find.byType(RcTypingIndicator)).height, 20);
  });

  testWidgets('c1 w kolorze fontSecondaryInfo', (tester) async {
    await _pump(tester, 'anna pisze…');
    final text = tester.widget<Text>(find.text('anna pisze…'));
    expect(text.style!.fontSize, 12);
    expect(text.style!.color, rcPaletteLight.fontSecondaryInfo);
  });

  testWidgets('zmiana jest ogłaszana', (tester) async {
    final semantics = tester.ensureSemantics();
    await _pump(tester, 'anna pisze…');
    expect(
      tester.getSemantics(find.text('anna pisze…')),
      isSemantics(label: 'anna pisze…', isLiveRegion: true),
    );
    semantics.dispose();
  });

  for (final scale in [1.5, 2.0]) {
    testWidgets('skala $scale, szer. 320: jedna linia bez przepełnienia', (
      tester,
    ) async {
      final long = List.filled(10, 'anna, jan').join(', ');
      await _pump(tester, '$long piszą…', width: 320, textScale: scale);
      expect(tester.takeException(), isNull);
      final text = tester.widget<Text>(find.byType(Text));
      expect(text.maxLines, 1);
      expect(text.overflow, TextOverflow.ellipsis);
      expect(
        tester.getSize(find.byType(RcTypingIndicator)).height,
        greaterThan(20),
      );
    });
  }
}
