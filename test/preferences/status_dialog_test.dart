import 'package:flutchat/src/preferences/memory_preferences.dart';
import 'package:flutchat/src/preferences/status_cubit.dart';
import 'package:flutchat/src/preferences/status_dialog.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import '../helpers/fakes.dart';
import '../login/entry_harness.dart';
import 'status_harness.dart';

void main() {
  late FakeStatusApi api;
  late StatusCubit cubit;

  setUp(() {
    api = FakeStatusApi();
    cubit = StatusCubit(
      preferences: MemoryPreferences(testSession().me),
      api: api,
    );
  });

  tearDown(() => cubit.close());

  Future<void> open(
    WidgetTester tester, {
    Size size = const Size(800, 700),
    double textScale = 1,
  }) async {
    setView(tester, size, textScale: textScale);
    await tester.pumpWidget(
      testApp(
        Builder(
          builder: (context) => Center(
            child: RcButton(
              onPressed: () => showStatusDialog(context, cubit),
              child: const Text('Otwórz'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Otwórz'));
    await tester.pumpAndSettle();
  }

  Finder textField() => find.descendant(
    of: find.byType(RcTextField),
    matching: find.byType(EditableText),
  );

  testWidgets('opis z wygaśnięciem po 30 minutach trafia na serwer', (
    tester,
  ) async {
    await open(tester);
    expect(find.text('Ustaw status'), findsOneWidget);

    await tester.enterText(textField(), 'Na spotkaniu');
    await tester.pump();
    await tester.tap(find.bySemanticsLabel(RegExp('^Wyczyść po')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('30 minutach'));
    await tester.pumpAndSettle();
    final before = DateTime.now();
    await tester.tap(find.text('Zapisz'));
    await tester.pumpAndSettle();

    final (presence, text, expiresAt) = api.calls.single;
    expect((presence, text), (UserPresence.online, 'Na spotkaniu'));
    expect(expiresAt!.difference(before).inMinutes, inInclusiveRange(29, 30));
    expect(find.byType(StatusDialog), findsNothing);
  });

  testWidgets('dostępny bez opisu: wygaśnięcie nieaktywne', (tester) async {
    await open(tester);

    Finder duration() => find.bySemanticsLabel(RegExp('^Wyczyść po'));
    expect(
      tester.getSemantics(duration()),
      isSemantics(isButton: true, isEnabled: false),
    );

    // Zmiana obecności włącza wybór czasu.
    await tester.tap(find.bySemanticsLabel(RegExp('^Status:')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Nie przeszkadzać').last);
    await tester.pumpAndSettle();
    expect(
      tester.getSemantics(duration()),
      isSemantics(isButton: true, isEnabled: true),
    );
  });

  testWidgets('Enter w polu zapisuje; błąd zostawia okno z komunikatem', (
    tester,
  ) async {
    api.error = const RcNetworkException('brak sieci');
    await open(tester);

    await tester.enterText(textField(), 'Obiad');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(api.calls, hasLength(1));
    expect(find.byType(StatusDialog), findsOneWidget);
    expect(find.text('Nie udało się zmienić statusu.'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(StatusDialog), findsNothing);
  });

  for (final scale in [1.5, 2.0]) {
    testWidgets('tekst ×$scale na 320 px bez przepełnienia', (tester) async {
      await open(tester, size: const Size(320, 640), textScale: scale);
      expect(tester.takeException(), isNull);
      expect(find.byType(StatusDialog), findsOneWidget);
    });
  }
}
