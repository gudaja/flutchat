import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart'
    show
        QueryExecutor,
        QueryExecutorUser,
        QueryInterceptor,
        ApplyInterceptor,
        driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutchat/src/permissions/permissions.dart';
import 'package:flutchat/src/permissions/permissions_cubit.dart';
import 'package:flutchat/src/session/account.dart';
import 'package:flutchat/src/session/open_account.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_data/rc_data.dart';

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

  Future<Account> open({
    QueryExecutor? executor,
    Duration cacheWait = cacheWaitLimit,
  }) => openAccount(
    testSession(),
    serverApi: serverApi,
    onTokenRejected: () => rejected++,
    rest: rest,
    realtime: realtime,
    executor: executor ?? NativeDatabase.memory(),
    cacheWait: cacheWait,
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

  test('wątki, operacje i emoji pochodzą z danych konta', () async {
    final account = await open();
    final data = account.data as SyncedAccount;

    expect(account.threads, same(data.threads));
    expect(account.operations, same(data.operations));
    expect(account.emoji.state.custom, isEmpty);
    await account.close();
  });

  test('zamknięcie zwalnia nasłuch i połączenie', () async {
    final account = await open();
    await account.data.start();
    await account.close();
    expect(status.hasListener, isFalse);
    verify(realtime.stop).called(1);
  });

  group('praca bez sieci', () {
    late Directory dir;
    late File file;

    setUp(() async {
      // Kolejne konta otwierają po kolei ten sam plik bazy.
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
      dir = await Directory.systemTemp.createTemp('flutchat_konto');
      file = File('${dir.path}/konto.sqlite');
    });

    tearDown(() async {
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = false;
      await dir.delete(recursive: true);
    });

    test(
      'ustawienia z poprzedniej pracy od pierwszej wartości, bez sieci',
      () async {
        when(() => serverApi.publicSettings(testServerUrl)).thenAnswer(
          (_) async => const ServerSettings({
            'UI_Use_Real_Name': true,
            'Message_MaxAllowedSize': 300,
          }),
        );
        final first = await open(executor: NativeDatabase(file));
        await first.data.start();
        status.add(RealtimeStatus.connected);
        await settle();
        await first.close();

        // Drugie otwarcie bez połączenia: serwer niedostępny.
        when(() => serverApi.publicSettings(testServerUrl))
            .thenAnswer((_) => Future.error(const RcNetworkException('brak')));
        final second = await open(executor: NativeDatabase(file));
        final settings = await second.data.watchSettings().first;
        expect(settings.useRealName, isTrue);
        expect(settings.maxMessageLength, 300);
        verify(() => serverApi.publicSettings(testServerUrl)).called(1);
        await second.close();
      },
    );

    test('uprawnienia startują z zapamiętanych, świeże je zastępują', () async {
      var roles = <String, Set<String>>{
        PermissionIds.editMessage: {'admin', 'user'},
      };
      when(rest.permissions).thenAnswer((_) async => roles);
      when(() => serverApi.publicSettings(testServerUrl))
          .thenAnswer((_) async => const ServerSettings({}));

      final first = await open(executor: NativeDatabase(file));
      final fresh = PermissionsCubit(
        rest: first.api,
        realtime: first.realtime,
        cache: first.permissionsCache,
      );
      expect(fresh.state, Permissions.unknown);
      await first.data.start();
      status.add(RealtimeStatus.connected);
      await settle();
      expect(fresh.state, Permissions(roles));
      await fresh.close();
      await first.close();

      final second = await open(executor: NativeDatabase(file));
      final cubit = PermissionsCubit(
        rest: second.api,
        realtime: second.realtime,
        cache: second.permissionsCache,
      );
      // Przed połączeniem: role z poprzedniej pracy, a nie stan nieznany.
      expect(cubit.state, Permissions(roles));
      expect(cubit.state.loaded, isTrue);

      roles = {
        PermissionIds.editMessage: {'admin'},
      };
      await second.data.start();
      status.add(RealtimeStatus.connected);
      await settle();
      expect(cubit.state, Permissions(roles));
      expect(second.permissionsCache!.cachedPermissions, roles);
      await cubit.close();
      await second.close();
    });

    test('wylogowanie usuwa zapamiętane ustawienia i uprawnienia', () async {
      when(() => serverApi.publicSettings(testServerUrl)).thenAnswer(
        (_) async => const ServerSettings({'UI_Use_Real_Name': true}),
      );
      final first = await open(executor: NativeDatabase(file));
      first.permissionsCache!.cachePermissions({
        PermissionIds.editMessage: {'user'},
      });
      await first.data.start();
      status.add(RealtimeStatus.connected);
      await settle();
      await first.data.wipe();
      await first.close();

      final second = await open(executor: NativeDatabase(file));
      expect((await second.data.watchSettings().first).values, isEmpty);
      expect(second.permissionsCache!.cachedPermissions, isNull);
      await second.close();
    });

    test('błąd odczytu bazy nie przerywa otwarcia konta', () async {
      // Katalog w miejscu pliku: bazy nie da się otworzyć.
      final account = await open(executor: NativeDatabase(File(dir.path)));
      expect((await account.data.watchSettings().first).values, isEmpty);
      expect(account.permissionsCache!.cachedPermissions, isNull);
      try {
        await account.close();
      } on Object {
        // Zamknięcie bazy, której nie udało się otworzyć, może zgłosić ten sam błąd.
      }
    });

    test('baza, która nie odpowiada, nie blokuje otwarcia; ustawienia dochodzą potem', () async {
      when(() => serverApi.publicSettings(testServerUrl)).thenAnswer(
        (_) async => const ServerSettings({'UI_Use_Real_Name': true}),
      );
      final first = await open(executor: NativeDatabase(file));
      await first.data.start();
      status.add(RealtimeStatus.connected);
      await settle();
      await first.close();

      final slow = _SlowOpen();
      final account = await open(
        executor: NativeDatabase(file).interceptWith(slow),
        cacheWait: Duration.zero,
      );
      final seen = <bool>[];
      final subscription = account.data.watchSettings().listen(
        (settings) => seen.add(settings.useRealName),
      );
      await settle();
      expect(seen, [false]);

      slow.release.complete();
      await settle();
      expect(seen, [false, true]);
      await subscription.cancel();
      await account.close();
    });
  });
}

/// Otwarcie bazy czeka na [release] (jak długie otwarcie w przeglądarce).
class _SlowOpen extends QueryInterceptor {
  final release = Completer<void>();

  @override
  Future<bool> ensureOpen(
    QueryExecutor executor,
    QueryExecutorUser user,
  ) async {
    await release.future;
    return executor.ensureOpen(user);
  }
}
