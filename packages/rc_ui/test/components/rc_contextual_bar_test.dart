import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import '../support/golden_matrix.dart';
import 'podstawy_support.dart';

RcContextualBar _bar({
  String title = 'Członkowie',
  bool back = false,
  bool actions = false,
  Widget? footer,
  VoidCallback? onClose,
  VoidCallback? onBack,
}) => RcContextualBar(
  title: title,
  icon: RcIcons.members,
  onBack: back ? onBack ?? () {} : null,
  backLabel: 'Wstecz',
  onClose: onClose ?? () {},
  closeLabel: 'Zamknij',
  actions: [
    if (actions)
      RcIconButton(
        icon: RcIcons.bell,
        semanticLabel: 'Obserwuj',
        onPressed: () {},
      ),
  ],
  footer: footer,
  child: const Center(child: Text('Treść panelu')),
);

Widget _sized(Widget child, {double width = 380, double height = 300}) =>
    SizedBox(width: width, height: height, child: child);

/// Treść z polem tekstowym i listą, której stan ma przetrwać panel.
class _Content extends StatelessWidget {
  const _Content({required this.controller, required this.scroll});

  final TextEditingController controller;
  final ScrollController scroll;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Expanded(
        child: ListView.builder(
          controller: scroll,
          itemCount: 100,
          itemBuilder: (_, i) => SizedBox(height: 40, child: Text('Wiersz $i')),
        ),
      ),
      TextField(controller: controller),
    ],
  );
}

