import 'package:freezed_annotation/freezed_annotation.dart' show immutable;
import 'package:rc_core/src/json.dart';
import 'package:rc_core/src/models/room.dart';

// Katalog serwera (zadanie f5-profil, SRCH-03): `GET directory`.

/// Co przeglądamy w katalogu.
enum DirectoryType {
  channels,
  users,
  teams;

  /// Wartość `Accounts_Directory_DefaultView`; nieznana daje kanały.
  static DirectoryType parse(Object? value) => switch (value) {
    'users' => users,
    'teams' => teams,
    _ => channels,
  };

  /// Pola, po których serwer sortuje ten rodzaj (`browseChannelsMethod`). Inne pole serwer
  /// odrzuca błędem „Please verify the parameters”.
  Set<DirectorySortField> get sortFields => switch (this) {
    channels || teams => const {
      DirectorySortField.name,
      DirectorySortField.createdAt,
      DirectorySortField.usersCount,
      DirectorySortField.lastMessage,
    },
    users => const {
      DirectorySortField.name,
      DirectorySortField.username,
      DirectorySortField.email,
      DirectorySortField.createdAt,
    },
  };
}

/// Pole sortowania katalogu; [key] to nazwa na serwerze.
enum DirectorySortField {
  name('name'),
  username('username'),

  /// Tylko z uprawnieniem `view-full-other-user-info` (bez niego adresów nie ma w wynikach).
  email('email'),
  createdAt('createdAt'),
  usersCount('usersCount'),
  lastMessage('lastMessage');

  const DirectorySortField(this.key);

  final String key;
}

/// Sortowanie katalogu.
@immutable
final class DirectorySort {
  const DirectorySort(this.field, {this.ascending = true});

  /// Domyślne sortowanie klienta web: po nazwie rosnąco. Bez parametru `sort` serwer sortuje
  /// po nazwie malejąco, więc klient zawsze go wysyła.
  static const byName = DirectorySort(DirectorySortField.name);

  final DirectorySortField field;
  final bool ascending;

  /// To samo pole w drugą stronę.
  DirectorySort get reversed => DirectorySort(field, ascending: !ascending);

  /// Wartość parametru `sort`, np. `{"name":1}`.
  String get query => '{"${field.key}":${ascending ? 1 : -1}}';

  @override
  bool operator ==(Object other) =>
      other is DirectorySort &&
      other.field == field &&
      other.ascending == ascending;

  @override
  int get hashCode => Object.hash(field, ascending);

  @override
  String toString() =>
      'DirectorySort(${field.key}, ${ascending ? 'asc' : 'desc'})';
}

/// Pozycja katalogu: użytkownik albo pokój (kanał, grupa, zespół).
@immutable
sealed class DirectoryEntry {
  const DirectoryEntry(this.id);

  final String id;
}

/// Użytkownik z katalogu.
final class DirectoryUser extends DirectoryEntry {
  const DirectoryUser({
    required String id,
    required this.username,
    this.name,
    this.nickname,
    this.bio,
    this.emails = const [],
    this.avatarETag,
    this.createdAt,
  }) : super(id);

  factory DirectoryUser.fromJson(Json json) => DirectoryUser(
    id: json['_id']! as String,
    username: json['username'] as String? ?? '',
    name: json['name'] as String?,
    nickname: json['nickname'] as String?,
    bio: json['bio'] as String?,
    emails: [
      if (json['emails'] case final List<Object?> list)
        for (final item in list)
          if (item case {'address': final String address}) address,
    ],
    avatarETag: json['avatarETag'] as String?,
    createdAt: parseRcDate(json['createdAt']),
  );

  final String username;
  final String? name;
  final String? nickname;
  final String? bio;

  /// Adresy e-mail; puste bez uprawnienia `view-full-other-user-info`.
  final List<String> emails;
  final String? avatarETag;
  final DateTime? createdAt;

  @override
  bool operator ==(Object other) =>
      other is DirectoryUser &&
      other.id == id &&
      other.username == username &&
      other.name == name &&
      other.nickname == nickname &&
      other.bio == bio &&
      _listEquals(other.emails, emails) &&
      other.avatarETag == avatarETag &&
      other.createdAt == createdAt;

