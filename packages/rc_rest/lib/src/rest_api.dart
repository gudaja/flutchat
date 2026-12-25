import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_rest/src/http.dart';
import 'package:rc_rest/src/media.dart';
import 'package:rc_rest/src/old_history.dart';
import 'package:rc_rest/src/rate_limit.dart';
import 'package:rc_rest/src/urls.dart';

/// [RcRestApi] na dio dla jednej zalogowanej sesji.
///
/// Uwierzytelnia nagłówkami `X-User-Id` i `X-Auth-Token`. Tokenu nie ma w adresach ani w komunikatach błędów.
class DioRestApi
    implements
        RcRestApi,
        RcCommandsApi,
        RcUiKitApi,
        RcAppsApi,
        RcVideoConferenceApi,
        RcE2eApi,
        RcRoomModerationApi,
        RcStatusApi,
        RcOwnAccountApi,
        RcTeamsApi,
        RcRoomInviteApi,
        RcDraftsApi {
  /// [dio] pozwala podać własnego klienta (np. z atrapą adaptera w testach). Bez niego powstaje nowy.
  ///
  /// `onUnauthorized` wywołuje się przy każdym odrzuceniu tokenu poza [logout]; wyjątek i tak leci dalej.
  ///
  /// Po odpowiedzi 429 klient czeka i ponawia według [rateLimit] wszystkie operacje poza [logout]:
  /// odczyty i zapisy, których powtórzenie daje ten sam wynik. Serwer odrzuca żądanie limitem,
  /// zanim je wykona, a wysyłka wiadomości ma własne `_id`, więc powtórka nie tworzy kopii.
  DioRestApi(
    this.session, {
    Dio? dio,
    this._onUnauthorized,
    RateLimitPolicy rateLimit = const RateLimitPolicy(),
  }) : _http = RcHttp(dio ?? createDio(), rateLimit: rateLimit);

  @override
  final Session session;

  /// Przetwarza każdą wiadomość, którą zwraca ten klient (historia, zmiany, wątki, listy,
  /// wyszukiwanie, pojedyncza wiadomość, wynik wysyłki), np. odszyfrowuje E2EE. Ustawia go
  /// aplikacja po złożeniu konta; bez niego wiadomości wracają tak, jak przyszły.
  MessagesTransform? messageTransform;

  /// Przetwarza pliki z [roomFiles] (np. odszyfrowuje nazwy i klucze plików E2EE).
  RoomFilesTransform? fileTransform;

  Future<List<Message>> _out(List<Message> messages) async {
    final transform = messageTransform;
    if (transform == null || messages.isEmpty) return messages;
    return transform(messages);
  }

  Future<Message> _outOne(Message message) async =>
      (await _out([message])).single;

  final RcHttp _http;
  final void Function()? _onUnauthorized;

  /// Górny limit `count` na serwerze (`API_Upper_Count_Limit`).
  static const maxPageSize = 100;

  /// Ile id na jedno zapytanie `users.presence` (długość adresu).
  static const _presenceChunk = 100;

  Map<String, String> get _auth => {
    'X-User-Id': session.userId,
    'X-Auth-Token': session.authToken,
  };

  Future<Json> _get(
    String endpoint, [
    Map<String, String>? query,
    RcCancelToken? cancel,
  ]) => _call('GET', apiUri(session.baseUrl, endpoint, query), cancel: cancel);

  Future<Json> _post(String endpoint, Json body) =>
      _call('POST', apiUri(session.baseUrl, endpoint), body: body);

  Future<Json> _call(
    String method,
    Uri uri, {
    Json? body,
    TwoFactorCode? twoFactor,
    RcCancelToken? cancel,
  }) async {
    try {
      return await _http.call(
        method,
        uri,
        body: body,
        headers: {..._auth, ...?twoFactor?.headers},
        retry: true,
        cancelToken: dioCancelToken(cancel),
      );
    } on RcUnauthorizedException {
      _onUnauthorized?.call();
      rethrow;
    }
  }

  T _parse<T>(String endpoint, T Function() parse) =>
      parseResponse('${session.baseUrl.path}/api/v1/$endpoint', parse);

  @override
  Future<Me> me() async {
    final json = await _get('me');
    return _parse('me', () => Me.fromJson(json));
  }

  /// `POST logout` kończy tylko tę sesję (nie `users.logout`, które wylogowuje wszystkie urządzenia).
  /// Nieważny już token (401) też oznacza wylogowanie, więc nie jest błędem. Bez czekania po 429:
  /// aplikacja wylogowuje lokalnie także wtedy, gdy serwer nie przyjął żądania.
  @override
  Future<void> logout() async {
    try {
      await _http.call(
        'POST',
        apiUri(session.baseUrl, 'logout'),
        body: const {},
        headers: _auth,
      );
    } on RcUnauthorizedException {
      return;
    }
  }

  @override
  Future<Delta<Subscription>> subscriptions({DateTime? updatedSince}) async {
    final json = await _get('subscriptions.get', _since(updatedSince));
    return _parse(
      'subscriptions.get',
      () => _delta(json, Subscription.fromJson),
    );
  }

  @override
  Future<Delta<Room>> rooms({DateTime? updatedSince}) async {
    final json = await _get('rooms.get', _since(updatedSince));
    return _parse('rooms.get', () => _delta(json, Room.fromJson));
  }

  Map<String, String>? _since(DateTime? updatedSince) => updatedSince == null
      ? null
      : {'updatedSince': updatedSince.toUtc().toIso8601String()};

  Delta<T> _delta<T>(Json json, T Function(Json) fromJson) => (
    updated: _list(json['update']).map(fromJson).toList(),
    removedIds: _list(json['remove'])
        .map((item) => item['_id']! as String)
        .toList(),
  );

  @override
  Future<Room> room(String rid) async {
    final json = await _get('rooms.info', {'roomId': rid});
    return _parse('rooms.info', () => Room.fromJson(json['room']! as Json));
  }

  /// `rooms.history` bez odpowiedzi w wątkach (`showThreadMessages=false`).
  ///
  /// Serwer porównuje kursory ostro (`ts < previous`, `ts > next`), więc wiadomości o tym samym czasie
  /// co granica strony mogłyby zginąć. Dlatego `older` jest przesunięty o 1 ms w górę, a `newer` o 1 ms
  /// w dół: kolejna strona powtarza wiadomości z granicy (usuwa je zapis po `_id`). Gdy przesunięcie nie
  /// dałoby postępu (cała strona ma jeden czas), kursor zostaje bez przesunięcia. Null oznacza brak
  /// kolejnej strony w danym kierunku (serwer zwraca null, gdy strona nie jest pełna).
  @override
  Future<HistoryPage> history(
    String rid, {
    int count = 50,
    String? older,
    String? newer,
    String? aroundId,
  }) async {
    final cursors = [older, newer, aroundId].nonNulls.length;
    if (cursors > 1) {
      throw ArgumentError('Najwyżej jeden z: older, newer, aroundId');
    }
    final json = await _history(rid, _pageSize(count), older, newer, aroundId);
    final page = _parse('rooms.history', () {
      final cursor = json['cursor'] is Json
          ? json['cursor']! as Json
          : const <String, Object?>{};
      return (
        messages: _list(json['messages']).map(Message.fromJson).toList(),
        older: _shift(cursor['previous'], 1, from: older),
        newer: _shift(cursor['next'], -1, from: newer),
      );
    });
    return (
      messages: await _out(page.messages),
      older: page.older,
      newer: page.newer,
    );
  }

  /// Serwer sprzed 8.9 nie ma `rooms.history`; ustawione po udanym użyciu [OldHistory].
  bool _oldHistory = false;

  /// Odpowiedź `rooms.history` albo, na starszym serwerze, taka sama z [OldHistory].
  Future<Json> _history(
    String rid,
    int count,
    String? older,
    String? newer,
    String? aroundId,
  ) async {
    Future<Json> current() => _get('rooms.history', {
      'roomId': rid,
      'count': '$count',
      'showThreadMessages': 'false',
      'previous': ?older,
      'next': ?newer,
      'aroundId': ?aroundId,
    });
    Future<Json> old() {
      final history = OldHistory(_method);
      if (aroundId != null) return history.around(rid, count, aroundId);
      if (newer != null) {
        return history.newer(rid, count, after: int.parse(newer));
      }
      return history.older(
        rid,
        count,
        before: older == null ? null : int.parse(older),
      );
    }

    if (_oldHistory) {
      try {
        return await old();
      } on RcApiException catch (error) {
        // Serwer zaktualizowany w trakcie sesji: metod już nie ma.
        if (error.statusCode != 404) rethrow;
        _oldHistory = false;
      }
      return current();
    }
    try {
      return await current();
    } on RcApiException catch (error, stackTrace) {
      if (error.statusCode != 404) rethrow;
      // Nie ma zapytania (stary serwer) albo pokoju czy wiadomości (nowy, wtedy bez metod).
      final Json page;
      try {
        page = await old();
      } on RcApiException catch (missing) {
        if (missing.statusCode != 404) rethrow;
        Error.throwWithStackTrace(error, stackTrace);
      }
      _oldHistory = true;
      return page;
    }
  }

  /// Metoda DDP tylko do odczytu przez REST (`method.call`).
  Future<Object?> _method(String name, List<Object?> params) async {
    final json = await _call(
      'POST',
      serverUri(session.baseUrl, ['api', 'v1', 'method.call', name]),
      body: {
        'message': jsonEncode({
          'msg': 'method',
          'id': '1',
          'method': name,
          'params': ejsonEncode(params),
        }),
      },
    );
    return json['result'];
  }

  @override
  Future<MessageChangesPage> updatedMessages(
    String rid, {
    required String cursor,
    int count = 100,
  }) => _changes(rid, 'UPDATED', cursor, count);

  @override
  Future<MessageChangesPage> deletedMessages(
    String rid, {
    required String cursor,
    int count = 100,
  }) => _changes(rid, 'DELETED', cursor, count);

  /// `chat.syncMessages` z kursorem `next`. Serwer porównuje `$gt`, więc kursor wynikowy jest
  /// cofnięty o 1 ms: następna strona powtarza wiadomości z granicy (usuwa je zapis po `_id`).
  ///
  /// Dwa przypadki, w których kursor serwera 9.1.2 (`server/publications/messages.ts`) gubiłby
  /// zmiany. Wtedy reszta przychodzi z `lastUpdate`: serwer zwraca wszystkie zmiany i usunięcia
  /// nowsze niż ten czas, bez limitu. Wynik ma wtedy `next` równe null.
  /// - Cała strona zmian ma jeden `_updatedAt` (masowa zmiana, np. nazwy użytkownika): grupa może
  ///   być większa niż strona, a przez `$gt` nie da się przejść jej po kawałku.
  /// - Pełna strona usunięć: serwer sortuje je po `_updatedAt` wiadomości, a kursor bierze
  ///   z `_deletedAt`, więc usunięcia w innej kolejności niż zmiany wypadałyby między stronami.
  Future<MessageChangesPage> _changes(
    String rid,
    String type,
    String cursor,
    int count,
  ) async {
    final json = await _get('chat.syncMessages', {
      'roomId': rid,
      'type': type,
      'next': cursor,
      'count': '${_pageSize(count)}',
    });
    final page = _parse('chat.syncMessages', () {
      final result = json['result']! as Json;
      final cursors = result['cursor'] is Json
          ? result['cursor']! as Json
          : const <String, Object?>{};
      return (changes: _syncResult(result), next: _cursorMs(cursors['next']));
    });
    var (:changes, :next) = page;
    if (next != null && type == 'DELETED') {
      final all = await _changesAfter(rid, int.parse(cursor));
      (changes, next) = ((updated: const [], deleted: all.deleted), null);
    } else if (next != null &&
        changes.updated.firstOrNull?.updatedAt?.millisecondsSinceEpoch ==
            next) {
      final all = await _changesAfter(rid, next - 1);
      (changes, next) = ((updated: all.updated, deleted: const []), null);
    } else if (next != null) {
      next -= 1;
    }
    return (
      updated: await _out(changes.updated),
      deleted: changes.deleted,
      next: next?.toString(),
    );
  }

  /// `chat.syncMessages` z `lastUpdate`: wszystkie zmiany i usunięcia pokoju nowsze niż [afterMs],
  /// rosnąco po czasie zmiany albo usunięcia.
  Future<
    ({List<Message> updated, List<({String id, DateTime deletedAt})> deleted})
  >
  _changesAfter(String rid, int afterMs) async {
    final json = await _get('chat.syncMessages', {
      'roomId': rid,
      'lastUpdate': DateTime.fromMillisecondsSinceEpoch(
        afterMs,
        isUtc: true,
      ).toIso8601String(),
    });
    final changes = _parse(
      'chat.syncMessages',
      () => _syncResult(json['result']! as Json),
    );
    int updatedMs(Message m) => (m.updatedAt ?? m.ts).millisecondsSinceEpoch;
    return (
      updated: changes.updated
        ..sort((a, b) => updatedMs(a).compareTo(updatedMs(b))),
      deleted: changes.deleted
        ..sort((a, b) => a.deletedAt.compareTo(b.deletedAt)),
    );
  }

  ({List<Message> updated, List<({String id, DateTime deletedAt})> deleted})
  _syncResult(Json result) => (
    updated: _list(result['updated']).map(Message.fromJson).toList(),
    deleted: _list(result['deleted'])
        .map(
          (item) => (
            id: item['_id']! as String,
            deletedAt: const RcDateConverter().fromJson(item['_deletedAt']!),
          ),
        )
        .toList(),
  );

  static int? _cursorMs(Object? serverCursor) => switch (serverCursor) {
    final String text => int.tryParse(text),
    final num n => n.toInt(),
    _ => null,
  };

  int _pageSize(int count) => count.clamp(1, maxPageSize);

  /// Przesuwa kursor serwera o [delta] ms. Bez przesunięcia, gdy wynik nie ruszyłby się względem
  /// kursora żądania [from] (inaczej pętla stronicowania stanęłaby w miejscu).
  static String? _shift(Object? serverCursor, int delta, {String? from}) {
    final value = _cursorMs(serverCursor);
    if (value == null) return null;
    final shifted = value + delta;
    final previous = from == null ? null : int.tryParse(from);
    if (previous != null &&
        (delta > 0 ? shifted >= previous : shifted <= previous)) {
      return '$value';
    }
    return '$shifted';
  }

  @override
  Future<Message?> message(String id) async {
    try {
      final json = await _get('chat.getMessage', {'msgId': id});
      return await _outOne(
        _parse<Message>(
          'chat.getMessage',
          () => Message.fromJson(json['message']! as Json),
        ),
      );
    } on RcApiException catch (e) {
      // Brak wiadomości: 400 z samym `{"success":false}`.
      if (e.statusCode == 400 && e.code == null) return null;
      rethrow;
    }
  }

  /// Wysyłka z id nadanym przez klienta. Po błędzie sieci albo odmowie (serwer odrzuca istniejące `_id`
  /// komunikatem bez kodu) sprawdza `chat.getMessage`: zwraca zapisaną wiadomość tylko, gdy jest nasza
  /// i z tego samego pokoju. W przeciwnym razie rzuca pierwotny błąd.
  @override
  Future<Message> sendMessage({
    required String id,
    required String rid,
    required String text,
    String? threadId,
    bool showInChannel = false,
  }) async {
    try {
      final json = await _post('chat.sendMessage', {
        'message': {
          '_id': id,
          'rid': rid,
          'msg': text,
          'tmid': ?threadId,
          if (threadId != null && showInChannel) 'tshow': true,
        },
      });
      return await _outOne(
        _parse<Message>(
          'chat.sendMessage',
          () => Message.fromJson(json['message']! as Json),
        ),
      );
    } on RcException catch (error) {
      final mayExist =
          error is RcNetworkException ||
          (error is RcApiException && error.code == null);
      if (!mayExist) rethrow;
      final Message? saved;
      try {
        saved = await message(id);
      } on RcException {
        throw error;
      }
      if (saved != null &&
          saved.rid == rid &&
          saved.author.id == session.userId) {
        return saved;
      }
      rethrow;
    }
  }

  @override
  Future<Message> updateMessage({
    required String rid,
    required String id,
    required String text,
  }) async {
    final json = await _post('chat.update', {
      'roomId': rid,
      'msgId': id,
      'text': text,
    });
    return _outOne(
      _parse('chat.update', () => Message.fromJson(json['message']! as Json)),
    );
  }

  @override
  Future<void> deleteMessage({required String rid, required String id}) =>
      _post('chat.delete', {'roomId': rid, 'msgId': id});

  @override
  Future<void> react({
    required String id,
    required String emoji,
    required bool add,
  }) => _post('chat.react', {
    'messageId': id,
    'emoji': emoji,
    'shouldReact': add,
  });

  @override
  Future<void> markRead(String rid, {bool includeThreads = false}) => _post(
    'subscriptions.read',
    {'rid': rid, if (includeThreads) 'readThreads': true},
  );

  @override
  Future<void> markUnread(String rid) =>
      _post('subscriptions.unread', {'roomId': rid});

  @override
  Future<void> setFavorite(String rid, {required bool favorite}) =>
      _post('rooms.favorite', {'roomId': rid, 'favorite': favorite});

  @override
  Future<void> hideRoom(String rid) => _post('rooms.hide', {'roomId': rid});

  @override
  Future<void> saveDraft(String rid, String draft, {String? threadId}) =>
      _post('rooms.saveDraft', {'rid': rid, 'draft': draft, 'tmid': ?threadId});

  /// `im.create`: jedna osoba przez `username`, grupa przez `usernames` (napis po przecinku).
  /// Serwer zwraca istniejącą rozmowę, jeśli już jest.
  @override
  Future<Room> createDirectMessage(List<String> usernames) async {
    if (usernames.isEmpty) {
      throw ArgumentError.value(usernames, 'usernames', 'Pusta lista');
    }
    final json = await _post(
      'im.create',
      usernames.length == 1
          ? {'username': usernames.single}
          : {'usernames': usernames.join(',')},
    );
    return _parse('im.create', () => Room.fromJson(json['room']! as Json));
  }

  @override
  Future<({List<UserRef> users, List<Room> rooms})> spotlight(
    String query, {
    RcCancelToken? cancel,
  }) async {
    final json = await _get('spotlight', {'query': query}, cancel);
    return _parse(
      'spotlight',
      () => (
        users: _list(json['users']).map(UserRef.fromJson).toList(),
        rooms: _list(json['rooms']).map(Room.fromJson).toList(),
      ),
    );
  }

  @override
  Future<Map<String, Set<String>>> permissions() async {
    final json = await _get('permissions.listAll');
    return _parse('permissions.listAll', () {
      return {
        for (final item in _list(json['update']))
          item['_id']! as String: {
            for (final role in item['roles'] as List<Object?>? ?? const [])
              role! as String,
          },
      };
    });
  }

  /// `licenses.info` działa dla każdego zalogowanego (bez uprawnień administratora serwer
  /// pomija limity i treść licencji, ale podaje moduły i `hasValidLicense`). Bez logowania
  /// nie ma publicznego odpowiednika.
  @override
  Future<ServerLicense> license() async {
    try {
      final json = await _get('licenses.info');
      return _parse<ServerLicense>('licenses.info', () {
        final license = json['license']! as Json;
        final valid = license['hasValidLicense'];
        return ServerLicense(
          status: switch (valid) {
            true => LicenseStatus.licensed,
            false => LicenseStatus.community,
            _ => LicenseStatus.unknown,
          },
          modules: {
            for (final module
                in license['activeModules'] as List<Object?>? ?? const [])
              if (module is String) module,
          },
          trial: license['trial'] == true,
        );
      });
    } on RcException {
      return ServerLicense.unknown;
    }
  }

  /// Użytkownicy, których serwer nie zwrócił, są offline.
  @override
  Future<Map<String, UserPresence>> presence(Set<String> userIds) async {
    final result = {for (final id in userIds) id: UserPresence.offline};
    final ids = userIds.toList();
    for (var i = 0; i < ids.length; i += _presenceChunk) {
      final chunk = ids.sublist(i, (i + _presenceChunk).clamp(0, ids.length));
      final json = await _get('users.presence', {'ids': chunk.join(',')});
      _parse('users.presence', () {
        for (final user in _list(json['users'])) {
          final id = user['_id']! as String;
          if (result.containsKey(id)) result[id] = _presence(user['status']);
        }
      });
    }
    return result;
  }

  static UserPresence _presence(Object? status) => switch (status) {
    'online' => UserPresence.online,
    'away' => UserPresence.away,
    'busy' => UserPresence.busy,
    _ => UserPresence.offline,
  };

  /// [text] null zostawia dotychczasowy opis statusu.
  @override
  Future<void> setStatus(UserPresence status, {String? text}) =>
      _post('users.setStatus', {'status': status.name, 'message': ?text});

  @override
  Future<void> setPreferences(Json preferences) =>
      _post('users.setPreferences', {'data': preferences});

  // --- Pliki i emoji (f3-pliki) ---

  /// `rooms.media/<rid>`: multipart z polem `file`. Typ pliku jak na serwerze
  /// ([effectiveMimeType]). Po 429 wysyła od nowa (serwer odrzuca limitem przed przyjęciem pliku).
  @override
  Future<UploadedFile> uploadMedia(
    String rid, {
    required String fileName,
    required int length,
    required Stream<List<int>> Function() read,
    String? mimeType,
    void Function(int sent, int total)? onProgress,
    RcCancelToken? cancel,
  }) async {
    final endpoint = 'rooms.media/$rid';
    final uri = serverUri(session.baseUrl, ['api', 'v1', 'rooms.media', rid]);
    final type = DioMediaType.parse(effectiveMimeType(fileName, mimeType));
    final RawResponse response;
    try {
      response = await _http.send(
        'POST',
        uri,
        data: () => FormData()
          ..files.add(
            MapEntry(
              'file',
              MultipartFile.fromStream(
                read,
                length,
                filename: fileName,
                contentType: type,
              ),
            ),
          ),
        headers: _auth,
        retry: true,
        cancelToken: dioCancelToken(cancel),
        onSendProgress: onProgress,
      );
    } on RcRateLimitedException {
      // Przerwane czekanie na limit też jest przerwaniem.
      if (cancel?.isCancelled ?? false) {
        throw RcCancelledException('POST ${uri.path}: przerwano');
      }
      rethrow;
    }
    final Json json;
    try {
      json = _http.checked('POST', uri, response);
    } on RcUnauthorizedException {
      _onUnauthorized?.call();
      rethrow;
    }
    return _parse(endpoint, () {
      final file = json['file']! as Json;
      return UploadedFile(
        id: file['_id']! as String,
        url: file['url']! as String,
        serverTime: parseHttpDate(response.headers.value('date')),
      );
    });
  }

  /// `rooms.mediaConfirm/<rid>/<fileId>`. Bez czekania i ponawiania po błędzie sieci: powtórka
  /// tworzy drugą wiadomość (patrz [RcRestApi.confirmMedia]). Po 429 ponawia, bo serwer odrzuca
  /// limitem, zanim cokolwiek zrobi.
  @override
  Future<Message> confirmMedia(
    String rid,
    String fileId, {
    String? text,
    String? description,
    String? threadId,
    String? fileName,
  }) async {
    final endpoint = 'rooms.mediaConfirm/$rid/$fileId';
    final json = await _call(
      'POST',
      serverUri(session.baseUrl, [
        'api',
        'v1',
        'rooms.mediaConfirm',
        rid,
        fileId,
      ]),
      body: {
        'msg': ?text,
        'description': ?description,
        'tmid': ?threadId,
        'fileName': ?fileName,
      },
    );
    return _outOne(
      _parse(endpoint, () => Message.fromJson(json['message']! as Json)),
    );
  }

  /// `emoji-custom.list`. Serwer porównuje `updatedSince` ostro (`$gt`), a `remove` to kosz
  /// (usunięte po tym czasie). `latest` to największy `_updatedAt`/`_deletedAt` z odpowiedzi.
  @override
  Future<CustomEmojiChanges> customEmojis({DateTime? updatedSince}) async {
    final json = await _get('emoji-custom.list', _since(updatedSince));
    return _parse('emoji-custom.list', () {
      final emojis = json['emojis']! as Json;
      DateTime? latest;
      void seen(Object? value) {
        final date = parseRcDate(value);
        if (date != null && (latest == null || date.isAfter(latest!))) {
          latest = date;
        }
      }

      final updated = <CustomEmoji>[];
      for (final item in _list(emojis['update'])) {
        seen(item['_updatedAt']);
        final emoji = CustomEmoji.fromJson(item);
        if (emoji != null) updated.add(emoji);
      }
      final removed = <String>[];
      for (final item in _list(emojis['remove'])) {
        seen(item['_deletedAt']);
        seen(item['_updatedAt']);
        if (item['_id'] case final String id) removed.add(id);
      }
      return (updated: updated, removedIds: removed, latest: latest);
    });
  }

  /// Zamyka klienta HTTP.
  void close() => _http.close();

  // --- Wątki, dyskusje i operacje na wiadomościach (zadanie f3-watki) ---------------------

  /// Strona z przesunięciem: `count` przycięty jak na serwerze, `offset` nie mniejszy od zera.
  Map<String, String> _page(int count, int offset) => {
    'count': '${_pageSize(count)}',
    'offset': '${offset < 0 ? 0 : offset}',
  };

  Future<MessagePage> _messagePage(
    String endpoint,
    Json json, {
    String key = 'messages',
    bool withTotal = true,
  }) async {
    final page = _parse(
      endpoint,
      () => (
        messages: _list(json[key]).map(Message.fromJson).toList(),
        total: withTotal ? (json['total'] as num?)?.toInt() : null,
      ),
    );
    return (messages: await _out(page.messages), total: page.total);
  }

  /// Serwer sortuje rosnąco po `ts`; od najnowszej przez `sort={"ts":-1}`.
  @override
  Future<MessagePage> threadMessages(
    String threadId, {
    int count = 50,
    int offset = 0,
    bool newestFirst = true,
  }) async {
    final json = await _get('chat.getThreadMessages', {
      'tmid': threadId,
      ..._page(count, offset),
      'sort': newestFirst ? '{"ts":-1}' : '{"ts":1}',
    });
    return _messagePage('chat.getThreadMessages', json);
  }

  /// Usunięte są wybierane po czasie usunięcia, więc odpowiedź zmieniona dawno, a usunięta
  /// po [since], też tu jest.
  @override
  Future<ThreadChanges> threadChanges(
    String threadId, {
    required DateTime since,
  }) async {
    final json = await _get('chat.syncThreadMessages', {
      'tmid': threadId,
      'updatedSince': since.toUtc().toIso8601String(),
    });
    final changes = _parse('chat.syncThreadMessages', () {
      final messages = json['messages']! as Json;
      return (
        updated: _list(messages['update']).map(Message.fromJson).toList(),
        removed: _list(messages['remove'])
            .map(
              (item) => (
                id: item['_id']! as String,
                deletedAt: item['_deletedAt'] == null
                    ? null
                    : const RcDateConverter().fromJson(item['_deletedAt']!),
              ),
            )
            .toList(),
      );
    });
    return (updated: await _out(changes.updated), removed: changes.removed);
  }

  /// Wszystkie wątki to brak parametru `type` (serwer odrzuca `type=all`).
  @override
  Future<MessagePage> threads(
    String rid, {
    ThreadFilter filter = ThreadFilter.all,
    String? text,
    int count = 25,
    int offset = 0,
  }) async {
    final json = await _get('chat.getThreadsList', {
      'rid': rid,
      ..._page(count, offset),
      if (filter != ThreadFilter.all) 'type': filter.name,
      if (text != null && text.trim().isNotEmpty) 'text': text.trim(),
    });
    return _messagePage('chat.getThreadsList', json, key: 'threads');
  }

  @override
  Future<void> readThread(String threadId) =>
      _post('chat.readThread', {'tmid': threadId});

  @override
  Future<void> followThread(String threadId, {required bool follow}) => _post(
    follow ? 'chat.followMessage' : 'chat.unfollowMessage',
    {'mid': threadId},
  );

  @override
  Future<void> pinMessage(String messageId, {required bool pinned}) => _post(
    pinned ? 'chat.pinMessage' : 'chat.unPinMessage',
    {'messageId': messageId},
  );

  @override
  Future<void> starMessage(String messageId, {required bool starred}) => _post(
    starred ? 'chat.starMessage' : 'chat.unStarMessage',
    {'messageId': messageId},
  );

  @override
  Future<void> markUnreadFrom(String messageId) =>
      _post('subscriptions.unread', {
        'firstUnreadMessage': {'_id': messageId},
      });

  @override
  Future<void> reportMessage(String messageId, String description) => _post(
    'chat.reportMessage',
    {'messageId': messageId, 'description': description},
  );

  Future<MessagePage> _roomList(
    String endpoint,
    String rid,
    int count,
    int offset,
  ) async {
    final json = await _get(endpoint, {'roomId': rid, ..._page(count, offset)});
    return _messagePage(endpoint, json);
  }

  @override
  Future<MessagePage> pinnedMessages(
    String rid, {
    int count = 25,
    int offset = 0,
  }) => _roomList('chat.getPinnedMessages', rid, count, offset);

  @override
  Future<MessagePage> starredMessages(
    String rid, {
    int count = 25,
    int offset = 0,
  }) => _roomList('chat.getStarredMessages', rid, count, offset);

  @override
  Future<MessagePage> mentionedMessages(
    String rid, {
    int count = 25,
    int offset = 0,
  }) => _roomList('chat.getMentionedMessages', rid, count, offset);

  @override
  Future<MessagePage> searchMessages(
    String rid,
    String text, {
    int count = 25,
    int offset = 0,
  }) async {
    final json = await _get('chat.search', {
      'roomId': rid,
      'searchText': text,
      ..._page(count, offset),
    });
    return _messagePage('chat.search', json, withTotal: false);
  }

  @override
  Future<Room> createDiscussion({
    required String parentRid,
    required String name,
    String? parentMessageId,
    String? reply,
    List<String> users = const [],
  }) async {
    final json = await _post('rooms.createDiscussion', {
      'prid': parentRid,
      't_name': name,
      'pmid': ?parentMessageId,
      if (reply != null && reply.isNotEmpty) 'reply': reply,
      if (users.isNotEmpty) 'users': users,
    });
    return _parse(
      'rooms.createDiscussion',
      () => Room.fromJson(json['discussion']! as Json),
    );
  }

  @override
  Future<DiscussionPage> discussions(
    String rid, {
    int count = 25,
    int offset = 0,
  }) async {
    final json = await _get('rooms.getDiscussions', {
      'roomId': rid,
      ..._page(count, offset),
    });
    return _parse('rooms.getDiscussions', () {
      final rooms = _list(json['discussions']).map(Room.fromJson).toList();
      return (
        discussions: rooms,
        total: (json['total'] as num?)?.toInt() ?? offset + rooms.length,
      );
    });
  }

  // --- Pokoje, członkowie i preferencje (zadanie f4-pokoje) -------------------------------

  /// Przedrostek endpointów zależnych od typu pokoju.
  static String _typePrefix(RoomType type, String operation) => switch (type) {
    RoomType.channel => 'channels',
    RoomType.privateGroup => 'groups',
    RoomType.direct => 'im',
    _ => throw ArgumentError.value(
      type,
      'type',
      '$operation: nieobsługiwany typ',
    ),
  };

  /// Tylko kanał albo grupa: rozmowa bezpośrednia nie ma ról ani zaproszeń.
  static String _groupPrefix(RoomType type, String operation) =>
      type == RoomType.direct
      ? throw ArgumentError.value(
          type,
          'type',
          '$operation: rozmowa bezpośrednia',
        )
      : _typePrefix(type, operation);

  @override
  Future<void> openRoom(String rid) => _post('rooms.open', {'roomId': rid});

  @override
  Future<void> leaveRoom(String rid) => _post('rooms.leave', {'roomId': rid});

  @override
  Future<void> joinRoom(String rid, {String? joinCode}) => _post('rooms.join', {
    'roomId': rid,
    if (joinCode != null && joinCode.isNotEmpty) 'joinCode': joinCode,
  });

  /// Temat, broadcast i szyfrowanie idą w `extraData` (serwer: `createRoom`). Grupa dostaje
  /// `encrypted` zawsze: przy `E2E_Enabled_Default_PrivateRooms` serwer szyfruje grupę bez
  /// tego pola, a przy `E2E_Force_Encryption_For_Private_Rooms` odrzuca jawne false
  /// (`error-encrypted-private-rooms-enforced`) zamiast utworzyć inną grupę niż w formularzu.
  @override
  Future<Room> createRoom(CreateRoomRequest request) async {
    if (request.team) return _createTeam(request);
    final endpoint = request.private ? 'groups.create' : 'channels.create';
    final topic = request.topic?.trim();
    final json = await _post(endpoint, {
      'name': request.name,
      if (request.members.isNotEmpty) 'members': request.members,
      'readOnly': request.readOnly || request.broadcast,
      'extraData': {
        if (request.broadcast) 'broadcast': true,
        if (request.private) 'encrypted': request.encrypted,
        if (topic != null && topic.isNotEmpty) 'topic': topic,
        'teamId': ?request.teamId,
      },
    });
    return _parse(
      endpoint,
      () => Room.fromJson(json[request.private ? 'group' : 'channel']! as Json),
    );
  }

  @override
  Future<bool> roomNameExists(String name) async {
    final json = await _get('rooms.nameExists', {'roomName': name});
    return _parse('rooms.nameExists', () => json['exists']! as bool);
  }

  @override
  Future<Subscription?> subscription(String rid) async {
    final json = await _get('subscriptions.getOne', {'roomId': rid});
    return _parse(
      'subscriptions.getOne',
      () => switch (json['subscription']) {
        final Json sub => Subscription.fromJson(sub),
        _ => null,
      },
    );
  }

  @override
  Future<void> saveRoomSettings(String rid, RoomSettingsChange change) async {
    if (change.isEmpty) return;
    await _post('rooms.saveRoomSettings', {'rid': rid, ...change.toJson()});
  }

  /// `count` przycięty do 1…100 jak na serwerze. `rooms.membersOrderedByRole` odrzuca
  /// rozmowy bezpośrednie (`error-room-type-not-supported`), stąd `im.members`.
  @override
  Future<MemberPage> roomMembers(
    String rid,
    RoomType type, {
    String filter = '',
    List<String> statuses = const [],
    int offset = 0,
    int count = 50,
  }) async {
    final endpoint = type == RoomType.direct
        ? 'im.members'
        : 'rooms.membersOrderedByRole';
    final query = [
      'roomId=${Uri.encodeQueryComponent(rid)}',
      for (final MapEntry(:key, :value) in _page(count, offset).entries)
        '$key=$value',
      if (filter.trim().isNotEmpty)
        'filter=${Uri.encodeQueryComponent(filter.trim())}',
      for (final status in statuses)
        'status%5B%5D=${Uri.encodeQueryComponent(status)}',
    ].join('&');
    // `status[]` powtarza klucz, czego mapa parametrów nie wyrazi.
    final uri = apiUri(session.baseUrl, endpoint).replace(query: query);
    final json = await _call('GET', uri);
    return _parse(endpoint, () {
      final members = _list(json['members']).map(RoomMember.fromJson).toList();
      return (
        members: members,
        total: (json['total'] as num?)?.toInt() ?? offset + members.length,
      );
    });
  }

  @override
  Future<void> setRoomRole(
    String rid,
    RoomType type,
    String userId,
    RoomRole role, {
    required bool granted,
  }) {
    final prefix = _groupPrefix(type, 'setRoomRole');
    final name = switch (role) {
      RoomRole.owner => 'Owner',
      RoomRole.moderator => 'Moderator',
      RoomRole.leader => 'Leader',
    };
    return _post('$prefix.${granted ? 'add' : 'remove'}$name', {
      'roomId': rid,
      'userId': userId,
    });
  }

  @override
  Future<void> inviteToRoom(String rid, RoomType type, String userId) => _post(
    '${_groupPrefix(type, 'inviteToRoom')}.invite',
    {'roomId': rid, 'userId': userId},
  );

  @override
  Future<void> kickFromRoom(String rid, RoomType type, String userId) => _post(
    '${_groupPrefix(type, 'kickFromRoom')}.kick',
    {'roomId': rid, 'userId': userId},
  );

  @override
  Future<FilePage> roomFiles(
    String rid,
    RoomType type, {
    String? typeGroup,
    String? name,
    int offset = 0,
    int count = 50,
  }) async {
    final endpoint = '${_typePrefix(type, 'roomFiles')}.files';
    final json = await _get(endpoint, {
      'roomId': rid,
      ..._page(count, offset),
      'sort': '{"uploadedAt":-1}',
      'typeGroup': ?typeGroup,
      if (name != null && name.trim().isNotEmpty) 'name': name.trim(),
    });
    final page = _parse(endpoint, () {
      final files = _list(json['files']).map(RoomFile.fromJson).toList();
      return (
        files: files,
        total: (json['total'] as num?)?.toInt() ?? offset + files.length,
      );
    });
    final transform = fileTransform;
    if (transform == null || !page.files.any((f) => f.e2eContent != null)) {
      return page;
    }
    return (files: await transform(rid, page.files), total: page.total);
  }

  @override
  Future<void> saveRoomNotifications(
    String rid,
    RoomNotificationSettings settings,
  ) => _post('rooms.saveNotification', {
    'roomId': rid,
    'notifications': settings.toJson(),
  });

  // --- Profil, 2FA, katalog i zaproszenia (zadanie f5-profil) ------------------------------
  //
  // Treść w rozszerzeniu na końcu pliku.

  @override
  Future<UserProfile> profile() => _profile();

  @override
  Future<UserProfile> updateProfile(
    ProfileChange change, {
    TwoFactorCode? twoFactor,
  }) => _updateProfile(change, twoFactor);

  @override
  Future<bool> usernameAvailable(String username) =>
      _usernameAvailable(username);

  @override
  Future<void> setAvatarFromFile({
    required String fileName,
    required int length,
    required Stream<List<int>> Function() read,
    String? mimeType,
    void Function(int sent, int total)? onProgress,
    RcCancelToken? cancel,
  }) => _setAvatarFromFile(
    fileName: fileName,
    length: length,
    read: read,
    mimeType: mimeType,
    onProgress: onProgress,
    cancel: cancel,
  );

  @override
  Future<void> setAvatarFromUrl(Uri url) =>
      _post('users.setAvatar', {'avatarUrl': url.toString()});

  /// Serwer wymaga wskazania użytkownika także przy własnym awatarze.
  @override
  Future<void> resetAvatar() =>
      _post('users.resetAvatar', {'userId': session.userId});

  @override
  Future<TotpSetup> enableTotp({TwoFactorCode? twoFactor}) =>
      _enableTotp(twoFactor);

  @override
  Future<List<String>> verifyTotp(String code, {TwoFactorCode? twoFactor}) =>
      _codes('users.validateTotp', code, twoFactor);

  @override
  Future<bool> disableTotp(String code) async {
    final json = await _post('users.disableTotp', {'code': code});
    return _parse('users.disableTotp', () => json['disabled']! as bool);
  }

  @override
  Future<List<String>> regenerateBackupCodes(String code) =>
      _codes('users.regenerateTotpCodes', code);

  @override
  Future<int> backupCodesRemaining() async {
    final json = await _get('users.totpCodesRemaining');
    return _parse(
      'users.totpCodesRemaining',
      () => (json['remaining']! as num).toInt(),
    );
  }

  @override
  Future<void> enableEmailTwoFactor() =>
      _post('users.2fa.enableEmail', const {});

  @override
  Future<void> disableEmailTwoFactor({TwoFactorCode? twoFactor}) => _call(
    'POST',
    apiUri(session.baseUrl, 'users.2fa.disableEmail'),
    body: const {},
    twoFactor: twoFactor,
  );

  @override
  Future<DirectoryPage> directory(
    DirectoryType type, {
    String text = '',
    DirectorySort sort = DirectorySort.byName,
    int offset = 0,
    int count = 25,
  }) => _directory(type, text, sort, offset, count);

  @override
  Future<Invite> createInvite(
    String rid, {
    int days = 1,
    int maxUses = 0,
  }) async {
    final json = await _post('findOrCreateInvite', {
      'rid': rid,
      'days': days,
      'maxUses': maxUses,
    });
    return _parse('findOrCreateInvite', () => Invite.fromJson(json));
  }

  @override
  Future<InviteRoom> useInvite(String token) async {
    final json = await _post('useInviteToken', {'token': token});
    return _parse(
      'useInviteToken',
      () => InviteRoom.fromJson(json['room']! as Json),
    );
  }

  // --- f6-markdown-komendy: komendy slash i UiKit -------------------------------------
  //
  // Metody kontraktów [RcCommandsApi] i [RcUiKitApi] (osobnych od [RcRestApi], żeby nie
  // zmieniać atrap w innych pakietach). Każde z tych żądań serwer odrzuca przy 429 przed
  // wykonaniem, więc ponowienie po limicie (jak w całej klasie) nie wykonuje komendy dwa razy.

  /// `commands.list`. Gdy serwer nie załadował jeszcze aplikacji, odpowiada bez listy
  /// i z `appsLoaded: false`.
  @override
  Future<SlashCommandPage> commands({int offset = 0, int count = 50}) async {
    const endpoint = 'commands.list';
    final json = await _get(endpoint, _page(count, offset));
    return _parse(endpoint, () {
      final commands = [
        for (final item in _list(json['commands']))
          if (item['command'] is String) SlashCommand.fromJson(item),
      ];
      return (
        commands: commands,
        total: (json['total'] as num?)?.toInt() ?? offset + commands.length,
        appsLoaded: json['appsLoaded'] != false,
      );
    });
  }

  @override
  Future<void> runCommand(SlashCommandCall call) =>
      _post('commands.run', call.toJson());

  @override
  Future<CommandPreview?> commandPreview(
    String command,
    String params,
    String roomId,
  ) async {
    const endpoint = 'commands.preview';
    final json = await _get(endpoint, {
      'command': command,
      'params': params,
      'roomId': roomId,
    });
    return _parse(endpoint, () {
      final preview = json['preview'];
      return preview is Json ? CommandPreview.fromJson(preview) : null;
    });
  }

  @override
  Future<void> runCommandPreview(
    SlashCommandCall call,
    CommandPreviewItem item,
  ) => _post('commands.preview', {
    ...call.toJson(),
    'previewItem': item.toJson(),
  });

  /// `POST /api/apps/ui.interaction/<appId>` (poza `/api/v1`).
  @override
  Future<UiKitServerInteraction?> sendBlockAction(
    UiKitBlockAction action, {
    required String triggerId,
  }) async {
    if (!isValidUiKitAppId(action.appId)) {
      throw ArgumentError.value(action.appId, 'appId');
    }
    return UiKitServerInteraction.fromJson(
      await _appsInteraction(action.appId, action.toJson(triggerId)),
    );
  }

  // --- Okna, panele i banery aplikacji oraz rozmowy wideo -----------------------------------
  //
  // Kontrakty [RcUiKitApi.sendInteraction], [RcAppsApi] i [RcVideoConferenceApi]. Serwer
  // odrzuca żądanie po 429 przed wykonaniem, więc ponowienie nie wysyła interakcji dwa razy.

  @override
  Future<UiKitServerInteraction?> sendInteraction(
    String appId,
    Json body,
  ) async {
    if (!isValidUiKitAppId(appId)) {
      throw ArgumentError.value(appId, 'appId');
    }
    return UiKitServerInteraction.fromJson(await _appsInteraction(appId, body));
  }

  /// `POST /api/apps/ui.interaction/<appId>`. Apps-Engine odpowiada na `viewErrorResponse`
  /// i `errorResponse` statusem 200 z `success: false` (błędy pól albo brak odpowiedzi), więc
  /// błędem jest tylko status spoza 2xx, nie samo `success: false`.
  Future<Object?> _appsInteraction(String appId, Json body) async {
    final uri = serverUri(session.baseUrl, [
      'api',
      'apps',
      'ui.interaction',
      appId,
    ]);
    try {
      final response = await _http.send(
        'POST',
        uri,
        body: body,
        headers: _auth,
        retry: true,
      );
      if (response.status < 200 || response.status >= 300) {
        _http.checked('POST', uri, response);
      }
      return response.body;
    } on RcUnauthorizedException {
      _onUnauthorized?.call();
      rethrow;
    }
  }

  /// `GET /api/apps/<ścieżka>`; ciało bywa listą (`actionButtons`), więc bez [RcHttp.call].
  Future<Object?> _appsGet(String path) async {
    final uri = serverUri(session.baseUrl, ['api', 'apps', path]);
    try {
      final response = await _http.send(
        'GET',
        uri,
        headers: _auth,
        retry: true,
      );
      if (response.status < 200 || response.status >= 300) {
        _http.checked('GET', uri, response);
      }
      return response.body;
    } on RcUnauthorizedException {
      _onUnauthorized?.call();
      rethrow;
    }
  }

  @override
  Future<List<AppActionButton>> appActionButtons() async {
    final body = await _appsGet('actionButtons');
    return [
      if (body is List<Object?>)
        for (final item in body) ?AppActionButton.fromJson(item),
    ];
  }

  @override
  Future<AppTranslations> appTranslations() async =>
      parseAppTranslations(await _appsGet('languages'));

  @override
  Future<Map<String, String>> roleIdsByName() async {
    final json = await _get('roles.list');
    return {
      for (final role in _list(json['roles']))
        if (role['name'] is String && role['_id'] is String)
          role['name']! as String: role['_id']! as String,
    };
  }

  @override
  Future<VideoConferenceCapabilities?> videoConferenceCapabilities() async {
    // Bez dostawcy `capabilities` zawsze kończy się błędem 400 (w konsoli przeglądarki
    // widać go przy każdym starcie), więc najpierw lista dostawców.
    try {
      final providers = await _get('video-conference.providers');
      if (providers['data'] case final List<Object?> list when list.isEmpty) {
        return null;
      }
    } on RcApiException {
      // Serwer bez tej listy: rozstrzyga `capabilities`.
    }
    final json = await _get('video-conference.capabilities');
    return VideoConferenceCapabilities.fromJson(json['capabilities']);
  }

  @override
  Future<VideoConferenceStart> startVideoConference(
    String roomId, {
    String? title,
  }) async {
    const endpoint = 'video-conference.start';
    final json = await _post(endpoint, {
      'roomId': roomId,
      'title': ?title,
      'allowRinging': true,
    });
    return _parse(
      endpoint,
      () => VideoConferenceStart.fromJson(json['data']! as Json),
    );
  }

  @override
  Future<Uri> joinVideoConference(String callId, {bool? mic, bool? cam}) async {
    const endpoint = 'video-conference.join';
    final json = await _post(endpoint, {
      'callId': callId,
      'state': {'mic': ?mic, 'cam': ?cam},
    });
    return _parse(endpoint, () => Uri.parse(json['url']! as String));
  }

  @override
  Future<void> cancelVideoConference(String callId) =>
      _post('video-conference.cancel', {'callId': callId});

  @override
  Future<VideoConference> videoConferenceInfo(String callId) async {
    const endpoint = 'video-conference.info';
    final json = await _get(endpoint, {'callId': callId});
    return _parse(endpoint, () => VideoConference.fromJson(json));
  }

  // --- Szyfrowanie end-to-end (zadanie f6-e2ee) --------------------------------------------
  //
  // Implementacja [RcE2eApi]. Odczyty i zapisy kluczy są powtarzalne (po 429 ponawiane), wysyłka
  // wiadomości ma własne `_id`. `rooms.mediaConfirm` jak [confirmMedia]: bez ponawiania po
  // błędzie sieci.

  @override
  String get userId => session.userId;

  @override
  Future<E2eUserKeys> fetchMyKeys() async {
    final json = await _get('e2e.fetchMyKeys');
    return _parse('e2e.fetchMyKeys', () => E2eUserKeys.fromJson(json));
  }

  @override
  Future<void> setUserKeys({
    required String publicKey,
    required String privateKey,
    bool force = false,
  }) => _post('e2e.setUserPublicAndPrivateKeys', {
    'public_key': publicKey,
    'private_key': privateKey,
    if (force) 'force': true,
  });

  @override
  Future<void> requestSubscriptionKeys() =>
      _post('e2e.requestSubscriptionKeys', const {});

  @override
  Future<bool> setRoomKeyId(String rid, String keyId) async {
    try {
      await _post('e2e.setRoomKeyID', {'rid': rid, 'keyID': keyId});
      return true;
    } on RcApiException catch (error) {
      if (error.code == E2eErrorCodes.roomKeyAlreadyExists) return false;
      rethrow;
    }
  }

  @override
  Future<void> updateGroupKey({
    required String rid,
    required String userId,
    required String key,
  }) => _post('e2e.updateGroupKey', {'rid': rid, 'uid': userId, 'key': key});

  @override
  Future<List<E2eUserPublicKey>> usersOfRoomWithoutKey(String rid) async {
    final json = await _get('e2e.getUsersOfRoomWithoutKey', {'rid': rid});
    return _parse(
      'e2e.getUsersOfRoomWithoutKey',
      () => [
        for (final user in _list(json['users']))
          if (user
              case {
                '_id': final String id,
                'e2e': {'public_key': final String key},
              }
              when key.isNotEmpty)
            E2eUserPublicKey(userId: id, publicKey: key),
      ],
    );
  }

  @override
  Future<Map<String, List<E2eUserPublicKey>>> usersWaitingForGroupKey(
    List<String> roomIds,
  ) async {
    if (roomIds.isEmpty) return const {};
    final query = [
      for (final rid in roomIds) 'roomIds[]=${Uri.encodeQueryComponent(rid)}',
    ].join('&');
    final base = apiUri(session.baseUrl, 'e2e.fetchUsersWaitingForGroupKey');
    final json = await _call('GET', base.replace(query: query));
    return _parse('e2e.fetchUsersWaitingForGroupKey', () {
      final waiting = json['usersWaitingForE2EKeys'];
      if (waiting is! Json) return const <String, List<E2eUserPublicKey>>{};
      return {
        for (final MapEntry(:key, :value) in waiting.entries)
          key: [
            for (final user in _list(value))
              if (user
                  case {
                    '_id': final String id,
                    'public_key': final String publicKey,
                  }
                  when publicKey.isNotEmpty)
                E2eUserPublicKey(userId: id, publicKey: publicKey),
          ],
      };
    });
  }

  @override
  Future<void> provideSuggestedGroupKeys(
    Map<String, List<E2eSuggestedGroupKey>> keys,
  ) => _post('e2e.provideUsersSuggestedGroupKeys', {
    'usersSuggestedGroupKeys': {
      for (final MapEntry(:key, :value) in keys.entries)
        key: [for (final k in value) k.toJson()],
    },
  });

  @override
  Future<void> acceptSuggestedGroupKey(String rid) =>
      _post('e2e.acceptSuggestedGroupKey', {'rid': rid});

  @override
  Future<void> rejectSuggestedGroupKey(String rid) =>
      _post('e2e.rejectSuggestedGroupKey', {'rid': rid});

  @override
  Future<void> resetRoomKey({
    required String rid,
    required String e2eKey,
    required String e2eKeyId,
  }) => _post('e2e.resetRoomKey', {
    'rid': rid,
    'e2eKey': e2eKey,
    'e2eKeyId': e2eKeyId,
  });

  @override
  Future<void> resetOwnKeys({TwoFactorCode? twoFactor}) => _call(
    'POST',
    apiUri(session.baseUrl, 'users.resetE2EKey'),
    body: const {},
    twoFactor: twoFactor,
  );

  @override
  Future<E2eRoomInfo> roomInfo(String rid) async {
    final json = await _get('rooms.info', {'roomId': rid});
    return _parse(
      'rooms.info',
      () => E2eRoomInfo.fromRoomJson(json['room']! as Json)!,
    );
  }

  @override
  Future<E2eSubscriptionKeys?> subscriptionKeys(String rid) async {
    final json = await _get('subscriptions.getOne', {'roomId': rid});
    return _parse(
      'subscriptions.getOne',
      () => switch (json['subscription']) {
        final Json sub => E2eSubscriptionKeys.fromSubscriptionJson(sub),
        _ => null,
      },
    );
  }

  @override
  Future<void> setRoomEncrypted(String rid, {required bool encrypted}) =>
      _post('rooms.saveRoomSettings', {'rid': rid, 'encrypted': encrypted});

  @override
  Future<Json?> rawMessage(String id) async {
    try {
      final json = await _get('chat.getMessage', {'msgId': id});
      return switch (json['message']) {
        final Json message => message,
        _ => null,
      };
    } on RcApiException catch (error) {
      // Brak wiadomości: 400 bez kodu albo `error-not-allowed` (cudzy pokój).
      if (error.statusCode == 400 || error.statusCode == 404) return null;
      rethrow;
    }
  }

  /// Jak [sendMessage]: po błędzie sieci albo odmowie bez kodu sprawdza `chat.getMessage` i
  /// zwraca zapisaną wiadomość, gdy jest moja i z tego pokoju.
  @override
  Future<Json> sendEncryptedMessage({
    required String id,
    required String rid,
    required E2eEncryptedContent content,
    E2eMentions? mentions,
    String? threadId,
    bool showInChannel = false,
  }) async {
    try {
      final json = await _post('chat.sendMessage', {
        'message': {
          '_id': id,
          'rid': rid,
          'msg': '',
          't': 'e2e',
          'e2e': 'pending',
          'content': content.toJson(),
          if (mentions != null && !mentions.isEmpty)
            'e2eMentions': mentions.toJson(),
          'tmid': ?threadId,
          if (threadId != null && showInChannel) 'tshow': true,
        },
      });
      return _parse<Json>('chat.sendMessage', () => json['message']! as Json);
    } on RcException catch (error) {
      final mayExist =
          error is RcNetworkException ||
          (error is RcApiException && error.code == null);
      if (!mayExist) rethrow;
      final Json? saved;
      try {
        saved = await rawMessage(id);
      } on RcException {
        throw error;
      }
      final author = switch (saved?['u']) {
        {'_id': final String id} => id,
        _ => null,
      };
      if (saved != null && saved['rid'] == rid && author == session.userId) {
        return saved;
      }
      rethrow;
    }
  }

  @override
  Future<void> updateEncryptedMessage({
    required String rid,
    required String id,
    required E2eEncryptedContent content,
    E2eMentions? mentions,
  }) => _post('chat.update', {
    'roomId': rid,
    'msgId': id,
    'content': content.toJson(),
    if (mentions != null && !mentions.isEmpty) 'e2eMentions': mentions.toJson(),
  });

  /// Jak [uploadMedia], z polem `content` (JSON zaszyfrowanych metadanych). Typ pliku to
  /// `application/octet-stream`: prawdziwy jest tylko w zaszyfrowanych metadanych.
  @override
  Future<UploadedFile> uploadEncryptedMedia(
    String rid, {
    required String fileName,
    required int length,
    required Stream<List<int>> Function() read,
    required E2eEncryptedContent content,
    void Function(int sent, int total)? onProgress,
    RcCancelToken? cancel,
  }) async {
    final endpoint = 'rooms.media/$rid';
    final uri = serverUri(session.baseUrl, ['api', 'v1', 'rooms.media', rid]);
    final RawResponse response;
    try {
      response = await _http.send(
        'POST',
        uri,
        data: () => FormData()
          ..files.add(
            MapEntry(
              'file',
              MultipartFile.fromStream(
                read,
                length,
                filename: fileName,
                contentType: DioMediaType('application', 'octet-stream'),
              ),
            ),
          )
          ..fields.add(MapEntry('content', jsonEncode(content.toJson()))),
        headers: _auth,
        retry: true,
        cancelToken: dioCancelToken(cancel),
        onSendProgress: onProgress,
      );
    } on RcRateLimitedException {
      if (cancel?.isCancelled ?? false) {
        throw RcCancelledException('POST ${uri.path}: przerwano');
      }
      rethrow;
    }
    final Json json;
    try {
      json = _http.checked('POST', uri, response);
    } on RcUnauthorizedException {
      _onUnauthorized?.call();
      rethrow;
    }
    return _parse(endpoint, () {
      final file = json['file']! as Json;
      return UploadedFile(
        id: file['_id']! as String,
        url: file['url']! as String,
        serverTime: parseHttpDate(response.headers.value('date')),
      );
    });
  }

  @override
  Future<Json> confirmEncryptedMedia(
    String rid,
    String fileId, {
    required E2eEncryptedContent content,
    required E2eEncryptedContent fileContent,
    String? threadId,
  }) async {
    final endpoint = 'rooms.mediaConfirm/$rid/$fileId';
    final json = await _call(
      'POST',
      serverUri(session.baseUrl, [
        'api',
        'v1',
        'rooms.mediaConfirm',
        rid,
        fileId,
      ]),
      body: {
        'msg': '',
        't': 'e2e',
        'content': content.toJson(),
        'fileContent': fileContent.toJson(),
        'tmid': ?threadId,
      },
    );
    return _parse(endpoint, () => json['message']! as Json);
  }

  /// Zespół: `teams.create` zwraca sam zespół, więc pokój główny przychodzi z `rooms.info`.
  Future<Room> _createTeam(CreateRoomRequest request) async {
    final topic = request.topic?.trim();
    final json = await _post('teams.create', {
      'name': request.name,
      'type': request.private ? 1 : 0,
      if (request.members.isNotEmpty) 'members': request.members,
      'room': {
        'readOnly': request.readOnly || request.broadcast,
        'extraData': {
          if (request.broadcast) 'broadcast': true,
          if (request.private) 'encrypted': request.encrypted,
          if (topic != null && topic.isNotEmpty) 'topic': topic,
        },
      },
    });
    final rid = _parse(
      'teams.create',
      () => (json['team']! as Json)['roomId']! as String,
    );
    return room(rid);
  }

  // --- Moderacja pokoju i karta użytkownika (RcRoomModerationApi) ------------------------

  @override
  Future<List<RoomRoleHolder>> roomRoles(String rid) async {
    final json = await _get('rooms.roles', {'rid': rid});
    return _parse(
      'rooms.roles',
      () => _list(json['roles']).map(RoomRoleHolder.fromJson).toList(),
    );
  }

  @override
  Future<UserInfo> userInfo({String? userId, String? username}) async {
    if (userId == null && username == null) {
      throw ArgumentError('Podaj userId albo username');
    }
    final json = await _get('users.info', {
      if (userId != null) 'userId': userId else 'username': username!,
    });
    return _parse('users.info', () => UserInfo.fromJson(json['user']! as Json));
  }

  @override
  Future<void> setMuted(String rid, String userId, {required bool muted}) =>
      _post(muted ? 'rooms.muteUser' : 'rooms.unmuteUser', {
        'roomId': rid,
        'userId': userId,
      });

  @override
  Future<void> setBanned(String rid, String userId, {required bool banned}) =>
      _post(banned ? 'rooms.banUser' : 'rooms.unbanUser', {
        'roomId': rid,
        'userId': userId,
      });

  @override
  Future<void> setIgnored(String rid, String userId, {required bool ignored}) =>
      _get('chat.ignoreUser', {
        'rid': rid,
        'userId': userId,
        'ignore': '$ignored',
      });

  @override
  Future<void> setBlocked(String rid, {required bool blocked}) =>
      _post('im.blockUser', {'roomId': rid, 'block': blocked});

  @override
  Future<void> reportUser(String userId, String description) => _post(
    'moderation.reportUser',
    {'userId': userId, 'description': description},
  );

  @override
  Future<void> setArchived(String rid, {required bool archived}) => _post(
    'rooms.changeArchivationState',
    {'rid': rid, 'action': archived ? 'archive' : 'unarchive'},
  );

  @override
  Future<void> deleteRoom(String rid, {String? teamId}) => teamId == null
      ? _post('rooms.delete', {'roomId': rid})
      : _post('teams.delete', {'teamId': teamId});

  // --- Zespoły i zaproszenia do pokoi (RcTeamsApi, RcRoomInviteApi; f11-zespoly) -----------

  TeamRoomPage _teamRoomPage(String endpoint, Json json, int offset) =>
      _parse(endpoint, () {
        final rooms = _list(json['rooms']).map(TeamRoom.fromJson).toList();
        return (
          rooms: rooms,
          total: (json['total'] as num?)?.toInt() ?? offset + rooms.length,
        );
      });

  @override
  Future<Team> teamInfo(String teamId) async {
    final json = await _get('teams.info', {'teamId': teamId});
    return _parse('teams.info', () => Team.fromJson(json['teamInfo']! as Json));
  }

  @override
  Future<TeamSummaryPage> myTeams({int offset = 0, int count = 50}) async {
    const endpoint = 'teams.list';
    final json = await _get(endpoint, _page(count, offset));
    return _parse(endpoint, () {
      final teams = _list(json['teams']).map(TeamSummary.fromJson).toList();
      return (
        teams: teams,
        total: (json['total'] as num?)?.toInt() ?? offset + teams.length,
      );
    });
  }

  @override
  Future<TeamRoomPage> teamRooms(
    String teamId, {
    String filter = '',
    TeamRoomFilter type = TeamRoomFilter.all,
    int offset = 0,
    int count = 25,
  }) async {
    final json = await _get('teams.listRooms', {
      'teamId': teamId,
      if (filter.trim().isNotEmpty) 'filter': filter.trim(),
      'type': type == TeamRoomFilter.autoJoin ? 'autoJoin' : 'all',
      ..._page(count, offset),
    });
    return _teamRoomPage('teams.listRooms', json, offset);
  }

  @override
  Future<TeamRoomPage> teamRoomsOfUser(
    String teamId,
    String userId, {
    bool canUserDelete = false,
    int offset = 0,
    int count = 50,
  }) async {
    final json = await _get('teams.listRoomsOfUser', {
      'teamId': teamId,
      'userId': userId,
      if (canUserDelete) 'canUserDelete': 'true',
      ..._page(count, offset),
    });
    return _teamRoomPage('teams.listRoomsOfUser', json, offset);
  }

  @override
  Future<List<TeamRoom>> addTeamRooms(
    String teamId,
    List<String> roomIds,
  ) async {
    final json = await _post('teams.addRooms', {
      'teamId': teamId,
      'rooms': roomIds,
    });
    return _parse(
      'teams.addRooms',
      () => _list(json['rooms']).map(TeamRoom.fromJson).toList(),
    );
  }

  @override
  Future<void> removeTeamRoom(String teamId, String roomId) =>
      _post('teams.removeRoom', {'teamId': teamId, 'roomId': roomId});

  @override
  Future<TeamRoom> setTeamRoomAutoJoin(
    String roomId, {
    required bool autoJoin,
  }) async {
    final json = await _post('teams.updateRoom', {
      'roomId': roomId,
      'isDefault': autoJoin,
    });
    return _parse(
      'teams.updateRoom',
      () => TeamRoom.fromJson(json['room']! as Json),
    );
  }

  @override
  Future<List<RoomSuggestion>> roomsAvailableForTeams(String name) async {
    final json = await _get('rooms.autocomplete.availableForTeams', {
      'name': name.trim(),
    });
    return _parse(
      'rooms.autocomplete.availableForTeams',
      () => _list(json['items']).map(RoomSuggestion.fromJson).toList(),
    );
  }

  @override
  Future<List<RoomSuggestion>> teamsAutocomplete(String name) async {
    final json = await _get('teams.autocomplete', {'name': name.trim()});
    return _parse(
      'teams.autocomplete',
      () => [
        for (final room in _list(json['teams']))
          RoomSuggestion.fromJson({...room, 'teamMain': true}),
      ],
    );
  }

  @override
  Future<void> convertToTeam(String roomId, RoomType type) =>
      type == RoomType.privateGroup
      ? _post('groups.convertToTeam', {'roomId': roomId})
      : _post('channels.convertToTeam', {'channelId': roomId});

  @override
  Future<void> convertTeamToChannel(
    String teamId, {
    List<String> roomsToRemove = const [],
  }) => _post('teams.convertToChannel', {
    'teamId': teamId,
    if (roomsToRemove.isNotEmpty) 'roomsToRemove': roomsToRemove,
  });

  @override
  Future<void> leaveTeam(String teamId, {List<String> rooms = const []}) =>
      _post('teams.leave', {
        'teamId': teamId,
        if (rooms.isNotEmpty) 'rooms': rooms,
      });

  @override
  Future<void> deleteTeam(
    String teamId, {
    List<String> roomsToRemove = const [],
  }) => _post('teams.delete', {
    'teamId': teamId,
    if (roomsToRemove.isNotEmpty) 'roomsToRemove': roomsToRemove,
  });

  @override
  Future<void> removeTeamMember(
    String teamId,
    String userId, {
    List<String> rooms = const [],
  }) => _post('teams.removeMember', {
    'teamId': teamId,
    'userId': userId,
    if (rooms.isNotEmpty) 'rooms': rooms,
  });

  @override
  Future<void> replyToInvite(String roomId, {required bool accept}) => _post(
    'rooms.invite',
    {'roomId': roomId, 'action': accept ? 'accept' : 'reject'},
  );

  // --- Status z wygaśnięciem i statusy administratora (f7-preferencje) ---

  @override
  Future<List<CustomUserStatus>> customUserStatuses() async {
    const endpoint = 'custom-user-status.list';
    final all = <CustomUserStatus>[];
    while (true) {
      final json = await _get(endpoint, _page(100, all.length));
      final page = _parse(endpoint, () => _list(json['statuses']));
      all.addAll(page.map(CustomUserStatus.fromJson));
      final total = (json['total'] as num?)?.toInt() ?? all.length;
      if (page.isEmpty || all.length >= total) return all;
    }
  }

  @override
  Future<void> setStatusUntil(
    UserPresence status, {
    required String text,
    DateTime? expiresAt,
  }) => _post('users.setStatus', {
    'status': status.name,
    'message': text,
    if (expiresAt != null) 'expiresAt': expiresAt.toUtc().toIso8601String(),
  });

  @override
  Future<DateTime?> statusExpiresAt() async {
    final json = await _get('me');
    return switch (json['statusExpiresAt']) {
      final String text => DateTime.tryParse(text),
      _ => null,
    };
  }

  // --- Własne konto: weryfikacja adresu, inne sesje, usunięcie, propozycje awatara ---

  @override
  Future<void> sendVerificationEmail(String email) =>
      _post('users.sendConfirmationEmail', {'email': email});

  @override
  Future<void> logoutOtherClients() =>
      _post('users.logoutOtherClients', const {});

  @override
  Future<void> deleteOwnAccount(
    String passwordOrUsername, {
    bool confirmRelinquish = false,
  }) => _post('users.deleteOwnAccount', {
    'password': sha256Hex(passwordOrUsername),
    if (confirmRelinquish) 'confirmRelinquish': true,
  });

  @override
  Future<List<AvatarSuggestion>> avatarSuggestions() async {
    const endpoint = 'users.getAvatarSuggestion';
    final json = await _get(endpoint);
    return _parse(endpoint, () {
      final suggestions = json['suggestions'] as Json? ?? const {};
      return [
        for (final item in suggestions.values.cast<Json>()) ?_suggestion(item),
      ];
    });
  }

  /// Propozycja z obrazem `data:` i adresem `http(s)`; inne są pomijane.
  static AvatarSuggestion? _suggestion(Json item) {
    final url = Uri.tryParse(item['url'] as String? ?? '');
    final blob = item['blob'] as String? ?? '';
    if (url == null || !(url.isScheme('http') || url.isScheme('https'))) {
      return null;
    }
    try {
      final data = UriData.parse(blob);
      if (!data.isBase64) return null;
      return AvatarSuggestion(
        service: item['service'] as String? ?? '',
        url: url,
        image: data.contentAsBytes(),
      );
    } on FormatException {
      return null;
    }
  }
}

