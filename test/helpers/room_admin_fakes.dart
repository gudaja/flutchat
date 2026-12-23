import 'dart:async';

import 'package:flutchat/src/permissions/permissions.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:rc_core/rc_core.dart';

// Atrapy operacji na pokojach i preferencji (zadanie f4-pokoje).

const adminMe = Me(id: 'me', username: 'ja', name: 'Ja', roles: ['user']);

RoomEntry roomEntry(
  String rid, {
  RoomType type = RoomType.channel,
  String? name,
  String? fname,
  List<String> roles = const [],
  bool favorite = false,
  bool open = true,
  bool alert = false,
  int unread = 0,
  bool hideUnreadStatus = false,
  DateTime? lastMessageAt,
  Room? room,
  bool withRoom = true,
}) => RoomEntry(
  subscription: Subscription(
    id: 'sub-$rid',
    rid: rid,
    type: type,
    name: name ?? rid,
    friendlyName: fname,
    roles: roles,
    favorite: favorite,
    open: open,
    alert: alert,
    unread: unread,
    hideUnreadStatus: hideUnreadStatus,
  ),
  room: !withRoom
      ? null
      : room ??
            Room(
              id: rid,
              type: type,
              name: name ?? rid,
              friendlyName: fname,
              lastMessageAt: lastMessageAt,
            ),
);

/// Uprawnienia jak na domyślnym serwerze (research/01 §7.3), do testów reguł i cubitów.
const defaultPermissions = Permissions({
  'edit-room': {'admin', 'owner', 'moderator'},
  'set-readonly': {'admin', 'owner'},
  'set-react-when-readonly': {'admin', 'owner'},
  'archive-room': {'admin', 'owner'},
  'unarchive-room': {'admin', 'owner'},
  'delete-c': {'admin', 'owner'},
  'delete-p': {'admin', 'owner'},
  'set-owner': {'admin', 'owner'},
  'set-moderator': {'admin', 'owner'},
  'set-leader': {'admin', 'owner'},
  'remove-user': {'admin', 'owner', 'moderator'},
  'add-user-to-joined-room': {'admin', 'owner', 'moderator'},
  'add-user-to-any-c-room': {'admin'},
  'add-user-to-any-p-room': {'admin'},
  'view-broadcast-member-list': {'admin', 'owner', 'moderator'},
  'create-c': {'admin', 'user', 'bot', 'app'},
  'create-p': {'admin', 'user', 'bot', 'app'},
  'leave-c': {'admin', 'user', 'bot', 'anonymous', 'app'},
  'leave-p': {'admin', 'user', 'bot', 'anonymous', 'app'},
  'preview-c-room': {'admin', 'user'},
  'join-without-join-code': {'admin', 'bot', 'app'},
});

/// [defaultPermissions] bez podanych uprawnień.
Permissions permissionsWithout(Set<String> ids) => Permissions({
  for (final MapEntry(:key, :value) in defaultPermissions.roles.entries)
    if (!ids.contains(key)) key: value,
});

/// Źródło uprawnień sterowane z testu (zamiast `PermissionsCubit`).
class FakePermissions implements StateStreamable<Permissions> {
  FakePermissions([this._state = defaultPermissions]);

  Permissions _state;
  final _controller = StreamController<Permissions>.broadcast(sync: true);

  void set(Permissions value) {
    _state = value;
    _controller.add(value);
  }

  @override
  Permissions get state => _state;

  @override
  Stream<Permissions> get stream => _controller.stream;
}

/// Repozytorium pokoi: pozycje sterowane z testu, wywołania zapisywane, błędy i bramki.
class RecordingRoomRepository implements RoomRepository {
  final _changes = StreamController<void>.broadcast(sync: true);
  final entries = <String, RoomEntry>{};
  final calls = <String>[];
  final errors = <String, RcException>{};
  final gates = <String, Completer<void>>{};

  void put(RoomEntry entry) {
    entries[entry.rid] = entry;
    _changes.add(null);
  }

  void drop(String rid) {
    entries.remove(rid);
    _changes.add(null);
  }

