// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'message.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$Message {

@JsonKey(name: '_id') String get id; String get rid;@JsonKey(name: 'msg') String get text; DateTime get ts;@JsonKey(name: 'u') UserRef get author;@JsonKey(name: '_updatedAt') DateTime? get updatedAt;/// Typ wiadomości systemowej, np. `uj`; zwykła wiadomość go nie ma.
@JsonKey(name: 't') String? get systemType;/// Nadana albo odebrana rola w wiadomościach `subscription-role-*`.
 String? get role;/// Treść rozłożona przez serwer na drzewo. Brak oznacza, że trzeba pokazać [text].
 List<Object?>? get md; List<Attachment> get attachments; List<MessageFile> get files;/// Załączniki sprzed usunięcia plików przez serwer po terminie (`filesOnly`), zachowane
/// przy włączonym archiwum: aplikacja pokazuje je, gdy ma kopie plików. Tylko od klienta:
/// baza nigdy nie bierze tego pola z serwera.
@JsonKey(name: '_prunedAttachments') List<Attachment>? get prunedAttachments; List<UrlPreview> get urls; List<UserRef> get mentions; List<ChannelRef> get channels;/// Klucz to kod emoji z dwukropkami, np. `:thumbsup:`.
 Map<String, Reaction> get reactions;/// Bloki UiKit w surowej postaci.
 List<Object?>? get blocks;/// Wątek, do którego należy odpowiedź.
@JsonKey(name: 'tmid') String? get threadId;@JsonKey(name: 'tshow') bool get showInChannel;@JsonKey(name: 'tcount') int get threadCount;@JsonKey(name: 'tlm') DateTime? get threadLastReplyAt;@JsonKey(name: 'replies') List<String> get threadParticipants;/// Dyskusja utworzona z tej wiadomości.
@JsonKey(name: 'drid') String? get discussionId;@JsonKey(name: 'dcount') int get discussionCount;@JsonKey(name: 'dlm') DateTime? get discussionLastMessageAt; bool get pinned; List<UserRef> get starred; DateTime? get editedAt; UserRef? get editedBy; bool get groupable; String? get alias; String? get avatar; String? get emoji;@JsonKey(includeFromJson: false, includeToJson: false) DeliveryStatus get delivery;/// Szyfrogram wiadomości E2EE (`content`: `algorithm`, `kid`, `iv`, `ciphertext`). Zostaje
/// także po odszyfrowaniu: ta sama treść z serwera nie musi być odszyfrowywana drugi raz.
@JsonKey(name: 'content', fromJson: jsonObjectOrNull) Json? get e2eContent;/// Stan szyfrowania na tym urządzeniu; null dla zwykłej wiadomości. Tylko od klienta.
@JsonKey(includeFromJson: false, includeToJson: false) E2eMessageState? get e2e;/// Powód blokady wysyłki w pokoju szyfrowanym (patrz [DeliveryStatus]); null bez blokady.
/// Tylko od klienta.
@JsonKey(includeFromJson: false, includeToJson: false) E2eSendBlockReason? get sendBlock;/// Kiedy serwer usunął wiadomość po terminie przechowywania, a lokalne archiwum ją
/// zachowało; null dla wiadomości, która jest na serwerze. Tylko od klienta.
@JsonKey(includeFromJson: false, includeToJson: false) DateTime? get archivedAt;
/// Create a copy of Message
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$MessageCopyWith<Message> get copyWith => _$MessageCopyWithImpl<Message>(this as Message, _$identity);

  /// Serializes this Message to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as Message;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is Message&&(identical(other.id, _this.id) || other.id == _this.id)&&(identical(other.rid, _this.rid) || other.rid == _this.rid)&&(identical(other.text, _this.text) || other.text == _this.text)&&(identical(other.ts, _this.ts) || other.ts == _this.ts)&&(identical(other.author, _this.author) || other.author == _this.author)&&(identical(other.updatedAt, _this.updatedAt) || other.updatedAt == _this.updatedAt)&&(identical(other.systemType, _this.systemType) || other.systemType == _this.systemType)&&(identical(other.role, _this.role) || other.role == _this.role)&&const DeepCollectionEquality().equals(other.md, _this.md)&&const DeepCollectionEquality().equals(other.attachments, _this.attachments)&&const DeepCollectionEquality().equals(other.files, _this.files)&&const DeepCollectionEquality().equals(other.prunedAttachments, _this.prunedAttachments)&&const DeepCollectionEquality().equals(other.urls, _this.urls)&&const DeepCollectionEquality().equals(other.mentions, _this.mentions)&&const DeepCollectionEquality().equals(other.channels, _this.channels)&&const DeepCollectionEquality().equals(other.reactions, _this.reactions)&&const DeepCollectionEquality().equals(other.blocks, _this.blocks)&&(identical(other.threadId, _this.threadId) || other.threadId == _this.threadId)&&(identical(other.showInChannel, _this.showInChannel) || other.showInChannel == _this.showInChannel)&&(identical(other.threadCount, _this.threadCount) || other.threadCount == _this.threadCount)&&(identical(other.threadLastReplyAt, _this.threadLastReplyAt) || other.threadLastReplyAt == _this.threadLastReplyAt)&&const DeepCollectionEquality().equals(other.threadParticipants, _this.threadParticipants)&&(identical(other.discussionId, _this.discussionId) || other.discussionId == _this.discussionId)&&(identical(other.discussionCount, _this.discussionCount) || other.discussionCount == _this.discussionCount)&&(identical(other.discussionLastMessageAt, _this.discussionLastMessageAt) || other.discussionLastMessageAt == _this.discussionLastMessageAt)&&(identical(other.pinned, _this.pinned) || other.pinned == _this.pinned)&&const DeepCollectionEquality().equals(other.starred, _this.starred)&&(identical(other.editedAt, _this.editedAt) || other.editedAt == _this.editedAt)&&(identical(other.editedBy, _this.editedBy) || other.editedBy == _this.editedBy)&&(identical(other.groupable, _this.groupable) || other.groupable == _this.groupable)&&(identical(other.alias, _this.alias) || other.alias == _this.alias)&&(identical(other.avatar, _this.avatar) || other.avatar == _this.avatar)&&(identical(other.emoji, _this.emoji) || other.emoji == _this.emoji)&&(identical(other.delivery, _this.delivery) || other.delivery == _this.delivery)&&const DeepCollectionEquality().equals(other.e2eContent, _this.e2eContent)&&(identical(other.e2e, _this.e2e) || other.e2e == _this.e2e)&&(identical(other.sendBlock, _this.sendBlock) || other.sendBlock == _this.sendBlock)&&(identical(other.archivedAt, _this.archivedAt) || other.archivedAt == _this.archivedAt));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as Message;
  return Object.hashAll([runtimeType,_this.id,_this.rid,_this.text,_this.ts,_this.author,_this.updatedAt,_this.systemType,_this.role,const DeepCollectionEquality().hash(_this.md),const DeepCollectionEquality().hash(_this.attachments),const DeepCollectionEquality().hash(_this.files),const DeepCollectionEquality().hash(_this.prunedAttachments),const DeepCollectionEquality().hash(_this.urls),const DeepCollectionEquality().hash(_this.mentions),const DeepCollectionEquality().hash(_this.channels),const DeepCollectionEquality().hash(_this.reactions),const DeepCollectionEquality().hash(_this.blocks),_this.threadId,_this.showInChannel,_this.threadCount,_this.threadLastReplyAt,const DeepCollectionEquality().hash(_this.threadParticipants),_this.discussionId,_this.discussionCount,_this.discussionLastMessageAt,_this.pinned,const DeepCollectionEquality().hash(_this.starred),_this.editedAt,_this.editedBy,_this.groupable,_this.alias,_this.avatar,_this.emoji,_this.delivery,const DeepCollectionEquality().hash(_this.e2eContent),_this.e2e,_this.sendBlock,_this.archivedAt]);
}

@override
String toString() {
  final _this = this as Message;
  return 'Message(id: ${_this.id}, rid: ${_this.rid}, text: ${_this.text}, ts: ${_this.ts}, author: ${_this.author}, updatedAt: ${_this.updatedAt}, systemType: ${_this.systemType}, role: ${_this.role}, md: ${_this.md}, attachments: ${_this.attachments}, files: ${_this.files}, prunedAttachments: ${_this.prunedAttachments}, urls: ${_this.urls}, mentions: ${_this.mentions}, channels: ${_this.channels}, reactions: ${_this.reactions}, blocks: ${_this.blocks}, threadId: ${_this.threadId}, showInChannel: ${_this.showInChannel}, threadCount: ${_this.threadCount}, threadLastReplyAt: ${_this.threadLastReplyAt}, threadParticipants: ${_this.threadParticipants}, discussionId: ${_this.discussionId}, discussionCount: ${_this.discussionCount}, discussionLastMessageAt: ${_this.discussionLastMessageAt}, pinned: ${_this.pinned}, starred: ${_this.starred}, editedAt: ${_this.editedAt}, editedBy: ${_this.editedBy}, groupable: ${_this.groupable}, alias: ${_this.alias}, avatar: ${_this.avatar}, emoji: ${_this.emoji}, delivery: ${_this.delivery}, e2eContent: ${_this.e2eContent}, e2e: ${_this.e2e}, sendBlock: ${_this.sendBlock}, archivedAt: ${_this.archivedAt})';
}


}

/// @nodoc
abstract mixin class $MessageCopyWith<$Res>  {
  factory $MessageCopyWith(Message value, $Res Function(Message) _then) = _$MessageCopyWithImpl;
@useResult
$Res call({
@JsonKey(name: '_id') String id, String rid,@JsonKey(name: 'msg') String text, DateTime ts,@JsonKey(name: 'u') UserRef author,@JsonKey(name: '_updatedAt') DateTime? updatedAt,@JsonKey(name: 't') String? systemType, String? role, List<Object?>? md, List<Attachment> attachments, List<MessageFile> files,@JsonKey(name: '_prunedAttachments') List<Attachment>? prunedAttachments, List<UrlPreview> urls, List<UserRef> mentions, List<ChannelRef> channels, Map<String, Reaction> reactions, List<Object?>? blocks,@JsonKey(name: 'tmid') String? threadId,@JsonKey(name: 'tshow') bool showInChannel,@JsonKey(name: 'tcount') int threadCount,@JsonKey(name: 'tlm') DateTime? threadLastReplyAt,@JsonKey(name: 'replies') List<String> threadParticipants,@JsonKey(name: 'drid') String? discussionId,@JsonKey(name: 'dcount') int discussionCount,@JsonKey(name: 'dlm') DateTime? discussionLastMessageAt, bool pinned, List<UserRef> starred, DateTime? editedAt, UserRef? editedBy, bool groupable, String? alias, String? avatar, String? emoji,@JsonKey(includeFromJson: false, includeToJson: false) DeliveryStatus delivery,@JsonKey(name: 'content', fromJson: jsonObjectOrNull) Json? e2eContent,@JsonKey(includeFromJson: false, includeToJson: false) E2eMessageState? e2e,@JsonKey(includeFromJson: false, includeToJson: false) E2eSendBlockReason? sendBlock,@JsonKey(includeFromJson: false, includeToJson: false) DateTime? archivedAt
});


$UserRefCopyWith<$Res> get author;$UserRefCopyWith<$Res>? get editedBy;

}
/// @nodoc
class _$MessageCopyWithImpl<$Res>
    implements $MessageCopyWith<$Res> {
  _$MessageCopyWithImpl(this._self, this._then);

  final Message _self;
  final $Res Function(Message) _then;

/// Create a copy of Message
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? rid = null,Object? text = null,Object? ts = null,Object? author = null,Object? updatedAt = freezed,Object? systemType = freezed,Object? role = freezed,Object? md = freezed,Object? attachments = null,Object? files = null,Object? prunedAttachments = freezed,Object? urls = null,Object? mentions = null,Object? channels = null,Object? reactions = null,Object? blocks = freezed,Object? threadId = freezed,Object? showInChannel = null,Object? threadCount = null,Object? threadLastReplyAt = freezed,Object? threadParticipants = null,Object? discussionId = freezed,Object? discussionCount = null,Object? discussionLastMessageAt = freezed,Object? pinned = null,Object? starred = null,Object? editedAt = freezed,Object? editedBy = freezed,Object? groupable = null,Object? alias = freezed,Object? avatar = freezed,Object? emoji = freezed,Object? delivery = null,Object? e2eContent = freezed,Object? e2e = freezed,Object? sendBlock = freezed,Object? archivedAt = freezed,}) {
  return _then(Message(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,rid: null == rid ? _self.rid : rid // ignore: cast_nullable_to_non_nullable
as String,text: null == text ? _self.text : text // ignore: cast_nullable_to_non_nullable
as String,ts: null == ts ? _self.ts : ts // ignore: cast_nullable_to_non_nullable
as DateTime,author: null == author ? _self.author : author // ignore: cast_nullable_to_non_nullable
as UserRef,updatedAt: freezed == updatedAt ? _self.updatedAt : updatedAt // ignore: cast_nullable_to_non_nullable
as DateTime?,systemType: freezed == systemType ? _self.systemType : systemType // ignore: cast_nullable_to_non_nullable
as String?,role: freezed == role ? _self.role : role // ignore: cast_nullable_to_non_nullable
as String?,md: freezed == md ? _self.md : md // ignore: cast_nullable_to_non_nullable
as List<Object?>?,attachments: null == attachments ? _self.attachments : attachments // ignore: cast_nullable_to_non_nullable
as List<Attachment>,files: null == files ? _self.files : files // ignore: cast_nullable_to_non_nullable
as List<MessageFile>,prunedAttachments: freezed == prunedAttachments ? _self.prunedAttachments : prunedAttachments // ignore: cast_nullable_to_non_nullable
as List<Attachment>?,urls: null == urls ? _self.urls : urls // ignore: cast_nullable_to_non_nullable
as List<UrlPreview>,mentions: null == mentions ? _self.mentions : mentions // ignore: cast_nullable_to_non_nullable
as List<UserRef>,channels: null == channels ? _self.channels : channels // ignore: cast_nullable_to_non_nullable
as List<ChannelRef>,reactions: null == reactions ? _self.reactions : reactions // ignore: cast_nullable_to_non_nullable
as Map<String, Reaction>,blocks: freezed == blocks ? _self.blocks : blocks // ignore: cast_nullable_to_non_nullable
as List<Object?>?,threadId: freezed == threadId ? _self.threadId : threadId // ignore: cast_nullable_to_non_nullable
as String?,showInChannel: null == showInChannel ? _self.showInChannel : showInChannel // ignore: cast_nullable_to_non_nullable
as bool,threadCount: null == threadCount ? _self.threadCount : threadCount // ignore: cast_nullable_to_non_nullable
as int,threadLastReplyAt: freezed == threadLastReplyAt ? _self.threadLastReplyAt : threadLastReplyAt // ignore: cast_nullable_to_non_nullable
as DateTime?,threadParticipants: null == threadParticipants ? _self.threadParticipants : threadParticipants // ignore: cast_nullable_to_non_nullable
as List<String>,discussionId: freezed == discussionId ? _self.discussionId : discussionId // ignore: cast_nullable_to_non_nullable
as String?,discussionCount: null == discussionCount ? _self.discussionCount : discussionCount // ignore: cast_nullable_to_non_nullable
as int,discussionLastMessageAt: freezed == discussionLastMessageAt ? _self.discussionLastMessageAt : discussionLastMessageAt // ignore: cast_nullable_to_non_nullable
as DateTime?,pinned: null == pinned ? _self.pinned : pinned // ignore: cast_nullable_to_non_nullable
as bool,starred: null == starred ? _self.starred : starred // ignore: cast_nullable_to_non_nullable
as List<UserRef>,editedAt: freezed == editedAt ? _self.editedAt : editedAt // ignore: cast_nullable_to_non_nullable
as DateTime?,editedBy: freezed == editedBy ? _self.editedBy : editedBy // ignore: cast_nullable_to_non_nullable
as UserRef?,groupable: null == groupable ? _self.groupable : groupable // ignore: cast_nullable_to_non_nullable
as bool,alias: freezed == alias ? _self.alias : alias // ignore: cast_nullable_to_non_nullable
as String?,avatar: freezed == avatar ? _self.avatar : avatar // ignore: cast_nullable_to_non_nullable
as String?,emoji: freezed == emoji ? _self.emoji : emoji // ignore: cast_nullable_to_non_nullable
as String?,delivery: null == delivery ? _self.delivery : delivery // ignore: cast_nullable_to_non_nullable
as DeliveryStatus,e2eContent: freezed == e2eContent ? _self.e2eContent : e2eContent // ignore: cast_nullable_to_non_nullable
as Json?,e2e: freezed == e2e ? _self.e2e : e2e // ignore: cast_nullable_to_non_nullable
as E2eMessageState?,sendBlock: freezed == sendBlock ? _self.sendBlock : sendBlock // ignore: cast_nullable_to_non_nullable
as E2eSendBlockReason?,archivedAt: freezed == archivedAt ? _self.archivedAt : archivedAt // ignore: cast_nullable_to_non_nullable
as DateTime?,
  ));
}
/// Create a copy of Message
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$UserRefCopyWith<$Res> get author {
  
  return $UserRefCopyWith<$Res>(_self.author, (value) {
    return _then(_self.copyWith(author: value));
  });
}/// Create a copy of Message
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$UserRefCopyWith<$Res>? get editedBy {
    if (_self.editedBy == null) {
    return null;
  }

  return $UserRefCopyWith<$Res>(_self.editedBy!, (value) {
    return _then(_self.copyWith(editedBy: value));
  });
}
}


