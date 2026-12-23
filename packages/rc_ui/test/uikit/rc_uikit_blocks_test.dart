import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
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
    Future<String?> Function(BuildContext, String?)? pickTime,
    ImageProvider Function(Uri url)? image,
    Map<String, String> errors = const {},
    bool message = false,
    Locale? locale,
    bool use24h = false,
  }) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = Size(width, 900);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        locale: locale,
        supportedLocales: const [Locale('en'), Locale('pl')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        theme: buildThemeData(
          RcThemes.light(metrics: RcMetrics.forProfile(profile)),
        ),
        home: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(alwaysUse24HourFormat: use24h),
            child: MediaQuery.withClampedTextScaling(
              minScaleFactor: textScale,
              maxScaleFactor: textScale,
              child: Scaffold(
                body: SingleChildScrollView(
                  child: Builder(
                    builder: (context) => RcUiKitBlocks(
                      blocks: blocks,
                      message: message,
                      scope: testScope(
                        context,
                        busy: busy,
                        pickDate: pickDate,
                        pickTime: pickTime,
                        image: image,
                        errors: errors,
                        onAction: (element, value) =>
                            actions.add('${element.actionId} $value'),
                      ),
                    ),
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

  group('NAP-31', () {
    List<UiKitBlock> actionsOf(List<Object?> elements) => blocks([
      {'type': 'actions', 'blockId': 'b', 'elements': elements},
    ]);

    testWidgets('data w krótkim formacie języka, akcja dostaje rrrr-mm-dd', (
      tester,
    ) async {
      final date = actionsOf([
        {'type': 'datepicker', 'actionId': 'date', 'initialDate': '2026-12-24'},
      ]);
      await pump(tester, date, locale: const Locale('pl'));
      expect(find.text('24.12.2026'), findsOneWidget);
      expect(find.text('2026-12-24'), findsNothing);

      await pump(
        tester,
        date,
        locale: const Locale('en'),
        pickDate: (context, initial) async {
          expect(initial, '2026-12-24');
          return '2027-01-02';
        },
      );
      expect(find.text('12/24/2026'), findsOneWidget);
      await tester.tap(find.text('12/24/2026'));
      await tester.pump();
      expect(find.text('1/2/2027'), findsOneWidget);
      expect(actions, ['date 2027-01-02']);
    });

    testWidgets('time_picker: godzina w formacie języka, akcja dostaje HH:mm', (
      tester,
    ) async {
      final time = actionsOf([
        {'type': 'time_picker', 'actionId': 'when', 'initialTime': '14:30'},
        {
          'type': 'time_picker',
          'actionId': 'zone',
          'initialTime': '08:00',
          'timezone': 'Europe/Warsaw',
        },
        {'type': 'time_picker', 'actionId': 'empty'},
      ]);
      await pump(
        tester,
        time,
        locale: const Locale('en'),
        pickTime: (context, initial) async {
          expect(initial, '14:30');
          return '09:05';
        },
      );
      expect(find.text('2:30 PM'), findsOneWidget);
      expect(find.text('8:00 AM Europe/Warsaw'), findsOneWidget);
      expect(find.text('Wybierz godzinę'), findsOneWidget);
      await tester.tap(find.text('2:30 PM'));
      await tester.pump();
      expect(find.text('9:05 AM'), findsOneWidget);
      expect(actions, ['when 09:05']);

      await tester.pumpWidget(const SizedBox());
      await pump(tester, time, locale: const Locale('pl'), use24h: true);
      expect(find.text('14:30'), findsOneWidget);
    });

    testWidgets('time_picker: domyślnie okno wyboru godziny', (tester) async {
      await pump(
        tester,
        actionsOf([
          {'type': 'time_picker', 'actionId': 'when', 'initialTime': '14:30'},
        ]),
        use24h: true,
      );
      await tester.tap(find.text('14:30'));
      await tester.pumpAndSettle();
      expect(find.byType(TimePickerDialog), findsOneWidget);
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(actions, ['when 14:30']);
    });

    testWidgets('linear_scale: przyciski od min do max, wartość jako tekst', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pump(
        tester,
        actionsOf([
          {
            'type': 'linear_scale',
            'actionId': 'scale',
            'minValue': 1,
            'maxValue': 5,
            'initialValue': 2,
            'preLabel': plain('Słabo'),
            'postLabel': plain('Świetnie'),
          },
        ]),
      );
      expect(find.byType(RcButton), findsNWidgets(5));
      expect(find.text('Słabo'), findsOneWidget);
      expect(find.text('Świetnie'), findsOneWidget);
      RcButton button(String text) => tester.widget<RcButton>(
        find.ancestor(of: find.text(text), matching: find.byType(RcButton)),
      );
      expect(button('2').variant, RcButtonVariant.primary);
      expect(button('3').variant, RcButtonVariant.secondary);
      await tester.tap(find.text('3'));
      await tester.pump();
      expect(actions, ['scale 3']);
      expect(actions.single.split(' ').last, isA<String>());
      expect(button('3').variant, RcButtonVariant.primary);
      expect(button('2').variant, RcButtonVariant.secondary);
      expect(
        tester.getSemantics(find.text('3')),
        isSemantics(isSelected: true, hasSelectedState: true),
      );
      handle.dispose();
    });

    testWidgets('linear_scale: domyślnie 0–10 w jednym rzędzie bloku', (
      tester,
    ) async {
      await pump(
        tester,
        actionsOf([
          {'type': 'linear_scale', 'actionId': 'nps'},
        ]),
        message: true,
      );
      expect(find.byType(RcButton), findsNWidgets(11));
      expect(
        tester.getTopLeft(find.text('10')).dy,
        tester.getTopLeft(find.text('0')).dy,
      );
    });

    testWidgets('linear_scale: błąd pola zaznacza przyciski', (tester) async {
      await pump(
        tester,
        blocks([
          {
            'type': 'input',
            'label': plain('Ocena'),
            'element': {
              'type': 'linear_scale',
              'actionId': 'scale',
              'maxValue': 2,
            },
          },
        ]),
        errors: {'scale': 'Wybierz ocenę'},
      );
      expect(find.text('Wybierz ocenę'), findsOneWidget);
      for (final b in tester.widgetList<RcButton>(find.byType(RcButton))) {
        expect(b.variant, RcButtonVariant.danger);
      }
    });

    testWidgets('callout: tytuł, tekst i przycisk z boku', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(
        tester,
        blocks([
          {
            'type': 'callout',
            'variant': 'warning',
            'title': plain('Uwaga'),
            'text': plain('Sprawdź dane przed wysłaniem'),
            'accessory': {
              'type': 'button',
              'actionId': 'fix',
              'text': plain('Popraw'),
            },
          },
          {'type': 'callout', 'text': plain('Zwykła informacja')},
        ]),
      );
      expect(find.text('Sprawdź dane przed wysłaniem'), findsOneWidget);
      expect(
        tester.getSemantics(find.text('Uwaga')),
        isSemantics(label: 'Uwaga', isHeader: true),
      );
      expect(find.byIcon(RcIcons.warning), findsOneWidget);
      expect(find.byIcon(RcIcons.infoCircled), findsOneWidget);
      await tester.tap(find.text('Popraw'));
      expect(actions, ['fix null']);
      handle.dispose();
    });

    testWidgets('conditional: bloki tylko dla rocket.chat', (tester) async {
      await pump(
        tester,
        blocks([
          {
            'type': 'conditional',
            'when': {
              'engine': ['rocket.chat'],
            },
            'render': [
              {'type': 'section', 'text': plain('Dla nas')},
            ],
          },
          {
            'type': 'conditional',
            'when': {
              'engine': ['livechat'],
            },
            'render': [
              {'type': 'section', 'text': plain('Dla livechatu')},
            ],
          },
        ]),
      );
      expect(find.text('Dla nas'), findsOneWidget);
      expect(find.text('Dla livechatu'), findsNothing);
    });

    testWidgets('actions: ponad 5 elementów, reszta po „Pokaż więcej”', (
      tester,
    ) async {
      await pump(
        tester,
        actionsOf([
          for (var i = 1; i <= 7; i++)
            {'type': 'button', 'actionId': 'b$i', 'text': plain('Przycisk $i')},
        ]),
      );
      expect(find.text('Przycisk 5'), findsOneWidget);
      expect(find.text('Przycisk 6'), findsNothing);
      await tester.tap(find.text('Pokaż więcej'));
      await tester.pump();
      expect(find.text('Przycisk 6'), findsOneWidget);
      expect(find.text('Przycisk 7'), findsOneWidget);
      expect(find.text('Pokaż więcej'), findsNothing);
      expect(actions, isEmpty);

      await pump(
        tester,
        actionsOf([
          for (var i = 1; i <= 5; i++)
            {'type': 'button', 'actionId': 'b$i', 'text': plain('Przycisk $i')},
        ]),
      );
      expect(find.text('Pokaż więcej'), findsNothing);
    });

    testWidgets(
      'actions: krótkie przyciski szerokie na treść jak w web (compact), '
      '„Pokaż więcej” w tym samym wierszu',
      (tester) async {
        await pump(
          tester,
          message: true,
          actionsOf([
            for (var i = 1; i <= 8; i++)
              {'type': 'button', 'actionId': 'p$i', 'text': plain('P$i')},
          ]),
        );
        final m = RcMetrics.of(tester.element(find.text('P1')));
        final p1 = tester.getRect(
          find.ancestor(of: find.text('P1'), matching: find.byType(RcButton)),
        );
        expect(p1.width, lessThan(m.buttonMinWidthSmall));
        final more = tester.getRect(
          find.ancestor(
            of: find.text('Pokaż więcej'),
            matching: find.byType(RcButton),
          ),
        );
        expect(more.top, p1.top);
      },
    );

    testWidgets('obraz: najwyżej 360 wysokości, w wiadomości szerokość bloku', (
      tester,
    ) async {
      ImageProvider sized(Size size) => _SizedImage(size);
      final image = blocks([
        {
          'type': 'image',
          'imageUrl': 'https://example.com/a.png',
          'altText': 'obraz',
        },
      ]);
      Size shown() => tester.getSize(find.byType(Image));

      await pump(tester, image, image: (_) => sized(const Size(200, 800)));
      expect(shown(), const Size(90, 360));

      await pump(
        tester,
        image,
        message: true,
        image: (_) => sized(const Size(1000, 100)),
      );
      final m = RcMetrics.of(tester.element(find.byType(Image)));
      expect(shown().width, m.linkPreviewWidth);
      expect(shown().height, closeTo(m.linkPreviewWidth / 10, 0.5));

      await pump(tester, image, image: (_) => sized(const Size(100, 50)));
      expect(shown(), const Size(100, 50));
      // W oknie obraz stoi na środku, w wiadomości od początku.
      expect(tester.getCenter(find.byType(Image)).dx, 300);
      await pump(
        tester,
        image,
        message: true,
        image: (_) => sized(const Size(100, 50)),
      );
      expect(tester.getTopLeft(find.byType(Image)).dx, 0);
    });

    testWidgets('w wiadomości bloki mają najwyżej szerokość bloku', (
      tester,
    ) async {
      await pump(tester, otherBlocks, message: true);
      final m = RcMetrics.of(tester.element(find.byType(RcUiKitBlocks)));
      expect(
        tester.getSize(find.byType(TextField)).width,
        lessThanOrEqualTo(m.linkPreviewWidth),
      );
      await pump(tester, otherBlocks);
      expect(tester.getSize(find.byType(TextField)).width, greaterThan(400));
    });

    for (final profile in RcInputProfile.values) {
      testWidgets(
        '${profile.name}: nowe bloki przy 320 i 200% bez przepełnień',
        (tester) async {
          await pump(
            tester,
            blocks(nap31Json),
            width: 320,
            textScale: 2,
            profile: profile,
            message: true,
          );
          expect(tester.takeException(), isNull);
        },
      );
    }

    testWidgets('klawiatura: Tab do skali i Enter wybiera', (tester) async {
      await pump(
        tester,
        actionsOf([
          {'type': 'linear_scale', 'actionId': 'scale', 'maxValue': 2},
        ]),
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(actions, ['scale 1']);
    });
  });
}

/// Obraz o zadanym rozmiarze w pikselach (jednolity kolor).
final class _SizedImage extends ImageProvider<_SizedImage> {
  const _SizedImage(this.size);

  final Size size;

  @override
  Future<_SizedImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(_SizedImage key, ImageDecoderCallback decode) {
    final recorder = ui.PictureRecorder();
    Canvas(recorder).drawRect(Offset.zero & size, Paint());
    final image = recorder.endRecording().toImageSync(
      size.width.toInt(),
      size.height.toInt(),
    );
    return OneFrameImageStreamCompleter(
      SynchronousFuture(ImageInfo(image: image)),
    );
  }

  @override
  bool operator ==(Object other) => other is _SizedImage && other.size == size;

  @override
  int get hashCode => size.hashCode;
}
