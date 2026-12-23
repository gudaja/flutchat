// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'message.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_Message _$MessageFromJson(Map<String, dynamic> json) => _Message(
  id: json['_id'] as String,
  rid: json['rid'] as String,
  text: json['msg'] as String? ?? '',
  ts: const RcDateConverter().fromJson(json['ts'] as Object),
  author: UserRef.fromJson(json['u'] as Map<String, dynamic>),
  updatedAt: _$JsonConverterFromJson<Object, DateTime>(
    json['_updatedAt'],
    const RcDateConverter().fromJson,
  ),
  systemType: json['t'] as String?,
  role: json['role'] as String?,
  md: json['md'] as List<dynamic>?,
  attachments:
      (json['attachments'] as List<dynamic>?)
          ?.map((e) => Attachment.fromJson(e as Map<String, dynamic>))
          .toList() ??
      const <Attachment>[],
  files:
      (json['files'] as List<dynamic>?)
          ?.map((e) => MessageFile.fromJson(e as Map<String, dynamic>))
          .toList() ??
      const <MessageFile>[],
  prunedAttachments: (json['_prunedAttachments'] as List<dynamic>?)
      ?.map((e) => Attachment.fromJson(e as Map<String, dynamic>))
      .toList(),
  urls:
      (json['urls'] as List<dynamic>?)
          ?.map((e) => UrlPreview.fromJson(e as Map<String, dynamic>))
          .toList() ??
      const <UrlPreview>[],
  mentions:
      (json['mentions'] as List<dynamic>?)
          ?.map((e) => UserRef.fromJson(e as Map<String, dynamic>))
          .toList() ??
      const <UserRef>[],
  channels:
      (json['channels'] as List<dynamic>?)
          ?.map((e) => ChannelRef.fromJson(e as Map<String, dynamic>))
          .toList() ??
      const <ChannelRef>[],
  reactions:
      (json['reactions'] as Map<String, dynamic>?)?.map(
        (k, e) => MapEntry(k, Reaction.fromJson(e as Map<String, dynamic>)),
      ) ??
      const <String, Reaction>{},
  blocks: json['blocks'] as List<dynamic>?,
  threadId: json['tmid'] as String?,
  showInChannel: json['tshow'] as bool? ?? false,
  threadCount: (json['tcount'] as num?)?.toInt() ?? 0,
  threadLastReplyAt: _$JsonConverterFromJson<Object, DateTime>(
    json['tlm'],
    const RcDateConverter().fromJson,
  ),
  threadParticipants:
      (json['replies'] as List<dynamic>?)?.map((e) => e as String).toList() ??
      const <String>[],
  discussionId: json['drid'] as String?,
  discussionCount: (json['dcount'] as num?)?.toInt() ?? 0,
  discussionLastMessageAt: _$JsonConverterFromJson<Object, DateTime>(
    json['dlm'],
    const RcDateConverter().fromJson,
  ),
  pinned: json['pinned'] as bool? ?? false,
  starred:
      (json['starred'] as List<dynamic>?)
          ?.map((e) => UserRef.fromJson(e as Map<String, dynamic>))
          .toList() ??
      const <UserRef>[],
  editedAt: _$JsonConverterFromJson<Object, DateTime>(
    json['editedAt'],
    const RcDateConverter().fromJson,
  ),
  editedBy: json['editedBy'] == null
      ? null
      : UserRef.fromJson(json['editedBy'] as Map<String, dynamic>),
  groupable: json['groupable'] as bool? ?? true,
  alias: json['alias'] as String?,
  avatar: json['avatar'] as String?,
  emoji: json['emoji'] as String?,
  e2eContent: jsonObjectOrNull(json['content']),
);

