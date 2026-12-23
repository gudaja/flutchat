import 'package:flutchat/src/session/account.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../helpers/fakes.dart';

void main() {
  late MockRestApi api;
  late MockRealtime realtime;
  late FakeAccountRepository data;
  late Account account;

  setUp(() {
    api = MockRestApi();
    realtime = MockRealtime();
    when(() => realtime.statusChanges).thenAnswer((_) => const Stream.empty());
    data = FakeAccountRepository(rooms: FakeRoomRepository());
    account = Account(api: api, realtime: realtime, data: data);
  });

  test('uprawnienia, obecność i szkice: jedne na konto', () {
    expect(account.permissions, same(account.permissions));
    expect(account.presence, same(account.presence));
    expect(account.drafts, same(account.drafts));
  });

  test('uprawnienia powstają dopiero przy pierwszym użyciu', () async {
    await account.close();

    verifyNever(() => realtime.statusChanges);
    expect(data.calls, ['stop']);
  });

  test('zamknięcie konta zamyka uprawnienia', () async {
    final permissions = account.permissions;

    await account.close();

    expect(permissions.isClosed, isTrue);
    expect(data.calls, ['stop']);
  });
}