/// Adds pattern-matching-related methods to [Message].
extension MessagePatterns on Message {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _Message value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _Message() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _Message value)  $default,){
final _that = this;
switch (_that) {
case _Message():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _Message value)?  $default,){
final _that = this;
switch (_that) {
case _Message() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function(@JsonKey(name: '_id')  String id,  String rid, @JsonKey(name: 'msg')  String text,  DateTime ts, @JsonKey(name: 'u')  UserRef author, @JsonKey(name: '_updatedAt')  DateTime? updatedAt, @JsonKey(name: 't')  String? systemType,  String? role,  List<Object?>? md,  List<Attachment> attachments,  List<MessageFile> files, @JsonKey(name: '_prunedAttachments')  List<Attachment>? prunedAttachments,  List<UrlPreview> urls,  List<UserRef> mentions,  List<ChannelRef> channels,  Map<String, Reaction> reactions,  List<Object?>? blocks, @JsonKey(name: 'tmid')  String? threadId, @JsonKey(name: 'tshow')  bool showInChannel, @JsonKey(name: 'tcount')  int threadCount, @JsonKey(name: 'tlm')  DateTime? threadLastReplyAt, @JsonKey(name: 'replies')  List<String> threadParticipants, @JsonKey(name: 'drid')  String? discussionId, @JsonKey(name: 'dcount')  int discussionCount, @JsonKey(name: 'dlm')  DateTime? discussionLastMessageAt,  bool pinned,  List<UserRef> starred,  DateTime? editedAt,  UserRef? editedBy,  bool groupable,  String? alias,  String? avatar,  String? emoji, @JsonKey(includeFromJson: false, includeToJson: false)  DeliveryStatus delivery, @JsonKey(name: 'content', fromJson: jsonObjectOrNull)  Json? e2eContent, @JsonKey(includeFromJson: false, includeToJson: false)  E2eMessageState? e2e, @JsonKey(includeFromJson: false, includeToJson: false)  E2eSendBlockReason? sendBlock, @JsonKey(includeFromJson: false, includeToJson: false)  DateTime? archivedAt)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _Message() when $default != null:
return $default(_that.id,_that.rid,_that.text,_that.ts,_that.author,_that.updatedAt,_that.systemType,_that.role,_that.md,_that.attachments,_that.files,_that.prunedAttachments,_that.urls,_that.mentions,_that.channels,_that.reactions,_that.blocks,_that.threadId,_that.showInChannel,_that.threadCount,_that.threadLastReplyAt,_that.threadParticipants,_that.discussionId,_that.discussionCount,_that.discussionLastMessageAt,_that.pinned,_that.starred,_that.editedAt,_that.editedBy,_that.groupable,_that.alias,_that.avatar,_that.emoji,_that.delivery,_that.e2eContent,_that.e2e,_that.sendBlock,_that.archivedAt);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function(@JsonKey(name: '_id')  String id,  String rid, @JsonKey(name: 'msg')  String text,  DateTime ts, @JsonKey(name: 'u')  UserRef author, @JsonKey(name: '_updatedAt')  DateTime? updatedAt, @JsonKey(name: 't')  String? systemType,  String? role,  List<Object?>? md,  List<Attachment> attachments,  List<MessageFile> files, @JsonKey(name: '_prunedAttachments')  List<Attachment>? prunedAttachments,  List<UrlPreview> urls,  List<UserRef> mentions,  List<ChannelRef> channels,  Map<String, Reaction> reactions,  List<Object?>? blocks, @JsonKey(name: 'tmid')  String? threadId, @JsonKey(name: 'tshow')  bool showInChannel, @JsonKey(name: 'tcount')  int threadCount, @JsonKey(name: 'tlm')  DateTime? threadLastReplyAt, @JsonKey(name: 'replies')  List<String> threadParticipants, @JsonKey(name: 'drid')  String? discussionId, @JsonKey(name: 'dcount')  int discussionCount, @JsonKey(name: 'dlm')  DateTime? discussionLastMessageAt,  bool pinned,  List<UserRef> starred,  DateTime? editedAt,  UserRef? editedBy,  bool groupable,  String? alias,  String? avatar,  String? emoji, @JsonKey(includeFromJson: false, includeToJson: false)  DeliveryStatus delivery, @JsonKey(name: 'content', fromJson: jsonObjectOrNull)  Json? e2eContent, @JsonKey(includeFromJson: false, includeToJson: false)  E2eMessageState? e2e, @JsonKey(includeFromJson: false, includeToJson: false)  E2eSendBlockReason? sendBlock, @JsonKey(includeFromJson: false, includeToJson: false)  DateTime? archivedAt)  $default,) {final _that = this;
switch (_that) {
case _Message():
return $default(_that.id,_that.rid,_that.text,_that.ts,_that.author,_that.updatedAt,_that.systemType,_that.role,_that.md,_that.attachments,_that.files,_that.prunedAttachments,_that.urls,_that.mentions,_that.channels,_that.reactions,_that.blocks,_that.threadId,_that.showInChannel,_that.threadCount,_that.threadLastReplyAt,_that.threadParticipants,_that.discussionId,_that.discussionCount,_that.discussionLastMessageAt,_that.pinned,_that.starred,_that.editedAt,_that.editedBy,_that.groupable,_that.alias,_that.avatar,_that.emoji,_that.delivery,_that.e2eContent,_that.e2e,_that.sendBlock,_that.archivedAt);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function(@JsonKey(name: '_id')  String id,  String rid, @JsonKey(name: 'msg')  String text,  DateTime ts, @JsonKey(name: 'u')  UserRef author, @JsonKey(name: '_updatedAt')  DateTime? updatedAt, @JsonKey(name: 't')  String? systemType,  String? role,  List<Object?>? md,  List<Attachment> attachments,  List<MessageFile> files, @JsonKey(name: '_prunedAttachments')  List<Attachment>? prunedAttachments,  List<UrlPreview> urls,  List<UserRef> mentions,  List<ChannelRef> channels,  Map<String, Reaction> reactions,  List<Object?>? blocks, @JsonKey(name: 'tmid')  String? threadId, @JsonKey(name: 'tshow')  bool showInChannel, @JsonKey(name: 'tcount')  int threadCount, @JsonKey(name: 'tlm')  DateTime? threadLastReplyAt, @JsonKey(name: 'replies')  List<String> threadParticipants, @JsonKey(name: 'drid')  String? discussionId, @JsonKey(name: 'dcount')  int discussionCount, @JsonKey(name: 'dlm')  DateTime? discussionLastMessageAt,  bool pinned,  List<UserRef> starred,  DateTime? editedAt,  UserRef? editedBy,  bool groupable,  String? alias,  String? avatar,  String? emoji, @JsonKey(includeFromJson: false, includeToJson: false)  DeliveryStatus delivery, @JsonKey(name: 'content', fromJson: jsonObjectOrNull)  Json? e2eContent, @JsonKey(includeFromJson: false, includeToJson: false)  E2eMessageState? e2e, @JsonKey(includeFromJson: false, includeToJson: false)  E2eSendBlockReason? sendBlock, @JsonKey(includeFromJson: false, includeToJson: false)  DateTime? archivedAt)?  $default,) {final _that = this;
switch (_that) {
case _Message() when $default != null:
return $default(_that.id,_that.rid,_that.text,_that.ts,_that.author,_that.updatedAt,_that.systemType,_that.role,_that.md,_that.attachments,_that.files,_that.prunedAttachments,_that.urls,_that.mentions,_that.channels,_that.reactions,_that.blocks,_that.threadId,_that.showInChannel,_that.threadCount,_that.threadLastReplyAt,_that.threadParticipants,_that.discussionId,_that.discussionCount,_that.discussionLastMessageAt,_that.pinned,_that.starred,_that.editedAt,_that.editedBy,_that.groupable,_that.alias,_that.avatar,_that.emoji,_that.delivery,_that.e2eContent,_that.e2e,_that.sendBlock,_that.archivedAt);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()
@RcDateConverter()
class _Message extends Message {
  const _Message({@JsonKey(name: '_id') required this.id, required this.rid, @JsonKey(name: 'msg') this.text = '', required this.ts, @JsonKey(name: 'u') required this.author, @JsonKey(name: '_updatedAt') this.updatedAt, @JsonKey(name: 't') this.systemType, this.role,  List<Object?>? md,  List<Attachment> attachments = const <Attachment>[],  List<MessageFile> files = const <MessageFile>[], @JsonKey(name: '_prunedAttachments')  List<Attachment>? prunedAttachments,  List<UrlPreview> urls = const <UrlPreview>[],  List<UserRef> mentions = const <UserRef>[],  List<ChannelRef> channels = const <ChannelRef>[],  Map<String, Reaction> reactions = const <String, Reaction>{},  List<Object?>? blocks, @JsonKey(name: 'tmid') this.threadId, @JsonKey(name: 'tshow') this.showInChannel = false, @JsonKey(name: 'tcount') this.threadCount = 0, @JsonKey(name: 'tlm') this.threadLastReplyAt, @JsonKey(name: 'replies')  List<String> threadParticipants = const <String>[], @JsonKey(name: 'drid') this.discussionId, @JsonKey(name: 'dcount') this.discussionCount = 0, @JsonKey(name: 'dlm') this.discussionLastMessageAt, this.pinned = false,  List<UserRef> starred = const <UserRef>[], this.editedAt, this.editedBy, this.groupable = true, this.alias, this.avatar, this.emoji, @JsonKey(includeFromJson: false, includeToJson: false) this.delivery = DeliveryStatus.sent, @JsonKey(name: 'content', fromJson: jsonObjectOrNull)  Json? e2eContent, @JsonKey(includeFromJson: false, includeToJson: false) this.e2e, @JsonKey(includeFromJson: false, includeToJson: false) this.sendBlock, @JsonKey(includeFromJson: false, includeToJson: false) this.archivedAt}): _md = md,_attachments = attachments,_files = files,_prunedAttachments = prunedAttachments,_urls = urls,_mentions = mentions,_channels = channels,_reactions = reactions,_blocks = blocks,_threadParticipants = threadParticipants,_starred = starred,_e2eContent = e2eContent,super._();
  factory _Message.fromJson(Map<String, dynamic> json) => _$MessageFromJson(json);

@override@JsonKey(name: '_id') final  String id;
@override final  String rid;
@override@JsonKey(name: 'msg') final  String text;
@override final  DateTime ts;
@override@JsonKey(name: 'u') final  UserRef author;
@override@JsonKey(name: '_updatedAt') final  DateTime? updatedAt;
/// Typ wiadomości systemowej, np. `uj`; zwykła wiadomość go nie ma.
@override@JsonKey(name: 't') final  String? systemType;
/// Nadana albo odebrana rola w wiadomościach `subscription-role-*`.
@override final  String? role;
/// Treść rozłożona przez serwer na drzewo. Brak oznacza, że trzeba pokazać [text].
 final  List<Object?>? _md;
/// Treść rozłożona przez serwer na drzewo. Brak oznacza, że trzeba pokazać [text].
@override List<Object?>? get md {
  final value = _md;
  if (value == null) return null;
  if (_md is EqualUnmodifiableListView) return _md;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(value);
}

 final  List<Attachment> _attachments;
@override@JsonKey() List<Attachment> get attachments {
  if (_attachments is EqualUnmodifiableListView) return _attachments;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_attachments);
}

 final  List<MessageFile> _files;
@override@JsonKey() List<MessageFile> get files {
  if (_files is EqualUnmodifiableListView) return _files;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_files);
}

/// Załączniki sprzed usunięcia plików przez serwer po terminie (`filesOnly`), zachowane
/// przy włączonym archiwum: aplikacja pokazuje je, gdy ma kopie plików. Tylko od klienta:
/// baza nigdy nie bierze tego pola z serwera.
 final  List<Attachment>? _prunedAttachments;
/// Załączniki sprzed usunięcia plików przez serwer po terminie (`filesOnly`), zachowane
/// przy włączonym archiwum: aplikacja pokazuje je, gdy ma kopie plików. Tylko od klienta:
/// baza nigdy nie bierze tego pola z serwera.
@override@JsonKey(name: '_prunedAttachments') List<Attachment>? get prunedAttachments {
  final value = _prunedAttachments;
  if (value == null) return null;
  if (_prunedAttachments is EqualUnmodifiableListView) return _prunedAttachments;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(value);
}

 final  List<UrlPreview> _urls;
@override@JsonKey() List<UrlPreview> get urls {
  if (_urls is EqualUnmodifiableListView) return _urls;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_urls);
}

 final  List<UserRef> _mentions;
@override@JsonKey() List<UserRef> get mentions {
  if (_mentions is EqualUnmodifiableListView) return _mentions;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_mentions);
}

 final  List<ChannelRef> _channels;
@override@JsonKey() List<ChannelRef> get channels {
  if (_channels is EqualUnmodifiableListView) return _channels;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_channels);
}

