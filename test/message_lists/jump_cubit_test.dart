import 'package:flutchat/src/message_lists/jump_cubit.dart';
import 'package:flutchat/src/room/timeline.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';

import '../helpers/fakes.dart';
import '../helpers/jump_fakes.dart';
import '../room/fakes.dart';

/// Operacje ze znanymi wiadomościami i oknem do otwarcia.
class _Operations extends FakeMessageOperations {
  final found = <String, Message>{};
  FakeMessageWindow? window;
  RcException? error;

  @override
  Future<Message?> findMessage(String messageId, {bool local = false}) async {
    calls.add('find $messageId');
    return found[messageId];
  }

  @override
  Future<MessageWindow> openWindow(String rid, String messageId) async {
    calls.add('window $rid $messageId');
    if (error case final error?) throw error;
    return window!;
  }
}

void main() {
  late _Operations operations;
  late FakeClock clock;
  late List<List<String>> shown;

  setUp(() {
    operations = _Operations();
    clock = FakeClock();
    shown = [];
  });

  JumpCubit cubit() {
    final created = JumpCubit(
      operations: operations,
      rid: 'r1',
      build: (messages) => [for (final m in messages) MessageItem(m)],
      clock: clock,
      onWindow: (messages) => shown.add([for (final m in messages) m.id]),
    );
    addTearDown(created.close);
    return created;
  }

  List<String> ids(JumpState state) => [
    for (final item in state.items)
      if (item case MessageItem(:final message)) message.id,
  ];

  test('nieznana wiadomość albo z innego pokoju: nie znaleziono', () async {
    operations.found['x2'] = message('x2', rid: 'r9');
    final jump = cubit();
    await jump.jump('x1');
    expect(jump.state.status, JumpStatus.notFound);
    expect(jump.state.target, 'x1');
    await jump.jump('x2');
    expect(jump.state.status, JumpStatus.notFound);
    expect(operations.calls.where((c) => c.startsWith('window')), isEmpty);
  });

  test('odpowiedź w wątku spoza kanału: wątek z wyróżnieniem', () async {
    operations.found['t1'] = message('t1', threadId: 'p1');
    final jump = cubit();
    await jump.jump('t1');
    expect(jump.state.status, JumpStatus.inThread);
    expect(jump.state.threadId, 'p1');
    expect(jump.state.highlighted, 't1');
    clock.advance(const Duration(seconds: 2));
    expect(jump.state.highlighted, isNull);
    expect(jump.state.status, JumpStatus.inThread);
  });

  test('odpowiedź pokazana też na kanale: oś pokoju', () async {
    operations
      ..found['t1'] = message(
        't1',
        threadId: 'p1',
      ).copyWith(showInChannel: true)
      ..window = FakeMessageWindow(
        rid: 'r1',
        targetId: 't1',
        snapshot: joinedWindow,
      );
    final jump = cubit();
    await jump.jump('t1');
    await settle();
    expect(jump.state.status, JumpStatus.inRoom);
    expect(jump.state.highlighted, 't1');
    expect(operations.window!.calls, ['close']);
  });

  test('okno historii: strony w obie strony, połączenie z osią', () async {
    final window =
        FakeMessageWindow(
            rid: 'r1',
            targetId: 'm5',
            snapshot: windowOf([message('m6'), message('m5'), message('m4')]),
          )
          ..older = windowOf([
            message('m6'),
            message('m5'),
            message('m4'),
            message('m3'),
          ], hasOlder: false)
          ..newer = joinedWindow;
    operations
      ..found['m5'] = message('m5')
      ..window = window;
    final jump = cubit();
    await jump.jump('m5');
    await settle();
    expect(jump.state.status, JumpStatus.inWindow);
    expect(ids(jump.state), ['m6', 'm5', 'm4']);
    expect(jump.state.highlighted, 'm5');
    expect(jump.state.hasOlder, isTrue);
    expect(shown.last, ['m6', 'm5', 'm4']);

    await jump.loadOlder();
    expect(ids(jump.state), ['m6', 'm5', 'm4', 'm3']);
    expect(jump.state.hasOlder, isFalse);
    expect(jump.state.loadingOlder, isFalse);
    // Bez starszych: kolejna prośba nie pyta okna.
    await jump.loadOlder();
    expect(window.calls, ['older']);

    await jump.loadNewer();
    await settle();
    expect(jump.state.status, JumpStatus.inRoom);
    expect(jump.state.items, isEmpty);
    expect(window.calls, ['older', 'newer', 'close']);
    expect(shown.last, isEmpty);
  });

  test('wyróżnienie znika po chwili, cel zostaje', () async {
    operations
      ..found['m5'] = message('m5')
      ..window = FakeMessageWindow(
        rid: 'r1',
        targetId: 'm5',
        snapshot: windowOf([message('m5')]),
      );
    final jump = cubit();
    await jump.jump('m5');
    await settle();
    clock.advance(const Duration(milliseconds: 1999));
    expect(jump.state.highlighted, 'm5');
    clock.advance(const Duration(milliseconds: 1));
    expect(jump.state.highlighted, isNull);
    expect(jump.state.status, JumpStatus.inWindow);
  });

  test(
    'powrót do najnowszych zamyka okno; ponowny skok ma nowy numer',
    () async {
      operations
        ..found['m5'] = message('m5')
        ..window = FakeMessageWindow(
          rid: 'r1',
          targetId: 'm5',
          snapshot: windowOf([message('m5')]),
        );
      final jump = cubit();
      await jump.jump('m5');
      await settle();
      final serial = jump.state.serial;
      await jump.leave();
      expect(jump.state.status, JumpStatus.idle);
      expect(jump.state.serial, serial + 1);
      expect(operations.window!.calls, ['close']);
      expect(shown.last, isEmpty);

      await jump.jump('m5');
      expect(jump.state.serial, serial + 2);
    },
  );

  test('błąd otwarcia okna', () async {
    operations
      ..found['m5'] = message('m5')
      ..error = const RcNetworkException('brak sieci');
    final jump = cubit();
    await jump.jump('m5');
    expect(jump.state.status, JumpStatus.failed);
  });

  test('przebudowa osi okna po zmianie ustawień', () async {
    var built = 0;
    operations
      ..found['m5'] = message('m5')
      ..window = FakeMessageWindow(
        rid: 'r1',
        targetId: 'm5',
        snapshot: windowOf([message('m5')]),
      );
    final jump = JumpCubit(
      operations: operations,
      rid: 'r1',
      build: (messages) {
        built++;
        return [for (final m in messages) MessageItem(m)];
      },
      clock: clock,
    );
    addTearDown(jump.close);
    await jump.jump('m5');
    await settle();
    expect(built, 1);
    jump.rebuild();
    expect(built, 2);
  });
}
