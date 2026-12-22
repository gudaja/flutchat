import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import 'support.dart';

/// Kolor piksela (x, y) w obrazie [boundary].
Future<Color> _pixel(
  WidgetTester tester,
  RenderRepaintBoundary boundary,
  int x,
  int y,
) async => (await tester.runAsync(() async {
  final image = await boundary.toImage();
  final data = (await image.toByteData())!;
  final i = (y * image.width + x) * 4;
  final color = Color.fromARGB(
    data.getUint8(i + 3),
    data.getUint8(i),
    data.getUint8(i + 1),
    data.getUint8(i + 2),
  );
  image.dispose();
  return color;
}))!;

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
      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(key),
      );
      final colors = RcColors.of(tester.element(find.byType(RcQuote)));
      final left = await _pixel(tester, boundary, 0, 20);
      final right = await _pixel(tester, boundary, 199, 20);
      final (start, end) = direction == TextDirection.ltr
          ? (left, right)
          : (right, left);
      expect(start, colors.strokeMedium);
      expect(end, colors.strokeExtraLight);
    });
  }
}