/// Klucz to kod emoji z dwukropkami, np. `:thumbsup:`.
 final  Map<String, Reaction> _reactions;
/// Klucz to kod emoji z dwukropkami, np. `:thumbsup:`.
@override@JsonKey() Map<String, Reaction> get reactions {
  if (_reactions is EqualUnmodifiableMapView) return _reactions;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableMapView(_reactions);
}

/// Bloki UiKit w surowej postaci.
 final  List<Object?>? _blocks;
/// Bloki UiKit w surowej postaci.
@override List<Object?>? get blocks {
  final value = _blocks;
  if (value == null) return null;
  if (_blocks is EqualUnmodifiableListView) return _blocks;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(value);
}

/// Wątek, do którego należy odpowiedź.
@override@JsonKey(name: 'tmid') final  String? threadId;
@override@JsonKey(name: 'tshow') final  bool showInChannel;
@override@JsonKey(name: 'tcount') final  int threadCount;
@override@JsonKey(name: 'tlm') final  DateTime? threadLastReplyAt;
 final  List<String> _threadParticipants;
@override@JsonKey(name: 'replies') List<String> get threadParticipants {
  if (_threadParticipants is EqualUnmodifiableListView) return _threadParticipants;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_threadParticipants);
}

/// Dyskusja utworzona z tej wiadomości.
@override@JsonKey(name: 'drid') final  String? discussionId;
@override@JsonKey(name: 'dcount') final  int discussionCount;
@override@JsonKey(name: 'dlm') final  DateTime? discussionLastMessageAt;
@override@JsonKey() final  bool pinned;
 final  List<UserRef> _starred;
@override@JsonKey() List<UserRef> get starred {
  if (_starred is EqualUnmodifiableListView) return _starred;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_starred);
}

@override final  DateTime? editedAt;
@override final  UserRef? editedBy;
@override@JsonKey() final  bool groupable;
@override final  String? alias;
@override final  String? avatar;
@override final  String? emoji;
@override@JsonKey(includeFromJson: false, includeToJson: false) final  DeliveryStatus delivery;
/// Szyfrogram wiadomości E2EE (`content`: `algorithm`, `kid`, `iv`, `ciphertext`). Zostaje
/// także po odszyfrowaniu: ta sama treść z serwera nie musi być odszyfrowywana drugi raz.
 final  Json? _e2eContent;
/// Szyfrogram wiadomości E2EE (`content`: `algorithm`, `kid`, `iv`, `ciphertext`). Zostaje
/// także po odszyfrowaniu: ta sama treść z serwera nie musi być odszyfrowywana drugi raz.
@override@JsonKey(name: 'content', fromJson: jsonObjectOrNull) Json? get e2eContent {
  final value = _e2eContent;
  if (value == null) return null;
  if (_e2eContent is EqualUnmodifiableMapView) return _e2eContent;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableMapView(value);
}

/// Stan szyfrowania na tym urządzeniu; null dla zwykłej wiadomości. Tylko od klienta.
@override@JsonKey(includeFromJson: false, includeToJson: false) final  E2eMessageState? e2e;
/// Powód blokady wysyłki w pokoju szyfrowanym (patrz [DeliveryStatus]); null bez blokady.
/// Tylko od klienta.
@override@JsonKey(includeFromJson: false, includeToJson: false) final  E2eSendBlockReason? sendBlock;
/// Kiedy serwer usunął wiadomość po terminie przechowywania, a lokalne archiwum ją
/// zachowało; null dla wiadomości, która jest na serwerze. Tylko od klienta.
@override@JsonKey(includeFromJson: false, includeToJson: false) final  DateTime? archivedAt;

/// Create a copy of Message
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$MessageCopyWith<_Message> get copyWith => __$MessageCopyWithImpl<_Message>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$MessageToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _Message&&(identical(other.id, id) || other.id == id)&&(identical(other.rid, rid) || other.rid == rid)&&(identical(other.text, text) || other.text == text)&&(identical(other.ts, ts) || other.ts == ts)&&(identical(other.author, author) || other.author == author)&&(identical(other.updatedAt, updatedAt) || other.updatedAt == updatedAt)&&(identical(other.systemType, systemType) || other.systemType == systemType)&&(identical(other.role, role) || other.role == role)&&const DeepCollectionEquality().equals(other.md, _md)&&const DeepCollectionEquality().equals(other.attachments, _attachments)&&const DeepCollectionEquality().equals(other.files, _files)&&const DeepCollectionEquality().equals(other.prunedAttachments, _prunedAttachments)&&const DeepCollectionEquality().equals(other.urls, _urls)&&const DeepCollectionEquality().equals(other.mentions, _mentions)&&const DeepCollectionEquality().equals(other.channels, _channels)&&const DeepCollectionEquality().equals(other.reactions, _reactions)&&const DeepCollectionEquality().equals(other.blocks, _blocks)&&(identical(other.threadId, threadId) || other.threadId == threadId)&&(identical(other.showInChannel, showInChannel) || other.showInChannel == showInChannel)&&(identical(other.threadCount, threadCount) || other.threadCount == threadCount)&&(identical(other.threadLastReplyAt, threadLastReplyAt) || other.threadLastReplyAt == threadLastReplyAt)&&const DeepCollectionEquality().equals(other.threadParticipants, _threadParticipants)&&(identical(other.discussionId, discussionId) || other.discussionId == discussionId)&&(identical(other.discussionCount, discussionCount) || other.discussionCount == discussionCount)&&(identical(other.discussionLastMessageAt, discussionLastMessageAt) || other.discussionLastMessageAt == discussionLastMessageAt)&&(identical(other.pinned, pinned) || other.pinned == pinned)&&const DeepCollectionEquality().equals(other.starred, _starred)&&(identical(other.editedAt, editedAt) || other.editedAt == editedAt)&&(identical(other.editedBy, editedBy) || other.editedBy == editedBy)&&(identical(other.groupable, groupable) || other.groupable == groupable)&&(identical(other.alias, alias) || other.alias == alias)&&(identical(other.avatar, avatar) || other.avatar == avatar)&&(identical(other.emoji, emoji) || other.emoji == emoji)&&(identical(other.delivery, delivery) || other.delivery == delivery)&&const DeepCollectionEquality().equals(other.e2eContent, _e2eContent)&&(identical(other.e2e, e2e) || other.e2e == e2e)&&(identical(other.sendBlock, sendBlock) || other.sendBlock == sendBlock)&&(identical(other.archivedAt, archivedAt) || other.archivedAt == archivedAt));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hashAll([runtimeType,id,rid,text,ts,author,updatedAt,systemType,role,const DeepCollectionEquality().hash(_md),const DeepCollectionEquality().hash(_attachments),const DeepCollectionEquality().hash(_files),const DeepCollectionEquality().hash(_prunedAttachments),const DeepCollectionEquality().hash(_urls),const DeepCollectionEquality().hash(_mentions),const DeepCollectionEquality().hash(_channels),const DeepCollectionEquality().hash(_reactions),const DeepCollectionEquality().hash(_blocks),threadId,showInChannel,threadCount,threadLastReplyAt,const DeepCollectionEquality().hash(_threadParticipants),discussionId,discussionCount,discussionLastMessageAt,pinned,const DeepCollectionEquality().hash(_starred),editedAt,editedBy,groupable,alias,avatar,emoji,delivery,const DeepCollectionEquality().hash(_e2eContent),e2e,sendBlock,archivedAt]);
}

@override
String toString() {
    return 'Message(id: $id, rid: $rid, text: $text, ts: $ts, author: $author, updatedAt: $updatedAt, systemType: $systemType, role: $role, md: $md, attachments: $attachments, files: $files, prunedAttachments: $prunedAttachments, urls: $urls, mentions: $mentions, channels: $channels, reactions: $reactions, blocks: $blocks, threadId: $threadId, showInChannel: $showInChannel, threadCount: $threadCount, threadLastReplyAt: $threadLastReplyAt, threadParticipants: $threadParticipants, discussionId: $discussionId, discussionCount: $discussionCount, discussionLastMessageAt: $discussionLastMessageAt, pinned: $pinned, starred: $starred, editedAt: $editedAt, editedBy: $editedBy, groupable: $groupable, alias: $alias, avatar: $avatar, emoji: $emoji, delivery: $delivery, e2eContent: $e2eContent, e2e: $e2e, sendBlock: $sendBlock, archivedAt: $archivedAt)';
}


}

