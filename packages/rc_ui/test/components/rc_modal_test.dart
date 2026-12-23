import 'dart:ui' show Tristate;

import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import '../support/golden_matrix.dart';
import 'ikony.dart';

/// Ekran z przyciskiem otwierającym okno; wyniki w [results].
class _Screen extends StatelessWidget {
  const _Screen({
    required this.results,
    this.node,
    this.dismissible = true,
    this.body,
    this.title = 'Utwórz kanał',
    this.header,
  });

  final List<String?> results;
  final FocusNode? node;
  final bool dismissible;
  final Widget? body;
  final String title;
  final Widget? header;

  @override
  Widget build(BuildContext context) => Center(
    child: RcButton(
      focusNode: node,
      onPressed: () async => results.add(
        await showRcModal<String>(
          context: context,
          dismissible: dismissible,
          builder: (context) => RcModal(
            title: title,
            header: header,
            closeLabel: 'Zamknij',
            actions: [
              RcButton(
                variant: RcButtonVariant.secondary,
                onPressed: () => Navigator.pop(context),
                child: const Text('Anuluj'),
              ),
              RcButton(
                onPressed: () => Navigator.pop(context, 'utworzono'),
                child: const Text('Utwórz'),
              ),
            ],
            child: body ?? const RcTextField(label: 'Nazwa'),
          ),
        ),
      ),
      child: const Text('Otwórz'),
    ),
  );
}

Future<void> _pump(
  WidgetTester tester,
  Widget screen, {
  Size size = const Size(1400, 900),
  RcMetrics? metrics,
  double textScale = 1,
}) async {
  useFixedView(tester, size: size);
  // Po useFixedView, które ustawia skalę 1.
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  await tester.pumpWidget(
    MaterialApp(
      theme: buildThemeData(RcThemes.light(metrics: metrics)),
      themeAnimationDuration: Duration.zero,
      home: Scaffold(body: screen),
    ),
  );
}

Future<void> _open(WidgetTester tester) async {
  await tester.tap(find.text('Otwórz'));
  await tester.pumpAndSettle();
}

Finder get _modal => find.byType(RcModal);

/// Czy nad przyciskami okna jest linia (treść ciągnie się niżej).
bool _footerDivider(WidgetTester tester) => tester
    .widgetList<DecoratedBox>(
      find.ancestor(
        of: find.text('Utwórz'),
        matching: find.byType(DecoratedBox),
      ),
    )
    .any(
      (box) => switch (box.decoration) {
        // Sama linia u góry (ramka okna i przycisków ma wszystkie boki).
        BoxDecoration(border: Border(top: final top, bottom: final bottom)) =>
          top.style != BorderStyle.none &&
              top.width > 0 &&
              bottom.style == BorderStyle.none,
        _ => false,
      },
    );

// Nowa, zmienna lista na każde wywołanie: ekran dopisuje do niej wyniki.
List<String?> _results() => <String?>[];

