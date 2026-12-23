import 'package:flutchat/src/profile/qr_code.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import '../helpers/profile_fakes.dart';
import 'account_harness.dart';

Finder _password(String label) => find.descendant(
  of: find.byWidgetPredicate((w) => w is RcPasswordField && w.label == label),
  matching: find.byType(EditableText),
);

Finder _code(String label) => find.descendant(
  of: find.byWidgetPredicate((w) => w is RcTextField && w.label == label),
  matching: find.byType(EditableText),
);

void main() {
  late AccountDeps deps;
  final clipboard = <String>[];

  setUp(() {
    deps = AccountDeps();
    clipboard.clear();
  });
  tearDown(() => deps.dispose());

  Future<void> open(WidgetTester tester, {double scale = 1}) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          clipboard.add((call.arguments as Map)['text'] as String);
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await tester.pumpWidget(accountApp(securityScreen(deps), scale: scale));
    await tester.pumpAndSettle();
  }

  testWidgets('zasady hasła: spełnione i nie, zgodność powtórzenia', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await open(tester);

    expect(find.text('Hasło musi spełniać zasady:'), findsOneWidget);
    await tester.enterText(_password('Nowe hasło'), 'krotkie');
    await tester.pumpAndSettle();

    expect(
      find.bySemanticsLabel('co najmniej 8 znaków: niespełniona'),
      findsOneWidget,
    );
    expect(find.bySemanticsLabel('cyfra: niespełniona'), findsOneWidget);

    await tester.enterText(_password('Nowe hasło'), 'dluzsze1');
    await tester.enterText(_password('Powtórz hasło'), 'inne');
    await tester.pumpAndSettle();
    expect(
      find.bySemanticsLabel('co najmniej 8 znaków: spełniona'),
      findsOneWidget,
    );
    expect(find.text('Hasła się różnią.'), findsOneWidget);
    expect(
      tester
          .widget<RcButton>(find.widgetWithText(RcButton, 'Zapisz zmiany'))
          .onPressed,
      isNull,
    );

    await tester.enterText(_password('Powtórz hasło'), 'dluzsze1');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Zapisz zmiany'));
    await tester.pumpAndSettle();

    expect(deps.rest.updates.single.value.newPassword, 'dluzsze1');
    expect(find.text('Hasło zostało zmienione.'), findsOneWidget);
    expect(find.text('dluzsze1'), findsNothing);
    semantics.dispose();
  });

  testWidgets('włączenie TOTP: kod QR, klucz, zły kod, kody zapasowe raz', (
    tester,
  ) async {
    var attempts = 0;
    deps.rest.twoFactorHandlers['verifyTotp'] = (code, _) {
      if (++attempts == 1) {
        throw const RcApiException('zły kod', code: 'invalid-totp');
      }
      deps.rest.current = const UserProfile(
        id: 'u1',
        username: 'anna',
        emails: [UserEmail('anna@example.com', verified: true)],
        hasPassword: true,
        totpEnabled: true,
      );
      return List.generate(12, (i) => 'kod$i');
    };
    await open(tester);

    await tester.tap(
      find.text('Weryfikacja dwuetapowa przez aplikację (TOTP)'),
    );
    await tester.pumpAndSettle();

    expect(find.byType(QrCodeView), findsOneWidget);
    expect(find.text('JBSWY3DPEHPK3PXP'), findsOneWidget);
    await tapVisible(tester, find.text('Kopiuj klucz'));
    await tester.pumpAndSettle();
    expect(clipboard, ['JBSWY3DPEHPK3PXP']);

    await tester.enterText(_code('Kod z aplikacji'), '000000');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.text('Nieprawidłowy kod. Spróbuj ponownie.'), findsOneWidget);
    // Enter zdjął fokus z pola; po złym kodzie wraca, żeby od razu wpisać następny.
    expect(
      tester.widget<EditableText>(_code('Kod z aplikacji')).focusNode.hasFocus,
      isTrue,
    );

    await tester.enterText(_code('Kod z aplikacji'), '123456');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(find.text('Kody zapasowe'), findsOneWidget);
    expect(find.text('kod0'), findsOneWidget);
    await tester.tap(find.text('Kopiuj kody'));
    await tester.pumpAndSettle();
    expect(clipboard.last, startsWith('kod0 kod1'));

    await tester.tap(find.text('Zapisałem kody'));
    await tester.pumpAndSettle();

    expect(find.text('kod0'), findsNothing);
    expect(deps.twoFactor.state.backupCodes, isNull);
    expect(deps.twoFactor.state.totpEnabled, isTrue);
    expect(find.byType(QrCodeView), findsNothing);
    expect(find.text('Zostało 12 kodów.'), findsOneWidget);
  });

  testWidgets('wyłączenie TOTP kodem z okna', (tester) async {
    deps = AccountDeps(
      profile: const UserProfile(
        id: 'u1',
        username: 'anna',
        emails: [UserEmail('anna@example.com', verified: true)],
        hasPassword: true,
        totpEnabled: true,
      ),
    );
    await open(tester);

    await tester.tap(
      find.text('Weryfikacja dwuetapowa przez aplikację (TOTP)'),
    );
    await tester.pumpAndSettle();
    expect(find.text('Wyłączyć weryfikację przez aplikację?'), findsOneWidget);

    await tester.enterText(_code('Kod'), '654321');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(deps.rest.twoFactorCalls.map((c) => c.value), [
      'backupCodesRemaining:',
      'disableTotp:654321',
    ]);
    expect(deps.twoFactor.state.totpEnabled, isFalse);
  });

  testWidgets('kody e-mailem wymagają potwierdzonego adresu', (tester) async {
    deps = AccountDeps(
      profile: const UserProfile(
        id: 'u1',
        username: 'anna',
        emails: [UserEmail('anna@example.com')],
        hasPassword: true,
      ),
    );
    await open(tester);

    expect(
      find.text('Najpierw potwierdź adres e-mail w profilu.'),
      findsOneWidget,
    );
    await tester.tap(find.text('Weryfikacja dwuetapowa przez e-mail'));
    await tester.pumpAndSettle();
    expect(deps.rest.twoFactorCalls, isEmpty);
  });

  testWidgets('włączenie TOTP z hasłem: jedno okno drugiego składnika', (
    tester,
  ) async {
    deps.rest.twoFactorHandlers['enableTotp'] = (_, twoFactor) {
      if (twoFactor == null) throw twoFactorRequired(TwoFactorMethod.password);
      return const TotpSetup(secret: 'ABC', url: 'otpauth://totp/x?secret=ABC');
    };
    await open(tester);

    await tester.tap(
      find.text('Weryfikacja dwuetapowa przez aplikację (TOTP)'),
    );
    await tester.pumpAndSettle();
    expect(find.text('Potwierdź operację hasłem.'), findsOneWidget);

    await tester.enterText(
      find.descendant(
        of: find.byType(RcModal),
        matching: find.byType(EditableText),
      ),
      'tajne',
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(find.byType(RcModal), findsNothing);
    expect(find.text('ABC'), findsOneWidget);
  });

  for (final scale in [1.5, 2.0]) {
    testWidgets('skala $scale, okno 320: włączanie TOTP bez przepełnień', (
      tester,
    ) async {
      setWindow(tester, 320, 640);
      await open(tester, scale: scale);
      await tapVisible(
        tester,
        find.text('Weryfikacja dwuetapowa przez aplikację (TOTP)'),
      );
      await tester.pumpAndSettle();
      await tester.enterText(_password('Nowe hasło'), 'abc');
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byType(QrCodeView), findsOneWidget);
    });
  }
}
