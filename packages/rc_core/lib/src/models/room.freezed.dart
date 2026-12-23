// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'room.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$Room {

@JsonKey(name: '_id') String get id;@JsonKey(name: 't', unknownEnumValue: RoomType.unknown) RoomType get type; String? get name;@JsonKey(name: 'fname') String? get friendlyName;@JsonKey(name: 'u') UserRef? get creator; String? get topic; String? get announcement; String? get description; int get usersCount;@JsonKey(name: 'ro') bool get readOnly; bool get reactWhenReadOnly; bool get archived; bool get broadcast; bool get encrypted; List<String> get muted;/// Mogą pisać w pokoju tylko do odczytu (`unmuted`).
 List<String> get unmuted;/// Dołączenie wymaga hasła (`joinCodeRequired`, tylko w `rooms.info`).
 bool get joinCodeRequired;/// Pokój nadrzędny, jeśli to dyskusja.
@JsonKey(name: 'prid') String? get parentRoomId; String? get teamId; bool get teamMain; String? get avatarETag;/// Uczestnicy rozmowy bezpośredniej.
 List<String> get uids; List<String> get usernames; Message? get lastMessage;@JsonKey(name: 'lm') DateTime? get lastMessageAt;@JsonKey(name: '_updatedAt') DateTime? get updatedAt;/// Id bieżącego klucza pokoju szyfrowanego end-to-end; null, dopóki nikt go nie utworzył.
 String? get e2eKeyId;/// Członkowie czekający na klucz pokoju (`{userId, ts}`), w postaci z serwera.
@JsonKey(name: 'usersWaitingForE2EKeys', fromJson: jsonObjectList) List<Json> get usersWaitingForE2eKeys;/// Własna polityka przechowywania pokoju w postaci z serwera (patrz `RetentionPolicy`).
@JsonKey(fromJson: jsonObjectOrNull) Json? get retention;
/// Create a copy of Room
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$RoomCopyWith<Room> get copyWith => _$RoomCopyWithImpl<Room>(this as Room, _$identity);

  /// Serializes this Room to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as Room;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is Room&&(identical(other.id, _this.id) || other.id == _this.id)&&(identical(other.type, _this.type) || other.type == _this.type)&&(identical(other.name, _this.name) || other.name == _this.name)&&(identical(other.friendlyName, _this.friendlyName) || other.friendlyName == _this.friendlyName)&&(identical(other.creator, _this.creator) || other.creator == _this.creator)&&(identical(other.topic, _this.topic) || other.topic == _this.topic)&&(identical(other.announcement, _this.announcement) || other.announcement == _this.announcement)&&(identical(other.description, _this.description) || other.description == _this.description)&&(identical(other.usersCount, _this.usersCount) || other.usersCount == _this.usersCount)&&(identical(other.readOnly, _this.readOnly) || other.readOnly == _this.readOnly)&&(identical(other.reactWhenReadOnly, _this.reactWhenReadOnly) || other.reactWhenReadOnly == _this.reactWhenReadOnly)&&(identical(other.archived, _this.archived) || other.archived == _this.archived)&&(identical(other.broadcast, _this.broadcast) || other.broadcast == _this.broadcast)&&(identical(other.encrypted, _this.encrypted) || other.encrypted == _this.encrypted)&&const DeepCollectionEquality().equals(other.muted, _this.muted)&&const DeepCollectionEquality().equals(other.unmuted, _this.unmuted)&&(identical(other.joinCodeRequired, _this.joinCodeRequired) || other.joinCodeRequired == _this.joinCodeRequired)&&(identical(other.parentRoomId, _this.parentRoomId) || other.parentRoomId == _this.parentRoomId)&&(identical(other.teamId, _this.teamId) || other.teamId == _this.teamId)&&(identical(other.teamMain, _this.teamMain) || other.teamMain == _this.teamMain)&&(identical(other.avatarETag, _this.avatarETag) || other.avatarETag == _this.avatarETag)&&const DeepCollectionEquality().equals(other.uids, _this.uids)&&const DeepCollectionEquality().equals(other.usernames, _this.usernames)&&(identical(other.lastMessage, _this.lastMessage) || other.lastMessage == _this.lastMessage)&&(identical(other.lastMessageAt, _this.lastMessageAt) || other.lastMessageAt == _this.lastMessageAt)&&(identical(other.updatedAt, _this.updatedAt) || other.updatedAt == _this.updatedAt)&&(identical(other.e2eKeyId, _this.e2eKeyId) || other.e2eKeyId == _this.e2eKeyId)&&const DeepCollectionEquality().equals(other.usersWaitingForE2eKeys, _this.usersWaitingForE2eKeys)&&const DeepCollectionEquality().equals(other.retention, _this.retention));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as Room;
  return Object.hashAll([runtimeType,_this.id,_this.type,_this.name,_this.friendlyName,_this.creator,_this.topic,_this.announcement,_this.description,_this.usersCount,_this.readOnly,_this.reactWhenReadOnly,_this.archived,_this.broadcast,_this.encrypted,const DeepCollectionEquality().hash(_this.muted),const DeepCollectionEquality().hash(_this.unmuted),_this.joinCodeRequired,_this.parentRoomId,_this.teamId,_this.teamMain,_this.avatarETag,const DeepCollectionEquality().hash(_this.uids),const DeepCollectionEquality().hash(_this.usernames),_this.lastMessage,_this.lastMessageAt,_this.updatedAt,_this.e2eKeyId,const DeepCollectionEquality().hash(_this.usersWaitingForE2eKeys),const DeepCollectionEquality().hash(_this.retention)]);
}

@override
String toString() {
  final _this = this as Room;
  return 'Room(id: ${_this.id}, type: ${_this.type}, name: ${_this.name}, friendlyName: ${_this.friendlyName}, creator: ${_this.creator}, topic: ${_this.topic}, announcement: ${_this.announcement}, description: ${_this.description}, usersCount: ${_this.usersCount}, readOnly: ${_this.readOnly}, reactWhenReadOnly: ${_this.reactWhenReadOnly}, archived: ${_this.archived}, broadcast: ${_this.broadcast}, encrypted: ${_this.encrypted}, muted: ${_this.muted}, unmuted: ${_this.unmuted}, joinCodeRequired: ${_this.joinCodeRequired}, parentRoomId: ${_this.parentRoomId}, teamId: ${_this.teamId}, teamMain: ${_this.teamMain}, avatarETag: ${_this.avatarETag}, uids: ${_this.uids}, usernames: ${_this.usernames}, lastMessage: ${_this.lastMessage}, lastMessageAt: ${_this.lastMessageAt}, updatedAt: ${_this.updatedAt}, e2eKeyId: ${_this.e2eKeyId}, usersWaitingForE2eKeys: ${_this.usersWaitingForE2eKeys}, retention: ${_this.retention})';
}


}

/// @nodoc
abstract mixin class $RoomCopyWith<$Res>  {
  factory $RoomCopyWith(Room value, $Res Function(Room) _then) = _$RoomCopyWithImpl;
@useResult
$Res call({
@JsonKey(name: '_id') String id,@JsonKey(name: 't', unknownEnumValue: RoomType.unknown) RoomType type, String? name,@JsonKey(name: 'fname') String? friendlyName,@JsonKey(name: 'u') UserRef? creator, String? topic, String? announcement, String? description, int usersCount,@JsonKey(name: 'ro') bool readOnly, bool reactWhenReadOnly, bool archived, bool broadcast, bool encrypted, List<String> muted, List<String> unmuted, bool joinCodeRequired,@JsonKey(name: 'prid') String? parentRoomId, String? teamId, bool teamMain, String? avatarETag, List<String> uids, List<String> usernames, Message? lastMessage,@JsonKey(name: 'lm') DateTime? lastMessageAt,@JsonKey(name: '_updatedAt') DateTime? updatedAt, String? e2eKeyId,@JsonKey(name: 'usersWaitingForE2EKeys', fromJson: jsonObjectList) List<Json> usersWaitingForE2eKeys,@JsonKey(fromJson: jsonObjectOrNull) Json? retention
});


$UserRefCopyWith<$Res>? get creator;$MessageCopyWith<$Res>? get lastMessage;

}
/// @nodoc
class _$RoomCopyWithImpl<$Res>
    implements $RoomCopyWith<$Res> {
  _$RoomCopyWithImpl(this._self, this._then);

  final Room _self;
  final $Res Function(Room) _then;

/// Create a copy of Room
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? type = null,Object? name = freezed,Object? friendlyName = freezed,Object? creator = freezed,Object? topic = freezed,Object? announcement = freezed,Object? description = freezed,Object? usersCount = null,Object? readOnly = null,Object? reactWhenReadOnly = null,Object? archived = null,Object? broadcast = null,Object? encrypted = null,Object? muted = null,Object? unmuted = null,Object? joinCodeRequired = null,Object? parentRoomId = freezed,Object? teamId = freezed,Object? teamMain = null,Object? avatarETag = freezed,Object? uids = null,Object? usernames = null,Object? lastMessage = freezed,Object? lastMessageAt = freezed,Object? updatedAt = freezed,Object? e2eKeyId = freezed,Object? usersWaitingForE2eKeys = null,Object? retention = freezed,}) {
  return _then(Room(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,type: null == type ? _self.type : type // ignore: cast_nullable_to_non_nullable
as RoomType,name: freezed == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String?,friendlyName: freezed == friendlyName ? _self.friendlyName : friendlyName // ignore: cast_nullable_to_non_nullable
as String?,creator: freezed == creator ? _self.creator : creator // ignore: cast_nullable_to_non_nullable
as UserRef?,topic: freezed == topic ? _self.topic : topic // ignore: cast_nullable_to_non_nullable
as String?,announcement: freezed == announcement ? _self.announcement : announcement // ignore: cast_nullable_to_non_nullable
as String?,description: freezed == description ? _self.description : description // ignore: cast_nullable_to_non_nullable
as String?,usersCount: null == usersCount ? _self.usersCount : usersCount // ignore: cast_nullable_to_non_nullable
as int,readOnly: null == readOnly ? _self.readOnly : readOnly // ignore: cast_nullable_to_non_nullable
as bool,reactWhenReadOnly: null == reactWhenReadOnly ? _self.reactWhenReadOnly : reactWhenReadOnly // ignore: cast_nullable_to_non_nullable
as bool,archived: null == archived ? _self.archived : archived // ignore: cast_nullable_to_non_nullable
as bool,broadcast: null == broadcast ? _self.broadcast : broadcast // ignore: cast_nullable_to_non_nullable
as bool,encrypted: null == encrypted ? _self.encrypted : encrypted // ignore: cast_nullable_to_non_nullable
as bool,muted: null == muted ? _self.muted : muted // ignore: cast_nullable_to_non_nullable
as List<String>,unmuted: null == unmuted ? _self.unmuted : unmuted // ignore: cast_nullable_to_non_nullable
as List<String>,joinCodeRequired: null == joinCodeRequired ? _self.joinCodeRequired : joinCodeRequired // ignore: cast_nullable_to_non_nullable
as bool,parentRoomId: freezed == parentRoomId ? _self.parentRoomId : parentRoomId // ignore: cast_nullable_to_non_nullable
as String?,teamId: freezed == teamId ? _self.teamId : teamId // ignore: cast_nullable_to_non_nullable
as String?,teamMain: null == teamMain ? _self.teamMain : teamMain // ignore: cast_nullable_to_non_nullable
as bool,avatarETag: freezed == avatarETag ? _self.avatarETag : avatarETag // ignore: cast_nullable_to_non_nullable
as String?,uids: null == uids ? _self.uids : uids // ignore: cast_nullable_to_non_nullable
as List<String>,usernames: null == usernames ? _self.usernames : usernames // ignore: cast_nullable_to_non_nullable
as List<String>,lastMessage: freezed == lastMessage ? _self.lastMessage : lastMessage // ignore: cast_nullable_to_non_nullable
as Message?,lastMessageAt: freezed == lastMessageAt ? _self.lastMessageAt : lastMessageAt // ignore: cast_nullable_to_non_nullable
as DateTime?,updatedAt: freezed == updatedAt ? _self.updatedAt : updatedAt // ignore: cast_nullable_to_non_nullable
as DateTime?,e2eKeyId: freezed == e2eKeyId ? _self.e2eKeyId : e2eKeyId // ignore: cast_nullable_to_non_nullable
as String?,usersWaitingForE2eKeys: null == usersWaitingForE2eKeys ? _self.usersWaitingForE2eKeys : usersWaitingForE2eKeys // ignore: cast_nullable_to_non_nullable
as List<Json>,retention: freezed == retention ? _self.retention : retention // ignore: cast_nullable_to_non_nullable
as Json?,
  ));
}
/// Create a copy of Room
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$UserRefCopyWith<$Res>? get creator {
    if (_self.creator == null) {
    return null;
  }

  return $UserRefCopyWith<$Res>(_self.creator!, (value) {
    return _then(_self.copyWith(creator: value));
  });
}/// Create a copy of Room
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$MessageCopyWith<$Res>? get lastMessage {
    if (_self.lastMessage == null) {
    return null;
  }

  return $MessageCopyWith<$Res>(_self.lastMessage!, (value) {
    return _then(_self.copyWith(lastMessage: value));
  });
}
}