Map<String, dynamic> _$MessageToJson(_Message instance) => <String, dynamic>{
  '_id': instance.id,
  'rid': instance.rid,
  'msg': instance.text,
  'ts': const RcDateConverter().toJson(instance.ts),
  'u': instance.author.toJson(),
  '_updatedAt': ?_$JsonConverterToJson<Object, DateTime>(
    instance.updatedAt,
    const RcDateConverter().toJson,
  ),
  't': ?instance.systemType,
  'role': ?instance.role,
  'md': ?instance.md,
  'attachments': instance.attachments.map((e) => e.toJson()).toList(),
  'files': instance.files.map((e) => e.toJson()).toList(),
  '_prunedAttachments': ?instance.prunedAttachments
      ?.map((e) => e.toJson())
      .toList(),
  'urls': instance.urls.map((e) => e.toJson()).toList(),
  'mentions': instance.mentions.map((e) => e.toJson()).toList(),
  'channels': instance.channels.map((e) => e.toJson()).toList(),
  'reactions': instance.reactions.map((k, e) => MapEntry(k, e.toJson())),
  'blocks': ?instance.blocks,
  'tmid': ?instance.threadId,
  'tshow': instance.showInChannel,
  'tcount': instance.threadCount,
  'tlm': ?_$JsonConverterToJson<Object, DateTime>(
    instance.threadLastReplyAt,
    const RcDateConverter().toJson,
  ),
  'replies': instance.threadParticipants,
  'drid': ?instance.discussionId,
  'dcount': instance.discussionCount,
  'dlm': ?_$JsonConverterToJson<Object, DateTime>(
    instance.discussionLastMessageAt,
    const RcDateConverter().toJson,
  ),
  'pinned': instance.pinned,
  'starred': instance.starred.map((e) => e.toJson()).toList(),
  'editedAt': ?_$JsonConverterToJson<Object, DateTime>(
    instance.editedAt,
    const RcDateConverter().toJson,
  ),
  'editedBy': ?instance.editedBy?.toJson(),
  'groupable': instance.groupable,
  'alias': ?instance.alias,
  'avatar': ?instance.avatar,
  'emoji': ?instance.emoji,
  'content': ?instance.e2eContent,
};

Value? _$JsonConverterFromJson<Json, Value>(
  Object? json,
  Value? Function(Json json) fromJson,
) => json == null ? null : fromJson(json as Json);

Json? _$JsonConverterToJson<Json, Value>(
  Value? value,
  Json? Function(Value value) toJson,
) => value == null ? null : toJson(value);

_Reaction _$ReactionFromJson(Map<String, dynamic> json) => _Reaction(
  usernames:
      (json['usernames'] as List<dynamic>?)?.map((e) => e as String).toList() ??
      const <String>[],
);

Map<String, dynamic> _$ReactionToJson(_Reaction instance) => <String, dynamic>{
  'usernames': instance.usernames,
};

_ChannelRef _$ChannelRefFromJson(Map<String, dynamic> json) => _ChannelRef(
  id: json['_id'] as String?,
  name: json['name'] as String?,
  friendlyName: json['fname'] as String?,
);

Map<String, dynamic> _$ChannelRefToJson(_ChannelRef instance) =>
    <String, dynamic>{
      '_id': ?instance.id,
      'name': ?instance.name,
      'fname': ?instance.friendlyName,
    };

_MessageFile _$MessageFileFromJson(Map<String, dynamic> json) => _MessageFile(
  id: json['_id'] as String,
  name: json['name'] as String? ?? '',
  mimeType: json['type'] as String?,
  size: (json['size'] as num?)?.toInt(),
);

Map<String, dynamic> _$MessageFileToJson(_MessageFile instance) =>
    <String, dynamic>{
      '_id': instance.id,
      'name': instance.name,
      'type': ?instance.mimeType,
      'size': ?instance.size,
    };

_UrlPreview _$UrlPreviewFromJson(Map<String, dynamic> json) => _UrlPreview(
  url: json['url'] as String? ?? '',
  meta: json['meta'] == null
      ? const <String, Object?>{}
      : _metaFromJson(json['meta']),
  ignoreParse: json['ignoreParse'] as bool? ?? false,
);

Map<String, dynamic> _$UrlPreviewToJson(_UrlPreview instance) =>
    <String, dynamic>{
      'url': instance.url,
      'meta': instance.meta,
      'ignoreParse': instance.ignoreParse,
    };

