import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import 'podstawy_support.dart';

void main() {
  late List<RcInteraction> states;

  Widget target({
    VoidCallback? onTap,
    VoidCallback? onLongPress,
    FocusNode? node,
    bool expand = true,
    String? label,
    bool? selected,
  }) => RcTapTarget(
    onTap: onTap,
    onLongPress: onLongPress,
    focusNode: node,
    expandHitArea: expand,
    semanticLabel: label,
    selected: selected,
    builder: (context, state) {
      states.add(state);
      return const SizedBox(key: ValueKey('visual'), width: 28, height: 28);
    },
  );

  setUp(() => states = []);

  group('obszar trafienia', () {
    testWidgets('desktop: równy wyglądowi', (tester) async {
      await tester.pumpWidget(rcApp(RcThemes.light(), target(onTap: () {})));
      expect(tester.getSize(find.byType(RcTapTarget)), const Size(28, 28));
    });

    testWidgets('dotyk: co najmniej 48, wygląd bez zmian i w środku', (
      tester,
    ) async {
      var taps = 0;
      await tester.pumpWidget(
        rcApp(
          RcThemes.light(metrics: RcMetrics.touch()),
          target(onTap: () => taps++),
        ),
      );
      final outer = find.byType(RcTapTarget);
      expect(tester.getSize(outer), const Size(48, 48));
      expect(tester.getSize(find.byKey(const ValueKey('visual'))).width, 28);
      expect(
        tester.getCenter(find.byKey(const ValueKey('visual'))),
        tester.getCenter(outer),
      );
      // Poza wyglądem, ale w obszarze trafienia.
      await tester.tapAt(tester.getTopLeft(outer) + const Offset(2, 2));
      expect(taps, 1);
    });

    testWidgets('expandHitArea: false zostawia rozmiar wyglądu', (
      tester,
    ) async {
      await tester.pumpWidget(
        rcApp(
          RcThemes.light(metrics: RcMetrics.touch()),
          target(onTap: () {}, expand: false),
        ),
      );
      expect(tester.getSize(find.byType(RcTapTarget)), const Size(28, 28));
    });
  });

  group('wejście', () {
    testWidgets('dotknięcie, długie przytrzymanie, Enter i Spacja', (
      tester,
    ) async {
      var taps = 0;
      var longPresses = 0;
      final node = testFocusNode();
      await tester.pumpWidget(
        rcApp(
          RcThemes.light(),
          target(
            onTap: () => taps++,
            onLongPress: () => longPresses++,
            node: node,
          ),
        ),
      );
      await tester.tap(find.byType(RcTapTarget));
      expect(taps, 1);
      await tester.longPress(find.byType(RcTapTarget));
      expect(longPresses, 1);
      expect(taps, 1);
      await focus(tester, node);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      expect(taps, 3);
    });

    testWidgets('ButtonActivateIntent (Enter na web) też aktywuje', (
      tester,
    ) async {
      var taps = 0;
      final node = testFocusNode();
      await tester.pumpWidget(
        rcApp(
          RcThemes.light(),
          Shortcuts(
            shortcuts: const {
              SingleActivator(LogicalKeyboardKey.keyB): ButtonActivateIntent(),
            },
            child: target(onTap: () => taps++, node: node),
          ),
        ),
      );
      await focus(tester, node);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyB);
      expect(taps, 1);
    });

    testWidgets('wyłączony: bez reakcji, bez fokusu, bez hover', (
      tester,
    ) async {
      final node = testFocusNode();
      await tester.pumpWidget(rcApp(RcThemes.light(), target(node: node)));
      final mouse = await addMouse(tester);
      await mouse.moveTo(tester.getCenter(find.byType(RcTapTarget)));
      await mouse.down(tester.getCenter(find.byType(RcTapTarget)));
      await tester.pump();
      await focus(tester, node);
      expect(node.hasFocus, isFalse);
      expect(states.last, const RcInteraction(enabled: false));
      await mouse.up();
    });
  });

  group('stany', () {
    testWidgets('puszczenie po usunięciu (przewinięta lista) bez błędu', (
      tester,
    ) async {
      await tester.pumpWidget(rcApp(RcThemes.light(), target(onTap: () {})));
      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(RcTapTarget)),
      );
      await tester.pump();
      await tester.pumpWidget(rcApp(RcThemes.light(), const SizedBox()));
      await gesture.up();
      await tester.pump();
      expect(tester.takeException(), isNull);
    });

    testWidgets('mysz: hover, potem wciśnięcie; puszczenie kasuje', (
      tester,
    ) async {
      await tester.pumpWidget(rcApp(RcThemes.light(), target(onTap: () {})));
      expect(states.last, const RcInteraction());
      final mouse = await addMouse(tester);
      await mouse.moveTo(tester.getCenter(find.byType(RcTapTarget)));
      await tester.pump();
      expect(states.last, const RcInteraction(hovered: true));
      await mouse.down(tester.getCenter(find.byType(RcTapTarget)));
      await tester.pump();
      expect(states.last, const RcInteraction(hovered: true, pressed: true));
      await mouse.up();
      await mouse.moveTo(const Offset(500, 500));
      await tester.pump();
      expect(states.last, const RcInteraction());
    });

    testWidgets('dotyk: wciśnięcie bez hover', (tester) async {
      await tester.pumpWidget(rcApp(RcThemes.light(), target(onTap: () {})));
      final finger = await tester.startGesture(
        tester.getCenter(find.byType(RcTapTarget)),
      );
      await tester.pump();
      expect(states.last, const RcInteraction(pressed: true));
      await finger.up();
      await tester.pump();
      expect(states.last, const RcInteraction());
    });

    testWidgets('fokus z klawiatury', (tester) async {
      useKeyboardFocusHighlight();
      final node = testFocusNode();
      await tester.pumpWidget(
        rcApp(RcThemes.light(), target(onTap: () {}, node: node)),
      );
      await focus(tester, node);
      expect(states.last, const RcInteraction(focused: true));
    });

    testWidgets('wyłączenie w trakcie hover kasuje stan', (tester) async {
      final enabled = ValueNotifier(true);
      addTearDown(enabled.dispose);
      await tester.pumpWidget(
        rcApp(
          RcThemes.light(),
          ValueListenableBuilder(
            valueListenable: enabled,
            builder: (_, on, _) => target(onTap: on ? () {} : null),
          ),
        ),
      );
      final mouse = await addMouse(tester);
      await mouse.moveTo(tester.getCenter(find.byType(RcTapTarget)));
      await tester.pump();
      expect(states.last.hovered, isTrue);
      enabled.value = false;
      await tester.pump();
      enabled.value = true;
      await tester.pump();
      expect(states.last.hovered, isFalse);
    });
  });

  testWidgets('semantyka: przycisk z etykietą, zaznaczenie, stan', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      rcApp(
        RcThemes.light(),
        target(onTap: () {}, label: 'Szukaj', selected: true),
      ),
    );
    expect(
      tester.getSemantics(find.byType(RcTapTarget)),
      matchesSemantics(
        label: 'Szukaj',
        isButton: true,
        hasEnabledState: true,
        isEnabled: true,
        hasSelectedState: true,
        isSelected: true,
        isFocusable: true,
        hasTapAction: true,
        hasFocusAction: true,
      ),
    );
    handle.dispose();
  });

  testWidgets('excludeVisualSemantics: etykieta zamiast tekstu wyglądu', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    for (final (exclude, label) in [
      (false, 'Etykieta\nwygląd'),
      (true, 'Etykieta'),
    ]) {
      await tester.pumpWidget(
        rcApp(
          RcThemes.light(),
          RcTapTarget(
            onTap: () {},
            semanticLabel: 'Etykieta',
            excludeVisualSemantics: exclude,
            builder: (_, _) => const Text('wygląd'),
          ),
        ),
      );
      final data = tester
          .getSemantics(find.byType(RcTapTarget))
          .getSemanticsData();
      expect(data.label, label);
      expect(data.hasAction(SemanticsAction.tap), isTrue);
    }
    handle.dispose();
  });

  testWidgets('kursor: dłoń nad aktywnym, strzałka nad wyłączonym', (
    tester,
  ) async {
    await tester.pumpWidget(
      rcApp(
        RcThemes.light(),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            target(onTap: () {}),
            target(),
          ],
        ),
      ),
    );
    final mouse = await addMouse(tester);
    await mouse.moveTo(tester.getCenter(find.byType(RcTapTarget).first));
    expect(
      RendererBinding.instance.mouseTracker.debugDeviceActiveCursor(1),
      SystemMouseCursors.click,
    );
    await mouse.moveTo(tester.getCenter(find.byType(RcTapTarget).last));
    expect(
      RendererBinding.instance.mouseTracker.debugDeviceActiveCursor(1),
      SystemMouseCursors.basic,
    );
  });
}