// --- Profil, 2FA, katalog i zaproszenia (zadanie f5-profil) --------------------------------

/// Implementacja bloku f5-profil z [RcRestApi]. Rozszerzenie, a nie metody klasy, żeby blok
/// był w jednym miejscu; `DioRestApi` deleguje do niego.
extension on DioRestApi {
  Future<UserProfile> _profile() async {
    final json = await _get('me');
    return _parse('me', () => UserProfile.fromJson(json));
  }

  /// Każdy kod w `currentPassword`, bez nagłówków `x-2fa-*`, których CORS serwera nie
  /// przepuszcza: serwer sprawdza to pole pierwszą włączoną metodą użytkownika (TOTP, potem
  /// e-mail), a bez nich hasłem, czyli tą samą metodą, o którą prosił w
  /// [RcTwoFactorRequiredException]. Po udanej zmianie profil z `me`: odpowiedź serwera nie
  /// ma usług (`services`), więc nie wiadomo by z niej, czy konto ma hasło i 2FA.
  Future<UserProfile> _updateProfile(
    ProfileChange change,
    TwoFactorCode? twoFactor,
  ) async {
    await _call(
      'POST',
      apiUri(session.baseUrl, 'users.updateOwnBasicInfo'),
      body: change.toJson(currentPassword: twoFactor?.code),
    );
    return _profile();
  }

