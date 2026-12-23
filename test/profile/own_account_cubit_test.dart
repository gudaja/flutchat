import 'package:flutchat/src/app/failures.dart';
import 'package:flutchat/src/profile/own_account_cubit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';

import 'account_harness.dart';

void main() {
  late FakeOwnAccountApi api;
  late List<String> deletions;
  late OwnAccountCubit cubit;

  setUp(() {
    api = FakeOwnAccountApi();
    deletions = [];
    cubit = OwnAccountCubit(
      api: api,
      runDeletion: (delete) async {
        await delete();
        deletions.add('wylogowanie');
        return true;
      },
    );
  });
  tearDown(() => cubit.close());

  test('usunięcie: sukces kończy się wylogowaniem', () async {
    expect(await cubit.deleteAccount('haslo'), isA<AccountDeleted>());
    expect(api.calls, ['delete:false']);
    expect(deletions, ['wylogowanie']);
    expect(cubit.state, isNull);
  });

  test('usunięcie w trakcie wylogowania: jasny wynik zamiast ciszy', () async {
    final busy = OwnAccountCubit(api: api, runDeletion: (_) async => false);
    addTearDown(busy.close);

    expect(await busy.deleteAccount('haslo'), isA<DeleteNotStarted>());
    expect(api.calls, isEmpty);
    expect(busy.state, isNull);
  });

  test('usunięcie: zły składnik i błąd sieci bez wylogowania', () async {
    api.deleteResults.addAll([
      const RcApiException('x', code: 'error-invalid-username'),
      const RcNetworkException('brak sieci'),
    ]);

    expect(await cubit.deleteAccount('anna'), isA<DeleteCredentialRejected>());
    expect(
      await cubit.deleteAccount('anna'),
      isA<DeleteFailed>().having(
        (r) => r.failure.kind,
        'kind',
        FailureKind.network,
      ),
    );
    expect(deletions, isEmpty);
  });

  test('jedyny właściciel: lista pokoi, potem zgoda', () async {
    api.deleteResults.add(
      const RcLastOwnerException('x', changeOwner: ['a'], removed: ['b']),
    );

    final first = await cubit.deleteAccount('haslo');
    expect(
      first,
      isA<DeleteNeedsRelinquish>()
          .having((r) => r.changeOwner, 'changeOwner', ['a'])
          .having((r) => r.removed, 'removed', ['b']),
    );
    expect(
      await cubit.deleteAccount('haslo', confirmRelinquish: true),
      isA<AccountDeleted>(),
    );
    expect(api.calls, ['delete:false', 'delete:true']);
  });

  test('puste pole nie trafia na serwer', () async {
    expect(await cubit.deleteAccount('  '), isA<DeleteCredentialRejected>());
    expect(api.calls, isEmpty);
  });

  test('link potwierdzający i wylogowanie innych sesji', () async {
    expect(await cubit.sendVerificationEmail('a@b.c'), isNull);
    expect(await cubit.logoutOtherClients(), isNull);
    api.error = const RcApiException('x', code: 'error-too-many-requests');
    expect(await cubit.logoutOtherClients(), isA<Failure>());
    expect(api.calls, ['verify:a@b.c', 'logoutOthers', 'logoutOthers']);
  });

  test('propozycje awatara: błąd to pusta lista', () async {
    expect(await cubit.avatarSuggestions(), isEmpty);
  });
}
