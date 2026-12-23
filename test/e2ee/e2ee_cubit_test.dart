import 'package:flutchat/src/e2ee/e2ee_cubit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_e2ee/rc_e2ee.dart';

class _Api extends Mock implements RcE2eApi {}

void main() {
  test(
    'stan pokoju: zmiana tuż po odczycie bieżącego stanu nie ginie',
    () async {
      final client = E2eClient(api: _Api(), store: MemoryE2eKeyStore());
      final cubit = E2eeCubit(client, allowPlaintext: (_) async {});
      addTearDown(() async {
        await cubit.close();
        await client.dispose();
      });

      final states = <E2eRoomState?>[];
      final subscription = cubit.watchRoom('r1').listen((state) {
        states.add(state);
        // Uzgodnienie klucza kończy się, gdy ekran dostał bieżący stan.
        if (states.length == 1) {
          client.roomStateChanged('r1', E2eRoomState.ready);
        }
      });
      addTearDown(subscription.cancel);
      await pumpEventQueue();

      expect(states, [null, E2eRoomState.ready]);
    },
  );
}
