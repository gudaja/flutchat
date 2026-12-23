// Kopia test/login/totp.dart z aplikacji: pakiet nie może importować testów aplikacji.
// Kod TOTP (RFC 6238, HMAC-SHA1, 6 cyfr, okres 30 s) dla testów na żywym serwerze.
// Własna implementacja, bo aplikacja nie zależy od pakietu `crypto`.

/// Kod TOTP dla sekretu w base32 w chwili [time].
String totp(String base32Secret, DateTime time) =>
    totpForKey(base32Decode(base32Secret), time);

/// Kod TOTP dla surowego klucza w chwili [time].
String totpForKey(List<int> key, DateTime time) {
  final counter = time.millisecondsSinceEpoch ~/ 1000 ~/ 30;
  final message = [for (var i = 7; i >= 0; i--) (counter >> (8 * i)) & 0xff];
  final hash = hmacSha1(key, message);
  final offset = hash.last & 0x0f;
  final value =
      ((hash[offset] & 0x7f) << 24) |
      (hash[offset + 1] << 16) |
      (hash[offset + 2] << 8) |
      hash[offset + 3];
  return (value % 1000000).toString().padLeft(6, '0');
}

/// Base32 z RFC 4648 (wielkie litery, bez dopełnienia albo z `=`).
List<int> base32Decode(String text) {
  const alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567';
  final out = <int>[];
  var buffer = 0;
  var bits = 0;
  for (final char in text.toUpperCase().replaceAll('=', '').split('')) {
    final value = alphabet.indexOf(char);
    if (value < 0) throw FormatException('Znak spoza base32: $char');
    buffer = (buffer << 5) | value;
    bits += 5;
    if (bits >= 8) {
      bits -= 8;
      out.add((buffer >> bits) & 0xff);
    }
  }
  return out;
}

/// HMAC-SHA1 (RFC 2104).
List<int> hmacSha1(List<int> key, List<int> message) {
  const block = 64;
  final k = key.length > block ? sha1(key) : key;
  final padded = [...k, ...List.filled(block - k.length, 0)];
  final inner = sha1([for (final b in padded) b ^ 0x36, ...message]);
  return sha1([for (final b in padded) b ^ 0x5c, ...inner]);
}

/// SHA-1 (FIPS 180-4).
List<int> sha1(List<int> message) {
  const mask = 0xffffffff;
  int rotl(int x, int n) => ((x << n) | (x >> (32 - n))) & mask;
  final length = message.length * 8;
  final bytes = [...message, 0x80];
  while (bytes.length % 64 != 56) {
    bytes.add(0);
  }
  for (var i = 7; i >= 0; i--) {
    bytes.add((length >> (8 * i)) & 0xff);
  }
  final h = [0x67452301, 0xEFCDAB89, 0x98BADCFE, 0x10325476, 0xC3D2E1F0];
  for (var chunk = 0; chunk < bytes.length; chunk += 64) {
    final w = List.filled(80, 0);
    for (var i = 0; i < 16; i++) {
      final at = chunk + 4 * i;
      w[i] =
          (bytes[at] << 24) |
          (bytes[at + 1] << 16) |
          (bytes[at + 2] << 8) |
          bytes[at + 3];
    }
    for (var i = 16; i < 80; i++) {
      w[i] = rotl(w[i - 3] ^ w[i - 8] ^ w[i - 14] ^ w[i - 16], 1);
    }
    var [a, b, c, d, e] = h;
    for (var i = 0; i < 80; i++) {
      final (f, k) = switch (i ~/ 20) {
        0 => ((b & c) | (~b & d), 0x5A827999),
        1 => (b ^ c ^ d, 0x6ED9EBA1),
        2 => ((b & c) | (b & d) | (c & d), 0x8F1BBCDC),
        _ => (b ^ c ^ d, 0xCA62C1D6),
      };
      final next = (rotl(a, 5) + (f & mask) + e + k + w[i]) & mask;
      e = d;
      d = c;
      c = rotl(b, 30);
      b = a;
      a = next;
    }
    for (final (i, v) in [a, b, c, d, e].indexed) {
      h[i] = (h[i] + v) & mask;
    }
  }
  return [
    for (final v in h) ...[
      (v >> 24) & 0xff,
      (v >> 16) & 0xff,
      (v >> 8) & 0xff,
      v & 0xff,
    ],
  ];
}
