import 'package:flutchat/src/account_access/password_rules.dart';
import 'package:flutchat/src/e2ee/e2ee_cubit.dart';
import 'package:flutchat/src/e2ee/screens/e2ee_dialogs.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_e2ee/rc_e2ee.dart';

import '../login/entry_harness.dart';
import 'e2ee_fakes.dart';

/// Zmiana hasła szyfrowania z zasadami klienta web (`AccountSecurityPage` wymaga co najmniej
/// 30 znaków, małej i wielkiej litery, cyfry i znaku specjalnego).
void main() {
  late FakeE2eeCubit cubit;

  setUp(() => cubit = FakeE2eeCubit(const E2eeStatus(state: E2eState.ready)));
  tearDown(() => cubit.close());

  Future<void> open(WidgetTester tester) async {
    await tester.pumpWidget(
      testApp(
        Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: TextButton(
                onPressed: () => showChangeE2eePasswordDialog(context, cubit),
                child: const Text('otwórz'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('otwórz'));
    await tester.pumpAndSettle();
  }

  Future<void> submit(WidgetTester tester, String password) async {
    await tester.enterText(find.byType(TextField).at(0), password);
    await tester.enterText(find.byType(TextField).at(1), password);
    await tester.tap(find.text('Zapisz zmiany'));
    await tester.pumpAndSettle();
  }

  testWidgets('hasło niespełniające zasad nie trafia do klienta', (
    tester,
  ) async {
    await open(tester);
    expect(find.byType(PasswordRulesList), findsOneWidget);
    expect(find.text('co najmniej 30 znaków'), findsOneWidget);

    await submit(tester, 'krotkie haslo');
    expect(cubit.calls, isEmpty);
    expect(find.text('Hasło szyfrowania nie spełnia wymagań.'), findsOneWidget);

    // Długie, ale bez wielkiej litery, cyfry i znaku specjalnego.
    await submit(tester, 'bardzo dlugie haslo bez wymagan zadnych');
    expect(cubit.calls, isEmpty);
  });

  testWidgets('hasło spełniające zasady zmienia hasło i zamyka okno', (
    tester,
  ) async {
    await open(tester);
    const good = 'Bardzo-dlugie-haslo-szyfrowania-2026!';
    await submit(tester, good);
    expect(cubit.calls, ['changePassword:${good.length}']);
    expect(find.byType(PasswordRulesList), findsNothing);
    expect(find.text('Hasło szyfrowania zostało zmienione'), findsOneWidget);
  });
}
