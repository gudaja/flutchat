import 'dart:async';

import 'package:flutchat/src/downloads/download_log.dart';
import 'package:flutchat/src/e2ee/e2ee_cubit.dart';
import 'package:flutchat/src/media/account_media.dart';
import 'package:flutchat/src/media/media_cache.dart';
import 'package:flutchat/src/session/account.dart';
import 'package:flutchat/src/storage/secure_session_store.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rc_core/rc_core.dart';

import 'media_fakes.dart';
import 'moderation_fakes.dart';
import 'room_admin_fakes.dart';
import 'thread_fakes.dart';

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

  /// Czy lista pokoi przyszła już z serwera: bez niej [watchRooms] nic nie podaje.
  bool listSynced = true;

  void emit(List<RoomEntry> rooms) {
    current = rooms;
    _rooms.add(rooms);
  }

  void fail(Object error) => _rooms.addError(error);

  @override
  Stream<List<RoomEntry>> watchRooms({bool includeHidden = false}) async* {
    if (listSynced) yield current;
    yield* _rooms.stream;
  }

  @override
  Stream<RoomEntry?> watchRoom(String rid) async* {
    RoomEntry? find(List<RoomEntry> rooms) =>
        rooms.where((entry) => entry.rid == rid).firstOrNull;
    yield find(current);
    yield* _rooms.stream.map(find);
  }

  /// Wywołane operacje, np. `markRead r1`.
  final calls = <String>[];

  @override
  Future<void> markRead(String rid, {bool includeThreads = false}) async =>
      calls.add('markRead $rid${includeThreads ? ' +wątki' : ''}');

  @override
  Future<void> markUnread(String rid) async => calls.add('markUnread $rid');

  @override
  Future<void> setFavorite(String rid, {required bool favorite}) async =>
      calls.add('setFavorite $rid $favorite');

  @override
  Future<void> hide(String rid) async => calls.add('hide $rid');

  @override
  Future<String> openDirectMessage(List<String> usernames) async => 'dm';
}

/// Konto z danymi w pamięci, które zapisuje wywołania cyklu życia.
class FakeAccountRepository implements AccountRepository {
  FakeAccountRepository({
    FakeRoomRepository? rooms,
    this.settings,
    MessageRepository? messages,
  }) : rooms = rooms ?? FakeRoomRepository(),
       messages = messages ?? EmptyMessageRepository();

  @override
  final FakeRoomRepository rooms;
  @override
  final MessageRepository messages;
  final ServerSettings? settings;
  final calls = <String>[];
  Exception? startError;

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

/// Pokoje bez wiadomości i bez starszej historii; wysyłka i operacje nic nie robią.
class EmptyMessageRepository implements MessageRepository {
  @override
  Stream<List<Message>> watchTimeline(String rid) => Stream.value(const []);

  @override
  Stream<List<Message>> watchThread(String rid, String threadId) =>
      Stream.value(const []);

  @override
  Future<void> openRoom(String rid) async {}

  @override
  Future<void> closeRoom(String rid) async {}

  @override
  Future<bool> loadOlder(String rid) async => false;

  @override
  Future<String> send(
    String rid,
    String text, {
    String? threadId,
    bool showInChannel = false,
  }) async => 'nowa';

  @override
  Future<void> retry(String messageId) async {}

  @override
  Future<void> discard(String messageId) async {}

  @override
  Future<void> edit(String messageId, String text) async {}

  @override
  Future<void> delete(String messageId) async {}

  @override
  Future<void> toggleReaction(String messageId, String emoji) async {}
}

/// Operacje na wiadomościach, które tylko zapisują wywołania.
class FakeMessageOperations implements MessageOperations {
  final calls = <String>[];

  /// Wywoływane w trakcie żądania „nieprzeczytane od tej”, np. by wysłać zdarzenie subskrypcji.
  Future<void> Function()? onMarkUnread;

  @override
  Future<void> setPinned(String messageId, {required bool pinned}) async =>
      calls.add('pin $messageId $pinned');

  @override
  Future<void> setStarred(String messageId, {required bool starred}) async =>
      calls.add('star $messageId $starred');

  @override
  Future<void> markUnreadFrom(String messageId) async {
    calls.add('unread $messageId');
    await onMarkUnread?.call();
  }

  @override
  Future<void> report(String messageId, String description) async =>
      calls.add('report $messageId');

  @override
  Future<String> createDiscussion({
    required String parentRid,
    required String name,
    String? parentMessageId,
    String? reply,
    List<String> users = const [],
  }) async {
    calls.add('discussion $parentRid $name');
    return 'dyskusja';
  }

  @override
  Future<Message?> findMessage(String messageId, {bool local = false}) async {
    calls.add(local ? 'find local $messageId' : 'find $messageId');
    return null;
  }

