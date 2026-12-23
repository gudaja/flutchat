import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import '../support/golden_matrix.dart';
import 'ikony.dart';
import 'rc_text_field_test.dart' show rcFieldGoldenStates;

Widget _app(Widget child) => MaterialApp(
  theme: buildThemeData(RcThemes.light()),
  home: Align(
    alignment: Alignment.topLeft,
    child: SizedBox(width: 300, child: child),
  ),
);

TextField _field(WidgetTester tester) =>
    tester.widget<TextField>(find.byType(TextField));

void main() {
  setUpAll(loadMaterialIcons);

  testWidgets('ukryte domyślnie, przycisk pokazuje i ukrywa treść', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      _app(
        const RcPasswordField(
          label: 'Hasło',
          showLabel: 'Pokaż hasło',
          hideLabel: 'Ukryj hasło',
        ),
      ),
    );
    expect(_field(tester).obscureText, isTrue);
    // Ikona pokazuje stan jak w oryginale: ukryte hasło to przekreślone oko.
    expect(find.byIcon(RcIcons.eyeOff), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Pokaż hasło'));
    await tester.pump();
    expect(_field(tester).obscureText, isFalse);
    expect(find.byIcon(RcIcons.eye), findsOneWidget);
    final button = tester.getSemantics(find.bySemanticsLabel('Ukryj hasło'));
    expect(button.getSemanticsData().flagsCollection.isButton, isTrue);

    await tester.tap(find.bySemanticsLabel('Ukryj hasło'));
    await tester.pump();
    expect(_field(tester).obscureText, isTrue);
    handle.dispose();
  });

  testWidgets('przycisk działa z klawiatury (Tab, Enter)', (tester) async {
    final node = FocusNode();
    addTearDown(node.dispose);
    await tester.pumpWidget(
      _app(
        RcPasswordField(
          focusNode: node,
          showLabel: 'Pokaż hasło',
          hideLabel: 'Ukryj hasło',
        ),
      ),
    );
    node.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(_field(tester).obscureText, isFalse);
  });

  testWidgets('podpowiedzi dla menedżera haseł i brak autokorekty', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        const RcPasswordField(
          showLabel: 'Pokaż hasło',
          hideLabel: 'Ukryj hasło',
        ),
      ),
    );
    final f = _field(tester);
    expect(f.autofillHints, [AutofillHints.password]);
    expect(f.autocorrect, isFalse);
    expect(f.enableSuggestions, isFalse);
    expect(f.keyboardType, TextInputType.visiblePassword);

    await tester.pumpWidget(
      _app(
        const RcPasswordField(
          showLabel: 'Pokaż hasło',
          hideLabel: 'Ukryj hasło',
          autofillHints: [AutofillHints.newPassword],
        ),
      ),
    );
    expect(_field(tester).autofillHints, [AutofillHints.newPassword]);
  });

  testWidgets('wyłączone pole: przycisk nieaktywny', (tester) async {
    await tester.pumpWidget(
      _app(
        const RcPasswordField(
          enabled: false,
          showLabel: 'Pokaż hasło',
          hideLabel: 'Ukryj hasło',
        ),
      ),
    );
    await tester.tap(find.byIcon(RcIcons.eyeOff), warnIfMissed: false);
    await tester.pump();
    expect(_field(tester).obscureText, isTrue);
  });

  testWidgets('kanarek: na ekranie tylko kolory motywu (§2.10)', (
    tester,
  ) async {
    final canary = RcThemes.canary();
    final cleanup = await pumpGoldenMatrix(
      tester,
      theme: canary,
      rows: rcPasswordFieldGoldenRows,
      states: rcFieldGoldenStates,
    );
    final foreign = await foreignColors(tester, themeColors(canary));
    await cleanup();
    expect(foreign, isEmpty);
    final fixed = await colorsIgnoringTheme(
      tester,
      canary: canary,
      rows: rcPasswordFieldGoldenRows,
      states: rcFieldGoldenStates,
    );
    expect(fixed, isEmpty);
  });
}

// Wspólny dla wszystkich komórek; żyje przez cały przebieg testów.
final _secret = TextEditingController(text: 'tajne-haslo');

/// Wiersze siatki golden pola hasła (też dla testu kanarka).
final rcPasswordFieldGoldenRows = [
  GoldenRow(
    'hasło',
    (s, node) => SizedBox(
      width: 240,
      child: RcPasswordField(
        focusNode: node,
        controller: _secret,
        enabled: s != GoldenState.disabled,
        label: 'Hasło',
        showLabel: 'Pokaż hasło',
        hideLabel: 'Ukryj hasło',
      ),
    ),
  ),
  GoldenRow(
    'błąd',
    (s, node) => SizedBox(
      width: 240,
      child: RcPasswordField(
        focusNode: node,
        enabled: s != GoldenState.disabled,
        placeholder: 'Hasło',
        errorText: 'Nieprawidłowe hasło',
        showLabel: 'Pokaż hasło',
        hideLabel: 'Ukryj hasło',
      ),
    ),
  ),
];
