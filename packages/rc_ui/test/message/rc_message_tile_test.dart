import 'dart:ui' show Tristate;

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/md.dart';
import 'package:rc_ui/rc_ui.dart';

import '../components/podstawy_support.dart';
import '../support/golden_matrix.dart';
import 'support.dart';
import 'tile_rows.dart';

/// Aplikacja z kafelkiem (lub kilkoma) w kolumnie o szerokości [width].
Widget _app(
  Widget child, {
  RcInputProfile profile = RcInputProfile.desktop,
  double scale = 1,
  double width = 600,
  String theme = 'light',
  TextDirection direction = TextDirection.ltr,
}) => MaterialApp(
  debugShowCheckedModeBanner: false,
  theme: buildThemeData(
    RcThemes.byId(theme, metrics: RcMetrics.forProfile(profile).scaled(scale))!,
  ),
  themeAnimationDuration: Duration.zero,
  home: Directionality(
    textDirection: direction,
    child: Material(
      type: MaterialType.transparency,
      child: Align(
        alignment: AlignmentDirectional.topStart,
        child: Padding(
          padding: const EdgeInsets.only(top: 40),
          child: SizedBox(width: width, child: child),
        ),
      ),
    ),
  ),
);

Finder get _tile => find.byType(RcMessageTile);
Finder get _toolbar => find.byType(RcMessageHoverToolbar);

Color? _surface(WidgetTester tester) {
  final box = tester.widget<DecoratedBox>(
    find.descendant(of: _tile, matching: find.byType(DecoratedBox)).first,
  );
  return (box.decoration as BoxDecoration).color;
}

/// Treść, która liczy swoje budowy.
class _CountingBody extends StatelessWidget {
  const _CountingBody(this.builds);

  final List<int> builds;

  @override
  Widget build(BuildContext context) {
    builds[0]++;
    return const Text('treść');
  }
}

