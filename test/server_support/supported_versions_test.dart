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

  group('ServerSupportChecker', () {
    final now = DateTime.parse('2026-12-23T12:00:00Z');

    test('cała droga z prawdziwym podpisem', () async {
      final api = FakeExternalAuthApi()..info = info;
      final checker = ServerSupportChecker(api: api, clock: () => now);
      final result = await checker.check(Uri.parse('https://chat.firma.pl'));
      expect(result.status, VersionSupportStatus.supported);
      expect(result.remainingDays, 189);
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
  });
}
