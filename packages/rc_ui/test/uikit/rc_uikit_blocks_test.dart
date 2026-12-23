import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import '../message/golden_rows.dart' show previewImage;
import 'uikit_rows.dart';

void main() {
  late List<String> actions;

  setUp(() => actions = []);

  Future<void> pump(
    WidgetTester tester,
    List<UiKitBlock> blocks, {
    bool busy = false,
    double width = 600,
    double textScale = 1,
    RcInputProfile profile = RcInputProfile.desktop,
    Future<String?> Function(BuildContext, String?)? pickDate,
  }) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = Size(width, 900);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildThemeData(
          RcThemes.light(metrics: RcMetrics.forProfile(profile)),
        ),
        home: MediaQuery.withClampedTextScaling(
          minScaleFactor: textScale,
          maxScaleFactor: textScale,
          child: Scaffold(
            body: SingleChildScrollView(
              child: Builder(
                builder: (context) => RcUiKitBlocks(
                  blocks: blocks,
                  scope: testScope(
                    context,
                    busy: busy,
                    pickDate: pickDate,
                    onAction: (element, value) =>
                        actions.add('${element.actionId} $value'),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('przyciski: akcja bez wartości; zajęte bloki nieaktywne', (
    tester,
  ) async {
    await pump(tester, [...sectionBlocks, ...actionBlocks]);
    await tester.tap(find.text('Głosuj'));
    await tester.tap(find.text('Tak'));
    expect(actions, ['vote null', 'ok null']);

    await pump(tester, actionBlocks, busy: true);
    await tester.tap(find.text('Tak'));
    await tester.tap(find.text('Wybierz opcję'));
    await tester.pump();
    expect(actions, ['vote null', 'ok null']);
    expect(find.text('Jeden'), findsNothing);
  });

  testWidgets('lista wyboru: menu opcji, wybór pokazuje wartość', (
    tester,
  ) async {
    await pump(tester, actionBlocks);
    await tester.tap(find.text('Wybierz opcję'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dwa'));
    await tester.pumpAndSettle();
    expect(actions, ['pick 2']);
    expect(find.text('Dwa'), findsOneWidget);
    expect(find.text('Wybierz opcję'), findsNothing);
  });

  testWidgets('menu „Więcej” i data', (tester) async {
    await pump(
      tester,
      actionBlocks,
      pickDate: (context, initial) async => '2027-01-02',
    );
    await tester.tap(find.bySemanticsLabel('Więcej'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edytuj'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('2026'));
    await tester.pumpAndSettle();
    expect(actions, ['more edit', 'date 2027-01-02']);
  });

  testWidgets('pole tekstu: Enter wysyła; przełączniki i pola wyboru', (
    tester,
  ) async {
    await pump(tester, otherBlocks);
    expect(find.text('Opis'), findsOneWidget);
    expect(find.text('Najwyżej 100 znaków'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'nowy opis');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    await tester.tap(find.text('Powiadomienia'));
    await tester.tap(find.text('Zgoda'));
    await tester.pump();
    expect(actions, ['desc nowy opis', 'sw [n]', 'cb [z]']);
    expect(find.text('Rozmowa wideo'), findsOneWidget);
    expect(find.text('Tytuł podglądu'), findsOneWidget);
  });

  testWidgets('klawiatura: Tab do przycisku i Enter', (tester) async {
    await pump(tester, actionBlocks);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(actions, ['ok null']);
  });

  testWidgets('semantyka: obraz z opisem, przycisk z nazwą', (tester) async {
    final handle = tester.ensureSemantics();
    await pump(tester, sectionBlocks);
    expect(find.bySemanticsLabel('logo'), findsOneWidget);
    expect(
      tester.getSemantics(find.bySemanticsLabel('Głosuj').first),
      matchesSemantics(
        label: 'Głosuj',
        isButton: true,
        hasTapAction: true,
        hasFocusAction: true,
        isEnabled: true,
        hasEnabledState: true,
        isFocusable: true,
      ),
    );
    handle.dispose();
  });

  for (final profile in RcInputProfile.values) {
    for (final scale in [1.5, 2.0]) {
      testWidgets('${profile.name}, skala $scale, szer. 320 bez przepełnień', (
        tester,
      ) async {
        await pump(
          tester,
          [...sectionBlocks, ...actionBlocks, ...otherBlocks],
          width: 320,
          textScale: scale,
          profile: profile,
        );
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('stare przyciski załącznika: akcje i zajętość', (tester) async {
    final pressed = <String>[];
    final actions = parseAttachmentActions(const [
      {
        'type': 'button',
        'text': 'Wyślij',
        'msg': 'hej',
        'msg_in_chat_window': true,
      },
      {'type': 'button', 'text': 'Strona', 'url': 'https://example.com'},
    ]);
    Future<void> build({required bool busy}) => tester.pumpWidget(
      MaterialApp(
        theme: buildThemeData(RcThemes.light()),
        home: Scaffold(
          body: Builder(
            builder: (context) => RcAttachmentActions(
              actions: actions,
              busy: busy,
              image: (_) => testScope(context).image(Uri()),
              onPressed: (a) => pressed.add(a.text),
            ),
          ),
        ),
      ),
    );
    await build(busy: false);
    await tester.tap(find.text('Wyślij'));
    await tester.tap(find.text('Strona'));
    await build(busy: true);
    await tester.tap(find.text('Wyślij'));
    expect(pressed, ['Wyślij', 'Strona']);
  });

  // Tekst mrkdwn renderuje treść wiadomości, która zajmuje całą szerokość; w bloku
  // `context` elementy i tak mają stać w jednym wierszu, jak w web (sprawdzone na żywo).
  testWidgets('context: obrazek i teksty pełnej szerokości w jednym wierszu', (
    tester,
  ) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(600, 900);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildThemeData(RcThemes.light()),
        home: Scaffold(
          body: Builder(
            builder: (context) => RcUiKitBlocks(
              blocks: blocks([
                {
                  'type': 'context',
                  'elements': [
                    {
                      'type': 'image',
                      'imageUrl': 'https://example.com/a.png',
                      'altText': 'ikonka',
                    },
                    {'type': 'mrkdwn', 'text': 'kontekst mrkdwn'},
                    plain('kontekst plain'),
                  ],
                },
              ]),
              scope: RcUiKitScope(
                labels: labels,
                text: (context, t, style) => SizedBox(
                  width: double.infinity,
                  child: Text(t.text, style: style),
                ),
                plain: (t) => t.text,
                image: (_) => previewImage(RcColors.of(context)),
                onAction: (_, _) {},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    final image = tester.getCenter(find.bySemanticsLabel('ikonka'));
    final markdown = tester.getCenter(find.text('kontekst mrkdwn'));
    final plainText = tester.getCenter(find.text('kontekst plain'));
    expect(markdown.dy, moreOrLessEquals(image.dy, epsilon: 4));
    expect(plainText.dy, moreOrLessEquals(image.dy, epsilon: 4));
    expect(markdown.dx, greaterThan(image.dx));
    expect(plainText.dx, greaterThan(markdown.dx));
  });

  testWidgets(
    'radio_button: okrągłe pola w grupie wykluczającej, bez odznaczania',
    (tester) async {
      await pump(tester, [
        ...blocks([
          {
            'type': 'actions',
            'elements': [
              {
                'type': 'radio_button',
                'actionId': 'size',
                'options': [
                  {'text': plain('S'), 'value': 's'},
                  {'text': plain('M'), 'value': 'm'},
                ],
              },
            ],
          },
        ]),
      ]);
      final handle = tester.ensureSemantics();
      final node = tester.getSemantics(find.byType(RcCheckbox).first);
      expect(node.flagsCollection.isInMutuallyExclusiveGroup, isTrue);
      handle.dispose();
      await tester.tap(find.text('S'));
      await tester.pump();
      await tester.tap(find.text('S'));
      await tester.pump();
      await tester.tap(find.text('M'));
      await tester.pump();
      // Ponowne kliknięcie wybranego radia nic nie wysyła (jak `change` w przeglądarce).
      expect(actions, ['size s', 'size m']);
    },
  );

  testWidgets('plain_text_input multiline: od razu kilka wierszy jak w web', (
    tester,
  ) async {
    Json input(String id, {bool multiline = false}) => {
      'type': 'input',
      'blockId': id,
      'label': plain(id),
      'element': {
        'type': 'plain_text_input',
        'actionId': id,
        'multiline': multiline,
      },
    };
    await pump(tester, blocks([input('one'), input('many', multiline: true)]));
    final one = tester.getSize(find.byType(RcTextField).first).height;
    final many = tester.getSize(find.byType(RcTextField).last).height;
    expect(many, greaterThan(one * 3));
  });
}
