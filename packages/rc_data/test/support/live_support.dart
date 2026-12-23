/// Wspólne części testów na żywym serwerze (`live_test.dart`, `live_limit_test.dart`): konto
/// z synchronizacją za pośrednikiem TCP, licznik wywołań REST, porównanie osi z REST i żądania
/// spoza kontraktu.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_data/rc_data.dart';
import 'package:rc_data/src/local_store.dart' show decodeMessage;
import 'package:rc_realtime/rc_realtime.dart';
import 'package:rc_rest/rc_rest.dart';
import 'package:test/test.dart';

/// Domyślny limit czekania na zgodność. Ponowienie subskrypcji po limicie serwera trwa do 40 s.
const liveWait = Duration(seconds: 60);

// --- Alice: konto z synchronizacją ---------------------------------------------

class LiveClient {
  LiveClient._(this.proxy, this.rest, this.realtime, this.logs, this.me);

  static Future<LiveClient> create(
    Session session,
    RcRestApi rest,
    ServerSettings settings, {
    SyncConfig config = const SyncConfig(),
  }) async {
    final proxy = await LiveProxy.start(session.baseUrl);
    final logs = <String>[];
    final realtime = DdpRealtime(
      // DDP przez pośrednika, który potrafi zerwać połączenie; REST bezpośrednio.
      session.copyWith(baseUrl: proxy.uri),
      log: logs.add,
    );
    final counting = CountingRest(rest);
    final client = LiveClient._(
      proxy,
      counting,
      realtime,
      logs,
      session.userId,
    );
    client.account = SyncedAccount(
      session: session,
      rest: counting,
      realtime: realtime,
      settings: settings,
      executor: NativeDatabase.memory(),
      config: config,
      onError: (error, stackTrace) => client.errors.add('$error\n$stackTrace'),
    );
    client._statuses = realtime.statusChanges.listen(client.statuses.add);
    return client;
  }

  final LiveProxy proxy;
  final CountingRest rest;
  final DdpRealtime realtime;
  late final SyncedAccount account;
  final List<String> logs;
  final String me;
  final errors = <String>[];
  final statuses = <RealtimeStatus>[];
  StreamSubscription<RealtimeStatus>? _statuses;

  int get connectedCount =>
      statuses.where((s) => s == RealtimeStatus.connected).length;

  Future<void> start() async {
    await account.start();
    await _status(RealtimeStatus.connected);
  }

  Future<void> _status(RealtimeStatus wanted) => realtime.statusChanges
      .firstWhere((s) => s == wanted)
      .timeout(
        liveWait,
        onTimeout: () => fail('Brak stanu $wanted. Log: ${logs.join('\n')}'),
      );

  /// Przerwa w sieci: zerwane gniazdo, kolejne próby odrzucane.
  Future<void> cut() async {
    proxy.cut();
    await _status(RealtimeStatus.waiting);
  }

  Future<void> restore() async {
    proxy.restore();
    realtime.reconnectNow();
    await _status(RealtimeStatus.connected);
  }

  Future<Message?> local(String id) async {
    final db = account.database;
    final row = await (db.select(
      db.messages,
    )..where((m) => m.id.equals(id))).getSingleOrNull();
    return row == null ? null : decodeMessage(row);
  }

  Future<Set<String>> roomIds() async => {
    for (final entry in await account.rooms.watchRooms().first) entry.rid,
  };

  void expectNoErrors() => expect(errors, isEmpty);

  Future<void> dispose() async {
    await _statuses?.cancel();
    await account.close();
    await proxy.close();
  }
}

/// Pośrednik TCP przed serwerem. [cut] zrywa połączenia i odrzuca nowe aż do [restore].
/// [latency] opóźnia dane od klienta do serwera (z zachowaniem kolejności).
///
/// Z [traffic] zapisuje cały ruch w obie strony: żądania i odpowiedzi HTTP (bez kompresji:
/// pośrednik usuwa z żądań `Accept-Encoding` i `Sec-WebSocket-Extensions`) oraz treść ramek
/// WebSocket po zdjęciu maski klienta.
class LiveProxy {
  LiveProxy._(this._server, this._target, this.traffic);