/// @nodoc
abstract mixin class _$MessageCopyWith<$Res> implements $MessageCopyWith<$Res> {
  factory _$MessageCopyWith(_Message value, $Res Function(_Message) _then) = __$MessageCopyWithImpl;
@override @useResult
$Res call({
@JsonKey(name: '_id') String id, String rid,@JsonKey(name: 'msg') String text, DateTime ts,@JsonKey(name: 'u') UserRef author,@JsonKey(name: '_updatedAt') DateTime? updatedAt,@JsonKey(name: 't') String? systemType, String? role, List<Object?>? md, List<Attachment> attachments, List<MessageFile> files,@JsonKey(name: '_prunedAttachments') List<Attachment>? prunedAttachments, List<UrlPreview> urls, List<UserRef> mentions, List<ChannelRef> channels, Map<String, Reaction> reactions, List<Object?>? blocks,@JsonKey(name: 'tmid') String? threadId,@JsonKey(name: 'tshow') bool showInChannel,@JsonKey(name: 'tcount') int threadCount,@JsonKey(name: 'tlm') DateTime? threadLastReplyAt,@JsonKey(name: 'replies') List<String> threadParticipants,@JsonKey(name: 'drid') String? discussionId,@JsonKey(name: 'dcount') int discussionCount,@JsonKey(name: 'dlm') DateTime? discussionLastMessageAt, bool pinned, List<UserRef> starred, DateTime? editedAt, UserRef? editedBy, bool groupable, String? alias, String? avatar, String? emoji,@JsonKey(includeFromJson: false, includeToJson: false) DeliveryStatus delivery,@JsonKey(name: 'content', fromJson: jsonObjectOrNull) Json? e2eContent,@JsonKey(includeFromJson: false, includeToJson: false) E2eMessageState? e2e,@JsonKey(includeFromJson: false, includeToJson: false) E2eSendBlockReason? sendBlock,@JsonKey(includeFromJson: false, includeToJson: false) DateTime? archivedAt
});


@override $UserRefCopyWith<$Res> get author;@override $UserRefCopyWith<$Res>? get editedBy;

}
/// @nodoc
class __$MessageCopyWithImpl<$Res>
    implements _$MessageCopyWith<$Res> {
  __$MessageCopyWithImpl(this._self, this._then);

  final _Message _self;
  final $Res Function(_Message) _then;

/// Create a copy of Message
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? rid = null,Object? text = null,Object? ts = null,Object? author = null,Object? updatedAt = freezed,Object? systemType = freezed,Object? role = freezed,Object? md = freezed,Object? attachments = null,Object? files = null,Object? prunedAttachments = freezed,Object? urls = null,Object? mentions = null,Object? channels = null,Object? reactions = null,Object? blocks = freezed,Object? threadId = freezed,Object? showInChannel = null,Object? threadCount = null,Object? threadLastReplyAt = freezed,Object? threadParticipants = null,Object? discussionId = freezed,Object? discussionCount = null,Object? discussionLastMessageAt = freezed,Object? pinned = null,Object? starred = null,Object? editedAt = freezed,Object? editedBy = freezed,Object? groupable = null,Object? alias = freezed,Object? avatar = freezed,Object? emoji = freezed,Object? delivery = null,Object? e2eContent = freezed,Object? e2e = freezed,Object? sendBlock = freezed,Object? archivedAt = freezed,}) {
  return _then(_Message(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,rid: null == rid ? _self.rid : rid // ignore: cast_nullable_to_non_nullable
as String,text: null == text ? _self.text : text // ignore: cast_nullable_to_non_nullable
as String,ts: null == ts ? _self.ts : ts // ignore: cast_nullable_to_non_nullable
as DateTime,author: null == author ? _self.author : author // ignore: cast_nullable_to_non_nullable
as UserRef,updatedAt: freezed == updatedAt ? _self.updatedAt : updatedAt // ignore: cast_nullable_to_non_nullable
as DateTime?,systemType: freezed == systemType ? _self.systemType : systemType // ignore: cast_nullable_to_non_nullable
as String?,role: freezed == role ? _self.role : role // ignore: cast_nullable_to_non_nullable
as String?,md: freezed == md ? _self._md : md // ignore: cast_nullable_to_non_nullable
as List<Object?>?,attachments: null == attachments ? _self._attachments : attachments // ignore: cast_nullable_to_non_nullable
as List<Attachment>,files: null == files ? _self._files : files // ignore: cast_nullable_to_non_nullable
as List<MessageFile>,prunedAttachments: freezed == prunedAttachments ? _self._prunedAttachments : prunedAttachments // ignore: cast_nullable_to_non_nullable
as List<Attachment>?,urls: null == urls ? _self._urls : urls // ignore: cast_nullable_to_non_nullable
as List<UrlPreview>,mentions: null == mentions ? _self._mentions : mentions // ignore: cast_nullable_to_non_nullable
as List<UserRef>,channels: null == channels ? _self._channels : channels // ignore: cast_nullable_to_non_nullable
as List<ChannelRef>,reactions: null == reactions ? _self._reactions : reactions // ignore: cast_nullable_to_non_nullable
as Map<String, Reaction>,blocks: freezed == blocks ? _self._blocks : blocks // ignore: cast_nullable_to_non_nullable
as List<Object?>?,threadId: freezed == threadId ? _self.threadId : threadId // ignore: cast_nullable_to_non_nullable
as String?,showInChannel: null == showInChannel ? _self.showInChannel : showInChannel // ignore: cast_nullable_to_non_nullable
as bool,threadCount: null == threadCount ? _self.threadCount : threadCount // ignore: cast_nullable_to_non_nullable
as int,threadLastReplyAt: freezed == threadLastReplyAt ? _self.threadLastReplyAt : threadLastReplyAt // ignore: cast_nullable_to_non_nullable
as DateTime?,threadParticipants: null == threadParticipants ? _self._threadParticipants : threadParticipants // ignore: cast_nullable_to_non_nullable
as List<String>,discussionId: freezed == discussionId ? _self.discussionId : discussionId // ignore: cast_nullable_to_non_nullable
as String?,discussionCount: null == discussionCount ? _self.discussionCount : discussionCount // ignore: cast_nullable_to_non_nullable
as int,discussionLastMessageAt: freezed == discussionLastMessageAt ? _self.discussionLastMessageAt : discussionLastMessageAt // ignore: cast_nullable_to_non_nullable
as DateTime?,pinned: null == pinned ? _self.pinned : pinned // ignore: cast_nullable_to_non_nullable
as bool,starred: null == starred ? _self._starred : starred // ignore: cast_nullable_to_non_nullable
as List<UserRef>,editedAt: freezed == editedAt ? _self.editedAt : editedAt // ignore: cast_nullable_to_non_nullable
as DateTime?,editedBy: freezed == editedBy ? _self.editedBy : editedBy // ignore: cast_nullable_to_non_nullable
as UserRef?,groupable: null == groupable ? _self.groupable : groupable // ignore: cast_nullable_to_non_nullable
as bool,alias: freezed == alias ? _self.alias : alias // ignore: cast_nullable_to_non_nullable
as String?,avatar: freezed == avatar ? _self.avatar : avatar // ignore: cast_nullable_to_non_nullable
as String?,emoji: freezed == emoji ? _self.emoji : emoji // ignore: cast_nullable_to_non_nullable
as String?,delivery: null == delivery ? _self.delivery : delivery // ignore: cast_nullable_to_non_nullable
as DeliveryStatus,e2eContent: freezed == e2eContent ? _self._e2eContent : e2eContent // ignore: cast_nullable_to_non_nullable
as Json?,e2e: freezed == e2e ? _self.e2e : e2e // ignore: cast_nullable_to_non_nullable
as E2eMessageState?,sendBlock: freezed == sendBlock ? _self.sendBlock : sendBlock // ignore: cast_nullable_to_non_nullable
as E2eSendBlockReason?,archivedAt: freezed == archivedAt ? _self.archivedAt : archivedAt // ignore: cast_nullable_to_non_nullable
as DateTime?,
  ));
}

/// Create a copy of Message
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$UserRefCopyWith<$Res> get author {
  
  return $UserRefCopyWith<$Res>(_self.author, (value) {
    return _then(_self.copyWith(author: value));
  });
}/// Create a copy of Message
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$UserRefCopyWith<$Res>? get editedBy {
    if (_self.editedBy == null) {
    return null;
  }

  return $UserRefCopyWith<$Res>(_self.editedBy!, (value) {
    return _then(_self.copyWith(editedBy: value));
  });
}
}


/// @nodoc
mixin _$Reaction {

 List<String> get usernames;
/// Create a copy of Reaction
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ReactionCopyWith<Reaction> get copyWith => _$ReactionCopyWithImpl<Reaction>(this as Reaction, _$identity);

  /// Serializes this Reaction to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as Reaction;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is Reaction&&const DeepCollectionEquality().equals(other.usernames, _this.usernames));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as Reaction;
  return Object.hash(runtimeType,const DeepCollectionEquality().hash(_this.usernames));
}

@override
String toString() {
  final _this = this as Reaction;
  return 'Reaction(usernames: ${_this.usernames})';
}


}

/// @nodoc
abstract mixin class $ReactionCopyWith<$Res>  {
  factory $ReactionCopyWith(Reaction value, $Res Function(Reaction) _then) = _$ReactionCopyWithImpl;
@useResult
$Res call({
 List<String> usernames
});




}
/// @nodoc
class _$ReactionCopyWithImpl<$Res>
    implements $ReactionCopyWith<$Res> {
  _$ReactionCopyWithImpl(this._self, this._then);

  final Reaction _self;
  final $Res Function(Reaction) _then;

/// Create a copy of Reaction
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? usernames = null,}) {
  return _then(Reaction(
usernames: null == usernames ? _self.usernames : usernames // ignore: cast_nullable_to_non_nullable
as List<String>,
  ));
}

}


/// Adds pattern-matching-related methods to [Reaction].
extension ReactionPatterns on Reaction {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _Reaction value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _Reaction() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _Reaction value)  $default,){
final _that = this;
switch (_that) {
case _Reaction():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _Reaction value)?  $default,){
final _that = this;
switch (_that) {
case _Reaction() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( List<String> usernames)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _Reaction() when $default != null:
return $default(_that.usernames);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( List<String> usernames)  $default,) {final _that = this;
switch (_that) {
case _Reaction():
return $default(_that.usernames);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( List<String> usernames)?  $default,) {final _that = this;
switch (_that) {
case _Reaction() when $default != null:
return $default(_that.usernames);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _Reaction implements Reaction {
  const _Reaction({ List<String> usernames = const <String>[]}): _usernames = usernames;
  factory _Reaction.fromJson(Map<String, dynamic> json) => _$ReactionFromJson(json);

 final  List<String> _usernames;
@override@JsonKey() List<String> get usernames {
  if (_usernames is EqualUnmodifiableListView) return _usernames;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_usernames);
}


/// Create a copy of Reaction
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$ReactionCopyWith<_Reaction> get copyWith => __$ReactionCopyWithImpl<_Reaction>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$ReactionToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _Reaction&&const DeepCollectionEquality().equals(other.usernames, _usernames));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,const DeepCollectionEquality().hash(_usernames));
}

@override
String toString() {
    return 'Reaction(usernames: $usernames)';
}


}

/// @nodoc
abstract mixin class _$ReactionCopyWith<$Res> implements $ReactionCopyWith<$Res> {
  factory _$ReactionCopyWith(_Reaction value, $Res Function(_Reaction) _then) = __$ReactionCopyWithImpl;
@override @useResult
$Res call({
 List<String> usernames
});




}
/// @nodoc
class __$ReactionCopyWithImpl<$Res>
    implements _$ReactionCopyWith<$Res> {
  __$ReactionCopyWithImpl(this._self, this._then);

  final _Reaction _self;
  final $Res Function(_Reaction) _then;

/// Create a copy of Reaction
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? usernames = null,}) {
  return _then(_Reaction(
usernames: null == usernames ? _self._usernames : usernames // ignore: cast_nullable_to_non_nullable
as List<String>,
  ));
}


}


/// @nodoc
mixin _$ChannelRef {

@JsonKey(name: '_id') String? get id; String? get name;@JsonKey(name: 'fname') String? get friendlyName;
/// Create a copy of ChannelRef
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ChannelRefCopyWith<ChannelRef> get copyWith => _$ChannelRefCopyWithImpl<ChannelRef>(this as ChannelRef, _$identity);

  /// Serializes this ChannelRef to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as ChannelRef;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ChannelRef&&(identical(other.id, _this.id) || other.id == _this.id)&&(identical(other.name, _this.name) || other.name == _this.name)&&(identical(other.friendlyName, _this.friendlyName) || other.friendlyName == _this.friendlyName));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as ChannelRef;
  return Object.hash(runtimeType,_this.id,_this.name,_this.friendlyName);
}

@override
String toString() {
  final _this = this as ChannelRef;
  return 'ChannelRef(id: ${_this.id}, name: ${_this.name}, friendlyName: ${_this.friendlyName})';
}


}

