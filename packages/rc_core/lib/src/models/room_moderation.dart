import 'package:freezed_annotation/freezed_annotation.dart' show immutable;
import 'package:rc_core/src/json.dart';
import 'package:rc_core/src/models/room_admin.dart';
import 'package:rc_core/src/models/user.dart';

// Modele moderacji pokoju i karty użytkownika: role w pokoju, profil innego użytkownika.

/// Role jednego użytkownika w pokoju (`rooms.roles`): właściciel, moderator, lider.
@immutable
final class RoomRoleHolder {
  const RoomRoleHolder({required this.user, this.roles = const []});

  factory RoomRoleHolder.fromJson(Json json) {
    final user = json['u'];
    final roles = json['roles'];
    return RoomRoleHolder(
      user: UserRef.fromJson(user is Json ? user : const {'_id': ''}),
      roles: [
        if (roles is List<Object?>)
          for (final role in roles)
            if (role is String) role,
      ],
    );
  }

  final UserRef user;
  final List<String> roles;

  @override
  bool operator ==(Object other) =>
      other is RoomRoleHolder &&
      other.user == user &&
      other.roles.length == roles.length &&
      other.roles.indexed.every((e) => roles[e.$1] == e.$2);

  @override
  int get hashCode => Object.hash(user, Object.hashAll(roles));

  @override
  String toString() => 'RoomRoleHolder(${user.username}, $roles)';
}

/// Profil innego użytkownika (`users.info`) do karty użytkownika.
@immutable
final class UserInfo {
  const UserInfo({
    required this.user,
    this.status = UserPresence.offline,
    this.statusText,
    this.bio,
    this.nickname,
    this.roles = const [],
    this.utcOffset,
    this.createdAt,
    this.lastLogin,
    this.active = true,
  });

  factory UserInfo.fromJson(Json json) {
    final roles = json['roles'];
    String? text(String key) => switch (json[key]) {
      final String value when value.trim().isNotEmpty => value,
      _ => null,
    };
    DateTime? date(String key) => switch (json[key]) {
      final String value => DateTime.tryParse(value),
      _ => null,
    };
    return UserInfo(
      user: UserRef(
        id: json['_id']! as String,
        username: json['username'] as String?,
        name: json['name'] as String?,
      ),
      status: presenceFromName(json['status']),
      statusText: text('statusText'),
      bio: text('bio'),
      nickname: text('nickname'),
      roles: [
        if (roles is List<Object?>)
          for (final role in roles)
            if (role is String) role,
      ],
      utcOffset: switch (json['utcOffset']) {
        final num offset => offset.toDouble(),
        _ => null,
      },
      createdAt: date('createdAt'),
      lastLogin: date('lastLogin'),
      active: json['active'] as bool? ?? true,
    );
  }

  final UserRef user;
  final UserPresence status;
  final String? statusText;
  final String? bio;
  final String? nickname;

  /// Role globalne (np. `admin`, `user`).
  final List<String> roles;

  /// Strefa czasowa użytkownika w godzinach względem UTC.
  final double? utcOffset;
  final DateTime? createdAt;
  final DateTime? lastLogin;
  final bool active;

  String get id => user.id;

  @override
  bool operator ==(Object other) =>
      other is UserInfo &&
      other.user == user &&
      other.status == status &&
      other.statusText == statusText &&
      other.bio == bio &&
      other.nickname == nickname &&
      other.roles.join(',') == roles.join(',') &&
      other.utcOffset == utcOffset &&
      other.createdAt == createdAt &&
      other.lastLogin == lastLogin &&
      other.active == active;

  @override
  int get hashCode => Object.hash(
    user,
    status,
    statusText,
    bio,
    nickname,
    Object.hashAll(roles),
    utcOffset,
    createdAt,
    lastLogin,
    active,
  );

  @override
  String toString() => 'UserInfo(${user.username}, $status)';
}

/// Członek pokoju jako [RoomMember] z ról w pokoju (dla karty użytkownika).
RoomMember roomMemberOf(UserInfo info, List<String> roomRoles) => RoomMember(
  user: info.user,
  status: info.status,
  roles: roomRoles,
  statusText: info.statusText,
);
