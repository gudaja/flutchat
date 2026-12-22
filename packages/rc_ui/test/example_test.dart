import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

// Przykład nie ma własnego pubspec, więc nie da się go zaimportować przez package:.
// ignore: avoid_relative_lib_imports
import '../example/lib/main.dart';
import 'support/golden_matrix.dart';

void main() {
  testWidgets('przeglądarka przełącza motyw, profil i skalę', (tester) async {
    useFixedView(tester, size: const Size(1400, 1000));
    await tester.pumpWidget(const RcGalleryApp());
    await tester.pumpAndSettle();

    RcColors content() => RcColors.of(tester.element(find.text('RcButton')));
    RcMetrics metrics() => RcMetrics.of(tester.element(find.text('RcButton')));

    expect(content(), rcPaletteLight);
    // Pasek ustawień leży w RcNavScope: ma paletę nawigacji.
    expect(RcColors.of(tester.element(find.text('rc_ui'))), rcPaletteNav);

    await tester.tap(find.text('dark'));
    await tester.pumpAndSettle();
    expect(content(), rcPaletteDark);

    await tester.tap(find.text('black'));
    await tester.pumpAndSettle();
    expect(content(), rcPaletteBlack);
    expect(RcColors.of(tester.element(find.text('rc_ui'))), rcPaletteBlack);

    await tester.tap(find.text('touch'));
    await tester.pumpAndSettle();
    expect(metrics().isTouch, isTrue);

    await tester.tap(find.text('×1.5'));
    await tester.pumpAndSettle();
    expect(metrics().scale, 1.5);
    expect(
      tester
          .getSize(
            find
                .ancestor(
                  of: find.text('success').first,
                  matching: find.byType(Container),
                )
                .first,
          )
          .height,
      60,
    );
  });
}
