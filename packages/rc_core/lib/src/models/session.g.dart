// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'session.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_Session _$SessionFromJson(Map<String, dynamic> json) => _Session(
  baseUrl: Uri.parse(json['baseUrl'] as String),
  userId: json['userId'] as String,
  authToken: json['authToken'] as String,
  me: Me.fromJson(json['me'] as Map<String, dynamic>),
);

Map<String, dynamic> _$SessionToJson(_Session instance) => <String, dynamic>{
  'baseUrl': instance.baseUrl.toString(),
  'userId': instance.userId,
  'authToken': instance.authToken,
  'me': instance.me.toJson(),
};
