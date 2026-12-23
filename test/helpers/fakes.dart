import 'dart:async';

import 'package:flutchat/src/session/account.dart';
import 'package:flutchat/src/storage/secure_session_store.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rc_core/rc_core.dart';

class MockServerApi extends Mock implements RcServerApi {}

class MockRestApi extends Mock implements RcRestApi {}

class MockRealtime extends Mock implements RcRealtime {}

class MockAccountRepository extends Mock implements AccountRepository {}

class MockRoomRepository extends Mock implements RoomRepository {}

final testServerUrl = Uri.parse('https://chat.example.com');

final testServer = ServerInfo(
  baseUrl: testServerUrl,
  version: '9.1',
  name: 'Przykład',
);

Session testSession({
  String userId = 'uAbC123',
  String username = 'anna',
  Uri? baseUrl,
  String token = 'tajny-token',
}) => Session(
  baseUrl: baseUrl ?? testServerUrl,
  userId: userId,
  authToken: token,
  me: Me(id: userId, username: username, name: 'Anna Nowak'),
);

RoomEntry testRoom(
  String rid,
  String name, {
  String? friendlyName,
  RoomType type = RoomType.channel,
  int unread = 0,
  bool alert = false,
  int userMentions = 0,
}) => RoomEntry(
  subscription: Subscription(
    id: 'sub-$rid',
    rid: rid,
    type: type,
    name: name,
    friendlyName: friendlyName,
    unread: unread,
    alert: alert,
    userMentions: userMentions,
  ),
);

/// Magazyn sesji w pamięci; może udawać brak magazynu systemowego.
class MemorySessionStore implements SessionStore, PersistenceAware {
  MemorySessionStore([List<Session> sessions = const []]) {
    for (final session in sessions) {
      this.sessions[session.accountKey] = session;
    }
  }

  final sessions = <String, Session>{};
  bool failReads = false;

  @override
  bool isPersistent = true;

  @override
  Future<List<Session>> readAll() async {
    if (failReads) throw Exception('magazyn uszkodzony');
    return sessions.values.toList();
  }

  @override
  Future<void> write(Session session) async =>
      sessions[session.accountKey] = session;

  @override
  Future<void> delete(String accountKey) async => sessions.remove(accountKey);
}

/// Repozytorium pokoi z listą sterowaną z testu.
class FakeRoomRepository implements RoomRepository {
  final _rooms = StreamController<List<RoomEntry>>.broadcast();
  List<RoomEntry> current = const [];

  void emit(List<RoomEntry> rooms) {
    current = rooms;
    _rooms.add(rooms);
  }

  void fail(Object error) => _rooms.addError(error);

  @override
  Stream<List<RoomEntry>> watchRooms() async* {
    yield current;
    yield* _rooms.stream;
  }

  @override
  Stream<RoomEntry?> watchRoom(String rid) async* {
    RoomEntry? find(List<RoomEntry> rooms) =>
        rooms.where((entry) => entry.rid == rid).firstOrNull;
    yield find(current);
    yield* _rooms.stream.map(find);
  }

  @override
  Future<void> markRead(String rid) async {}

  @override
  Future<void> markUnread(String rid) async {}

  @override
  Future<void> setFavorite(String rid, {required bool favorite}) async {}

  @override
  Future<void> hide(String rid) async {}

  @override
  Future<String> openDirectMessage(List<String> usernames) async => 'dm';
}

/// Konto z danymi w pamięci, które zapisuje wywołania cyklu życia.
class FakeAccountRepository implements AccountRepository {
  FakeAccountRepository({FakeRoomRepository? rooms, this.settings})
    : rooms = rooms ?? FakeRoomRepository();

  @override
  final FakeRoomRepository rooms;
  final ServerSettings? settings;
  final calls = <String>[];
  Exception? startError;

  @override
  MessageRepository get messages => throw UnimplementedError();

  @override
  Stream<ServerSettings> watchSettings() =>
      Stream.value(settings ?? const ServerSettings({}));

  @override
  Future<void> start() async {
    calls.add('start');
    if (startError case final Exception error) throw error;
  }

  @override
  Future<void> stop() async => calls.add('stop');

  @override
  Future<void> wipe() async => calls.add('wipe');
}

/// Fabryka kont z atrapami; zapamiętuje utworzone konta i wywołania zwrotne.
class FakeAccounts {
  final created = <Account>[];
  final tokenRejected = <String, void Function()>{};
  Exception? error;

  /// Gdy ustawione, zamykanie kont czeka na jego zakończenie.
  Completer<void>? closing;
  FakeRoomRepository rooms = FakeRoomRepository();
  ServerSettings? settings;

  /// Odpowiedź serwera na pytanie o obecność.
  Map<String, UserPresence> presence = const {};

  Future<Account> call(
    Session session, {
    required void Function() onTokenRejected,
  }) async {
    if (error case final Exception error) throw error;
    final api = MockRestApi();
    when(() => api.session).thenReturn(session);
    when(api.logout).thenAnswer((_) async {});
    when(() => api.presence(any())).thenAnswer((_) async => presence);
    final realtime = MockRealtime();
    when(() => realtime.statusChanges)
        .thenAnswer((_) => Stream.value(RealtimeStatus.connected));
    when(() => realtime.events).thenAnswer((_) => const Stream.empty());
    final data = FakeAccountRepository(rooms: rooms, settings: settings);
    final account = Account(
      api: api,
      realtime: realtime,
      data: data,
      onClose: () async {
        data.calls.add('close');
        await closing?.future;
      },
    );
    created.add(account);
    tokenRejected[session.accountKey] = onTokenRejected;
    return account;
  }
}
