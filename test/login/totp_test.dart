import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'totp.dart';

String _hex(List<int> bytes) =>
    bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

void main() {
  test('SHA-1: wektory FIPS 180', () {
    expect(
      _hex(sha1(utf8.encode('abc'))),
      'a9993e364706816aba3e25717850c26c9cd0d89d',
    );
    expect(_hex(sha1(const [])), 'da39a3ee5e6b4b0d3255bfef95601890afd80709');
    expect(
      _hex(
        sha1(
          utf8.encode(
            'abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq',
          ),
        ),
      ),
      '84983e441c3bd26ebaae4aa1f95129e5e54670f1',
    );
  });

  test('HMAC-SHA1: wektor RFC 2202', () {
    expect(
      _hex(
        hmacSha1(
          utf8.encode('Jefe'),
          utf8.encode('what do ya want for nothing?'),
        ),
      ),
      'effcdf6ae5eb2fa2d27416d5f184df9c259a7c79',
    );
  });

  test('TOTP: wektory RFC 6238 (SHA-1, ostatnie 6 cyfr)', () {
    final key = utf8.encode('12345678901234567890');
    const expected = {
      59: '287082',
      1111111109: '081804',
      1111111111: '050471',
      1234567890: '005924',
      2000000000: '279037',
      20000000000: '353130',
    };
    for (final MapEntry(key: seconds, value: code) in expected.entries) {
      final time = DateTime.fromMillisecondsSinceEpoch(seconds * 1000);
      expect(totpForKey(key, time), code, reason: '$seconds');
    }
  });

  test('base32: sekret jak z serwera', () {
    expect(base32Decode('GEZDGNBVGY3TQOJQ'), utf8.encode('1234567890'));
    expect(
      totp(
        'GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ',
        DateTime.fromMillisecondsSinceEpoch(59000),
      ),
      '287082',
    );
  });
}