  Future<void> _call(String name, String rid) async {
    calls.add('$name $rid');
    await gates[name]?.future;
    if (errors.remove(name) case final RcException error) throw error;
  }

  @override
  Stream<List<RoomEntry>> watchRooms({bool includeHidden = false}) async* {
    yield entries.values.toList();
    yield* _changes.stream.map((_) => entries.values.toList());
  }

  @override
  Stream<RoomEntry?> watchRoom(String rid) async* {
    yield entries[rid];
    yield* _changes.stream.map((_) => entries[rid]);
  }

  @override
  Future<void> markRead(String rid, {bool includeThreads = false}) =>
      _call('markRead', rid);

  @override
  Future<void> markUnread(String rid) => _call('markUnread', rid);

  @override
  Future<void> setFavorite(String rid, {required bool favorite}) =>
      _call('setFavorite:$favorite', rid);

  @override
  Future<void> hide(String rid) => _call('hide', rid);

  @override
  Future<String> openDirectMessage(List<String> usernames) async => 'dm';
}

/// [RoomOperations] w pamięci: odpowiedzi i błędy ustawia test, wywołania są zapisywane.
/// [gates] wstrzymują odpowiedź danej metody (klucz: nazwa metody), np. do wyścigów.
class FakeRoomOperations implements RoomOperations {
  final calls = <String>[];
  final errors = <String, RcException>{};
  final gates = <String, Completer<void>>{};

  /// Kolejne bramki dla kolejnych wywołań metody (pierwsze wywołanie czeka na pierwszą).
  final queuedGates = <String, List<Completer<void>>>{};

  final rooms = <String, Room>{};
  final memberLists = <String, List<RoomMember>>{};
  final fileLists = <String, List<RoomFile>>{};
  final history = <String, List<Message>>{};
  final existingNames = <String>{};
  final notifications = <String, RoomNotificationSettings>{};
  String createdRid = 'nowy';

  Future<void> _call(String method, String args) async {
    calls.add(args.isEmpty ? method : '$method $args');
    final queue = queuedGates[method];
    if (queue != null && queue.isNotEmpty) {
      await queue.removeAt(0).future;
    }
    await gates[method]?.future;
    if (errors.remove(method) case final RcException error) throw error;
  }

  @override
  Future<void> reopen(String rid) => _call('reopen', rid);

  @override
  Future<void> leave(String rid, {bool forgetHistory = false}) =>
      _call('leave', forgetHistory ? '$rid forget' : rid);

  @override
  Future<void> join(String rid, {String? joinCode}) =>
      _call('join', '$rid ${joinCode ?? ''}'.trim());

  @override
  Future<String> create(CreateRoomRequest request) async {
    await _call('create', request.toString());
    lastCreate = request;
    return createdRid;
  }

  CreateRoomRequest? lastCreate;

  @override
  Future<bool> nameExists(String name) async {
    await _call('nameExists', name);
    return existingNames.contains(name);
  }

  @override
  Future<Room> fetchRoom(String rid) async {
    await _call('fetchRoom', rid);
    return rooms[rid] ??
        (throw const RcForbiddenException('brak', code: 'error-not-allowed'));
  }

  @override
  Future<HistoryPage> previewHistory(
    String rid, {
    String? older,
    int count = 50,
  }) async {
    await _call('previewHistory', '$rid ${older ?? ''}'.trim());
    final all = history[rid] ?? const [];
    final start = older == null ? 0 : int.parse(older);
    final page = all.skip(start).take(count).toList();
    final next = start + count;
    return (
      messages: page,
      older: next < all.length ? '$next' : null,
      newer: null,
    );
  }

  @override
  Future<void> saveSettings(String rid, RoomSettingsChange change) async {
    await _call('saveSettings', '$rid ${change.toJson()}');
    final room = rooms[rid];
    if (room != null) {
      rooms[rid] = room.copyWith(
        topic: change.topic ?? room.topic,
        description: change.description ?? room.description,
        announcement: change.announcement ?? room.announcement,
        name: change.name ?? room.name,
      );
    }
  }

