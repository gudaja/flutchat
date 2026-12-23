import 'package:flutchat/src/account_access/password_reset_cubit.dart';
import 'package:flutchat/src/account_access/password_reset_page.dart';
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

void main() {
  setUpAll(() => registerFallbackValue(Uri()));

  late MockServerApi api;
  late int backs;
  setUp(() {
    api = MockServerApi();
    backs = 0;
  });

  Future<void> pump(
    WidgetTester tester, {
    Size size = const Size(800, 900),
    double textScale = 1,
    PasswordResetCubit? cubit,
  }) async {
    setView(tester, size, textScale: textScale);
    cubit ??= PasswordResetCubit(api: api, baseUrl: testServerUrl);
    final session = SessionCubit(
      store: MemorySessionStore(),
      accountFactory: FakeAccounts().call,
    );
    addTearDown(cubit.close);
    addTearDown(session.close);
    await tester.pumpWidget(
      testApp(
        MultiBlocProvider(
          providers: [
            BlocProvider.value(value: session),
            BlocProvider.value(value: cubit),
          ],
          child: PasswordResetView(server: testServer, onBack: () => backs++),
        ),
      ),
    );
    await tester.pump();
  }

  final email = entryField('E-mail');
  final send = find.widgetWithText(RcButton, 'Wyślij link');

  testWidgets('pole z fokusem; zły adres nie idzie do serwera', (tester) async {
    await pump(tester);
    expect(hasFocusWithin(email), isTrue);
    await tester.tap(send);
    await tester.pump();
    expect(find.text('Pole wymagane.'), findsOneWidget);
    await tester.enterText(email, 'anna');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pump();
    expect(find.text('Nieprawidłowy adres e-mail.'), findsOneWidget);
    verifyNever(() => api.forgotPassword(any(), any()));
  });

  testWidgets('wysłano: ten sam tekst zawsze, „Wyślij ponownie” wraca', (
    tester,
  ) async {
    when(() => api.forgotPassword(any(), any())).thenAnswer((_) async {});
    await pump(tester);
    await tester.enterText(email, 'anna@example.com');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pumpAndSettle();
    verify(() => api.forgotPassword(testServerUrl, 'anna@example.com'))
        .called(1);
    expect(
      find.textContaining('Jeśli konto z tym adresem istnieje'),
      findsOneWidget,
    );
    await tester.tap(find.widgetWithText(RcButton, 'Wyślij ponownie'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(email).controller!.text,
      'anna@example.com',
    );
  });

  testWidgets('wyłączony na serwerze', (tester) async {
    when(() => api.forgotPassword(any(), any()))
        .thenThrow(const RcApiException('Password reset is not enabled'));
    await pump(tester);
    await tester.enterText(email, 'anna@example.com');
    await tester.tap(send);
    await tester.pumpAndSettle();
    expect(
      find.text('Reset hasła jest wyłączony na tym serwerze.'),
      findsOneWidget,
    );
    await tester.tap(find.widgetWithText(RcButton, 'Wróć do logowania'));
    expect(backs, 1);
  });

  testWidgets('błąd sieci: komunikat i ponowna próba', (tester) async {
    when(() => api.forgotPassword(any(), any()))
        .thenThrow(const RcNetworkException('offline'));
    await pump(tester);
    await tester.enterText(email, 'anna@example.com');
    await tester.tap(send);
    await tester.pumpAndSettle();
    expect(
      find.text('Brak połączenia z serwerem. Sprawdź adres i sieć.'),
      findsOneWidget,
    );
    expect(tester.widget<RcButton>(send).onPressed, isNotNull);
  });

  testWidgets('ekran od razu po wysłaniu da się zamknąć', (tester) async {
    when(() => api.forgotPassword(any(), any())).thenAnswer((_) async {});
    final cubit = PasswordResetCubit(
      api: api,
      baseUrl: testServerUrl,
      email: 'anna@example.com',
    );
    await cubit.send();
    await pump(tester, cubit: cubit);
    expect(find.textContaining('Jeśli konto z tym adresem'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    expect(tester.takeException(), isNull);
  });

  testWidgets('Esc wraca do logowania', (tester) async {
    await pump(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    expect(backs, 1);
  });

  for (final scale in [1.0, 2.0]) {
    testWidgets('wąskie okno 320, tekst ×$scale: bez przepełnień', (
      tester,
    ) async {
      when(() => api.forgotPassword(any(), any())).thenAnswer((_) async {});
      await pump(tester, size: const Size(320, 640), textScale: scale);
      await tester.ensureVisible(send);
      await tester.tap(send);
      await tester.pump();
      await tester.enterText(email, 'anna@example.com');
      await tester.ensureVisible(send);
      await tester.tap(send);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }
}
