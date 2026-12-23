import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/external_login/external_login_cubit.dart';
import 'package:flutchat/src/external_login/web_authenticator.dart';
import 'package:flutchat/src/links/deep_link.dart';
import 'package:flutchat/src/links/link_hub.dart';
import 'package:flutchat/src/login/external_login_view.dart';
import 'package:flutchat/src/login/login_page.dart';
import 'package:flutchat/src/session/session_cubit.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import '../helpers/external_login_fakes.dart';
import '../helpers/fakes.dart';
import '../helpers/profile_fakes.dart';
import 'entry_harness.dart';

void main() {
  setUpAll(() {
    registerFallbackValue(Uri());
    registerFallbackValue(const ProfileChange());
  });

  late EntryDeps deps;
  setUp(() => deps = EntryDeps());
  tearDown(() => deps.close());

  const github = {'service': 'github', 'name': 'github'};
  const custom = {
    'service': 'firma',
    'custom': true,
    'buttonLabelText': 'Konto firmowe',
  };
  final base = testServerUrl.toString();
  String callback({String host = 'chat.example.com'}) =>
      'rocketchat://auth?host=$host&token=tok-1234567890&userId=u1';

  Future<void> pump(
    WidgetTester tester, {
    Size size = const Size(800, 1000),
    double textScale = 1,
  }) async {
    setView(tester, size, textScale: textScale);
    await deps.loadSettings();
    await tester.pumpWidget(entryApp(deps, LoginView(server: testServer)));
    await tester.pumpAndSettle();
  }

  /// Po udanym logowaniu karta czeka z kręciołkiem, aż przekierowanie zabierze ekran.
  Future<void> settleLogin(WidgetTester tester) async {
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Finder button(String text) => find.widgetWithText(RcButton, text);
  final other = button('Zaloguj w przeglądarce');

  Future<void> tapVisible(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pump();
    await tester.tap(finder);
    await tester.pump();
  }

  group('przyciski usług', () {
    testWidgets('usługi serwera z ikoną i „inna metoda” pod „lub”', (
      tester,
    ) async {
      deps.externalApi.services = [github, custom];
      await pump(tester);
      expect(find.text('lub'), findsOneWidget);
      expect(button('Kontynuuj przez GitHub'), findsOneWidget);
      expect(button('Konto firmowe'), findsOneWidget);
      expect(other, findsOneWidget);
      expect(
        find.descendant(
          of: button('Kontynuuj przez GitHub'),
          matching: find.byIcon(RcIcons.key),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: other, matching: find.byIcon(RcIcons.newWindow)),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel('Kontynuuj przez GitHub'), findsOneWidget);
    });

    testWidgets('czytnik: przycisk usługi fokusowalny i z akcją (A11Y-01)', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      deps.externalApi.services = [github];
      await pump(tester);
      for (final label in [
        'Kontynuuj przez GitHub',
        'Zaloguj w przeglądarce',
      ]) {
        expect(
          tester.getSemantics(find.bySemanticsLabel(label)),
          isSemantics(
            label: label,
            isButton: true,
            isFocusable: true,
            hasTapAction: true,
          ),
          reason: label,
        );
      }
      semantics.dispose();
    });

    testWidgets('web: bez przycisków i bez „lub”', (tester) async {
      await deps.close();
      deps = EntryDeps(webAuthSupported: false);
      deps.externalApi.services = [github];
      await pump(tester);
      expect(find.text('lub'), findsNothing);
      expect(button('Kontynuuj przez GitHub'), findsNothing);
      expect(other, findsNothing);
    });

    testWidgets('CAS: informacja zamiast przycisku, okno się nie otwiera', (
      tester,
    ) async {
      deps.externalApi.services = [
        github,
        {'service': 'cas', 'buttonLabelText': 'CAS'},
      ];
      await pump(tester);
      expect(button('CAS'), findsNothing);
      expect(button('Kontynuuj przez CAS'), findsNothing);
      expect(
        find.text(
          'Ten serwer ma też logowanie CAS, ale aplikacja nie może go '
          'dokończyć: serwer przekazuje sesję CAS tylko swojej stronie w '
          'przeglądarce. Zaloguj się hasłem albo inną metodą.',
        ),
        findsOneWidget,
      );
      expect(button('Kontynuuj przez GitHub'), findsOneWidget);
      expect(other, findsOneWidget);
    });

    testWidgets('bez CAS bez informacji o CAS', (tester) async {
      deps.externalApi.services = [github];
      await pump(tester);
      expect(find.textContaining('CAS'), findsNothing);
    });

    testWidgets('bez ustawień serwera usług nie ma', (tester) async {
      setView(tester, const Size(800, 1000));
      await tester.pumpWidget(entryApp(deps, LoginView(server: testServer)));
      await tester.pumpAndSettle();
      expect(other, findsNothing);
      expect(deps.external.state.step, ExternalLoginStep.idle);
    });

    testWidgets('błąd pobrania listy: komunikat, „inna metoda” zostaje', (
      tester,
    ) async {
      deps.externalApi.servicesError = const RcNetworkException('offline');
      await pump(tester);
      expect(
        find.text('Nie udało się pobrać metod logowania.'),
        findsOneWidget,
      );
      expect(other, findsOneWidget);
    });

    testWidgets('Tab dochodzi do przycisków usług, Enter otwiera okno', (
      tester,
    ) async {
      deps.externalApi.services = [github];
      await pump(tester);
      for (var i = 0; i < 12; i++) {
        if (hasFocusWithin(button('Kontynuuj przez GitHub'))) break;
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
      }
      expect(hasFocusWithin(button('Kontynuuj przez GitHub')), isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(deps.authenticator.opened.single.path, '/oauth/github');
    });
  });

  group('oczekiwanie na okno', () {
    testWidgets('karta z usługą i „Przerwij”; przerwanie wraca z informacją', (
      tester,
    ) async {
      deps.externalApi.services = [github];
      await pump(tester);
      await tapVisible(tester, button('Kontynuuj przez GitHub'));
      expect(
        find.text('Dokończ logowanie w oknie przeglądarki'),
        findsOneWidget,
      );
      expect(find.text('Kontynuuj przez GitHub'), findsOneWidget);
      expect(find.text('Zaloguj się'), findsNothing);
      expect(
        find.bySemanticsLabel('Dokończ logowanie w oknie przeglądarki'),
        findsOneWidget,
      );

      await tester.tap(button('Przerwij'));
      await tester.pumpAndSettle();
      expect(find.text('Zaloguj się'), findsOneWidget);
      expect(deps.external.state.step, ExternalLoginStep.choosing);
      // Spóźniony powrót przerwanej próby niczego nie loguje.
      deps.authenticator.returnTo(callback());
      await tester.pumpAndSettle();
      expect(deps.externalApi.logins, isEmpty);
    });

    testWidgets('Esc przerywa czekanie', (tester) async {
      await pump(tester);
      await tapVisible(tester, other);
      expect(
        find.text('Dokończ logowanie w oknie przeglądarki'),
        findsOneWidget,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text('Zaloguj się'), findsOneWidget);
    });

    testWidgets('wymiana tokenu: „Logowanie…”, potem sesja', (tester) async {
      deps.externalApi.services = [github];
      await pump(tester);
      await tapVisible(tester, button('Kontynuuj przez GitHub'));
      deps.externalApi.responses.add(fakeSession(testServerUrl));
      deps.authenticator.returnTo(callback());
      await settleLogin(tester);
      expect(deps.opened.single.me.username, 'jan');
      expect(deps.external.state.step, ExternalLoginStep.done);
    });
  });

  group('link logowania z systemu', () {
    AuthDeepLink authLink(String host) =>
        parseDeepLink(callback(host: host))! as AuthDeepLink;

    Future<LinkHub> pumpWithHub(WidgetTester tester, AuthDeepLink link) async {
      final hub = LinkHub();
      addTearDown(hub.close);
      hub.pendingLogin.value = link;
      setView(tester, const Size(800, 1000));
      await deps.loadSettings();
      await tester.pumpWidget(
        RepositoryProvider.value(
          value: hub,
          child: entryApp(deps, LoginView(server: testServer)),
        ),
      );
      return hub;
    }

    testWidgets('ekran tego serwera loguje linkiem po zgodzie', (tester) async {
      deps.externalApi.responses.add(fakeSession(testServerUrl));
      final hub = await pumpWithHub(tester, authLink('chat.example.com'));
      await settleLogin(tester);
      expect(hub.pendingLogin.value, isNull);
      expect(deps.opened.single.me.username, 'jan');
    });

    testWidgets('link do innego serwera czeka na jego ekran', (tester) async {
      final hub = await pumpWithHub(tester, authLink('obcy.example.org'));
      await tester.pumpAndSettle();
      expect(hub.pendingLogin.value, isNotNull);
      expect(deps.opened, isEmpty);
      expect(find.text('Zaloguj się'), findsOneWidget);
    });
  });

  group('problemy', () {
    final cases = <String, (Object, String)>{
      'zamknięte okno': (const WebAuthCancelled(), 'Logowanie przerwane.'),
      'brak okna': (
        const WebAuthUnavailable('brak WebView'),
        'Nie można otworzyć okna logowania.',
      ),
      'zły powrót': (
        'rocketchat://room?host=chat.example.com',
        'Serwer zwrócił nieprawidłową odpowiedź.',
      ),
      'obcy serwer': (
        'rocketchat://auth?host=zly.example.org&token=tok-1234567890&userId=u1',
        'Odpowiedź przyszła z innego serwera i została odrzucona.',
      ),
    };
    for (final MapEntry(key: name, value: (result, text)) in cases.entries) {
      testWidgets(name, (tester) async {
        await pump(tester);
        await tapVisible(tester, other);
        if (result is String) {
          deps.authenticator.returnTo(result);
        } else {
          deps.authenticator.fail(result);
        }
        await tester.pumpAndSettle();
        expect(find.text(text), findsOneWidget);
        expect(find.text('Zaloguj się'), findsOneWidget);
      });
    }

    testWidgets('informacja o przerwaniu bez ikony błędu', (tester) async {
      await pump(tester);
      await tapVisible(tester, other);
      deps.authenticator.fail(const WebAuthCancelled());
      await tester.pumpAndSettle();
      expect(find.byIcon(RcIcons.info), findsOneWidget);
      expect(find.byIcon(RcIcons.errorCircle), findsNothing);
    });

    final exchange = <String, (Exception?, String)>{
      'serwer odrzucił token': (
        const RcUnauthorizedException('401'),
        'Serwer odrzucił logowanie.',
      ),
      'inny błąd': (
        const RcNetworkException('offline'),
        'Logowanie nie powiodło się. Brak połączenia z serwerem. '
            'Sprawdź adres i sieć.',
      ),
      'konto się nie otworzyło': (
        null,
        'Nie udało się otworzyć konta na tym urządzeniu.',
      ),
    };
    for (final MapEntry(key: name, value: (error, text)) in exchange.entries) {
      testWidgets(name, (tester) async {
        await deps.close();
        deps = EntryDeps(onSession: (_) async => false);
        await pump(tester);
        await tapVisible(tester, other);
        deps.externalApi.responses.add(error ?? fakeSession(testServerUrl));
        deps.authenticator.returnTo(callback());
        await tester.pumpAndSettle();
        expect(find.text(text), findsOneWidget);
      });
    }

    test('każdy problem ma tekst', () async {
      final l10n = await AppLocalizations.delegate.load(const Locale('pl'));
      for (final problem in ExternalLoginProblem.values) {
        final text = externalLoginProblemText(
          l10n,
          ExternalLoginState(problem: problem),
        );
        expect(text, isNotEmpty, reason: problem.name);
      }
      expect(
        externalLoginProblemText(
          l10n,
          const ExternalLoginState(problem: ExternalLoginProblem.unsupported),
        ),
        'Logowanie przez zewnętrzne usługi nie jest dostępne w przeglądarce.',
      );
    });
  });

  group('drugi składnik', () {
    testWidgets('to samo pole co przy haśle; zły kod czyści pole', (
      tester,
    ) async {
      await pump(tester);
      await tapVisible(tester, other);
      deps.externalApi.responses
        ..add(
          const RcTwoFactorRequiredException(
            '2fa',
            method: TwoFactorMethod.totp,
          ),
        )
        ..add(
          const RcTwoFactorRequiredException(
            'zły',
            method: TwoFactorMethod.totp,
            invalidCode: true,
          ),
        )
        ..add(fakeSession(testServerUrl));
      deps.authenticator.returnTo(callback());
      await tester.pumpAndSettle();
      final code = entryField('Kod');
      expect(find.text('Weryfikacja dwuetapowa'), findsOneWidget);
      expect(tester.widget<TextField>(code).autofillHints, [
        AutofillHints.oneTimeCode,
      ]);

      tester.testTextInput.enterText('000000');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      await tester.pump();
      expect(find.text('Nieprawidłowy kod. Spróbuj ponownie.'), findsOneWidget);
      expect(tester.widget<TextField>(code).controller!.text, isEmpty);
      expect(hasFocusWithin(code), isTrue);

      tester.testTextInput.enterText('123456');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await settleLogin(tester);
      expect(deps.externalApi.logins.last.code, '123456');
      expect(deps.external.state.step, ExternalLoginStep.done);
    });

    testWidgets('„Wróć” i Esc rezygnują z kodu', (tester) async {
      await pump(tester);
      for (final back in [true, false]) {
        await tapVisible(tester, other);
        deps.externalApi.responses.add(
          const RcTwoFactorRequiredException(
            '2fa',
            method: TwoFactorMethod.totp,
          ),
        );
        deps.authenticator.returnTo(callback());
        await tester.pumpAndSettle();
        expect(find.text('Weryfikacja dwuetapowa'), findsOneWidget);
        if (back) {
          await tester.tap(button('Wróć'));
        } else {
          await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        }
        await tester.pumpAndSettle();
        expect(find.text('Zaloguj się'), findsOneWidget);
      }
    });
  });

  group('wybór nazwy użytkownika', () {
    Future<void> toUsername(
      WidgetTester tester, {
      Size? size,
      double? scale,
    }) async {
      await pump(
        tester,
        size: size ?? const Size(800, 1000),
        textScale: scale ?? 1,
      );
      await tapVisible(tester, other);
      deps.externalApi
        ..suggestion = 'jan.nowak'
        ..responses.add(fakeSession(testServerUrl, username: ''));
      deps.authenticator.returnTo(callback());
      await tester.pumpAndSettle();
    }

    testWidgets('propozycja serwera w polu; zapis otwiera sesję z nazwą', (
      tester,
    ) async {
      when(() => deps.rest.usernameAvailable(any()))
          .thenAnswer((_) async => true);
      when(() => deps.rest.updateProfile(any()))
          .thenAnswer((_) async => testProfile);
      await toUsername(tester);
      final field = entryField('Nazwa użytkownika');
      expect(find.text('Wybierz nazwę użytkownika'), findsOneWidget);
      expect(tester.widget<TextField>(field).controller!.text, 'jan.nowak');
      expect(hasFocusWithin(field), isTrue);

      await tester.tap(button('Zapisz i zaloguj'));
      await settleLogin(tester);
      expect(deps.opened.single.me.username, 'jan.nowak');
    });

    testWidgets('zajęta i pusta nazwa: komunikat przy polu', (tester) async {
      when(() => deps.rest.usernameAvailable(any()))
          .thenAnswer((_) async => false);
      await toUsername(tester);
      await tester.tap(button('Zapisz i zaloguj'));
      await tester.pumpAndSettle();
      expect(find.text('Ta nazwa jest zajęta.'), findsOneWidget);

      await tester.enterText(entryField('Nazwa użytkownika'), '  ');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(find.text('Podaj nazwę użytkownika.'), findsOneWidget);
      expect(deps.opened, isEmpty);
    });

    testWidgets('Anuluj i Esc wylogowują sesję bez nazwy', (tester) async {
      when(deps.rest.logout).thenAnswer((_) async {});
      await toUsername(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text('Zaloguj się'), findsOneWidget);
      verify(deps.rest.logout).called(1);
    });

    for (final scale in [1.0, 2.0]) {
      testWidgets('wąskie okno 320, tekst ×$scale: bez przepełnień', (
        tester,
      ) async {
        deps.externalApi.services = [github, custom];
        await toUsername(tester, size: const Size(320, 640), scale: scale);
        expect(tester.takeException(), isNull);
        await tapVisible(tester, button('Anuluj'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(other);
        expect(tester.takeException(), isNull);
      });
    }
  });

  testWidgets('LoginPage: po logowaniu komunikat, na kogo zalogowano', (
    tester,
  ) async {
    setView(tester, const Size(800, 1000));
    when(() => deps.api.discover(any())).thenAnswer((_) async => testServer);
    await deps.server.check(base);
    await tester.pumpWidget(
      entryProviders(
        deps,
        testApp(
          MultiRepositoryProvider(
            providers: [
              RepositoryProvider<RcServerApi>.value(value: deps.api),
              RepositoryProvider.value(value: deps.externalLogin),
            ],
            child: const LoginPage(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tapVisible(tester, other);
    deps.externalApi.responses.add(fakeSession(testServerUrl));
    deps.authenticator.returnTo(callback());
    // Otwarcie konta (atrapa bazy i plików) potrzebuje prawdziwego czasu.
    for (
      var i = 0;
      i < 50 && deps.session.state.status != SessionStatus.loggedIn;
      i++
    ) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump();
    }
    await settleLogin(tester);
    expect(
      find.text('Zalogowano jako Jan Nowak (@jan) na chat.example.com'),
      findsOneWidget,
    );
    expect(deps.session.state.account?.session.me.username, 'jan');
  });
}
