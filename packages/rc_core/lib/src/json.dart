import 'package:json_annotation/json_annotation.dart';

/// Obiekt JSON.
typedef Json = Map<String, Object?>;

/// Czyta każdy format daty, jaki zwraca serwer, i zawsze daje czas UTC.
///
/// REST podaje ISO-8601, DDP `{"$date": ms}`, a pojedyncze endpointy liczbę albo napis z milisekundami.
DateTime? parseRcDate(Object? value) => switch (value) {
  null => null,
  final DateTime date => date.toUtc(),
  final num ms => DateTime.fromMillisecondsSinceEpoch(ms.toInt(), isUtc: true),
  final String text => switch (int.tryParse(text)) {
    final int ms => DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true),
    null => DateTime.tryParse(text)?.toUtc(),
  },
  {r'$date': final Object? inner} => parseRcDate(inner),
  _ => null,
};

/// [parseRcDate] dla pól modeli.
class RcDateConverter implements JsonConverter<DateTime, Object> {
  const RcDateConverter();

  @override
  DateTime fromJson(Object json) =>
      parseRcDate(json) ??
      (throw FormatException('Nieznany format daty', json));

  @override
  Object toJson(DateTime object) => object.toUtc().toIso8601String();
}

/// Obiekt JSON albo null, gdy wartość nie jest obiektem. Daty (DDP daje [DateTime]) zamienia
/// na napisy ISO-8601, żeby wartość dało się zapisać jako JSON.
Json? jsonObjectOrNull(Object? value) => switch (value) {
  final Map<String, Object?> map => {
    for (final MapEntry(:key, value: item) in map.entries)
      key: _plainJson(item),
  },
  _ => null,
};

/// Lista obiektów JSON (np. `oldRoomKeys`, `usersWaitingForE2EKeys`); inne elementy pomija.
List<Json> jsonObjectList(Object? value) => switch (value) {
  final List<Object?> list => [
    for (final item in list) ?jsonObjectOrNull(item),
  ],
  _ => const [],
};

Object? _plainJson(Object? value) => switch (value) {
  final DateTime date => date.toUtc().toIso8601String(),
  final Map<String, Object?> map => jsonObjectOrNull(map),
  final List<Object?> list => [for (final item in list) _plainJson(item)],
  null || String() || num() || bool() => value,
  _ => null,
};
