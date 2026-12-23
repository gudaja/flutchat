import 'package:drift/drift.dart' show DatabaseConnection, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:rc_core/rc_core.dart';
import 'package:test/test.dart';

import 'support/harness.dart';

// Dwie karty przeglądarki z tą samą bazą konta: każda ma własne połączenie na żywo i dostaje
// tę samą wiadomość. Druga zapisuje ją już po pierwszej, więc jej zapis niczego nie zmienia.
void main() {
  test('oś pokoju widzi wiadomość zapisaną przez inną kartę', () async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    addTearDown(
      () => driftRuntimeOptions.dontWarnAboutMultipleDatabases = false,
    );
    final database = DatabaseConnection(NativeDatabase.memory());
    final first = Harness(executor: database, sharedDatabase: true);
    final second = Harness(executor: database, sharedDatabase: true);
    for (final h in [first, second]) {
      h.server.addRoom('r1');
      await h.connect();
      await h.messages.openRoom('r1');
    }
    final timeline = Recorder(second.messages.watchTimeline('r1'));
    await second.idle();

    final message = Message(
      id: 'm1',
      rid: 'r1',
      text: 'z innej karty',
      ts: ms(100),
      updatedAt: ms(100),
      author: other,
    );
    first.realtime.emit(MessageChanged(message));
    await first.idle();
    second.realtime.emit(MessageChanged(message));
    await second.idle();
    await pumpEventQueue();

    expect(timeline.values.last.map((m) => m.text), ['z innej karty']);
    expect([...first.errors, ...second.errors], isEmpty);
    await timeline.cancel();
    await second.dispose();
    await first.dispose();
  });
}
