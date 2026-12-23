import 'dart:ui' show CheckedState, SemanticsAction, SemanticsRole, Tristate;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import '../support/golden_matrix.dart';
import 'ikony.dart';

/// Menu akcji wiadomości jak w oryginale (zrzut 09), z pozycją nieaktywną.
const rcMenuSampleSections = [
  RcMenuSection(
    items: [
      RcMenuItem(
        value: 'dyskusja',
        label: 'Rozpocznij dyskusję',
        icon: RcIcons.discussion,
      ),
    ],
  ),
  RcMenuSection(
    items: [
      RcMenuItem(value: 'obserwuj', label: 'Obserwuj', icon: RcIcons.bell),
      RcMenuItem(
        value: 'gwiazdka',
        label: 'Oznacz gwiazdką',
        icon: RcIcons.star,
        enabled: false,
      ),
      RcMenuItem(
        value: 'nieprzeczytane',
        label: 'Nieprzeczytane',
        icon: RcIcons.flag,
      ),
    ],
  ),
  RcMenuSection(
    title: 'Kopiuj',
    items: [
      RcMenuItem(value: 'link', label: 'Link', icon: RcIcons.link),
      RcMenuItem(value: 'tekst', label: 'Tekst', icon: RcIcons.copy),
    ],
  ),
  RcMenuSection(
    items: [
      RcMenuItem(
        value: 'zglos',
        label: 'Zgłoś',
        icon: RcIcons.warning,
        danger: true,
      ),
    ],
  ),
];

/// Ekran z jednym przyciskiem otwierającym menu; wynik w [results].
class _Screen extends StatelessWidget {
  const _Screen({
    required this.results,
    this.alignment = Alignment.topLeft,
    this.sections = rcMenuSampleSections,
    this.kind = PointerDeviceKind.mouse,
    this.node,
  });

  final List<String?> results;
  final Alignment alignment;
  final List<RcMenuSection<String>> sections;
  final PointerDeviceKind? kind;
  final FocusNode? node;

  @override
  Widget build(BuildContext context) => Align(
    alignment: alignment,
    child: Padding(
      padding: const EdgeInsets.all(20),
      child: Builder(
        builder: (context) => RcButton(
          focusNode: node,
          onPressed: () async {
            results.add(
              await showRcMenu<String>(
                context: context,
                sections: sections,
                semanticLabel: 'Akcje',
                pointerKind: kind,
              ),
            );
          },
          child: const Text('Więcej'),
        ),
      ),
    ),
  );
}

Future<void> _pump(
  WidgetTester tester,
  Widget screen, {
  Size size = const Size(1200, 900),
  RcThemeBundle? theme,
}) async {
  useFixedView(tester, size: size);
  await tester.pumpWidget(
    MaterialApp(
      theme: buildThemeData(theme ?? RcThemes.light()),
      themeAnimationDuration: Duration.zero,
      home: Scaffold(body: screen),
    ),
  );
}

Future<void> _open(WidgetTester tester) async {
  await tester.tap(find.byType(RcButton));
  await tester.pumpAndSettle();
}

Finder _tile(String label) =>
    find.ancestor(of: find.text(label), matching: find.byType(RcMenuItemTile));

FocusNode? get _focused => FocusManager.instance.primaryFocus;

bool _isFocused(WidgetTester tester, String label) {
  final node = _focused;
  if (node?.context == null) return false;
  return find
      .descendant(
        of: _tile(label),
        matching: find.byWidget(node!.context!.widget),
      )
      .evaluate()
      .isNotEmpty;
}

