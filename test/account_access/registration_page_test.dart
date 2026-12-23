import 'dart:async';

import 'package:flutchat/src/account_access/registration_cubit.dart';
import 'package:flutchat/src/account_access/registration_page.dart';
import 'package:flutchat/src/session/session_cubit.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import '../helpers/fakes.dart';
import '../login/entry_harness.dart';

/// Rejestracja publiczna z potwierdzeniem hasła.
const publicSettings = ServerSettings({
  'Accounts_RegistrationForm': 'Public',
  'Accounts_Password_Policy_Enabled': true,
  'Accounts_Password_Policy_MinLength': 8,
  'Accounts_Password_Policy_AtLeastOneNumber': true,
});

void main() {
  setUpAll(() {
    registerFallbackValue(Uri());
    registerFallbackValue(
      const RegistrationRequest(
        username: '',
        name: '',
        email: '',
        password: '',
      ),
    );
  });

  late MockServerApi api;
  late List<Session> sessions;
  late int backs;
  late List<String> signIns;

  setUp(() {
    api = MockServerApi();
    sessions = [];
    backs = 0;
    signIns = [];
  });

  Future<RegistrationCubit> pump(
    WidgetTester tester, {
    ServerSettings? settings = publicSettings,
    String? secret,
    Size size = const Size(800, 1200),
    double textScale = 1,
  }) async {
    setView(tester, size, textScale: textScale);
    final cubit = RegistrationCubit(
      api: api,
      baseUrl: testServerUrl,
      onSession: (session) async => sessions.add(session),
      settings: settings,
      secret: secret,
    );
    addTearDown(cubit.close);
    final session = SessionCubit(
      store: MemorySessionStore(),
      accountFactory: FakeAccounts().call,
    );
    addTearDown(session.close);
    await tester.pumpWidget(
      testApp(
        MultiBlocProvider(
          providers: [
            BlocProvider.value(value: session),
            BlocProvider.value(value: cubit),
          ],
          child: RegistrationView(
            server: testServer,
            onBack: () => backs++,
            onSignIn: signIns.add,
          ),
        ),
      ),
    );
    await tester.pump();
    return cubit;
  }

  Finder field(String label) => entryField(label);
  Finder password(String label) => find.descendant(
    of: find.byWidgetPredicate((w) => w is RcPasswordField && w.label == label),
    matching: find.byType(TextField),
  );
  final submit = find.widgetWithText(RcButton, 'Załóż konto');

  Future<void> tapVisible(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pump();
    await tester.tap(finder);
    await tester.pump();
  }

  Future<void> fill(
    WidgetTester tester, {
    String name = 'Anna Nowak',
    String email = 'anna@example.com',
    String user = 'anna',
    String pass = 'haslo1234',
    String? confirm,
  }) async {
    await tester.enterText(field('Imię i nazwisko'), name);
    await tester.enterText(field('E-mail'), email);
    await tester.enterText(field('Nazwa użytkownika'), user);
    await tester.enterText(password('Hasło'), pass);
    if (password('Powtórz hasło').evaluate().isNotEmpty) {
      await tester.enterText(password('Powtórz hasło'), confirm ?? pass);
    }
    await tester.pump();
  }

  void stubRegister({bool active = true, Exception? error}) {
    when(() => api.register(any(), any())).thenAnswer((_) async {
      if (error != null) throw error;
      return RegisteredUser(id: 'u9', username: 'anna', active: active);
    });
    when(
      () => api.login(
        any(),
        user: any(named: 'user'),
        password: any(named: 'password'),
        twoFactorCode: any(named: 'twoFactorCode'),
      ),
    ).thenAnswer((_) async => testSession());
  }

  group('ustawienia serwera', () {
    testWidgets('wczytywanie, błąd i ponowienie', (tester) async {
      final reply = Completer<ServerSettings>();
      var calls = 0;
      when(() => api.publicSettings(any())).thenAnswer((_) {
        calls++;
        return calls == 1
            ? Future.error(const RcNetworkException('offline'))
            : reply.future;
      });
      await pump(tester, settings: null);
      await tester.pump();
      expect(
        find.textContaining('Nie udało się pobrać ustawień rejestracji.'),
        findsOneWidget,
      );
      await tester.tap(find.widgetWithText(RcButton, 'Spróbuj ponownie'));
      await tester.pump();
      expect(find.bySemanticsLabel('Wczytywanie…'), findsOneWidget);
      reply.complete(publicSettings);
      await tester.pump();
      expect(field('Nazwa użytkownika'), findsOneWidget);
    });

    testWidgets('wyłączona: tekst administratora albo domyślny', (
      tester,
    ) async {
      await pump(
        tester,
        settings: const ServerSettings({
          'Accounts_RegistrationForm': 'Disabled',
          'Accounts_RegistrationForm_LinkReplacementText': 'Napisz do IT.',
        }),
      );
      expect(find.text('Napisz do IT.'), findsOneWidget);
      expect(submit, findsNothing);
      await tester.tap(find.widgetWithText(RcButton, 'Wróć do logowania'));
      expect(backs, 1);
    });

    testWidgets('wyłączona bez tekstu', (tester) async {
      await pump(
        tester,
        settings: const ServerSettings({
          'Accounts_RegistrationForm': 'Disabled',
        }),
      );
      expect(find.text('Rejestracja jest wyłączona.'), findsOneWidget);
    });

    testWidgets('sekretny adres: bez sekretu opis, z sekretem formularz', (
      tester,
    ) async {
      const secret = ServerSettings({
        'Accounts_RegistrationForm': 'Secret URL',
      });
      await pump(tester, settings: secret);
      expect(
        find.textContaining('tylko z linku od administratora'),
        findsOneWidget,
      );
      await pump(tester, settings: secret, secret: 'token-zaproszenia');
      expect(submit, findsOneWidget);
    });

    testWidgets('pola zależne od ustawień', (tester) async {
      await pump(
        tester,
        settings: const ServerSettings({
          'Accounts_RegistrationForm': 'Public',
          'Accounts_RequirePasswordConfirmation': false,
          'Accounts_ManuallyApproveNewUsers': true,
          'Accounts_CustomFields':
              '{"dzial": {"type": "select", "options": ["IT", "HR"], '
              '"required": true}, "telefon": {"type": "text", '
              '"minLength": 3}}',
        }),
      );
      expect(password('Powtórz hasło'), findsNothing);
      expect(field('Dlaczego chcesz dołączyć?'), findsOneWidget);
      expect(field('telefon'), findsOneWidget);
      expect(find.byType(DropdownMenu<String>), findsOneWidget);
      expect(find.textContaining('dzial', findRichText: true), findsOneWidget);
    });
  });

  group('formularz', () {
    testWidgets('puste wysłanie: błędy przy polach i fokus w pierwszym', (
      tester,
    ) async {
      await pump(tester);
      await tapVisible(tester, submit);
      expect(find.text('Pole wymagane.'), findsNWidgets(4));
      expect(hasFocusWithin(field('Imię i nazwisko')), isTrue);
      verifyNever(() => api.register(any(), any()));
    });

    testWidgets('błędy po opuszczeniu pola, zanim ktoś wyśle', (tester) async {
      await pump(tester);
      await tester.enterText(field('E-mail'), 'zly-adres');
      await tester.tap(field('Nazwa użytkownika'));
      await tester.pump();
      expect(find.text('Nieprawidłowy adres e-mail.'), findsOneWidget);
      // Pominięte imię (fokus był w nim od startu) też, nazwa jeszcze nie.
      expect(find.text('Pole wymagane.'), findsOneWidget);
      expect(
        find.text('Niedozwolone znaki w nazwie użytkownika.'),
        findsNothing,
      );
    });

    testWidgets('zasady hasła: spełnione i niespełnione', (tester) async {
      await pump(tester);
      expect(find.text('Hasło musi spełniać zasady:'), findsOneWidget);
      expect(
        find.bySemanticsLabel('co najmniej 8 znaków: niespełnione'),
        findsOneWidget,
      );
      await tester.enterText(password('Hasło'), 'abc1');
      await tester.pump();
      expect(find.bySemanticsLabel('cyfra: spełnione'), findsOneWidget);
      expect(
        find.bySemanticsLabel('co najmniej 8 znaków: niespełnione'),
        findsOneWidget,
      );
    });

    testWidgets('różne hasła', (tester) async {
      await pump(tester);
      await fill(tester, confirm: 'inne12345');
      await tapVisible(tester, submit);
      expect(find.text('Hasła się różnią.'), findsOneWidget);
      verifyNever(() => api.register(any(), any()));
    });

    final refusals = <String, (Exception, String)>{
      'zajęta nazwa': (
        const RcApiException('Username is already in use'),
        'Ta nazwa jest zajęta.',
      ),
      'niedozwolona domena': (
        const RcApiException('x', code: 'error-invalid-domain'),
        'Ta domena nie jest dozwolona.',
      ),
      'zły sekret': (
        const RcApiException('x', code: 'error-user-registration-secret'),
        'Link rejestracyjny jest nieważny.',
      ),
      'błąd sieci': (
        const RcNetworkException('offline'),
        'Brak połączenia z serwerem. Sprawdź adres i sieć.',
      ),
    };
    for (final MapEntry(key: name, value: (error, text)) in refusals.entries) {
      testWidgets('odmowa serwera: $name', (tester) async {
        stubRegister(error: error);
        await pump(tester);
        await fill(tester);
        await tapVisible(tester, submit);
        await tester.pump();
        expect(find.text(text), findsOneWidget);
      });
    }

    testWidgets('Esc wraca do logowania', (tester) async {
      await pump(tester);
      await tester.pump();
      expect(hasFocusWithin(field('Imię i nazwisko')), isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      expect(backs, 1);
    });
  });

  group('wynik', () {
    testWidgets('zalogowano: sesja dla aplikacji', (tester) async {
      stubRegister();
      await pump(tester);
      await fill(tester);
      await tapVisible(tester, submit);
      await tester.pump();
      expect(sessions, hasLength(1));
      expect(find.text('Konto założone'), findsOneWidget);
    });

    testWidgets('czeka na administratora', (tester) async {
      stubRegister(active: false);
      await pump(tester);
      await fill(tester);
      await tapVisible(tester, submit);
      await tester.pumpAndSettle();
      expect(
        find.textContaining('czeka na zatwierdzenie przez administratora'),
        findsOneWidget,
      );
      expect(sessions, isEmpty);
    });

    testWidgets('potwierdzenie adresu', (tester) async {
      stubRegister();
      await pump(
        tester,
        settings: const ServerSettings({
          'Accounts_RegistrationForm': 'Public',
          'Accounts_EmailVerification': true,
        }),
      );
      await fill(tester);
      await tapVisible(tester, submit);
      await tester.pumpAndSettle();
      expect(find.textContaining('potwierdzić adres e-mail'), findsOneWidget);
    });

    testWidgets('logowanie ręczne: przejście z nazwą', (tester) async {
      stubRegister();
      when(
        () => api.login(
          any(),
          user: any(named: 'user'),
          password: any(named: 'password'),
          twoFactorCode: any(named: 'twoFactorCode'),
        ),
      ).thenThrow(
        const RcTwoFactorRequiredException('2fa', method: TwoFactorMethod.totp),
      );
      await pump(tester);
      await fill(tester);
      await tapVisible(tester, submit);
      await tester.pumpAndSettle();
      expect(signIns, ['anna']);
    });
  });

  group('pola własne serwera', () {
    const withLabels = ServerSettings({
      'Accounts_RegistrationForm': 'Public',
      'Accounts_RequirePasswordConfirmation': false,
      'Accounts_CustomFields':
          '{"dzial": {"type": "text", "label": "Dział firmy", "maxLength": 9},'
          ' "rola": {"type": "select", "options": ["IT", "HR"],'
          ' "label": "Rola w zespole"}, "kod": {"type": "text"}}',
    });

    RcApiException rejection(String reason) => RcApiException(
      'POST /api/v1/users.register: HTTP 400 [Meteor.Error]: '
      'error-user-registration-custom-field',
      code: 'Meteor.Error',
      statusCode: 400,
      serverReason: reason,
    );

    testWidgets('etykieta z ustawienia zamiast klucza pola', (tester) async {
      await pump(tester, settings: withLabels);
      expect(field('Dział firmy'), findsOneWidget);
      expect(
        find.textContaining('Rola w zespole', findRichText: true),
        findsOneWidget,
      );
      expect(field('kod'), findsOneWidget);
      expect(field('dzial'), findsNothing);
    });

    testWidgets('odmowa serwera przy konkretnym polu: komunikat i fokus', (
      tester,
    ) async {
      stubRegister(error: rejection('Max length of field dzial 4'));
      await pump(tester, settings: withLabels);
      await fill(tester);
      await tester.enterText(field('Dział firmy'), 'sprzedaz');
      await tapVisible(tester, submit);
      await tester.pumpAndSettle();
      // Granica z tekstu serwera (4), nie z ustawień w pamięci (9).
      expect(find.text('Najwyżej 4 znaki.'), findsOneWidget);
      expect(find.text('Serwer odrzucił pole „Dział firmy”.'), findsOneWidget);
      expect(hasFocusWithin(field('Dział firmy')), isTrue);
      // Zmiana pola gasi odmowę.
      await tester.enterText(field('Dział firmy'), 'it');
      await tester.pump();
      expect(find.text('Najwyżej 4 znaki.'), findsNothing);
    });

    testWidgets('odmowa nierozpoznana: tekst serwera w komunikacie', (
      tester,
    ) async {
      stubRegister(error: rejection('Invalid JSON for Custom Fields'));
      await pump(tester, settings: withLabels);
      await fill(tester);
      await tapVisible(tester, submit);
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Serwer odrzucił pola dodatkowe: Invalid JSON for Custom Fields',
        ),
        findsOneWidget,
      );
    });
  });

  for (final scale in [1.0, 2.0]) {
    testWidgets('wąskie okno 320, tekst ×$scale: bez przepełnień', (
      tester,
    ) async {
      await pump(
        tester,
        size: const Size(320, 640),
        textScale: scale,
        settings: const ServerSettings({
          'Accounts_RegistrationForm': 'Public',
          'Accounts_ManuallyApproveNewUsers': true,
          'Accounts_Password_Policy_Enabled': true,
          'Accounts_Password_Policy_MinLength': 8,
          'Accounts_Password_Policy_ForbidRepeatingCharacters': true,
          'Accounts_CustomFields':
              '{"dzial": {"type": "select", "options": ["IT", "HR"]}}',
        }),
      );
      await tapVisible(tester, submit);
      expect(tester.takeException(), isNull);
    });
  }
}