  static Future<LiveProxy> start(Uri target, {Traffic? traffic}) async {
    final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final proxy = LiveProxy._(server, target, traffic);
    server.listen(proxy._accept);
    return proxy;
  }

  final ServerSocket _server;
  final Uri _target;
  final Traffic? traffic;
  bool _down = false;
  final _sockets = <Socket>{};
  Duration latency = Duration.zero;

  Uri get uri => _target.replace(host: '127.0.0.1', port: _server.port);

  Future<void> _accept(Socket client) async {
    if (_down) {
      client.destroy();
      return;
    }
    final Socket upstream;
    try {
      upstream = await Socket.connect(_target.host, _target.port);
    } on SocketException {
      client.destroy();
      return;
    }
    _sockets.addAll([client, upstream]);
    final recorder = traffic?._connection();
    void close() {
      client.destroy();
      upstream.destroy();
      _sockets
        ..remove(client)
        ..remove(upstream);
    }

    var sent = Future<void>.value();
    client.listen(
      (chunk) {
        final data = recorder == null ? chunk : recorder.fromClient(chunk);
        if (latency == Duration.zero) {
          upstream.add(data);
          return;
        }
        sent = sent.then(
          (_) => Future<void>.delayed(latency, () {
            if (_sockets.contains(upstream)) upstream.add(data);
          }),
        );
      },
      onDone: close,
      onError: (Object _) => close(),
    );
    upstream.listen(
      (data) {
        recorder?.fromServer(data);
        client.add(data);
      },
      onDone: close,
      onError: (Object _) => close(),
    );
  }

  void cut() {
    _down = true;
    for (final socket in _sockets.toList()) {
      socket.destroy();
    }
    _sockets.clear();
  }

  void restore() => _down = false;

  Future<void> close() async {
    cut();
    await _server.close();
  }
}

/// Zapisany ruch pośrednika [LiveProxy]: tekst HTTP i treść ramek WebSocket.
class Traffic {
  /// Żądania i odpowiedzi HTTP (bajty jako latin1) oraz ramki WebSocket (UTF-8).
  final records = <String>[];

  /// Ramki WebSocket od klienta (np. wywołania metod DDP).
  final clientFrames = <String>[];

  _TrafficConnection _connection() => _TrafficConnection(this);

  /// Zapisy, w których występuje [text] (w JSON-ie także jako sekwencje `\uXXXX`).
  List<String> containing(String text) {
    final escaped = jsonEncode(text);
    final inner = escaped.substring(1, escaped.length - 1);
    final ascii = inner.replaceAllMapped(
      RegExp(r'[^\x00-\x7f]'),
      (m) => '\\u${m[0]!.codeUnitAt(0).toRadixString(16).padLeft(4, '0')}',
    );
    return [
      for (final r in records)
        if (r.contains(text) ||
            r.contains(inner) ||
            r.contains(ascii) ||
            r.contains(latin1.decode(utf8.encode(text))))
          r,
    ];
  }
}

final class _TrafficConnection {
  _TrafficConnection(this._traffic);

  final Traffic _traffic;
  bool _upgraded = false;
  final _client = _FrameReader();
  final _server = _FrameReader();

  static final _compression = RegExp(
    '^(accept-encoding|sec-websocket-extensions):[^\\r\\n]*\\r\\n',
    caseSensitive: false,
    multiLine: true,
  );

  List<int> fromClient(List<int> data) {
    if (_upgraded) {
      for (final frame in _client.add(data)) {
        _traffic.records.add(frame);
        _traffic.clientFrames.add(frame);
      }
      return data;
    }
    final text = latin1.decode(data).replaceAll(_compression, '');
    _traffic.records.add(text);
    return latin1.encode(text);
  }

  void fromServer(List<int> data) {
    var frames = data;
    if (!_upgraded) {
      final text = latin1.decode(data);
      _traffic.records.add(text);
      if (!text.startsWith('HTTP/1.1 101')) return;
      _upgraded = true;
      // Ramki mogą przyjść w tym samym kawałku co odpowiedź 101.
      final end = text.indexOf('\r\n\r\n');
      if (end < 0 || end + 4 == data.length) return;
      frames = data.sublist(end + 4);
    }
    _traffic.records.addAll(_server.add(frames));
  }
}

