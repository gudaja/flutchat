import 'package:freezed_annotation/freezed_annotation.dart' show immutable;
import 'package:rc_core/src/json.dart';

// Rozmowy wideo przez aplikację-dostawcę (`IVideoConference` z core-typings 9.1.2).

/// `VideoConferenceStatus`: liczby jak na serwerze.
enum VideoConferenceStatus {
  calling,
  started,
  expired,
  ended,
  declined;

  static VideoConferenceStatus fromJson(Object? value) => switch (value) {
    final num n when n >= 0 && n < values.length => values[n.toInt()],
    _ => started,
  };
}

/// Co dostawca pozwala ustawić przed rozmową (`VideoConferenceCapabilities`).
@immutable
final class VideoConferenceCapabilities {
  const VideoConferenceCapabilities({
    this.mic = false,
    this.cam = false,
    this.title = false,
  });

  factory VideoConferenceCapabilities.fromJson(Object? json) => json is Json
      ? VideoConferenceCapabilities(
          mic: json['mic'] == true,
          cam: json['cam'] == true,
          title: json['title'] == true,
        )
      : const VideoConferenceCapabilities();

  final bool mic;
  final bool cam;
  final bool title;

  @override
  bool operator ==(Object other) =>
      other is VideoConferenceCapabilities &&
      other.mic == mic &&
      other.cam == cam &&
      other.title == title;

  @override
  int get hashCode => Object.hash(mic, cam, title);
}

/// Członek rozmowy. Członek nie musi być w rozmowie: [joined] mówi, czy dołączył
/// (brak pola w starszych wpisach znaczy, że dołączył: `hasJoinedVideoConference`).
@immutable
final class VideoConferenceUser {
  const VideoConferenceUser({
    required this.id,
    this.username,
    this.name,
    this.joined = true,
  });

  factory VideoConferenceUser.fromJson(Json json) => VideoConferenceUser(
    id: json['_id'] is String ? json['_id']! as String : '',
    username: json['username'] is String ? json['username']! as String : null,
    name: json['name'] is String ? json['name']! as String : null,
    joined: json['joined'] != false,
  );

  final String id;
  final String? username;
  final String? name;
  final bool joined;

  String displayName({required bool useRealName}) =>
      (useRealName ? name ?? username : username ?? name) ?? id;

  @override
  bool operator ==(Object other) =>
      other is VideoConferenceUser &&
      other.id == id &&
      other.username == username &&
      other.name == name &&
      other.joined == joined;

  @override
  int get hashCode => Object.hash(id, username, name, joined);
}

/// Rozmowa z `video-conference.info`.
@immutable
final class VideoConference {
  const VideoConference({
    required this.id,
    required this.rid,
    required this.type,
    required this.status,
    required this.createdBy,
    this.users = const [],
    this.ended = false,
    this.discussionRid,
    this.title,
    this.providerName = '',
    this.capabilities = const VideoConferenceCapabilities(),
  });

  factory VideoConference.fromJson(Json json) {
    final createdBy = json['createdBy'];
    return VideoConference(
      id: json['_id'] is String ? json['_id']! as String : '',
      rid: json['rid'] is String ? json['rid']! as String : '',
      type: json['type'] is String ? json['type']! as String : '',
      status: VideoConferenceStatus.fromJson(json['status']),
      createdBy: VideoConferenceUser.fromJson(
        createdBy is Json ? createdBy : const {},
      ),
      users: List.unmodifiable([
        if (json['users'] case final List<Object?> users)
          for (final user in users)
            if (user is Json) VideoConferenceUser.fromJson(user),
      ]),
      ended: json['endedAt'] != null,
      discussionRid: json['discussionRid'] is String
          ? json['discussionRid']! as String
          : null,
      title: json['title'] is String ? json['title']! as String : null,
      providerName: json['providerName'] is String
          ? json['providerName']! as String
          : '',
      capabilities: VideoConferenceCapabilities.fromJson(json['capabilities']),
    );
  }

  final String id;
  final String rid;

  /// `direct`, `videoconference`, `livechat` albo `voip`.
  final String type;
  final VideoConferenceStatus status;
  final VideoConferenceUser createdBy;
  final List<VideoConferenceUser> users;

  /// Jest `endedAt`: rozmowa zakończona (także nieodebrana).
  final bool ended;
  final String? discussionRid;
  final String? title;
  final String providerName;
  final VideoConferenceCapabilities capabilities;

  bool get isDirect => type == 'direct';

  /// Ci, którzy dołączyli i mają login (tylko ich da się pokazać), jak w bloku web.
  List<VideoConferenceUser> get joinedUsers => [
    for (final user in users)
      if (user.username != null && user.joined) user,
  ];

  @override
  bool operator ==(Object other) =>
      other is VideoConference &&
      other.id == id &&
      other.rid == rid &&
      other.type == type &&
      other.status == status &&
      other.createdBy == createdBy &&
      _sameUsers(other.users, users) &&
      other.ended == ended &&
      other.discussionRid == discussionRid &&
      other.title == title &&
      other.providerName == providerName &&
      other.capabilities == capabilities;

  @override
  int get hashCode => Object.hash(id, status, ended, users.length);
}

bool _sameUsers(List<VideoConferenceUser> a, List<VideoConferenceUser> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// Wynik `video-conference.start`: rozmowa bezpośrednia ([calleeId]) dzwoni do drugiej
/// osoby, pozostałe od razu się otwierają.
@immutable
final class VideoConferenceStart {
  const VideoConferenceStart({
    required this.type,
    required this.callId,
    this.calleeId,
    this.providerName = '',
  });

  factory VideoConferenceStart.fromJson(Json json) => VideoConferenceStart(
    type: json['type'] is String ? json['type']! as String : '',
    callId: json['callId']! as String,
    calleeId: json['calleeId'] is String ? json['calleeId']! as String : null,
    providerName: json['providerName'] is String
        ? json['providerName']! as String
        : '',
  );

  final String type;
  final String callId;
  final String? calleeId;
  final String providerName;

  bool get isDirect => type == 'direct';
}

/// Akcje sygnałów rozmowy bezpośredniej (`<uid>/video-conference`): dzwoni klient
/// dzwoniącego, a serwer dokłada `join`, `end` i inne.
abstract final class VideoConferenceActions {
  static const call = 'call';
  static const canceled = 'canceled';
  static const accepted = 'accepted';
  static const rejected = 'rejected';
  static const confirmed = 'confirmed';
  static const join = 'join';
  static const end = 'end';
}
