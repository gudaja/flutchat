import 'package:flutchat/src/media/location_preference.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../login/entry_harness.dart';
import 'preferences_harness.dart';

/// Sekcja „Wysyłanie zdjęć i filmów”: usuwanie położenia (NAP-51).
void main() {
  late PreferencesDeps deps;

  Future<void> pumpPage(WidgetTester tester, {bool? stored}) async {
    StripLocationPreference.instance.forget();
    deps = PreferencesDeps();
    await deps.start();
    if (stored != null) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(StripLocationPreference.key, stored);
    }
    setView(tester, const Size(900, 900));
    await tester.pumpWidget(preferencesApp(deps));
    await tester.pumpAndSettle();
    final title = find.text('Wysyłanie zdjęć i filmów');
    await tester.ensureVisible(title);
    await tester.pumpAndSettle();
    await tester.tap(title);
    await tester.pumpAndSettle();
  }

  bool toggle(WidgetTester tester) => tester
      .widget<RcToggle>(
        find.descendant(
          of: find
              .ancestor(
                of: find.text('Usuwaj położenie ze zdjęć i filmów'),
                matching: find.byType(Row),
              )
              .first,
          matching: find.byType(RcToggle),
        ),
      )
      .value;

  testWidgets(
    'domyślnie włączone, z opisem; wyłączenie zapisuje się na urządzeniu',
    (tester) async {
      await pumpPage(tester);
      expect(find.textContaining('Działa od następnego pliku'), findsOneWidget);
      expect(toggle(tester), isTrue);
      expect(await StripLocationPreference.instance.read(), isTrue);

      await tester.tap(find.text('Usuwaj położenie ze zdjęć i filmów'));
      await tester.pumpAndSettle();
      expect(toggle(tester), isFalse);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool(StripLocationPreference.key), isFalse);
      expect(await StripLocationPreference.instance.read(), isFalse);
      // Ustawienie urządzenia nie idzie na serwer.
      expect(deps.account.preferences.preferences.raw, isEmpty);
    },
  );

  testWidgets('zapisane wyłączenie widać po otwarciu', (tester) async {
    await pumpPage(tester, stored: false);
    expect(toggle(tester), isFalse);
  });
}
