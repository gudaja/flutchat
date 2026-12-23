import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import '../support/golden_matrix.dart';
import 'podstawy_support.dart';

RcRoomHeader _header({
  String title = 'projekt-alfa',
  String? topic = 'Planowanie wydania i przegląd zadań',
  RcPresence? presence,
  bool back = false,
}) => RcRoomHeader(
  title: title,
  leading: [
    if (back)
      RcIconButton(
        icon: RcIcons.arrowBack,
        semanticLabel: 'Wróć',
        onPressed: () {},
      ),
    RcIconButton(
      icon: RcIcons.star,
      semanticLabel: 'Ulubione',
      onPressed: () {},
    ),
  ],
  avatar: Builder(
    builder: (context) =>
        RcAvatar(name: title, size: RcMetrics.of(context).roomHeaderAvatar),
  ),
  icon: RcIcons.hash,
  presence: presence,
  presenceLabel: presence == null ? null : 'Dostępny',
  topic: topic,
);

Widget _app(
  Widget header, {
  RcThemeBundle? theme,
  double textScale = 1,
  double width = 800,
}) => rcApp(
  theme ?? RcThemes.light(),
  Align(
    alignment: Alignment.topLeft,
    child: SizedBox(width: width, child: header),
  ),
  textScale: textScale,
);

void main() {
  testWidgets(
    'pokój nadrzędny: między nazwą a tematem, długi bez przepełnienia',
    (tester) async {
      useFixedView(tester);
      var opened = 0;
      final header = RcRoomHeader(
        title: 'dyskusja',
        icon: RcIcons.discussion,
        topic: 'Temat',
        parent: RcTag(label: 'kanał-nadrzędny', onPressed: () => opened++),
      );
      await tester.pumpWidget(_app(header));
      final title = tester.getRect(find.text('dyskusja'));
      final parent = tester.getRect(find.byType(RcTag));
      final topic = tester.getRect(find.text('Temat'));
      expect(parent.left, greaterThan(title.right));
      expect(topic.left, greaterThan(parent.right));
      await tester.tap(find.byType(RcTag));
      expect(opened, 1);
      await tester.pumpWidget(
        _app(
          RcRoomHeader(
            title: 'dyskusja o bardzo długiej nazwie',
            parent: RcTag(
              label: 'kanał nadrzędny o jeszcze dłuższej nazwie niż dyskusja',
              onPressed: () {},
            ),
          ),
          width: 240,
        ),
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('wys. 44 z linią 1 u dołu, odstęp 24, awatar 28', (tester) async {
    useFixedView(tester);
    await tester.pumpWidget(_app(_header()));
    final rect = tester.getRect(find.byType(RcRoomHeader));
    expect(rect.height, 44);
    final star = tester.getRect(find.byType(RcIconButton));
    expect(star.left - rect.left, 24);
    expect(tester.getSize(find.byType(RcAvatar)), const Size.square(28));
    final decoration =
        tester
                .widget<DecoratedBox>(
                  find
                      .descendant(
                        of: find.byType(RcRoomHeader),
                        matching: find.byType(DecoratedBox),
                      )
                      .first,
                )
                .decoration
            as BoxDecoration;
    expect(
      (decoration.border! as Border).bottom,
      BorderSide(color: rcPaletteLight.strokeExtraLight),
    );
  });

  testWidgets('dotyk: odstęp 12, przyciski 48', (tester) async {
    useFixedView(tester);
    await tester.pumpWidget(
      _app(
        _header(back: true),
        theme: RcThemes.light(metrics: RcMetrics.touch()),
      ),
    );
    final rect = tester.getRect(find.byType(RcRoomHeader));
    final back = tester.getRect(find.byType(RcIconButton).first);
    expect(back.left - rect.left, 12);
    expect(back.size, const Size.square(48));
  });

  testWidgets('nazwa jako nagłówek ze statusem rozmówcy', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      _app(_header(title: 'bob', topic: null, presence: RcPresence.online)),
    );
    expect(find.byType(RcStatusBullet), findsOneWidget);
    expect(find.byIcon(RcIcons.hash), findsNothing);
    final data = tester.getSemantics(find.text('bob')).getSemanticsData();
    expect(data.label, 'bob, Dostępny');
    expect(data.flagsCollection.isHeader, isTrue);
    handle.dispose();
  });

  for (final scale in [1.5, 2.0]) {
    testWidgets('wąsko 320 i tekst ×$scale bez przepełnienia', (tester) async {
      useFixedView(tester, size: const Size(320, 600));
      await tester.pumpWidget(
        _app(
          _header(back: true, title: 'bardzo-dlugi-kanal-o-wszystkim'),
          width: 320,
          textScale: scale,
        ),
      );
      expect(tester.takeException(), isNull);
    });
  }
}

/// Wiersze siatki golden nagłówka pokoju.
final rcRoomHeaderGoldenRows = [
  GoldenRow('kanał', (s, node) => SizedBox(width: 640, child: _header())),
  GoldenRow(
    'rozmowa',
    (s, node) => SizedBox(
      width: 640,
      child: _header(title: 'bob', topic: null, presence: RcPresence.away),
    ),
  ),
  GoldenRow(
    'wąski',
    (s, node) => SizedBox(width: 320, child: _header(back: true)),
  ),
];
