import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import '../support/golden_matrix.dart';

Widget _app(RcThemeBundle theme, Widget child) => MaterialApp(
  theme: buildThemeData(theme),
  themeAnimationDuration: Duration.zero,
  home: Align(alignment: Alignment.topLeft, child: child),
);

Finder get _visual => find.descendant(
  of: find.byType(RcButton),
  matching: find.byType(Container),
);

BoxDecoration _decoration(WidgetTester tester) =>
    tester.widget<Container>(_visual).decoration! as BoxDecoration;

Color _textColor(WidgetTester tester) => tester
    .widget<DefaultTextStyle>(
      find
          .descendant(of: _visual, matching: find.byType(DefaultTextStyle))
          .first,
    )
    .style
    .color!;

void main() {
  group('wymiary (§3.1)', () {
    // Wartości z fuselage Button.styles.scss: padding(16/12/8) − 2 px
    // wewnątrz ramki 1 px, szerokość co najmniej dwie wysokości.
    for (final (size, height, padding, weight) in [
      (RcButtonSize.large, 40.0, 14.0, FontWeight.w500),
      (RcButtonSize.medium, 32.0, 10.0, FontWeight.w700),
      (RcButtonSize.small, 28.0, 6.0, FontWeight.w700),
    ]) {
      testWidgets('${size.name}: wysokość $height, padding $padding', (
        tester,
      ) async {
        await tester.pumpWidget(
          _app(
            RcThemes.light(),
            RcButton(onPressed: () {}, size: size, child: const Text('Ok')),
          ),
        );
        expect(tester.getSize(_visual).height, height);
        expect(tester.getSize(find.byType(RcButton)).height, height);
        final c = tester.widget<Container>(_visual);
        // Ramkę 1 px Container dolicza do tego paddingu przy układzie.
        expect(c.padding, EdgeInsets.symmetric(horizontal: padding));
        expect(tester.getSize(_visual).width, 2 * height);
        expect(_decoration(tester).borderRadius, BorderRadius.circular(4));
        final style = tester
            .widget<DefaultTextStyle>(
              find
                  .descendant(
                    of: _visual,
                    matching: find.byType(DefaultTextStyle),
                  )
                  .first,
            )
            .style;
        expect(style.fontWeight, weight);
      });
    }

    testWidgets('expand: przycisk na całą szerokość rodzica', (tester) async {
      await tester.pumpWidget(
        _app(
          RcThemes.light(),
          SizedBox(
            width: 300,
            child: RcButton(
              onPressed: () {},
              expand: true,
              child: const Text('Ok'),
            ),
          ),
        ),
      );
      expect(tester.getSize(_visual).width, 300);
      // Tekst zostaje na środku.
      expect(
        tester.getCenter(find.text('Ok')).dx,
        tester.getCenter(_visual).dx,
      );
    });

    testWidgets('dotyk: wygląd bez zmian, obszar trafienia co najmniej 48', (
      tester,
    ) async {
      var taps = 0;
      await tester.pumpWidget(
        _app(
          RcThemes.light(metrics: RcMetrics.touch()),
          RcButton(
            onPressed: () => taps++,
            size: RcButtonSize.small,
            child: const Text('x'),
          ),
        ),
      );
      expect(tester.getSize(_visual).height, 28);
      final outer = tester.getSize(find.byType(RcButton));
      expect(outer.height, 48);
      expect(outer.width, greaterThanOrEqualTo(48));
      // Dotknięcie poza wyglądem, ale w obszarze trafienia.
      await tester.tapAt(
        tester.getTopLeft(find.byType(RcButton)) + const Offset(2, 2),
      );
      expect(taps, 1);
    });

    testWidgets('skala 1,5 powiększa przycisk', (tester) async {
      await tester.pumpWidget(
        _app(
          RcThemes.light(metrics: RcMetrics.desktop().scaled(1.5)),
          RcButton(onPressed: () {}, child: const Text('x')),
        ),
      );
      expect(tester.getSize(_visual).height, 60);
    });

    // Napis nie może wychodzić poza przycisk (dawniej stała wysokość ucinała go od dołu).
    for (final size in RcButtonSize.values) {
      testWidgets('${size.name}: tekst 200% mieści się w przycisku', (
        tester,
      ) async {
        await tester.pumpWidget(
          MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(2)),
            child: _app(
              RcThemes.light(),
              RcButton(
                onPressed: () {},
                size: size,
                child: const Text('Wyślij'),
              ),
            ),
          ),
        );
        final box = tester.getRect(_visual);
        final text = tester.renderObject<RenderParagraph>(find.text('Wyślij'));
        // Akapit dostaje wysokość przycisku, a rysuje całą linię: porównanie z wysokością,
        // której naprawdę potrzebuje.
        final needed = text.getMaxIntrinsicHeight(double.infinity);
        expect(text.size.height, greaterThanOrEqualTo(needed));
        final top = text.localToGlobal(Offset.zero).dy;
        expect(top, greaterThanOrEqualTo(box.top));
        expect(top + needed, lessThanOrEqualTo(box.bottom));
        expect(tester.getSize(find.byType(RcButton)).height, box.height);
      });
    }
  });

  group('zachowanie', () {
    testWidgets('dotknięcie i klawisz Enter wywołują onPressed', (
      tester,
    ) async {
      var taps = 0;
      final node = FocusNode();
      addTearDown(node.dispose);
      await tester.pumpWidget(
        _app(
          RcThemes.light(),
          RcButton(
            onPressed: () => taps++,
            focusNode: node,
            child: const Text('x'),
          ),
        ),
      );
      await tester.tap(find.byType(RcButton));
      expect(taps, 1);
      node.requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      expect(taps, 2);
    });

    testWidgets('wyłączony: brak reakcji i kolory disabled', (tester) async {
      await tester.pumpWidget(
        _app(
          RcThemes.light(),
          const RcButton(
            onPressed: null,
            variant: RcButtonVariant.secondary,
            child: Text('x'),
          ),
        ),
      );
      await tester.tap(find.byType(RcButton), warnIfMissed: false);
      expect(
        _decoration(tester).color,
        rcPaletteLight.secondary.backgroundDisabled,
      );
      expect(_textColor(tester), rcPaletteLight.secondary.fontDisabled);
      final semantics = tester.getSemantics(find.byType(RcButton));
      expect(semantics.flagsCollection.isEnabled, isNot(true));
    });

    testWidgets('stany: domyślny, hover, wciśnięty, fokus', (tester) async {
      const v = RcButtonVariant.danger;
      final node = FocusNode();
      addTearDown(node.dispose);
      // Podświetlenie fokusu jak po klawiaturze; ustawione przed budową, bo
      // FocusableActionDetector czyta tryb przy pierwszej klatce.
      FocusManager.instance.highlightStrategy =
          FocusHighlightStrategy.alwaysTraditional;
      addTearDown(
        () => FocusManager.instance.highlightStrategy =
            FocusHighlightStrategy.automatic,
      );
      await tester.pumpWidget(
        _app(
          RcThemes.dark(),
          RcButton(
            onPressed: () {},
            variant: v,
            focusNode: node,
            child: const Text('x'),
          ),
        ),
      );
      final colors = rcPaletteDark.danger;
      expect(_decoration(tester).color, colors.background);
      expect(_textColor(tester), colors.font);
      expect(_decoration(tester).boxShadow, isNull);

      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      await mouse.moveTo(tester.getCenter(find.byType(RcButton)));
      await tester.pump();
      expect(_decoration(tester).color, colors.backgroundHover);

      await mouse.down(tester.getCenter(find.byType(RcButton)));
      await tester.pump();
      expect(_decoration(tester).color, colors.backgroundPress);
      await mouse.up();
      await mouse.moveTo(const Offset(1000, 800));
      await tester.pump();
      expect(_decoration(tester).color, colors.background);

      // Fokus z klawiatury: tło focus, ramka i pierścień 2 px. Zmiana fokusu
      // dochodzi w mikrozadaniu, więc przebudowa wymaga drugiej klatki.
      node.requestFocus();
      await tester.pump();
      await tester.pump();
      final d = _decoration(tester);
      expect(d.color, colors.backgroundFocus);
      expect((d.border! as Border).top.color, rcPaletteDark.strokeHighlight);
      expect(d.boxShadow!.single.color, rcPaletteDark.shadowHighlight);
      expect(d.boxShadow!.single.spreadRadius, 2);
    });
  });

  group('motyw', () {
    testWidgets('zmiana motywu zmienia wygląd bez zmiany widżetu', (
      tester,
    ) async {
      // Ten sam obiekt widżetu w obu motywach.
      final button = RcButton(onPressed: () {}, child: const Text('x'));
      final theme = ValueNotifier(RcThemes.light());
      addTearDown(theme.dispose);
      await tester.pumpWidget(
        ValueListenableBuilder(
          valueListenable: theme,
          builder: (_, t, _) => _app(t, button),
        ),
      );
      expect(_decoration(tester).color, rcPaletteLight.primary.background);
      for (final id in ['dark', 'high-contrast', 'black', 'canary']) {
        final next = RcThemes.byId(id)!;
        theme.value = next;
        await tester.pump();
        expect(
          _decoration(tester).color,
          next.colors.primary.background,
          reason: id,
        );
        expect(_textColor(tester), next.colors.primary.font, reason: id);
      }
      expect(
        tester.widget<Text>(find.text('x')).style,
        isNull,
        reason: 'styl tekstu przychodzi z motywu',
      );
      final style = tester
          .widget<DefaultTextStyle>(
            find
                .descendant(
                  of: _visual,
                  matching: find.byType(DefaultTextStyle),
                )
                .first,
          )
          .style;
      expect(style.fontSize, RcThemes.canaryFontSize);
    });

    testWidgets('kanarek: na ekranie tylko kolory motywu (§2.10)', (
      tester,
    ) async {
      final canary = RcThemes.canary();
      final cleanup = await pumpGoldenMatrix(
        tester,
        theme: canary,
        rows: rcButtonGoldenRows,
      );
      final foreign = await foreignColors(tester, themeColors(canary));
      await cleanup();
      expect(foreign, isEmpty);
      final fixed = await colorsIgnoringTheme(
        tester,
        canary: canary,
        rows: rcButtonGoldenRows,
      );
      expect(fixed, isEmpty);
    });

    testWidgets('kanarek wykrywa kolory na sztywno także między przyciskami', (
      tester,
    ) async {
      // Przy wielu kolorach kanarka foreignColors część z nich tłumaczy
      // złożeniem z przezroczystością; porównanie dwóch kanarków nie.
      final material = {for (final c in Colors.primaries) c.shade500};
      final rows = [
        ...rcButtonGoldenRows,
        GoldenRow(
          'obce',
          (s, _) => s == GoldenState.normal
              ? Wrap(
                  children: [
                    for (final c in material)
                      ColoredBox(
                        color: c,
                        child: const SizedBox(width: 6, height: 6),
                      ),
                  ],
                )
              : const SizedBox.shrink(),
        ),
      ];
      final fixed = await colorsIgnoringTheme(
        tester,
        canary: RcThemes.canary(),
        rows: rows,
      );
      String hex(Color c) =>
          '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';
      expect(
        fixed.map((d) => d.substring(0, 7)).toSet(),
        material.map(hex).toSet(),
      );
    });

    testWidgets('kanarek wykrywa kolor spoza motywu', (tester) async {
      final canary = RcThemes.canary();
      final cleanup = await pumpGoldenMatrix(
        tester,
        theme: canary,
        rows: [
          GoldenRow(
            'obcy',
            (_, _) => const ColoredBox(
              color: Color(0xFF6750A4),
              child: SizedBox(width: 20, height: 20),
            ),
          ),
        ],
        states: const [GoldenState.normal],
      );
      final foreign = await foreignColors(tester, themeColors(canary));
      await cleanup();
      expect(foreign.single, startsWith('#6750a4'));
    });
  });
}

/// Wiersze siatki golden przycisku (też dla testu kanarka).
final rcButtonGoldenRows = [
  for (final v in RcButtonVariant.values)
    GoldenRow(
      v.name,
      (s, node) => RcButton(
        onPressed: s == GoldenState.disabled ? null : () {},
        variant: v,
        focusNode: node,
        child: const Text('Utwórz'),
      ),
    ),
  for (final (v, size) in [
    (RcButtonVariant.primary, RcButtonSize.medium),
    (RcButtonVariant.secondary, RcButtonSize.small),
  ])
    GoldenRow(
      '${v.name} ${size.name}',
      (s, node) => RcButton(
        onPressed: s == GoldenState.disabled ? null : () {},
        variant: v,
        size: size,
        focusNode: node,
        child: const Text('Utwórz'),
      ),
    ),
];
