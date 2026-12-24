import 'package:rc_core/rc_core.dart';

import '../helpers/fakes.dart';

/// Klient REST serwera z dostawcą rozmów: [info] to odpowiedzi
/// `video-conference.info` po id rozmowy, [joins] zapisuje wejścia z urządzeniami.
class FakeCallsApi extends MockRestApi
    implements RcAppsApi, RcVideoConferenceApi {
  final info = <String, VideoConference>{};
  final joins = <(String, bool?, bool?)>[];

  /// Rozmowy, o które pytano (`video-conference.info`).
  final infoCalls = <String>[];

  @override
  Future<List<AppActionButton>> appActionButtons() async => const [];

  @override
  Future<AppTranslations> appTranslations() async => const {};

  @override
  Future<Map<String, String>> roleIdsByName() async => const {};

  @override
  Future<VideoConferenceCapabilities> videoConferenceCapabilities() async =>
      const VideoConferenceCapabilities(mic: true, cam: true);

  @override
  Future<VideoConferenceStart> startVideoConference(
    String roomId, {
    String? title,
  }) => throw UnimplementedError();

  @override
  Future<Uri> joinVideoConference(String callId, {bool? mic, bool? cam}) async {
    joins.add((callId, mic, cam));
    return Uri.parse('https://meet.example/$callId');
  }

  @override
  Future<void> cancelVideoConference(String callId) async {}

  @override
  Future<VideoConference> videoConferenceInfo(String callId) async {
    infoCalls.add(callId);
    return info[callId] ??
        (throw const RcApiException('invalid-call', statusCode: 400));
  }
}

/// Wiadomość rozmowy wideo w postaci z serwera (`blocks` z `video_conf`).
Message videoConfMessage(Message base, String callId) => base.copyWith(
  text: '',
  blocks: [
    {
      'type': 'video_conf',
      'blockId': callId,
      'callId': callId,
      'appId': 'videoconf-core',
    },
  ],
);

/// Rozmowa w pokoju `r1` założona przez [by]; [users] to ci, którzy dołączyli.
VideoConference call(
  String id, {
  String type = 'videoconference',
  VideoConferenceStatus status = VideoConferenceStatus.started,
  List<String> users = const [],
  bool ended = false,
  String by = 'uBob456',
}) => VideoConference(
  id: id,
  rid: 'r1',
  type: type,
  status: status,
  createdBy: VideoConferenceUser(id: by),
  users: [
    for (final name in users)
      VideoConferenceUser(id: 'u-$name', username: name),
  ],
  ended: ended,
);