/// Adds pattern-matching-related methods to [Room].
extension RoomPatterns on Room {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _Room value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _Room() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _Room value)  $default,){
final _that = this;
switch (_that) {
case _Room():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _Room value)?  $default,){
final _that = this;
switch (_that) {
case _Room() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function(@JsonKey(name: '_id')  String id, @JsonKey(name: 't', unknownEnumValue: RoomType.unknown)  RoomType type,  String? name, @JsonKey(name: 'fname')  String? friendlyName, @JsonKey(name: 'u')  UserRef? creator,  String? topic,  String? announcement,  String? description,  int usersCount, @JsonKey(name: 'ro')  bool readOnly,  bool reactWhenReadOnly,  bool archived,  bool broadcast,  bool encrypted,  List<String> muted,  List<String> unmuted,  bool joinCodeRequired, @JsonKey(name: 'prid')  String? parentRoomId,  String? teamId,  bool teamMain,  String? avatarETag,  List<String> uids,  List<String> usernames,  Message? lastMessage, @JsonKey(name: 'lm')  DateTime? lastMessageAt, @JsonKey(name: '_updatedAt')  DateTime? updatedAt,  String? e2eKeyId, @JsonKey(name: 'usersWaitingForE2EKeys', fromJson: jsonObjectList)  List<Json> usersWaitingForE2eKeys, @JsonKey(fromJson: jsonObjectOrNull)  Json? retention)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _Room() when $default != null:
return $default(_that.id,_that.type,_that.name,_that.friendlyName,_that.creator,_that.topic,_that.announcement,_that.description,_that.usersCount,_that.readOnly,_that.reactWhenReadOnly,_that.archived,_that.broadcast,_that.encrypted,_that.muted,_that.unmuted,_that.joinCodeRequired,_that.parentRoomId,_that.teamId,_that.teamMain,_that.avatarETag,_that.uids,_that.usernames,_that.lastMessage,_that.lastMessageAt,_that.updatedAt,_that.e2eKeyId,_that.usersWaitingForE2eKeys,_that.retention);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function(@JsonKey(name: '_id')  String id, @JsonKey(name: 't', unknownEnumValue: RoomType.unknown)  RoomType type,  String? name, @JsonKey(name: 'fname')  String? friendlyName, @JsonKey(name: 'u')  UserRef? creator,  String? topic,  String? announcement,  String? description,  int usersCount, @JsonKey(name: 'ro')  bool readOnly,  bool reactWhenReadOnly,  bool archived,  bool broadcast,  bool encrypted,  List<String> muted,  List<String> unmuted,  bool joinCodeRequired, @JsonKey(name: 'prid')  String? parentRoomId,  String? teamId,  bool teamMain,  String? avatarETag,  List<String> uids,  List<String> usernames,  Message? lastMessage, @JsonKey(name: 'lm')  DateTime? lastMessageAt, @JsonKey(name: '_updatedAt')  DateTime? updatedAt,  String? e2eKeyId, @JsonKey(name: 'usersWaitingForE2EKeys', fromJson: jsonObjectList)  List<Json> usersWaitingForE2eKeys, @JsonKey(fromJson: jsonObjectOrNull)  Json? retention)  $default,) {final _that = this;
switch (_that) {
case _Room():
return $default(_that.id,_that.type,_that.name,_that.friendlyName,_that.creator,_that.topic,_that.announcement,_that.description,_that.usersCount,_that.readOnly,_that.reactWhenReadOnly,_that.archived,_that.broadcast,_that.encrypted,_that.muted,_that.unmuted,_that.joinCodeRequired,_that.parentRoomId,_that.teamId,_that.teamMain,_that.avatarETag,_that.uids,_that.usernames,_that.lastMessage,_that.lastMessageAt,_that.updatedAt,_that.e2eKeyId,_that.usersWaitingForE2eKeys,_that.retention);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function(@JsonKey(name: '_id')  String id, @JsonKey(name: 't', unknownEnumValue: RoomType.unknown)  RoomType type,  String? name, @JsonKey(name: 'fname')  String? friendlyName, @JsonKey(name: 'u')  UserRef? creator,  String? topic,  String? announcement,  String? description,  int usersCount, @JsonKey(name: 'ro')  bool readOnly,  bool reactWhenReadOnly,  bool archived,  bool broadcast,  bool encrypted,  List<String> muted,  List<String> unmuted,  bool joinCodeRequired, @JsonKey(name: 'prid')  String? parentRoomId,  String? teamId,  bool teamMain,  String? avatarETag,  List<String> uids,  List<String> usernames,  Message? lastMessage, @JsonKey(name: 'lm')  DateTime? lastMessageAt, @JsonKey(name: '_updatedAt')  DateTime? updatedAt,  String? e2eKeyId, @JsonKey(name: 'usersWaitingForE2EKeys', fromJson: jsonObjectList)  List<Json> usersWaitingForE2eKeys, @JsonKey(fromJson: jsonObjectOrNull)  Json? retention)?  $default,) {final _that = this;
switch (_that) {
case _Room() when $default != null:
return $default(_that.id,_that.type,_that.name,_that.friendlyName,_that.creator,_that.topic,_that.announcement,_that.description,_that.usersCount,_that.readOnly,_that.reactWhenReadOnly,_that.archived,_that.broadcast,_that.encrypted,_that.muted,_that.unmuted,_that.joinCodeRequired,_that.parentRoomId,_that.teamId,_that.teamMain,_that.avatarETag,_that.uids,_that.usernames,_that.lastMessage,_that.lastMessageAt,_that.updatedAt,_that.e2eKeyId,_that.usersWaitingForE2eKeys,_that.retention);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()
@RcDateConverter()
class _Room implements Room {
  const _Room({@JsonKey(name: '_id') required this.id, @JsonKey(name: 't', unknownEnumValue: RoomType.unknown) required this.type, this.name, @JsonKey(name: 'fname') this.friendlyName, @JsonKey(name: 'u') this.creator, this.topic, this.announcement, this.description, this.usersCount = 0, @JsonKey(name: 'ro') this.readOnly = false, this.reactWhenReadOnly = false, this.archived = false, this.broadcast = false, this.encrypted = false,  List<String> muted = const <String>[],  List<String> unmuted = const <String>[], this.joinCodeRequired = false, @JsonKey(name: 'prid') this.parentRoomId, this.teamId, this.teamMain = false, this.avatarETag,  List<String> uids = const <String>[],  List<String> usernames = const <String>[], this.lastMessage, @JsonKey(name: 'lm') this.lastMessageAt, @JsonKey(name: '_updatedAt') this.updatedAt, this.e2eKeyId, @JsonKey(name: 'usersWaitingForE2EKeys', fromJson: jsonObjectList)  List<Json> usersWaitingForE2eKeys = const <Json>[], @JsonKey(fromJson: jsonObjectOrNull)  Json? retention}): _muted = muted,_unmuted = unmuted,_uids = uids,_usernames = usernames,_usersWaitingForE2eKeys = usersWaitingForE2eKeys,_retention = retention;
  factory _Room.fromJson(Map<String, dynamic> json) => _$RoomFromJson(json);

@override@JsonKey(name: '_id') final  String id;
@override@JsonKey(name: 't', unknownEnumValue: RoomType.unknown) final  RoomType type;
@override final  String? name;
@override@JsonKey(name: 'fname') final  String? friendlyName;
@override@JsonKey(name: 'u') final  UserRef? creator;
@override final  String? topic;
@override final  String? announcement;
@override final  String? description;
@override@JsonKey() final  int usersCount;
@override@JsonKey(name: 'ro') final  bool readOnly;
@override@JsonKey() final  bool reactWhenReadOnly;
@override@JsonKey() final  bool archived;
@override@JsonKey() final  bool broadcast;
@override@JsonKey() final  bool encrypted;
 final  List<String> _muted;
@override@JsonKey() List<String> get muted {
  if (_muted is EqualUnmodifiableListView) return _muted;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_muted);
}

/// Mogą pisać w pokoju tylko do odczytu (`unmuted`).
 final  List<String> _unmuted;
/// Mogą pisać w pokoju tylko do odczytu (`unmuted`).
@override@JsonKey() List<String> get unmuted {
  if (_unmuted is EqualUnmodifiableListView) return _unmuted;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_unmuted);
}

/// Dołączenie wymaga hasła (`joinCodeRequired`, tylko w `rooms.info`).
@override@JsonKey() final  bool joinCodeRequired;
/// Pokój nadrzędny, jeśli to dyskusja.
@override@JsonKey(name: 'prid') final  String? parentRoomId;
@override final  String? teamId;
@override@JsonKey() final  bool teamMain;
@override final  String? avatarETag;
/// Uczestnicy rozmowy bezpośredniej.
 final  List<String> _uids;
/// Uczestnicy rozmowy bezpośredniej.
@override@JsonKey() List<String> get uids {
  if (_uids is EqualUnmodifiableListView) return _uids;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_uids);
}

 final  List<String> _usernames;
@override@JsonKey() List<String> get usernames {
  if (_usernames is EqualUnmodifiableListView) return _usernames;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_usernames);
}

@override final  Message? lastMessage;
@override@JsonKey(name: 'lm') final  DateTime? lastMessageAt;
@override@JsonKey(name: '_updatedAt') final  DateTime? updatedAt;
/// Id bieżącego klucza pokoju szyfrowanego end-to-end; null, dopóki nikt go nie utworzył.
@override final  String? e2eKeyId;
/// Członkowie czekający na klucz pokoju (`{userId, ts}`), w postaci z serwera.
 final  List<Json> _usersWaitingForE2eKeys;
/// Członkowie czekający na klucz pokoju (`{userId, ts}`), w postaci z serwera.
@override@JsonKey(name: 'usersWaitingForE2EKeys', fromJson: jsonObjectList) List<Json> get usersWaitingForE2eKeys {
  if (_usersWaitingForE2eKeys is EqualUnmodifiableListView) return _usersWaitingForE2eKeys;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_usersWaitingForE2eKeys);
}