void main() {
  setUpAll(loadMaterialIcons);

  group('wybór sposobu pokazania', () {
    Future<RcMenuPresentation> resolve(
      WidgetTester tester, {
      required double width,
      RcMetrics? metrics,
      PointerDeviceKind? kind,
    }) async {
      useFixedView(tester, size: Size(width, 800));
      late RcMenuPresentation result;
      await tester.pumpWidget(
        MaterialApp(
          theme: buildThemeData(RcThemes.light(metrics: metrics)),
          themeAnimationDuration: Duration.zero,
          home: Builder(
            builder: (context) {
              result = resolveRcMenuPresentation(context, pointerKind: kind);
              return const SizedBox.shrink();
            },
          ),
        ),
      );
      return result;
    }

    testWidgets('szerokość ≥ 768 i mysz: okienko, < 768: arkusz', (
      tester,
    ) async {
      expect(
        await resolve(tester, width: 768, kind: PointerDeviceKind.mouse),
        RcMenuPresentation.popover,
      );
      expect(
        await resolve(tester, width: 767, kind: PointerDeviceKind.mouse),
        RcMenuPresentation.sheet,
      );
      expect(await resolve(tester, width: 1200), RcMenuPresentation.popover);
    });

    testWidgets('dotyk: arkusz także na szerokim ekranie', (tester) async {
      expect(
        await resolve(tester, width: 1200, kind: PointerDeviceKind.touch),
        RcMenuPresentation.sheet,
      );
      expect(
        await resolve(tester, width: 1200, metrics: RcMetrics.touch()),
        RcMenuPresentation.sheet,
      );
      // Tablet z myszą: okienko.
      expect(
        await resolve(
          tester,
          width: 1200,
          metrics: RcMetrics.touch(),
          kind: PointerDeviceKind.mouse,
        ),
        RcMenuPresentation.popover,
      );
    });
  });

  group('menu na żywo (live)', () {
    const pin = RcMenuSection(
      items: [
        RcMenuItem(value: 'przypnij', label: 'Przypnij', icon: RcIcons.pin),
      ],
    );
    const copy = RcMenuSection(
      items: [RcMenuItem(value: 'kopiuj', label: 'Kopiuj', icon: RcIcons.copy)],
    );

    for (final kind in [PointerDeviceKind.mouse, PointerDeviceKind.touch]) {
      testWidgets('${kind.name}: otwarte menu zmienia pozycje, a bez pozycji '
          'się zamyka', (tester) async {
        final live = ValueNotifier<List<RcMenuSection<String>>>([copy]);
        addTearDown(live.dispose);
        final results = <String?>[];
        await _pump(
          tester,
          Builder(
            builder: (context) => RcButton(
              onPressed: () async => results.add(
                await showRcMenu<String>(
                  context: context,
                  sections: live.value,
                  live: live,
                  pointerKind: kind,
                ),
              ),
              child: const Text('Więcej'),
            ),
          ),
        );
        await _open(tester);
        expect(find.text('Przypnij'), findsNothing);

        live.value = [copy, pin];
        await tester.pumpAndSettle();
        expect(find.text('Przypnij'), findsOneWidget);

        live.value = [pin];
        await tester.pumpAndSettle();
        expect(find.text('Kopiuj'), findsNothing);
        expect(find.text('Przypnij'), findsOneWidget);

        live.value = const [];
        await tester.pumpAndSettle();
        expect(find.text('Przypnij'), findsNothing);
        expect(results, [null]);
      });
    }

    testWidgets('wybór po zmianie zwraca nową pozycję', (tester) async {
      final live = ValueNotifier<List<RcMenuSection<String>>>([copy]);
      addTearDown(live.dispose);
      final results = <String?>[];
      await _pump(
        tester,
        Builder(
          builder: (context) => RcButton(
            onPressed: () async => results.add(
              await showRcMenu<String>(
                context: context,
                sections: live.value,
                live: live,
                pointerKind: PointerDeviceKind.mouse,
              ),
            ),
            child: const Text('Więcej'),
          ),
        ),
      );
      await _open(tester);
      live.value = [copy, pin];
      await tester.pumpAndSettle();
      await tester.tap(find.text('Przypnij'));
      await tester.pumpAndSettle();
      expect(results, ['przypnij']);
    });
  });

  group('okienko', () {
    testWidgets('pod przyciskiem, wybór zwraca wartość i zamyka', (
      tester,
    ) async {
      final results = <String?>[];
      await _pump(tester, _Screen(results: results));
      await _open(tester);
      final panel = tester.getRect(find.byType(RcMenuPanel<String>));
      final button = tester.getRect(find.byType(RcButton));
      expect(panel.top, button.bottom + 4);
      expect(panel.left, button.left);
      expect(find.byType(RcActionSheet), findsNothing);

      await tester.tap(find.text('Link'));
      await tester.pumpAndSettle();
      expect(results, ['link']);
      expect(find.byType(RcMenuPanel<String>), findsNothing);
    });

    testWidgets('wymiary: pozycja 28, odstęp 12, szerokość co najmniej 150', (
      tester,
    ) async {
      await _pump(tester, const _Screen(results: []));
      await _open(tester);
      expect(tester.getSize(_tile('Link')).height, 28);
      final panel = tester.getRect(find.byType(RcMenuPanel<String>));
      expect(panel.width, greaterThanOrEqualTo(150));
      // Ramka 1 + odstęp 12 nad pierwszą pozycją.
      expect(
        tester.getTopLeft(_tile('Rozpocznij dyskusję')).dy - panel.top,
        13,
      );
      final title = tester.getRect(find.text('Kopiuj'));
      expect(title.left - panel.left, 13);
      final tile = tester.getRect(_tile('Link'));
      final icon = tester.getRect(
        find.descendant(of: _tile('Link'), matching: find.byType(Icon)),
      );
      expect(icon.left - tile.left, 12);
      expect(tester.getTopLeft(find.text('Link')).dx - icon.right, 4);
    });

    testWidgets('dotyk z myszą: pozycja 48', (tester) async {
      await _pump(
        tester,
        const _Screen(results: []),
        theme: RcThemes.light(metrics: RcMetrics.touch()),
      );
      await _open(tester);
      expect(find.byType(RcMenuPanel<String>), findsOneWidget);
      expect(tester.getSize(_tile('Link')).height, 48);
    });

    testWidgets('Esc i kliknięcie obok zamykają bez wyboru', (tester) async {
      final results = <String?>[];
      await _pump(tester, _Screen(results: results));
      await _open(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(RcMenuPanel<String>), findsNothing);
      await _open(tester);
      await tester.tapAt(const Offset(1000, 800));
      await tester.pumpAndSettle();
      expect(find.byType(RcMenuPanel<String>), findsNothing);
      expect(results, [null, null]);
    });

    testWidgets('nieaktywna pozycja nie zamyka menu i nie zwraca wartości', (
      tester,
    ) async {
      final results = <String?>[];
      await _pump(tester, _Screen(results: results));
      await _open(tester);
      await tester.tap(find.text('Oznacz gwiazdką'), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.byType(RcMenuPanel<String>), findsOneWidget);
      expect(results, isEmpty);
      final text = tester.widget<Text>(find.text('Oznacz gwiazdką'));
      expect(text.style!.color, rcPaletteLight.fontDisabled);
      final danger = tester.widget<Text>(find.text('Zgłoś'));
      expect(danger.style!.color, rcPaletteLight.fontDanger);
    });

    testWidgets('klawiatura: strzałki, Home, End, Enter; fokus wraca', (
      tester,
    ) async {
      final results = <String?>[];
      final node = FocusNode();
      addTearDown(node.dispose);
      await _pump(tester, _Screen(results: results, node: node, kind: null));
      node.requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.byType(RcMenuPanel<String>), findsOneWidget);
      expect(_isFocused(tester, 'Rozpocznij dyskusję'), isTrue);

      Future<void> key(LogicalKeyboardKey k) async {
        await tester.sendKeyEvent(k);
        await tester.pump();
      }

      await key(LogicalKeyboardKey.arrowDown);
      expect(_isFocused(tester, 'Obserwuj'), isTrue);
      // Nieaktywna pozycja jest pomijana.
      await key(LogicalKeyboardKey.arrowDown);
      expect(_isFocused(tester, 'Nieprzeczytane'), isTrue);
      await key(LogicalKeyboardKey.end);
      expect(_isFocused(tester, 'Zgłoś'), isTrue);
      await key(LogicalKeyboardKey.arrowDown);
      expect(_isFocused(tester, 'Rozpocznij dyskusję'), isTrue);
      await key(LogicalKeyboardKey.arrowUp);
      expect(_isFocused(tester, 'Zgłoś'), isTrue);
      await key(LogicalKeyboardKey.home);
      expect(_isFocused(tester, 'Rozpocznij dyskusję'), isTrue);
      await key(LogicalKeyboardKey.arrowUp);
      await key(LogicalKeyboardKey.arrowUp);
      expect(_isFocused(tester, 'Tekst'), isTrue);

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(results, ['tekst']);
      expect(node.hasPrimaryFocus, isTrue);

      // Po Esc fokus też wraca do przycisku.
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(results, ['tekst', null]);
      expect(node.hasPrimaryFocus, isTrue);
    });

    testWidgets('sekcja w rzędzie: same znaki, etykieta w podpowiedzi '
        'i semantyce, strzałki w bok', (tester) async {
      final semantics = tester.ensureSemantics();
      final results = <String?>[];
      final node = FocusNode();
      addTearDown(node.dispose);
      await _pump(
        tester,
        _Screen(
          results: results,
          node: node,
          kind: null,
          sections: const [
            RcMenuSection(
              title: 'Szybkie reakcje',
              compact: true,
              items: [
                RcMenuItem(value: 'ok', label: ':ok:', leading: Text('A')),
                RcMenuItem(value: 'tak', label: ':tak:', leading: Text('B')),
              ],
            ),
            RcMenuSection(
              items: [RcMenuItem(value: 'inna', label: 'Inna reakcja')],
            ),
          ],
        ),
      );
      node.requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();

      // Na pozycji sam znak (etykieta najwyżej w dymku podpowiedzi).
      final bubbles = find.byType(RcTooltipBubble).evaluate().toSet();
      for (final label in [':ok:', ':tak:']) {
        final outsideBubble = find.text(label).evaluate().where((e) {
          var inBubble = false;
          e.visitAncestorElements((a) {
            inBubble = bubbles.contains(a);
            return !inBubble;
          });
          return !inBubble;
        });
        expect(outsideBubble, isEmpty, reason: label);
      }
      expect(find.byTooltip(':ok:'), findsOneWidget);
      expect(find.bySemanticsLabel(':tak:'), findsOneWidget);
      // Obok siebie, w kwadratach wysokości pozycji.
      final metrics = RcMetrics.of(tester.element(find.text('A')));
      Finder tile(String glyph) => find.ancestor(
        of: find.text(glyph),
        matching: find.byType(RcMenuItemTile),
      );
      final a = tester.getRect(tile('A'));
      final b = tester.getRect(tile('B'));
      expect(a.top, b.top);
      expect(b.left, greaterThanOrEqualTo(a.right));
      expect(a.size, Size.square(metrics.menuItemHeight));

      Future<void> key(LogicalKeyboardKey k) async {
        await tester.sendKeyEvent(k);
        await tester.pump();
      }

      bool focusedOn(String glyph) => find
          .descendant(
            of: tile(glyph),
            matching: find.byWidget(_focused!.context!.widget),
          )
          .evaluate()
          .isNotEmpty;
      expect(focusedOn('A'), isTrue);
      await key(LogicalKeyboardKey.arrowRight);
      expect(focusedOn('B'), isTrue);
      await key(LogicalKeyboardKey.arrowRight);
      expect(_isFocused(tester, 'Inna reakcja'), isTrue);
      await key(LogicalKeyboardKey.arrowLeft);
      expect(focusedOn('B'), isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(results, ['tak']);
      semantics.dispose();
    });

    testWidgets(
      'otwarte myszą: bez podświetlonej pozycji, strzałka ją wybiera',
      (tester) async {
        final results = <String?>[];
        await _pump(tester, _Screen(results: results));
        final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
        addTearDown(mouse.removePointer);
        final button = tester.getCenter(find.byType(RcButton));
        await mouse.addPointer(location: button);
        await mouse.down(button);
        await mouse.up();
        await tester.pumpAndSettle();
        // Wskaźnik poza menu: żadna pozycja nie ma hovera.
        await mouse.moveTo(const Offset(1100, 850));
        await tester.pump();
        expect(find.byType(RcMenuPanel<String>), findsOneWidget);

        Container tile(String label) => tester.widget<Container>(
          find
              .descendant(of: _tile(label), matching: find.byType(Container))
              .first,
        );
        for (final label in ['Rozpocznij dyskusję', 'Obserwuj', 'Link']) {
          expect(tile(label).foregroundDecoration, isNull, reason: label);
          expect(tile(label).color, Colors.transparent, reason: label);
        }

        // Klawiatura nadal działa: pierwsza strzałka w dół wskazuje pierwszą
        // pozycję, Esc zamyka.
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pump();
        expect(_isFocused(tester, 'Rozpocznij dyskusję'), isTrue);
        expect(tile('Rozpocznij dyskusję').foregroundDecoration, isNotNull);
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(find.byType(RcMenuPanel<String>), findsNothing);
        expect(results, [null]);
      },
    );

    testWidgets('przy prawym dolnym rogu: nad przyciskiem, w obrębie ekranu', (
      tester,
    ) async {
      await _pump(
        tester,
        const _Screen(results: [], alignment: Alignment.bottomRight),
      );
      await _open(tester);
      final panel = tester.getRect(find.byType(RcMenuPanel<String>));
      final button = tester.getRect(find.byType(RcButton));
      expect(panel.bottom, button.top - 4);
      expect(panel.right, button.right);
      expect(
        const Rect.fromLTWH(0, 0, 1200, 900).contains(panel.topLeft),
        isTrue,
      );
      expect(panel.right, lessThanOrEqualTo(1200 - 8));
    });

    testWidgets('długie menu na niskim ekranie: przewija się w marginesie 8', (
      tester,
    ) async {
      final many = [
        RcMenuSection(
          items: [
            for (var i = 0; i < 40; i++)
              RcMenuItem(value: '$i', label: 'Pozycja $i'),
          ],
        ),
      ];
      await _pump(
        tester,
        _Screen(results: const [], sections: many, alignment: Alignment.center),
        size: const Size(900, 400),
      );
      await _open(tester);
      expect(tester.takeException(), isNull);
      final panel = tester.getRect(find.byType(RcMenuPanel<String>));
      expect(panel.top, greaterThanOrEqualTo(8));
      expect(panel.bottom, lessThanOrEqualTo(392));
      // Klawiatura przewija do pozycji z fokusem.
      await tester.sendKeyEvent(LogicalKeyboardKey.end);
      await tester.pumpAndSettle();
      final last = tester.getRect(_tile('Pozycja 39'));
      expect(panel.contains(last.center), isTrue);
    });

    testWidgets('długie etykiety i skala 1,5: bez przepełnienia', (
      tester,
    ) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final long = [
        RcMenuSection(
          title: List.filled(8, 'Nagłówek sekcji').join(' '),
          items: [
            RcMenuItem(
              value: 'a',
              label: List.filled(10, 'bardzo długa etykieta').join(' '),
              icon: RcIcons.link,
            ),
          ],
        ),
      ];
      await _pump(
        tester,
        _Screen(results: const [], sections: long),
        size: const Size(800, 600),
      );
      await _open(tester);
      expect(tester.takeException(), isNull);
      final panel = tester.getRect(find.byType(RcMenuPanel<String>));
      expect(panel.right, lessThanOrEqualTo(800 - 8));
    });

    testWidgets('semantyka: menu z pozycjami i nieaktywną pozycją', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await _pump(tester, const _Screen(results: []));
      await _open(tester);
      final menu = tester.getSemantics(find.byType(RcMenuList<String>));
      expect(menu.getSemanticsData().role, SemanticsRole.menu);
      expect(menu.label, 'Akcje');
      final item = tester.getSemantics(_tile('Link')).getSemanticsData();
      expect(item.role, SemanticsRole.menuItem);
      expect(item.label, 'Link');
      expect(item.hasAction(SemanticsAction.tap), isTrue);
      final disabled = tester
          .getSemantics(_tile('Oznacz gwiazdką'))
          .getSemanticsData();
      expect(disabled.flagsCollection.isEnabled, Tristate.isFalse);
      final header = tester
          .getSemantics(find.text('Kopiuj'))
          .getSemanticsData();
      expect(header.flagsCollection.isHeader, isTrue);
      handle.dispose();
    });
  });

  testWidgets('pozycje do wyboru: znacznik i stan „zaznaczone”, własny '
      'widżet zamiast ikony', (tester) async {
    final handle = tester.ensureSemantics();
    await _pump(
      tester,
      const _Screen(
        results: [],
        sections: [
          RcMenuSection(
            title: 'Sortuj według',
            items: [
              RcMenuItem(
                value: 'aktywnosc',
                label: 'Aktywności',
                selected: true,
              ),
              RcMenuItem(value: 'nazwa', label: 'Nazwy', selected: false),
              RcMenuItem(
                value: 'zajety',
                label: 'Zajęty',
                leading: RcStatusBullet(status: RcPresence.busy),
              ),
            ],
          ),
        ],
      ),
    );
    await _open(tester);

    CheckedState checked(String label) => tester
        .getSemantics(_tile(label))
        .getSemanticsData()
        .flagsCollection
        .isChecked;
    expect(checked('Aktywności'), CheckedState.isTrue);
    expect(checked('Nazwy'), CheckedState.isFalse);
    expect(checked('Zajęty'), CheckedState.none);
    expect(
      find.descendant(
        of: _tile('Aktywności'),
        matching: find.byIcon(RcIcons.check),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(of: _tile('Nazwy'), matching: find.byIcon(RcIcons.check)),
      findsNothing,
    );
    // Etykiety pozycji do wyboru zaczynają się w jednej linii, znacznik czy nie.
    expect(
      tester.getTopLeft(find.text('Aktywności')).dx,
      tester.getTopLeft(find.text('Nazwy')).dx,
    );
    expect(
      find.descendant(
        of: _tile('Zajęty'),
        matching: find.byType(RcStatusBullet),
      ),
      findsOneWidget,
    );
    handle.dispose();
  });

  group('arkusz', () {
    testWidgets('wąski ekran: arkusz od dołu, wybór zwraca wartość', (
      tester,
    ) async {
      final results = <String?>[];
      await _pump(
        tester,
        _Screen(results: results),
        size: const Size(390, 844),
      );
      await _open(tester);
      expect(find.byType(RcActionSheet), findsOneWidget);
      expect(find.byType(RcMenuPanel<String>), findsNothing);
      final sheet = tester.getRect(find.byType(RcActionSheet));
      expect(sheet.bottom, 844);
      expect(sheet.width, 390);
      await tester.tap(find.text('Zgłoś'));
      await tester.pumpAndSettle();
      expect(results, ['zglos']);
      expect(find.byType(RcActionSheet), findsNothing);
    });

    testWidgets('dotyk: uchwyt, pozycje 48, Esc zamyka', (tester) async {
      final results = <String?>[];
      final node = FocusNode();
      addTearDown(node.dispose);
      await _pump(
        tester,
        _Screen(results: results, node: node, kind: PointerDeviceKind.touch),
        size: const Size(390, 844),
        theme: RcThemes.light(metrics: RcMetrics.touch()),
      );
      node.requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.byType(RcActionSheet), findsOneWidget);
      expect(tester.getSize(_tile('Link')).height, 48);
      expect(_isFocused(tester, 'Rozpocznij dyskusję'), isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      expect(_isFocused(tester, 'Obserwuj'), isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(RcActionSheet), findsNothing);
      expect(results, [null]);
      expect(node.hasPrimaryFocus, isTrue);
    });

    testWidgets('skala 1,5 i długie etykiety: bez przepełnienia', (
      tester,
    ) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final many = [
        for (var s = 0; s < 4; s++)
          RcMenuSection(
            title: 'Sekcja $s',
            items: [
              for (var i = 0; i < 6; i++)
                RcMenuItem(
                  value: '$s-$i',
                  label: List.filled(4, 'długa etykieta $i').join(' '),
                  icon: RcIcons.link,
                ),
            ],
          ),
      ];
      await _pump(
        tester,
        _Screen(results: const [], sections: many),
        size: const Size(320, 600),
      );
      await _open(tester);
      expect(tester.takeException(), isNull);
      expect(tester.getRect(find.byType(RcActionSheet)).top, greaterThan(0));
    });
  });

  testWidgets('kanarek: na ekranie tylko kolory motywu (§2.10)', (
    tester,
  ) async {
    final canary = RcThemes.canary();
    final cleanup = await pumpGoldenMatrix(
      tester,
      theme: canary,
      rows: rcMenuGoldenRows,
    );
    final foreign = await foreignColors(tester, themeColors(canary));
    await cleanup();
    expect(foreign, isEmpty);
    final fixed = await colorsIgnoringTheme(
      tester,
      canary: canary,
      rows: rcMenuGoldenRows,
    );
    expect(fixed, isEmpty);
  });
}

/// Wiersze siatki golden menu: pozycje we wszystkich stanach i całe okienko
/// (tylko w kolumnie normal).
final rcMenuGoldenRows = [
  for (final (label, item) in const [
    ('ikona', RcMenuItem(value: 1, label: 'Kopiuj link', icon: RcIcons.link)),
    ('bez ikony', RcMenuItem(value: 2, label: 'Kanał')),
    (
      'niebezpieczna',
      RcMenuItem(value: 3, label: 'Zgłoś', icon: RcIcons.warning, danger: true),
    ),
  ])
    GoldenRow(
      label,
      (s, node) => SizedBox(
        width: 180,
        child: RcMenuItemTile(
          item: item,
          focusNode: node,
          onPressed: s == GoldenState.disabled ? null : () {},
        ),
      ),
    ),
  GoldenRow(
    'okienko',
    (s, node) => s == GoldenState.normal
        ? RcMenuPanel<String>(
            sections: rcMenuSampleSections,
            autofocus: false,
            onSelected: (_) {},
          )
        : const SizedBox.shrink(),
  ),
];
