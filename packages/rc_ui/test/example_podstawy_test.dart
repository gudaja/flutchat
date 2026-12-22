import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

// Przykład nie ma własnego pubspec, więc nie da się go zaimportować przez package:.
// ignore: avoid_relative_lib_imports
import '../example/lib/podstawy_strona.dart';
import 'components/podstawy_support.dart';
import 'support/golden_matrix.dart';

void main() {
  for (final id in [...RcThemes.ids, 'canary']) {
    for (final profile in RcInputProfile.values) {
      testWidgets('strona podstaw: $id, ${profile.name}, wąsko, tekst ×1,5', (
        tester,
      ) async {
        useFixedView(tester, size: const Size(320, 2400));
        await tester.pumpWidget(
          rcApp(
            RcThemes.byId(
              id,
              metrics: RcMetrics.forProfile(profile).scaled(1.5),
            )!,
            const SingleChildScrollView(child: PodstawyStrona()),
            textScale: 1.5,
          ),
        );
        expect(tester.takeException(), isNull);
        expect(find.byType(RcAvatar), findsWidgets);
      });
    }
  }

  testWidgets('przycisk panelu przełącza stan aktywny', (tester) async {
    useFixedView(tester);
    await tester.pumpWidget(
      rcApp(
        RcThemes.light(),
        const SingleChildScrollView(child: PodstawyStrona()),
      ),
    );
    RcIconButton panel() =>
        tester.widget<RcIconButton>(find.byType(RcIconButton).at(1));
    expect(panel().active, isFalse);
    await tester.tap(find.byType(RcIconButton).at(1));
    await tester.pump();
    expect(panel().active, isTrue);
  });
}