/// Składa ramki WebSocket (RFC 6455) i zdejmuje maskę; zwraca treść pełnych wiadomości.
final class _FrameReader {
  final _buffer = <int>[];
  final _message = <int>[];

  List<String> add(List<int> data) {
    _buffer.addAll(data);
    final out = <String>[];
    while (true) {
      if (_buffer.length < 2) break;
      final fin = _buffer[0] & 0x80 != 0;
      final opcode = _buffer[0] & 0x0f;
      final masked = _buffer[1] & 0x80 != 0;
      var length = _buffer[1] & 0x7f;
      var offset = 2;
      if (length == 126) {
        if (_buffer.length < 4) break;
        length = (_buffer[2] << 8) | _buffer[3];
        offset = 4;
      } else if (length == 127) {
        if (_buffer.length < 10) break;
        length = 0;
        for (var i = 2; i < 10; i++) {
          length = (length << 8) | _buffer[i];
        }
        offset = 10;
      }
      final maskAt = offset;
      if (masked) offset += 4;
      if (_buffer.length < offset + length) break;
      final payload = _buffer.sublist(offset, offset + length);
      if (masked) {
        for (var i = 0; i < payload.length; i++) {
          payload[i] ^= _buffer[maskAt + i % 4];
        }
      }
      _buffer.removeRange(0, offset + length);
      // Ramki sterujące (ping, pong, zamknięcie) bez treści wiadomości.
      if (opcode >= 0x8) continue;
      _message.addAll(payload);
      if (fin) {
        out.add(utf8.decode(_message, allowMalformed: true));
        _message.clear();
      }
    }
    return out;
  }
}

/// Liczy wywołania REST (np. żeby sprawdzić, że zdarzenia dotarły bez uzupełniania).
class CountingRest implements RcRestApi {
  CountingRest(this._inner);

  final RcRestApi _inner;
  final calls = <String, int>{};

  int count(String method) => calls[method] ?? 0;

  /// Wywołania uzupełniające pokoje.
  int get syncCalls =>
      count('history') + count('updatedMessages') + count('deletedMessages');

  T _count<T>(String method, T Function() call) {
    calls[method] = count(method) + 1;
    return call();
  }

  @override
  Session get session => _inner.session;

  @override
  Future<Me> me() => _count('me', _inner.me);

  @override
  Future<void> logout() => _count('logout', _inner.logout);

  @override
  Future<Delta<Subscription>> subscriptions({DateTime? updatedSince}) => _count(
    'subscriptions',
    () => _inner.subscriptions(updatedSince: updatedSince),
  );

  @override
  Future<Delta<Room>> rooms({DateTime? updatedSince}) =>
      _count('rooms', () => _inner.rooms(updatedSince: updatedSince));

  @override
  Future<Room> room(String rid) => _count('room', () => _inner.room(rid));

  @override
  Future<HistoryPage> history(
    String rid, {
    int count = 50,
    String? older,
    String? newer,
    String? aroundId,
  }) => _count(
    older == null ? 'history' : 'historyOlder',
    () => _inner.history(
      rid,
      count: count,
      older: older,
      newer: newer,
      aroundId: aroundId,
    ),
  );

  @override
  Future<MessageChangesPage> updatedMessages(
    String rid, {
    required String cursor,
    int count = 100,
  }) => _count(
    'updatedMessages',
    () => _inner.updatedMessages(rid, cursor: cursor, count: count),
  );

  @override
  Future<MessageChangesPage> deletedMessages(
    String rid, {
    required String cursor,
    int count = 100,
  }) => _count(
    'deletedMessages',
    () => _inner.deletedMessages(rid, cursor: cursor, count: count),
  );

  @override
  Future<Message?> message(String id) =>
      _count('message', () => _inner.message(id));

  @override
  Future<Message> sendMessage({
    required String id,
    required String rid,
    required String text,
    String? threadId,
    bool showInChannel = false,
  }) => _count(
    'sendMessage',
    () => _inner.sendMessage(
      id: id,
      rid: rid,
      text: text,
      threadId: threadId,
      showInChannel: showInChannel,
    ),
  );

