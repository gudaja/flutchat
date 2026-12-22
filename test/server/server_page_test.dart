import 'dart:async';

import 'package:flutchat/src/server/server_cubit.dart';
import 'package:flutchat/src/server/server_page.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import '../helpers/fakes.dart';
import '../login/entry_harness.dart';

void main() {
  late EntryDeps deps;

  setUp(() => deps = EntryDeps());
  tearDown(() => deps.close());

  Future<void> pump(
    WidgetTester tester, {
    Size size = const Size(800, 700),
  }) async {
    setView(tester, size);
    await tester.pumpWidget(entryApp(deps, const ServerPage()));
    await tester.pump();
  }

  final address = entryField('Adres serwera');
  final insecure = find.textContaining('Połączenie bez szyfrowania');

  testWidgets('pole adresu ma fokus, Enter sprawdza serwer', (tester) async {
    when(() => deps.api.discover(any())).thenAnswer((_) async => testServer);
    await pump(tester);

    expect(hasFocusWithin(address), isTrue);
    tester.testTextInput.enterText('chat.example.com');
    await tester.testTextInput.receiveAction(TextInputAction.go);
    await tester.pump();

    verify(() => deps.api.discover('chat.example.com')).called(1);
    expect(deps.server.state.status, ServerStatus.ready);
  });

  testWidgets('w czasie sprawdzania przycisk i pole są wyłączone', (
    tester,
  ) async {
    final answer = Completer<ServerInfo>();
    when(() => deps.api.discover(any())).thenAnswer((_) => answer.future);
    await pump(tester);
    await tester.enterText(address, 'chat.example.com');
    await tester.tap(find.text('Dalej'));
    await tester.pump();

    final button = tester.widget<RcButton>(
      find.widgetWithText(RcButton, 'Sprawdzanie serwera…'),
    );
    expect(button.onPressed, isNull);
    expect(tester.widget<TextField>(address).enabled, isFalse);

    answer.complete(testServer);
    await tester.pump();
  });

  testWidgets('po błędzie fokus wraca do pola adresu', (tester) async {
    when(() => deps.api.discover(any()))
        .thenThrow(const RcNetworkException('brak sieci'));
    await pump(tester);
    tester.testTextInput.enterText('chat.example.com');
    await tester.testTextInput.receiveAction(TextInputAction.go);
    await tester.pump();
    await tester.pump();

    expect(deps.server.state.status, isNot(ServerStatus.checking));
    expect(hasFocusWithin(address), isTrue);
  });

  testWidgets('ostrzeżenie o http już przy wpisywaniu', (tester) async {
    await pump(tester);
    expect(insecure, findsNothing);

    await tester.enterText(address, 'http://chat.example.com');
    await tester.pump();
    expect(insecure, findsOneWidget);

    await tester.enterText(address, 'https://chat.example.com');
    await tester.pump();
    expect(insecure, findsNothing);
  });

  testWidgets('błąd jest czytelny i ogłaszany czytnikowi ekranu', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    when(() => deps.api.discover(any()))
        .thenThrow(const RcNetworkException('brak sieci'));
    await pump(tester);

    await tester.tap(find.text('Dalej'));
    await tester.pump();
    expect(find.text('Podaj adres serwera.'), findsOneWidget);
    verifyNever(() => deps.api.discover(any()));

    await tester.enterText(address, 'chat.example.com');
    await tester.tap(find.text('Dalej'));
    await tester.pump();
    final message = find.text(
      'Brak połączenia z serwerem. Sprawdź adres i sieć.',
    );
    expect(message, findsOneWidget);
    expect(
      tester.getSemantics(message),
      isSemantics(
        isLiveRegion: true,
        label: 'Brak połączenia z serwerem. Sprawdź adres i sieć.',
      ),
    );
    semantics.dispose();
  });

  testWidgets('pole ma etykietę i flagę „wymagane” w semantyce', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await pump(tester);
    expect(
      tester.getSemantics(address),
      isSemantics(
        // Tekst zastępczy pustego pola czytnik dostaje razem z etykietą.
        label: 'Adres serwera\nnp. chat.firma.pl',
        isTextField: true,
        isRequired: true,
        isFocused: true,
        isEnabled: true,
        hasEnabledState: true,
        isFocusable: true,
      ),
    );
    semantics.dispose();
  });

  for (final scale in [1.5, 2.0]) {
    testWidgets('wąskie okno 320, tekst ×$scale: bez przepełnień', (
      tester,
    ) async {
      when(() => deps.api.discover(any()))
          .thenThrow(const RcNotAServerException('html'));
      setView(tester, const Size(320, 640), textScale: scale);
      await tester.pumpWidget(entryApp(deps, const ServerPage()));
      await tester.enterText(address, 'http://chat.example.com');
      await tester.tap(find.text('Dalej'));
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(insecure, findsOneWidget);
      expect(
        find.text('Pod tym adresem nie działa serwer Rocket.Chat.'),
        findsOneWidget,
      );
    });
  }

  testWidgets('Tab: pole adresu, potem przycisk', (tester) async {
    await pump(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(hasFocusWithin(find.widgetWithText(RcButton, 'Dalej')), isTrue);
  });
}