/// Własna polityka przechowywania pokoju w postaci z serwera (patrz `RetentionPolicy`).
 final  Json? _retention;
/// Własna polityka przechowywania pokoju w postaci z serwera (patrz `RetentionPolicy`).
@override@JsonKey(fromJson: jsonObjectOrNull) Json? get retention {
  final value = _retention;
  if (value == null) return null;
  if (_retention is EqualUnmodifiableMapView) return _retention;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableMapView(value);
}


/// Create a copy of Room
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$RoomCopyWith<_Room> get copyWith => __$RoomCopyWithImpl<_Room>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$RoomToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _Room&&(identical(other.id, id) || other.id == id)&&(identical(other.type, type) || other.type == type)&&(identical(other.name, name) || other.name == name)&&(identical(other.friendlyName, friendlyName) || other.friendlyName == friendlyName)&&(identical(other.creator, creator) || other.creator == creator)&&(identical(other.topic, topic) || other.topic == topic)&&(identical(other.announcement, announcement) || other.announcement == announcement)&&(identical(other.description, description) || other.description == description)&&(identical(other.usersCount, usersCount) || other.usersCount == usersCount)&&(identical(other.readOnly, readOnly) || other.readOnly == readOnly)&&(identical(other.reactWhenReadOnly, reactWhenReadOnly) || other.reactWhenReadOnly == reactWhenReadOnly)&&(identical(other.archived, archived) || other.archived == archived)&&(identical(other.broadcast, broadcast) || other.broadcast == broadcast)&&(identical(other.encrypted, encrypted) || other.encrypted == encrypted)&&const DeepCollectionEquality().equals(other.muted, _muted)&&const DeepCollectionEquality().equals(other.unmuted, _unmuted)&&(identical(other.joinCodeRequired, joinCodeRequired) || other.joinCodeRequired == joinCodeRequired)&&(identical(other.parentRoomId, parentRoomId) || other.parentRoomId == parentRoomId)&&(identical(other.teamId, teamId) || other.teamId == teamId)&&(identical(other.teamMain, teamMain) || other.teamMain == teamMain)&&(identical(other.avatarETag, avatarETag) || other.avatarETag == avatarETag)&&const DeepCollectionEquality().equals(other.uids, _uids)&&const DeepCollectionEquality().equals(other.usernames, _usernames)&&(identical(other.lastMessage, lastMessage) || other.lastMessage == lastMessage)&&(identical(other.lastMessageAt, lastMessageAt) || other.lastMessageAt == lastMessageAt)&&(identical(other.updatedAt, updatedAt) || other.updatedAt == updatedAt)&&(identical(other.e2eKeyId, e2eKeyId) || other.e2eKeyId == e2eKeyId)&&const DeepCollectionEquality().equals(other.usersWaitingForE2eKeys, _usersWaitingForE2eKeys)&&const DeepCollectionEquality().equals(other.retention, _retention));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hashAll([runtimeType,id,type,name,friendlyName,creator,topic,announcement,description,usersCount,readOnly,reactWhenReadOnly,archived,broadcast,encrypted,const DeepCollectionEquality().hash(_muted),const DeepCollectionEquality().hash(_unmuted),joinCodeRequired,parentRoomId,teamId,teamMain,avatarETag,const DeepCollectionEquality().hash(_uids),const DeepCollectionEquality().hash(_usernames),lastMessage,lastMessageAt,updatedAt,e2eKeyId,const DeepCollectionEquality().hash(_usersWaitingForE2eKeys),const DeepCollectionEquality().hash(_retention)]);
}

@override
String toString() {
    return 'Room(id: $id, type: $type, name: $name, friendlyName: $friendlyName, creator: $creator, topic: $topic, announcement: $announcement, description: $description, usersCount: $usersCount, readOnly: $readOnly, reactWhenReadOnly: $reactWhenReadOnly, archived: $archived, broadcast: $broadcast, encrypted: $encrypted, muted: $muted, unmuted: $unmuted, joinCodeRequired: $joinCodeRequired, parentRoomId: $parentRoomId, teamId: $teamId, teamMain: $teamMain, avatarETag: $avatarETag, uids: $uids, usernames: $usernames, lastMessage: $lastMessage, lastMessageAt: $lastMessageAt, updatedAt: $updatedAt, e2eKeyId: $e2eKeyId, usersWaitingForE2eKeys: $usersWaitingForE2eKeys, retention: $retention)';
}


}

/// @nodoc
abstract mixin class _$RoomCopyWith<$Res> implements $RoomCopyWith<$Res> {
  factory _$RoomCopyWith(_Room value, $Res Function(_Room) _then) = __$RoomCopyWithImpl;
@override @useResult
$Res call({
@JsonKey(name: '_id') String id,@JsonKey(name: 't', unknownEnumValue: RoomType.unknown) RoomType type, String? name,@JsonKey(name: 'fname') String? friendlyName,@JsonKey(name: 'u') UserRef? creator, String? topic, String? announcement, String? description, int usersCount,@JsonKey(name: 'ro') bool readOnly, bool reactWhenReadOnly, bool archived, bool broadcast, bool encrypted, List<String> muted, List<String> unmuted, bool joinCodeRequired,@JsonKey(name: 'prid') String? parentRoomId, String? teamId, bool teamMain, String? avatarETag, List<String> uids, List<String> usernames, Message? lastMessage,@JsonKey(name: 'lm') DateTime? lastMessageAt,@JsonKey(name: '_updatedAt') DateTime? updatedAt, String? e2eKeyId,@JsonKey(name: 'usersWaitingForE2EKeys', fromJson: jsonObjectList) List<Json> usersWaitingForE2eKeys,@JsonKey(fromJson: jsonObjectOrNull) Json? retention
});


@override $UserRefCopyWith<$Res>? get creator;@override $MessageCopyWith<$Res>? get lastMessage;

}
/// @nodoc
class __$RoomCopyWithImpl<$Res>
    implements _$RoomCopyWith<$Res> {
  __$RoomCopyWithImpl(this._self, this._then);

  final _Room _self;
  final $Res Function(_Room) _then;

/// Create a copy of Room
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? type = null,Object? name = freezed,Object? friendlyName = freezed,Object? creator = freezed,Object? topic = freezed,Object? announcement = freezed,Object? description = freezed,Object? usersCount = null,Object? readOnly = null,Object? reactWhenReadOnly = null,Object? archived = null,Object? broadcast = null,Object? encrypted = null,Object? muted = null,Object? unmuted = null,Object? joinCodeRequired = null,Object? parentRoomId = freezed,Object? teamId = freezed,Object? teamMain = null,Object? avatarETag = freezed,Object? uids = null,Object? usernames = null,Object? lastMessage = freezed,Object? lastMessageAt = freezed,Object? updatedAt = freezed,Object? e2eKeyId = freezed,Object? usersWaitingForE2eKeys = null,Object? retention = freezed,}) {
  return _then(_Room(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,type: null == type ? _self.type : type // ignore: cast_nullable_to_non_nullable
as RoomType,name: freezed == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String?,friendlyName: freezed == friendlyName ? _self.friendlyName : friendlyName // ignore: cast_nullable_to_non_nullable
as String?,creator: freezed == creator ? _self.creator : creator // ignore: cast_nullable_to_non_nullable
as UserRef?,topic: freezed == topic ? _self.topic : topic // ignore: cast_nullable_to_non_nullable
as String?,announcement: freezed == announcement ? _self.announcement : announcement // ignore: cast_nullable_to_non_nullable
as String?,description: freezed == description ? _self.description : description // ignore: cast_nullable_to_non_nullable
as String?,usersCount: null == usersCount ? _self.usersCount : usersCount // ignore: cast_nullable_to_non_nullable
as int,readOnly: null == readOnly ? _self.readOnly : readOnly // ignore: cast_nullable_to_non_nullable
as bool,reactWhenReadOnly: null == reactWhenReadOnly ? _self.reactWhenReadOnly : reactWhenReadOnly // ignore: cast_nullable_to_non_nullable
as bool,archived: null == archived ? _self.archived : archived // ignore: cast_nullable_to_non_nullable
as bool,broadcast: null == broadcast ? _self.broadcast : broadcast // ignore: cast_nullable_to_non_nullable
as bool,encrypted: null == encrypted ? _self.encrypted : encrypted // ignore: cast_nullable_to_non_nullable
as bool,muted: null == muted ? _self._muted : muted // ignore: cast_nullable_to_non_nullable
as List<String>,unmuted: null == unmuted ? _self._unmuted : unmuted // ignore: cast_nullable_to_non_nullable
as List<String>,joinCodeRequired: null == joinCodeRequired ? _self.joinCodeRequired : joinCodeRequired // ignore: cast_nullable_to_non_nullable
as bool,parentRoomId: freezed == parentRoomId ? _self.parentRoomId : parentRoomId // ignore: cast_nullable_to_non_nullable
as String?,teamId: freezed == teamId ? _self.teamId : teamId // ignore: cast_nullable_to_non_nullable
as String?,teamMain: null == teamMain ? _self.teamMain : teamMain // ignore: cast_nullable_to_non_nullable
as bool,avatarETag: freezed == avatarETag ? _self.avatarETag : avatarETag // ignore: cast_nullable_to_non_nullable
as String?,uids: null == uids ? _self._uids : uids // ignore: cast_nullable_to_non_nullable
as List<String>,usernames: null == usernames ? _self._usernames : usernames // ignore: cast_nullable_to_non_nullable
as List<String>,lastMessage: freezed == lastMessage ? _self.lastMessage : lastMessage // ignore: cast_nullable_to_non_nullable
as Message?,lastMessageAt: freezed == lastMessageAt ? _self.lastMessageAt : lastMessageAt // ignore: cast_nullable_to_non_nullable
as DateTime?,updatedAt: freezed == updatedAt ? _self.updatedAt : updatedAt // ignore: cast_nullable_to_non_nullable
as DateTime?,e2eKeyId: freezed == e2eKeyId ? _self.e2eKeyId : e2eKeyId // ignore: cast_nullable_to_non_nullable
as String?,usersWaitingForE2eKeys: null == usersWaitingForE2eKeys ? _self._usersWaitingForE2eKeys : usersWaitingForE2eKeys // ignore: cast_nullable_to_non_nullable
as List<Json>,retention: freezed == retention ? _self._retention : retention // ignore: cast_nullable_to_non_nullable
as Json?,
  ));
}

