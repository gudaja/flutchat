import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutchat/src/session/account.dart';
import 'package:flutchat/src/session/open_account.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rc_core/rc_core.dart';

import '../helpers/fakes.dart';

void main() {
  late MockServerApi serverApi;
  late MockRestApi rest;
  late MockRealtime realtime;
  late StreamController<RealtimeStatus> status;
  late int rejected;

  setUp(() {
    serverApi = MockServerApi();
    rest = MockRestApi();
    realtime = MockRealtime();
    status = StreamController.broadcast();
    rejected = 0;
    when(() => rest.session).thenReturn(testSession());
    when(rest.subscriptions).thenAnswer(
      (_) async => (updated: <Subscription>[], removedIds: <String>[]),
    );
    when(rest.rooms)
        .thenAnswer((_) async => (updated: <Room>[], removedIds: <String>[]));
    when(() => realtime.statusChanges).thenAnswer((_) => status.stream);
    when(() => realtime.events).thenAnswer((_) => const Stream.empty());
    when(realtime.stop).thenAnswer((_) async {});
  });

  Future<Account> open() => openAccount(
    testSession(),
    serverApi: serverApi,
    onTokenRejected: () => rejected++,
    rest: rest,
    realtime: realtime,
    executor: NativeDatabase.memory(),
  );

  Future<void> settle() =>
      Future<void>.delayed(const Duration(milliseconds: 20));

  test('po każdym połączeniu pobiera ustawienia serwera', () async {
    var realName = true;
    when(
      () => serverApi.publicSettings(testServerUrl),
    ).thenAnswer((_) async => ServerSettings({'UI_Use_Real_Name': realName}));
    final account = await open();
    final seen = <bool>[];
    final subscription = account.data.watchSettings().listen(
      (settings) => seen.add(settings.useRealName),
    );
    await account.data.start();

    status.add(RealtimeStatus.connected);
    await settle();
    realName = false;
    status
      ..add(RealtimeStatus.waiting)
      ..add(RealtimeStatus.connected);
    await settle();

    expect(seen, [false, true, false]);
    await subscription.cancel();
    await account.close();
  });

  test('brak ustawień nie przeszkadza w pracy konta', () async {
    when(
      () => serverApi.publicSettings(testServerUrl),
    ).thenAnswer((_) => Future.error(const RcNetworkException('brak sieci')));
    final account = await open();
    await account.data.start();
    status.add(RealtimeStatus.connected);
    await settle();
    expect(await account.data.rooms.watchRooms().first, isEmpty);
    await account.close();
  });

  test(
    'token odrzucony przez połączenie na żywo zgłasza się aplikacji',
    () async {
      final account = await open();
      status.add(RealtimeStatus.unauthorized);
      await settle();
      expect(rejected, 1);
      await account.close();
    },
  );

  test('zamknięcie zwalnia nasłuch i połączenie', () async {
    final account = await open();
    await account.data.start();
    await account.close();
    expect(status.hasListener, isFalse);
    verify(realtime.stop).called(1);
  });
}
