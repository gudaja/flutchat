// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'user.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_UserRef _$UserRefFromJson(Map<String, dynamic> json) => _UserRef(
  id: json['_id'] as String,
  username: json['username'] as String?,
  name: json['name'] as String?,
);

Map<String, dynamic> _$UserRefToJson(_UserRef instance) => <String, dynamic>{
  '_id': instance.id,
  'username': ?instance.username,
  'name': ?instance.name,
};

_Me _$MeFromJson(Map<String, dynamic> json) => _Me(
  id: json['_id'] as String,
  username: json['username'] as String,
  name: json['name'] as String?,
  email: json['email'] as String?,
  status:
      $enumDecodeNullable(
        _$UserPresenceEnumMap,
        json['status'],
        unknownValue: UserPresence.offline,
      ) ??
      UserPresence.offline,
  statusText: json['statusText'] as String?,
  roles:
      (json['roles'] as List<dynamic>?)?.map((e) => e as String).toList() ??
      const <String>[],
  avatarETag: json['avatarETag'] as String?,
  settings:
      json['settings'] as Map<String, dynamic>? ?? const <String, Object?>{},
);

Map<String, dynamic> _$MeToJson(_Me instance) => <String, dynamic>{
  '_id': instance.id,
  'username': instance.username,
  'name': ?instance.name,
  'email': ?instance.email,
  'status': _$UserPresenceEnumMap[instance.status]!,
  'statusText': ?instance.statusText,
  'roles': instance.roles,
  'avatarETag': ?instance.avatarETag,
  'settings': instance.settings,
};

const _$UserPresenceEnumMap = {
  UserPresence.offline: 'offline',
  UserPresence.online: 'online',
  UserPresence.away: 'away',
  UserPresence.busy: 'busy',
};
