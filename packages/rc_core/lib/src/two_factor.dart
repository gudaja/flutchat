import 'dart:convert';

import 'package:rc_core/src/errors.dart';

/// Drugi składnik dla operacji zalogowanego użytkownika, której serwer zażądał przez
/// [RcTwoFactorRequiredException] (odpowiedź 400 `totp-required`).
///
/// Klient REST wysyła go nagłówkami `x-2fa-code` i `x-2fa-method`. Przeglądarka z innej domeny
/// tych nagłówków nie przepuści (CORS serwera, research/01 §0.7); wyjątki opisują metody, które
/// mają drogę przez ciało żądania.
///
/// [toString] nie pokazuje kodu: obiekt bywa w stanie cubitu i w logach testów.
final class TwoFactorCode {
  const TwoFactorCode(this.code, this.method);

  /// Kod z aplikacji uwierzytelniającej albo kod zapasowy (serwer przyjmuje oba jako `totp`).
  const TwoFactorCode.totp(String code) : this(code, TwoFactorMethod.totp);

  /// Kod wysłany e-mailem.
  const TwoFactorCode.email(String code) : this(code, TwoFactorMethod.email);

  /// Potwierdzenie hasłem: serwer porównuje SHA-256 hasła (hex), nigdy jawne hasło.
  factory TwoFactorCode.password(String password) =>
      TwoFactorCode(sha256Hex(password), TwoFactorMethod.password);

  /// Kod dla metody [method] z tekstu wpisanego przez użytkownika: dla hasła skrót SHA-256,
  /// dla pozostałych kod bez spacji.
  factory TwoFactorCode.forMethod(TwoFactorMethod method, String input) =>
      switch (method) {
        TwoFactorMethod.password => TwoFactorCode.password(input),
        _ => TwoFactorCode(input.replaceAll(RegExp(r'\s'), ''), method),
      };

  final String code;
  final TwoFactorMethod method;

  /// Nagłówki żądania z drugim składnikiem.
  Map<String, String> get headers => {
    'x-2fa-code': code,
    'x-2fa-method': method.name,
  };

  @override
  bool operator ==(Object other) =>
      other is TwoFactorCode && other.code == code && other.method == method;

  @override
  int get hashCode => Object.hash(code, method);

  @override
  String toString() => 'TwoFactorCode(${method.name}, ***)';
}

/// SHA-256 tekstu w UTF-8 jako 64 małe cyfry szesnastkowe (FIPS 180-4).
///
/// Własna implementacja, bo pakiety nie zależą od `crypto`. Służy tylko do potwierdzania
/// hasłem (serwer liczy to samo po swojej stronie), nie do przechowywania haseł.
String sha256Hex(String text) {
  final digest = _sha256(utf8.encode(text));
  final out = StringBuffer();
  for (final byte in digest) {
    out.write(byte.toRadixString(16).padLeft(2, '0'));
  }
  return out.toString();
}

const _k = [
  0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, //
  0x923f82a4, 0xab1c5ed5, 0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3,
  0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174, 0xe49b69c1, 0xefbe4786,
  0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
  0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147,
  0x06ca6351, 0x14292967, 0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13,
  0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85, 0xa2bfe8a1, 0xa81a664b,
  0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
  0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a,
  0x5b9cca4f, 0x682e6ff3, 0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208,
  0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
];

List<int> _sha256(List<int> message) {
  const mask = 0xffffffff;
  int rotr(int x, int n) => ((x >> n) | (x << (32 - n))) & mask;
  final bitLength = message.length * 8;
  final bytes = [...message, 0x80];
  while (bytes.length % 64 != 56) {
    bytes.add(0);
  }
  // Długość w bitach jako dwa słowa 32-bitowe: przesunięcia o 32 i więcej bitów nie działają
  // na web.
  final high = bitLength ~/ 0x100000000;
  final low = bitLength % 0x100000000;
  for (final word in [high, low]) {
    for (var shift = 24; shift >= 0; shift -= 8) {
      bytes.add((word >> shift) & 0xff);
    }
  }
  final h = [
    0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a, //
    0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19,
  ];
  final w = List<int>.filled(64, 0);
  for (var chunk = 0; chunk < bytes.length; chunk += 64) {
    for (var i = 0; i < 16; i++) {
      final at = chunk + 4 * i;
      w[i] =
          (bytes[at] << 24) |
          (bytes[at + 1] << 16) |
          (bytes[at + 2] << 8) |
          bytes[at + 3];
    }
    for (var i = 16; i < 64; i++) {
      final s0 = rotr(w[i - 15], 7) ^ rotr(w[i - 15], 18) ^ (w[i - 15] >> 3);
      final s1 = rotr(w[i - 2], 17) ^ rotr(w[i - 2], 19) ^ (w[i - 2] >> 10);
      w[i] = (w[i - 16] + s0 + w[i - 7] + s1) & mask;
    }
    var [a, b, c, d, e, f, g, hh] = h;
    for (var i = 0; i < 64; i++) {
      final s1 = rotr(e, 6) ^ rotr(e, 11) ^ rotr(e, 25);
      final ch = (e & f) ^ (~e & mask & g);
      final t1 = (hh + s1 + ch + _k[i] + w[i]) & mask;
      final s0 = rotr(a, 2) ^ rotr(a, 13) ^ rotr(a, 22);
      final maj = (a & b) ^ (a & c) ^ (b & c);
      final t2 = (s0 + maj) & mask;
      hh = g;
      g = f;
      f = e;
      e = (d + t1) & mask;
      d = c;
      c = b;
      b = a;
      a = (t1 + t2) & mask;
    }
    h[0] = (h[0] + a) & mask;
    h[1] = (h[1] + b) & mask;
    h[2] = (h[2] + c) & mask;
    h[3] = (h[3] + d) & mask;
    h[4] = (h[4] + e) & mask;
    h[5] = (h[5] + f) & mask;
    h[6] = (h[6] + g) & mask;
    h[7] = (h[7] + hh) & mask;
  }
  return [
    for (final word in h)
      for (var shift = 24; shift >= 0; shift -= 8) (word >> shift) & 0xff,
  ];
}