_Attachment _$AttachmentFromJson(Map<String, dynamic> json) => _Attachment(
  type: json['type'] as String?,
  title: json['title'] as String?,
  titleLink: json['title_link'] as String?,
  text: json['text'] as String?,
  md: json['md'] as List<dynamic>?,
  description: json['description'] as String?,
  descriptionMd: json['descriptionMd'] as List<dynamic>?,
  color: json['color'] as String?,
  collapsed: json['collapsed'] as bool? ?? false,
  fileId: json['fileId'] as String?,
  format: json['format'] as String?,
  size: (json['size'] as num?)?.toInt(),
  imageUrl: json['image_url'] as String?,
  imageType: json['image_type'] as String?,
  imageSize: (json['image_size'] as num?)?.toInt(),
  imageAlt: json['image_alt'] as String?,
  imagePreview: json['image_preview'] as String?,
  imageDimensions: json['image_dimensions'] == null
      ? null
      : ImageDimensions.fromJson(
          json['image_dimensions'] as Map<String, dynamic>,
        ),
  audioUrl: json['audio_url'] as String?,
  audioType: json['audio_type'] as String?,
  videoUrl: json['video_url'] as String?,
  videoType: json['video_type'] as String?,
  thumbUrl: json['thumb_url'] as String?,
  authorName: json['author_name'] as String?,
  authorIcon: json['author_icon'] as String?,
  authorLink: json['author_link'] as String?,
  messageLink: json['message_link'] as String?,
  ts: _$JsonConverterFromJson<Object, DateTime>(
    json['ts'],
    const RcDateConverter().fromJson,
  ),
  attachments:
      (json['attachments'] as List<dynamic>?)
          ?.map((e) => Attachment.fromJson(e as Map<String, dynamic>))
          .toList() ??
      const <Attachment>[],
  fields: json['fields'] as List<dynamic>? ?? const <Object?>[],
  actions: json['actions'] as List<dynamic>? ?? const <Object?>[],
  e2eContent: jsonObjectOrNull(json['content']),
  encryption: jsonObjectOrNull(json['encryption']),
  hashes: jsonObjectOrNull(json['hashes']),
);

Map<String, dynamic> _$AttachmentToJson(_Attachment instance) =>
    <String, dynamic>{
      'type': ?instance.type,
      'title': ?instance.title,
      'title_link': ?instance.titleLink,
      'text': ?instance.text,
      'md': ?instance.md,
      'description': ?instance.description,
      'descriptionMd': ?instance.descriptionMd,
      'color': ?instance.color,
      'collapsed': instance.collapsed,
      'fileId': ?instance.fileId,
      'format': ?instance.format,
      'size': ?instance.size,
      'image_url': ?instance.imageUrl,
      'image_type': ?instance.imageType,
      'image_size': ?instance.imageSize,
      'image_alt': ?instance.imageAlt,
      'image_preview': ?instance.imagePreview,
      'image_dimensions': ?instance.imageDimensions?.toJson(),
      'audio_url': ?instance.audioUrl,
      'audio_type': ?instance.audioType,
      'video_url': ?instance.videoUrl,
      'video_type': ?instance.videoType,
      'thumb_url': ?instance.thumbUrl,
      'author_name': ?instance.authorName,
      'author_icon': ?instance.authorIcon,
      'author_link': ?instance.authorLink,
      'message_link': ?instance.messageLink,
      'ts': ?_$JsonConverterToJson<Object, DateTime>(
        instance.ts,
        const RcDateConverter().toJson,
      ),
      'attachments': instance.attachments.map((e) => e.toJson()).toList(),
      'fields': instance.fields,
      'actions': instance.actions,
      'content': ?instance.e2eContent,
      'encryption': ?instance.encryption,
      'hashes': ?instance.hashes,
    };

_ImageDimensions _$ImageDimensionsFromJson(Map<String, dynamic> json) =>
    _ImageDimensions(
      width: (json['width'] as num).toDouble(),
      height: (json['height'] as num).toDouble(),
    );

Map<String, dynamic> _$ImageDimensionsToJson(_ImageDimensions instance) =>
    <String, dynamic>{'width': instance.width, 'height': instance.height};
