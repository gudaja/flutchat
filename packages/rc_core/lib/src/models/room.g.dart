// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'room.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_Room _$RoomFromJson(Map<String, dynamic> json) => _Room(
  id: json['_id'] as String,
  type: $enumDecode(
    _$RoomTypeEnumMap,
    json['t'],
    unknownValue: RoomType.unknown,
  ),
  name: json['name'] as String?,
  friendlyName: json['fname'] as String?,
  creator: json['u'] == null
      ? null
      : UserRef.fromJson(json['u'] as Map<String, dynamic>),
  topic: json['topic'] as String?,
  announcement: json['announcement'] as String?,
  description: json['description'] as String?,
  usersCount: (json['usersCount'] as num?)?.toInt() ?? 0,
  readOnly: json['ro'] as bool? ?? false,
  reactWhenReadOnly: json['reactWhenReadOnly'] as bool? ?? false,
  archived: json['archived'] as bool? ?? false,
  broadcast: json['broadcast'] as bool? ?? false,
  encrypted: json['encrypted'] as bool? ?? false,
  muted:
      (json['muted'] as List<dynamic>?)?.map((e) => e as String).toList() ??
      const <String>[],
  unmuted:
      (json['unmuted'] as List<dynamic>?)?.map((e) => e as String).toList() ??
      const <String>[],
  joinCodeRequired: json['joinCodeRequired'] as bool? ?? false,
  parentRoomId: json['prid'] as String?,
  teamId: json['teamId'] as String?,
  teamMain: json['teamMain'] as bool? ?? false,
  avatarETag: json['avatarETag'] as String?,
  uids:
      (json['uids'] as List<dynamic>?)?.map((e) => e as String).toList() ??
      const <String>[],
  usernames:
      (json['usernames'] as List<dynamic>?)?.map((e) => e as String).toList() ??
      const <String>[],
  lastMessage: json['lastMessage'] == null
      ? null
      : Message.fromJson(json['lastMessage'] as Map<String, dynamic>),
  lastMessageAt: _$JsonConverterFromJson<Object, DateTime>(
    json['lm'],
    const RcDateConverter().fromJson,
  ),
  updatedAt: _$JsonConverterFromJson<Object, DateTime>(
    json['_updatedAt'],
    const RcDateConverter().fromJson,
  ),
  e2eKeyId: json['e2eKeyId'] as String?,
  usersWaitingForE2eKeys: json['usersWaitingForE2EKeys'] == null
      ? const <Json>[]
      : jsonObjectList(json['usersWaitingForE2EKeys']),
  retention: jsonObjectOrNull(json['retention']),
);

Map<String, dynamic> _$RoomToJson(_Room instance) => <String, dynamic>{
  '_id': instance.id,
  't': _$RoomTypeEnumMap[instance.type]!,
  'name': ?instance.name,
  'fname': ?instance.friendlyName,
  'u': ?instance.creator?.toJson(),
  'topic': ?instance.topic,
  'announcement': ?instance.announcement,
  'description': ?instance.description,
  'usersCount': instance.usersCount,
  'ro': instance.readOnly,
  'reactWhenReadOnly': instance.reactWhenReadOnly,
  'archived': instance.archived,
  'broadcast': instance.broadcast,
  'encrypted': instance.encrypted,
  'muted': instance.muted,
  'unmuted': instance.unmuted,
  'joinCodeRequired': instance.joinCodeRequired,
  'prid': ?instance.parentRoomId,
  'teamId': ?instance.teamId,
  'teamMain': instance.teamMain,
  'avatarETag': ?instance.avatarETag,
  'uids': instance.uids,
  'usernames': instance.usernames,
  'lastMessage': ?instance.lastMessage?.toJson(),
  'lm': ?_$JsonConverterToJson<Object, DateTime>(
    instance.lastMessageAt,
    const RcDateConverter().toJson,
  ),
  '_updatedAt': ?_$JsonConverterToJson<Object, DateTime>(
    instance.updatedAt,
    const RcDateConverter().toJson,
  ),
  'e2eKeyId': ?instance.e2eKeyId,
  'usersWaitingForE2EKeys': instance.usersWaitingForE2eKeys,
  'retention': ?instance.retention,
};

const _$RoomTypeEnumMap = {
  RoomType.channel: 'c',
  RoomType.privateGroup: 'p',
  RoomType.direct: 'd',
  RoomType.omnichannel: 'l',
  RoomType.unknown: 'unknown',
};

Value? _$JsonConverterFromJson<Json, Value>(
  Object? json,
  Value? Function(Json json) fromJson,
) => json == null ? null : fromJson(json as Json);

Json? _$JsonConverterToJson<Json, Value>(
  Value? value,
  Json? Function(Value value) toJson,
) => value == null ? null : toJson(value);