/// @nodoc
abstract mixin class $ChannelRefCopyWith<$Res>  {
  factory $ChannelRefCopyWith(ChannelRef value, $Res Function(ChannelRef) _then) = _$ChannelRefCopyWithImpl;
@useResult
$Res call({
@JsonKey(name: '_id') String? id, String? name,@JsonKey(name: 'fname') String? friendlyName
});




}
/// @nodoc
class _$ChannelRefCopyWithImpl<$Res>
    implements $ChannelRefCopyWith<$Res> {
  _$ChannelRefCopyWithImpl(this._self, this._then);

  final ChannelRef _self;
  final $Res Function(ChannelRef) _then;

/// Create a copy of ChannelRef
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = freezed,Object? name = freezed,Object? friendlyName = freezed,}) {
  return _then(ChannelRef(
id: freezed == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String?,name: freezed == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String?,friendlyName: freezed == friendlyName ? _self.friendlyName : friendlyName // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}

}


/// Adds pattern-matching-related methods to [ChannelRef].
extension ChannelRefPatterns on ChannelRef {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _ChannelRef value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _ChannelRef() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _ChannelRef value)  $default,){
final _that = this;
switch (_that) {
case _ChannelRef():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _ChannelRef value)?  $default,){
final _that = this;
switch (_that) {
case _ChannelRef() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function(@JsonKey(name: '_id')  String? id,  String? name, @JsonKey(name: 'fname')  String? friendlyName)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _ChannelRef() when $default != null:
return $default(_that.id,_that.name,_that.friendlyName);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function(@JsonKey(name: '_id')  String? id,  String? name, @JsonKey(name: 'fname')  String? friendlyName)  $default,) {final _that = this;
switch (_that) {
case _ChannelRef():
return $default(_that.id,_that.name,_that.friendlyName);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function(@JsonKey(name: '_id')  String? id,  String? name, @JsonKey(name: 'fname')  String? friendlyName)?  $default,) {final _that = this;
switch (_that) {
case _ChannelRef() when $default != null:
return $default(_that.id,_that.name,_that.friendlyName);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _ChannelRef implements ChannelRef {
  const _ChannelRef({@JsonKey(name: '_id') this.id, this.name, @JsonKey(name: 'fname') this.friendlyName});
  factory _ChannelRef.fromJson(Map<String, dynamic> json) => _$ChannelRefFromJson(json);

@override@JsonKey(name: '_id') final  String? id;
@override final  String? name;
@override@JsonKey(name: 'fname') final  String? friendlyName;

/// Create a copy of ChannelRef
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$ChannelRefCopyWith<_ChannelRef> get copyWith => __$ChannelRefCopyWithImpl<_ChannelRef>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$ChannelRefToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _ChannelRef&&(identical(other.id, id) || other.id == id)&&(identical(other.name, name) || other.name == name)&&(identical(other.friendlyName, friendlyName) || other.friendlyName == friendlyName));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,id,name,friendlyName);
}

@override
String toString() {
    return 'ChannelRef(id: $id, name: $name, friendlyName: $friendlyName)';
}


}

/// @nodoc
abstract mixin class _$ChannelRefCopyWith<$Res> implements $ChannelRefCopyWith<$Res> {
  factory _$ChannelRefCopyWith(_ChannelRef value, $Res Function(_ChannelRef) _then) = __$ChannelRefCopyWithImpl;
@override @useResult
$Res call({
@JsonKey(name: '_id') String? id, String? name,@JsonKey(name: 'fname') String? friendlyName
});




}
/// @nodoc
class __$ChannelRefCopyWithImpl<$Res>
    implements _$ChannelRefCopyWith<$Res> {
  __$ChannelRefCopyWithImpl(this._self, this._then);

  final _ChannelRef _self;
  final $Res Function(_ChannelRef) _then;

/// Create a copy of ChannelRef
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = freezed,Object? name = freezed,Object? friendlyName = freezed,}) {
  return _then(_ChannelRef(
id: freezed == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String?,name: freezed == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String?,friendlyName: freezed == friendlyName ? _self.friendlyName : friendlyName // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}


}


/// @nodoc
mixin _$MessageFile {

@JsonKey(name: '_id') String get id; String get name;@JsonKey(name: 'type') String? get mimeType; int? get size;
/// Create a copy of MessageFile
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$MessageFileCopyWith<MessageFile> get copyWith => _$MessageFileCopyWithImpl<MessageFile>(this as MessageFile, _$identity);

  /// Serializes this MessageFile to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as MessageFile;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is MessageFile&&(identical(other.id, _this.id) || other.id == _this.id)&&(identical(other.name, _this.name) || other.name == _this.name)&&(identical(other.mimeType, _this.mimeType) || other.mimeType == _this.mimeType)&&(identical(other.size, _this.size) || other.size == _this.size));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as MessageFile;
  return Object.hash(runtimeType,_this.id,_this.name,_this.mimeType,_this.size);
}

@override
String toString() {
  final _this = this as MessageFile;
  return 'MessageFile(id: ${_this.id}, name: ${_this.name}, mimeType: ${_this.mimeType}, size: ${_this.size})';
}


}

/// @nodoc
abstract mixin class $MessageFileCopyWith<$Res>  {
  factory $MessageFileCopyWith(MessageFile value, $Res Function(MessageFile) _then) = _$MessageFileCopyWithImpl;
@useResult
$Res call({
@JsonKey(name: '_id') String id, String name,@JsonKey(name: 'type') String? mimeType, int? size
});




}
/// @nodoc
class _$MessageFileCopyWithImpl<$Res>
    implements $MessageFileCopyWith<$Res> {
  _$MessageFileCopyWithImpl(this._self, this._then);

  final MessageFile _self;
  final $Res Function(MessageFile) _then;

/// Create a copy of MessageFile
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? name = null,Object? mimeType = freezed,Object? size = freezed,}) {
  return _then(MessageFile(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,mimeType: freezed == mimeType ? _self.mimeType : mimeType // ignore: cast_nullable_to_non_nullable
as String?,size: freezed == size ? _self.size : size // ignore: cast_nullable_to_non_nullable
as int?,
  ));
}

}


/// Adds pattern-matching-related methods to [MessageFile].
extension MessageFilePatterns on MessageFile {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _MessageFile value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _MessageFile() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _MessageFile value)  $default,){
final _that = this;
switch (_that) {
case _MessageFile():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _MessageFile value)?  $default,){
final _that = this;
switch (_that) {
case _MessageFile() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function(@JsonKey(name: '_id')  String id,  String name, @JsonKey(name: 'type')  String? mimeType,  int? size)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _MessageFile() when $default != null:
return $default(_that.id,_that.name,_that.mimeType,_that.size);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function(@JsonKey(name: '_id')  String id,  String name, @JsonKey(name: 'type')  String? mimeType,  int? size)  $default,) {final _that = this;
switch (_that) {
case _MessageFile():
return $default(_that.id,_that.name,_that.mimeType,_that.size);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function(@JsonKey(name: '_id')  String id,  String name, @JsonKey(name: 'type')  String? mimeType,  int? size)?  $default,) {final _that = this;
switch (_that) {
case _MessageFile() when $default != null:
return $default(_that.id,_that.name,_that.mimeType,_that.size);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _MessageFile implements MessageFile {
  const _MessageFile({@JsonKey(name: '_id') required this.id, this.name = '', @JsonKey(name: 'type') this.mimeType, this.size});
  factory _MessageFile.fromJson(Map<String, dynamic> json) => _$MessageFileFromJson(json);

@override@JsonKey(name: '_id') final  String id;
@override@JsonKey() final  String name;
@override@JsonKey(name: 'type') final  String? mimeType;
@override final  int? size;

/// Create a copy of MessageFile
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$MessageFileCopyWith<_MessageFile> get copyWith => __$MessageFileCopyWithImpl<_MessageFile>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$MessageFileToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _MessageFile&&(identical(other.id, id) || other.id == id)&&(identical(other.name, name) || other.name == name)&&(identical(other.mimeType, mimeType) || other.mimeType == mimeType)&&(identical(other.size, size) || other.size == size));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,id,name,mimeType,size);
}

@override
String toString() {
    return 'MessageFile(id: $id, name: $name, mimeType: $mimeType, size: $size)';
}


}

/// @nodoc
abstract mixin class _$MessageFileCopyWith<$Res> implements $MessageFileCopyWith<$Res> {
  factory _$MessageFileCopyWith(_MessageFile value, $Res Function(_MessageFile) _then) = __$MessageFileCopyWithImpl;
@override @useResult
$Res call({
@JsonKey(name: '_id') String id, String name,@JsonKey(name: 'type') String? mimeType, int? size
});




}
/// @nodoc
class __$MessageFileCopyWithImpl<$Res>
    implements _$MessageFileCopyWith<$Res> {
  __$MessageFileCopyWithImpl(this._self, this._then);

  final _MessageFile _self;
  final $Res Function(_MessageFile) _then;

/// Create a copy of MessageFile
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? name = null,Object? mimeType = freezed,Object? size = freezed,}) {
  return _then(_MessageFile(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,mimeType: freezed == mimeType ? _self.mimeType : mimeType // ignore: cast_nullable_to_non_nullable
as String?,size: freezed == size ? _self.size : size // ignore: cast_nullable_to_non_nullable
as int?,
  ));
}


}


/// @nodoc
mixin _$UrlPreview {

 String get url;@JsonKey(fromJson: _metaFromJson) Json get meta; bool get ignoreParse;
/// Create a copy of UrlPreview
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$UrlPreviewCopyWith<UrlPreview> get copyWith => _$UrlPreviewCopyWithImpl<UrlPreview>(this as UrlPreview, _$identity);

  /// Serializes this UrlPreview to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as UrlPreview;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is UrlPreview&&(identical(other.url, _this.url) || other.url == _this.url)&&const DeepCollectionEquality().equals(other.meta, _this.meta)&&(identical(other.ignoreParse, _this.ignoreParse) || other.ignoreParse == _this.ignoreParse));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as UrlPreview;
  return Object.hash(runtimeType,_this.url,const DeepCollectionEquality().hash(_this.meta),_this.ignoreParse);
}

@override
String toString() {
  final _this = this as UrlPreview;
  return 'UrlPreview(url: ${_this.url}, meta: ${_this.meta}, ignoreParse: ${_this.ignoreParse})';
}


}

/// @nodoc
abstract mixin class $UrlPreviewCopyWith<$Res>  {
  factory $UrlPreviewCopyWith(UrlPreview value, $Res Function(UrlPreview) _then) = _$UrlPreviewCopyWithImpl;
@useResult
$Res call({
 String url,@JsonKey(fromJson: _metaFromJson) Json meta, bool ignoreParse
});




}
/// @nodoc
class _$UrlPreviewCopyWithImpl<$Res>
    implements $UrlPreviewCopyWith<$Res> {
  _$UrlPreviewCopyWithImpl(this._self, this._then);

  final UrlPreview _self;
  final $Res Function(UrlPreview) _then;

/// Create a copy of UrlPreview
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? url = null,Object? meta = null,Object? ignoreParse = null,}) {
  return _then(UrlPreview(
url: null == url ? _self.url : url // ignore: cast_nullable_to_non_nullable
as String,meta: null == meta ? _self.meta : meta // ignore: cast_nullable_to_non_nullable
as Json,ignoreParse: null == ignoreParse ? _self.ignoreParse : ignoreParse // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}

}


/// Adds pattern-matching-related methods to [UrlPreview].
extension UrlPreviewPatterns on UrlPreview {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _UrlPreview value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _UrlPreview() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _UrlPreview value)  $default,){
final _that = this;
switch (_that) {
case _UrlPreview():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _UrlPreview value)?  $default,){
final _that = this;
switch (_that) {
case _UrlPreview() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String url, @JsonKey(fromJson: _metaFromJson)  Json meta,  bool ignoreParse)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _UrlPreview() when $default != null:
return $default(_that.url,_that.meta,_that.ignoreParse);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String url, @JsonKey(fromJson: _metaFromJson)  Json meta,  bool ignoreParse)  $default,) {final _that = this;
switch (_that) {
case _UrlPreview():
return $default(_that.url,_that.meta,_that.ignoreParse);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String url, @JsonKey(fromJson: _metaFromJson)  Json meta,  bool ignoreParse)?  $default,) {final _that = this;
switch (_that) {
case _UrlPreview() when $default != null:
return $default(_that.url,_that.meta,_that.ignoreParse);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _UrlPreview implements UrlPreview {
  const _UrlPreview({this.url = '', @JsonKey(fromJson: _metaFromJson)  Json meta = const <String, Object?>{}, this.ignoreParse = false}): _meta = meta;
  factory _UrlPreview.fromJson(Map<String, dynamic> json) => _$UrlPreviewFromJson(json);

@override@JsonKey() final  String url;
 final  Json _meta;
@override@JsonKey(fromJson: _metaFromJson) Json get meta {
  if (_meta is EqualUnmodifiableMapView) return _meta;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableMapView(_meta);
}

@override@JsonKey() final  bool ignoreParse;

/// Create a copy of UrlPreview
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$UrlPreviewCopyWith<_UrlPreview> get copyWith => __$UrlPreviewCopyWithImpl<_UrlPreview>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$UrlPreviewToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _UrlPreview&&(identical(other.url, url) || other.url == url)&&const DeepCollectionEquality().equals(other.meta, _meta)&&(identical(other.ignoreParse, ignoreParse) || other.ignoreParse == ignoreParse));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,url,const DeepCollectionEquality().hash(_meta),ignoreParse);
}

@override
String toString() {
    return 'UrlPreview(url: $url, meta: $meta, ignoreParse: $ignoreParse)';
}


}