/// Create a copy of Room
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$UserRefCopyWith<$Res>? get creator {
    if (_self.creator == null) {
    return null;
  }

  return $UserRefCopyWith<$Res>(_self.creator!, (value) {
    return _then(_self.copyWith(creator: value));
  });
}/// Create a copy of Room
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$MessageCopyWith<$Res>? get lastMessage {
    if (_self.lastMessage == null) {
    return null;
  }

  return $MessageCopyWith<$Res>(_self.lastMessage!, (value) {
    return _then(_self.copyWith(lastMessage: value));
  });
}
}


/// @nodoc
mixin _$Subscription {

@JsonKey(name: '_id') String get id; String get rid;@JsonKey(name: 't', unknownEnumValue: RoomType.unknown) RoomType get type; String get name;@JsonKey(name: 'fname') String? get friendlyName;/// Fałsz oznacza pokój ukryty na liście.
 bool get open;/// Są nowe wiadomości, nawet jeśli [unread] wynosi zero.
 bool get alert; int get unread; int get userMentions; int get groupMentions;/// Wątki z nieprzeczytanymi odpowiedziami (id wiadomości początkowych).
@JsonKey(name: 'tunread') List<String> get unreadThreads;/// Wątki z nieprzeczytaną wzmianką o mnie (`tunreadUser`).
@JsonKey(name: 'tunreadUser') List<String> get unreadThreadMentions;/// Wątki z nieprzeczytaną wzmianką grupową, np. `@here` (`tunreadGroup`).
@JsonKey(name: 'tunreadGroup') List<String> get unreadThreadGroupMentions;@JsonKey(name: 'f') bool get favorite; List<String> get roles; bool get hideUnreadStatus; bool get hideMentionStatus; bool get disableNotifications;/// Bez powiadomień o wzmiankach grupowych (`@all`, `@here`).
 bool get muteGroupMentions;/// Powiadomienia na pulpicie w tym pokoju: `all`, `mentions`, `nothing`; null to
/// preferencja użytkownika.
 String? get desktopNotifications;/// Powiadomienia push: jak [desktopNotifications].
 String? get mobilePushNotifications;/// Powiadomienia e-mail: jak [desktopNotifications].
 String? get emailNotifications;/// Dźwięk powiadomienia w tym pokoju (id dźwięku, `none` albo null: preferencja).
 String? get audioNotificationValue; bool get archived;/// Użytkownicy, których wiadomości ukrywam w tym pokoju (`ignored`, id).
 List<String> get ignored; bool get blocked; bool get blocker;@JsonKey(name: 'ts') DateTime? get joinedAt;@JsonKey(name: 'ls') DateTime? get lastSeen;@JsonKey(name: 'lr') DateTime? get lastReply;@JsonKey(name: '_updatedAt') DateTime? get updatedAt;/// Mój klucz pokoju zaszyfrowany moim kluczem publicznym (`E2EKey`); prywatnego klucza
/// tu nie ma.
@JsonKey(name: 'E2EKey') String? get e2eKey;/// Klucz pokoju zaproponowany przez innego członka (`E2ESuggestedKey`).
@JsonKey(name: 'E2ESuggestedKey') String? get e2eSuggestedKey;/// Stare klucze pokoju po rotacji (`{e2eKeyId, E2EKey, ts}`), w postaci z serwera.
@JsonKey(fromJson: jsonObjectList) List<Json> get oldRoomKeys;/// Stare klucze zaproponowane przez innego członka, jak [oldRoomKeys].
@JsonKey(fromJson: jsonObjectList) List<Json> get suggestedOldRoomKeys;/// Status udziału (`status`): [SubscriptionStatus.invited] to zaproszenie czekające na
/// odpowiedź (RL-15), null to zwykły członek.
 String? get status;/// Kto zaprosił (`inviter`), przy zaproszeniu.
 UserRef? get inviter;/// Szkic wiadomości zapisany na serwerze (`rooms.saveDraft`), np. z innego urządzenia.
 String? get draft;/// Szkice w wątkach pokoju: id wątku → tekst (`threadDrafts`).
 Map<String, String> get threadDrafts;
/// Create a copy of Subscription
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$SubscriptionCopyWith<Subscription> get copyWith => _$SubscriptionCopyWithImpl<Subscription>(this as Subscription, _$identity);

  /// Serializes this Subscription to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as Subscription;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is Subscription&&(identical(other.id, _this.id) || other.id == _this.id)&&(identical(other.rid, _this.rid) || other.rid == _this.rid)&&(identical(other.type, _this.type) || other.type == _this.type)&&(identical(other.name, _this.name) || other.name == _this.name)&&(identical(other.friendlyName, _this.friendlyName) || other.friendlyName == _this.friendlyName)&&(identical(other.open, _this.open) || other.open == _this.open)&&(identical(other.alert, _this.alert) || other.alert == _this.alert)&&(identical(other.unread, _this.unread) || other.unread == _this.unread)&&(identical(other.userMentions, _this.userMentions) || other.userMentions == _this.userMentions)&&(identical(other.groupMentions, _this.groupMentions) || other.groupMentions == _this.groupMentions)&&const DeepCollectionEquality().equals(other.unreadThreads, _this.unreadThreads)&&const DeepCollectionEquality().equals(other.unreadThreadMentions, _this.unreadThreadMentions)&&const DeepCollectionEquality().equals(other.unreadThreadGroupMentions, _this.unreadThreadGroupMentions)&&(identical(other.favorite, _this.favorite) || other.favorite == _this.favorite)&&const DeepCollectionEquality().equals(other.roles, _this.roles)&&(identical(other.hideUnreadStatus, _this.hideUnreadStatus) || other.hideUnreadStatus == _this.hideUnreadStatus)&&(identical(other.hideMentionStatus, _this.hideMentionStatus) || other.hideMentionStatus == _this.hideMentionStatus)&&(identical(other.disableNotifications, _this.disableNotifications) || other.disableNotifications == _this.disableNotifications)&&(identical(other.muteGroupMentions, _this.muteGroupMentions) || other.muteGroupMentions == _this.muteGroupMentions)&&(identical(other.desktopNotifications, _this.desktopNotifications) || other.desktopNotifications == _this.desktopNotifications)&&(identical(other.mobilePushNotifications, _this.mobilePushNotifications) || other.mobilePushNotifications == _this.mobilePushNotifications)&&(identical(other.emailNotifications, _this.emailNotifications) || other.emailNotifications == _this.emailNotifications)&&(identical(other.audioNotificationValue, _this.audioNotificationValue) || other.audioNotificationValue == _this.audioNotificationValue)&&(identical(other.archived, _this.archived) || other.archived == _this.archived)&&const DeepCollectionEquality().equals(other.ignored, _this.ignored)&&(identical(other.blocked, _this.blocked) || other.blocked == _this.blocked)&&(identical(other.blocker, _this.blocker) || other.blocker == _this.blocker)&&(identical(other.joinedAt, _this.joinedAt) || other.joinedAt == _this.joinedAt)&&(identical(other.lastSeen, _this.lastSeen) || other.lastSeen == _this.lastSeen)&&(identical(other.lastReply, _this.lastReply) || other.lastReply == _this.lastReply)&&(identical(other.updatedAt, _this.updatedAt) || other.updatedAt == _this.updatedAt)&&(identical(other.e2eKey, _this.e2eKey) || other.e2eKey == _this.e2eKey)&&(identical(other.e2eSuggestedKey, _this.e2eSuggestedKey) || other.e2eSuggestedKey == _this.e2eSuggestedKey)&&const DeepCollectionEquality().equals(other.oldRoomKeys, _this.oldRoomKeys)&&const DeepCollectionEquality().equals(other.suggestedOldRoomKeys, _this.suggestedOldRoomKeys)&&(identical(other.status, _this.status) || other.status == _this.status)&&(identical(other.inviter, _this.inviter) || other.inviter == _this.inviter)&&(identical(other.draft, _this.draft) || other.draft == _this.draft)&&const DeepCollectionEquality().equals(other.threadDrafts, _this.threadDrafts));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as Subscription;
  return Object.hashAll([runtimeType,_this.id,_this.rid,_this.type,_this.name,_this.friendlyName,_this.open,_this.alert,_this.unread,_this.userMentions,_this.groupMentions,const DeepCollectionEquality().hash(_this.unreadThreads),const DeepCollectionEquality().hash(_this.unreadThreadMentions),const DeepCollectionEquality().hash(_this.unreadThreadGroupMentions),_this.favorite,const DeepCollectionEquality().hash(_this.roles),_this.hideUnreadStatus,_this.hideMentionStatus,_this.disableNotifications,_this.muteGroupMentions,_this.desktopNotifications,_this.mobilePushNotifications,_this.emailNotifications,_this.audioNotificationValue,_this.archived,const DeepCollectionEquality().hash(_this.ignored),_this.blocked,_this.blocker,_this.joinedAt,_this.lastSeen,_this.lastReply,_this.updatedAt,_this.e2eKey,_this.e2eSuggestedKey,const DeepCollectionEquality().hash(_this.oldRoomKeys),const DeepCollectionEquality().hash(_this.suggestedOldRoomKeys),_this.status,_this.inviter,_this.draft,const DeepCollectionEquality().hash(_this.threadDrafts)]);
}

@override
String toString() {
  final _this = this as Subscription;
  return 'Subscription(id: ${_this.id}, rid: ${_this.rid}, type: ${_this.type}, name: ${_this.name}, friendlyName: ${_this.friendlyName}, open: ${_this.open}, alert: ${_this.alert}, unread: ${_this.unread}, userMentions: ${_this.userMentions}, groupMentions: ${_this.groupMentions}, unreadThreads: ${_this.unreadThreads}, unreadThreadMentions: ${_this.unreadThreadMentions}, unreadThreadGroupMentions: ${_this.unreadThreadGroupMentions}, favorite: ${_this.favorite}, roles: ${_this.roles}, hideUnreadStatus: ${_this.hideUnreadStatus}, hideMentionStatus: ${_this.hideMentionStatus}, disableNotifications: ${_this.disableNotifications}, muteGroupMentions: ${_this.muteGroupMentions}, desktopNotifications: ${_this.desktopNotifications}, mobilePushNotifications: ${_this.mobilePushNotifications}, emailNotifications: ${_this.emailNotifications}, audioNotificationValue: ${_this.audioNotificationValue}, archived: ${_this.archived}, ignored: ${_this.ignored}, blocked: ${_this.blocked}, blocker: ${_this.blocker}, joinedAt: ${_this.joinedAt}, lastSeen: ${_this.lastSeen}, lastReply: ${_this.lastReply}, updatedAt: ${_this.updatedAt}, e2eKey: ${_this.e2eKey}, e2eSuggestedKey: ${_this.e2eSuggestedKey}, oldRoomKeys: ${_this.oldRoomKeys}, suggestedOldRoomKeys: ${_this.suggestedOldRoomKeys}, status: ${_this.status}, inviter: ${_this.inviter}, draft: ${_this.draft}, threadDrafts: ${_this.threadDrafts})';
}


}

