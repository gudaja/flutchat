import 'dart:async';

import 'package:flutchat/src/rooms/reconnect_nudge.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import '../helpers/fakes.dart';

void main() {
  late MockRealtime first;
  late MockRealtime second;
  late StreamController<Object?> network;
  late DateTime now;

  setUp(() {
    first = MockRealtime();
    second = MockRealtime();
    for (final r in [first, second]) {
      when(r.reconnectNow).thenReturn(null);
    }
    network = StreamController<Object?>();
    now = DateTime(2026, 12, 23, 12);
  });

  tearDown(() => network.close());

  Future<void> pump(WidgetTester tester) => tester.pumpWidget(
    MaterialApp(
      home: ReconnectNudge(
        targets: () => [first, second],
        networkChanges: network.stream,
        now: () => now,
        child: const Scaffold(body: Center(child: Text('pokoje'))),
      ),
    ),
  );

  testWidgets('NAP-40: zmiana sieci łączy od nowa wszystkie konta', (
    tester,
  ) async {
    await pump(tester);
    network.add('wifi');
    await tester.pump();
    verify(first.reconnectNow).called(1);
    verify(second.reconnectNow).called(1);
  });

  testWidgets('NAP-40: wznowienie aplikacji łączy od nowa', (tester) async {
    await pump(tester);
    tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.hidden)
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    verify(first.reconnectNow).called(1);
  });

  testWidgets('NAP-40: klik i klawisz łączą od nowa, najwyżej raz na 15 s', (
    tester,
  ) async {
    await pump(tester);
    await tester.tap(find.text('pokoje'));
    await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
    await tester.tap(find.text('pokoje'));
    verify(first.reconnectNow).called(1);

    now = now.add(const Duration(seconds: 15));
    await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
    verify(first.reconnectNow).called(1);
    verify(second.reconnectNow).called(2);
  });

  testWidgets('błąd usługi sieci nie psuje pozostałych sygnałów', (
    tester,
  ) async {
    await pump(tester);
    network.addError(Exception('brak NetworkManagera'));
    await tester.pump();
    await tester.tap(find.text('pokoje'));
    verify(first.reconnectNow).called(1);
  });
}