/// @nodoc
abstract mixin class _$UrlPreviewCopyWith<$Res> implements $UrlPreviewCopyWith<$Res> {
  factory _$UrlPreviewCopyWith(_UrlPreview value, $Res Function(_UrlPreview) _then) = __$UrlPreviewCopyWithImpl;
@override @useResult
$Res call({
 String url,@JsonKey(fromJson: _metaFromJson) Json meta, bool ignoreParse
});




}
/// @nodoc
class __$UrlPreviewCopyWithImpl<$Res>
    implements _$UrlPreviewCopyWith<$Res> {
  __$UrlPreviewCopyWithImpl(this._self, this._then);

  final _UrlPreview _self;
  final $Res Function(_UrlPreview) _then;

/// Create a copy of UrlPreview
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? url = null,Object? meta = null,Object? ignoreParse = null,}) {
  return _then(_UrlPreview(
url: null == url ? _self.url : url // ignore: cast_nullable_to_non_nullable
as String,meta: null == meta ? _self._meta : meta // ignore: cast_nullable_to_non_nullable
as Json,ignoreParse: null == ignoreParse ? _self.ignoreParse : ignoreParse // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}


}


/// @nodoc
mixin _$Attachment {

 String? get type; String? get title;@JsonKey(name: 'title_link') String? get titleLink; String? get text; List<Object?>? get md; String? get description; List<Object?>? get descriptionMd; String? get color; bool get collapsed; String? get fileId; String? get format; int? get size;@JsonKey(name: 'image_url') String? get imageUrl;@JsonKey(name: 'image_type') String? get imageType;@JsonKey(name: 'image_size') int? get imageSize;@JsonKey(name: 'image_alt') String? get imageAlt;/// Mały podgląd JPEG w base64.
@JsonKey(name: 'image_preview') String? get imagePreview;@JsonKey(name: 'image_dimensions') ImageDimensions? get imageDimensions;@JsonKey(name: 'audio_url') String? get audioUrl;@JsonKey(name: 'audio_type') String? get audioType;@JsonKey(name: 'video_url') String? get videoUrl;@JsonKey(name: 'video_type') String? get videoType;@JsonKey(name: 'thumb_url') String? get thumbUrl;@JsonKey(name: 'author_name') String? get authorName;@JsonKey(name: 'author_icon') String? get authorIcon;@JsonKey(name: 'author_link') String? get authorLink;/// Odnośnik do cytowanej wiadomości. Jego obecność oznacza cytat.
@JsonKey(name: 'message_link') String? get messageLink; DateTime? get ts; List<Attachment> get attachments; List<Object?> get fields; List<Object?> get actions;/// Szyfrogram tekstu przypiętej wiadomości szyfrowanej (`message_pinned_e2e`).
@JsonKey(name: 'content', fromJson: jsonObjectOrNull) Json? get e2eContent;/// Klucz pliku szyfrowanego (`{key: JWK, iv}`) z odszyfrowanej treści wiadomości.
@JsonKey(fromJson: jsonObjectOrNull) Json? get encryption;/// Skróty jawnego pliku szyfrowanego (`{sha256}`).
@JsonKey(fromJson: jsonObjectOrNull) Json? get hashes;
/// Create a copy of Attachment
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$AttachmentCopyWith<Attachment> get copyWith => _$AttachmentCopyWithImpl<Attachment>(this as Attachment, _$identity);

  /// Serializes this Attachment to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as Attachment;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is Attachment&&(identical(other.type, _this.type) || other.type == _this.type)&&(identical(other.title, _this.title) || other.title == _this.title)&&(identical(other.titleLink, _this.titleLink) || other.titleLink == _this.titleLink)&&(identical(other.text, _this.text) || other.text == _this.text)&&const DeepCollectionEquality().equals(other.md, _this.md)&&(identical(other.description, _this.description) || other.description == _this.description)&&const DeepCollectionEquality().equals(other.descriptionMd, _this.descriptionMd)&&(identical(other.color, _this.color) || other.color == _this.color)&&(identical(other.collapsed, _this.collapsed) || other.collapsed == _this.collapsed)&&(identical(other.fileId, _this.fileId) || other.fileId == _this.fileId)&&(identical(other.format, _this.format) || other.format == _this.format)&&(identical(other.size, _this.size) || other.size == _this.size)&&(identical(other.imageUrl, _this.imageUrl) || other.imageUrl == _this.imageUrl)&&(identical(other.imageType, _this.imageType) || other.imageType == _this.imageType)&&(identical(other.imageSize, _this.imageSize) || other.imageSize == _this.imageSize)&&(identical(other.imageAlt, _this.imageAlt) || other.imageAlt == _this.imageAlt)&&(identical(other.imagePreview, _this.imagePreview) || other.imagePreview == _this.imagePreview)&&(identical(other.imageDimensions, _this.imageDimensions) || other.imageDimensions == _this.imageDimensions)&&(identical(other.audioUrl, _this.audioUrl) || other.audioUrl == _this.audioUrl)&&(identical(other.audioType, _this.audioType) || other.audioType == _this.audioType)&&(identical(other.videoUrl, _this.videoUrl) || other.videoUrl == _this.videoUrl)&&(identical(other.videoType, _this.videoType) || other.videoType == _this.videoType)&&(identical(other.thumbUrl, _this.thumbUrl) || other.thumbUrl == _this.thumbUrl)&&(identical(other.authorName, _this.authorName) || other.authorName == _this.authorName)&&(identical(other.authorIcon, _this.authorIcon) || other.authorIcon == _this.authorIcon)&&(identical(other.authorLink, _this.authorLink) || other.authorLink == _this.authorLink)&&(identical(other.messageLink, _this.messageLink) || other.messageLink == _this.messageLink)&&(identical(other.ts, _this.ts) || other.ts == _this.ts)&&const DeepCollectionEquality().equals(other.attachments, _this.attachments)&&const DeepCollectionEquality().equals(other.fields, _this.fields)&&const DeepCollectionEquality().equals(other.actions, _this.actions)&&const DeepCollectionEquality().equals(other.e2eContent, _this.e2eContent)&&const DeepCollectionEquality().equals(other.encryption, _this.encryption)&&const DeepCollectionEquality().equals(other.hashes, _this.hashes));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as Attachment;
  return Object.hashAll([runtimeType,_this.type,_this.title,_this.titleLink,_this.text,const DeepCollectionEquality().hash(_this.md),_this.description,const DeepCollectionEquality().hash(_this.descriptionMd),_this.color,_this.collapsed,_this.fileId,_this.format,_this.size,_this.imageUrl,_this.imageType,_this.imageSize,_this.imageAlt,_this.imagePreview,_this.imageDimensions,_this.audioUrl,_this.audioType,_this.videoUrl,_this.videoType,_this.thumbUrl,_this.authorName,_this.authorIcon,_this.authorLink,_this.messageLink,_this.ts,const DeepCollectionEquality().hash(_this.attachments),const DeepCollectionEquality().hash(_this.fields),const DeepCollectionEquality().hash(_this.actions),const DeepCollectionEquality().hash(_this.e2eContent),const DeepCollectionEquality().hash(_this.encryption),const DeepCollectionEquality().hash(_this.hashes)]);
}

@override
String toString() {
  final _this = this as Attachment;
  return 'Attachment(type: ${_this.type}, title: ${_this.title}, titleLink: ${_this.titleLink}, text: ${_this.text}, md: ${_this.md}, description: ${_this.description}, descriptionMd: ${_this.descriptionMd}, color: ${_this.color}, collapsed: ${_this.collapsed}, fileId: ${_this.fileId}, format: ${_this.format}, size: ${_this.size}, imageUrl: ${_this.imageUrl}, imageType: ${_this.imageType}, imageSize: ${_this.imageSize}, imageAlt: ${_this.imageAlt}, imagePreview: ${_this.imagePreview}, imageDimensions: ${_this.imageDimensions}, audioUrl: ${_this.audioUrl}, audioType: ${_this.audioType}, videoUrl: ${_this.videoUrl}, videoType: ${_this.videoType}, thumbUrl: ${_this.thumbUrl}, authorName: ${_this.authorName}, authorIcon: ${_this.authorIcon}, authorLink: ${_this.authorLink}, messageLink: ${_this.messageLink}, ts: ${_this.ts}, attachments: ${_this.attachments}, fields: ${_this.fields}, actions: ${_this.actions}, e2eContent: ${_this.e2eContent}, encryption: ${_this.encryption}, hashes: ${_this.hashes})';
}


}

/// @nodoc
abstract mixin class $AttachmentCopyWith<$Res>  {
  factory $AttachmentCopyWith(Attachment value, $Res Function(Attachment) _then) = _$AttachmentCopyWithImpl;
@useResult
$Res call({
 String? type, String? title,@JsonKey(name: 'title_link') String? titleLink, String? text, List<Object?>? md, String? description, List<Object?>? descriptionMd, String? color, bool collapsed, String? fileId, String? format, int? size,@JsonKey(name: 'image_url') String? imageUrl,@JsonKey(name: 'image_type') String? imageType,@JsonKey(name: 'image_size') int? imageSize,@JsonKey(name: 'image_alt') String? imageAlt,@JsonKey(name: 'image_preview') String? imagePreview,@JsonKey(name: 'image_dimensions') ImageDimensions? imageDimensions,@JsonKey(name: 'audio_url') String? audioUrl,@JsonKey(name: 'audio_type') String? audioType,@JsonKey(name: 'video_url') String? videoUrl,@JsonKey(name: 'video_type') String? videoType,@JsonKey(name: 'thumb_url') String? thumbUrl,@JsonKey(name: 'author_name') String? authorName,@JsonKey(name: 'author_icon') String? authorIcon,@JsonKey(name: 'author_link') String? authorLink,@JsonKey(name: 'message_link') String? messageLink, DateTime? ts, List<Attachment> attachments, List<Object?> fields, List<Object?> actions,@JsonKey(name: 'content', fromJson: jsonObjectOrNull) Json? e2eContent,@JsonKey(fromJson: jsonObjectOrNull) Json? encryption,@JsonKey(fromJson: jsonObjectOrNull) Json? hashes
});


$ImageDimensionsCopyWith<$Res>? get imageDimensions;

}
/// @nodoc
class _$AttachmentCopyWithImpl<$Res>
    implements $AttachmentCopyWith<$Res> {
  _$AttachmentCopyWithImpl(this._self, this._then);

  final Attachment _self;
  final $Res Function(Attachment) _then;

/// Create a copy of Attachment
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? type = freezed,Object? title = freezed,Object? titleLink = freezed,Object? text = freezed,Object? md = freezed,Object? description = freezed,Object? descriptionMd = freezed,Object? color = freezed,Object? collapsed = null,Object? fileId = freezed,Object? format = freezed,Object? size = freezed,Object? imageUrl = freezed,Object? imageType = freezed,Object? imageSize = freezed,Object? imageAlt = freezed,Object? imagePreview = freezed,Object? imageDimensions = freezed,Object? audioUrl = freezed,Object? audioType = freezed,Object? videoUrl = freezed,Object? videoType = freezed,Object? thumbUrl = freezed,Object? authorName = freezed,Object? authorIcon = freezed,Object? authorLink = freezed,Object? messageLink = freezed,Object? ts = freezed,Object? attachments = null,Object? fields = null,Object? actions = null,Object? e2eContent = freezed,Object? encryption = freezed,Object? hashes = freezed,}) {
  return _then(Attachment(
type: freezed == type ? _self.type : type // ignore: cast_nullable_to_non_nullable
as String?,title: freezed == title ? _self.title : title // ignore: cast_nullable_to_non_nullable
as String?,titleLink: freezed == titleLink ? _self.titleLink : titleLink // ignore: cast_nullable_to_non_nullable
as String?,text: freezed == text ? _self.text : text // ignore: cast_nullable_to_non_nullable
as String?,md: freezed == md ? _self.md : md // ignore: cast_nullable_to_non_nullable
as List<Object?>?,description: freezed == description ? _self.description : description // ignore: cast_nullable_to_non_nullable
as String?,descriptionMd: freezed == descriptionMd ? _self.descriptionMd : descriptionMd // ignore: cast_nullable_to_non_nullable
as List<Object?>?,color: freezed == color ? _self.color : color // ignore: cast_nullable_to_non_nullable
as String?,collapsed: null == collapsed ? _self.collapsed : collapsed // ignore: cast_nullable_to_non_nullable
as bool,fileId: freezed == fileId ? _self.fileId : fileId // ignore: cast_nullable_to_non_nullable
as String?,format: freezed == format ? _self.format : format // ignore: cast_nullable_to_non_nullable
as String?,size: freezed == size ? _self.size : size // ignore: cast_nullable_to_non_nullable
as int?,imageUrl: freezed == imageUrl ? _self.imageUrl : imageUrl // ignore: cast_nullable_to_non_nullable
as String?,imageType: freezed == imageType ? _self.imageType : imageType // ignore: cast_nullable_to_non_nullable
as String?,imageSize: freezed == imageSize ? _self.imageSize : imageSize // ignore: cast_nullable_to_non_nullable
as int?,imageAlt: freezed == imageAlt ? _self.imageAlt : imageAlt // ignore: cast_nullable_to_non_nullable
as String?,imagePreview: freezed == imagePreview ? _self.imagePreview : imagePreview // ignore: cast_nullable_to_non_nullable
as String?,imageDimensions: freezed == imageDimensions ? _self.imageDimensions : imageDimensions // ignore: cast_nullable_to_non_nullable
as ImageDimensions?,audioUrl: freezed == audioUrl ? _self.audioUrl : audioUrl // ignore: cast_nullable_to_non_nullable
as String?,audioType: freezed == audioType ? _self.audioType : audioType // ignore: cast_nullable_to_non_nullable
as String?,videoUrl: freezed == videoUrl ? _self.videoUrl : videoUrl // ignore: cast_nullable_to_non_nullable
as String?,videoType: freezed == videoType ? _self.videoType : videoType // ignore: cast_nullable_to_non_nullable
as String?,thumbUrl: freezed == thumbUrl ? _self.thumbUrl : thumbUrl // ignore: cast_nullable_to_non_nullable
as String?,authorName: freezed == authorName ? _self.authorName : authorName // ignore: cast_nullable_to_non_nullable
as String?,authorIcon: freezed == authorIcon ? _self.authorIcon : authorIcon // ignore: cast_nullable_to_non_nullable
as String?,authorLink: freezed == authorLink ? _self.authorLink : authorLink // ignore: cast_nullable_to_non_nullable
as String?,messageLink: freezed == messageLink ? _self.messageLink : messageLink // ignore: cast_nullable_to_non_nullable
as String?,ts: freezed == ts ? _self.ts : ts // ignore: cast_nullable_to_non_nullable
as DateTime?,attachments: null == attachments ? _self.attachments : attachments // ignore: cast_nullable_to_non_nullable
as List<Attachment>,fields: null == fields ? _self.fields : fields // ignore: cast_nullable_to_non_nullable
as List<Object?>,actions: null == actions ? _self.actions : actions // ignore: cast_nullable_to_non_nullable
as List<Object?>,e2eContent: freezed == e2eContent ? _self.e2eContent : e2eContent // ignore: cast_nullable_to_non_nullable
as Json?,encryption: freezed == encryption ? _self.encryption : encryption // ignore: cast_nullable_to_non_nullable
as Json?,hashes: freezed == hashes ? _self.hashes : hashes // ignore: cast_nullable_to_non_nullable
as Json?,
  ));
}
/// Create a copy of Attachment
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$ImageDimensionsCopyWith<$Res>? get imageDimensions {
    if (_self.imageDimensions == null) {
    return null;
  }

  return $ImageDimensionsCopyWith<$Res>(_self.imageDimensions!, (value) {
    return _then(_self.copyWith(imageDimensions: value));
  });
}
}