/// @nodoc
abstract mixin class $SubscriptionCopyWith<$Res>  {
  factory $SubscriptionCopyWith(Subscription value, $Res Function(Subscription) _then) = _$SubscriptionCopyWithImpl;
@useResult
$Res call({
@JsonKey(name: '_id') String id, String rid,@JsonKey(name: 't', unknownEnumValue: RoomType.unknown) RoomType type, String name,@JsonKey(name: 'fname') String? friendlyName, bool open, bool alert, int unread, int userMentions, int groupMentions,@JsonKey(name: 'tunread') List<String> unreadThreads,@JsonKey(name: 'tunreadUser') List<String> unreadThreadMentions,@JsonKey(name: 'tunreadGroup') List<String> unreadThreadGroupMentions,@JsonKey(name: 'f') bool favorite, List<String> roles, bool hideUnreadStatus, bool hideMentionStatus, bool disableNotifications, bool muteGroupMentions, String? desktopNotifications, String? mobilePushNotifications, String? emailNotifications, String? audioNotificationValue, bool archived, List<String> ignored, bool blocked, bool blocker,@JsonKey(name: 'ts') DateTime? joinedAt,@JsonKey(name: 'ls') DateTime? lastSeen,@JsonKey(name: 'lr') DateTime? lastReply,@JsonKey(name: '_updatedAt') DateTime? updatedAt,@JsonKey(name: 'E2EKey') String? e2eKey,@JsonKey(name: 'E2ESuggestedKey') String? e2eSuggestedKey,@JsonKey(fromJson: jsonObjectList) List<Json> oldRoomKeys,@JsonKey(fromJson: jsonObjectList) List<Json> suggestedOldRoomKeys, String? status, UserRef? inviter, String? draft, Map<String, String> threadDrafts
});


$UserRefCopyWith<$Res>? get inviter;

}
/// @nodoc
class _$SubscriptionCopyWithImpl<$Res>
    implements $SubscriptionCopyWith<$Res> {
  _$SubscriptionCopyWithImpl(this._self, this._then);

  final Subscription _self;
  final $Res Function(Subscription) _then;

/// Create a copy of Subscription
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? rid = null,Object? type = null,Object? name = null,Object? friendlyName = freezed,Object? open = null,Object? alert = null,Object? unread = null,Object? userMentions = null,Object? groupMentions = null,Object? unreadThreads = null,Object? unreadThreadMentions = null,Object? unreadThreadGroupMentions = null,Object? favorite = null,Object? roles = null,Object? hideUnreadStatus = null,Object? hideMentionStatus = null,Object? disableNotifications = null,Object? muteGroupMentions = null,Object? desktopNotifications = freezed,Object? mobilePushNotifications = freezed,Object? emailNotifications = freezed,Object? audioNotificationValue = freezed,Object? archived = null,Object? ignored = null,Object? blocked = null,Object? blocker = null,Object? joinedAt = freezed,Object? lastSeen = freezed,Object? lastReply = freezed,Object? updatedAt = freezed,Object? e2eKey = freezed,Object? e2eSuggestedKey = freezed,Object? oldRoomKeys = null,Object? suggestedOldRoomKeys = null,Object? status = freezed,Object? inviter = freezed,Object? draft = freezed,Object? threadDrafts = null,}) {
  return _then(Subscription(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,rid: null == rid ? _self.rid : rid // ignore: cast_nullable_to_non_nullable
as String,type: null == type ? _self.type : type // ignore: cast_nullable_to_non_nullable
as RoomType,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,friendlyName: freezed == friendlyName ? _self.friendlyName : friendlyName // ignore: cast_nullable_to_non_nullable
as String?,open: null == open ? _self.open : open // ignore: cast_nullable_to_non_nullable
as bool,alert: null == alert ? _self.alert : alert // ignore: cast_nullable_to_non_nullable
as bool,unread: null == unread ? _self.unread : unread // ignore: cast_nullable_to_non_nullable
as int,userMentions: null == userMentions ? _self.userMentions : userMentions // ignore: cast_nullable_to_non_nullable
as int,groupMentions: null == groupMentions ? _self.groupMentions : groupMentions // ignore: cast_nullable_to_non_nullable
as int,unreadThreads: null == unreadThreads ? _self.unreadThreads : unreadThreads // ignore: cast_nullable_to_non_nullable
as List<String>,unreadThreadMentions: null == unreadThreadMentions ? _self.unreadThreadMentions : unreadThreadMentions // ignore: cast_nullable_to_non_nullable
as List<String>,unreadThreadGroupMentions: null == unreadThreadGroupMentions ? _self.unreadThreadGroupMentions : unreadThreadGroupMentions // ignore: cast_nullable_to_non_nullable
as List<String>,favorite: null == favorite ? _self.favorite : favorite // ignore: cast_nullable_to_non_nullable
as bool,roles: null == roles ? _self.roles : roles // ignore: cast_nullable_to_non_nullable
as List<String>,hideUnreadStatus: null == hideUnreadStatus ? _self.hideUnreadStatus : hideUnreadStatus // ignore: cast_nullable_to_non_nullable
as bool,hideMentionStatus: null == hideMentionStatus ? _self.hideMentionStatus : hideMentionStatus // ignore: cast_nullable_to_non_nullable
as bool,disableNotifications: null == disableNotifications ? _self.disableNotifications : disableNotifications // ignore: cast_nullable_to_non_nullable
as bool,muteGroupMentions: null == muteGroupMentions ? _self.muteGroupMentions : muteGroupMentions // ignore: cast_nullable_to_non_nullable
as bool,desktopNotifications: freezed == desktopNotifications ? _self.desktopNotifications : desktopNotifications // ignore: cast_nullable_to_non_nullable
as String?,mobilePushNotifications: freezed == mobilePushNotifications ? _self.mobilePushNotifications : mobilePushNotifications // ignore: cast_nullable_to_non_nullable
as String?,emailNotifications: freezed == emailNotifications ? _self.emailNotifications : emailNotifications // ignore: cast_nullable_to_non_nullable
as String?,audioNotificationValue: freezed == audioNotificationValue ? _self.audioNotificationValue : audioNotificationValue // ignore: cast_nullable_to_non_nullable
as String?,archived: null == archived ? _self.archived : archived // ignore: cast_nullable_to_non_nullable
as bool,ignored: null == ignored ? _self.ignored : ignored // ignore: cast_nullable_to_non_nullable
as List<String>,blocked: null == blocked ? _self.blocked : blocked // ignore: cast_nullable_to_non_nullable
as bool,blocker: null == blocker ? _self.blocker : blocker // ignore: cast_nullable_to_non_nullable
as bool,joinedAt: freezed == joinedAt ? _self.joinedAt : joinedAt // ignore: cast_nullable_to_non_nullable
as DateTime?,lastSeen: freezed == lastSeen ? _self.lastSeen : lastSeen // ignore: cast_nullable_to_non_nullable
as DateTime?,lastReply: freezed == lastReply ? _self.lastReply : lastReply // ignore: cast_nullable_to_non_nullable
as DateTime?,updatedAt: freezed == updatedAt ? _self.updatedAt : updatedAt // ignore: cast_nullable_to_non_nullable
as DateTime?,e2eKey: freezed == e2eKey ? _self.e2eKey : e2eKey // ignore: cast_nullable_to_non_nullable
as String?,e2eSuggestedKey: freezed == e2eSuggestedKey ? _self.e2eSuggestedKey : e2eSuggestedKey // ignore: cast_nullable_to_non_nullable
as String?,oldRoomKeys: null == oldRoomKeys ? _self.oldRoomKeys : oldRoomKeys // ignore: cast_nullable_to_non_nullable
as List<Json>,suggestedOldRoomKeys: null == suggestedOldRoomKeys ? _self.suggestedOldRoomKeys : suggestedOldRoomKeys // ignore: cast_nullable_to_non_nullable
as List<Json>,status: freezed == status ? _self.status : status // ignore: cast_nullable_to_non_nullable
as String?,inviter: freezed == inviter ? _self.inviter : inviter // ignore: cast_nullable_to_non_nullable
as UserRef?,draft: freezed == draft ? _self.draft : draft // ignore: cast_nullable_to_non_nullable
as String?,threadDrafts: null == threadDrafts ? _self.threadDrafts : threadDrafts // ignore: cast_nullable_to_non_nullable
as Map<String, String>,
  ));
}
/// Create a copy of Subscription
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$UserRefCopyWith<$Res>? get inviter {
    if (_self.inviter == null) {
    return null;
  }

  return $UserRefCopyWith<$Res>(_self.inviter!, (value) {
    return _then(_self.copyWith(inviter: value));
  });
}
}


