import 'package:freezed_annotation/freezed_annotation.dart' show immutable;
import 'package:rc_core/src/json.dart';
import 'package:rc_core/src/models/room.dart';
import 'package:rc_core/src/models/user.dart';

// Zespoły (zadanie f11-zespoly, TEAM-01…06): zespół, jego kanały i podpowiedzi.

/// Zespół (`teams.info`): id, nazwa, typ i główny pokój.
@immutable
final class Team {
  const Team({
    required this.id,
    required this.name,
    required this.roomId,
    this.private = false,
  });

  factory Team.fromJson(Json json) => Team(
    id: json['_id']! as String,
    name: json['name'] as String? ?? '',
    roomId: json['roomId']! as String,
    private: json['type'] == 1,
  );

  final String id;
  final String name;

  /// Główny pokój zespołu (`teamMain`).
  final String roomId;

  /// Zespół prywatny (`type: 1`, główny pokój jest grupą prywatną).
  final bool private;

  @override
  bool operator ==(Object other) =>
      other is Team &&
      other.id == id &&
      other.name == name &&
      other.roomId == roomId &&
      other.private == private;

  @override
  int get hashCode => Object.hash(id, name, roomId, private);

  @override
  String toString() => 'Team($id, $name)';
}

/// Kanał zespołu (`teams.listRooms`, `teams.listRoomsOfUser`, `teams.addRooms`).
@immutable
final class TeamRoom {
  const TeamRoom({
    required this.id,
    required this.name,
    this.friendlyName,
    this.type = RoomType.channel,
    this.teamId,
    this.autoJoin = false,
    this.usersCount = 0,
    this.topic,
    this.creator,
    this.isLastOwner = false,
    this.lastMessageAt,
    this.createdAt,
    this.avatarETag,
  });

  factory TeamRoom.fromJson(Json json) => TeamRoom(
    id: json['_id']! as String,
    name: json['name'] as String? ?? '',
    friendlyName: json['fname'] as String?,
    type: switch (json['t']) {
      'c' => RoomType.channel,
      'p' => RoomType.privateGroup,
      'd' => RoomType.direct,
      'l' => RoomType.omnichannel,
      _ => RoomType.unknown,
    },
    teamId: json['teamId'] as String?,
    // `teamDefault` serwer ustawia dopiero przy pierwszej zmianie (`teams.updateRoom`).
    autoJoin: json['teamDefault'] == true,
    usersCount: (json['usersCount'] as num?)?.toInt() ?? 0,
    topic: switch (json['topic']) {
      final String topic when topic.trim().isNotEmpty => topic,
      _ => null,
    },
    creator: switch (json['u']) {
      final Json user when user['_id'] is String => UserRef.fromJson(user),
      _ => null,
    },
    isLastOwner: json['isLastOwner'] == true,
    lastMessageAt: parseRcDate(json['lm']),
    createdAt: parseRcDate(json['ts']),
    avatarETag: json['avatarETag'] as String?,
  );

  final String id;
  final String name;
  final String? friendlyName;
  final RoomType type;
  final String? teamId;

  /// Nowi członkowie zespołu dołączają do kanału sami (`teamDefault`).
  final bool autoJoin;
  final int usersCount;
  final String? topic;
  final UserRef? creator;

  /// Jestem ostatnim właścicielem tego kanału (tylko `teams.listRoomsOfUser`).
  final bool isLastOwner;
  final DateTime? lastMessageAt;

  /// Utworzenie pokoju (`ts`); oryginał pokazuje je w kolumnie „Joined at”.
  final DateTime? createdAt;
  final String? avatarETag;

  bool get private => type == RoomType.privateGroup;

  /// Nazwa do pokazania: przyjazna, a bez niej techniczna.
  String get title {
    final friendly = friendlyName?.trim() ?? '';
    return friendly.isEmpty ? name : friendly;
  }

  TeamRoom copyWith({bool? autoJoin, int? usersCount}) => TeamRoom(
    id: id,
    name: name,
    friendlyName: friendlyName,
    type: type,
    teamId: teamId,
    autoJoin: autoJoin ?? this.autoJoin,
    usersCount: usersCount ?? this.usersCount,
    topic: topic,
    creator: creator,
    isLastOwner: isLastOwner,
    lastMessageAt: lastMessageAt,
    createdAt: createdAt,
    avatarETag: avatarETag,
  );

  @override
  bool operator ==(Object other) =>
      other is TeamRoom &&
      other.id == id &&
      other.name == name &&
      other.friendlyName == friendlyName &&
      other.type == type &&
      other.teamId == teamId &&
      other.autoJoin == autoJoin &&
      other.usersCount == usersCount &&
      other.topic == topic &&
      other.creator == creator &&
      other.isLastOwner == isLastOwner &&
      other.lastMessageAt == lastMessageAt &&
      other.createdAt == createdAt &&
      other.avatarETag == avatarETag;

  @override
  int get hashCode => Object.hash(
    id,
    name,
    friendlyName,
    type,
    teamId,
    autoJoin,
    usersCount,
    topic,
    creator,
    isLastOwner,
    lastMessageAt,
    createdAt,
    avatarETag,
  );

