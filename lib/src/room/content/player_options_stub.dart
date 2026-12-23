import 'package:media_kit/media_kit.dart';

/// W przeglądarce odtwarza element `<video>`; opcji mpv nie ma.
Future<void> configurePlayer(Player player) async {}

/// W przeglądarce film na pełnym ekranie wypełnia kartę; okna nie zmieniamy.
void setWindowFullScreen({required bool fullScreen}) {}
