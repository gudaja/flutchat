import 'dart:ui' show SemanticsAction, Tristate;

import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import '../support/golden_matrix.dart';
import 'ikony.dart';

Widget _app(RcThemeBundle theme, Widget child, {double width = 400}) =>
    MaterialApp(
      theme: buildThemeData(theme),
      themeAnimationDuration: Duration.zero,
      home: SingleChildScrollView(
        child: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(width: width, child: child),
        ),
      ),
    );

/// Prostokąt z ramką pola (pierwszy Container z dekoracją pod RcTextField).
Finder get _box => find
    .descendant(
      of: find.byType(RcTextField),
      matching: find.byWidgetPredicate(
        (w) =>
            w is Container &&
            w.decoration is BoxDecoration &&
            (w.decoration! as BoxDecoration).border != null,
      ),
    )
    .first;

BoxDecoration _decoration(WidgetTester tester) =>
    tester.widget<Container>(_box).decoration! as BoxDecoration;

Color _borderColor(WidgetTester tester) =>
    (_decoration(tester).border! as Border).top.color;

void main() {
  setUpAll(loadMaterialIcons);

  group('wymiary (§3.1)', () {
    for (final (size, height, padding) in [
      (RcTextFieldSize.regular, 40.0, 16.0),
      (RcTextFieldSize.small, 28.0, 8.0),
    ]) {
      testWidgets('${size.name}: wysokość $height, padding $padding', (
        tester,
      ) async {
        await tester.pumpWidget(
          _app(
            RcThemes.light(),
            RcTextField(placeholder: 'Szukaj', size: size),
          ),
        );
        expect(tester.getSize(_box).height, height);
        expect(tester.getSize(_box).width, 400);
        final c = tester.widget<Container>(_box);
        expect(c.padding, EdgeInsets.symmetric(horizontal: padding));
        expect(_decoration(tester).borderRadius, BorderRadius.circular(4));
        expect((_decoration(tester).border! as Border).top.width, 1);
      });
    }

    testWidgets('etykieta 8 nad polem, opis 4 pod nim', (tester) async {
      await tester.pumpWidget(
        _app(
          RcThemes.light(),
          const RcTextField(label: 'Nazwa', description: 'Bez spacji'),
        ),
      );
      final label = tester.getRect(find.text('Nazwa'));
      final box = tester.getRect(_box);
      final hint = tester.getRect(find.text('Bez spacji'));
      expect(box.top - label.bottom, 8);
      expect(hint.top - box.bottom, 4);
      expect(label.height, 20);
      expect(hint.height, 16);
    });

    testWidgets('skala tekstu 1,5 i wąskie pole: bez przepełnienia', (
      tester,
    ) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final long = List.filled(12, 'bardzo długi tekst').join(' ');
      await tester.pumpWidget(
        _app(
          RcThemes.light(),
          RcTextField(
            label: long,
            placeholder: long,
            description: long,
            isRequired: true,
            leading: const Icon(RcIcons.magnifier),
            trailing: const Icon(RcIcons.hashtag),
          ),
          width: 120,
        ),
      );
      expect(tester.takeException(), isNull);
      // Pole rośnie z tekstem zamiast go przycinać.
      expect(tester.getSize(_box).height, greaterThan(40));
    });
  });

  group('stany i tokeny (§3.1)', () {
    testWidgets('spoczynek, hover, fokus, błąd, wyłączone', (tester) async {
      final node = FocusNode();
      addTearDown(node.dispose);
      final error = ValueNotifier<String?>(null);
      addTearDown(error.dispose);
      final enabled = ValueNotifier(true);
      addTearDown(enabled.dispose);
      await tester.pumpWidget(
        _app(
          RcThemes.light(),
          ListenableBuilder(
            listenable: Listenable.merge([error, enabled]),
            builder: (_, _) => RcTextField(
              focusNode: node,
              placeholder: 'x',
              errorText: error.value,
              enabled: enabled.value,
            ),
          ),
        ),
      );
      const p = rcPaletteLight;
      expect(_decoration(tester).color, p.surfaceLight);
      expect(_borderColor(tester), p.strokeLight);
      expect(_decoration(tester).boxShadow, isNull);

      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      await mouse.moveTo(tester.getCenter(_box));
      await tester.pump();
      expect(_borderColor(tester), p.strokeDark);
      await mouse.moveTo(const Offset(700, 500));
      await tester.pump();

      node.requestFocus();
      await tester.pump();
      expect(_borderColor(tester), p.strokeHighlight);
      final ring = _decoration(tester).boxShadow!.single;
      expect(ring.color, p.shadowHighlight);
      expect(ring.spreadRadius, 2);

      error.value = 'Błąd';
      await tester.pump();
      expect(_borderColor(tester), p.strokeError);
      expect(_decoration(tester).boxShadow!.single.color, p.shadowDanger);
      final errorText = tester.widget<Text>(find.text('Błąd'));
      expect(errorText.style!.color, p.fontDanger);

      enabled.value = false;
      error.value = null;
      await tester.pump();
      expect(_decoration(tester).color, p.surfaceDisabled);
      expect(_decoration(tester).boxShadow, isNull);
      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.enabled, isFalse);
      expect(field.style!.color, p.fontDisabled);
    });

    testWidgets('wysoki kontrast: ramka w spoczynku strokeDark (§4.3)', (
      tester,
    ) async {
      await tester.pumpWidget(
        _app(RcThemes.highContrast(), const RcTextField()),
      );
      expect(_borderColor(tester), rcPaletteHighContrast.strokeDark);
    });

    testWidgets('tekst i placeholder z typografii i palety', (tester) async {
      await tester.pumpWidget(
        _app(RcThemes.dark(), const RcTextField(placeholder: 'x')),
      );
      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.style!.color, rcPaletteDark.fontTitlesLabels);
      expect(field.style!.fontSize, 14);
      expect(field.decoration!.hintStyle!.color, rcPaletteDark.fontHint);
      expect(field.cursorColor, rcPaletteDark.strokeHighlight);
    });
  });

  group('zachowanie', () {
    testWidgets('pisanie, onChanged i onSubmitted', (tester) async {
      final changes = <String>[];
      final submitted = <String>[];
      await tester.pumpWidget(
        _app(
          RcThemes.light(),
          RcTextField(onChanged: changes.add, onSubmitted: submitted.add),
        ),
      );
      await tester.enterText(find.byType(TextField), 'abc');
      expect(changes.last, 'abc');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      expect(submitted, ['abc']);
    });

    testWidgets('kliknięcie w margines pola ustawia fokus', (tester) async {
      final node = FocusNode();
      addTearDown(node.dispose);
      await tester.pumpWidget(
        _app(RcThemes.light(), RcTextField(focusNode: node)),
      );
      // Lewy margines 16 px leży poza TextField.
      await tester.tapAt(tester.getTopLeft(_box) + const Offset(4, 20));
      await tester.pump();
      expect(node.hasFocus, isTrue);
    });

    testWidgets('semantyka: etykieta, opis, wymagane', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        _app(
          RcThemes.light(),
          const RcTextField(
            label: 'Nazwa',
            description: 'Bez spacji',
            isRequired: true,
          ),
        ),
      );
      final node = tester.getSemantics(find.byType(TextField));
      final data = node.getSemanticsData();
      expect(data.flagsCollection.isTextField, isTrue);
      expect(data.label, 'Nazwa');
      expect(data.hint, 'Bez spacji');
      expect(data.flagsCollection.isRequired, Tristate.isTrue);
      // Gwiazdka i opis nie są czytane drugi raz.
      expect(find.bySemanticsLabel(RegExp(r'\*')), findsNothing);
      handle.dispose();
    });

    testWidgets('czytnik widzi jeden element: samo pole, bez obwódki', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        _app(
          RcThemes.light(),
          const RcTextField(
            label: 'Nazwa',
            leading: Icon(RcIcons.magnifier),
            trailing: Icon(RcIcons.hashtag),
          ),
        ),
      );
      // Kliknięcie w margines to udogodnienie dla myszy i dotyku; jako
      // osobny węzeł z akcją „dotknij” byłby pustym przystankiem czytnika.
      final tappable = find.semantics.byAction(SemanticsAction.tap);
      expect(tappable, findsOne);
      expect(
        tappable
            .evaluate()
            .single
            .getSemanticsData()
            .flagsCollection
            .isTextField,
        isTrue,
      );
      handle.dispose();
    });

    testWidgets('błąd zastępuje opis także w semantyce', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        _app(
          RcThemes.light(),
          const RcTextField(
            semanticLabel: 'Nazwa',
            description: 'Bez spacji',
            errorText: 'Zajęta',
          ),
        ),
      );
      final data = tester.getSemantics(find.byType(TextField));
      expect(data.label, 'Nazwa');
      expect(data.hint, 'Zajęta');
      expect(find.text('Bez spacji'), findsNothing);
      handle.dispose();
    });
  });

  group('motyw', () {
    testWidgets('kanarek: na ekranie tylko kolory motywu (§2.10)', (
      tester,
    ) async {
      final canary = RcThemes.canary();
      final cleanup = await pumpGoldenMatrix(
        tester,
        theme: canary,
        rows: rcTextFieldGoldenRows,
        states: rcFieldGoldenStates,
      );
      final foreign = await foreignColors(tester, themeColors(canary));
      await cleanup();
      expect(foreign, isEmpty);
      final fixed = await colorsIgnoringTheme(
        tester,
        canary: canary,
        rows: rcTextFieldGoldenRows,
        states: rcFieldGoldenStates,
      );
      expect(fixed, isEmpty);
    });
  });
}

