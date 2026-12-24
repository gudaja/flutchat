import 'dart:ui' show Tristate;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import '../support/golden_matrix.dart';
import 'podstawy_support.dart';

final _labels = RcServerBarLabels(
  add: 'Dodaj konto',
  mentions: (count) => '$count wzmianki',
  unread: 'nieprzeczytane',
  muted: 'wyciszony',
  offline: 'brak połączenia',
  expired: 'sesja wygasła',
  shortcut: (number) => 'Ctrl+$number',
);

const _items = [
  RcServerBarItem(id: 'a', name: 'Firma', detail: 'anna · chat.firma.pl'),
  RcServerBarItem(id: 'b', name: 'Open Source', mentions: 3),
  RcServerBarItem(id: 'c', name: 'Dom', unread: true, muted: true),
];

Widget _bar({
  List<RcServerBarItem> items = _items,
  String? selected = 'a',
  ValueChanged<String>? onSelect,
  void Function(int, int)? onReorder,
  VoidCallback? onAdd,
  void Function(String, BuildContext)? onMenu,
}) => SizedBox(
  height: 360,
  child: RcServerBar(
    items: items,
    selectedId: selected,
    onSelect: onSelect ?? (_) {},
    labels: _labels,
    onReorder: onReorder,
    onAdd: onAdd,
    onMenu: onMenu,
  ),
);

