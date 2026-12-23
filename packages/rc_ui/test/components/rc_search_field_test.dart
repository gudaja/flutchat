import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import '../support/golden_matrix.dart';
import 'ikony.dart';
import 'rc_text_field_test.dart' show rcFieldGoldenStates;

Widget _app(Widget child, {Map<Type, Action<Intent>> actions = const {}}) =>
    MaterialApp(
      theme: buildThemeData(RcThemes.light()),
      home: Actions(
        actions: actions,
        child: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(width: 300, child: child),
        ),
      ),
    );

Finder get _clear => find.bySemanticsLabel('Wyczyść');

void main() {
  setUpAll(loadMaterialIcons);

  testWidgets('lupa w pustym polu, przycisk czyszczenia po wpisaniu', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final changes = <String>[];
    await tester.pumpWidget(
      _app(RcSearchField(clearLabel: 'Wyczyść', onChanged: changes.add)),
    );
    expect(find.byIcon(RcIcons.magnifier), findsOneWidget);
    expect(_clear, findsNothing);

    await tester.enterText(find.byType(TextField), 'flu');
    await tester.pump();
    expect(find.byIcon(RcIcons.magnifier), findsNothing);
    expect(_clear, findsOneWidget);

    await tester.tap(_clear);
    await tester.pump();
    expect(find.text('flu'), findsNothing);
    expect(changes.last, '');
    expect(find.byIcon(RcIcons.magnifier), findsOneWidget);
    handle.dispose();
  });

  testWidgets('Esc czyści niepuste pole, a przy pustym idzie wyżej', (
    tester,
  ) async {
    var dismissed = 0;
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      _app(
        RcSearchField(clearLabel: 'Wyczyść', controller: controller),
        actions: {
          DismissIntent: CallbackAction<DismissIntent>(
            onInvoke: (_) => dismissed++,
          ),
        },
      ),
    );
    await tester.enterText(find.byType(TextField), 'abc');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(controller.text, isEmpty);
    expect(dismissed, 0);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    expect(dismissed, 1);
  });

  testWidgets('etykieta dostępności i akcja wyszukiwania na klawiaturze', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final submitted = <String>[];
    await tester.pumpWidget(
      _app(
        RcSearchField(
          clearLabel: 'Wyczyść',
          label: 'Szukaj pokoi',
          onSubmitted: submitted.add,
        ),
      ),
    );
    final data = tester.getSemantics(find.byType(TextField));
    expect(data.label, 'Szukaj pokoi');
    expect(
      tester.widget<TextField>(find.byType(TextField)).textInputAction,
      TextInputAction.search,
    );
    await tester.enterText(find.byType(TextField), 'x');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    expect(submitted, ['x']);
    handle.dispose();
  });

  testWidgets('podpowiedź powtarzająca nazwę pola czytana raz', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      _app(
        const Column(
          children: [
            RcSearchField(
              clearLabel: 'Wyczyść',
              label: 'Szukaj',
              placeholder: 'Szukaj',
            ),
            RcSearchField(
              clearLabel: 'Wyczyść',
              label: 'Szukaj pokoju',
              placeholder: 'Szukaj pokoju (Ctrl+K)',
            ),
            RcSearchField(
              clearLabel: 'Wyczyść',
              label: 'Wątki',
              placeholder: 'Szukaj',
            ),
          ],
        ),
      ),
    );
    final labels = [
      for (final field in find.byType(TextField).evaluate())
        tester.getSemantics(find.byWidget(field.widget)).label,
    ];
    expect(labels, ['Szukaj', 'Szukaj pokoju', 'Wątki\nSzukaj']);
    // Podpowiedź nadal widać.
    expect(find.text('Szukaj pokoju (Ctrl+K)'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('małe pole: wysokość 28 jak w pasku nawigacji', (tester) async {
    await tester.pumpWidget(
      _app(
        const RcSearchField(clearLabel: 'Wyczyść', size: RcTextFieldSize.small),
      ),
    );
    expect(tester.getSize(find.byType(RcTextField)).height, 28);
  });

  testWidgets('kanarek: na ekranie tylko kolory motywu (§2.10)', (
    tester,
  ) async {
    final canary = RcThemes.canary();
    final cleanup = await pumpGoldenMatrix(
      tester,
      theme: canary,
      rows: rcSearchFieldGoldenRows,
      states: rcFieldGoldenStates,
    );
    final foreign = await foreignColors(tester, themeColors(canary));
    await cleanup();
    expect(foreign, isEmpty);
    final fixed = await colorsIgnoringTheme(
      tester,
      canary: canary,
      rows: rcSearchFieldGoldenRows,
      states: rcFieldGoldenStates,
    );
    expect(fixed, isEmpty);
  });
}

// Wspólny dla wszystkich komórek; żyje przez cały przebieg testów.
final _query = TextEditingController(text: 'flut');

/// Wiersze siatki golden pola szukania (też dla testu kanarka).
final rcSearchFieldGoldenRows = [
  for (final size in RcTextFieldSize.values) ...[
    GoldenRow(
      'pusty ${size.name}',
      (s, node) => SizedBox(
        width: 240,
        child: RcSearchField(
          clearLabel: 'Wyczyść',
          focusNode: node,
          size: size,
          enabled: s != GoldenState.disabled,
          placeholder: 'Szukaj pokoi',
        ),
      ),
    ),
    GoldenRow(
      'tekst ${size.name}',
      (s, node) => SizedBox(
        width: 240,
        child: RcSearchField(
          clearLabel: 'Wyczyść',
          focusNode: node,
          size: size,
          controller: _query,
          enabled: s != GoldenState.disabled,
        ),
      ),
    ),
  ],
];