/// Adds pattern-matching-related methods to [Attachment].
extension AttachmentPatterns on Attachment {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _Attachment value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _Attachment() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _Attachment value)  $default,){
final _that = this;
switch (_that) {
case _Attachment():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _Attachment value)?  $default,){
final _that = this;
switch (_that) {
case _Attachment() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String? type,  String? title, @JsonKey(name: 'title_link')  String? titleLink,  String? text,  List<Object?>? md,  String? description,  List<Object?>? descriptionMd,  String? color,  bool collapsed,  String? fileId,  String? format,  int? size, @JsonKey(name: 'image_url')  String? imageUrl, @JsonKey(name: 'image_type')  String? imageType, @JsonKey(name: 'image_size')  int? imageSize, @JsonKey(name: 'image_alt')  String? imageAlt, @JsonKey(name: 'image_preview')  String? imagePreview, @JsonKey(name: 'image_dimensions')  ImageDimensions? imageDimensions, @JsonKey(name: 'audio_url')  String? audioUrl, @JsonKey(name: 'audio_type')  String? audioType, @JsonKey(name: 'video_url')  String? videoUrl, @JsonKey(name: 'video_type')  String? videoType, @JsonKey(name: 'thumb_url')  String? thumbUrl, @JsonKey(name: 'author_name')  String? authorName, @JsonKey(name: 'author_icon')  String? authorIcon, @JsonKey(name: 'author_link')  String? authorLink, @JsonKey(name: 'message_link')  String? messageLink,  DateTime? ts,  List<Attachment> attachments,  List<Object?> fields,  List<Object?> actions, @JsonKey(name: 'content', fromJson: jsonObjectOrNull)  Json? e2eContent, @JsonKey(fromJson: jsonObjectOrNull)  Json? encryption, @JsonKey(fromJson: jsonObjectOrNull)  Json? hashes)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _Attachment() when $default != null:
return $default(_that.type,_that.title,_that.titleLink,_that.text,_that.md,_that.description,_that.descriptionMd,_that.color,_that.collapsed,_that.fileId,_that.format,_that.size,_that.imageUrl,_that.imageType,_that.imageSize,_that.imageAlt,_that.imagePreview,_that.imageDimensions,_that.audioUrl,_that.audioType,_that.videoUrl,_that.videoType,_that.thumbUrl,_that.authorName,_that.authorIcon,_that.authorLink,_that.messageLink,_that.ts,_that.attachments,_that.fields,_that.actions,_that.e2eContent,_that.encryption,_that.hashes);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String? type,  String? title, @JsonKey(name: 'title_link')  String? titleLink,  String? text,  List<Object?>? md,  String? description,  List<Object?>? descriptionMd,  String? color,  bool collapsed,  String? fileId,  String? format,  int? size, @JsonKey(name: 'image_url')  String? imageUrl, @JsonKey(name: 'image_type')  String? imageType, @JsonKey(name: 'image_size')  int? imageSize, @JsonKey(name: 'image_alt')  String? imageAlt, @JsonKey(name: 'image_preview')  String? imagePreview, @JsonKey(name: 'image_dimensions')  ImageDimensions? imageDimensions, @JsonKey(name: 'audio_url')  String? audioUrl, @JsonKey(name: 'audio_type')  String? audioType, @JsonKey(name: 'video_url')  String? videoUrl, @JsonKey(name: 'video_type')  String? videoType, @JsonKey(name: 'thumb_url')  String? thumbUrl, @JsonKey(name: 'author_name')  String? authorName, @JsonKey(name: 'author_icon')  String? authorIcon, @JsonKey(name: 'author_link')  String? authorLink, @JsonKey(name: 'message_link')  String? messageLink,  DateTime? ts,  List<Attachment> attachments,  List<Object?> fields,  List<Object?> actions, @JsonKey(name: 'content', fromJson: jsonObjectOrNull)  Json? e2eContent, @JsonKey(fromJson: jsonObjectOrNull)  Json? encryption, @JsonKey(fromJson: jsonObjectOrNull)  Json? hashes)  $default,) {final _that = this;
switch (_that) {
case _Attachment():
return $default(_that.type,_that.title,_that.titleLink,_that.text,_that.md,_that.description,_that.descriptionMd,_that.color,_that.collapsed,_that.fileId,_that.format,_that.size,_that.imageUrl,_that.imageType,_that.imageSize,_that.imageAlt,_that.imagePreview,_that.imageDimensions,_that.audioUrl,_that.audioType,_that.videoUrl,_that.videoType,_that.thumbUrl,_that.authorName,_that.authorIcon,_that.authorLink,_that.messageLink,_that.ts,_that.attachments,_that.fields,_that.actions,_that.e2eContent,_that.encryption,_that.hashes);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String? type,  String? title, @JsonKey(name: 'title_link')  String? titleLink,  String? text,  List<Object?>? md,  String? description,  List<Object?>? descriptionMd,  String? color,  bool collapsed,  String? fileId,  String? format,  int? size, @JsonKey(name: 'image_url')  String? imageUrl, @JsonKey(name: 'image_type')  String? imageType, @JsonKey(name: 'image_size')  int? imageSize, @JsonKey(name: 'image_alt')  String? imageAlt, @JsonKey(name: 'image_preview')  String? imagePreview, @JsonKey(name: 'image_dimensions')  ImageDimensions? imageDimensions, @JsonKey(name: 'audio_url')  String? audioUrl, @JsonKey(name: 'audio_type')  String? audioType, @JsonKey(name: 'video_url')  String? videoUrl, @JsonKey(name: 'video_type')  String? videoType, @JsonKey(name: 'thumb_url')  String? thumbUrl, @JsonKey(name: 'author_name')  String? authorName, @JsonKey(name: 'author_icon')  String? authorIcon, @JsonKey(name: 'author_link')  String? authorLink, @JsonKey(name: 'message_link')  String? messageLink,  DateTime? ts,  List<Attachment> attachments,  List<Object?> fields,  List<Object?> actions, @JsonKey(name: 'content', fromJson: jsonObjectOrNull)  Json? e2eContent, @JsonKey(fromJson: jsonObjectOrNull)  Json? encryption, @JsonKey(fromJson: jsonObjectOrNull)  Json? hashes)?  $default,) {final _that = this;
switch (_that) {
case _Attachment() when $default != null:
return $default(_that.type,_that.title,_that.titleLink,_that.text,_that.md,_that.description,_that.descriptionMd,_that.color,_that.collapsed,_that.fileId,_that.format,_that.size,_that.imageUrl,_that.imageType,_that.imageSize,_that.imageAlt,_that.imagePreview,_that.imageDimensions,_that.audioUrl,_that.audioType,_that.videoUrl,_that.videoType,_that.thumbUrl,_that.authorName,_that.authorIcon,_that.authorLink,_that.messageLink,_that.ts,_that.attachments,_that.fields,_that.actions,_that.e2eContent,_that.encryption,_that.hashes);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()
@RcDateConverter()
class _Attachment extends Attachment {
  const _Attachment({this.type, this.title, @JsonKey(name: 'title_link') this.titleLink, this.text,  List<Object?>? md, this.description,  List<Object?>? descriptionMd, this.color, this.collapsed = false, this.fileId, this.format, this.size, @JsonKey(name: 'image_url') this.imageUrl, @JsonKey(name: 'image_type') this.imageType, @JsonKey(name: 'image_size') this.imageSize, @JsonKey(name: 'image_alt') this.imageAlt, @JsonKey(name: 'image_preview') this.imagePreview, @JsonKey(name: 'image_dimensions') this.imageDimensions, @JsonKey(name: 'audio_url') this.audioUrl, @JsonKey(name: 'audio_type') this.audioType, @JsonKey(name: 'video_url') this.videoUrl, @JsonKey(name: 'video_type') this.videoType, @JsonKey(name: 'thumb_url') this.thumbUrl, @JsonKey(name: 'author_name') this.authorName, @JsonKey(name: 'author_icon') this.authorIcon, @JsonKey(name: 'author_link') this.authorLink, @JsonKey(name: 'message_link') this.messageLink, this.ts,  List<Attachment> attachments = const <Attachment>[],  List<Object?> fields = const <Object?>[],  List<Object?> actions = const <Object?>[], @JsonKey(name: 'content', fromJson: jsonObjectOrNull)  Json? e2eContent, @JsonKey(fromJson: jsonObjectOrNull)  Json? encryption, @JsonKey(fromJson: jsonObjectOrNull)  Json? hashes}): _md = md,_descriptionMd = descriptionMd,_attachments = attachments,_fields = fields,_actions = actions,_e2eContent = e2eContent,_encryption = encryption,_hashes = hashes,super._();
  factory _Attachment.fromJson(Map<String, dynamic> json) => _$AttachmentFromJson(json);

@override final  String? type;
@override final  String? title;
@override@JsonKey(name: 'title_link') final  String? titleLink;
@override final  String? text;
 final  List<Object?>? _md;
@override List<Object?>? get md {
  final value = _md;
  if (value == null) return null;
  if (_md is EqualUnmodifiableListView) return _md;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(value);
}

@override final  String? description;
 final  List<Object?>? _descriptionMd;
@override List<Object?>? get descriptionMd {
  final value = _descriptionMd;
  if (value == null) return null;
  if (_descriptionMd is EqualUnmodifiableListView) return _descriptionMd;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(value);
}

@override final  String? color;
@override@JsonKey() final  bool collapsed;
@override final  String? fileId;
@override final  String? format;
@override final  int? size;
@override@JsonKey(name: 'image_url') final  String? imageUrl;
@override@JsonKey(name: 'image_type') final  String? imageType;
@override@JsonKey(name: 'image_size') final  int? imageSize;
@override@JsonKey(name: 'image_alt') final  String? imageAlt;
/// Mały podgląd JPEG w base64.
@override@JsonKey(name: 'image_preview') final  String? imagePreview;
@override@JsonKey(name: 'image_dimensions') final  ImageDimensions? imageDimensions;
@override@JsonKey(name: 'audio_url') final  String? audioUrl;
@override@JsonKey(name: 'audio_type') final  String? audioType;
@override@JsonKey(name: 'video_url') final  String? videoUrl;
@override@JsonKey(name: 'video_type') final  String? videoType;
@override@JsonKey(name: 'thumb_url') final  String? thumbUrl;
@override@JsonKey(name: 'author_name') final  String? authorName;
@override@JsonKey(name: 'author_icon') final  String? authorIcon;
@override@JsonKey(name: 'author_link') final  String? authorLink;
/// Odnośnik do cytowanej wiadomości. Jego obecność oznacza cytat.
@override@JsonKey(name: 'message_link') final  String? messageLink;
@override final  DateTime? ts;
 final  List<Attachment> _attachments;
@override@JsonKey() List<Attachment> get attachments {
  if (_attachments is EqualUnmodifiableListView) return _attachments;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_attachments);
}

 final  List<Object?> _fields;
@override@JsonKey() List<Object?> get fields {
  if (_fields is EqualUnmodifiableListView) return _fields;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_fields);
}

 final  List<Object?> _actions;
@override@JsonKey() List<Object?> get actions {
  if (_actions is EqualUnmodifiableListView) return _actions;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_actions);
}

/// Szyfrogram tekstu przypiętej wiadomości szyfrowanej (`message_pinned_e2e`).
 final  Json? _e2eContent;
/// Szyfrogram tekstu przypiętej wiadomości szyfrowanej (`message_pinned_e2e`).
@override@JsonKey(name: 'content', fromJson: jsonObjectOrNull) Json? get e2eContent {
  final value = _e2eContent;
  if (value == null) return null;
  if (_e2eContent is EqualUnmodifiableMapView) return _e2eContent;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableMapView(value);
}

/// Klucz pliku szyfrowanego (`{key: JWK, iv}`) z odszyfrowanej treści wiadomości.
 final  Json? _encryption;
/// Klucz pliku szyfrowanego (`{key: JWK, iv}`) z odszyfrowanej treści wiadomości.
@override@JsonKey(fromJson: jsonObjectOrNull) Json? get encryption {
  final value = _encryption;
  if (value == null) return null;
  if (_encryption is EqualUnmodifiableMapView) return _encryption;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableMapView(value);
}

/// Skróty jawnego pliku szyfrowanego (`{sha256}`).
 final  Json? _hashes;
/// Skróty jawnego pliku szyfrowanego (`{sha256}`).
@override@JsonKey(fromJson: jsonObjectOrNull) Json? get hashes {
  final value = _hashes;
  if (value == null) return null;
  if (_hashes is EqualUnmodifiableMapView) return _hashes;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableMapView(value);
}


/// Create a copy of Attachment
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$AttachmentCopyWith<_Attachment> get copyWith => __$AttachmentCopyWithImpl<_Attachment>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$AttachmentToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _Attachment&&(identical(other.type, type) || other.type == type)&&(identical(other.title, title) || other.title == title)&&(identical(other.titleLink, titleLink) || other.titleLink == titleLink)&&(identical(other.text, text) || other.text == text)&&const DeepCollectionEquality().equals(other.md, _md)&&(identical(other.description, description) || other.description == description)&&const DeepCollectionEquality().equals(other.descriptionMd, _descriptionMd)&&(identical(other.color, color) || other.color == color)&&(identical(other.collapsed, collapsed) || other.collapsed == collapsed)&&(identical(other.fileId, fileId) || other.fileId == fileId)&&(identical(other.format, format) || other.format == format)&&(identical(other.size, size) || other.size == size)&&(identical(other.imageUrl, imageUrl) || other.imageUrl == imageUrl)&&(identical(other.imageType, imageType) || other.imageType == imageType)&&(identical(other.imageSize, imageSize) || other.imageSize == imageSize)&&(identical(other.imageAlt, imageAlt) || other.imageAlt == imageAlt)&&(identical(other.imagePreview, imagePreview) || other.imagePreview == imagePreview)&&(identical(other.imageDimensions, imageDimensions) || other.imageDimensions == imageDimensions)&&(identical(other.audioUrl, audioUrl) || other.audioUrl == audioUrl)&&(identical(other.audioType, audioType) || other.audioType == audioType)&&(identical(other.videoUrl, videoUrl) || other.videoUrl == videoUrl)&&(identical(other.videoType, videoType) || other.videoType == videoType)&&(identical(other.thumbUrl, thumbUrl) || other.thumbUrl == thumbUrl)&&(identical(other.authorName, authorName) || other.authorName == authorName)&&(identical(other.authorIcon, authorIcon) || other.authorIcon == authorIcon)&&(identical(other.authorLink, authorLink) || other.authorLink == authorLink)&&(identical(other.messageLink, messageLink) || other.messageLink == messageLink)&&(identical(other.ts, ts) || other.ts == ts)&&const DeepCollectionEquality().equals(other.attachments, _attachments)&&const DeepCollectionEquality().equals(other.fields, _fields)&&const DeepCollectionEquality().equals(other.actions, _actions)&&const DeepCollectionEquality().equals(other.e2eContent, _e2eContent)&&const DeepCollectionEquality().equals(other.encryption, _encryption)&&const DeepCollectionEquality().equals(other.hashes, _hashes));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hashAll([runtimeType,type,title,titleLink,text,const DeepCollectionEquality().hash(_md),description,const DeepCollectionEquality().hash(_descriptionMd),color,collapsed,fileId,format,size,imageUrl,imageType,imageSize,imageAlt,imagePreview,imageDimensions,audioUrl,audioType,videoUrl,videoType,thumbUrl,authorName,authorIcon,authorLink,messageLink,ts,const DeepCollectionEquality().hash(_attachments),const DeepCollectionEquality().hash(_fields),const DeepCollectionEquality().hash(_actions),const DeepCollectionEquality().hash(_e2eContent),const DeepCollectionEquality().hash(_encryption),const DeepCollectionEquality().hash(_hashes)]);
}

