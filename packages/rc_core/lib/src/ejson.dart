import 'dart:convert';
import 'dart:typed_data';

/// Zamienia wartości EJSON z ramek DDP na typy Darta.
///
/// `{"$date": ms}` daje [DateTime] w UTC, `{"$binary": base64}` daje [Uint8List],
/// `{"$InfNaN": ±1|0}` daje nieskończoność albo NaN, a `{"$escape": {...}}` zwraca
/// zawartość bez dalszej zamiany. Pozostałe mapy i listy są przetwarzane rekurencyjnie.
Object? ejsonDecode(Object? value) => switch (value) {
  {r'$date': final num ms} when value.length == 1 =>
    DateTime.fromMillisecondsSinceEpoch(ms.toInt(), isUtc: true),
  {r'$binary': final String data} when value.length == 1 => _binary(data),
  {r'$InfNaN': final num sign} when value.length == 1 => switch (sign) {
    > 0 => double.infinity,
    < 0 => double.negativeInfinity,
    _ => double.nan,
  },
  {r'$escape': final Map<String, Object?> inner} when value.length == 1 => {
    for (final MapEntry(:key, value: item) in inner.entries)
      key: ejsonDecode(item),
  },
  final Map<String, Object?> map => {
    for (final MapEntry(:key, value: item) in map.entries)
      key: ejsonDecode(item),
  },
  final List<Object?> list => [for (final item in list) ejsonDecode(item)],
  _ => value,
};

/// Odwrotność [ejsonDecode] dla parametrów wysyłanych do serwera.
Object? ejsonEncode(Object? value) => switch (value) {
  final DateTime date => {r'$date': date.millisecondsSinceEpoch},
  final Uint8List bytes => {r'$binary': base64Encode(bytes)},
  final double number when number.isNaN => {r'$InfNaN': 0},
  final double number when number.isInfinite => {
    r'$InfNaN': number.isNegative ? -1 : 1,
  },
  final Map<String, Object?> map => {
    for (final MapEntry(:key, value: item) in map.entries)
      key: ejsonEncode(item),
  },
  final List<Object?> list => [for (final item in list) ejsonEncode(item)],
  _ => value,
};

Object _binary(String data) {
  try {
    return base64Decode(data);
  } on FormatException {
    return {r'$binary': data};
  }
}