  @override
  int get hashCode => Object.hash(
    id,
    username,
    name,
    nickname,
    bio,
    Object.hashAll(emails),
    avatarETag,
    createdAt,
  );

  @override
  String toString() => 'DirectoryUser($id, $username)';
}

/// Kanał, grupa albo zespół z katalogu.
final class DirectoryRoom extends DirectoryEntry {
  const DirectoryRoom({
    required String id,
    required this.type,
    this.name,
    this.friendlyName,
    this.topic,
    this.description,
    this.usersCount = 0,
    this.createdAt,
    this.lastMessageAt,
    this.teamId,
    this.teamMain = false,
    this.belongsTo,
    this.roomsCount,
    this.featured = false,
    this.archived = false,
    this.isDefault = false,
    this.parentRoomId,
    this.avatarETag,
  }) : super(id);

  factory DirectoryRoom.fromJson(Json json) => DirectoryRoom(
    id: json['_id']! as String,
    type: switch (json['t']) {
      'c' => RoomType.channel,
      'p' => RoomType.privateGroup,
      'd' => RoomType.direct,
      'l' => RoomType.omnichannel,
      _ => RoomType.unknown,
    },
    name: json['name'] as String?,
    friendlyName: json['fname'] as String?,
    topic: json['topic'] as String?,
    description: json['description'] as String?,
    usersCount: (json['usersCount'] as num?)?.toInt() ?? 0,
    createdAt: parseRcDate(json['ts']),
    lastMessageAt: switch (json['lastMessage']) {
      final Json message => parseRcDate(message['ts']),
      _ => null,
    },
    teamId: json['teamId'] as String?,
    teamMain: json['teamMain'] == true,
    belongsTo: json['belongsTo'] as String?,
    roomsCount: (json['roomsCount'] as num?)?.toInt(),
    featured: json['featured'] == true,
    archived: json['archived'] == true,
    isDefault: json['default'] == true,
    parentRoomId: json['prid'] as String?,
    avatarETag: json['avatarETag'] as String?,
  );

  final RoomType type;
  final String? name;
  final String? friendlyName;
  final String? topic;
  final String? description;
  final int usersCount;

  /// Utworzenie pokoju (`ts`).
  final DateTime? createdAt;
  final DateTime? lastMessageAt;
  final String? teamId;

  /// Główny pokój zespołu.
  final bool teamMain;

  /// Nazwa zespołu, do którego należy kanał.
  final String? belongsTo;

  /// Liczba pokoi zespołu (tylko w widoku zespołów).
  final int? roomsCount;
  final bool featured;
  final bool archived;
  final bool isDefault;
  final String? parentRoomId;
  final String? avatarETag;

  /// Nazwa do pokazania: `fname`, gdy jest, inaczej `name`.
  String get title => friendlyName ?? name ?? id;

  @override
  bool operator ==(Object other) =>
      other is DirectoryRoom &&
      other.id == id &&
      other.type == type &&
      other.name == name &&
      other.friendlyName == friendlyName &&
      other.topic == topic &&
      other.description == description &&
      other.usersCount == usersCount &&
      other.createdAt == createdAt &&
      other.lastMessageAt == lastMessageAt &&
      other.teamId == teamId &&
      other.teamMain == teamMain &&
      other.belongsTo == belongsTo &&
      other.roomsCount == roomsCount &&
      other.featured == featured &&
      other.archived == archived &&
      other.isDefault == isDefault &&
      other.parentRoomId == parentRoomId &&
      other.avatarETag == avatarETag;

  @override
  int get hashCode => Object.hashAll([
    id,
    type,
    name,
    friendlyName,
    topic,
    description,
    usersCount,
    createdAt,
    lastMessageAt,
    teamId,
    teamMain,
    belongsTo,
    roomsCount,
    featured,
    archived,
    isDefault,
    parentRoomId,
    avatarETag,
  ]);

  @override
  String toString() => 'DirectoryRoom($id, ${type.name}, $name)';
}

/// Strona katalogu: pozycje i liczba wszystkich pasujących.
typedef DirectoryPage = ({List<DirectoryEntry> entries, int total});

bool _listEquals<T>(List<T> a, List<T> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
