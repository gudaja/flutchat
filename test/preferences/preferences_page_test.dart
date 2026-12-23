import 'package:flutchat/src/storage/settings_store.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../login/entry_harness.dart';
import 'preferences_harness.dart';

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

  Finder section(String title) => find.bySemanticsLabel(title);

  UserPreferences server() => deps.account.preferences.preferences;

  testWidgets('sekcje: wygląd rozwinięty, reszta zwinięta i rozwija się', (
    tester,
  ) async {
    await pumpPage(tester);

    // Nagłówek z przyciskiem w środku (akordeon WAI-ARIA): przycisk ma nazwę sekcji
    // i stan rozwinięcia; jeden węzeł z obiema rolami przeglądarka pokazałaby jako
    // sam nagłówek, bez stanu rozwinięcia.
    expect(
      tester.getSemantics(section('Wygląd i dostępność')),
      isSemantics(
        label: 'Wygląd i dostępność',
        isHeader: false,
        isExpanded: true,
        isButton: true,
      ),
    );
    expect(
      tester.getSemantics(section('Wygląd i dostępność')).parent,
      isSemantics(label: '', isHeader: true, isButton: false),
    );
    expect(
      tester.getSemantics(section('Powiadomienia')),
      isSemantics(isHeader: false, isExpanded: false, isButton: true),
    );
    expect(
      tester.getSemantics(find.text('Preferencje')),
      isSemantics(label: 'Preferencje', isHeader: true),
    );
    expect(find.text('Powiadomienia na komputerze'), findsNothing);
    await tapVisible(tester, find.text('Powiadomienia'));
    expect(find.text('Powiadomienia na komputerze'), findsOneWidget);
    expect(
      tester.getSemantics(section('Powiadomienia')),
      isSemantics(isExpanded: true),
    );
  });

  testWidgets('motyw i czcionka: od razu na urządzeniu i na serwerze', (
    tester,
  ) async {
    await pumpPage(tester);

    await tester.tap(find.text('Czarny'));
    await tester.pumpAndSettle();
    expect(deps.settings.state.themeMode, AppThemeMode.black);
    expect(server().themeAppearance, 'dark');
    expect(
      tester.getSemantics(find.bySemanticsLabel('Czarny')),
      isSemantics(isChecked: true, isInMutuallyExclusiveGroup: true),
    );
    expect(
      tester.getSemantics(find.bySemanticsLabel('Jasny')),
      isSemantics(isChecked: false),
    );

    await choose(tester, 'Rozmiar czcionki', '112,5%');
    expect(deps.settings.state.fontScale, 1.125);
    expect(server()['fontSize'], '112.5%');
  });

  testWidgets('gęstość i sortowanie listy to preferencje konta', (
    tester,
  ) async {
    await pumpPage(tester);

    await choose(tester, 'Gęstość listy pokoi', 'Zwarta');
    expect(server().viewMode, SidebarViewMode.condensed);

    await tapVisible(tester, find.text('Lista pokoi'));
    await choose(tester, 'Sortuj według', 'Nazwy');
    expect(server().sortBy, RoomSortBy.alphabetical);
    await tapVisible(tester, find.text('Typy'));
    expect(server().groupByType, isFalse);
  });

  testWidgets('status: bez „zaraz wracam” czas bezczynności nieaktywny', (
    tester,
  ) async {
    await pumpPage(tester);
    await tapVisible(tester, find.text('Status'));
    Finder idle() => find.bySemanticsLabel(RegExp('^Czas bezczynności:'));
    expect(tester.getSemantics(idle()), isSemantics(isEnabled: true));

    await tapVisible(tester, find.text('Automatycznie „Zaraz wracam”'));
    expect(server().enableAutoAway, isFalse);
    expect(tester.getSemantics(idle()), isSemantics(isEnabled: false));
  });

  testWidgets('powiadomienia tego urządzenia: zgoda i ukrywanie treści', (
    tester,
  ) async {
    await pumpPage(tester);
    await tapVisible(tester, find.text('Powiadomienia'));

    await tapVisible(tester, find.text('Włącz powiadomienia'));
    expect(deps.platform.permissionRequests, 1);
    expect(find.text('Włącz powiadomienia'), findsNothing);

    await tapVisible(tester, find.text('Ukrywaj treść powiadomień'));
    expect(deps.notifications.settings.options.value.hideContent, isTrue);
    // Zasobnika nie ma (brak okna pulpitu), więc nie ma też jego opcji.
    expect(find.text('Zamykaj do zasobnika'), findsNothing);

    await choose(tester, 'Powiadomienia na komputerze', 'Wzmianki');
    expect(server().desktopNotifications, NotificationLevel.mentions);
  });

  testWidgets('język zmienia się od razu', (tester) async {
    await pumpPage(tester);
    await tapVisible(tester, find.text('Język'));
    await choose(tester, 'Język', 'English');
    expect(deps.settings.state.languageCode, 'en');
  });

  testWidgets('klawiatura: Tab do nagłówka sekcji, Enter rozwija, Tab do '
      'karty motywu, spacja wybiera', (tester) async {
    await pumpPage(tester);

    // Pierwszy Tab: nagłówek „Wygląd i dostępność”; Enter go zwija.
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.text('Rozmiar czcionki'), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();

    // Dalej karty motywów: systemowy, jasny, ciemny.
    for (var i = 0; i < 3; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pumpAndSettle();
    expect(deps.settings.state.themeMode, AppThemeMode.dark);
  });

  for (final scale in [1.5, 2.0]) {
    testWidgets('tekst ×$scale na 320 px: wszystkie sekcje bez przepełnienia', (
      tester,
    ) async {
      await pumpPage(tester, size: const Size(320, 640), textScale: scale);
      for (final title in [
        'Język',
        'Status',
        'Wiadomości',
        'Powiadomienia',
        'Dźwięk',
        'Lista pokoi',
      ]) {
        await tapVisible(tester, find.text(title));
      }
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -9000));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }
}