void main() {
  testWidgets('kliknięcie wybiera konto, otwierane w tle nie', (tester) async {
    final selected = <String>[];
    await tester.pumpWidget(
      rcApp(
        RcThemes.light(),
        _bar(
          items: [
            ..._items,
            const RcServerBarItem(id: 'd', name: 'Nowy', enabled: false),
          ],
          onSelect: selected.add,
        ),
      ),
    );

    await tester.tap(find.text('O'));
    await tester.tap(find.text('N'));
    await tester.pump();

    expect(selected, ['b']);
  });

  testWidgets('litery, liczba wzmianek do 99+ i kropka', (tester) async {
    await tester.pumpWidget(
      rcApp(
        RcThemes.light(),
        _bar(
          items: const [
            RcServerBarItem(id: 'a', name: 'firma', mentions: 120),
            RcServerBarItem(id: 'b', name: 'Dom', unread: true),
          ],
        ),
      ),
    );

    expect(find.text('F'), findsOneWidget);
    expect(find.text('99+'), findsOneWidget);
    final dot = tester.widget<RcBadge>(find.byType(RcBadge).last);
    expect(dot.isSmall, isTrue);
  });

  testWidgets('znak zamiast nazwy odróżnia serwery o tej samej nazwie', (
    tester,
  ) async {
    await tester.pumpWidget(
      rcApp(
        RcThemes.light(),
        _bar(
          items: const [
            RcServerBarItem(id: 'a', name: 'Rocket.Chat', mark: 'firma'),
            RcServerBarItem(id: 'b', name: 'Rocket.Chat', mark: 'dom'),
          ],
        ),
      ),
    );

    expect(find.text('F'), findsOneWidget);
    expect(find.text('D'), findsOneWidget);
    expect(find.text('R'), findsNothing);
    expect(find.bySemanticsLabel(RegExp('^Rocket.Chat')), findsNWidgets(2));
  });

  testWidgets('cały znak na kaflu (port serwera pod adresem IP)', (
    tester,
  ) async {
    await tester.pumpWidget(
      rcApp(
        RcThemes.light(),
        _bar(
          items: const [
            RcServerBarItem(
              id: 'a',
              name: 'Rocket.Chat',
              mark: '3000',
              wholeMark: true,
            ),
            RcServerBarItem(
              id: 'b',
              name: 'Rocket.Chat',
              mark: '3100',
              wholeMark: true,
            ),
          ],
        ),
      ),
    );

    expect(find.text('3000'), findsOneWidget);
    expect(find.text('3100'), findsOneWidget);
    expect(find.text('3'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('poza Scaffoldem litery mają styl motywu, bez podkreślenia', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildThemeData(RcThemes.dark()),
        home: Row(children: [_bar(), const Spacer()]),
      ),
    );

    final letter = tester.widget<RichText>(
      find.descendant(of: find.text('F'), matching: find.byType(RichText)),
    );
    expect(letter.text.style?.decoration, TextDecoration.none);
  });

  testWidgets('czytnik ekranu: nazwa, opis, stan i zaznaczenie', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(rcApp(RcThemes.light(), _bar()));

    expect(
      find.bySemanticsLabel('Firma, anna · chat.firma.pl'),
      findsOneWidget,
    );
    expect(find.bySemanticsLabel('Open Source, 3 wzmianki'), findsOneWidget);
    expect(
      find.bySemanticsLabel('Dom, nieprzeczytane, wyciszony'),
      findsOneWidget,
    );
    final data = tester
        .getSemantics(find.bySemanticsLabel(RegExp('^Firma')))
        .getSemanticsData();
    expect(data.flagsCollection.isSelected, Tristate.isTrue);
    handle.dispose();
  });

  testWidgets('przytrzymanie i przeciągnięcie zmienia kolejność', (
    tester,
  ) async {
    final moves = <(int, int)>[];
    await tester.pumpWidget(
      rcApp(
        RcThemes.light(),
        _bar(onReorder: (from, to) => moves.add((from, to))),
      ),
    );

    final first = tester.getCenter(find.text('F'));
    final gesture = await tester.startGesture(
      first,
      kind: PointerDeviceKind.mouse,
    );
    await tester.pump(kLongPressTimeout + const Duration(milliseconds: 100));
    await gesture.moveBy(const Offset(0, 120));
    await tester.pump();
    await gesture.moveBy(const Offset(0, 40));
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();

    expect(moves, [(0, 2)]);
  });

  testWidgets('menu konta: prawy przycisk i klawisz menu', (tester) async {
    final menus = <String>[];
    final node = testFocusNode();
    await tester.pumpWidget(
      rcApp(RcThemes.light(), _bar(onMenu: (id, _) => menus.add(id))),
    );

    await tester.tap(find.text('D'), buttons: kSecondaryButton);
    await tester.pump();
    expect(menus, ['c']);

    // Fokus na pierwszym koncie z klawiatury, potem klawisz menu.
    node.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.contextMenu);
    await tester.pump();
    expect(menus, ['c', 'a']);
  });

  testWidgets('dotyk: przytrzymanie otwiera menu zamiast przeciągania', (
    tester,
  ) async {
    final menus = <String>[];
    final moves = <(int, int)>[];
    await tester.pumpWidget(
      rcApp(
        RcThemes.light(metrics: RcMetrics.touch()),
        _bar(
          onMenu: (id, _) => menus.add(id),
          onReorder: (from, to) => moves.add((from, to)),
        ),
      ),
    );

    await tester.longPress(find.text('O'));
    await tester.pumpAndSettle();

    expect(menus, ['b']);
    expect(moves, isEmpty);
  });

  testWidgets('przycisk dodania konta', (tester) async {
    var added = 0;
    await tester.pumpWidget(
      rcApp(RcThemes.light(), _bar(onAdd: () => added++)),
    );

    await tester.tap(find.bySemanticsLabel('Dodaj konto'));
    expect(added, 1);
  });

  testWidgets('dymek: nazwa ze skrótem i opis', (tester) async {
    await tester.pumpWidget(rcApp(RcThemes.light(), _bar()));

    final tooltip = tester.widget<RcTooltip>(find.byType(RcTooltip).first);
    expect(tooltip.message, 'Firma (Ctrl+1)\nanna · chat.firma.pl');
  });

  testWidgets('tekst 200% mieści się w pasku', (tester) async {
    await tester.pumpWidget(
      rcApp(
        RcThemes.light(),
        _bar(
          items: const [RcServerBarItem(id: 'a', name: 'Firma', mentions: 120)],
        ),
        textScale: 2,
      ),
    );
    expect(tester.takeException(), isNull);
  });

  canaryTest('RcServerBar', rcServerBarGoldenRows, states: _states);
}

const _states = [GoldenState.normal, GoldenState.hover];

/// Wiersze siatki golden paska serwerów (stany: zwykły i mysz nad drugim kontem).
final rcServerBarGoldenRows = [
  GoldenRow(
    'trzy konta',
    (s, node) => SizedBox(height: 200, child: _bar(onAdd: () {})),
  ),
  GoldenRow(
    'uwagi',
    (s, node) => SizedBox(
      height: 200,
      child: _bar(
        selected: 'x',
        items: const [
          RcServerBarItem(
            id: 'x',
            name: 'Wygasła',
            attention: RcServerAttention.expired,
          ),
          RcServerBarItem(
            id: 'y',
            name: 'Bez sieci',
            mentions: 120,
            attention: RcServerAttention.offline,
          ),
          RcServerBarItem(id: 'z', name: 'Otwiera się', enabled: false),
        ],
      ),
    ),
  ),
];

/// Stany goldenów paska.
const rcServerBarGoldenStates = _states;
