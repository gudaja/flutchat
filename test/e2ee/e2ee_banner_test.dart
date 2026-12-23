import 'dart:async';

import 'package:flutchat/src/e2ee/e2ee_cubit.dart';
import 'package:flutchat/src/e2ee/screens/e2ee_banner.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_e2ee/rc_e2ee.dart';
import 'package:rc_ui/rc_ui.dart';

import '../login/entry_harness.dart';
import 'e2ee_fakes.dart';

Widget _app(FakeE2eeCubit cubit, {RcThemeBundle? theme}) => testApp(
  theme: theme,
  Scaffold(
    body: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        E2eeBanner(cubit: cubit),
        const Expanded(child: Center(child: Text('lista pokoi'))),
      ],
    ),
  ),
);

Finder _text(String text) => find.textContaining(text, findRichText: true);

void main() {
  late List<String> clipboard;

  setUp(() {
    clipboard = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'Clipboard.setData') {
            clipboard.add((call.arguments as Map)['text'] as String);
          }
          return null;
        });
  });

  tearDown(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null),
  );

  group('stany bez banera', () {
    for (final state in [
      E2eState.notStarted,
      E2eState.loadingKeys,
      E2eState.disabled,
      E2eState.ready,
    ]) {
      testWidgets(state.name, (tester) async {
        final cubit = FakeE2eeCubit(E2eeStatus(state: state));
        await tester.pumpWidget(_app(cubit));
        expect(find.byType(E2eeBannerBar), findsNothing);
      });
    }

    testWidgets('konto bez E2EE', (tester) async {
      await tester.pumpWidget(testApp(const E2eeBanner(cubit: null)));
      expect(find.byType(E2eeBannerBar), findsNothing);
    });
  });

  group('zapisz hasło', () {
    testWidgets('baner otwiera okno z hasłem, kopiowanie i potwierdzenie', (
      tester,
    ) async {
      final cubit = FakeE2eeCubit.savePassword();
      await tester.pumpWidget(_app(cubit));
      expect(find.text('Zapisz nowe hasło szyfrowania'), findsOneWidget);
      expect(find.byType(SelectableText), findsNothing);

      await tester.tap(find.text('Zapisz nowe hasło szyfrowania'));
      await tester.pumpAndSettle();
      expect(find.text('Zapisz hasło szyfrowania'), findsOneWidget);
      expect(find.text(testE2eePassword), findsOneWidget);
      // Magazyn trwały: bez ostrzeżenia o utracie hasła.
      expect(_text('nie ma systemowego magazynu'), findsNothing);

      await tester.tap(find.text('Kopiuj hasło'));
      await tester.pump();
      expect(clipboard, [testE2eePassword]);
      expect(find.text('Hasło skopiowane do schowka'), findsOneWidget);

      await tester.tap(find.text('Hasło zapisane'));
      await tester.pumpAndSettle();
      expect(cubit.calls, ['confirmPasswordSaved']);
      expect(find.text(testE2eePassword), findsNothing);
      expect(find.text('Szyfrowanie end-to-end włączone'), findsOneWidget);
      // Gotowe: baner znika.
      expect(find.byType(E2eeBannerBar), findsNothing);
    });

    testWidgets('„Później” zostawia baner, błąd sieci zostaje w oknie', (
      tester,
    ) async {
      final cubit = FakeE2eeCubit.savePassword();
      await tester.pumpWidget(_app(cubit));
      await tester.tap(find.byType(E2eeBannerBar));
      await tester.pumpAndSettle();
      cubit.nextFailure = E2eeFailure.network;
      await tester.tap(find.text('Hasło zapisane'));
      await tester.pumpAndSettle();
      expect(_text('Nie udało się połączyć z serwerem'), findsOneWidget);
      await tester.tap(find.text('Później'));
      await tester.pumpAndSettle();
      expect(find.text(testE2eePassword), findsNothing);
      expect(find.text('Zapisz nowe hasło szyfrowania'), findsOneWidget);
    });

    testWidgets('bez systemowego magazynu okno ostrzega o utracie hasła', (
      tester,
    ) async {
      final cubit = FakeE2eeCubit.savePassword(keysPersistent: false);
      await tester.pumpWidget(_app(cubit));
      await tester.tap(find.byType(E2eeBannerBar));
      await tester.pumpAndSettle();
      expect(_text('nie ma systemowego magazynu haseł'), findsOneWidget);
    });

    testWidgets('w trakcie potwierdzania przycisk jest wyłączony', (
      tester,
    ) async {
      final cubit = FakeE2eeCubit.savePassword()..gate = Completer();
      await tester.pumpWidget(_app(cubit));
      await tester.tap(find.byType(E2eeBannerBar));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hasło zapisane'));
      await tester.pump();
      final button = tester.widget<RcButton>(
        find.ancestor(
          of: find.text('Hasło zapisane'),
          matching: find.byType(RcButton),
        ),
      );
      expect(button.onPressed, isNull);
      cubit.gate!.complete();
      await tester.pumpAndSettle();
    });
  });

  group('wpisz hasło', () {
    testWidgets('złe hasło, potem dobre zamyka okno', (tester) async {
      final cubit = FakeE2eeCubit(
        const E2eeStatus(state: E2eState.enterPassword),
      );
      await tester.pumpWidget(_app(cubit));
      expect(find.text('Podaj hasło szyfrowania'), findsOneWidget);
      await tester.tap(find.byType(E2eeBannerBar));
      await tester.pumpAndSettle();
      // Okno ma ten sam tytuł co baner: pole hasła ma fokus.
      await tester.enterText(find.byType(TextField), 'zle haslo');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(find.text('Złe hasło szyfrowania'), findsOneWidget);
      // Baner pod oknem też mówi o złym haśle.
      expect(_text('Hasło szyfrowania wygląda na złe'), findsOneWidget);

      await tester.enterText(find.byType(TextField), testE2eePassword);
      await tester.tap(find.text('Odblokuj'));
      await tester.pumpAndSettle();
      expect(cubit.calls, ['enterPassword', 'enterPassword']);
      expect(find.byType(TextField), findsNothing);
      expect(find.byType(E2eeBannerBar), findsNothing);
    });

    testWidgets('stary błąd nie pojawia się w nowo otwartym oknie', (
      tester,
    ) async {
      final cubit = FakeE2eeCubit(
        const E2eeStatus(
          state: E2eState.enterPassword,
          failure: E2eeFailure.wrongPassword,
        ),
      );
      await tester.pumpWidget(_app(cubit));
      await tester.tap(find.byType(E2eeBannerBar));
      await tester.pumpAndSettle();
      expect(find.text('Złe hasło szyfrowania'), findsNothing);
    });

    testWidgets('„Nie pamiętasz hasła?” prowadzi do resetu z ostrzeżeniem i '
        'drugim składnikiem', (tester) async {
      final cubit =
          FakeE2eeCubit(const E2eeStatus(state: E2eState.enterPassword))
            ..resetChallenge = const RcTwoFactorRequiredException(
              'totp-required',
              method: TwoFactorMethod.password,
            );
      await tester.pumpWidget(_app(cubit));
      await tester.tap(find.byType(E2eeBannerBar));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Nie pamiętasz hasła? Zresetuj je'));
      await tester.pumpAndSettle();
      expect(find.text('Resetuj hasło szyfrowania'), findsOneWidget);
      expect(_text('wyloguje cię na wszystkich urządzeniach'), findsOneWidget);
      expect(_text('mogą zostać nieczytelne'), findsOneWidget);

      await tester.tap(find.text('Resetuj'));
      await tester.pumpAndSettle();
      expect(find.text('Potwierdź operację hasłem.'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'haslo konta');
      await tester.tap(find.text('Resetuj'));
      await tester.pumpAndSettle();
      expect(cubit.calls, ['resetKeys', 'resetKeys']);
      expect(cubit.lastTwoFactor?.method, TwoFactorMethod.password);
      // Do serwera idzie skrót hasła, nie hasło.
      expect(cubit.lastTwoFactor?.code, isNot(contains('haslo')));
      expect(find.text('Resetuj hasło szyfrowania'), findsNothing);
    });

    testWidgets('Esc zamyka okno, Tab i Enter otwierają je z klawiatury', (
      tester,
    ) async {
      final cubit = FakeE2eeCubit(
        const E2eeStatus(state: E2eState.enterPassword),
      );
      await tester.pumpWidget(_app(cubit));
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.text('Odblokuj'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text('Odblokuj'), findsNothing);
    });
  });

  group('błąd i pamięć', () {
    testWidgets('błąd startu z „Spróbuj ponownie”', (tester) async {
      final cubit = FakeE2eeCubit(const E2eeStatus(state: E2eState.error));
      await tester.pumpWidget(_app(cubit));
      expect(
        find.text('Nie udało się uruchomić szyfrowania end-to-end.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Spróbuj ponownie'));
      await tester.pumpAndSettle();
      expect(cubit.calls, ['retry']);
      expect(find.byType(E2eeBannerBar), findsNothing);
    });

    testWidgets('klucze tylko w pamięci: ostrzeżenie, które można ukryć', (
      tester,
    ) async {
      final cubit = FakeE2eeCubit(
        const E2eeStatus(state: E2eState.ready, keysPersistent: false),
      );
      await tester.pumpWidget(_app(cubit));
      expect(_text('klucze szyfrowania są tylko w pamięci'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Ukryj komunikat'));
      await tester.pump();
      expect(find.byType(E2eeBannerBar), findsNothing);
    });
  });

  testWidgets('czytnik ekranu czyta tytuł i opis banera jako przycisk', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final cubit = FakeE2eeCubit.savePassword();
    await tester.pumpWidget(_app(cubit));
    expect(
      tester.getSemantics(
        find.bySemanticsLabel(RegExp('^Zapisz nowe hasło szyfrowania')),
      ),
      matchesSemantics(
        label:
            'Zapisz nowe hasło szyfrowania. Kliknij, żeby zobaczyć i zapisać '
            'nowe hasło szyfrowania.',
        isButton: true,
        hasEnabledState: true,
        isEnabled: true,
        hasTapAction: true,
        isFocusable: true,
        hasFocusAction: true,
      ),
    );
    handle.dispose();
  });

  for (final state in [E2eState.savePassword, E2eState.enterPassword]) {
    testWidgets('tekst 200% na 320 px: baner i okno bez przepełnień '
        '(${state.name})', (tester) async {
      setView(tester, const Size(320, 640), textScale: 2);
      final cubit = state == E2eState.savePassword
          ? FakeE2eeCubit.savePassword(keysPersistent: false)
          : FakeE2eeCubit(E2eeStatus(state: state));
      await tester.pumpWidget(_app(cubit));
      await tester.tap(find.byType(E2eeBannerBar));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('tekst 200% na 320 px: baner zajmuje mniej niż trzecią część '
      'okna, a opis da się zwinąć (NAP-41)', (tester) async {
    setView(tester, const Size(320, 640), textScale: 2);
    final handle = tester.ensureSemantics();
    final cubit = FakeE2eeCubit.savePassword();
    await tester.pumpWidget(_app(cubit));
    final bar = find.byType(E2eeBannerBar);
    expect(tester.getSize(bar).height, lessThanOrEqualTo(640 / 3));
    expect(_text('Kliknij, żeby zobaczyć'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Zwiń'));
    await tester.pumpAndSettle();
    expect(_text('Kliknij, żeby zobaczyć'), findsNothing);
    expect(_text('Zapisz nowe hasło szyfrowania'), findsOneWidget);
    final collapsed = tester.getSize(bar).height;

    await tester.tap(find.bySemanticsLabel('Rozwiń'));
    await tester.pumpAndSettle();
    expect(_text('Kliknij, żeby zobaczyć'), findsOneWidget);
    expect(tester.getSize(bar).height, greaterThan(collapsed));

    // Tytuł nadal otwiera okno z hasłem.
    await tester.tap(_text('Zapisz nowe hasło szyfrowania'));
    await tester.pumpAndSettle();
    expect(find.byType(RcModal), findsOneWidget);
    expect(tester.takeException(), isNull);
    handle.dispose();
  });
}
