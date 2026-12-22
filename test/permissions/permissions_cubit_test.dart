import 'dart:async';

import 'package:flutchat/src/permissions/permissions.dart';
import 'package:flutchat/src/permissions/permissions_cubit.dart';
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

  test('zamknięcie przestaje słuchać połączenia', () async {
    final cubit = PermissionsCubit(rest: rest, realtime: realtime);
    await cubit.close();
    expect(realtime.hasListeners, isFalse);
  });
}
