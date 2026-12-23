import 'dart:async';

import 'package:flutchat/src/permissions/permissions.dart';
import 'package:flutchat/src/permissions/permissions_cubit.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rc_core/rc_core.dart';

import '../helpers/fakes.dart';
import '../room/fakes.dart';

void main() {
  late MockRestApi rest;
  late FakeRoomRealtime realtime;
  late List<Completer<Map<String, Set<String>>>> requests;

  setUp(() {
    rest = MockRestApi();
    realtime = FakeRoomRealtime()..status = RealtimeStatus.connecting;
    requests = [];
    when(rest.permissions).thenAnswer((_) {
      final request = Completer<Map<String, Set<String>>>();
      requests.add(request);
      return request.future;
    });
  });

  test('bez połączenia stan nieznany i bez żądań', () async {
    final cubit = PermissionsCubit(rest: rest, realtime: realtime);
    await settle();
    expect(cubit.state, Permissions.unknown);
    expect(requests, isEmpty);
    await cubit.close();
  });

  test(
    'pobiera przy połączeniu i ponownie po każdym ponownym połączeniu',
    () async {
      final cubit = PermissionsCubit(rest: rest, realtime: realtime);
      realtime.setStatus(RealtimeStatus.connected);
      await settle();
      requests.last.complete({
        'edit-message': {'admin'},
      });
      await settle();
      expect(
        cubit.state,
        const Permissions({
          'edit-message': {'admin'},
        }),
      );

      realtime
        ..setStatus(RealtimeStatus.waiting)
        ..setStatus(RealtimeStatus.connected);
      await settle();
      expect(requests, hasLength(2));
      requests.last.complete({
        'edit-message': {'admin', 'owner'},
      });
      await settle();
      expect(cubit.state.roles['edit-message'], {'admin', 'owner'});
      await cubit.close();
    },
  );

  test('już połączone: pobiera od razu', () async {
    realtime.status = RealtimeStatus.connected;
    final cubit = PermissionsCubit(rest: rest, realtime: realtime);
    await settle();
    expect(requests, hasLength(1));
    await cubit.close();
  });

  test('błąd zostawia poprzednie dane', () async {
    realtime.status = RealtimeStatus.connected;
    final cubit = PermissionsCubit(rest: rest, realtime: realtime);
    await settle();
    requests.last.complete({
      'x': {'user'},
    });
    await settle();
    realtime
      ..setStatus(RealtimeStatus.waiting)
      ..setStatus(RealtimeStatus.connected);
    await settle();
    requests.last.completeError(const RcNetworkException('brak sieci'));
    await settle();
    expect(
      cubit.state,
      const Permissions({
        'x': {'user'},
      }),
    );
    await cubit.close();
  });

  test('odświeżenie w trakcie pobierania powtarza je po końcu', () async {
    realtime.status = RealtimeStatus.connected;
    final cubit = PermissionsCubit(rest: rest, realtime: realtime);
    await settle();
    final first = cubit.refresh();
    expect(requests, hasLength(1));
    requests.first.complete({
      'stare': {'user'},
    });
    await settle();
    expect(requests, hasLength(2));
    requests.last.complete({
      'nowe': {'user'},
    });
    await first;
    expect(cubit.state.roles.keys, ['nowe']);
    await cubit.close();
  });

  group('na żywo (NAP-30)', () {
    Future<PermissionsCubit> loaded(Map<String, Set<String>> roles) async {
      realtime.status = RealtimeStatus.connected;
      final cubit = PermissionsCubit(rest: rest, realtime: realtime);
      await settle();
      requests.single.complete(roles);
      await settle();
      return cubit;
    }

    test(
      'permissions-changed zmienia jedno uprawnienie bez pobierania',
      () async {
        final cubit = await loaded({
          'pin-message': {'owner'},
          'edit-message': {'admin'},
        });
        bool canPin() => cubit.state.has('pin-message', userRoles: ['user']);
        expect(canPin(), isFalse);

        realtime.emit(
          const PermissionChanged('pin-message', {'owner', 'user'}),
        );
        await settle();
        expect(canPin(), isTrue);
        expect(cubit.state.roles['edit-message'], {'admin'});

        realtime.emit(const PermissionChanged('pin-message', null));
        await settle();
        expect(canPin(), isFalse);
        expect(cubit.state.roles.containsKey('pin-message'), isFalse);
        expect(requests, hasLength(1), reason: 'bez pobierania całości');
        await cubit.close();
      },
    );

    test('zmiana w trakcie pobierania wygrywa ze starszym wynikiem', () async {
      final cubit = await loaded({
        'x': {'admin'},
      });
      realtime
        ..setStatus(RealtimeStatus.waiting)
        ..setStatus(RealtimeStatus.connected);
      await settle();
      realtime.emit(const PermissionChanged('x', {'user'}));
      await settle();
      // Wynik sprzed zmiany przychodzi po niej.
      requests.last.complete({
        'x': {'admin'},
        'y': {'user'},
      });
      await settle();
      expect(cubit.state.roles, {
        'x': {'user'},
        'y': {'user'},
      });
      await cubit.close();
    });

    test('bez danych z serwera pojedyncza zmiana nie udaje całości', () async {
      final cubit = PermissionsCubit(rest: rest, realtime: realtime);
      realtime.emit(const PermissionChanged('x', {'user'}));
      await settle();
      expect(cubit.state, Permissions.unknown);
      await cubit.close();
    });

    test('rola konta nadana na serwerze od razu daje uprawnienie', () async {
      final me = ValueNotifier(const Me(id: 'u1', username: 'a'));
      realtime.status = RealtimeStatus.connected;
      final cubit = PermissionsCubit(rest: rest, realtime: realtime, me: me);
      await settle();
      requests.single.complete({
        'view-statistics': {'admin', 'bot'},
      });
      await settle();
      // Wywołujący podaje role z logowania; bieżące role konta mają pierwszeństwo.
      bool canView() =>
          cubit.state.has('view-statistics', userRoles: const ['user']);
      expect(canView(), isFalse);
      me.value = const Me(id: 'u1', username: 'a', roles: ['user', 'bot']);
      await settle();
      expect(canView(), isTrue);
      me.value = const Me(id: 'u1', username: 'a', roles: ['user']);
      await settle();
      expect(canView(), isFalse);
      await cubit.close();
      me.dispose();
    });
  });

  test('zamknięcie przestaje słuchać połączenia', () async {
    final cubit = PermissionsCubit(rest: rest, realtime: realtime);
    await cubit.close();
    expect(realtime.hasListeners, isFalse);
  });
}
