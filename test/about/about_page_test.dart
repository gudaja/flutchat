import 'package:flutchat/src/app/routes.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../kierunek/rtl_app_harness.dart';

void main() {
  setUpAll(() => registerFallbackValue(Uri()));
  setUp(
    () => PackageInfo.setMockInitialValues(
      appName: 'flutchat',
      packageName: 'io.github.gudaja.flutchat',
      version: '0.1.0',
      buildNumber: '7',
      buildSignature: '',
    ),
  );

  testWidgets('O programie: wersja, serwer, nieoficjalny klient, licencje', (
    tester,
  ) async {
    await pumpRtlApp(
      tester,
      direction: TextDirection.ltr,
      initialLocation: Routes.about,
    );
    expect(find.text('O programie'), findsWidgets);
    expect(find.text('flutchat 0.1.0 (7)'), findsOneWidget);
    expect(find.text(rtlFirma.baseUrl.toString()), findsOneWidget);
    expect(
      find.textContaining('Nieoficjalny klient Rocket.Chat'),
      findsOneWidget,
    );
    for (final name in ['Inter', 'Rocket.Chat Icons', 'emojibase', 'Roboto']) {
      expect(find.text(name), findsOneWidget);
    }

    // Treść licencji zasobu z pliku dołączonego do programu.
    final inter = find.bySemanticsLabel('Licencja: Inter');
    await tester.ensureVisible(inter);
    await tester.tap(inter);
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
    expect(find.text('Inter · OFL-1.1'), findsOneWidget);
    expect(find.textContaining('SIL OPEN FONT LICENSE'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Zamknij').last);
    await tester.pumpAndSettle();

    // Licencje pakietów z LicenseRegistry.
    await tester.ensureVisible(find.text('Licencje pakietów'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Licencje pakietów'));
    await tester.pumpAndSettle();
    expect(find.byType(LicensePage), findsOneWidget);
  });

  testWidgets('preferencje prowadzą do „O programie”', (tester) async {
    await pumpRtlApp(
      tester,
      direction: TextDirection.ltr,
      initialLocation: Routes.preferences,
    );
    final button = find.text('O programie');
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.text('flutchat 0.1.0 (7)'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
  });
}
