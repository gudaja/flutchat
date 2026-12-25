import 'package:rc_core/rc_core.dart';

/// Historia pokoju na serwerach sprzed 8.9, które nie mają `rooms.history`: metody
/// `loadHistory`, `loadNextMessages` i `loadSurroundingMessages` (usunięte w 9.0) wołane przez
/// `POST method.call/…`.
///
/// Wyniki mają kształt odpowiedzi `rooms.history`: `messages` od najnowszej i `cursor` ze
/// znacznikami czasu skrajnych wiadomości, null na końcu historii w danym kierunku.
class OldHistory {
  const OldHistory(this._call);

  /// Wywołuje metodę i zwraca jej wynik po zamianie EJSON na typy Darta.
  final Future<Object?> Function(String method, List<Object?> params) _call;

  /// Najnowsza strona albo wiadomości starsze niż [before] (ms).
  Future<Json> older(String rid, int count, {int? before}) async {
    // Jedna wiadomość więcej mówi, czy jest następna strona.
    final result = await _call('loadHistory', [
      rid,
      if (before == null) null else _date(before),
      count + 1,
      null,
      false,
    ]);
    if (result is! Json) {
      // Metoda zwraca `false`, gdy pokoju nie ma albo nie wolno go czytać.
      throw const RcForbiddenException('loadHistory: brak dostępu do pokoju');
    }
    final found = _newestFirst(_messages(result));
    final page = found.take(count).toList();
    return _page(
      page,
      hasNewer: before != null,
      hasOlder: found.length > count,
    );
  }

  /// Wiadomości nowsze niż [after] (ms). Metoda zawsze dodaje odpowiedzi z wątków, więc strona
  /// złożona z samych odpowiedzi nie kończy szukania.
  Future<Json> newer(String rid, int count, {required int after}) async {
    var from = after;
    while (true) {
      final result = await _call('loadNextMessages', [
        rid,
        _date(from),
        count + 1,
      ]);
      final found = _newestFirst(_messages(result)).reversed.toList();
      final more = found.length > count;
      final part = found.take(count).toList();
      final page = part.where(_onTimeline).toList().reversed.toList();
      if (page.isNotEmpty || !more) {
        return {
          'messages': page,
          'cursor': {
            // Koniec przejrzanej części, a nie ostatnia widoczna wiadomość.
            'next': more ? '${_ts(part.last)}' : null,
            'previous': page.isEmpty ? null : '${_ts(page.last)}',
          },
        };
      }
      // O 1 ms wcześniej: następna wiadomość może mieć ten sam czas co ostatnia.
      final last = _ts(part.last);
      from = last - 1 > from ? last - 1 : last;
    }
  }

  /// Wiadomości wokół [messageId]; pusta strona, gdy nie ma jej w pokoju [rid].
  Future<Json> around(String rid, int count, String messageId) async {
    final result = await _call('loadSurroundingMessages', [
      {'_id': messageId, 'rid': rid},
      // Przy mniejszej liczbie serwer pyta bazę z limitem 0, czyli bez limitu.
      if (count < 3) 3 else count,
      false,
    ]);
    final found = result is Json
        ? _newestFirst(_messages(result))
        : const <Json>[];
    if (found.isEmpty || found.first['rid'] != rid) {
      return _page(const [], hasNewer: false, hasOlder: false);
    }
    return _page(
      found,
      hasNewer: (result! as Json)['moreAfter'] == true,
      hasOlder: (result as Json)['moreBefore'] == true,
    );
  }

  static Json _page(
    List<Json> messages, {
    required bool hasNewer,
    required bool hasOlder,
  }) => {
    'messages': messages,
    'cursor': {
      'next': hasNewer && messages.isNotEmpty ? '${_ts(messages.first)}' : null,
      'previous': hasOlder && messages.isNotEmpty
          ? '${_ts(messages.last)}'
          : null,
    },
  };

  static DateTime _date(int ms) =>
      DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);

  static List<Json> _messages(Object? result) => [
    if (result case {'messages': final List<Object?> messages})
      for (final message in messages)
        if (message is Json) message,
  ];

  static List<Json> _newestFirst(List<Json> messages) => messages
    ..sort((a, b) {
      final byTime = _ts(b).compareTo(_ts(a));
      return byTime != 0 ? byTime : '${b['_id']}'.compareTo('${a['_id']}');
    });

  static int _ts(Json message) =>
      parseRcDate(message['ts'])?.millisecondsSinceEpoch ?? 0;

  /// Czy wiadomość widać na osi pokoju: nie jest odpowiedzią albo jest pokazana też na kanale.
  static bool _onTimeline(Json message) =>
      message['tmid'] == null || message['tshow'] == true;
}
