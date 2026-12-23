import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import 'room_page_harness.dart';

/// Pomiar osi z 10 000 wiadomości: liczba budowanych kafelków i czas klatek przy
/// przewijaniu kółkiem (wypisany; w teście sprawdzane są tylko granice struktury).
void main() {
  testWidgets('10 000 wiadomości: przewijanie kółkiem', (tester) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(1000, 700);
    addTearDown(tester.view.reset);
    final deps = RoomPageDeps(messages: conversation(10000));
    await deps.start();
    final start = Stopwatch()..start();
    await tester.pumpWidget(roomApp(deps));
    await tester.pumpAndSettle();
    final open = start.elapsedMilliseconds;
    final frames = <int>[];
    final center = tester.getCenter(find.byType(CustomScrollView));
    for (var i = 0; i < 300; i++) {
      final watch = Stopwatch()..start();
      tester.binding.handlePointerEvent(
        PointerScrollEvent(
          position: center,
          scrollDelta: const Offset(0, -400),
        ),
      );
      await tester.pump();
      frames.add(watch.elapsedMicroseconds);
    }
    frames.sort();
    final average = frames.reduce((a, b) => a + b) / frames.length / 1000;
    final p95 = frames[(frames.length * 0.95).floor()] / 1000;
    final built = find.byType(RcMessageTile, skipOffstage: false).evaluate();
    // ignore: avoid_print
    print(
      'POMIAR otwarcie ${open}ms, klatka śr. ${average.toStringAsFixed(2)}ms, '
      'p95 ${p95.toStringAsFixed(2)}ms, kafelki ${built.length}',
    );
    expect(built.length, lessThan(60));
  });
}
