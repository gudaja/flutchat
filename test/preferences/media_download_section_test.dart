import 'package:flutchat/src/settings/media_auto_download.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../login/entry_harness.dart';
import 'preferences_harness.dart';

/// Sekcja „Pobieranie multimediów” strony preferencji (MED-11).
void main() {
  late PreferencesDeps deps;

  Future<void> pumpPage(
    WidgetTester tester, {
    Size size = const Size(900, 900),
    double textScale = 1,
  }) async {
    deps = PreferencesDeps();
    await deps.start();
    setView(tester, size, textScale: textScale);
    await tester.pumpWidget(preferencesApp(deps));
    await tester.pumpAndSettle();
  }

  Future<void> tapVisible(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> choose(WidgetTester tester, String field, String option) async {
    await tapVisible(tester, find.bySemanticsLabel(RegExp('^$field:')));
    await tester.tap(find.text(option).last);
    await tester.pumpAndSettle();
  }

  MediaAutoDownloadSettings media() => deps.settings.state.mediaAutoDownload;

  testWidgets('tryb i limit trafiają do ustawień urządzenia', (tester) async {
    await pumpPage(tester);
    expect(find.text('Pobieraj automatycznie'), findsNothing);
    await tapVisible(tester, find.text('Pobieranie multimediów'));
    expect(find.text('Wi‑Fi i dane komórkowe'), findsOneWidget);
    expect(find.text('Bez limitu'), findsOneWidget);

    await choose(
      tester,
      'Pobieraj automatycznie',
      'Tylko Wi‑Fi i sieć przewodowa',
    );
    await choose(tester, 'Największy plik', '5 MB');

    const expected = MediaAutoDownloadSettings(
      mode: MediaAutoDownloadMode.unmetered,
      maxBytes: 5 * 1024 * 1024,
    );
    expect(media(), expected);
    expect(deps.store.read().mediaAutoDownload, expected);
    // Ustawienie urządzenia nie idzie na serwer.
    expect(deps.account.preferences.preferences.raw, isEmpty);

    await choose(tester, 'Największy plik', 'Bez limitu');
    expect(media().maxBytes, isNull);
  });

  testWidgets('przy „nigdy” limit jest nieaktywny', (tester) async {
    await pumpPage(tester);
    await tapVisible(tester, find.text('Pobieranie multimediów'));

    await choose(tester, 'Pobieraj automatycznie', 'Nigdy');

    expect(media().mode, MediaAutoDownloadMode.never);
    await tapVisible(
      tester,
      find.bySemanticsLabel(RegExp('^Największy plik:')),
    );
    expect(find.text('100 MB'), findsNothing, reason: 'menu się nie otwiera');
  });

  testWidgets('tekst ×2 na 320 px bez przepełnienia', (tester) async {
    await pumpPage(tester, size: const Size(320, 640), textScale: 2);
    await tapVisible(tester, find.text('Pobieranie multimediów'));
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -9000));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