  Future<bool> _usernameAvailable(String username) async {
    final json = await _get('users.checkUsernameAvailability', {
      'username': username,
    });
    return _parse(
      'users.checkUsernameAvailability',
      () => json['result']! as bool,
    );
  }

  Future<void> _setAvatarFromFile({
    required String fileName,
    required int length,
    required Stream<List<int>> Function() read,
    String? mimeType,
    void Function(int sent, int total)? onProgress,
    RcCancelToken? cancel,
  }) async {
    final uri = apiUri(session.baseUrl, 'users.setAvatar');
    final type = DioMediaType.parse(effectiveMimeType(fileName, mimeType));
    final RawResponse response;
    try {
      response = await _http.send(
        'POST',
        uri,
        data: () => FormData()
          ..files.add(
            MapEntry(
              'image',
              MultipartFile.fromStream(
                read,
                length,
                filename: fileName,
                contentType: type,
              ),
            ),
          ),
        headers: _auth,
        retry: true,
        cancelToken: dioCancelToken(cancel),
        onSendProgress: onProgress,
      );
    } on RcRateLimitedException {
      if (cancel?.isCancelled ?? false) {
        throw RcCancelledException('POST ${uri.path}: przerwano');
      }
      rethrow;
    }
    try {
      _http.checked('POST', uri, response);
    } on RcUnauthorizedException {
      _onUnauthorized?.call();
      rethrow;
    }
  }

