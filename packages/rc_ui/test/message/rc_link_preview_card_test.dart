import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import '../support/golden_matrix.dart';
import 'golden_rows.dart';

Widget _app(Widget child, {double? width}) => MaterialApp(
  theme: buildThemeData(RcThemes.light()),
  themeAnimationDuration: Duration.zero,
  home: Align(
    alignment: Alignment.topLeft,
    child: width == null ? child : SizedBox(width: width, child: child),
  ),
);

/// Obraz, którego nie da się wczytać.
final class _BrokenImage extends ImageProvider<_BrokenImage> {
  const _BrokenImage();

  @override
  Future<_BrokenImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(
    _BrokenImage key,
    ImageDecoderCallback decode,
  ) => OneFrameImageStreamCompleter(Future.error(StateError('brak obrazu')));
}

void main() {
  const light = rcPaletteLight;

  testWidgets('szerokość 368, obraz 191, tytuł jako link, opis c1', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        RcLinkPreviewCard(
          url: 'https://flutter.dev',
          title: 'Flutter',
          description: 'Opis',
          image: previewImage(light),
          onTap: () {},
        ),
      ),
    );
    final card = find.byType(RcLinkPreviewCard);
    expect(tester.getSize(card).width, 368);
    expect(
      tester.getSize(find.byType(Image)).height,
      RcMetrics.desktop().linkPreviewImageHeight,
    );
    final title = tester.widget<Text>(find.text('Flutter'));
    expect(title.style!.color, light.fontInfo);
    expect(title.style!.decoration, TextDecoration.underline);
    expect(
      tester.widget<Text>(find.text('Opis')).style!.fontSize,
      RcTypography.standard().c1.fontSize,
    );
    // Węższy rodzic zwęża kartę.
    await tester.pumpWidget(
      _app(
        const RcLinkPreviewCard(url: 'https://flutter.dev', title: 'Flutter'),
        width: 250,
      ),
    );
    expect(tester.getSize(card).width, 250);
  });

  testWidgets('bez tytułu pokazuje adres; nieudany obraz zostawia miejsce', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        const RcLinkPreviewCard(
          url: 'https://example.com/a',
          title: '  ',
          image: _BrokenImage(),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text('https://example.com/a'), findsOneWidget);
    // Wysokość jak przy wczytanym obrazie: wiadomość nie zmienia rozmiaru.
    expect(
      tester.getSize(find.byType(RcLinkPreviewCard)).height,
      greaterThan(RcMetrics.desktop().linkPreviewImageHeight),
    );
  });

  testWidgets('dotknięcie, Enter i semantyka linku', (tester) async {
    final handle = tester.ensureSemantics();
    var taps = 0;
    await tester.pumpWidget(
      _app(
        RcLinkPreviewCard(
          url: 'https://flutter.dev',
          title: 'Flutter',
          description: 'Opis',
          onTap: () => taps++,
        ),
      ),
    );
    await tester.tap(find.byType(RcLinkPreviewCard));
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(taps, 2);
    await tester.pump();
    expect(
      tester.getSemantics(find.bySemanticsLabel('Flutter\nOpis')),
      matchesSemantics(
        label: 'Flutter\nOpis',
        isLink: true,
        hasEnabledState: true,
        isEnabled: true,
        hasTapAction: true,
        hasFocusAction: true,
        isFocusable: true,
        isFocused: true,
      ),
    );
    handle.dispose();
  });

  testWidgets('hover i fokus zmieniają ramkę', (tester) async {
    FocusManager.instance.highlightStrategy =
        FocusHighlightStrategy.alwaysTraditional;
    addTearDown(
      () => FocusManager.instance.highlightStrategy =
          FocusHighlightStrategy.automatic,
    );
    final node = FocusNode();
    addTearDown(node.dispose);
    await tester.pumpWidget(
      _app(
        RcLinkPreviewCard(
          url: 'https://flutter.dev',
          focusNode: node,
          onTap: () {},
        ),
      ),
    );
    Color border() =>
        ((tester
                            .widget<DecoratedBox>(
                              find
                                  .descendant(
                                    of: find.byType(RcLinkPreviewCard),
                                    matching: find.byType(DecoratedBox),
                                  )
                                  .first,
                            )
                            .decoration
                        as BoxDecoration)
                    .border!
                as Border)
            .top
            .color;
    expect(border(), light.strokeExtraLight);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(find.byType(RcLinkPreviewCard)));
    await tester.pump();
    expect(border(), light.strokeLight);
    node.requestFocus();
    await tester.pump();
    await tester.pump();
    expect(border(), light.strokeHighlight);
  });

  testWidgets('kanarek: na ekranie tylko kolory motywu (§2.10)', (
    tester,
  ) async {
    final canary = RcThemes.canary();
    final cleanup = await pumpGoldenMatrix(
      tester,
      theme: canary,
      rows: linkPreviewGoldenRows,
    );
    final foreign = await foreignColors(tester, themeColors(canary));
    await cleanup();
    expect(foreign, isEmpty);
    expect(
      await colorsIgnoringTheme(
        tester,
        canary: canary,
        rows: linkPreviewGoldenRows,
      ),
      isEmpty,
    );
  });
}