_Subscription _$SubscriptionFromJson(
  Map<String, dynamic> json,
) => _Subscription(
  id: json['_id'] as String,
  rid: json['rid'] as String,
  type: $enumDecode(
    _$RoomTypeEnumMap,
    json['t'],
    unknownValue: RoomType.unknown,
  ),
  name: json['name'] as String? ?? '',
  friendlyName: json['fname'] as String?,
  open: json['open'] as bool? ?? true,
  alert: json['alert'] as bool? ?? false,
  unread: (json['unread'] as num?)?.toInt() ?? 0,
  userMentions: (json['userMentions'] as num?)?.toInt() ?? 0,
  groupMentions: (json['groupMentions'] as num?)?.toInt() ?? 0,
  unreadThreads:
      (json['tunread'] as List<dynamic>?)?.map((e) => e as String).toList() ??
      const <String>[],
  unreadThreadMentions:
      (json['tunreadUser'] as List<dynamic>?)
          ?.map((e) => e as String)
          .toList() ??
      const <String>[],
  unreadThreadGroupMentions:
      (json['tunreadGroup'] as List<dynamic>?)
          ?.map((e) => e as String)
          .toList() ??
      const <String>[],
  favorite: json['f'] as bool? ?? false,
  roles:
      (json['roles'] as List<dynamic>?)?.map((e) => e as String).toList() ??
      const <String>[],
  hideUnreadStatus: json['hideUnreadStatus'] as bool? ?? false,
  hideMentionStatus: json['hideMentionStatus'] as bool? ?? false,
  disableNotifications: json['disableNotifications'] as bool? ?? false,
  muteGroupMentions: json['muteGroupMentions'] as bool? ?? false,
  desktopNotifications: json['desktopNotifications'] as String?,
  mobilePushNotifications: json['mobilePushNotifications'] as String?,
  emailNotifications: json['emailNotifications'] as String?,
  audioNotificationValue: json['audioNotificationValue'] as String?,
  archived: json['archived'] as bool? ?? false,
  ignored:
      (json['ignored'] as List<dynamic>?)?.map((e) => e as String).toList() ??
      const <String>[],
  blocked: json['blocked'] as bool? ?? false,
  blocker: json['blocker'] as bool? ?? false,
  joinedAt: _$JsonConverterFromJson<Object, DateTime>(
    json['ts'],
    const RcDateConverter().fromJson,
  ),
  lastSeen: _$JsonConverterFromJson<Object, DateTime>(
    json['ls'],
    const RcDateConverter().fromJson,
  ),
  lastReply: _$JsonConverterFromJson<Object, DateTime>(
    json['lr'],
    const RcDateConverter().fromJson,
  ),
  updatedAt: _$JsonConverterFromJson<Object, DateTime>(
    json['_updatedAt'],
    const RcDateConverter().fromJson,
  ),
  e2eKey: json['E2EKey'] as String?,
  e2eSuggestedKey: json['E2ESuggestedKey'] as String?,
  oldRoomKeys: json['oldRoomKeys'] == null
      ? const <Json>[]
      : jsonObjectList(json['oldRoomKeys']),
  suggestedOldRoomKeys: json['suggestedOldRoomKeys'] == null
      ? const <Json>[]
      : jsonObjectList(json['suggestedOldRoomKeys']),
  status: json['status'] as String?,
  inviter: json['inviter'] == null
      ? null
      : UserRef.fromJson(json['inviter'] as Map<String, dynamic>),
  draft: json['draft'] as String?,
  threadDrafts:
      (json['threadDrafts'] as Map<String, dynamic>?)?.map(
        (k, e) => MapEntry(k, e as String),
      ) ??
      const <String, String>{},
);

Map<String, dynamic> _$SubscriptionToJson(_Subscription instance) =>
    <String, dynamic>{
      '_id': instance.id,
      'rid': instance.rid,
      't': _$RoomTypeEnumMap[instance.type]!,
      'name': instance.name,
      'fname': ?instance.friendlyName,
      'open': instance.open,
      'alert': instance.alert,
      'unread': instance.unread,
      'userMentions': instance.userMentions,
      'groupMentions': instance.groupMentions,
      'tunread': instance.unreadThreads,
      'tunreadUser': instance.unreadThreadMentions,
      'tunreadGroup': instance.unreadThreadGroupMentions,
      'f': instance.favorite,
      'roles': instance.roles,
      'hideUnreadStatus': instance.hideUnreadStatus,
      'hideMentionStatus': instance.hideMentionStatus,
      'disableNotifications': instance.disableNotifications,
      'muteGroupMentions': instance.muteGroupMentions,
      'desktopNotifications': ?instance.desktopNotifications,
      'mobilePushNotifications': ?instance.mobilePushNotifications,
      'emailNotifications': ?instance.emailNotifications,
      'audioNotificationValue': ?instance.audioNotificationValue,
      'archived': instance.archived,
      'ignored': instance.ignored,
      'blocked': instance.blocked,
      'blocker': instance.blocker,
      'ts': ?_$JsonConverterToJson<Object, DateTime>(
        instance.joinedAt,
        const RcDateConverter().toJson,
      ),
      'ls': ?_$JsonConverterToJson<Object, DateTime>(
        instance.lastSeen,
        const RcDateConverter().toJson,
      ),
      'lr': ?_$JsonConverterToJson<Object, DateTime>(
        instance.lastReply,
        const RcDateConverter().toJson,
      ),
      '_updatedAt': ?_$JsonConverterToJson<Object, DateTime>(
        instance.updatedAt,
        const RcDateConverter().toJson,
      ),
      'E2EKey': ?instance.e2eKey,
      'E2ESuggestedKey': ?instance.e2eSuggestedKey,
      'oldRoomKeys': instance.oldRoomKeys,
      'suggestedOldRoomKeys': instance.suggestedOldRoomKeys,
      'status': ?instance.status,
      'inviter': ?instance.inviter?.toJson(),
      'draft': ?instance.draft,
      'threadDrafts': instance.threadDrafts,
    };
