import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import '../support/golden_matrix.dart';
import 'golden_rows.dart';
import 'support.dart';

Widget _app(Widget child, {RcThemeBundle? theme}) => MaterialApp(
  theme: buildThemeData(theme ?? RcThemes.light()),
  themeAnimationDuration: Duration.zero,
  home: Align(alignment: Alignment.topLeft, child: child),
);

Finder _frame(Finder chip) =>
    find.descendant(of: chip, matching: find.byType(Container)).first;

BoxDecoration _decoration(WidgetTester tester, Finder chip) =>
    tester.widget<Container>(_frame(chip)).decoration! as BoxDecoration;

void main() {
  const light = rcPaletteLight;

  testWidgets('dymek 36×22 dla licznika 1, jak na wycinku `reakcja`', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        RcReactionChip(
          shortCode: ':thumbsup:',
          count: 1,
          label: 'alice',
          emojiResolver: goldenEmoji,
          onPressed: () {},
        ),
      ),
    );
    final chip = find.byType(RcReactionChip);
    // Szerokość cyfry zależy od czcionki: ±1 px.
    expect(tester.getSize(_frame(chip)).width, closeTo(36, 1));
    expect(tester.getSize(_frame(chip)).height, 22);
    final d = _decoration(tester, chip);
    expect(d.color, light.surfaceHover);
    expect((d.border! as Border).top.color, light.strokeLight);
    expect(d.borderRadius, BorderRadius.circular(4));
    // Licznik w kolorze roli reactionCount (kontrast, §4.3).
    expect(
      tester.widget<RichText>(find.byType(RichText).first).text.style!.color,
      RcThemes.light().components.reactionCount,
    );
  });

  testWidgets('moja reakcja wyróżniona; hover zmienia ramkę', (tester) async {
    await tester.pumpWidget(
      _app(
        Row(
          children: [
            RcReactionChip(
              key: const ValueKey('moja'),
              shortCode: ':tada:',
              count: 2,
              label: 'ja',
              mine: true,
              onPressed: () {},
            ),
            RcReactionChip(
              key: const ValueKey('cudza'),
              shortCode: ':tada:',
              count: 2,
              label: 'bob',
              onPressed: () {},
            ),
          ],
        ),
      ),
    );
    final mine = find.byKey(const ValueKey('moja'));
    final other = find.byKey(const ValueKey('cudza'));
    expect(_decoration(tester, mine).color, light.surfaceSelected);
    expect(
      (_decoration(tester, mine).border! as Border).top.color,
      light.strokeDark,
    );
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(other));
    await tester.pump();
    expect(
      (_decoration(tester, other).border! as Border).top.color,
      light.strokeDark,
    );
    expect(_decoration(tester, other).color, light.surfaceHover);
  });

  testWidgets('dotknięcie, Enter, etykieta i stan dla czytnika', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final toggled = <String>[];
    final node = FocusNode();
    addTearDown(node.dispose);
    await tester.pumpWidget(
      _app(
        RcReactionBar(
          reactions: const [
            RcReaction(shortCode: ':a:', count: 1, label: 'alice: a'),
            RcReaction(
              shortCode: ':b:',
              count: 3,
              label: 'ja, bob',
              mine: true,
            ),
          ],
          onToggle: (r) => toggled.add(r.shortCode),
          onAdd: () => toggled.add('dodaj'),
          addLabel: 'dodaj reakcję',
        ),
      ),
    );
    await tester.tap(find.bySemanticsLabel('alice: a'));
    await tester.tap(find.bySemanticsLabel('dodaj reakcję'));
    expect(
      tester.getSemantics(find.bySemanticsLabel('ja, bob')),
      matchesSemantics(
        label: 'ja, bob',
        isButton: true,
        hasEnabledState: true,
        isEnabled: true,
        hasToggledState: true,
        isToggled: true,
        hasTapAction: true,
        hasFocusAction: true,
        isFocusable: true,
      ),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(toggled, [':a:', 'dodaj', ':b:']);
    // Podpowiedź po najechaniu: kto zareagował.
    expect(
      find.byWidgetPredicate((w) => w is Tooltip && w.message == 'ja, bob'),
      findsOneWidget,
    );
    handle.dispose();
  });

  testWidgets('dodaj reakcję 22×22; na dotyku obszar trafienia 48', (
    tester,
  ) async {
    var taps = 0;
    await tester.pumpWidget(
      _app(RcAddReactionChip(label: 'dodaj', onPressed: () => taps++)),
    );
    final add = find.byType(RcAddReactionChip);
    expect(tester.getSize(_frame(add)), const Size(22, 22));
    await tester.pumpWidget(
      _app(
        RcAddReactionChip(label: 'dodaj', onPressed: () => taps++),
        theme: RcThemes.light(metrics: RcMetrics.touch()),
      ),
    );
    expect(tester.getSize(add), const Size(48, 48));
    expect(tester.getSize(_frame(add)), const Size(22, 22));
    await tester.tapAt(tester.getTopLeft(add) + const Offset(2, 2));
    expect(taps, 1);
  });

  testWidgets('wiele reakcji zawija się na wąskim ekranie, długie kody '
      'skracają się', (tester) async {
    useView(tester, textScale: 1.5);
    await tester.pumpWidget(
      _app(
        SizedBox(
          width: 200,
          child: RcReactionBar(
            reactions: [
              for (var i = 0; i < 12; i++)
                RcReaction(shortCode: ':emoji_$i:', count: i, label: '$i'),
              RcReaction(
                shortCode: ':${'bardzo_dlugi_kod' * 20}:',
                count: 1,
                label: 'x',
              ),
            ],
            onToggle: (_) {},
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(
      tester.getSize(find.byType(RcReactionBar)).width,
      lessThanOrEqualTo(200),
    );
    expect(
      tester.getSize(find.byType(RcReactionBar)).height,
      greaterThan(22 * 3),
    );
  });

  testWidgets('emoji z resolvera: znak albo obraz; bez niego kod', (
    tester,
  ) async {
    final image = previewImage(light);
    await tester.pumpWidget(
      _app(
        Row(
          children: [
            RcEmojiGlyph(
              shortCode: ':smile:',
              size: 14,
              resolver: RcEmojiResolver(
                (c) => c == 'smile' ? const RcUnicodeEmoji('😄') : null,
              ),
            ),
            RcEmojiGlyph(
              shortCode: 'parrot',
              size: 14,
              resolver: RcEmojiResolver((_) => RcImageEmoji(image)),
            ),
            const RcEmojiGlyph(shortCode: ':nic:', size: 14),
          ],
        ),
      ),
    );
    expect(find.text('😄'), findsOneWidget);
    expect(
      tester.getSize(
        find
            .ancestor(of: find.text('😄'), matching: find.byType(SizedBox))
            .first,
      ),
      const Size(14, 14),
    );
    expect(tester.widget<Image>(find.byType(Image)).width, 14);
    expect(find.text(':nic:', findRichText: true), findsOneWidget);
  });

  testWidgets('kanarek: na ekranie tylko kolory motywu (§2.10)', (
    tester,
  ) async {
    final canary = RcThemes.canary();
    final cleanup = await pumpGoldenMatrix(
      tester,
      theme: canary,
      rows: reactionGoldenRows,
    );
    final foreign = await foreignColors(tester, themeColors(canary));
    await cleanup();
    expect(foreign, isEmpty);
    expect(
      await colorsIgnoringTheme(
        tester,
        canary: canary,
        rows: reactionGoldenRows,
      ),
      isEmpty,
    );
  });
}
