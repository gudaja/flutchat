import 'package:rc_core/rc_core.dart';
import 'package:test/test.dart';

/// Oczekiwane wartości policzył niezależnie Python (`hashlib.sha256`). Łańcuch to SHA-256
/// sklejonych skrótów wszystkich wejść, więc jedna stała sprawdza każdą długość.
void main() {
  /// Tekst ASCII o długości [n] bajtów.
  String ascii(int n) =>
      String.fromCharCodes([for (var i = 0; i < n; i++) 32 + (i * 7 + n) % 95]);

  /// Tekst z punktów kodowych na granicach długości UTF-8 (1–4 bajty, też U+0000 i
  /// U+10FFFF); dla k = 0…120 ma 0–300 bajtów.
  const cycle = [
    0x61, 0x17C, 0x20AC, 0x1F600, 0x0, 0x7F, //
    0x80, 0x7FF, 0x800, 0xFFFF, 0x10000, 0x10FFFF,
  ];
  String unicode(int k) => String.fromCharCodes([
    for (var i = 0; i < k; i++) cycle[(i * 5 + k) % cycle.length],
  ]);

  String chain(Iterable<String> inputs) =>
      sha256Hex(inputs.map(sha256Hex).join());

  test('każda długość 0–300 bajtów (ASCII)', () {
    expect(
      chain([for (var n = 0; n <= 300; n++) ascii(n)]),
      '1eafc2af5f4af9b24ddebeb557a96f8eac3259d160ac39fa2eda0d4b550543f7',
    );
  });

  test('granice bloku 64 bajtów', () {
    const expected = {
      0: 'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855',
      55: 'e1af2acbfdd5d6e19603c1dd98a7591ab89099ac32640351527adbeb9b1b3dc9',
      56: '033c3998b26d6a2041ce86a593699f3772cccb08061ede02eb6ebb8e7b8c0aa6',
      63: '68fea72e686881c6a3d3ce8c81f1cf9d3836df21fa8b16af0c076626ff25774d',
      64: 'aac1b010dc7329e4a035aec628be325087f64f4c3a53a994bd03e8aa901baa23',
      119: '3041b2b0d4c5cff18fcf0adf40e2adb034024f829546f4359c530b991d2d26b0',
      120: '9c45a3ab760467e09b5fb351df0b781811a8383ddffeb03c29e1944ce1725a61',
    };
    for (final MapEntry(key: n, value: hash) in expected.entries) {
      expect(sha256Hex(ascii(n)), hash, reason: 'długość $n');
    }
  });

  test('Unicode w UTF-8, 0–300 bajtów', () {
    expect(
      chain([for (var k = 0; k <= 120; k++) unicode(k)]),
      'e9168b52767df595832e46e09ed5c8c5c30a4018b2ab6452fc15d97ae33a1d10',
    );
    expect(
      sha256Hex('Zażółć gęślą jaźń 😀'),
      'aac27286111dfa23106f3633a1195772e0701169ff47ee91a471c634bdc42144',
    );
  });
}
