import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutchat/src/server_support/server_support_cubit.dart';
import 'package:flutchat/src/server_support/signature.dart';
import 'package:flutchat/src/server_support/supported_versions.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';

import '../helpers/external_login_fakes.dart';

class _Verifier implements SupportedVersionsVerifier {
  _Verifier(this.result);

  final bool result;

  @override
  Future<bool> verify(Uint8List signingInput, Uint8List signature) async =>
      result;
}

class _FailingApi extends FakeExternalAuthApi {
  @override
  Future<Json> serverInfo(Uri baseUrl) async =>
      throw const RcNetworkException('brak sieci');
}

void main() {
  // Prawdziwa odpowiedź /api/info serwera testowego 9.1.2 (JWT podpisany przez Rocket.Chat Cloud).
  final info = jsonDecode(
    File('test/fixtures/rest/info.json').readAsStringSync(),
  ) as Json;
  final jwt = (info['supportedVersions']! as Json)['signed']! as String;
  final signed = parseSupportedVersionsJwt(jwt)!;

  group('podpis', () {
    test('prawdziwy JWT przechodzi weryfikację kluczem Rocket.Chat', () async {
      expect(signed.algorithm, 'RS256');
      expect(
        await RocketChatSignatureVerifier().verify(
          signed.signingInput,
          signed.signature,
        ),
        isTrue,
      );
    });

    test('zmieniony ładunek nie przechodzi', () async {
      final parts = jwt.split('.');
      final payload = jsonDecode(
        utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
      ) as Json;
      final forged = base64Url
          .encode(
            utf8.encode(jsonEncode({...payload, 'versions': <Object?>[]})),
          )
          .replaceAll('=', '');
      final tampered = parseSupportedVersionsJwt(
        '${parts[0]}.$forged.${parts[2]}',
      )!;
      expect(
        await RocketChatSignatureVerifier().verify(
          tampered.signingInput,
          tampered.signature,
        ),
        isFalse,
      );
    });

    test('zły klucz: fałsz, bez wyjątku', () async {
      expect(
        await RocketChatSignatureVerifier(publicKeyPem: 'nie klucz')
            .verify(signed.signingInput, signed.signature),
        isFalse,
      );
    });

    test('nieczytelne JWT', () {
      expect(parseSupportedVersionsJwt('a.b'), isNull);
      expect(parseSupportedVersionsJwt('!!!.???.***'), isNull);
      expect(
        parseSupportedVersionsJwt(
          '${base64Url.encode(utf8.encode('{}'))}.${base64Url.encode(utf8.encode('{"x":1}'))}.AA',
        ),
        isNull,
      );
    });
  });

  group('ocena wersji 9.1 według listy z serwera', () {
    VersionSupport at(String now, {String version = '9.1'}) =>
        evaluateSupportedVersions(
          signed.data,
          serverVersion: version,
          now: DateTime.parse(now),
        );

    test('dziś: wspierana, koniec 2027-06-30', () {
      final result = at('2026-12-23T12:00:00Z');
      expect(result.status, VersionSupportStatus.supported);
      expect(result.expiration, DateTime.parse('2027-06-30T23:59:59.999Z'));
      expect(result.remainingDays, 189);
      expect(result.message, isNull);
    });

    test('miesiąc przed końcem: kończy się wsparcie', () {
      final result = at('2027-06-05T00:00:00Z');
      expect(result.status, VersionSupportStatus.ending);
      expect(result.remainingDays, 25);
      expect(result.message, isNull);
    });

    test('15 dni przed: komunikat z listy z tekstem po angielsku', () {
      final result = at('2027-06-20T00:00:00Z');
      expect(result.status, VersionSupportStatus.ending);
      expect(result.message!.remainingDays, 15);
      expect(
        result.text(
          result.message!.subtitle,
          language: 'pl',
          version: '9.1',
          domain: 'chat.firma.pl',
        ),
        allOf(contains('chat.firma.pl'), isNot(contains('{{'))),
      );
    });

    test(
      'komunikat dla ról z listy (admin): zwykły użytkownik go nie dostaje',
      () {
        VersionSupport as(List<String>? roles) => evaluateSupportedVersions(
          signed.data,
          serverVersion: '9.1',
          now: DateTime.parse('2027-06-20T00:00:00Z'),
          roles: roles,
        );
        final admin = as(const ['user', 'admin']);
        expect(admin.message!.remainingDays, 15);
        expect(admin.message!.roles, ['admin']);
        expect(admin.message!.params, {'minimumSupportedVersion': '8.5.0'});
        final user = as(const ['user']);
        expect(
          user.status,
          VersionSupportStatus.ending,
          reason: 'własny tekst',
        );
        expect(user.remainingDays, 10);
        expect(user.message, isNull);
      },
    );

    test('parametry komunikatu w tekście ({{minimumSupportedVersion}})', () {
      const support = VersionSupport(
        status: VersionSupportStatus.ending,
        message: SupportMessage(
          remainingDays: 15,
          title: 't',
          subtitle: '',
          description: '',
          params: {'minimumSupportedVersion': '8.5.0'},
        ),
        i18n: {
          'en': {'t': 'Update to {{minimumSupportedVersion}} or newer'},
        },
      );
      expect(support.text('t', language: 'pl'), 'Update to 8.5.0 or newer');
    });

    test('ostatni dzień: komunikat z progiem 1', () {
      final result = at('2027-06-30T12:00:00Z');
      expect(result.status, VersionSupportStatus.ending);
      expect(result.message!.remainingDays, 1);
      expect(result.remainingDays, 0);
    });

    test('po końcu: niewspierana', () {
      expect(
        at('2027-07-02T00:00:00Z').status,
        VersionSupportStatus.unsupported,
      );
    });

    test('wersji nie ma na liście: niewspierana', () {
      expect(
        at('2026-12-23T00:00:00Z', version: '7.0').status,
        VersionSupportStatus.unsupported,
      );
    });

    test('nieczytelna wersja serwera: nie wiadomo', () {
      expect(
        at('2026-12-23T00:00:00Z', version: 'nieznana').status,
        VersionSupportStatus.unknown,
      );
    });
  });

  test('wyjątek ma pierwszeństwo; enforcementStartDate w przyszłości', () {
    final data = SupportedVersions.fromJson({
      'timestamp': '2026-01-01T00:00:00Z',
      'versions': [
        {'version': '8.0.0', 'expiration': '2026-01-01T00:00:00Z'},
      ],
      'exceptions': {
        'versions': [
          {'version': '8.1.3', 'expiration': '2027-03-01T00:00:00Z'},
        ],
      },
      'enforcementStartDate': '2027-01-10T00:00:00Z',
    })!;
    final now = DateTime.parse('2026-12-31T00:00:00Z');
    expect(
      evaluateSupportedVersions(data, serverVersion: '8.1', now: now).status,
      VersionSupportStatus.supported,
    );
    final expired = evaluateSupportedVersions(
      data,
      serverVersion: '8.0',
      now: now,
    );
    expect(expired.status, VersionSupportStatus.ending);
    expect(expired.remainingDays, 10);
  });

  group(
    'złośliwy serwer: każdy błąd to unknown, nigdy wyjątek (przegląd f7)',
    () {
      String b64(Object json) =>
          base64Url.encode(utf8.encode(jsonEncode(json))).replaceAll('=', '');
      String token(Object header, Object payload) =>
          '${b64(header)}.${b64(payload)}.${base64Url.encode([1, 2, 3])}';
      const rs256 = {'alg': 'RS256', 'typ': 'JWT'};
      final now = DateTime.utc(2026, 12, 23);

      // Ładunek jest rozkładany przed sprawdzeniem podpisu, więc niepodpisane śmieci serwera
      // muszą dać null/unknown, a nie TypeError.
      for (final (name, header, payload) in [
        ('timestamp liczbą', rs256, {'timestamp': 5, 'versions': <Object?>[]}),
        (
          'alg liczbą',
          {'alg': 256},
          {'timestamp': '2026-01-01', 'versions': <Object?>[]},
        ),
        (
          'enforcementStartDate liczbą',
          rs256,
          {
            'timestamp': '2026-01-01',
            'versions': <Object?>[],
            'enforcementStartDate': 1,
          },
        ),
        (
          'subtitle w komunikacie liczbą',
          rs256,
          {
            'timestamp': '2026-01-01',
            'versions': <Object?>[],
            'messages': [
              {'remainingDays': 5, 'title': 't', 'subtitle': 7, 'link': false},
            ],
          },
        ),
        (
          'remainingDays poza zakresem int',
          rs256,
          {
            'timestamp': '2026-01-01',
            'versions': <Object?>[],
            'messages': [
              {'remainingDays': 1e300, 'title': 't'},
            ],
          },
        ),
        ('ładunek listą', rs256, <Object?>[1, 2]),
      ]) {
        test(name, () async {
          expect(
            () => parseSupportedVersionsJwt(token(header, payload)),
            returnsNormally,
          );
          final checker = ServerSupportChecker(
            api: FakeExternalAuthApi(),
            verifier: _Verifier(true),
            clock: () => now,
          );
          expect(
            await checker.evaluate({
              'version': '9.1.2',
              'supportedVersions': {'signed': token(header, payload)},
            }),
            isA<VersionSupport>(),
          );
        });
      }

      test('remainingDays = 1e400 (nieskończoność z JSON): bez wyjątku', () {
        final payload = base64Url
            .encode(
              utf8.encode(
                '{"timestamp":"2026-01-01","versions":[{"version":"9.1.0",'
                '"expiration":"2027-01-01T00:00:00Z"}],'
                '"messages":[{"remainingDays":1e400,"title":"t"}]}',
              ),
            )
            .replaceAll('=', '');
        final parsed = parseSupportedVersionsJwt('${b64(rs256)}.$payload.AQID');
        expect(parsed, isNotNull);
        expect(parsed!.data.messages, isEmpty);
        expect(
          () => evaluateSupportedVersions(
            parsed.data,
            serverVersion: '9.1.2',
            now: now,
          ),
          returnsNormally,
        );
      });

      test('wersja serwera z ogromnymi liczbami: unknown', () {
        expect(
          evaluateSupportedVersions(
            signed.data,
            serverVersion: '99999999999999999999999.1',
            now: now,
          ).status,
          VersionSupportStatus.unknown,
        );
      });
    },
  );

  group('ServerSupportChecker', () {
    final now = DateTime.parse('2026-12-23T12:00:00Z');

    test('cała droga z prawdziwym podpisem', () async {
      final api = FakeExternalAuthApi()..info = info;
      final checker = ServerSupportChecker(api: api, clock: () => now);
      final result = await checker.check(Uri.parse('https://chat.firma.pl'));
      expect(result.status, VersionSupportStatus.supported);
      expect(result.remainingDays, 189);
      // Pełna wersja z `/api/info` do `{{instance_version}}`.
      expect(result.serverVersion, info['version']);
      expect(
        result.text(
          '{{instance_version}}',
          language: 'pl',
          version: result.serverVersion,
        ),
        info['version'],
      );
    });

    test('zły podpis: brak ostrzeżenia', () async {
      final api = FakeExternalAuthApi()..info = info;
      final checker = ServerSupportChecker(
        api: api,
        verifier: _Verifier(false),
        clock: () => DateTime.parse('2027-08-01T00:00:00Z'),
      );
      expect(
        await checker.check(Uri.parse('https://chat.firma.pl')),
        VersionSupport.unknown,
      );
    });

    test('brak listy albo błąd sieci: nie wiadomo', () async {
      final noList = FakeExternalAuthApi()
        ..info = const {'version': '9.1', 'success': true};
      expect(
        await ServerSupportChecker(
          api: noList,
          verifier: _Verifier(true),
        ).check(Uri.parse('https://a.pl')),
        VersionSupport.unknown,
      );
      expect(
        await ServerSupportChecker(
          api: _FailingApi(),
          verifier: _Verifier(true),
        ).check(Uri.parse('https://a.pl')),
        VersionSupport.unknown,
      );
    });

    test('cubit: stan po sprawdzeniu', () async {
      final api = FakeExternalAuthApi()..info = info;
      final cubit = ServerSupportCubit(
        ServerSupportChecker(api: api, clock: () => now),
      );
      addTearDown(cubit.close);
      expect(cubit.state, VersionSupport.unknown);
      await cubit.check(Uri.parse('https://a.pl'));
      expect(cubit.state.status, VersionSupportStatus.supported);
    });

    test(
      'zmiana konta: spóźniony wynik poprzedniego serwera nie nadpisuje nowego '
      '(przegląd f7)',
      () async {
        final api = _GatedInfoApi();
        final cubit = ServerSupportCubit(
          ServerSupportChecker(api: api, clock: () => now),
        );
        addTearDown(cubit.close);
        final slow = Uri.parse('https://stary.pl');
        final fast = Uri.parse('https://nowy.pl');
        final first = cubit.check(slow);
        final second = cubit.check(fast);
        // Nowy serwer nie ma listy (brak ostrzeżenia), stary ma wersję po końcu wsparcia.
        api.gates[fast]!.complete({'version': '9.1.2', 'success': true});
        await second;
        expect(cubit.state, VersionSupport.unknown);
        api.gates[slow]!.complete({...info, 'version': '1.0.0'});
        await first;
        expect(cubit.state, VersionSupport.unknown);
      },
    );

    test(
      'nowe sprawdzenie najpierw czyści baner poprzedniego serwera',
      () async {
        final api = _GatedInfoApi();
        final cubit = ServerSupportCubit(
          ServerSupportChecker(api: api, clock: () => now),
        );
        addTearDown(cubit.close);
        final old = Uri.parse('https://stary.pl');
        final pending = cubit.check(old);
        api.gates[old]!.complete({...info, 'version': '1.0.0'});
        await pending;
        expect(cubit.state.status, VersionSupportStatus.unsupported);
        unawaited(cubit.check(Uri.parse('https://nowy.pl')));
        expect(cubit.state, VersionSupport.unknown);
      },
    );
  });

  group('zamknięcie na dobę (SupportNoticeMemory)', () {
    test(
      'ten sam stan: ukryte przez 24 h, potem znowu; gorszy stan od razu',
      () {
        final memory = MemorySupportNoticeMemory();
        final at = DateTime.utc(2027, 6, 20, 8);
        const server = 'https://chat.firma.pl';
        expect(
          memory.hidden(server, VersionSupportStatus.ending, now: at),
          isFalse,
        );
        memory.dismiss(server, VersionSupportStatus.ending, at);
        expect(
          memory.hidden(
            server,
            VersionSupportStatus.ending,
            now: at.add(const Duration(hours: 23)),
          ),
          isTrue,
        );
        expect(
          memory.hidden(
            server,
            VersionSupportStatus.ending,
            now: at.add(const Duration(hours: 25)),
          ),
          isFalse,
        );
        expect(
          memory.hidden(
            server,
            VersionSupportStatus.unsupported,
            now: at.add(const Duration(hours: 1)),
          ),
          isFalse,
          reason: 'wsparcie się skończyło: nowe ostrzeżenie',
        );
        expect(
          memory.hidden(
            'https://inny.pl',
            VersionSupportStatus.ending,
            now: at.add(const Duration(hours: 1)),
          ),
          isFalse,
        );
        // Zegar cofnięty przed chwilę zamknięcia: nie chowamy na zawsze.
        expect(
          memory.hidden(
            server,
            VersionSupportStatus.ending,
            now: at.subtract(const Duration(days: 3)),
          ),
          isFalse,
        );
      },
    );

    test('zapis tekstowy: odczyt, uszkodzony wpis to brak', () {
      final store = <String, String>{};
      final memory = MemorySupportNoticeMemory(store);
      final at = DateTime.utc(2027, 6, 20, 8);
      memory.dismiss('s', VersionSupportStatus.unsupported, at);
      expect(
        MemorySupportNoticeMemory(store).hidden(
          's',
          VersionSupportStatus.unsupported,
          now: at.add(const Duration(hours: 2)),
        ),
        isTrue,
      );
      store['s'] = 'śmieci';
      expect(
        MemorySupportNoticeMemory(store)
            .hidden('s', VersionSupportStatus.unsupported, now: at),
        isFalse,
      );
    });
  });
}

class _GatedInfoApi extends FakeExternalAuthApi {
  final gates = <Uri, Completer<Json>>{};

  @override
  Future<Json> serverInfo(Uri baseUrl) =>
      (gates[baseUrl] = Completer<Json>()).future;
}