/// Adds pattern-matching-related methods to [Subscription].
extension SubscriptionPatterns on Subscription {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _Subscription value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _Subscription() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _Subscription value)  $default,){
final _that = this;
switch (_that) {
case _Subscription():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _Subscription value)?  $default,){
final _that = this;
switch (_that) {
case _Subscription() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function(@JsonKey(name: '_id')  String id,  String rid, @JsonKey(name: 't', unknownEnumValue: RoomType.unknown)  RoomType type,  String name, @JsonKey(name: 'fname')  String? friendlyName,  bool open,  bool alert,  int unread,  int userMentions,  int groupMentions, @JsonKey(name: 'tunread')  List<String> unreadThreads, @JsonKey(name: 'tunreadUser')  List<String> unreadThreadMentions, @JsonKey(name: 'tunreadGroup')  List<String> unreadThreadGroupMentions, @JsonKey(name: 'f')  bool favorite,  List<String> roles,  bool hideUnreadStatus,  bool hideMentionStatus,  bool disableNotifications,  bool muteGroupMentions,  String? desktopNotifications,  String? mobilePushNotifications,  String? emailNotifications,  String? audioNotificationValue,  bool archived,  List<String> ignored,  bool blocked,  bool blocker, @JsonKey(name: 'ts')  DateTime? joinedAt, @JsonKey(name: 'ls')  DateTime? lastSeen, @JsonKey(name: 'lr')  DateTime? lastReply, @JsonKey(name: '_updatedAt')  DateTime? updatedAt, @JsonKey(name: 'E2EKey')  String? e2eKey, @JsonKey(name: 'E2ESuggestedKey')  String? e2eSuggestedKey, @JsonKey(fromJson: jsonObjectList)  List<Json> oldRoomKeys, @JsonKey(fromJson: jsonObjectList)  List<Json> suggestedOldRoomKeys,  String? status,  UserRef? inviter,  String? draft,  Map<String, String> threadDrafts)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _Subscription() when $default != null:
return $default(_that.id,_that.rid,_that.type,_that.name,_that.friendlyName,_that.open,_that.alert,_that.unread,_that.userMentions,_that.groupMentions,_that.unreadThreads,_that.unreadThreadMentions,_that.unreadThreadGroupMentions,_that.favorite,_that.roles,_that.hideUnreadStatus,_that.hideMentionStatus,_that.disableNotifications,_that.muteGroupMentions,_that.desktopNotifications,_that.mobilePushNotifications,_that.emailNotifications,_that.audioNotificationValue,_that.archived,_that.ignored,_that.blocked,_that.blocker,_that.joinedAt,_that.lastSeen,_that.lastReply,_that.updatedAt,_that.e2eKey,_that.e2eSuggestedKey,_that.oldRoomKeys,_that.suggestedOldRoomKeys,_that.status,_that.inviter,_that.draft,_that.threadDrafts);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function(@JsonKey(name: '_id')  String id,  String rid, @JsonKey(name: 't', unknownEnumValue: RoomType.unknown)  RoomType type,  String name, @JsonKey(name: 'fname')  String? friendlyName,  bool open,  bool alert,  int unread,  int userMentions,  int groupMentions, @JsonKey(name: 'tunread')  List<String> unreadThreads, @JsonKey(name: 'tunreadUser')  List<String> unreadThreadMentions, @JsonKey(name: 'tunreadGroup')  List<String> unreadThreadGroupMentions, @JsonKey(name: 'f')  bool favorite,  List<String> roles,  bool hideUnreadStatus,  bool hideMentionStatus,  bool disableNotifications,  bool muteGroupMentions,  String? desktopNotifications,  String? mobilePushNotifications,  String? emailNotifications,  String? audioNotificationValue,  bool archived,  List<String> ignored,  bool blocked,  bool blocker, @JsonKey(name: 'ts')  DateTime? joinedAt, @JsonKey(name: 'ls')  DateTime? lastSeen, @JsonKey(name: 'lr')  DateTime? lastReply, @JsonKey(name: '_updatedAt')  DateTime? updatedAt, @JsonKey(name: 'E2EKey')  String? e2eKey, @JsonKey(name: 'E2ESuggestedKey')  String? e2eSuggestedKey, @JsonKey(fromJson: jsonObjectList)  List<Json> oldRoomKeys, @JsonKey(fromJson: jsonObjectList)  List<Json> suggestedOldRoomKeys,  String? status,  UserRef? inviter,  String? draft,  Map<String, String> threadDrafts)  $default,) {final _that = this;
switch (_that) {
case _Subscription():
return $default(_that.id,_that.rid,_that.type,_that.name,_that.friendlyName,_that.open,_that.alert,_that.unread,_that.userMentions,_that.groupMentions,_that.unreadThreads,_that.unreadThreadMentions,_that.unreadThreadGroupMentions,_that.favorite,_that.roles,_that.hideUnreadStatus,_that.hideMentionStatus,_that.disableNotifications,_that.muteGroupMentions,_that.desktopNotifications,_that.mobilePushNotifications,_that.emailNotifications,_that.audioNotificationValue,_that.archived,_that.ignored,_that.blocked,_that.blocker,_that.joinedAt,_that.lastSeen,_that.lastReply,_that.updatedAt,_that.e2eKey,_that.e2eSuggestedKey,_that.oldRoomKeys,_that.suggestedOldRoomKeys,_that.status,_that.inviter,_that.draft,_that.threadDrafts);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function(@JsonKey(name: '_id')  String id,  String rid, @JsonKey(name: 't', unknownEnumValue: RoomType.unknown)  RoomType type,  String name, @JsonKey(name: 'fname')  String? friendlyName,  bool open,  bool alert,  int unread,  int userMentions,  int groupMentions, @JsonKey(name: 'tunread')  List<String> unreadThreads, @JsonKey(name: 'tunreadUser')  List<String> unreadThreadMentions, @JsonKey(name: 'tunreadGroup')  List<String> unreadThreadGroupMentions, @JsonKey(name: 'f')  bool favorite,  List<String> roles,  bool hideUnreadStatus,  bool hideMentionStatus,  bool disableNotifications,  bool muteGroupMentions,  String? desktopNotifications,  String? mobilePushNotifications,  String? emailNotifications,  String? audioNotificationValue,  bool archived,  List<String> ignored,  bool blocked,  bool blocker, @JsonKey(name: 'ts')  DateTime? joinedAt, @JsonKey(name: 'ls')  DateTime? lastSeen, @JsonKey(name: 'lr')  DateTime? lastReply, @JsonKey(name: '_updatedAt')  DateTime? updatedAt, @JsonKey(name: 'E2EKey')  String? e2eKey, @JsonKey(name: 'E2ESuggestedKey')  String? e2eSuggestedKey, @JsonKey(fromJson: jsonObjectList)  List<Json> oldRoomKeys, @JsonKey(fromJson: jsonObjectList)  List<Json> suggestedOldRoomKeys,  String? status,  UserRef? inviter,  String? draft,  Map<String, String> threadDrafts)?  $default,) {final _that = this;
switch (_that) {
case _Subscription() when $default != null:
return $default(_that.id,_that.rid,_that.type,_that.name,_that.friendlyName,_that.open,_that.alert,_that.unread,_that.userMentions,_that.groupMentions,_that.unreadThreads,_that.unreadThreadMentions,_that.unreadThreadGroupMentions,_that.favorite,_that.roles,_that.hideUnreadStatus,_that.hideMentionStatus,_that.disableNotifications,_that.muteGroupMentions,_that.desktopNotifications,_that.mobilePushNotifications,_that.emailNotifications,_that.audioNotificationValue,_that.archived,_that.ignored,_that.blocked,_that.blocker,_that.joinedAt,_that.lastSeen,_that.lastReply,_that.updatedAt,_that.e2eKey,_that.e2eSuggestedKey,_that.oldRoomKeys,_that.suggestedOldRoomKeys,_that.status,_that.inviter,_that.draft,_that.threadDrafts);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()
@RcDateConverter()
class _Subscription implements Subscription {
  const _Subscription({@JsonKey(name: '_id') required this.id, required this.rid, @JsonKey(name: 't', unknownEnumValue: RoomType.unknown) required this.type, this.name = '', @JsonKey(name: 'fname') this.friendlyName, this.open = true, this.alert = false, this.unread = 0, this.userMentions = 0, this.groupMentions = 0, @JsonKey(name: 'tunread')  List<String> unreadThreads = const <String>[], @JsonKey(name: 'tunreadUser')  List<String> unreadThreadMentions = const <String>[], @JsonKey(name: 'tunreadGroup')  List<String> unreadThreadGroupMentions = const <String>[], @JsonKey(name: 'f') this.favorite = false,  List<String> roles = const <String>[], this.hideUnreadStatus = false, this.hideMentionStatus = false, this.disableNotifications = false, this.muteGroupMentions = false, this.desktopNotifications, this.mobilePushNotifications, this.emailNotifications, this.audioNotificationValue, this.archived = false,  List<String> ignored = const <String>[], this.blocked = false, this.blocker = false, @JsonKey(name: 'ts') this.joinedAt, @JsonKey(name: 'ls') this.lastSeen, @JsonKey(name: 'lr') this.lastReply, @JsonKey(name: '_updatedAt') this.updatedAt, @JsonKey(name: 'E2EKey') this.e2eKey, @JsonKey(name: 'E2ESuggestedKey') this.e2eSuggestedKey, @JsonKey(fromJson: jsonObjectList)  List<Json> oldRoomKeys = const <Json>[], @JsonKey(fromJson: jsonObjectList)  List<Json> suggestedOldRoomKeys = const <Json>[], this.status, this.inviter, this.draft,  Map<String, String> threadDrafts = const <String, String>{}}): _unreadThreads = unreadThreads,_unreadThreadMentions = unreadThreadMentions,_unreadThreadGroupMentions = unreadThreadGroupMentions,_roles = roles,_ignored = ignored,_oldRoomKeys = oldRoomKeys,_suggestedOldRoomKeys = suggestedOldRoomKeys,_threadDrafts = threadDrafts;
  factory _Subscription.fromJson(Map<String, dynamic> json) => _$SubscriptionFromJson(json);

@override@JsonKey(name: '_id') final  String id;
@override final  String rid;
@override@JsonKey(name: 't', unknownEnumValue: RoomType.unknown) final  RoomType type;
@override@JsonKey() final  String name;
@override@JsonKey(name: 'fname') final  String? friendlyName;
/// Fałsz oznacza pokój ukryty na liście.
@override@JsonKey() final  bool open;
/// Są nowe wiadomości, nawet jeśli [unread] wynosi zero.
@override@JsonKey() final  bool alert;
@override@JsonKey() final  int unread;
@override@JsonKey() final  int userMentions;
@override@JsonKey() final  int groupMentions;
/// Wątki z nieprzeczytanymi odpowiedziami (id wiadomości początkowych).
 final  List<String> _unreadThreads;
/// Wątki z nieprzeczytanymi odpowiedziami (id wiadomości początkowych).
@override@JsonKey(name: 'tunread') List<String> get unreadThreads {
  if (_unreadThreads is EqualUnmodifiableListView) return _unreadThreads;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_unreadThreads);
}

/// Wątki z nieprzeczytaną wzmianką o mnie (`tunreadUser`).
 final  List<String> _unreadThreadMentions;
/// Wątki z nieprzeczytaną wzmianką o mnie (`tunreadUser`).
@override@JsonKey(name: 'tunreadUser') List<String> get unreadThreadMentions {
  if (_unreadThreadMentions is EqualUnmodifiableListView) return _unreadThreadMentions;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_unreadThreadMentions);
}

/// Wątki z nieprzeczytaną wzmianką grupową, np. `@here` (`tunreadGroup`).
 final  List<String> _unreadThreadGroupMentions;
/// Wątki z nieprzeczytaną wzmianką grupową, np. `@here` (`tunreadGroup`).
@override@JsonKey(name: 'tunreadGroup') List<String> get unreadThreadGroupMentions {
  if (_unreadThreadGroupMentions is EqualUnmodifiableListView) return _unreadThreadGroupMentions;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_unreadThreadGroupMentions);
}

@override@JsonKey(name: 'f') final  bool favorite;
 final  List<String> _roles;
@override@JsonKey() List<String> get roles {
  if (_roles is EqualUnmodifiableListView) return _roles;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_roles);
}

@override@JsonKey() final  bool hideUnreadStatus;
@override@JsonKey() final  bool hideMentionStatus;
@override@JsonKey() final  bool disableNotifications;
/// Bez powiadomień o wzmiankach grupowych (`@all`, `@here`).
@override@JsonKey() final  bool muteGroupMentions;
/// Powiadomienia na pulpicie w tym pokoju: `all`, `mentions`, `nothing`; null to
/// preferencja użytkownika.
@override final  String? desktopNotifications;
/// Powiadomienia push: jak [desktopNotifications].
@override final  String? mobilePushNotifications;
/// Powiadomienia e-mail: jak [desktopNotifications].
@override final  String? emailNotifications;
/// Dźwięk powiadomienia w tym pokoju (id dźwięku, `none` albo null: preferencja).
@override final  String? audioNotificationValue;
@override@JsonKey() final  bool archived;
/// Użytkownicy, których wiadomości ukrywam w tym pokoju (`ignored`, id).
 final  List<String> _ignored;
/// Użytkownicy, których wiadomości ukrywam w tym pokoju (`ignored`, id).
@override@JsonKey() List<String> get ignored {
  if (_ignored is EqualUnmodifiableListView) return _ignored;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_ignored);
}

