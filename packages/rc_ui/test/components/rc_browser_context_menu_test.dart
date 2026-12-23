import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/md.dart';
import 'package:rc_ui/rc_ui.dart';

import '../message/support.dart';
import '../message/tile_rows.dart';

/// NAP-34: na web prawy przycisk na wiadomości i pokoju otwiera tylko menu aplikacji, a na
/// linku z tekstu i w polu tekstowym zostaje menu przeglądarki (bez menu aplikacji).
void main() {
  late List<String> calls;

  setUp(() {
    calls = [];
    RcBrowserContextMenu.debugIsWeb = true;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.contextMenu, (call) async {
          calls.add(call.method);
          return null;
        });
  });

  tearDown(() {
    RcBrowserContextMenu.debugIsWeb = null;
    RcBrowserContextMenu.debugReset();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.contextMenu, null);
  });

  Widget app(Widget child) => MaterialApp(
    theme: buildThemeData(RcThemes.light()),
    themeAnimationDuration: Duration.zero,
    home: Material(
      type: MaterialType.transparency,
      child: Align(
        alignment: Alignment.topLeft,
        child: Padding(
          padding: const EdgeInsets.only(top: 40),
          child: SizedBox(width: 600, child: child),
        ),
      ),
    ),
  );

  Future<void> click(
    WidgetTester tester,
    Offset at, {
    int buttons = kSecondaryMouseButton,
  }) async {
    final g = await tester.startGesture(
      at,
      kind: PointerDeviceKind.mouse,
      buttons: buttons,
    );
    await g.up();
    await tester.pump();
  }

  RcMessageBody linkBody() => RcMessageBody(
    blocks: const [
      MdParagraph([
        MdText('Zobacz '),
        MdLink('https://example.com', [MdText('stronę')]),
        MdText(' i resztę'),
      ]),
    ],
    options: testOptions(onLinkTap: (_) {}),
  );

  testWidgets('wiadomość: menu aplikacji, menu przeglądarki wyłączone do '
      'następnego naciśnięcia', (tester) async {
    var menus = 0;
    await tester.pumpWidget(
      app(
        Column(
          children: [
            testTile(onMenu: (_, _) => menus++),
            const SizedBox(height: 40, child: Text('poza')),
          ],
        ),
      ),
    );
    await click(tester, tester.getCenter(find.text('Cześć Bob!')));
    expect(menus, 1);
    expect(calls, ['disableContextMenu']);

    // Drugi prawy klik na wiadomości: dalej wyłączone, bez migania.
    await click(tester, tester.getCenter(find.text('Cześć Bob!')));
    expect(menus, 2);
    expect(calls, ['disableContextMenu', 'disableContextMenu']);

    // Kolejne naciśnięcie gdzie indziej przywraca menu przeglądarki.
    await click(tester, tester.getCenter(find.text('poza')));
    expect(calls.last, 'enableContextMenu');
    expect(menus, 2);
  });

  testWidgets('link w tekście wiadomości: menu przeglądarki, bez menu '
      'aplikacji', (tester) async {
    var menus = 0;
    await tester.pumpWidget(
      app(testTile(body: linkBody(), onMenu: (_, _) => menus++)),
    );
    final text = find
        .byType(RichText)
        .evaluate()
        .firstWhere(
          (e) => (e.widget as RichText).text.toPlainText().contains('stronę'),
        );
    final paragraph = text.renderObject! as RenderParagraph;
    final full = paragraph.text.toPlainText();
    final start = full.indexOf('stronę');
    final boxes = paragraph.getBoxesForSelection(
      TextSelection(baseOffset: start, extentOffset: start + 3),
    );
    final link = paragraph.localToGlobal(boxes.first.toRect().center);
    await click(tester, link);
    expect(menus, 0);
    expect(calls, isEmpty);

    // Zwykły tekst tej samej wiadomości: menu aplikacji.
    final plain = paragraph.localToGlobal(
      paragraph
          .getBoxesForSelection(
            const TextSelection(baseOffset: 0, extentOffset: 3),
          )
          .first
          .toRect()
          .center,
    );
    await click(tester, plain);
    expect(menus, 1);
    expect(calls, ['disableContextMenu']);
  });

  testWidgets('pole tekstowe: menu przeglądarki zostaje', (tester) async {
    await tester.pumpWidget(app(const TextField()));
    await click(tester, tester.getCenter(find.byType(TextField)));
    expect(calls, isEmpty);
  });

  // Tylko w przeglądarce (`flutter test --platform chrome`): pola tekstowe czytają
  // [BrowserContextMenu.enabled] tylko przy `kIsWeb`.
  testWidgets(
    'web: pole tekstowe po menu wiadomości ma tylko menu przeglądarki, '
    'bez własnego paska',
    (tester) async {
      await tester.pumpWidget(
        app(
          Column(
            children: [
              testTile(onMenu: (_, _) {}),
              const TextField(),
            ],
          ),
        ),
      );
      await click(tester, tester.getCenter(find.text('Cześć Bob!')));
      await tester.pumpAndSettle();
      expect(calls, ['disableContextMenu']);

      // Silnik web odpowiada na `enableContextMenu` dopiero po puszczeniu przycisku.
      final reply = Completer<void>();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.contextMenu, (call) async {
            calls.add(call.method);
            await reply.future;
            return null;
          });
      await click(tester, tester.getCenter(find.byType(TextField)));
      reply.complete();
      await tester.pumpAndSettle();
      expect(calls.last, 'enableContextMenu');
      expect(BrowserContextMenu.enabled, isTrue);
      expect(find.byType(AdaptiveTextSelectionToolbar), findsNothing);
    },
    skip: !kIsWeb,
  );

  testWidgets('pokój na liście: menu aplikacji, bez menu przeglądarki', (
    tester,
  ) async {
    var menus = 0;
    await tester.pumpWidget(
      app(
        RcRoomTile(
          title: 'general',
          onTap: () {},
          icon: RcIcons.hash,
          menuLabel: 'Menu pokoju',
          onMenu: (_, _) async => menus++,
        ),
      ),
    );
    await click(tester, tester.getCenter(find.text('general')));
    expect(menus, 1);
    expect(calls, ['disableContextMenu']);
  });

  testWidgets('poza web nic nie zmienia', (tester) async {
    RcBrowserContextMenu.debugIsWeb = false;
    var menus = 0;
    await tester.pumpWidget(app(testTile(onMenu: (_, _) => menus++)));
    await click(tester, tester.getCenter(find.text('Cześć Bob!')));
    expect(menus, 1);
    expect(calls, isEmpty);
  });
}