  @override
  Future<Message> updateMessage({
    required String rid,
    required String id,
    required String text,
  }) => _count(
    'updateMessage',
    () => _inner.updateMessage(rid: rid, id: id, text: text),
  );

  @override
  Future<void> deleteMessage({required String rid, required String id}) =>
      _count('deleteMessage', () => _inner.deleteMessage(rid: rid, id: id));

  @override
  Future<void> react({
    required String id,
    required String emoji,
    required bool add,
  }) => _count('react', () => _inner.react(id: id, emoji: emoji, add: add));

  @override
  Future<void> markRead(String rid, {bool includeThreads = false}) => _count(
    'markRead',
    () => _inner.markRead(rid, includeThreads: includeThreads),
  );

  @override
  Future<void> markUnread(String rid) =>
      _count('markUnread', () => _inner.markUnread(rid));

  @override
  Future<void> setFavorite(String rid, {required bool favorite}) =>
      _count('setFavorite', () => _inner.setFavorite(rid, favorite: favorite));

  @override
  Future<void> hideRoom(String rid) =>
      _count('hideRoom', () => _inner.hideRoom(rid));

  @override
  Future<Room> createDirectMessage(List<String> usernames) => _count(
    'createDirectMessage',
    () => _inner.createDirectMessage(usernames),
  );

  @override
  Future<({List<UserRef> users, List<Room> rooms})> spotlight(
    String query, {
    RcCancelToken? cancel,
  }) => _count('spotlight', () => _inner.spotlight(query, cancel: cancel));

  @override
  Future<Map<String, Set<String>>> permissions() =>
      _count('permissions', _inner.permissions);

  @override
  Future<ServerLicense> license() => _count('license', _inner.license);

  @override
  Future<Map<String, UserPresence>> presence(Set<String> userIds) =>
      _count('presence', () => _inner.presence(userIds));

  @override
  Future<void> setStatus(UserPresence status, {String? text}) =>
      _count('setStatus', () => _inner.setStatus(status, text: text));

  @override
  Future<void> setPreferences(Json preferences) =>
      _count('setPreferences', () => _inner.setPreferences(preferences));

  // --- Pliki i emoji (f3-pliki) ---

  @override
  Future<UploadedFile> uploadMedia(
    String rid, {
    required String fileName,
    required int length,
    required Stream<List<int>> Function() read,
    String? mimeType,
    void Function(int sent, int total)? onProgress,
    RcCancelToken? cancel,
  }) => _count(
    'uploadMedia',
    () => _inner.uploadMedia(
      rid,
      fileName: fileName,
      length: length,
      read: read,
      mimeType: mimeType,
      onProgress: onProgress,
      cancel: cancel,
    ),
  );

  @override
  Future<Message> confirmMedia(
    String rid,
    String fileId, {
    String? text,
    String? description,
    String? threadId,
    String? fileName,
  }) => _count(
    'confirmMedia',
    () => _inner.confirmMedia(
      rid,
      fileId,
      text: text,
      description: description,
      threadId: threadId,
      fileName: fileName,
    ),
  );

  @override
  Future<CustomEmojiChanges> customEmojis({DateTime? updatedSince}) => _count(
    'customEmojis',
    () => _inner.customEmojis(updatedSince: updatedSince),
  );

  // --- Wątki, dyskusje i operacje na wiadomościach ---

  @override
  Future<MessagePage> threadMessages(
    String threadId, {
    int count = 50,
    int offset = 0,
    bool newestFirst = true,
  }) => _count(
    'threadMessages',
    () => _inner.threadMessages(
      threadId,
      count: count,
      offset: offset,
      newestFirst: newestFirst,
    ),
  );

  @override
  Future<ThreadChanges> threadChanges(
    String threadId, {
    required DateTime since,
  }) => _count(
    'threadChanges',
    () => _inner.threadChanges(threadId, since: since),
  );

  @override
  Future<MessagePage> threads(
    String rid, {
    ThreadFilter filter = ThreadFilter.all,
    String? text,
    int count = 25,
    int offset = 0,
  }) => _count(
    'threads',
    () => _inner.threads(
      rid,
      filter: filter,
      text: text,
      count: count,
      offset: offset,
    ),
  );

  @override
  Future<void> readThread(String threadId) =>
      _count('readThread', () => _inner.readThread(threadId));

