import 'dart:async';

import 'package:flutchat/src/app_lock/forgot_pin.dart';
import 'package:flutchat/src/session/session_cubit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../helpers/fakes.dart';

void main() {
  test(
    '„Nie pamiętam kodu” nie kasuje kodu, gdy któreś konto zostało',
    () async {
      final anna = testSession();
      final bartek = testSession(userId: 'u2', username: 'bartek');
      final slow = Completer<void>();
      final accounts = FakeAccounts()
        ..stubApi = (api) {
          // Wylogowanie Anny trwa (wolna sieć), zanim ktoś wybierze „Nie pamiętam kodu”.
          if (api.session.userId == anna.userId) {
            when(api.logout).thenAnswer((_) => slow.future);
          }
        };
      final session = SessionCubit(
        store: MemorySessionStore([anna, bartek]),
        accountFactory: accounts.call,
      );
      addTearDown(session.close);
      await session.restore();
      unawaited(session.logOutAccount(anna.accountKey));
      await pumpEventQueue();

      var reset = false;
      await ForgotPinActions.forSession(
        session,
        afterLogout: () async => reset = true,
      ).logOutAll();
      expect(session.state.accounts.map((e) => e.key), [anna.accountKey]);
      expect(reset, isFalse, reason: 'konto Anny dalej otwarte, kod zostaje');
      slow.complete();
    },
  );
}