  Future<TotpSetup> _enableTotp(TwoFactorCode? twoFactor) async {
    final json = await _call(
      'POST',
      apiUri(session.baseUrl, 'users.enableTotp'),
      body: const {},
      twoFactor: twoFactor,
    );
    return _parse(
      'users.enableTotp',
      () => TotpSetup(
        secret: json['secret']! as String,
        url: json['url']! as String,
      ),
    );
  }

  Future<List<String>> _codes(
    String endpoint,
    String code, [
    TwoFactorCode? twoFactor,
  ]) async {
    final json = await _call(
      'POST',
      apiUri(session.baseUrl, endpoint),
      body: {'code': code},
      twoFactor: twoFactor,
    );
    return _parse(endpoint, () => (json['codes']! as List).cast<String>());
  }

  Future<DirectoryPage> _directory(
    DirectoryType type,
    String text,
    DirectorySort sort,
    int offset,
    int count,
  ) async {
    final json = await _get('directory', {
      'type': type.name,
      if (text.trim().isNotEmpty) 'text': text.trim(),
      'sort': sort.query,
      ..._page(count, offset),
    });
    return _parse('directory', () {
      final users = type == DirectoryType.users;
      final entries = <DirectoryEntry>[
        for (final item in _list(json['result']))
          if (users)
            DirectoryUser.fromJson(item)
          else
            DirectoryRoom.fromJson(item),
      ];
      return (
        entries: entries,
        total: (json['total'] as num?)?.toInt() ?? offset + entries.length,
      );
    });
  }
}

/// Lista obiektów JSON; brak pola to pusta lista.
List<Json> _list(Object? value) => switch (value) {
  null => const [],
  final List<Object?> list => list.cast<Json>(),
  _ => throw const FormatException('Oczekiwano listy'),
};
