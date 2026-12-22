import 'package:bloc_test/bloc_test.dart';
import 'package:flutchat/src/app/failures.dart';
import 'package:flutchat/src/server/server_cubit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rc_core/rc_core.dart';

import '../helpers/fakes.dart';

void main() {
  late MockServerApi api;
  late List<Uri> ready;

  setUp(() {
    api = MockServerApi();
    ready = [];
  });

  ServerCubit build({Uri? initial}) =>
      ServerCubit(api, initialServer: initial, onServerReady: ready.add);

  test('podpowiada zapamiętany serwer bez https://', () {
    expect(
      build(initial: Uri.parse('https://chat.example.com/rc')).state.address,
      'chat.example.com/rc',
    );
    expect(
      build(initial: Uri.parse('http://localhost:3000')).state.address,
      'http://localhost:3000',
    );
  });

  blocTest<ServerCubit, ServerState>(
    'poprawny adres: sprawdzanie, serwer gotowy i zapamiętany',
    setUp: () =>
        when(() => api.discover('chat.example.com'))
            .thenAnswer((_) async => testServer),
    build: build,
    act: (cubit) => cubit.check('  chat.example.com '),
    expect: () => [
      const ServerState(
        status: ServerStatus.checking,
        address: 'chat.example.com',
      ),
      ServerState(
        status: ServerStatus.ready,
        address: 'chat.example.com',
        server: testServer,
      ),
    ],
    verify: (_) => expect(ready, [testServer.baseUrl]),
  );

  for (final (address, kind) in [
    ('', FailureKind.emptyAddress),
    ('   ', FailureKind.emptyAddress),
    ('chat example.com', FailureKind.invalidAddress),
    ('ftp://chat.example.com', FailureKind.invalidAddress),
    ('https://', FailureKind.invalidAddress),
  ]) {
    blocTest<ServerCubit, ServerState>(
      'adres „$address” odrzucony bez pytania serwera',
      build: build,
      act: (cubit) => cubit.check(address),
      expect: () => [
        ServerState(
          status: ServerStatus.failed,
          address: address.trim(),
          failure: Failure(kind),
        ),
      ],
      verify: (_) => verifyNever(() => api.discover(any())),
    );
  }

  for (final (error, failure) in [
    (const RcNetworkException('x'), const Failure(FailureKind.network)),
    (const RcNotAServerException('x'), const Failure(FailureKind.notAServer)),
    (
      const RcRateLimitedException('x', retryAfter: Duration(seconds: 5)),
      const Failure(FailureKind.rateLimited, retryAfter: Duration(seconds: 5)),
    ),
    (
      const RcApiException('x', code: 'error-x'),
      const Failure(FailureKind.server, code: 'error-x'),
    ),
  ]) {
    blocTest<ServerCubit, ServerState>(
      'błąd ${error.runtimeType} jako ${failure.kind.name}',
      setUp: () => when(() => api.discover(any())).thenThrow(error),
      build: build,
      act: (cubit) => cubit.check('chat.example.com'),
      skip: 1,
      expect: () => [
        ServerState(
          status: ServerStatus.failed,
          address: 'chat.example.com',
          failure: failure,
        ),
      ],
      verify: (_) => expect(ready, isEmpty),
    );
  }

  blocTest<ServerCubit, ServerState>(
    'zmiana serwera zostawia adres do poprawienia',
    seed: () => ServerState(
      status: ServerStatus.ready,
      address: 'chat.example.com',
      server: testServer,
    ),
    build: build,
    act: (cubit) => cubit.change(),
    expect: () => [const ServerState(address: 'chat.example.com')],
  );
}
