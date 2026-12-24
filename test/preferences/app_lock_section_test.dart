import 'package:flutchat/src/app/routes.dart';
import 'package:flutchat/src/app_lock/app_lock_controller.dart';
import 'package:flutchat/src/app_lock/lock_policy.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import '../app_lock/app_lock_gate_test.dart' show finish, lockWith, pin, settle;
import '../kierunek/rtl_app_harness.dart';

Future<void> _openSection(WidgetTester tester) async {
  final header = find.text('Blokada aplikacji');
  await tester.ensureVisible(header);
  await tester.pumpAndSettle();
  await tester.tap(header);
  await tester.pumpAndSettle();
}

Future<void> _tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// Pola okna (na stronie jest też pole szukania listy pokoi).
Finder get _modalFields =>
    find.descendant(of: find.byType(RcModal), matching: find.byType(TextField));

void main() {
  setUpAll(() => registerFallbackValue(Uri()));

  testWidgets('włączenie, czas, zmiana i wyłączenie kodu', (tester) async {
    final lock = await lockWith(tester, code: null);
    await pumpRtlApp(
      tester,
      direction: TextDirection.ltr,
      initialLocation: Routes.preferences,
      appLock: lock,
    );
    await _openSection(tester);
    expect(find.textContaining('Sam kod nie szyfruje danych'), findsOneWidget);
    expect(find.text('Zmień kod PIN'), findsNothing);

    await _tapVisible(tester, find.text('Blokada kodem PIN'));
    expect(find.text('Ustaw kod PIN'), findsOneWidget);
    final fields = _modalFields;
    await tester.enterText(fields.at(0), '1357');
    await tester.tap(find.text('Ustaw kod'));
    await tester.pumpAndSettle();
    expect(find.text('Kod PIN ma 6 cyfr.'), findsOneWidget);
    await tester.enterText(fields.at(0), '135790');
    await tester.enterText(fields.at(1), '135791');
    await tester.tap(find.text('Ustaw kod'));
    await tester.pumpAndSettle();
    expect(find.text('Kody się różnią.'), findsOneWidget);
    await tester.enterText(fields.at(1), '135790');
    await tester.tap(find.text('Ustaw kod'));
    await settle(tester, () => lock.enabled);
    expect(lock.enabled, isTrue);
    expect(lock.isLocked, isFalse);
    expect(find.text('Zmień kod PIN'), findsOneWidget);

    // Czas blokady: domyślnie 30 minut jak w oryginale.
    await _tapVisible(tester, find.text('Po 30 minutach w tle lub bez użycia'));
    await tester.tap(find.text('Po 5 minutach w tle lub bez użycia').last);
    await tester.pumpAndSettle();
    expect(lock.chosenTimeout, 300);

    // Wyłączenie wymaga obecnego kodu.
    await _tapVisible(tester, find.text('Blokada kodem PIN'));
    expect(find.text('Wyłączyć blokadę?'), findsOneWidget);
    await tester.enterText(_modalFields.last, '000000');
    await tester.tap(find.text('Wyłącz'));
    await settle(tester, () => find.text('Zły kod PIN.').evaluate().isNotEmpty);
    expect(find.text('Zły kod PIN.'), findsOneWidget);
    expect(lock.enabled, isTrue);
    await tester.enterText(_modalFields.last, '135790');
    await tester.tap(find.text('Wyłącz'));
    await settle(tester, () => !lock.enabled);
    expect(lock.enabled, isFalse);
    await finish(tester, lock);
  });

  testWidgets('blokady wymaganej przez serwer nie da się wyłączyć', (
    tester,
  ) async {
    final lock = await lockWith(tester, unlocked: true);
    await pumpRtlApp(
      tester,
      direction: TextDirection.ltr,
      initialLocation: Routes.preferences,
      appLock: lock,
      configure: (accounts) => accounts.settings = const ServerSettings({
        'Force_Screen_Lock': true,
        'Force_Screen_Lock_After': 300,
      }),
    );
    expect(lock.requirement, isA<LockRequirement>());
    expect(lock.requirement.forced, isTrue);
    await _openSection(tester);
    expect(
      find.text('Wymagana przez serwer, nie można jej wyłączyć.'),
      findsOneWidget,
    );
    await _tapVisible(tester, find.text('Blokada kodem PIN'));
    expect(find.text('Wyłączyć blokadę?'), findsNothing);
    expect(lock.enabled, isTrue);

    // Dłuższe czasy znikają, a wymóg serwera jest podpisany.
    await _tapVisible(
      tester,
      find.text('Po 5 minutach w tle lub bez użycia (wymóg serwera)'),
    );
    expect(find.text('Po 30 minutach w tle lub bez użycia'), findsNothing);
    expect(find.text('Po minucie w tle lub bez użycia'), findsOneWidget);
    await tester.tap(find.text('Po minucie w tle lub bez użycia'));
    await tester.pumpAndSettle();
    expect(lock.timeout, 60);
    expect(lock.status, AppLockStatus.unlocked);
    expect(pin, isNotEmpty);
    await finish(tester, lock);
  });
}
