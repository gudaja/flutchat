import 'dart:convert';
import 'dart:typed_data';

import 'package:rc_core/rc_core.dart';
import 'package:rc_e2ee/src/errors.dart';

/// Napis jako bajty Latin-1, jak `Binary.decode` klienta web (hasło, sól, JWK).
///
/// Znak powyżej 0xFF to [E2eFormatException]: klient web rzuca wtedy `RangeError`.
Uint8List latin1Bytes(String text) {
  final out = Uint8List(text.length);
  for (var i = 0; i < text.length; i++) {
    final code = text.codeUnitAt(i);
    if (code > 0xff) {
      throw const E2eFormatException('znak spoza Latin-1');
    }
    out[i] = code;
  }
  return out;
}

/// Bajty jako napis Latin-1 (`Binary.encode`).
String latin1Text(List<int> bytes) => String.fromCharCodes(bytes);

/// Czy napis da się zakodować jako Latin-1.
bool isLatin1(String text) => text.codeUnits.every((code) => code <= 0xff);

/// Base64 standardowy; zły format to [E2eFormatException].
Uint8List decodeBase64(String text) {
  try {
    return base64.decode(text);
  } on FormatException {
    throw const E2eFormatException('zły base64');
  }
}

/// Base64url bez dopełnienia (pola JWK); zły format to [E2eFormatException].
Uint8List decodeBase64Url(String text) {
  try {
    return base64Url.decode(base64Url.normalize(text));
  } on FormatException {
    throw const E2eFormatException('zły base64url');
  }
}

String encodeBase64Url(List<int> bytes) =>
    base64Url.encode(bytes).replaceAll('=', '');

/// Szyfrogram RSA (256 B) zawsze ma 344 znaki base64.
const _prefixedEncodedLength = 344;
const _prefixedDecodedLength = 256;

/// `PrefixedBase64` klienta web: dowolny prefiks (id klucza) i base64 z 256 B szyfrogramu RSA.
/// Dzieli się od końca, bo prefiks ma dowolną długość.
({String prefix, Uint8List data}) decodePrefixed(String input) {
  if (input.length < _prefixedEncodedLength) {
    throw const E2eFormatException('za krótki klucz w PrefixedBase64');
  }
  final cut = input.length - _prefixedEncodedLength;
  final data = decodeBase64(input.substring(cut));
  if (data.length != _prefixedDecodedLength) {
    throw const E2eFormatException('zła długość klucza w PrefixedBase64');
  }
  return (prefix: input.substring(0, cut), data: data);
}

String encodePrefixed(String prefix, List<int> data) {
  if (data.length != _prefixedDecodedLength) {
    throw const E2eFormatException('zła długość szyfrogramu RSA');
  }
  return prefix + base64.encode(data);
}

/// Rozłożona zaszyfrowana treść: id klucza, IV i szyfrogram (z tagiem przy GCM).
typedef DecodedContent = ({String kid, Uint8List iv, Uint8List ciphertext});

/// `decodeEncryptedContent` klienta web: v1 (`kid[12] + base64(iv[16] ‖ ct)`, także jako
/// sam napis w `msg`) albo v2 (osobne `kid`, `iv`, `ciphertext`).
DecodedContent decodeContent(E2eEncryptedContent content) =>
    switch (content.algorithm) {
      E2eEncryptedContent.v1 => decodeLegacyContent(content.ciphertext),
      E2eEncryptedContent.v2 => _decodeV2(content),
      _ => throw const E2eFormatException('nieznany algorytm treści'),
    };

DecodedContent decodeLegacyContent(String payload) {
  if (payload.length < 12) {
    throw const E2eFormatException('szyfrogram v1 bez id klucza');
  }
  final bytes = decodeBase64(payload.substring(12));
  if (bytes.length < 16) {
    throw const E2eFormatException('szyfrogram v1 bez IV');
  }
  return (
    kid: payload.substring(0, 12),
    iv: Uint8List.sublistView(bytes, 0, 16),
    ciphertext: Uint8List.sublistView(bytes, 16),
  );
}

DecodedContent _decodeV2(E2eEncryptedContent content) {
  final kid = content.kid;
  final iv = content.iv;
  if (kid == null || kid.isEmpty || iv == null || iv.isEmpty) {
    throw const E2eFormatException('treść v2 bez kid albo iv');
  }
  if (content.ciphertext.isEmpty) {
    throw const E2eFormatException('treść v2 bez szyfrogramu');
  }
  return (
    kid: kid,
    iv: decodeBase64(iv),
    ciphertext: decodeBase64(content.ciphertext),
  );
}

/// Obiekt JSON z napisu; cokolwiek innego to [E2eFormatException].
Json decodeJsonObject(String text) {
  final Object? value;
  try {
    value = jsonDecode(text);
  } on FormatException {
    throw const E2eFormatException('zły JSON');
  }
  if (value is! Json) throw const E2eFormatException('JSON nie jest obiektem');
  return value;
}

/// Tekst UTF-8; złe bajty to [E2eFormatException] (nie znak zastępczy).
String decodeUtf8(List<int> bytes) {
  try {
    return utf8.decode(bytes);
  } on FormatException {
    throw const E2eFormatException('zły UTF-8');
  }
}

/// JWK klucza symetrycznego w kolejności pól, jaką daje `JSON.stringify` z `exportKey` w
/// przeglądarce: `alg`, `ext`, `k`, `key_ops`, `kty`.
Json octJwk(String alg, List<int> key) => {
  'alg': alg,
  'ext': true,
  'k': encodeBase64Url(key),
  'key_ops': ['encrypt', 'decrypt'],
  'kty': 'oct',
};

/// UUID v4 z 16 losowych bajtów (`crypto.randomUUID`).
String formatUuidV4(List<int> random) {
  if (random.length != 16) throw ArgumentError.value(random.length, 'random');
  final b = Uint8List.fromList(random);
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  final hex = [for (final byte in b) byte.toRadixString(16).padLeft(2, '0')];
  return '${hex.sublist(0, 4).join()}-${hex.sublist(4, 6).join()}-'
      '${hex.sublist(6, 8).join()}-${hex.sublist(8, 10).join()}-'
      '${hex.sublist(10).join()}';
}

String hex(List<int> bytes) =>
    [for (final byte in bytes) byte.toRadixString(16).padLeft(2, '0')].join();