void main() {
  testWidgets('nagłówek 44 z linią, odstęp 16, ikona i tytuł p2b', (
    tester,
  ) async {
    useFixedView(tester);
    await tester.pumpWidget(rcApp(RcThemes.light(), _sized(_bar())));
    final panel = tester.getRect(find.byType(RcContextualBar));
    final icon = tester.getRect(find.byIcon(RcIcons.members));
    final close = tester.getRect(find.byType(RcIconButton));
    final title = tester.getRect(find.text('Członkowie'));
    // Linia 1 od strony treści pokoju, potem odstęp 16.
    expect(icon.left - panel.left, 17);
    expect(icon.center.dy - panel.top, 21.5);
    expect(title.left - icon.right, 8);
    expect(panel.right - close.right, 16);
    expect(close.size, const Size.square(28));
    final text = tester.widget<Text>(find.text('Członkowie'));
    expect(text.style!.fontWeight, FontWeight.w700);
    expect(text.style!.fontSize, 14);
    expect(text.style!.color, rcPaletteLight.fontTitlesLabels);
    // Treść zaczyna się pod linią nagłówka (44).
    final content = tester.getRect(find.byType(Center).last);
    expect(content.top - panel.top, 44);
  });

  testWidgets('wstecz zastępuje ikonę; akcje przed zamknięciem', (
    tester,
  ) async {
    var back = 0;
    var closed = 0;
    await tester.pumpWidget(
      rcApp(
        RcThemes.light(),
        _sized(
          _bar(
            back: true,
            actions: true,
            onBack: () => back++,
            onClose: () => closed++,
          ),
        ),
      ),
    );
    expect(find.byIcon(RcIcons.members), findsNothing);
    final buttons = tester
        .widgetList<RcIconButton>(find.byType(RcIconButton))
        .map((b) => b.semanticLabel);
    expect(buttons, ['Wstecz', 'Obserwuj', 'Zamknij']);
    await tester.tap(find.bySemanticsLabel('Wstecz'));
    await tester.tap(find.bySemanticsLabel('Zamknij'));
    expect((back, closed), (1, 1));
  });

  testWidgets('tytuł to nagłówek dla czytnika ekranu', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(rcApp(RcThemes.light(), _sized(_bar())));
    expect(
      tester.getSemantics(find.text('Członkowie')).flagsCollection.isHeader,
      isTrue,
    );
    handle.dispose();
  });

  testWidgets('stopka pod treścią z odstępem 16', (tester) async {
    await tester.pumpWidget(
      rcApp(
        RcThemes.light(),
        _sized(
          _bar(
            footer: RcButton(onPressed: () {}, child: const Text('Dodaj')),
          ),
        ),
      ),
    );
    final panel = tester.getRect(find.byType(RcContextualBar));
    final button = tester.getRect(find.byType(RcButton));
    expect(panel.bottom - button.bottom, 16);
    expect(panel.right - button.right, 16);
  });

  testWidgets('Tab przechodzi po całej treści, zanim wejdzie do stopki', (
    tester,
  ) async {
    final fields = [for (var i = 0; i < 6; i++) FocusNode()];
    final footer = FocusNode();
    addTearDown(() {
      for (final node in [...fields, footer]) {
        node.dispose();
      }
    });
    await tester.pumpWidget(
      rcApp(
        RcThemes.light(),
        _sized(
          RcContextualBar(
            title: 'Edycja',
            footer: RcButton(
              focusNode: footer,
              onPressed: () {},
              child: const Text('Anuluj'),
            ),
            // Pole ucięte przez dół listy leży na wysokości stopki.
            child: ListView(
              children: [
                for (final node in fields)
                  Padding(
                    padding: const EdgeInsets.all(24),
                    child: TextField(focusNode: node),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    fields.first.requestFocus();
    await tester.pumpAndSettle();
    for (final next in fields.skip(1)) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      expect(next.hasFocus, isTrue);
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    expect(footer.hasFocus, isTrue);
  });

  for (final scale in [1.5, 2.0]) {
    testWidgets('wąsko 320 i tekst ×$scale bez przepełnienia', (tester) async {
      useFixedView(tester, size: const Size(320, 600));
      await tester.pumpWidget(
        rcApp(
          RcThemes.light(),
          _sized(
            _bar(
              title: 'Bardzo długi tytuł panelu o wszystkim',
              back: true,
              actions: true,
            ),
            width: 320,
          ),
          textScale: scale,
        ),
      );
      expect(tester.takeException(), isNull);
      // Nagłówek rośnie z tekstem zamiast go ucinać.
      expect(
        tester
            .getSize(find.text('Bardzo długi tytuł panelu o wszystkim'))
            .height,
        greaterThan(20),
      );
    });
  }

  group('układ', () {
    late TextEditingController text;
    late ScrollController scroll;

    setUp(() {
      text = TextEditingController(text: 'szkic');
      scroll = ScrollController();
    });

    tearDown(() {
      text.dispose();
      scroll.dispose();
    });

    Future<void> pumpLayout(
      WidgetTester tester, {
      required double width,
      required bool open,
    }) async {
      useFixedView(tester, size: Size(width, 600));
      await tester.pumpWidget(
        rcApp(
          RcThemes.light(),
          SizedBox(
            width: width,
            height: 600,
            child: RcContextualBarLayout(
              content: _Content(controller: text, scroll: scroll),
              bar: open ? _bar() : null,
            ),
          ),
        ),
      );
    }

    testWidgets('szerokie okno: panel 380 obok treści', (tester) async {
      await pumpLayout(tester, width: 1024, open: true);
      expect(tester.getRect(find.byType(RcContextualBar)).width, 380);
      expect(tester.getRect(find.byType(ListView)).width, 1024 - 380);
      expect(
        RcContextualBarLayout.besideContent(
          tester.element(find.byType(ListView)),
        ),
        isTrue,
      );
    });

    testWidgets('od 1280: panel 38% treści obok niej', (tester) async {
      await pumpLayout(tester, width: 1600, open: true);
      expect(tester.getRect(find.byType(RcContextualBar)).width, 608);
      expect(tester.getRect(find.byType(ListView)).width, 1600 - 608);
    });

    for (final width in [600.0, 768.0, 1023.0]) {
      testWidgets('okno $width: panel 380 nad treścią', (tester) async {
        await pumpLayout(tester, width: width, open: true);
        final bar = tester.getRect(find.byType(RcContextualBar));
        expect(bar.width, 380);
        expect(bar.right, width);
        expect(tester.getRect(find.byType(ListView)).width, width);
        // Widoczna część treści działa dalej.
        final field = tester.widget<EditableText>(find.byType(EditableText));
        field.focusNode.requestFocus();
        await tester.pump();
        expect(field.focusNode.hasFocus, isTrue);
      });
    }

    for (final width in [390.0, 599.0]) {
      testWidgets('okno $width: panel przykrywa treść', (tester) async {
        final handle = tester.ensureSemantics();
        await pumpLayout(tester, width: width, open: true);
        expect(tester.getRect(find.byType(RcContextualBar)).width, width);
        expect(tester.getRect(find.byType(ListView)).width, width);
        expect(find.bySemanticsLabel('Wiersz 0'), findsNothing);
        // Przykryte pole nie przyjmuje fokusu.
        final field = tester.widget<EditableText>(find.byType(EditableText));
        field.focusNode.requestFocus();
        await tester.pump();
        expect(field.focusNode.hasFocus, isFalse);
        handle.dispose();
      });
    }

    testWidgets('otwarcie i zamknięcie nie gubi stanu treści', (tester) async {
      for (final width in [1200.0, 600.0]) {
        await pumpLayout(tester, width: width, open: false);
        scroll.jumpTo(400);
        final scrollable = find.descendant(
          of: find.byType(ListView),
          matching: find.byType(Scrollable),
        );
        final list = tester.state(scrollable);
        await pumpLayout(tester, width: width, open: true);
        expect(tester.state(scrollable), same(list));
        expect(scroll.offset, 400);
        await pumpLayout(tester, width: width, open: false);
        expect(tester.state(scrollable), same(list));
        expect(scroll.offset, 400);
        expect(text.text, 'szkic');
      }
    });

    testWidgets('klawiatura: Tab przechodzi do panelu obok treści', (
      tester,
    ) async {
      await pumpLayout(tester, width: 1200, open: true);
      final field = tester.widget<EditableText>(find.byType(EditableText));
      field.focusNode.requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      final focused = FocusManager.instance.primaryFocus!.context!;
      expect(
        find
            .descendant(
              of: find.byType(RcContextualBar),
              matching: find.byWidget(focused.widget),
            )
            .evaluate(),
        isNotEmpty,
      );
    });
  });
}

/// Wiersze siatki golden panelu bocznego.
final rcContextualBarGoldenRows = [
  GoldenRow('ikona', (s, node) => _sized(_bar(), height: 120)),
  GoldenRow(
    'wstecz i akcje',
    (s, node) => _sized(
      _bar(title: 'Wątek startowy', back: true, actions: true),
      height: 120,
    ),
  ),
  GoldenRow(
    'stopka',
    (s, node) => _sized(
      _bar(
        footer: Builder(
          builder: (context) => Row(
            spacing: RcMetrics.of(context).spacing(16),
            children: [
              Expanded(
                child: RcButton(
                  variant: RcButtonVariant.secondary,
                  onPressed: () {},
                  child: const Text('Link zaproszenia'),
                ),
              ),
              Expanded(
                child: RcButton(onPressed: () {}, child: const Text('Dodaj')),
              ),
            ],
          ),
        ),
      ),
      height: 200,
    ),
  ),
];