  @override
  Future<MessageWindow> openWindow(String rid, String messageId) =>
      throw UnimplementedError();
}

/// Pliki i awatary konta bez sieci i dysku.
AccountMedia testMedia(
  Session session, {
  RcRestApi? api,
  RcMediaClient? client,
  MediaCache? cache,
  DownloadLog? downloads,
}) => AccountMedia(
  downloads: downloads,
  session: session,
  api: api ?? MockRestApi(),
  settings: () => const ServerSettings({}),
  client: client ?? FakeMediaClient(),
  cache: cache ?? MemoryMediaCache(),
  clearImages: () {},
);

/// Konto złożone z atrap: pliki w pamięci (bez sieci i dysku), emoji, wątki i operacje.
/// `api.session` musi być ustawione. [log] dostaje `wipe media`, gdy wylogowanie czyści
/// pamięć plików, której konto nie otworzyło.
Account testAccount({
  required RcRestApi api,
  required RcRealtime realtime,
  required AccountRepository data,
  EmojiRepository? emoji,
  ThreadRepository? threads,
  MessageOperations? operations,
  RoomOperations? roomOperations,
  RcRoomModerationApi? moderation,
  RcTeamsApi? teams,
  RcRoomInviteApi? invites,
  RcMediaClient? mediaClient,
  MediaCache? mediaCache,
  List<String>? log,
  Future<void> Function()? onClose,
  RcCommandsApi? commands,
  RcUiKitApi? uiKit,
  E2eeCubit Function()? openE2ee,
  Future<void> Function()? deleteDatabase,
  MessageArchive? archive,
  LocalMessageSearch? localSearch,
  DownloadLog? downloads,
}) {
  // Dane konta odświeżane po połączeniu (`Account.me`): atrapa oddaje te z logowania.
  if (api is MockRestApi) when(api.me).thenAnswer((_) async => api.session.me);
  return Account(
    api: api,
    openE2ee: openE2ee,
    realtime: realtime,
    data: data,
    commands: commands,
    uiKit: uiKit,
    threads: threads ?? FakeThreadRepository(),
    operations: operations ?? FakeMessageOperations(),
    roomOperations: roomOperations ?? FakeRoomOperations(),
    moderation: moderation ?? FakeModerationApi(),
    teams: teams,
    invites: invites,
    emojiStore: emoji ?? FakeEmojiRepository(),
    openMedia: () => testMedia(
      api.session,
      api: api,
      client: mediaClient,
      cache: mediaCache,
      downloads: downloads,
    ),
    downloads: downloads,
    wipeClosedMedia: () async => log?.add('wipe media'),
    onClose: onClose,
    deleteDatabase: deleteDatabase,
    archive: archive,
    localSearch: localSearch,
  );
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

  /// Wiadomości nowych kont; null: pusta atrapa.
  MessageRepository? messages;

  /// Odpowiedź serwera na pytanie o obecność.
  Map<String, UserPresence> presence = const {};

  /// Pokoje, które znajduje wyszukiwarka serwera (`spotlight`).
  List<Room> spotlightRooms = const [];

  /// Klucze E2EE kolejnych kont; null: konta bez E2EE.
  E2eeCubit Function()? e2ee;

  /// Pliki i awatary serwera (wspólne dla kont).
  final media = FakeMediaClient();

  /// Pamięć plików nowych kont; null: w RAM bez kopii archiwum.
  MediaCache? mediaCache;

  /// Dodatkowe odpowiedzi klienta REST nowego konta (np. `useInvite`), zanim konto ruszy.
  void Function(MockRestApi api)? stubApi;

  /// Zdarzenia czasu rzeczywistego wszystkich kont.
  final events = StreamController<RealtimeEvent>.broadcast();

  /// Szukanie lokalne i archiwum nowych kont; null: konta bez nich.
  LocalMessageSearch? localSearch;
  MessageArchive? archive;

  /// Wątki i zespoły nowych kont; null: domyślna atrapa wątków, konta bez zespołów.
  ThreadRepository? threads;
  RcTeamsApi? teams;

  /// Operacje na pokojach nowych kont; null: pusta atrapa.
  RoomOperations? roomOperations;

  Future<Account> call(
    Session session, {
    required void Function() onTokenRejected,
  }) async {
    if (error case final Exception error) throw error;
    final api = MockRestApi();
    when(() => api.session).thenReturn(session);
    when(api.logout).thenAnswer((_) async {});
    when(() => api.presence(any())).thenAnswer((_) async => presence);
    when(api.permissions).thenAnswer((_) async => {});
    when(() => api.spotlight(any(), cancel: any(named: 'cancel'))).thenAnswer(
      (_) async => (users: const <UserRef>[], rooms: spotlightRooms),
    );
    stubApi?.call(api);
    final realtime = MockRealtime();
    when(() => realtime.statusChanges)
        .thenAnswer((_) => Stream.value(RealtimeStatus.connected));
    when(() => realtime.events).thenAnswer((_) => events.stream);
    final data = FakeAccountRepository(
      rooms: rooms,
      settings: settings,
      messages: messages,
    );
    final account = testAccount(
      api: api,
      realtime: realtime,
      data: data,
      mediaClient: media,
      mediaCache: mediaCache,
      log: data.calls,
      openE2ee: e2ee,
      onClose: () async {
        data.calls.add('close');
        await closing?.future;
      },
      deleteDatabase: () async => data.calls.add('delete database'),
      localSearch: localSearch,
      archive: archive,
      threads: threads,
      teams: teams,
      roomOperations: roomOperations,
    );
    created.add(account);
    tokenRejected[session.accountKey] = onTokenRejected;
    return account;
  }
}
