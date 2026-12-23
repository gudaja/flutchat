import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

Future<void> _pump(WidgetTester tester, {required bool still}) =>
    tester.pumpWidget(
      MediaQuery(
        data: MediaQueryData(disableAnimations: still),
        child: MaterialApp(
          theme: buildThemeData(RcThemes.light()),
          home: const Scaffold(
            body: Center(child: RcLoadingIndicator(label: 'Wczytywanie…')),
          ),
        ),
      ),
    );

void main() {
  testWidgets('obraca się i ma etykietę dla czytnika (A11Y-01)', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await _pump(tester, still: false);

    expect(find.bySemanticsLabel('Wczytywanie…'), findsOneWidget);
    final indicator = tester.widget<CircularProgressIndicator>(
      find.byType(CircularProgressIndicator),
    );
    expect(indicator.value, isNull);
    expect(tester.binding.hasScheduledFrame, isTrue);
    semantics.dispose();
  });

  testWidgets('przy ograniczeniu ruchu stoi: bez obrotu i bez klatek', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await _pump(tester, still: true);

    expect(find.bySemanticsLabel('Wczytywanie…'), findsOneWidget);
    final indicator = tester.widget<CircularProgressIndicator>(
      find.byType(CircularProgressIndicator),
    );
    expect(indicator.value, RcLoadingIndicator.stillArc);
    // Nic nie zostaje do narysowania: pumpAndSettle kończy się od razu.
    expect(await tester.pumpAndSettle(), 1);
    // Postęp nie jest czytany jako „75%”.
    expect(
      tester.getSemantics(find.byType(RcLoadingIndicator)),
      matchesSemantics(label: 'Wczytywanie…'),
    );
    semantics.dispose();
  });
}