  @override
  Future<void> followThread(String threadId, {required bool follow}) => _count(
    'followThread',
    () => _inner.followThread(threadId, follow: follow),
  );

  @override
  Future<void> pinMessage(String messageId, {required bool pinned}) =>
      _count('pinMessage', () => _inner.pinMessage(messageId, pinned: pinned));

  @override
  Future<void> starMessage(String messageId, {required bool starred}) => _count(
    'starMessage',
    () => _inner.starMessage(messageId, starred: starred),
  );

  @override
  Future<void> markUnreadFrom(String messageId) =>
      _count('markUnreadFrom', () => _inner.markUnreadFrom(messageId));

  @override
  Future<void> reportMessage(String messageId, String description) => _count(
    'reportMessage',
    () => _inner.reportMessage(messageId, description),
  );

  @override
  Future<MessagePage> pinnedMessages(
    String rid, {
    int count = 25,
    int offset = 0,
  }) => _count(
    'pinnedMessages',
    () => _inner.pinnedMessages(rid, count: count, offset: offset),
  );

  @override
  Future<MessagePage> starredMessages(
    String rid, {
    int count = 25,
    int offset = 0,
  }) => _count(
    'starredMessages',
    () => _inner.starredMessages(rid, count: count, offset: offset),
  );

  @override
  Future<MessagePage> mentionedMessages(
    String rid, {
    int count = 25,
    int offset = 0,
  }) => _count(
    'mentionedMessages',
    () => _inner.mentionedMessages(rid, count: count, offset: offset),
  );

  @override
  Future<MessagePage> searchMessages(
    String rid,
    String text, {
    int count = 25,
    int offset = 0,
  }) => _count(
    'searchMessages',
    () => _inner.searchMessages(rid, text, count: count, offset: offset),
  );

  @override
  Future<Room> createDiscussion({
    required String parentRid,
    required String name,
    String? parentMessageId,
    String? reply,
    List<String> users = const [],
  }) => _count(
    'createDiscussion',
    () => _inner.createDiscussion(
      parentRid: parentRid,
      name: name,
      parentMessageId: parentMessageId,
      reply: reply,
      users: users,
    ),
  );

  @override
  Future<DiscussionPage> discussions(
    String rid, {
    int count = 25,
    int offset = 0,
  }) => _count(
    'discussions',
    () => _inner.discussions(rid, count: count, offset: offset),
  );

  // --- Pokoje, członkowie i preferencje (zadanie f4-pokoje) ---

  @override
  Future<void> openRoom(String rid) =>
      _count('openRoom', () => _inner.openRoom(rid));

  @override
  Future<void> leaveRoom(String rid) =>
      _count('leaveRoom', () => _inner.leaveRoom(rid));

  @override
  Future<void> joinRoom(String rid, {String? joinCode}) =>
      _count('joinRoom', () => _inner.joinRoom(rid, joinCode: joinCode));

  @override
  Future<Room> createRoom(CreateRoomRequest request) =>
      _count('createRoom', () => _inner.createRoom(request));

  @override
  Future<bool> roomNameExists(String name) =>
      _count('roomNameExists', () => _inner.roomNameExists(name));

  @override
  Future<Subscription?> subscription(String rid) =>
      _count('subscription', () => _inner.subscription(rid));

  @override
  Future<void> saveRoomSettings(String rid, RoomSettingsChange change) =>
      _count('saveRoomSettings', () => _inner.saveRoomSettings(rid, change));

  @override
  Future<MemberPage> roomMembers(
    String rid,
    RoomType type, {
    String filter = '',
    List<String> statuses = const [],
    int offset = 0,
    int count = 50,
  }) => _count(
    'roomMembers',
    () => _inner.roomMembers(
      rid,
      type,
      filter: filter,
      statuses: statuses,
      offset: offset,
      count: count,
    ),
  );

  @override
  Future<void> setRoomRole(
    String rid,
    RoomType type,
    String userId,
    RoomRole role, {
    required bool granted,
  }) => _count(
    'setRoomRole',
    () => _inner.setRoomRole(rid, type, userId, role, granted: granted),
  );