@override
String toString() {
    return 'Attachment(type: $type, title: $title, titleLink: $titleLink, text: $text, md: $md, description: $description, descriptionMd: $descriptionMd, color: $color, collapsed: $collapsed, fileId: $fileId, format: $format, size: $size, imageUrl: $imageUrl, imageType: $imageType, imageSize: $imageSize, imageAlt: $imageAlt, imagePreview: $imagePreview, imageDimensions: $imageDimensions, audioUrl: $audioUrl, audioType: $audioType, videoUrl: $videoUrl, videoType: $videoType, thumbUrl: $thumbUrl, authorName: $authorName, authorIcon: $authorIcon, authorLink: $authorLink, messageLink: $messageLink, ts: $ts, attachments: $attachments, fields: $fields, actions: $actions, e2eContent: $e2eContent, encryption: $encryption, hashes: $hashes)';
}


}

/// @nodoc
abstract mixin class _$AttachmentCopyWith<$Res> implements $AttachmentCopyWith<$Res> {
  factory _$AttachmentCopyWith(_Attachment value, $Res Function(_Attachment) _then) = __$AttachmentCopyWithImpl;
@override @useResult
$Res call({
 String? type, String? title,@JsonKey(name: 'title_link') String? titleLink, String? text, List<Object?>? md, String? description, List<Object?>? descriptionMd, String? color, bool collapsed, String? fileId, String? format, int? size,@JsonKey(name: 'image_url') String? imageUrl,@JsonKey(name: 'image_type') String? imageType,@JsonKey(name: 'image_size') int? imageSize,@JsonKey(name: 'image_alt') String? imageAlt,@JsonKey(name: 'image_preview') String? imagePreview,@JsonKey(name: 'image_dimensions') ImageDimensions? imageDimensions,@JsonKey(name: 'audio_url') String? audioUrl,@JsonKey(name: 'audio_type') String? audioType,@JsonKey(name: 'video_url') String? videoUrl,@JsonKey(name: 'video_type') String? videoType,@JsonKey(name: 'thumb_url') String? thumbUrl,@JsonKey(name: 'author_name') String? authorName,@JsonKey(name: 'author_icon') String? authorIcon,@JsonKey(name: 'author_link') String? authorLink,@JsonKey(name: 'message_link') String? messageLink, DateTime? ts, List<Attachment> attachments, List<Object?> fields, List<Object?> actions,@JsonKey(name: 'content', fromJson: jsonObjectOrNull) Json? e2eContent,@JsonKey(fromJson: jsonObjectOrNull) Json? encryption,@JsonKey(fromJson: jsonObjectOrNull) Json? hashes
});


@override $ImageDimensionsCopyWith<$Res>? get imageDimensions;

}
/// @nodoc
class __$AttachmentCopyWithImpl<$Res>
    implements _$AttachmentCopyWith<$Res> {
  __$AttachmentCopyWithImpl(this._self, this._then);

  final _Attachment _self;
  final $Res Function(_Attachment) _then;

/// Create a copy of Attachment
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? type = freezed,Object? title = freezed,Object? titleLink = freezed,Object? text = freezed,Object? md = freezed,Object? description = freezed,Object? descriptionMd = freezed,Object? color = freezed,Object? collapsed = null,Object? fileId = freezed,Object? format = freezed,Object? size = freezed,Object? imageUrl = freezed,Object? imageType = freezed,Object? imageSize = freezed,Object? imageAlt = freezed,Object? imagePreview = freezed,Object? imageDimensions = freezed,Object? audioUrl = freezed,Object? audioType = freezed,Object? videoUrl = freezed,Object? videoType = freezed,Object? thumbUrl = freezed,Object? authorName = freezed,Object? authorIcon = freezed,Object? authorLink = freezed,Object? messageLink = freezed,Object? ts = freezed,Object? attachments = null,Object? fields = null,Object? actions = null,Object? e2eContent = freezed,Object? encryption = freezed,Object? hashes = freezed,}) {
  return _then(_Attachment(
type: freezed == type ? _self.type : type // ignore: cast_nullable_to_non_nullable
as String?,title: freezed == title ? _self.title : title // ignore: cast_nullable_to_non_nullable
as String?,titleLink: freezed == titleLink ? _self.titleLink : titleLink // ignore: cast_nullable_to_non_nullable
as String?,text: freezed == text ? _self.text : text // ignore: cast_nullable_to_non_nullable
as String?,md: freezed == md ? _self._md : md // ignore: cast_nullable_to_non_nullable
as List<Object?>?,description: freezed == description ? _self.description : description // ignore: cast_nullable_to_non_nullable
as String?,descriptionMd: freezed == descriptionMd ? _self._descriptionMd : descriptionMd // ignore: cast_nullable_to_non_nullable
as List<Object?>?,color: freezed == color ? _self.color : color // ignore: cast_nullable_to_non_nullable
as String?,collapsed: null == collapsed ? _self.collapsed : collapsed // ignore: cast_nullable_to_non_nullable
as bool,fileId: freezed == fileId ? _self.fileId : fileId // ignore: cast_nullable_to_non_nullable
as String?,format: freezed == format ? _self.format : format // ignore: cast_nullable_to_non_nullable
as String?,size: freezed == size ? _self.size : size // ignore: cast_nullable_to_non_nullable
as int?,imageUrl: freezed == imageUrl ? _self.imageUrl : imageUrl // ignore: cast_nullable_to_non_nullable
as String?,imageType: freezed == imageType ? _self.imageType : imageType // ignore: cast_nullable_to_non_nullable
as String?,imageSize: freezed == imageSize ? _self.imageSize : imageSize // ignore: cast_nullable_to_non_nullable
as int?,imageAlt: freezed == imageAlt ? _self.imageAlt : imageAlt // ignore: cast_nullable_to_non_nullable
as String?,imagePreview: freezed == imagePreview ? _self.imagePreview : imagePreview // ignore: cast_nullable_to_non_nullable
as String?,imageDimensions: freezed == imageDimensions ? _self.imageDimensions : imageDimensions // ignore: cast_nullable_to_non_nullable
as ImageDimensions?,audioUrl: freezed == audioUrl ? _self.audioUrl : audioUrl // ignore: cast_nullable_to_non_nullable
as String?,audioType: freezed == audioType ? _self.audioType : audioType // ignore: cast_nullable_to_non_nullable
as String?,videoUrl: freezed == videoUrl ? _self.videoUrl : videoUrl // ignore: cast_nullable_to_non_nullable
as String?,videoType: freezed == videoType ? _self.videoType : videoType // ignore: cast_nullable_to_non_nullable
as String?,thumbUrl: freezed == thumbUrl ? _self.thumbUrl : thumbUrl // ignore: cast_nullable_to_non_nullable
as String?,authorName: freezed == authorName ? _self.authorName : authorName // ignore: cast_nullable_to_non_nullable
as String?,authorIcon: freezed == authorIcon ? _self.authorIcon : authorIcon // ignore: cast_nullable_to_non_nullable
as String?,authorLink: freezed == authorLink ? _self.authorLink : authorLink // ignore: cast_nullable_to_non_nullable
as String?,messageLink: freezed == messageLink ? _self.messageLink : messageLink // ignore: cast_nullable_to_non_nullable
as String?,ts: freezed == ts ? _self.ts : ts // ignore: cast_nullable_to_non_nullable
as DateTime?,attachments: null == attachments ? _self._attachments : attachments // ignore: cast_nullable_to_non_nullable
as List<Attachment>,fields: null == fields ? _self._fields : fields // ignore: cast_nullable_to_non_nullable
as List<Object?>,actions: null == actions ? _self._actions : actions // ignore: cast_nullable_to_non_nullable
as List<Object?>,e2eContent: freezed == e2eContent ? _self._e2eContent : e2eContent // ignore: cast_nullable_to_non_nullable
as Json?,encryption: freezed == encryption ? _self._encryption : encryption // ignore: cast_nullable_to_non_nullable
as Json?,hashes: freezed == hashes ? _self._hashes : hashes // ignore: cast_nullable_to_non_nullable
as Json?,
  ));
}

/// Create a copy of Attachment
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$ImageDimensionsCopyWith<$Res>? get imageDimensions {
    if (_self.imageDimensions == null) {
    return null;
  }

  return $ImageDimensionsCopyWith<$Res>(_self.imageDimensions!, (value) {
    return _then(_self.copyWith(imageDimensions: value));
  });
}
}


/// @nodoc
mixin _$ImageDimensions {

 double get width; double get height;
/// Create a copy of ImageDimensions
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ImageDimensionsCopyWith<ImageDimensions> get copyWith => _$ImageDimensionsCopyWithImpl<ImageDimensions>(this as ImageDimensions, _$identity);

  /// Serializes this ImageDimensions to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as ImageDimensions;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ImageDimensions&&(identical(other.width, _this.width) || other.width == _this.width)&&(identical(other.height, _this.height) || other.height == _this.height));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as ImageDimensions;
  return Object.hash(runtimeType,_this.width,_this.height);
}

@override
String toString() {
  final _this = this as ImageDimensions;
  return 'ImageDimensions(width: ${_this.width}, height: ${_this.height})';
}


}

/// @nodoc
abstract mixin class $ImageDimensionsCopyWith<$Res>  {
  factory $ImageDimensionsCopyWith(ImageDimensions value, $Res Function(ImageDimensions) _then) = _$ImageDimensionsCopyWithImpl;
@useResult
$Res call({
 double width, double height
});




}
/// @nodoc
class _$ImageDimensionsCopyWithImpl<$Res>
    implements $ImageDimensionsCopyWith<$Res> {
  _$ImageDimensionsCopyWithImpl(this._self, this._then);

  final ImageDimensions _self;
  final $Res Function(ImageDimensions) _then;

/// Create a copy of ImageDimensions
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? width = null,Object? height = null,}) {
  return _then(ImageDimensions(
width: null == width ? _self.width : width // ignore: cast_nullable_to_non_nullable
as double,height: null == height ? _self.height : height // ignore: cast_nullable_to_non_nullable
as double,
  ));
}

}


/// Adds pattern-matching-related methods to [ImageDimensions].
extension ImageDimensionsPatterns on ImageDimensions {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _ImageDimensions value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _ImageDimensions() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _ImageDimensions value)  $default,){
final _that = this;
switch (_that) {
case _ImageDimensions():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _ImageDimensions value)?  $default,){
final _that = this;
switch (_that) {
case _ImageDimensions() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( double width,  double height)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _ImageDimensions() when $default != null:
return $default(_that.width,_that.height);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( double width,  double height)  $default,) {final _that = this;
switch (_that) {
case _ImageDimensions():
return $default(_that.width,_that.height);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( double width,  double height)?  $default,) {final _that = this;
switch (_that) {
case _ImageDimensions() when $default != null:
return $default(_that.width,_that.height);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _ImageDimensions implements ImageDimensions {
  const _ImageDimensions({required this.width, required this.height});
  factory _ImageDimensions.fromJson(Map<String, dynamic> json) => _$ImageDimensionsFromJson(json);

@override final  double width;
@override final  double height;

/// Create a copy of ImageDimensions
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$ImageDimensionsCopyWith<_ImageDimensions> get copyWith => __$ImageDimensionsCopyWithImpl<_ImageDimensions>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$ImageDimensionsToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _ImageDimensions&&(identical(other.width, width) || other.width == width)&&(identical(other.height, height) || other.height == height));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,width,height);
}

@override
String toString() {
    return 'ImageDimensions(width: $width, height: $height)';
}


}

/// @nodoc
abstract mixin class _$ImageDimensionsCopyWith<$Res> implements $ImageDimensionsCopyWith<$Res> {
  factory _$ImageDimensionsCopyWith(_ImageDimensions value, $Res Function(_ImageDimensions) _then) = __$ImageDimensionsCopyWithImpl;
@override @useResult
$Res call({
 double width, double height
});




}
/// @nodoc
class __$ImageDimensionsCopyWithImpl<$Res>
    implements _$ImageDimensionsCopyWith<$Res> {
  __$ImageDimensionsCopyWithImpl(this._self, this._then);

  final _ImageDimensions _self;
  final $Res Function(_ImageDimensions) _then;

/// Create a copy of ImageDimensions
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? width = null,Object? height = null,}) {
  return _then(_ImageDimensions(
width: null == width ? _self.width : width // ignore: cast_nullable_to_non_nullable
as double,height: null == height ? _self.height : height // ignore: cast_nullable_to_non_nullable
as double,
  ));
}


}

// dart format on
