import 'dart:js_interop';

import 'package:flutchat/src/notifications/app_activity.dart';

@JS('Audio')
extension type _Audio._(JSObject _) implements JSObject {
  external factory _Audio(String src);

  external set volume(double value);
  external JSPromise<JSAny?> play();
}

/// W przeglądarce dźwięk Rocket.Chat z serwera (`/sounds/<id>.mp3`), jak w kliencie web.
NotificationSoundPlayer createSoundPlayer(Uri serverUrl) =>
    ServerSoundPlayer(serverUrl);

class ServerSoundPlayer implements NotificationSoundPlayer {
  ServerSoundPlayer(this._serverUrl);

  final Uri _serverUrl;

  @override
  void play(String sound, double volume) {
    final base = _serverUrl.path.endsWith('/')
        ? _serverUrl.path
        : '${_serverUrl.path}/';
    final url = _serverUrl.replace(
      path: '${base}sounds/${Uri.encodeComponent(sound)}.mp3',
    );
    final audio = _Audio(url.toString())..volume = volume.clamp(0, 1);
    // Przeglądarka może odmówić odtworzenia przed pierwszym gestem użytkownika.
    audio.play().toDart.ignore();
  }
}
