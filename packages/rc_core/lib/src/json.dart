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
