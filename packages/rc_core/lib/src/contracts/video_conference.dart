import 'package:rc_core/src/contracts/rest_api.dart';
import 'package:rc_core/src/errors.dart';
import 'package:rc_core/src/models/video_conference.dart';

/// Rozmowy wideo przez aplikację-dostawcę (`video-conference.*`).
///
/// Osobny kontrakt obok [RcRestApi]: implementuje go `DioRestApi`.
abstract interface class RcVideoConferenceApi {
  /// `video-conference.capabilities`; null, gdy `video-conference.providers` mówi, że serwer
  /// nie ma dostawcy. Dostawca wyłączony albo nieskonfigurowany: 400 ([RcApiException]).
  Future<VideoConferenceCapabilities?> videoConferenceCapabilities();

  /// `video-conference.start` z `allowRinging`.
  Future<VideoConferenceStart> startVideoConference(
    String roomId, {
    String? title,
  });

  /// `video-conference.join`: adres rozmowy u dostawcy.
  Future<Uri> joinVideoConference(String callId, {bool? mic, bool? cam});

  /// `video-conference.cancel`.
  Future<void> cancelVideoConference(String callId);

  /// `video-conference.info`.
  Future<VideoConference> videoConferenceInfo(String callId);
}

/// Sygnały rozmowy bezpośredniej między klientami (metoda `stream-notify-user` ze zdarzeniem
/// `<uid>/video-conference`). Implementuje go `DdpRealtime`.
abstract interface class RcVideoConferenceSignals {
  /// Wysyła [action] do [toUserId]; bez połączenia nic nie robi.
  Future<void> sendVideoConferenceSignal(
    String toUserId,
    String action, {
    required String callId,
    required String uid,
    required String rid,
  });
}