@override@JsonKey() final  bool blocked;
@override@JsonKey() final  bool blocker;
@override@JsonKey(name: 'ts') final  DateTime? joinedAt;
@override@JsonKey(name: 'ls') final  DateTime? lastSeen;
@override@JsonKey(name: 'lr') final  DateTime? lastReply;
@override@JsonKey(name: '_updatedAt') final  DateTime? updatedAt;
/// Mój klucz pokoju zaszyfrowany moim kluczem publicznym (`E2EKey`); prywatnego klucza
/// tu nie ma.
@override@JsonKey(name: 'E2EKey') final  String? e2eKey;
/// Klucz pokoju zaproponowany przez innego członka (`E2ESuggestedKey`).
@override@JsonKey(name: 'E2ESuggestedKey') final  String? e2eSuggestedKey;
/// Stare klucze pokoju po rotacji (`{e2eKeyId, E2EKey, ts}`), w postaci z serwera.
 final  List<Json> _oldRoomKeys;
/// Stare klucze pokoju po rotacji (`{e2eKeyId, E2EKey, ts}`), w postaci z serwera.
@override@JsonKey(fromJson: jsonObjectList) List<Json> get oldRoomKeys {
  if (_oldRoomKeys is EqualUnmodifiableListView) return _oldRoomKeys;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_oldRoomKeys);
}

/// Stare klucze zaproponowane przez innego członka, jak [oldRoomKeys].
 final  List<Json> _suggestedOldRoomKeys;
/// Stare klucze zaproponowane przez innego członka, jak [oldRoomKeys].
@override@JsonKey(fromJson: jsonObjectList) List<Json> get suggestedOldRoomKeys {
  if (_suggestedOldRoomKeys is EqualUnmodifiableListView) return _suggestedOldRoomKeys;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_suggestedOldRoomKeys);
}

/// Status udziału (`status`): [SubscriptionStatus.invited] to zaproszenie czekające na
/// odpowiedź (RL-15), null to zwykły członek.
@override final  String? status;
/// Kto zaprosił (`inviter`), przy zaproszeniu.
@override final  UserRef? inviter;
/// Szkic wiadomości zapisany na serwerze (`rooms.saveDraft`), np. z innego urządzenia.
@override final  String? draft;
/// Szkice w wątkach pokoju: id wątku → tekst (`threadDrafts`).
 final  Map<String, String> _threadDrafts;
/// Szkice w wątkach pokoju: id wątku → tekst (`threadDrafts`).
@override@JsonKey() Map<String, String> get threadDrafts {
  if (_threadDrafts is EqualUnmodifiableMapView) return _threadDrafts;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableMapView(_threadDrafts);
}


/// Create a copy of Subscription
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$SubscriptionCopyWith<_Subscription> get copyWith => __$SubscriptionCopyWithImpl<_Subscription>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$SubscriptionToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _Subscription&&(identical(other.id, id) || other.id == id)&&(identical(other.rid, rid) || other.rid == rid)&&(identical(other.type, type) || other.type == type)&&(identical(other.name, name) || other.name == name)&&(identical(other.friendlyName, friendlyName) || other.friendlyName == friendlyName)&&(identical(other.open, open) || other.open == open)&&(identical(other.alert, alert) || other.alert == alert)&&(identical(other.unread, unread) || other.unread == unread)&&(identical(other.userMentions, userMentions) || other.userMentions == userMentions)&&(identical(other.groupMentions, groupMentions) || other.groupMentions == groupMentions)&&const DeepCollectionEquality().equals(other.unreadThreads, _unreadThreads)&&const DeepCollectionEquality().equals(other.unreadThreadMentions, _unreadThreadMentions)&&const DeepCollectionEquality().equals(other.unreadThreadGroupMentions, _unreadThreadGroupMentions)&&(identical(other.favorite, favorite) || other.favorite == favorite)&&const DeepCollectionEquality().equals(other.roles, _roles)&&(identical(other.hideUnreadStatus, hideUnreadStatus) || other.hideUnreadStatus == hideUnreadStatus)&&(identical(other.hideMentionStatus, hideMentionStatus) || other.hideMentionStatus == hideMentionStatus)&&(identical(other.disableNotifications, disableNotifications) || other.disableNotifications == disableNotifications)&&(identical(other.muteGroupMentions, muteGroupMentions) || other.muteGroupMentions == muteGroupMentions)&&(identical(other.desktopNotifications, desktopNotifications) || other.desktopNotifications == desktopNotifications)&&(identical(other.mobilePushNotifications, mobilePushNotifications) || other.mobilePushNotifications == mobilePushNotifications)&&(identical(other.emailNotifications, emailNotifications) || other.emailNotifications == emailNotifications)&&(identical(other.audioNotificationValue, audioNotificationValue) || other.audioNotificationValue == audioNotificationValue)&&(identical(other.archived, archived) || other.archived == archived)&&const DeepCollectionEquality().equals(other.ignored, _ignored)&&(identical(other.blocked, blocked) || other.blocked == blocked)&&(identical(other.blocker, blocker) || other.blocker == blocker)&&(identical(other.joinedAt, joinedAt) || other.joinedAt == joinedAt)&&(identical(other.lastSeen, lastSeen) || other.lastSeen == lastSeen)&&(identical(other.lastReply, lastReply) || other.lastReply == lastReply)&&(identical(other.updatedAt, updatedAt) || other.updatedAt == updatedAt)&&(identical(other.e2eKey, e2eKey) || other.e2eKey == e2eKey)&&(identical(other.e2eSuggestedKey, e2eSuggestedKey) || other.e2eSuggestedKey == e2eSuggestedKey)&&const DeepCollectionEquality().equals(other.oldRoomKeys, _oldRoomKeys)&&const DeepCollectionEquality().equals(other.suggestedOldRoomKeys, _suggestedOldRoomKeys)&&(identical(other.status, status) || other.status == status)&&(identical(other.inviter, inviter) || other.inviter == inviter)&&(identical(other.draft, draft) || other.draft == draft)&&const DeepCollectionEquality().equals(other.threadDrafts, _threadDrafts));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hashAll([runtimeType,id,rid,type,name,friendlyName,open,alert,unread,userMentions,groupMentions,const DeepCollectionEquality().hash(_unreadThreads),const DeepCollectionEquality().hash(_unreadThreadMentions),const DeepCollectionEquality().hash(_unreadThreadGroupMentions),favorite,const DeepCollectionEquality().hash(_roles),hideUnreadStatus,hideMentionStatus,disableNotifications,muteGroupMentions,desktopNotifications,mobilePushNotifications,emailNotifications,audioNotificationValue,archived,const DeepCollectionEquality().hash(_ignored),blocked,blocker,joinedAt,lastSeen,lastReply,updatedAt,e2eKey,e2eSuggestedKey,const DeepCollectionEquality().hash(_oldRoomKeys),const DeepCollectionEquality().hash(_suggestedOldRoomKeys),status,inviter,draft,const DeepCollectionEquality().hash(_threadDrafts)]);
}

@override
String toString() {
    return 'Subscription(id: $id, rid: $rid, type: $type, name: $name, friendlyName: $friendlyName, open: $open, alert: $alert, unread: $unread, userMentions: $userMentions, groupMentions: $groupMentions, unreadThreads: $unreadThreads, unreadThreadMentions: $unreadThreadMentions, unreadThreadGroupMentions: $unreadThreadGroupMentions, favorite: $favorite, roles: $roles, hideUnreadStatus: $hideUnreadStatus, hideMentionStatus: $hideMentionStatus, disableNotifications: $disableNotifications, muteGroupMentions: $muteGroupMentions, desktopNotifications: $desktopNotifications, mobilePushNotifications: $mobilePushNotifications, emailNotifications: $emailNotifications, audioNotificationValue: $audioNotificationValue, archived: $archived, ignored: $ignored, blocked: $blocked, blocker: $blocker, joinedAt: $joinedAt, lastSeen: $lastSeen, lastReply: $lastReply, updatedAt: $updatedAt, e2eKey: $e2eKey, e2eSuggestedKey: $e2eSuggestedKey, oldRoomKeys: $oldRoomKeys, suggestedOldRoomKeys: $suggestedOldRoomKeys, status: $status, inviter: $inviter, draft: $draft, threadDrafts: $threadDrafts)';
}


}