  @override
  Future<void> inviteToRoom(String rid, RoomType type, String userId) =>
      _count('inviteToRoom', () => _inner.inviteToRoom(rid, type, userId));

  @override
  Future<void> kickFromRoom(String rid, RoomType type, String userId) =>
      _count('kickFromRoom', () => _inner.kickFromRoom(rid, type, userId));

  @override
  Future<FilePage> roomFiles(
    String rid,
    RoomType type, {
    String? typeGroup,
    String? name,
    int offset = 0,
    int count = 50,
  }) => _count(
    'roomFiles',
    () => _inner.roomFiles(
      rid,
      type,
      typeGroup: typeGroup,
      name: name,
      offset: offset,
      count: count,
    ),
  );

  @override
  Future<void> saveRoomNotifications(
    String rid,
    RoomNotificationSettings settings,
  ) => _count(
    'saveRoomNotifications',
    () => _inner.saveRoomNotifications(rid, settings),
  );

  // --- Profil, 2FA, katalog i zaproszenia (zadanie f5-profil) ---

  @override
  Future<UserProfile> profile() => _count('profile', _inner.profile);

  @override
  Future<UserProfile> updateProfile(
    ProfileChange change, {
    TwoFactorCode? twoFactor,
  }) => _count(
    'updateProfile',
    () => _inner.updateProfile(change, twoFactor: twoFactor),
  );

  @override
  Future<bool> usernameAvailable(String username) =>
      _count('usernameAvailable', () => _inner.usernameAvailable(username));

  @override
  Future<void> setAvatarFromFile({
    required String fileName,
    required int length,
    required Stream<List<int>> Function() read,
    String? mimeType,
    void Function(int sent, int total)? onProgress,
    RcCancelToken? cancel,
  }) => _count(
    'setAvatarFromFile',
    () => _inner.setAvatarFromFile(
      fileName: fileName,
      length: length,
      read: read,
      mimeType: mimeType,
      onProgress: onProgress,
      cancel: cancel,
    ),
  );

  @override
  Future<void> setAvatarFromUrl(Uri url) =>
      _count('setAvatarFromUrl', () => _inner.setAvatarFromUrl(url));

  @override
  Future<void> resetAvatar() => _count('resetAvatar', _inner.resetAvatar);

  @override
  Future<TotpSetup> enableTotp({TwoFactorCode? twoFactor}) =>
      _count('enableTotp', () => _inner.enableTotp(twoFactor: twoFactor));

  @override
  Future<List<String>> verifyTotp(String code, {TwoFactorCode? twoFactor}) =>
      _count('verifyTotp', () => _inner.verifyTotp(code, twoFactor: twoFactor));

  @override
  Future<bool> disableTotp(String code) =>
      _count('disableTotp', () => _inner.disableTotp(code));

  @override
  Future<List<String>> regenerateBackupCodes(String code) =>
      _count('regenerateBackupCodes', () => _inner.regenerateBackupCodes(code));

  @override
  Future<int> backupCodesRemaining() =>
      _count('backupCodesRemaining', _inner.backupCodesRemaining);

  @override
  Future<void> enableEmailTwoFactor() =>
      _count('enableEmailTwoFactor', _inner.enableEmailTwoFactor);

  @override
  Future<void> disableEmailTwoFactor({TwoFactorCode? twoFactor}) => _count(
    'disableEmailTwoFactor',
    () => _inner.disableEmailTwoFactor(twoFactor: twoFactor),
  );

  @override
  Future<DirectoryPage> directory(
    DirectoryType type, {
    String text = '',
    DirectorySort sort = DirectorySort.byName,
    int offset = 0,
    int count = 25,
  }) => _count(
    'directory',
    () => _inner.directory(
      type,
      text: text,
      sort: sort,
      offset: offset,
      count: count,
    ),
  );

  @override
  Future<Invite> createInvite(String rid, {int days = 1, int maxUses = 0}) =>
      _count(
        'createInvite',
        () => _inner.createInvite(rid, days: days, maxUses: maxUses),
      );

  @override
  Future<InviteRoom> useInvite(String token) =>
      _count('useInvite', () => _inner.useInvite(token));
}

// --- Porównanie z REST -----------------------------------------------------------