  @override
  Future<MemberPage> members(
    String rid, {
    String filter = '',
    MemberStatusFilter status = MemberStatusFilter.all,
    int offset = 0,
    int count = 50,
  }) async {
    await _call('members', '$rid "$filter" ${status.name} $offset');
    final all = [
      for (final m in memberLists[rid] ?? const <RoomMember>[])
        if ((filter.isEmpty || (m.user.username ?? '').contains(filter)) &&
            (status == MemberStatusFilter.all ||
                m.status != UserPresence.offline))
          m,
    ];
    return (members: all.skip(offset).take(count).toList(), total: all.length);
  }

  @override
  Future<void> setRole(
    String rid,
    String userId,
    RoomRole role, {
    required bool granted,
  }) => _call('setRole', '$rid $userId ${role.id} $granted');

  @override
  Future<void> invite(String rid, List<String> userIds) =>
      _call('invite', '$rid ${userIds.join(',')}');

  @override
  Future<void> kick(String rid, String userId) => _call('kick', '$rid $userId');

  @override
  Future<FilePage> files(
    String rid, {
    RoomFileType type = RoomFileType.all,
    String? name,
    int offset = 0,
    int count = 50,
  }) async {
    await _call('files', '$rid ${type.name} ${name ?? ''} $offset');
    final all = [
      for (final f in fileLists[rid] ?? const <RoomFile>[])
        if ((type.typeGroup == null ||
                (f.type ?? '').startsWith('${type.typeGroup}/')) &&
            (name == null || f.name.contains(name)))
          f,
    ];
    return (files: all.skip(offset).take(count).toList(), total: all.length);
  }

  @override
  Future<RoomNotificationSettings> notificationSettings(String rid) async =>
      notifications[rid] ?? const RoomNotificationSettings();

  @override
  Future<void> saveNotifications(
    String rid,
    RoomNotificationSettings settings,
  ) async {
    await _call('saveNotifications', rid);
    notifications[rid] = settings;
  }
}

/// [PreferencesRepository] w pamięci: zmiany przychodzą od razu, błąd z [error].
class FakePreferencesRepository implements PreferencesRepository {
  FakePreferencesRepository([
    UserPreferences preferences = UserPreferences.empty,
  ]) : _preferences = preferences;

  UserPreferences _preferences;
  OwnStatus _status = const OwnStatus();
  final _prefsChanges = StreamController<UserPreferences>.broadcast(sync: true);
  final _statusChanges = StreamController<OwnStatus>.broadcast(sync: true);
  final calls = <String>[];
  RcException? error;
  Completer<void>? gate;

  /// Zmiana z serwera (np. z innego urządzenia).
  void serverChange(Json changes) {
    _preferences = _preferences.merge(changes);
    _prefsChanges.add(_preferences);
  }

  @override
  UserPreferences get preferences => _preferences;

  @override
  OwnStatus get status => _status;

  @override
  Stream<UserPreferences> watchPreferences() async* {
    yield _preferences;
    yield* _prefsChanges.stream;
  }

  @override
  Stream<OwnStatus> watchStatus() async* {
    yield _status;
    yield* _statusChanges.stream;
  }

  @override
  Future<void> updatePreferences(Map<String, Object?> changes) async {
    calls.add('update $changes');
    final before = _preferences;
    _preferences = _preferences.merge(changes);
    _prefsChanges.add(_preferences);
    await gate?.future;
    if (error case final RcException failure) {
      error = null;
      _preferences = before;
      _prefsChanges.add(_preferences);
      throw failure;
    }
  }

  @override
  Future<void> setStatus(UserPresence presence, {String? text}) async {
    calls.add('status ${presence.name} ${text ?? ''}'.trim());
    if (error case final RcException failure) {
      error = null;
      throw failure;
    }
    _status = _status.copyWith(presence: presence, text: text);
    _statusChanges.add(_status);
  }

  @override
  Future<void> refresh() async => calls.add('refresh');
}