/// Stany pól w goldenach: wciśnięcie pola tekstowego nie ma osobnego wyglądu.
const rcFieldGoldenStates = [
  GoldenState.normal,
  GoldenState.hover,
  GoldenState.focus,
  GoldenState.disabled,
];

// Wspólny dla wszystkich komórek; żyje przez cały przebieg testów.
final _value = TextEditingController(text: 'flutchat');

Widget _sized(Widget child) => SizedBox(width: 240, child: child);

/// Wiersze siatki golden pola tekstowego (też dla testu kanarka).
final rcTextFieldGoldenRows = [
  GoldenRow(
    'etykieta',
    (s, node) => _sized(
      RcTextField(
        focusNode: node,
        enabled: s != GoldenState.disabled,
        label: 'Nazwa',
        isRequired: true,
        placeholder: 'np. zespol',
        description: 'Bez spacji',
        trailing: const Icon(RcIcons.hashtag),
      ),
    ),
  ),
  GoldenRow(
    'wartość',
    (s, node) => _sized(
      RcTextField(
        focusNode: node,
        enabled: s != GoldenState.disabled,
        controller: _value,
      ),
    ),
  ),
  GoldenRow(
    'błąd',
    (s, node) => _sized(
      RcTextField(
        focusNode: node,
        enabled: s != GoldenState.disabled,
        placeholder: 'Temat',
        errorText: 'Za długi',
      ),
    ),
  ),
  GoldenRow(
    'small',
    (s, node) => _sized(
      RcTextField(
        focusNode: node,
        enabled: s != GoldenState.disabled,
        size: RcTextFieldSize.small,
        placeholder: 'Szukaj',
        leading: const Icon(RcIcons.magnifier),
      ),
    ),
  ),
];