/// Pełna historia pokoju (oś, bez odpowiedzi w wątkach) z REST: id → kształt.
Future<Map<String, String>> fullHistory(RcRestApi rest, String rid) async {
  final all = <String, String>{};
  String? older;
  var pages = 0;
  do {
    final page = await rest.history(rid, count: 100, older: older);
    for (final m in page.messages) {
      all[m.id] = messageShape(m);
    }
    older = page.messages.isEmpty ? null : page.older;
    if (++pages > 50) throw StateError('za dużo stron historii');
  } while (older != null);
  return all;
}

String messageShape(Message m) {
  final reactions = [
    for (final e in m.reactions.entries)
      '${e.key}:${([...e.value.usernames]..sort()).join(',')}',
  ]..sort();
  return [
    m.systemType ?? '-',
    m.text,
    m.updatedAt?.millisecondsSinceEpoch,
    m.editedAt?.millisecondsSinceEpoch,
    'tcount=${m.threadCount}',
    reactions.join(' '),
  ].join(' | ');
}

Future<String?> timelineProblem(
  LiveClient a,
  RcRestApi rest,
  String rid,
) async {
  while (await a.account.messages.loadOlder(rid)) {}
  final timeline = await a.account.messages.watchTimeline(rid).first;
  final unsent = [
    for (final m in timeline)
      if (m.delivery != DeliveryStatus.sent) '${m.text} (${m.delivery.name})',
  ];
  if (unsent.isNotEmpty) return 'niewysłane: $unsent';
  final local = {for (final m in timeline) m.id: messageShape(m)};
  final remote = await fullHistory(rest, rid);
  final problems = <String>[
    for (final id in remote.keys)
      if (!local.containsKey(id)) 'brak $id: ${remote[id]}',
    for (final id in local.keys)
      if (!remote.containsKey(id)) 'nadmiar $id: ${local[id]}',
    for (final id in remote.keys)
      if (local.containsKey(id) && local[id] != remote[id])
        'różnica $id: lokalnie ${local[id]}, serwer ${remote[id]}',
  ];
  return problems.isEmpty ? null : problems.take(10).join('\n');
}

/// Czeka, aż [problem] zwróci null; po [timeout] test pada z ostatnim opisem.
Future<void> eventually(
  String what,
  Future<String?> Function() problem, {
  Duration timeout = liveWait,
  List<String>? logs,
}) async {
  final deadline = DateTime.now().add(timeout);
  while (true) {
    final last = await problem();
    if (last == null) return;
    if (DateTime.now().isAfter(deadline)) {
      fail(
        '$what po ${timeout.inSeconds} s: $last'
        '${logs == null ? '' : '\nLog DDP:\n${logs.join('\n')}'}',
      );
    }
    await Future<void>.delayed(const Duration(milliseconds: 200));
  }
}

// --- Żądania spoza kontraktu -----------------------------------------------------

class HttpError implements Exception {
  HttpError(this.status, this.message);
  final int status;
  final String message;

  @override
  String toString() => 'HTTP $status: $message';
}

/// POST na `api/v1/<endpoint>`. Treść żądania nie trafia do błędów (mogłaby zawierać dane konta).
Future<Json> rawPost(Session session, String endpoint, Json body) async {
  final http = HttpClient();
  try {
    final request = await http.postUrl(apiUri(session.baseUrl, endpoint));
    request.headers
      ..contentType = ContentType.json
      ..set('X-User-Id', session.userId)
      ..set('X-Auth-Token', session.authToken);
    request.write(jsonEncode(body));
    final response = await request.close();
    final text = await response.transform(utf8.decoder).join();
    final json = text.isEmpty
        ? const <String, Object?>{}
        : jsonDecode(text) as Json;
    if (response.statusCode >= 300 || json['success'] == false) {
      throw HttpError(response.statusCode, '$endpoint: ${json['error']}');
    }
    return json;
  } finally {
    http.close(force: true);
  }
}

Future<void> deleteGroup(Session? bob, String rid, Set<String> groups) async {
  if (bob == null || !groups.remove(rid)) return;
  try {
    await rawPost(bob, 'groups.delete', {'roomId': rid});
  } on Object catch (error) {
    // ignore: avoid_print
    print('Nie udało się usunąć grupy $rid: $error');
  }
}