void main() {
  const light = rcPaletteLight;

  group('wymiary (§3.3)', () {
    for (final (profile, scale, full, sequential, padH) in [
      (RcInputProfile.desktop, 1.0, 52.0, 32.0, 24.0),
      // Dotyk: nazwa i tekst 16/22, więc 4 + 22 + 2 + 22 + 2 + 4.
      (RcInputProfile.touch, 1.0, 56.0, 34.0, 12.0),
      (RcInputProfile.desktop, 1.5, 78.0, 48.0, 36.0),
    ]) {
      testWidgets('${profile.name} ×$scale: pełna $full, sekwencyjna '
          '$sequential', (tester) async {
        useView(tester, textScale: scale);
        await tester.pumpWidget(
          _app(
            Column(
              children: [
                testTile(roles: const []),
                testTile(sequential: true),
              ],
            ),
            profile: profile,
            scale: scale,
          ),
        );
        final tiles = _tile.evaluate().toList();
        final first = tester.getRect(find.byWidget(tiles[0].widget));
        final second = tester.getRect(find.byWidget(tiles[1].widget));
        expect(first.height, full);
        expect(second.height, sequential);
        final avatar = tester.getRect(find.byType(RcAvatar));
        expect(avatar.left - first.left, padH);
        expect(avatar.width, 36 * scale);
        // Treść za kolumną awatara 36 i odstępem 8.
        final text = tester.getRect(find.text('Cześć Bob!').first);
        expect(text.left - first.left, padH + 44 * scale);
      });
    }

    testWidgets('awatar 2 px niżej, nagłówek 20, treść p2 14/20', (
      tester,
    ) async {
      await tester.pumpWidget(_app(testTile()));
      final tile = tester.getRect(_tile);
      expect(tester.getRect(find.byType(RcAvatar)).top - tile.top, 6);
      final name = tester.widget<Text>(find.text('alice'));
      expect(name.style!.fontSize, 14);
      expect(name.style!.fontWeight, FontWeight.w700);
      expect(name.style!.color, light.fontTitlesLabels);
      final time = tester.widget<Text>(find.text('9:39 PM'));
      expect(time.style!.fontSize, 12);
      expect(time.style!.color, light.fontSecondaryInfo);
      final body = tester.renderObject<RenderParagraph>(
        find.descendant(
          of: find.byType(RcMessageBody),
          matching: find.byType(RichText),
        ),
      );
      expect(body.text.style!.fontSize, 14);
      expect(find.byType(RcRoleTag), findsOneWidget);
    });

    testWidgets('dotyk: nazwa 16/22 600, godzina 13/18, treść 16/22', (
      tester,
    ) async {
      await tester.pumpWidget(_app(testTile(), profile: RcInputProfile.touch));
      final name = tester.widget<Text>(find.text('alice')).style!;
      expect((name.fontSize, name.fontSize! * name.height!), (16, 22));
      expect(name.fontWeight, FontWeight.w600);
      final time = tester.widget<Text>(find.text('9:39 PM')).style!;
      expect((time.fontSize, time.fontSize! * time.height!), (13, 18));
      final body = tester
          .renderObject<RenderParagraph>(
            find.descendant(
              of: find.byType(RcMessageBody),
              matching: find.byType(RichText),
            ),
          )
          .text
          .style!;
      expect((body.fontSize, body.fontSize! * body.height!), (16, 22));
    });

    testWidgets('RcMessageBody poza kafelkiem też ma 16/22 na dotyku', (
      tester,
    ) async {
      await tester.pumpWidget(
        _app(textBody('tekst'), profile: RcInputProfile.touch),
      );
      expect(tester.getSize(find.byType(RcMessageBody)).height, 22);
    });
  });

  group('pasek akcji (§3.3)', () {
    testWidgets('najechanie: tło surfaceHover, pasek 162×34 nad wierszem, '
        '24 wyżej i 20 od końca; zjechanie chowa', (tester) async {
      await tester.pumpWidget(_app(testTile()));
      expect(_toolbar, findsNothing);
      expect(_surface(tester), isNull);
      final mouse = await addMouse(tester);
      await mouse.moveTo(tester.getCenter(_tile));
      await tester.pump();
      expect(_surface(tester), light.surfaceHover);
      final tile = tester.getRect(_tile);
      final bar = tester.getRect(_toolbar);
      expect(bar.size, const Size(162, 34));
      expect(bar.top, tile.top - 24);
      expect(bar.right, tile.right - 20);
      // Godzina na podświetlonym wierszu ma fontDefault (kontrast, §4.3).
      expect(
        tester.widget<Text>(find.text('9:39 PM')).style!.color,
        light.fontDefault,
      );
      // Przejście z wiersza na pasek (także na część nad wierszem) go nie
      // chowa.
      await mouse.moveTo(bar.topCenter + const Offset(0, 4));
      await tester.pump();
      expect(_toolbar, findsOneWidget);
      await mouse.moveTo(const Offset(5, 500));
      await tester.pump();
      expect(_toolbar, findsNothing);
      expect(_surface(tester), isNull);
    });

    testWidgets('przyciski paska wołają akcje, ⋮ podaje swój prostokąt', (
      tester,
    ) async {
      final log = <String>[];
      final menus = <(Rect, PointerDeviceKind?)>[];
      await tester.pumpWidget(
        _app(
          testTile(
            actions: testActions(log.add),
            onMenu: (rect, kind) => menus.add((rect, kind)),
          ),
        ),
      );
      final mouse = await addMouse(tester);
      await mouse.moveTo(tester.getCenter(_tile));
      await tester.pump();
      await tester.tap(find.bySemanticsLabel('Cytuj'));
      expect(log, ['Cytuj']);
      final kebab = find.bySemanticsLabel('Więcej');
      await tester.tap(kebab);
      expect(menus.single.$1, tester.getRect(kebab));
      expect(menus.single.$2, isNull);
    });

    testWidgets('profil dotykowy: bez paska także przy myszy', (tester) async {
      await tester.pumpWidget(_app(testTile(), profile: RcInputProfile.touch));
      final mouse = await addMouse(tester);
      await mouse.moveTo(tester.getCenter(_tile));
      await tester.pump();
      expect(_toolbar, findsNothing);
      expect(_surface(tester), rcPaletteLight.surfaceHover);
    });

    testWidgets('menuOpen: pasek widoczny bez myszy, ⋮ aktywne', (
      tester,
    ) async {
      await tester.pumpWidget(_app(testTile(menuOpen: true)));
      // Zmiana parametru pokazuje pasek klatkę później.
      await tester.pump();
      expect(_toolbar, findsOneWidget);
      final kebab = tester.widget<RcIconButton>(
        find.widgetWithIcon(RcIconButton, RcIcons.kebab),
      );
      expect(kebab.active, isTrue);
      await tester.pumpWidget(_app(testTile()));
      await tester.pump();
      expect(_toolbar, findsNothing);
    });

    testWidgets('RTL: pasek 20 od lewej krawędzi wiersza', (tester) async {
      await tester.pumpWidget(
        _app(testTile(menuOpen: true), direction: TextDirection.rtl),
      );
      await tester.pump();
      expect(tester.getRect(_toolbar).left, tester.getRect(_tile).left + 20);
    });

    testWidgets('bez akcji i menu nie ma paska', (tester) async {
      await tester.pumpWidget(
        _app(
          RcMessageTile(
            body: textBody('a'),
            semanticLabel: 'a',
            name: 'alice',
            menuOpen: true,
          ),
        ),
      );
      await tester.pump();
      expect(_toolbar, findsNothing);
    });
  });

  group('klawiatura', () {
    testWidgets('Tab: kafelek z pierścieniem i paskiem, potem przyciski '
        'paska; Enter wywołuje akcję', (tester) async {
      final log = <String>[];
      final node = testFocusNode();
      final after = testFocusNode();
      await tester.pumpWidget(
        _app(
          Column(
            children: [
              testTile(focusNode: node, actions: testActions(log.add)),
              Focus(focusNode: after, child: const SizedBox(height: 10)),
            ],
          ),
        ),
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      // Fokus zmienia się w trakcie klatki, więc pasek pojawia się w kolejnej.
      await tester.pump();
      await tester.pump();
      expect(node.hasPrimaryFocus, isTrue);
      expect(_toolbar, findsOneWidget);
      expect(_surface(tester), light.surfaceHover);
      final ring = tester.widget<DecoratedBox>(
        find.descendant(of: _tile, matching: find.byType(DecoratedBox)).at(1),
      );
      expect(
        (ring.decoration as BoxDecoration).border,
        Border.all(color: light.strokeHighlight, width: 2),
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      // Fokus w pasku: pasek zostaje, kafelek bez pierścienia.
      expect(_toolbar, findsOneWidget);
      expect(node.hasFocus && !node.hasPrimaryFocus, isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      expect(log, ['Dodaj reakcję']);
      // Za paskiem fokus wychodzi z kafelka i pasek znika.
      for (var i = 0; i < 5; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      }
      await tester.pump();
      await tester.pump();
      expect(after.hasPrimaryFocus, isTrue);
      expect(_toolbar, findsNothing);
    });

    testWidgets('autor: Tab z kafelka na nazwę, Enter otwiera kartę osoby', (
      tester,
    ) async {
      var opened = 0;
      final node = testFocusNode();
      await tester.pumpWidget(
        _app(
          RcMessageTile(
            focusNode: node,
            name: 'alice',
            body: const Text('Treść'),
            semanticLabel: 'alice: Treść',
            onAuthor: () => opened++,
            authorLabel: 'Informacje o alice',
          ),
        ),
      );
      await focus(tester, node);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(node.hasFocus && !node.hasPrimaryFocus, isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      expect(opened, 1);
    });

    testWidgets('klawisz menu i Shift+F10 otwierają menu przy kafelku', (
      tester,
    ) async {
      final menus = <(Rect, PointerDeviceKind?)>[];
      final node = testFocusNode();
      await tester.pumpWidget(
        _app(
          testTile(
            focusNode: node,
            onMenu: (rect, kind) => menus.add((rect, kind)),
          ),
        ),
      );
      await focus(tester, node);
      await tester.sendKeyEvent(LogicalKeyboardKey.contextMenu);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.f10);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.f10);
      final rect = tester.getRect(_tile);
      expect(menus, [(rect, null), (rect, null)]);
    });

    testWidgets('fokus z dotyku nie pokazuje paska', (tester) async {
      final node = testFocusNode();
      await tester.pumpWidget(_app(testTile(focusNode: node)));
      FocusManager.instance.highlightStrategy =
          FocusHighlightStrategy.alwaysTouch;
      addTearDown(
        () => FocusManager.instance.highlightStrategy =
            FocusHighlightStrategy.automatic,
      );
      await focus(tester, node);
      expect(_toolbar, findsNothing);
      // Przełączenie na klawiaturę w trakcie fokusu pokazuje pasek.
      FocusManager.instance.highlightStrategy =
          FocusHighlightStrategy.alwaysTraditional;
      await tester.pump();
      expect(_toolbar, findsOneWidget);
    });
  });

  group('wskaźnik', () {
    testWidgets('prawy przycisk myszy: menu w punkcie kliknięcia, także na '
        'tekście, bez menu zaznaczania', (tester) async {
      final menus = <(Rect, PointerDeviceKind?)>[];
      await tester.pumpWidget(
        _app(testTile(onMenu: (rect, kind) => menus.add((rect, kind)))),
      );
      final at = tester.getCenter(find.text('Cześć Bob!'));
      final g = await tester.startGesture(
        at,
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryMouseButton,
      );
      await g.up();
      await tester.pump();
      expect(menus, [
        (Rect.fromLTWH(at.dx, at.dy, 0, 0), PointerDeviceKind.mouse),
      ]);
      expect(find.byType(AdaptiveTextSelectionToolbar), findsNothing);
    });

    testWidgets('przeciąganie myszą dalej zaznacza tekst', (tester) async {
      await tester.pumpWidget(_app(testTile(text: 'Zaznacz mnie proszę')));
      final text = find.text('Zaznacz mnie proszę');
      final rect = tester.getRect(text);
      final g = await tester.startGesture(
        rect.centerLeft + const Offset(1, 0),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pump();
      await g.moveTo(rect.centerRight - const Offset(1, 0));
      await tester.pump();
      await g.up();
      await tester.pump();
      final paragraph = tester.renderObject<RenderParagraph>(
        find.descendant(
          of: find.byType(RcMessageBody),
          matching: find.byType(RichText),
        ),
      );
      expect(paragraph.selections, isNotEmpty);
      expect(paragraph.selections.first.isCollapsed, isFalse);
    });

    testWidgets('dotyk: przytrzymanie otwiera menu, treść nie zaznacza', (
      tester,
    ) async {
      final menus = <(Rect, PointerDeviceKind?)>[];
      await tester.pumpWidget(
        _app(
          testTile(onMenu: (rect, kind) => menus.add((rect, kind))),
          profile: RcInputProfile.touch,
        ),
      );
      final at = tester.getCenter(find.text('Cześć Bob!'));
      await tester.longPressAt(at);
      await tester.pump();
      expect(menus, [
        (Rect.fromLTWH(at.dx, at.dy, 0, 0), PointerDeviceKind.touch),
      ]);
      expect(find.byType(SelectionArea), findsNothing);
    });

    testWidgets('przytrzymanie myszą nie otwiera menu', (tester) async {
      var menus = 0;
      await tester.pumpWidget(_app(testTile(onMenu: (_, _) => menus++)));
      final g = await tester.startGesture(
        tester.getCenter(_tile),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pump(const Duration(seconds: 1));
      await g.up();
      expect(menus, 0);
    });

    testWidgets('najechanie nie przebudowuje treści', (tester) async {
      final builds = [0];
      await tester.pumpWidget(_app(testTile(body: _CountingBody(builds))));
      expect(builds[0], 1);
      final mouse = await addMouse(tester);
      await mouse.moveTo(tester.getCenter(_tile));
      await tester.pump();
      await mouse.moveTo(const Offset(5, 500));
      await tester.pump();
      expect(builds[0], 1);
    });
  });

  group('semantyka', () {
    testWidgets('jedna etykieta wiadomości, nagłówek pominięty, akcje '
        'paska i menu dla czytnika', (tester) async {
      final handle = tester.ensureSemantics();
      final log = <String>[];
      final menus = <(Rect, PointerDeviceKind?)>[];
      await tester.pumpWidget(
        _app(
          testTile(
            actions: testActions(log.add),
            onMenu: (rect, kind) => menus.add((rect, kind)),
            editedLabel: 'Edytowano',
          ),
        ),
      );
      final node = find.bySemanticsLabel('alice, 9:39 PM. Cześć Bob!');
      expect(node, findsOneWidget);
      expect(find.bySemanticsLabel('9:39 PM'), findsNothing);
      expect(find.bySemanticsLabel('Owner'), findsNothing);
      expect(find.bySemanticsLabel('Edytowano'), findsNothing);
      final data = tester.getSemantics(node).getSemanticsData();
      expect(data.hasAction(SemanticsAction.longPress), isTrue);
      expect(data.hasAction(SemanticsAction.customAction), isTrue);
      expect(data.flagsCollection.isFocused, isNot(Tristate.none));
      expect(data.customSemanticsActionIds, hasLength(5));
      final semanticsNode = find.semantics.byLabel(
        'alice, 9:39 PM. Cześć Bob!',
      );
      for (final actionId in data.customSemanticsActionIds!) {
        tester.semantics.performAction(
          semanticsNode,
          SemanticsAction.customAction,
          args: actionId,
        );
      }
      await tester.pump();
      expect(log, ['Dodaj reakcję', 'Cytuj', 'Odpowiedz w wątku', 'Przekaż']);
      expect(menus.single.$1, tester.getRect(_tile));
      tester.semantics.longPress(semanticsNode);
      expect(menus, hasLength(2));
      handle.dispose();
    });

    testWidgets('zwykły tekst treści nie powtarza się po etykiecie', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        _app(
          testTile(
            body: RcMessageBody(
              blocks: const [
                MdHeading(2, [MdText('Plan')]),
                MdParagraph([MdText('Cześć Bob!')]),
                MdUnorderedList([
                  MdListItem([MdText('punkt')]),
                ]),
              ],
              options: testOptions(),
            ),
          ),
        ),
      );
      final tile = find.semantics.byLabel('alice, 9:39 PM. Cześć Bob!');
      expect(tile, findsOne);
      // Pod kafelkiem nie ma ani tekstu, ani pustych węzłów nagłówka i
      // znaczników listy.
      expect(
        find.semantics.descendant(
          of: tile,
          matching: find.semantics.byPredicate((_) => true),
        ),
        findsNothing,
      );
      // Poza kafelkiem treść czyta się jak dotąd.
      await tester.pumpWidget(_app(textBody('Cześć Bob!')));
      expect(find.bySemanticsLabel('Cześć Bob!'), findsOne);
      handle.dispose();
    });

    testWidgets('fokus bez klawiatury (czytnik, dotyk) też jest w semantyce', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final node = testFocusNode();
      FocusManager.instance.highlightStrategy =
          FocusHighlightStrategy.alwaysTouch;
      addTearDown(
        () => FocusManager.instance.highlightStrategy =
            FocusHighlightStrategy.automatic,
      );
      await tester.pumpWidget(_app(testTile(focusNode: node)));
      await focus(tester, node);
      final data = tester
          .getSemantics(find.bySemanticsLabel('alice, 9:39 PM. Cześć Bob!'))
          .getSemanticsData();
      expect(data.flagsCollection.isFocused, Tristate.isTrue);
      handle.dispose();
    });

    testWidgets('klikalne elementy treści zostają osobnymi pozycjami', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        _app(
          testTile(
            failure: testFailure(),
            body: RcMessageBody(
              blocks: const [
                MdParagraph([
                  MdText('Zobacz '),
                  MdLink('https://flutter.dev', [MdText('link')]),
                ]),
              ],
              options: testOptions(onLinkTap: (_) {}),
            ),
          ),
        ),
      );
      expect(
        find.semantics.byLabel('link').evaluate().single,
        isSemantics(isLink: true, hasTapAction: true),
      );
      expect(find.bySemanticsLabel('Ponów'), findsOneWidget);
      handle.dispose();
    });
  });

  group('stany', () {
    testWidgets('edycja warning2, podświetlenie surfaceNeutral', (
      tester,
    ) async {
      await tester.pumpWidget(_app(testTile(editing: true)));
      expect(_surface(tester), light.statusBackgroundWarning2);
      await tester.pumpWidget(_app(testTile(highlighted: true)));
      expect(_surface(tester), light.surfaceNeutral);
    });

    testWidgets('oczekująca: treść z kryciem 0,4, nagłówek pełny', (
      tester,
    ) async {
      await tester.pumpWidget(_app(testTile(pending: true)));
      final opacity = tester.widget<Opacity>(
        find.ancestor(
          of: find.byType(RcMessageBody),
          matching: find.byType(Opacity),
        ),
      );
      expect(opacity.opacity, 0.4);
      expect(
        find.ancestor(of: find.text('alice'), matching: find.byType(Opacity)),
        findsNothing,
      );
    });

    testWidgets('błąd: komunikat, Ponów i Usuń', (tester) async {
      final log = <String>[];
      await tester.pumpWidget(
        _app(
          testTile(
            failure: testFailure(
              onRetry: () => log.add('ponów'),
              onDelete: () => log.add('usuń'),
            ),
          ),
        ),
      );
      expect(
        tester.widget<Text>(find.text('Nie wysłano')).style!.color,
        light.fontDanger,
      );
      await tester.tap(find.text('Ponów'));
      await tester.tap(find.text('Usuń'));
      expect(log, ['ponów', 'usuń']);
    });

    testWidgets('znaczniki: edycja, przypięcie, gwiazdka z podpowiedziami; '
        'w sekwencyjnej w kolumnie awatara', (tester) async {
      Future<void> pump({required bool sequential}) => tester.pumpWidget(
        _app(
          testTile(
            sequential: sequential,
            editedLabel: 'Edytowano wczoraj',
            pinnedLabel: 'Przypięta',
            starredLabel: 'Z gwiazdką',
          ),
        ),
      );
      await pump(sequential: false);
      for (final icon in [RcIcons.edit, RcIcons.pin, RcIcons.starFilled]) {
        expect(find.byIcon(icon), findsOneWidget);
      }
      final tooltips = tester
          .widgetList<RcTooltip>(find.byType(RcTooltip))
          .map((t) => t.message);
      expect(
        tooltips,
        containsAll([
          '22 grudnia 2026 21:39',
          'Edytowano wczoraj',
          'Przypięta',
          'Z gwiazdką',
        ]),
      );
      await pump(sequential: true);
      final text = tester.getRect(find.text('Cześć Bob!'));
      expect(
        tester.getRect(find.byIcon(RcIcons.edit)).right,
        lessThan(text.left),
      );
    });

    testWidgets('zaszyfrowana: klucz z podpowiedzią przed innymi znacznikami', (
      tester,
    ) async {
      await tester.pumpWidget(
        _app(
          testTile(
            encryptedLabel: 'Zaszyfrowana end-to-end',
            pinnedLabel: 'Przypięta',
          ),
        ),
      );
      expect(find.byTooltip('Zaszyfrowana end-to-end'), findsOneWidget);
      expect(
        tester.getRect(find.byIcon(RcIcons.key)).left,
        lessThan(tester.getRect(find.byIcon(RcIcons.pin)).left),
      );
      await tester.pumpWidget(_app(testTile()));
      expect(find.byIcon(RcIcons.key), findsNothing);
    });

    testWidgets('miejsca w kolejności: załączniki, podgląd, reakcje, wątek', (
      tester,
    ) async {
      await tester.pumpWidget(
        _app(
          testTile(
            attachments: const Text('załącznik'),
            linkPreview: const Text('podgląd'),
            reactions: const Text('reakcje'),
            thread: const Text('wątek'),
          ),
        ),
      );
      final tops = [
        for (final s in [
          'Cześć Bob!',
          'załącznik',
          'podgląd',
          'reakcje',
          'wątek',
        ])
          tester.getRect(find.text(s)).top,
      ];
      expect(tops, orderedEquals([...tops]..sort()));
      // Odstęp 4 między miejscami.
      expect(tops[2] - tops[1], 20 + 4);
    });
  });

  group('wąsko i duży tekst', () {
    for (final profile in RcInputProfile.values) {
      for (final scale in [1.5, 2.0]) {
        testWidgets('${profile.name}, tekst ×$scale, 320 px: bez przepełnień', (
          tester,
        ) async {
          useView(tester, size: const Size(320, 900), textScale: scale);
          await tester.pumpWidget(
            _app(
              Column(
                children: [
                  const RcDayDivider(label: 'Poniedziałek, 22 grudnia 2026'),
                  const RcUnreadDivider(label: 'Nieprzeczytane wiadomości'),
                  testTile(
                    name: 'Aleksandra Konstantynopolitańczykiewicz',
                    username: '@aleksandra.konstantynopolitanczykiewicz',
                    roles: const ['Administrator', 'Moderator', 'Owner'],
                    editedLabel: 'e',
                    pinnedLabel: 'p',
                    starredLabel: 's',
                    failure: testFailure(),
                    menuOpen: true,
                  ),
                  testTile(
                    sequential: true,
                    editedLabel: 'e',
                    pinnedLabel: 'p',
                    starredLabel: 's',
                  ),
                  const RcSystemMessageTile(
                    text: 'Aleksandra zmienia temat pokoju na bardzo długi',
                    time: '21:39',
                  ),
                ],
              ),
              profile: profile,
              width: 320,
            ),
          );
          expect(tester.takeException(), isNull);
          expect(tester.getSize(_tile.first).width, 320);
        });
      }
    }
  });

  group('separatory', () {
    testWidgets('dzień: 36, dymek na środku, linie strokeExtraLight', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        _app(const RcDayDivider(label: 'Dzisiaj'), width: 400),
      );
      final rect = tester.getRect(find.byType(RcDayDivider));
      expect(rect.height, 36);
      expect(tester.getCenter(find.byType(RcBubble)).dx, rect.center.dx);
      expect(tester.getSize(find.byType(RcBubble)).height, 20);
      expect(find.byType(RcDivider), findsNWidgets(2));
      // Linia 1 px na pełnym pikselu, jak w oryginale (18 od góry), a nie
      // rozmyta na dwa wiersze.
      expect(tester.getRect(find.byType(RcDivider).first).top - rect.top, 18);
      expect(
        tester.getSemantics(find.bySemanticsLabel('Dzisiaj')),
        matchesSemantics(label: 'Dzisiaj', isHeader: true),
      );
      handle.dispose();
    });

    testWidgets('nieprzeczytane: linia strokeError, etykieta c2 fontDanger '
        'przy końcu', (tester) async {
      await tester.pumpWidget(
        _app(const RcUnreadDivider(label: 'unread messages'), width: 400),
      );
      final rect = tester.getRect(find.byType(RcUnreadDivider));
      expect(rect.height, 16);
      final label = find.text('unread messages');
      expect(tester.getRect(label).right, rect.right - 20);
      final style = tester.widget<Text>(label).style!;
      expect((style.fontSize, style.fontWeight), (12, FontWeight.w700));
      expect(style.color, light.fontDanger);
      final line = tester.widget<ColoredBox>(
        find.descendant(
          of: find.byType(RcUnreadDivider),
          matching: find.byType(ColoredBox),
        ),
      );
      expect(line.color, light.strokeError);
      final lineTop = tester
          .getRect(
            find.descendant(
              of: find.byType(RcUnreadDivider),
              matching: find.byType(ColoredBox),
            ),
          )
          .top;
      expect(lineTop - rect.top, 7);
    });
  });

  group('wiadomość systemowa', () {
    testWidgets('36 wysokości, awatar 18, etykieta z godziną', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        _app(
          Builder(
            builder: (context) => RcSystemMessageTile(
              text: 'alice dołącza do kanału',
              time: '21:39',
              avatar: RcAvatar(
                name: 'alice',
                size: RcMetrics.of(context).systemMessageAvatar,
              ),
            ),
          ),
        ),
      );
      expect(tester.getSize(find.byType(RcSystemMessageTile)).height, 36);
      expect(tester.getSize(find.byType(RcAvatar)), const Size(18, 18));
      expect(
        find.bySemanticsLabel('alice dołącza do kanału, 21:39'),
        findsOneWidget,
      );
      handle.dispose();
    });

    testWidgets('z archiwum: ikona z podpowiedzią po godzinie i w etykiecie', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        _app(
          const RcSystemMessageTile(
            text: 'alice dołącza do kanału',
            time: '21:39',
            archivedLabel: 'Tylko na tym urządzeniu',
          ),
        ),
      );
      final icon = find.byIcon(RcIcons.archive);
      expect(icon, findsOneWidget);
      expect(
        tester.getRect(icon).left,
        greaterThan(tester.getRect(find.text('21:39')).right),
      );
      expect(
        find.byWidgetPredicate(
          (w) => w is RcTooltip && w.message == 'Tylko na tym urządzeniu',
        ),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel(
          'alice dołącza do kanału, 21:39, Tylko na tym urządzeniu',
        ),
        findsOneWidget,
      );
      handle.dispose();
    });
  });

  group('kanarek (§2.10)', () {
    canaryTest(
      'RcMessageTile',
      tileGoldenRows,
      states: const [GoldenState.normal, GoldenState.hover],
    );
    canaryTest(
      'RcMessageTile, stany',
      tileStateGoldenRows,
      states: const [GoldenState.normal, GoldenState.focus],
    );
    canaryTest(
      'RcSystemMessageTile',
      systemTileGoldenRows,
      states: const [GoldenState.normal],
    );
    canaryTest('RcMessageHoverToolbar', toolbarGoldenRows);
    canaryTest(
      'separatory',
      dividerGoldenRows,
      states: const [GoldenState.normal],
    );
  });
}