void main() {
  setUpAll(loadMaterialIcons);

  group('układ (§3.1)', () {
    testWidgets('szeroki ekran: 608 (640 z marginesem), wyśrodkowane', (
      tester,
    ) async {
      await _pump(tester, _Screen(results: _results()));
      await _open(tester);
      final rect = tester.getRect(_modal);
      expect(rect.width, 608);
      expect(rect.center.dx, 700);
      expect(rect.center.dy, 450);
      final d =
          tester
                  .widget<DecoratedBox>(
                    find
                        .descendant(
                          of: _modal,
                          matching: find.byType(DecoratedBox),
                        )
                        .first,
                  )
                  .decoration
              as BoxDecoration;
      expect(d.borderRadius, BorderRadius.circular(8));
      expect(d.color, rcPaletteLight.surfaceLight);
      expect(d.boxShadow, RcShadows.fromColors(rcPaletteLight).elevation2);
      final barrier = tester.widget<ModalBarrier>(
        find.byType(ModalBarrier).last,
      );
      expect(barrier.color, rcPaletteLight.surfaceOverlay);
    });

    testWidgets('odstępy: 24 od ramki, tytuł h2, przyciski 40 co 8', (
      tester,
    ) async {
      await _pump(tester, _Screen(results: _results()));
      await _open(tester);
      final rect = tester.getRect(_modal);
      final title = tester.getRect(find.text('Utwórz kanał'));
      expect(title.left - rect.left, 1 + 24);
      expect(title.top - rect.top, 1 + 24);
      expect(title.height, 32);
      final style = tester.widget<Text>(find.text('Utwórz kanał')).style!;
      expect(style.fontSize, 24);
      // Tytuł okna ma fontDefault (wzorzec modal: rdzenie glifów #2f343d).
      expect(style.color, rcPaletteLight.fontDefault);
      final create = tester.getRect(
        find.ancestor(of: find.text('Utwórz'), matching: find.byType(RcButton)),
      );
      final cancel = tester.getRect(
        find.ancestor(of: find.text('Anuluj'), matching: find.byType(RcButton)),
      );
      expect(rect.right - create.right, 1 + 24);
      expect(rect.bottom - create.bottom, 1 + 24);
      expect(create.left - cancel.right, 8);
      expect(create.height, 40);
      // Pole zaczyna się 24 pod tytułem.
      final label = tester.getRect(find.text('Nazwa'));
      expect(label.top - title.bottom, 24);
      expect(label.left, title.left);
      // Przycisk zamykania 28 przy prawej krawędzi, na wysokości tytułu.
      final close = tester.getRect(find.bySemanticsLabel('Zamknij'));
      expect(close.size, const Size(28, 28));
      expect(rect.right - close.right, 1 + 24);
      expect(close.center.dy, title.center.dy);
    });

    testWidgets('wąski ekran: cały ekran, bez zaokrągleń', (tester) async {
      await _pump(
        tester,
        _Screen(results: _results()),
        size: const Size(390, 844),
      );
      await _open(tester);
      expect(tester.getRect(_modal), const Rect.fromLTWH(0, 0, 390, 844));
      final create = tester.getRect(
        find.ancestor(of: find.text('Utwórz'), matching: find.byType(RcButton)),
      );
      expect(create.bottom, 844 - 24, reason: 'przyciski przy dolnej krawędzi');
    });

    for (final (size, wide) in [
      (const Size(390, 844), false),
      (const Size(1024, 768), true),
    ]) {
      testWidgets(
        'klawiatura ekranowa nie zasłania okna (${size.width.toInt()})',
        (tester) async {
          await _pump(
            tester,
            _Screen(results: _results()),
            size: size,
            metrics: RcMetrics.touch(),
          );
          await _open(tester);
          const keyboard = 400.0;
          tester.view.viewInsets = const FakeViewPadding(bottom: keyboard);
          addTearDown(tester.view.resetViewInsets);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          final visible = size.height - keyboard;
          final rect = tester.getRect(_modal);
          expect(
            rect.bottom,
            lessThanOrEqualTo(wide ? visible - 16 : visible),
            reason: 'okno kończy się nad klawiaturą',
          );
          final create = tester.getRect(find.text('Utwórz'));
          expect(create.bottom, lessThanOrEqualTo(visible));
          expect(find.text('Utwórz').hitTestable(), findsOneWidget);
        },
      );
    }

    testWidgets('długa treść przewija się, przyciski zostają widoczne', (
      tester,
    ) async {
      await _pump(
        tester,
        _Screen(
          results: _results(),
          body: Column(
            children: [for (var i = 0; i < 40; i++) Text('Wiersz $i')],
          ),
        ),
        size: const Size(800, 500),
      );
      await _open(tester);
      expect(tester.takeException(), isNull);
      final rect = tester.getRect(_modal);
      expect(rect.top, greaterThanOrEqualTo(16));
      expect(rect.bottom, lessThanOrEqualTo(500 - 16));
      expect(find.text('Utwórz').hitTestable(), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Wiersz 39'), 100);
      expect(find.text('Wiersz 39').hitTestable(), findsOneWidget);
    });

    testWidgets(
      'nagłówek przypięty: tytuł i nagłówek stoją, treść się przewija',
      (tester) async {
        final long = Column(
          children: [for (var i = 0; i < 40; i++) Text('Wiersz $i')],
        );
        await _pump(
          tester,
          _Screen(
            results: _results(),
            header: const Text('Od aplikacji'),
            body: long,
          ),
          size: const Size(800, 500),
        );
        await _open(tester);
        expect(tester.takeException(), isNull);
        final title = tester.getTopLeft(find.text('Utwórz kanał'));
        final header = tester.getTopLeft(find.text('Od aplikacji'));
        expect(header.dy, greaterThan(title.dy));
        await tester.scrollUntilVisible(find.text('Wiersz 39'), 100);
        expect(find.text('Wiersz 39').hitTestable(), findsOneWidget);
        expect(tester.getTopLeft(find.text('Utwórz kanał')), title);
        expect(tester.getTopLeft(find.text('Od aplikacji')), header);
        expect(find.text('Od aplikacji').hitTestable(), findsOneWidget);
        expect(find.bySemanticsLabel('Zamknij').hitTestable(), findsOneWidget);

        // Bez nagłówka tytuł przewija się z treścią (duży tekst na wąskim ekranie).
        Navigator.of(tester.element(find.text('Wiersz 0'))).pop();
        await tester.pumpAndSettle();
        await _pump(
          tester,
          _Screen(results: _results(), body: long),
          size: const Size(800, 500),
        );
        await _open(tester);
        final before = tester.getTopLeft(find.text('Utwórz kanał'));
        await tester.scrollUntilVisible(find.text('Wiersz 39'), 100);
        expect(
          tester.getTopLeft(find.text('Utwórz kanał')).dy,
          lessThan(before.dy),
        );
      },
    );

    // NAP-05: 320 px i tekst 200% (golden okna zgody linku z przeglądu f11).
    testWidgets('tekst 200% na 320 px: tytuł nie łamie się w środku słowa', (
      tester,
    ) async {
      const title = 'Zalogować się z linku?';
      await _pump(
        tester,
        _Screen(results: _results(), title: title),
        size: const Size(320, 640),
        textScale: 2,
      );
      await _open(tester);
      expect(tester.takeException(), isNull);
      final paragraph = tester.renderObject<RenderParagraph>(
        find.descendant(of: _modal, matching: find.text(title)),
      );
      for (final match in RegExp(r'\S+').allMatches(title)) {
        final boxes = paragraph.getBoxesForSelection(
          TextSelection(baseOffset: match.start, extentOffset: match.end),
        );
        expect(
          boxes.map((b) => b.top).toSet(),
          hasLength(1),
          reason: '„${match[0]}” w jednym wierszu',
        );
      }
      // Bez potrzeby tytuł się nie zmniejsza.
      await tester.tap(find.text('Anuluj'));
      await tester.pumpAndSettle();
      tester.platformDispatcher.textScaleFactorTestValue = 1;
      await _open(tester);
      final size = tester
          .widget<Text>(find.descendant(of: _modal, matching: find.text(title)))
          .style
          ?.fontSize;
      expect(size, RcTypography.of(tester.element(_modal)).h2.fontSize);
    });

    testWidgets('treść pod zgięciem: widoczny pasek i linia nad przyciskami', (
      tester,
    ) async {
      await _pump(
        tester,
        _Screen(
          results: _results(),
          body: Column(
            children: [for (var i = 0; i < 40; i++) Text('Wiersz $i')],
          ),
        ),
        size: const Size(800, 500),
      );
      await _open(tester);
      final scrollbar = tester.widget<Scrollbar>(
        find.descendant(of: _modal, matching: find.byType(Scrollbar)),
      );
      expect(scrollbar.thumbVisibility, isTrue);
      expect(_footerDivider(tester), isTrue);
      await tester.scrollUntilVisible(find.text('Wiersz 39'), 100);
      await tester.pumpAndSettle();
      expect(_footerDivider(tester), isFalse);
    });

    // Pasek i linia dotyczą przewijania samego okna, a nie list w jego treści.
    testWidgets('przewinięcie listy w treści nie zmienia paska ani linii', (
      tester,
    ) async {
      final inner = ScrollController();
      addTearDown(inner.dispose);
      await _pump(
        tester,
        _Screen(
          results: _results(),
          body: SingleChildScrollView(
            controller: inner,
            scrollDirection: Axis.horizontal,
            child: const SizedBox(width: 3000, height: 40),
          ),
        ),
      );
      await _open(tester);
      inner.jumpTo(100);
      await tester.pumpAndSettle();
      expect(_footerDivider(tester), isFalse);
      final scrollbar = tester.widget<Scrollbar>(
        find.descendant(of: _modal, matching: find.byType(Scrollbar)).first,
      );
      expect(scrollbar.thumbVisibility, isNot(isTrue));
    });

    testWidgets('lista w treści na końcu: linia zostaje, gdy okno ma więcej', (
      tester,
    ) async {
      final inner = ScrollController();
      addTearDown(inner.dispose);
      await _pump(
        tester,
        _Screen(
          results: _results(),
          body: Column(
            children: [
              SingleChildScrollView(
                controller: inner,
                scrollDirection: Axis.horizontal,
                child: const SizedBox(width: 3000, height: 40),
              ),
              for (var i = 0; i < 40; i++) Text('Wiersz $i'),
            ],
          ),
        ),
        size: const Size(800, 500),
      );
      await _open(tester);
      inner.jumpTo(inner.position.maxScrollExtent);
      await tester.pumpAndSettle();
      expect(_footerDivider(tester), isTrue);
    });

    testWidgets('krótka treść: bez paska i bez linii', (tester) async {
      await _pump(tester, _Screen(results: _results()));
      await _open(tester);
      final scrollbar = find.descendant(
        of: _modal,
        matching: find.byType(Scrollbar),
      );
      for (final element in scrollbar.evaluate()) {
        expect((element.widget as Scrollbar).thumbVisibility, isNot(isTrue));
      }
      expect(_footerDivider(tester), isFalse);
    });

    testWidgets('skala 1,5, długi tytuł i przyciski na wąskim ekranie', (
      tester,
    ) async {
      await _pump(
        tester,
        _Screen(
          results: _results(),
          title: List.filled(6, 'Bardzo długi tytuł okna').join(' '),
        ),
        size: const Size(320, 640),
        metrics: RcMetrics.touch(),
        textScale: 1.5,
      );
      await _open(tester);
      expect(tester.takeException(), isNull);
      // Tytuł nie wchodzi pod przycisk zamykania.
      final title = tester.getRect(find.byType(Text).first);
      final close = tester.getRect(find.bySemanticsLabel('Zamknij'));
      expect(title.right, lessThanOrEqualTo(close.left + 10));
    });
  });

  group('zachowanie', () {
    testWidgets('przyciski zwracają wynik i zamykają', (tester) async {
      final results = <String?>[];
      await _pump(tester, _Screen(results: results));
      await _open(tester);
      await tester.tap(find.text('Utwórz'));
      await tester.pumpAndSettle();
      expect(find.byType(RcModal), findsNothing);
      await _open(tester);
      await tester.tap(find.bySemanticsLabel('Zamknij'));
      await tester.pumpAndSettle();
      expect(find.byType(RcModal), findsNothing);
      expect(results, ['utworzono', null]);
    });

    testWidgets('Esc i zasłona zamykają, gdy wolno', (tester) async {
      final results = <String?>[];
      await _pump(tester, _Screen(results: results));
      await _open(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(RcModal), findsNothing);
      await _open(tester);
      await tester.tapAt(const Offset(20, 20));
      await tester.pumpAndSettle();
      expect(find.byType(RcModal), findsNothing);
      expect(results, [null, null]);
    });

    testWidgets('dismissible: false — Esc i zasłona nie zamykają', (
      tester,
    ) async {
      await _pump(tester, _Screen(results: _results(), dismissible: false));
      await _open(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(20, 20));
      await tester.pumpAndSettle();
      expect(find.byType(RcModal), findsOneWidget);
      // Przycisk zamykania nadal działa.
      await tester.tap(find.bySemanticsLabel('Zamknij'));
      await tester.pumpAndSettle();
      expect(find.byType(RcModal), findsNothing);
    });

    testWidgets('Tab nie wychodzi poza okno; fokus wraca do przycisku', (
      tester,
    ) async {
      final node = FocusNode();
      addTearDown(node.dispose);
      await _pump(tester, _Screen(results: _results(), node: node));
      node.requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.byType(RcModal), findsOneWidget);

      for (var i = 0; i < 12; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        final focused = FocusManager.instance.primaryFocus!.context!;
        expect(
          find
              .descendant(of: _modal, matching: find.byWidget(focused.widget))
              .evaluate(),
          isNotEmpty,
          reason: 'krok $i: fokus poza oknem',
        );
        expect(node.hasFocus, isFalse);
      }
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(node.hasPrimaryFocus, isTrue);
    });

    testWidgets('domyślna etykieta zamykania z lokalizacji Material', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      useFixedView(tester);
      await tester.pumpWidget(
        MaterialApp(
          theme: buildThemeData(RcThemes.light()),
          home: Builder(
            builder: (context) => RcButton(
              onPressed: () => showRcModal<void>(
                context: context,
                builder: (_) =>
                    const RcModal(title: 'Tytuł', child: Text('Treść')),
              ),
              child: const Text('Otwórz'),
            ),
          ),
        ),
      );
      await _open(tester);
      expect(find.bySemanticsLabel('Close'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('semantyka: nazwany obszar i nagłówek', (tester) async {
      final handle = tester.ensureSemantics();
      await _pump(tester, _Screen(results: _results()));
      await _open(tester);
      final data = tester.getSemantics(_modal).getSemanticsData();
      expect(data.label, 'Utwórz kanał');
      expect(data.flagsCollection.scopesRoute, isTrue);
      expect(data.flagsCollection.namesRoute, isTrue);
      final title = tester
          .getSemantics(find.text('Utwórz kanał'))
          .getSemanticsData();
      expect(title.flagsCollection.isHeader, isTrue);
      final close = tester
          .getSemantics(find.bySemanticsLabel('Zamknij'))
          .getSemanticsData();
      expect(close.flagsCollection.isButton, isTrue);
      expect(close.flagsCollection.isEnabled, Tristate.none);
      handle.dispose();
    });
  });

  testWidgets('kanarek: na ekranie tylko kolory motywu (§2.10)', (
    tester,
  ) async {
    final canary = RcThemes.canary();
    final cleanup = await pumpGoldenMatrix(
      tester,
      theme: canary,
      rows: rcModalGoldenRows,
    );
    final foreign = await foreignColors(tester, themeColors(canary));
    await cleanup();
    expect(foreign, isEmpty);
    final fixed = await colorsIgnoringTheme(
      tester,
      canary: canary,
      rows: rcModalGoldenRows,
    );
    expect(fixed, isEmpty);
  });
}

/// Okno z treścią w stanach przycisku zamykania (też dla testu kanarka).
final rcModalGoldenRows = [
  GoldenRow(
    'okno',
    (s, node) => SizedBox(
      width: 320,
      child: RcModal(
        title: 'Utwórz kanał',
        closeLabel: 'Zamknij',
        onClose: () {},
        actions: [
          RcButton(
            variant: RcButtonVariant.secondary,
            onPressed: () {},
            child: const Text('Anuluj'),
          ),
          RcButton(
            focusNode: node,
            onPressed: s == GoldenState.disabled ? null : () {},
            child: const Text('Utwórz'),
          ),
        ],
        child: const Text('Kanał widzą wszyscy członkowie zespołu.'),
      ),
    ),
  ),
];