/// @nodoc
abstract mixin class _$SubscriptionCopyWith<$Res> implements $SubscriptionCopyWith<$Res> {
  factory _$SubscriptionCopyWith(_Subscription value, $Res Function(_Subscription) _then) = __$SubscriptionCopyWithImpl;
@override @useResult
$Res call({
@JsonKey(name: '_id') String id, String rid,@JsonKey(name: 't', unknownEnumValue: RoomType.unknown) RoomType type, String name,@JsonKey(name: 'fname') String? friendlyName, bool open, bool alert, int unread, int userMentions, int groupMentions,@JsonKey(name: 'tunread') List<String> unreadThreads,@JsonKey(name: 'tunreadUser') List<String> unreadThreadMentions,@JsonKey(name: 'tunreadGroup') List<String> unreadThreadGroupMentions,@JsonKey(name: 'f') bool favorite, List<String> roles, bool hideUnreadStatus, bool hideMentionStatus, bool disableNotifications, bool muteGroupMentions, String? desktopNotifications, String? mobilePushNotifications, String? emailNotifications, String? audioNotificationValue, bool archived, List<String> ignored, bool blocked, bool blocker,@JsonKey(name: 'ts') DateTime? joinedAt,@JsonKey(name: 'ls') DateTime? lastSeen,@JsonKey(name: 'lr') DateTime? lastReply,@JsonKey(name: '_updatedAt') DateTime? updatedAt,@JsonKey(name: 'E2EKey') String? e2eKey,@JsonKey(name: 'E2ESuggestedKey') String? e2eSuggestedKey,@JsonKey(fromJson: jsonObjectList) List<Json> oldRoomKeys,@JsonKey(fromJson: jsonObjectList) List<Json> suggestedOldRoomKeys, String? status, UserRef? inviter, String? draft, Map<String, String> threadDrafts
});


@override $UserRefCopyWith<$Res>? get inviter;

}
/// @nodoc
class __$SubscriptionCopyWithImpl<$Res>
    implements _$SubscriptionCopyWith<$Res> {
  __$SubscriptionCopyWithImpl(this._self, this._then);

  final _Subscription _self;
  final $Res Function(_Subscription) _then;

/// Create a copy of Subscription
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? rid = null,Object? type = null,Object? name = null,Object? friendlyName = freezed,Object? open = null,Object? alert = null,Object? unread = null,Object? userMentions = null,Object? groupMentions = null,Object? unreadThreads = null,Object? unreadThreadMentions = null,Object? unreadThreadGroupMentions = null,Object? favorite = null,Object? roles = null,Object? hideUnreadStatus = null,Object? hideMentionStatus = null,Object? disableNotifications = null,Object? muteGroupMentions = null,Object? desktopNotifications = freezed,Object? mobilePushNotifications = freezed,Object? emailNotifications = freezed,Object? audioNotificationValue = freezed,Object? archived = null,Object? ignored = null,Object? blocked = null,Object? blocker = null,Object? joinedAt = freezed,Object? lastSeen = freezed,Object? lastReply = freezed,Object? updatedAt = freezed,Object? e2eKey = freezed,Object? e2eSuggestedKey = freezed,Object? oldRoomKeys = null,Object? suggestedOldRoomKeys = null,Object? status = freezed,Object? inviter = freezed,Object? draft = freezed,Object? threadDrafts = null,}) {
  return _then(_Subscription(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,rid: null == rid ? _self.rid : rid // ignore: cast_nullable_to_non_nullable
as String,type: null == type ? _self.type : type // ignore: cast_nullable_to_non_nullable
as RoomType,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,friendlyName: freezed == friendlyName ? _self.friendlyName : friendlyName // ignore: cast_nullable_to_non_nullable
as String?,open: null == open ? _self.open : open // ignore: cast_nullable_to_non_nullable
as bool,alert: null == alert ? _self.alert : alert // ignore: cast_nullable_to_non_nullable
as bool,unread: null == unread ? _self.unread : unread // ignore: cast_nullable_to_non_nullable
as int,userMentions: null == userMentions ? _self.userMentions : userMentions // ignore: cast_nullable_to_non_nullable
as int,groupMentions: null == groupMentions ? _self.groupMentions : groupMentions // ignore: cast_nullable_to_non_nullable
as int,unreadThreads: null == unreadThreads ? _self._unreadThreads : unreadThreads // ignore: cast_nullable_to_non_nullable
as List<String>,unreadThreadMentions: null == unreadThreadMentions ? _self._unreadThreadMentions : unreadThreadMentions // ignore: cast_nullable_to_non_nullable
as List<String>,unreadThreadGroupMentions: null == unreadThreadGroupMentions ? _self._unreadThreadGroupMentions : unreadThreadGroupMentions // ignore: cast_nullable_to_non_nullable
as List<String>,favorite: null == favorite ? _self.favorite : favorite // ignore: cast_nullable_to_non_nullable
as bool,roles: null == roles ? _self._roles : roles // ignore: cast_nullable_to_non_nullable
as List<String>,hideUnreadStatus: null == hideUnreadStatus ? _self.hideUnreadStatus : hideUnreadStatus // ignore: cast_nullable_to_non_nullable
as bool,hideMentionStatus: null == hideMentionStatus ? _self.hideMentionStatus : hideMentionStatus // ignore: cast_nullable_to_non_nullable
as bool,disableNotifications: null == disableNotifications ? _self.disableNotifications : disableNotifications // ignore: cast_nullable_to_non_nullable
as bool,muteGroupMentions: null == muteGroupMentions ? _self.muteGroupMentions : muteGroupMentions // ignore: cast_nullable_to_non_nullable
as bool,desktopNotifications: freezed == desktopNotifications ? _self.desktopNotifications : desktopNotifications // ignore: cast_nullable_to_non_nullable
as String?,mobilePushNotifications: freezed == mobilePushNotifications ? _self.mobilePushNotifications : mobilePushNotifications // ignore: cast_nullable_to_non_nullable
as String?,emailNotifications: freezed == emailNotifications ? _self.emailNotifications : emailNotifications // ignore: cast_nullable_to_non_nullable
as String?,audioNotificationValue: freezed == audioNotificationValue ? _self.audioNotificationValue : audioNotificationValue // ignore: cast_nullable_to_non_nullable
as String?,archived: null == archived ? _self.archived : archived // ignore: cast_nullable_to_non_nullable
as bool,ignored: null == ignored ? _self._ignored : ignored // ignore: cast_nullable_to_non_nullable
as List<String>,blocked: null == blocked ? _self.blocked : blocked // ignore: cast_nullable_to_non_nullable
as bool,blocker: null == blocker ? _self.blocker : blocker // ignore: cast_nullable_to_non_nullable
as bool,joinedAt: freezed == joinedAt ? _self.joinedAt : joinedAt // ignore: cast_nullable_to_non_nullable
as DateTime?,lastSeen: freezed == lastSeen ? _self.lastSeen : lastSeen // ignore: cast_nullable_to_non_nullable
as DateTime?,lastReply: freezed == lastReply ? _self.lastReply : lastReply // ignore: cast_nullable_to_non_nullable
as DateTime?,updatedAt: freezed == updatedAt ? _self.updatedAt : updatedAt // ignore: cast_nullable_to_non_nullable
as DateTime?,e2eKey: freezed == e2eKey ? _self.e2eKey : e2eKey // ignore: cast_nullable_to_non_nullable
as String?,e2eSuggestedKey: freezed == e2eSuggestedKey ? _self.e2eSuggestedKey : e2eSuggestedKey // ignore: cast_nullable_to_non_nullable
as String?,oldRoomKeys: null == oldRoomKeys ? _self._oldRoomKeys : oldRoomKeys // ignore: cast_nullable_to_non_nullable
as List<Json>,suggestedOldRoomKeys: null == suggestedOldRoomKeys ? _self._suggestedOldRoomKeys : suggestedOldRoomKeys // ignore: cast_nullable_to_non_nullable
as List<Json>,status: freezed == status ? _self.status : status // ignore: cast_nullable_to_non_nullable
as String?,inviter: freezed == inviter ? _self.inviter : inviter // ignore: cast_nullable_to_non_nullable
as UserRef?,draft: freezed == draft ? _self.draft : draft // ignore: cast_nullable_to_non_nullable
as String?,threadDrafts: null == threadDrafts ? _self._threadDrafts : threadDrafts // ignore: cast_nullable_to_non_nullable
as Map<String, String>,
  ));
}

/// Create a copy of Subscription
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$UserRefCopyWith<$Res>? get inviter {
    if (_self.inviter == null) {
    return null;
  }

  return $UserRefCopyWith<$Res>(_self.inviter!, (value) {
    return _then(_self.copyWith(inviter: value));
  });
}
}

/// @nodoc
mixin _$RoomEntry {

 Subscription get subscription; Room? get room;
/// Create a copy of RoomEntry
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$RoomEntryCopyWith<RoomEntry> get copyWith => _$RoomEntryCopyWithImpl<RoomEntry>(this as RoomEntry, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as RoomEntry;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is RoomEntry&&(identical(other.subscription, _this.subscription) || other.subscription == _this.subscription)&&(identical(other.room, _this.room) || other.room == _this.room));
}


@override
int get hashCode {
  final _this = this as RoomEntry;
  return Object.hash(runtimeType,_this.subscription,_this.room);
}

@override
String toString() {
  final _this = this as RoomEntry;
  return 'RoomEntry(subscription: ${_this.subscription}, room: ${_this.room})';
}


}

/// @nodoc
abstract mixin class $RoomEntryCopyWith<$Res>  {
  factory $RoomEntryCopyWith(RoomEntry value, $Res Function(RoomEntry) _then) = _$RoomEntryCopyWithImpl;
@useResult
$Res call({
 Subscription subscription, Room? room
});


$SubscriptionCopyWith<$Res> get subscription;$RoomCopyWith<$Res>? get room;

}
/// @nodoc
class _$RoomEntryCopyWithImpl<$Res>
    implements $RoomEntryCopyWith<$Res> {
  _$RoomEntryCopyWithImpl(this._self, this._then);

  final RoomEntry _self;
  final $Res Function(RoomEntry) _then;

/// Create a copy of RoomEntry
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? subscription = null,Object? room = freezed,}) {
  return _then(RoomEntry(
subscription: null == subscription ? _self.subscription : subscription // ignore: cast_nullable_to_non_nullable
as Subscription,room: freezed == room ? _self.room : room // ignore: cast_nullable_to_non_nullable
as Room?,
  ));
}
/// Create a copy of RoomEntry
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$SubscriptionCopyWith<$Res> get subscription {
  
  return $SubscriptionCopyWith<$Res>(_self.subscription, (value) {
    return _then(_self.copyWith(subscription: value));
  });
}/// Create a copy of RoomEntry
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$RoomCopyWith<$Res>? get room {
    if (_self.room == null) {
    return null;
  }

  return $RoomCopyWith<$Res>(_self.room!, (value) {
    return _then(_self.copyWith(room: value));
  });
}
}


/// Adds pattern-matching-related methods to [RoomEntry].
extension RoomEntryPatterns on RoomEntry {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _RoomEntry value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _RoomEntry() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _RoomEntry value)  $default,){
final _that = this;
switch (_that) {
case _RoomEntry():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _RoomEntry value)?  $default,){
final _that = this;
switch (_that) {
case _RoomEntry() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( Subscription subscription,  Room? room)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _RoomEntry() when $default != null:
return $default(_that.subscription,_that.room);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( Subscription subscription,  Room? room)  $default,) {final _that = this;
switch (_that) {
case _RoomEntry():
return $default(_that.subscription,_that.room);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( Subscription subscription,  Room? room)?  $default,) {final _that = this;
switch (_that) {
case _RoomEntry() when $default != null:
return $default(_that.subscription,_that.room);case _:
  return null;

}
}

}

/// @nodoc


class _RoomEntry extends RoomEntry {
  const _RoomEntry({required this.subscription, this.room}): super._();
  

@override final  Subscription subscription;
@override final  Room? room;

/// Create a copy of RoomEntry
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$RoomEntryCopyWith<_RoomEntry> get copyWith => __$RoomEntryCopyWithImpl<_RoomEntry>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _RoomEntry&&(identical(other.subscription, subscription) || other.subscription == subscription)&&(identical(other.room, room) || other.room == room));
}


@override
int get hashCode {
    return Object.hash(runtimeType,subscription,room);
}

@override
String toString() {
    return 'RoomEntry(subscription: $subscription, room: $room)';
}


}

/// @nodoc
abstract mixin class _$RoomEntryCopyWith<$Res> implements $RoomEntryCopyWith<$Res> {
  factory _$RoomEntryCopyWith(_RoomEntry value, $Res Function(_RoomEntry) _then) = __$RoomEntryCopyWithImpl;
@override @useResult
$Res call({
 Subscription subscription, Room? room
});


@override $SubscriptionCopyWith<$Res> get subscription;@override $RoomCopyWith<$Res>? get room;

}
/// @nodoc
class __$RoomEntryCopyWithImpl<$Res>
    implements _$RoomEntryCopyWith<$Res> {
  __$RoomEntryCopyWithImpl(this._self, this._then);

  final _RoomEntry _self;
  final $Res Function(_RoomEntry) _then;

/// Create a copy of RoomEntry
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? subscription = null,Object? room = freezed,}) {
  return _then(_RoomEntry(
subscription: null == subscription ? _self.subscription : subscription // ignore: cast_nullable_to_non_nullable
as Subscription,room: freezed == room ? _self.room : room // ignore: cast_nullable_to_non_nullable
as Room?,
  ));
}

/// Create a copy of RoomEntry
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$SubscriptionCopyWith<$Res> get subscription {
  
  return $SubscriptionCopyWith<$Res>(_self.subscription, (value) {
    return _then(_self.copyWith(subscription: value));
  });
}/// Create a copy of RoomEntry
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$RoomCopyWith<$Res>? get room {
    if (_self.room == null) {
    return null;
  }

  return $RoomCopyWith<$Res>(_self.room!, (value) {
    return _then(_self.copyWith(room: value));
  });
}
}

// dart format on
