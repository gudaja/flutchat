import 'dart:async';

import 'package:flutchat/src/login/login_cubit.dart';
import 'package:flutchat/src/login/login_page.dart';
import 'package:flutchat/src/server/server_cubit.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import '../helpers/fakes.dart';
import 'entry_harness.dart';

void main() {
  late EntryDeps deps;

  setUpAll(() => registerFallbackValue(Uri()));
  setUp(() => deps = EntryDeps());
  tearDown(() => deps.close());

  final user = entryField('Nazwa użytkownika lub e-mail');
  final password = entryField('Hasło');
  final code = entryField('Kod');
  final insecure = find.textContaining('Połączenie bez szyfrowania');

  /// Przycisk może być poniżej widocznej części przewijanego ekranu.
  Future<void> tapVisible(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pump();
    await tester.tap(finder);
  }

  Future<void> pump(
    WidgetTester tester, {
    ServerInfo? server,
    Size size = const Size(800, 900),
    double textScale = 1,
  }) async {
    setView(tester, size, textScale: textScale);
    await tester.pumpWidget(
      entryApp(deps, LoginView(server: server ?? testServer)),
    );
    await tester.pump();
  }

  /// Logowanie: hasło „haslo”, potem kod TOTP 123456.
  void stubTotp({TwoFactorMethod method = TwoFactorMethod.totp}) =>
      when(
        () => deps.api.login(
          any(),
          user: any(named: 'user'),
          password: any(named: 'password'),
          twoFactorCode: any(named: 'twoFactorCode'),
        ),
      ).thenAnswer((invocation) async {
        final pass = invocation.namedArguments[#password] as String;
        final code = invocation.namedArguments[#twoFactorCode] as String?;
        if (pass != 'haslo') throw const RcUnauthorizedException('401');
        return switch (code) {
          null => throw RcTwoFactorRequiredException('2fa', method: method),
          '123456' => testSession(),
          _ => throw RcTwoFactorRequiredException(
            'zły kod',
            method: method,
            invalidCode: true,
          ),
        };
      });

  group('nagłówek', () {
    testWidgets('nazwa i adres serwera, bez ostrzeżeń dla 9.1 po https', (
      tester,
    ) async {
      await pump(tester);
      expect(find.text('Przykład'), findsOneWidget);
      expect(find.text('https://chat.example.com'), findsOneWidget);
      expect(insecure, findsNothing);
      expect(find.textContaining('wersję'), findsNothing);
      expect(find.byType(Image), findsNothing);
    });

    testWidgets('bez nazwy: adres zamiast nazwy', (tester) async {
      await pump(
        tester,
        server: ServerInfo(baseUrl: testServerUrl, version: '9.1'),
      );
      expect(find.text('chat.example.com'), findsOneWidget);
    });

    testWidgets('stara wersja i http: oba ostrzeżenia', (tester) async {
      await pump(
        tester,
        server: ServerInfo(
          baseUrl: Uri.parse('http://chat.example.com'),
          version: '8.4.1',
          name: 'Przykład',
        ),
      );
      expect(insecure, findsOneWidget);
      expect(
        find.text(
          'Serwer ma wersję 8.4.1, starszą niż wspierana (9.0). '
          'Część funkcji może nie działać.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('nieznana wersja', (tester) async {
      await pump(
        tester,
        server: ServerInfo(baseUrl: testServerUrl, version: '?'),
      );
      expect(
        find.text('Nie udało się rozpoznać wersji serwera.'),
        findsOneWidget,
      );
    });

    testWidgets('własne logo z opisem; domyślnego i SVG nie ma', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      ServerInfo withLogo(ServerLogo logo) => testServer.copyWith(logo: logo);
      final url = Uri.parse('https://chat.example.com/assets/logo.png');

      await pump(tester, server: withLogo(ServerLogo(url: url, isSvg: false)));
      final image = tester.widget<Image>(find.byType(Image));
      expect((image.image as NetworkImage).url, url.toString());
      expect(image.semanticLabel, 'Logo serwera Przykład');

      for (final logo in [
        ServerLogo(url: url, isSvg: false, isDefault: true),
        ServerLogo(url: url, isSvg: true),
      ]) {
        await pump(tester, server: withLogo(logo));
        expect(find.byType(Image), findsNothing, reason: '$logo');
      }
      semantics.dispose();
    });
  });

  group('login i hasło', () {
    testWidgets('pola z autouzupełnianiem w jednej grupie', (tester) async {
      await pump(tester);
      expect(tester.widget<TextField>(user).autofillHints, [
        AutofillHints.username,
      ]);
      expect(tester.widget<TextField>(password).autofillHints, [
        AutofillHints.password,
      ]);
      expect(
        find.ancestor(of: password, matching: find.byType(AutofillGroup)),
        findsOneWidget,
      );
      expect(tester.widget<TextField>(password).obscureText, isTrue);
    });

    testWidgets('Enter w loginie przenosi do hasła, w haśle loguje', (
      tester,
    ) async {
      stubTotp();
      await pump(tester);
      expect(hasFocusWithin(user), isTrue);

      tester.testTextInput.enterText('anna');
      await tester.testTextInput.receiveAction(TextInputAction.next);
      await tester.pump();
      expect(hasFocusWithin(password), isTrue);

      tester.testTextInput.enterText('haslo');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      expect(deps.login.state.step, LoginStep.twoFactor);
    });

    testWidgets('Tab: login, hasło, pokaż hasło, Zaloguj, Zmień serwer', (
      tester,
    ) async {
      await pump(tester);
      final order = [
        password,
        find.bySemanticsLabel('Pokaż hasło'),
        find.widgetWithText(RcButton, 'Zaloguj'),
        find.widgetWithText(RcButton, 'Zmień serwer'),
      ];
      for (final target in order) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        expect(hasFocusWithin(target), isTrue, reason: '$target');
      }
    });

    testWidgets('przycisk pokazuje hasło', (tester) async {
      await pump(tester);
      await tester.tap(find.bySemanticsLabel('Pokaż hasło'));
      await tester.pump();
      expect(tester.widget<TextField>(password).obscureText, isFalse);
    });

    testWidgets('złe hasło: komunikat i fokus z powrotem w haśle', (
      tester,
    ) async {
      stubTotp();
      await pump(tester);
      await tester.enterText(user, 'anna');
      await tester.enterText(password, 'zle');
      await tester.tap(find.text('Zaloguj'));
      await tester.pump();
      await tester.pump();

      expect(
        find.text('Nieprawidłowa nazwa użytkownika lub hasło.'),
        findsOneWidget,
      );
      expect(hasFocusWithin(password), isTrue);
    });

    for (final (code, text) in [
      (
        'error-user-is-not-activated',
        'Konto czeka na zatwierdzenie przez administratora.',
      ),
      ('error-invalid-email', 'Potwierdź adres e-mail'),
    ]) {
      testWidgets('konto niezatwierdzone albo niepotwierdzone: $code', (
        tester,
      ) async {
        when(
          () => deps.api.login(
            any(),
            user: any(named: 'user'),
            password: any(named: 'password'),
            twoFactorCode: any(named: 'twoFactorCode'),
          ),
        ).thenThrow(
          RcUnauthorizedException('POST /api/v1/login: HTTP 401 [$code]: x'),
        );
        await pump(tester);
        await tester.enterText(user, 'anna');
        await tester.enterText(password, 'haslo');
        await tester.tap(find.text('Zaloguj'));
        await tester.pump();
        await tester.pump();
        expect(find.textContaining(text), findsOneWidget);
        expect(
          find.text('Nieprawidłowa nazwa użytkownika lub hasło.'),
          findsNothing,
        );
      });
    }

    testWidgets('w czasie logowania pola i przyciski są wyłączone', (
      tester,
    ) async {
      final answer = Completer<Session>();
      when(
        () => deps.api.login(
          any(),
          user: any(named: 'user'),
          password: any(named: 'password'),
          twoFactorCode: any(named: 'twoFactorCode'),
        ),
      ).thenAnswer((_) => answer.future);
      await pump(tester);
      await tester.enterText(user, 'anna');
      await tester.enterText(password, 'haslo');
      await tester.tap(find.text('Zaloguj'));
      await tester.pump();

      expect(find.text('Logowanie…'), findsOneWidget);
      expect(tester.widget<TextField>(user).enabled, isFalse);
      expect(
        tester
            .widget<RcButton>(find.widgetWithText(RcButton, 'Zmień serwer'))
            .onPressed,
        isNull,
      );
      answer.complete(testSession());
      await tester.pump();
    });

    testWidgets('Zmień serwer wraca do wyboru serwera', (tester) async {
      when(() => deps.api.discover(any())).thenAnswer((_) async => testServer);
      await deps.server.check('chat.example.com');
      await pump(tester);
      await tester.tap(find.text('Zmień serwer'));
      expect(deps.server.state.status, ServerStatus.idle);
    });
  });

  group('drugi składnik', () {
    Future<void> toTwoFactor(WidgetTester tester) async {
      await tester.enterText(user, 'anna');
      await tester.enterText(password, 'haslo');
      await tester.tap(find.text('Zaloguj'));
      await tester.pump();
      await tester.pump();
    }

    testWidgets('kod TOTP to osobny krok; zły kod czyści pole', (tester) async {
      stubTotp();
      await pump(tester);
      await toTwoFactor(tester);

      expect(find.text('Weryfikacja dwuetapowa'), findsOneWidget);
      expect(
        find.text('Wpisz kod z aplikacji uwierzytelniającej.'),
        findsOneWidget,
      );
      expect(password, findsNothing);
      final field = tester.widget<TextField>(code);
      expect(field.autofillHints, [AutofillHints.oneTimeCode]);
      expect(field.keyboardType, TextInputType.number);
      expect(hasFocusWithin(code), isTrue);

      tester.testTextInput.enterText('000000');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      await tester.pump();
      expect(find.text('Nieprawidłowy kod. Spróbuj ponownie.'), findsOneWidget);
      expect(tester.widget<TextField>(code).controller!.text, isEmpty);
      expect(hasFocusWithin(code), isTrue);

      tester.testTextInput.enterText('123456');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      expect(deps.login.state.step, LoginStep.done);
    });

    testWidgets('błąd sieci przy kodzie: komunikat i fokus z powrotem w polu', (
      tester,
    ) async {
      stubTotp();
      await pump(tester);
      await toTwoFactor(tester);
      when(
        () => deps.api.login(
          any(),
          user: any(named: 'user'),
          password: any(named: 'password'),
          twoFactorCode: '654321',
        ),
      ).thenThrow(const RcNetworkException('offline'));

      tester.testTextInput.enterText('654321');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      await tester.pump();
      expect(
        find.text('Brak połączenia z serwerem. Sprawdź adres i sieć.'),
        findsOneWidget,
      );
      expect(hasFocusWithin(code), isTrue);
    });

    testWidgets('Esc i „Wróć” wracają do loginu i hasła', (tester) async {
      stubTotp();
      await pump(tester);
      await toTwoFactor(tester);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(deps.login.state.step, LoginStep.credentials);
      expect(find.text('Zaloguj się'), findsOneWidget);
      expect(tester.widget<TextField>(user).controller!.text, 'anna');

      await toTwoFactor(tester);
      await tester.tap(find.text('Wróć'));
      await tester.pump();
      expect(deps.login.state.step, LoginStep.credentials);
    });

    testWidgets('kod e-mailem: przycisk ponownego wysłania', (tester) async {
      stubTotp(method: TwoFactorMethod.email);
      when(() => deps.api.sendTwoFactorEmail(any(), user: any(named: 'user')))
          .thenAnswer((_) async {});
      await pump(tester);
      await toTwoFactor(tester);

      expect(find.text('Wpisz kod wysłany e-mailem.'), findsOneWidget);
      await tester.tap(find.text('Wyślij kod ponownie'));
      await tester.pump();
      expect(
        find.text('Kod został wysłany na Twój adres e-mail.'),
        findsOneWidget,
      );
    });

    testWidgets('potwierdzenie hasłem: pole ukryte z autouzupełnianiem', (
      tester,
    ) async {
      stubTotp(method: TwoFactorMethod.password);
      await pump(tester);
      await toTwoFactor(tester);

      expect(find.text('Potwierdź operację hasłem.'), findsOneWidget);
      final field = tester.widget<TextField>(password);
      expect(field.obscureText, isTrue);
      expect(field.autofillHints, [AutofillHints.password]);
    });
  });

  for (final scale in [1.5, 2.0]) {
    testWidgets('wąskie okno 320, tekst ×$scale: bez przepełnień', (
      tester,
    ) async {
      stubTotp();
      final server = ServerInfo(
        baseUrl: Uri.parse('http://bardzo-dlugi-adres-serwera.example.com'),
        version: '8.0',
        name: 'Przestrzeń o bardzo długiej nazwie',
      );
      await pump(
        tester,
        server: server,
        size: const Size(320, 640),
        textScale: scale,
      );
      await tester.enterText(user, 'anna');
      await tester.enterText(password, 'zle');
      await tapVisible(tester, find.text('Zaloguj'));
      await tester.pump();
      expect(tester.takeException(), isNull);

      await tester.enterText(password, 'haslo');
      await tapVisible(tester, find.text('Zaloguj'));
      await tester.pump();
      await tester.enterText(code, '1');
      await tapVisible(tester, find.text('Zweryfikuj'));
      await tester.pump();
      expect(find.text('Weryfikacja dwuetapowa'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