  @override
  String toString() => 'TeamRoom($id, $name, autoJoin: $autoJoin)';
}

/// Strona kanałów zespołu i ich liczba na serwerze.
typedef TeamRoomPage = ({List<TeamRoom> rooms, int total});

/// Zespół użytkownika z listy `teams.list` (TEAM-06): z liczbą kanałów (bez głównego
/// pokoju) i członków, które serwer dolicza do każdego zespołu.
@immutable
final class TeamSummary {
  const TeamSummary({
    required this.id,
    required this.name,
    required this.roomId,
    this.private = false,
    this.channels = 0,
    this.members = 0,
    this.createdAt,
  });

  factory TeamSummary.fromJson(Json json) => TeamSummary(
    id: json['_id']! as String,
    name: json['name'] as String? ?? '',
    roomId: json['roomId']! as String,
    private: json['type'] == 1,
    channels: (json['rooms'] as num?)?.toInt() ?? 0,
    members: (json['numberOfUsers'] as num?)?.toInt() ?? 0,
    createdAt: parseRcDate(json['createdAt']),
  );

  final String id;
  final String name;

  /// Główny pokój zespołu: do niego prowadzi wejście w zespół.
  final String roomId;
  final bool private;

  /// Kanały zespołu bez głównego pokoju (`Rooms.countByTeamId`).
  final int channels;
  final int members;
  final DateTime? createdAt;

  @override
  bool operator ==(Object other) =>
      other is TeamSummary &&
      other.id == id &&
      other.name == name &&
      other.roomId == roomId &&
      other.private == private &&
      other.channels == channels &&
      other.members == members &&
      other.createdAt == createdAt;

  @override
  int get hashCode =>
      Object.hash(id, name, roomId, private, channels, members, createdAt);

  @override
  String toString() => 'TeamSummary($id, $name)';
}

/// Strona zespołów użytkownika i ich liczba na serwerze.
typedef TeamSummaryPage = ({List<TeamSummary> teams, int total});

/// Filtr listy kanałów zespołu (`type` w `teams.listRooms`).
enum TeamRoomFilter { all, autoJoin }

/// Pokój, który można dodać do zespołu (`rooms.autocomplete.availableForTeams`), albo
/// zespół, do którego można przenieść kanał (`teams.autocomplete`).
@immutable
final class RoomSuggestion {
  const RoomSuggestion({
    required this.id,
    required this.name,
    this.friendlyName,
    this.type = RoomType.channel,
    this.teamMain = false,
    this.teamId,
    this.avatarETag,
  });

  factory RoomSuggestion.fromJson(Json json) => RoomSuggestion(
    id: json['_id']! as String,
    name: json['name'] as String? ?? '',
    friendlyName: json['fname'] as String?,
    type: switch (json['t']) {
      'p' => RoomType.privateGroup,
      _ => RoomType.channel,
    },
    teamMain: json['teamMain'] == true,
    teamId: json['teamId'] as String?,
    avatarETag: json['avatarETag'] as String?,
  );

  /// Id pokoju; w `teams.autocomplete` to główny pokój zespołu [teamId].
  final String id;
  final String name;
  final String? friendlyName;
  final RoomType type;
  final bool teamMain;
  final String? teamId;
  final String? avatarETag;

  String get title {
    final friendly = friendlyName?.trim() ?? '';
    return friendly.isEmpty ? name : friendly;
  }

  @override
  bool operator ==(Object other) =>
      other is RoomSuggestion &&
      other.id == id &&
      other.name == name &&
      other.friendlyName == friendlyName &&
      other.type == type &&
      other.teamMain == teamMain &&
      other.teamId == teamId &&
      other.avatarETag == avatarETag;

  @override
  int get hashCode =>
      Object.hash(id, name, friendlyName, type, teamMain, teamId, avatarETag);

  @override
  String toString() => 'RoomSuggestion($id, $name)';
}

/// Kody błędów serwera przy zespołach (`server/services/team/service.ts`, `api/v1/teams.ts`).
abstract final class TeamErrorCodes {
  static const teamNotFound = 'team-does-not-exist';
  static const invalidRoom = 'invalid-room';

  /// Kanał jest już w zespole (`teams.addRooms`).
  static const roomAlreadyInTeam = 'room-already-on-team';

  /// Dodawany kanał nie ma właściciela, a dodający nie może dodać dowolnego (`addRooms`).
  static const noOwnerChannel = 'error-no-owner-channel';
  static const roomNotOnTeam = 'room-not-on-team';
  static const memberNotFound = 'member-does-not-exist';
  static const notOnPrivateTeam = 'user-not-on-private-team';

  /// Ostatniego właściciela zespołu nie można usunąć (`teams.removeMember`, `teams.leave`).
  static const lastOwner = 'last-owner-can-not-be-removed';
  static const cannotRemoveMember = 'could-not-remove-member';
  static const teamNameExists = 'team-name-already-exists';
}
