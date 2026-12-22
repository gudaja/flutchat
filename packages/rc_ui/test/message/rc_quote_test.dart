import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import 'support.dart';

void main() {
  for (final direction in TextDirection.values) {
    testWidgets('wyróżniona krawędź cytatu jest po stronie początku tekstu: '
        '${direction.name}', (tester) async {
      useView(tester);
      const key = ValueKey('cytat');
      await tester.pumpWidget(
        messageApp(
          Directionality(
            textDirection: direction,
            child: const RepaintBoundary(
              key: key,
              child: RcQuote(child: SizedBox(height: 40)),
            ),
          ),
          width: 200,
        ),
      );
      final colors = RcColors.of(tester.element(find.byType(RcQuote)));
      final box = tester.getRect(find.byKey(key));
      final left = await pixelAt(
        tester,
        find.byKey(key),
        box.centerLeft + const Offset(0.5, 0),
      );
      final right = await pixelAt(
        tester,
        find.byKey(key),
        box.centerRight - const Offset(0.5, 0),
      );
      final (start, end) = direction == TextDirection.ltr
          ? (left, right)
          : (right, left);
      expect(start, colors.strokeMedium);
      expect(end, colors.strokeExtraLight);
    });
  }
}
