import 'dart:convert';
import 'dart:io';

import 'package:flutchat/src/e2ee/e2ee_files.dart';
import 'package:flutchat/src/room/content/media_player.dart';
import 'package:flutchat/src/room/content/video_frames.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_e2ee/rc_e2ee.dart';
import 'package:rc_rest/rc_rest.dart' show ServerMediaUrls;

import '../../helpers/media_fakes.dart';
import 'harness.dart';

/// SHA-256 napisu „abc” (wektor testowy FIPS 180-2).
const _abcSha256 =
    'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad';

final _file = Uri.parse('https://chat.example.com/file-upload/V1/skrot');

final _encryption = <String, Object?>{
  'key': {
    'kty': 'oct',
    'k': base64Url
        .encode(List.generate(32, (i) => i * 7 % 256))
        .replaceAll('=', ''),
    'alg': 'A256CTR',
    'ext': true,
    'key_ops': ['encrypt', 'decrypt'],
  },
  'iv': base64.encode(List.generate(16, (i) => 255 - i)),
};

const _video = Attachment(
  type: 'file',
  title: 'tajny.mp4',
  titleLink: '/file-upload/V1/skrot',
  videoUrl: '/file-upload/V1/skrot',
  videoType: 'video/mp4',
  hashes: {'sha256': _abcSha256},
);

final class _Playback implements MediaPlayback {
  final opened = <Uri>[];
  final _status = ValueNotifier(const PlaybackStatus());

  @override
  ValueListenable<PlaybackStatus> get status => _status;

  @override
  Future<void> open(
    Uri url, {
    Map<String, String> headers = const {},
    bool play = true,
  }) async {
    opened.add(url);
    _status.value = const PlaybackStatus(playing: true);
  }

  @override
  Future<void> play() async {}

  @override
  Future<void> pause() async {}

  @override
  Future<void> seek(Duration position) async {}

  @override
  Future<void> setRate(double rate) async {}

  @override
  Widget video(BuildContext context) => const SizedBox.expand();

  @override
  Future<void> dispose() async {}
}

/// Chwytacz, który czyta plik (jak mpv): zapisuje adres i treść.
final class _Grabber implements VideoFrameGrabber {
  final seen = <(Uri, String)>[];

  @override
  Future<VideoFrame?> grab(Uri url, Map<String, String> headers) async {
    seen.add((url, await File.fromUri(url).readAsString()));
    return VideoFrame(
      image: solidPng(16, 9, const Color(0xFF00FF00)),
      duration: const Duration(seconds: 4),
    );
  }
}

Future<void> _settleIo(WidgetTester tester, bool Function() done) async {
  for (var i = 0; i < 100 && !done(); i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump();
  }
}

void main() {
  testWidgets(
    'f39: film szyfrowany: bez klatki z sieci, klatka z odszyfrowanego pliku '
    'po odtworzeniu, tylko w pamięci',
    (tester) async {
      final h = ContentHarness();
      addTearDown(h.close);
      final player = _Playback();
      final grabber = _Grabber();
      mediaPlaybackFactory = ({required video}) => player;
      videoFrameGrabber = grabber;
      addTearDown(() {
        mediaPlaybackFactory = null;
        videoFrameGrabber = null;
      });
      final secret = (await attachmentSecret(
        Attachment(encryption: _encryption),
      ))!;
      h.media.serve(
        _file,
        FakeMedia(
          (await tester.runAsync(
            () => decryptFileBytes(utf8.encode('abc'), secret),
          ))!,
          contentType: 'video/mp4',
        ),
      );
      final video = _video.copyWith(encryption: _encryption);
      await h.pump(tester, message(attachments: [video]));
      await tester.pump(const Duration(seconds: 1));
      // Klatka wymagałaby pobrania i odszyfrowania całego filmu.
      expect(grabber.seen, isEmpty);

      await tester.tap(find.bySemanticsLabel('Odtwórz tajny.mp4'));
      await _settleIo(tester, () => player.opened.isNotEmpty);
      final decrypted = File.fromUri(player.opened.single);

      // Wyjście z pokoju: klatka z odszyfrowanego pliku, potem plik znika.
      await tester.pumpWidget(const SizedBox());
      await _settleIo(tester, () => !decrypted.existsSync());
      expect(decrypted.existsSync(), isFalse);
      expect(grabber.seen.single.$1.scheme, 'file');
      expect(grabber.seen.single.$2, 'abc');

      final key = 'video-frame:${ServerMediaUrls.cacheKey(_file)}';
      expect(await h.account.media.cache.read(key), isNull);
      expect(
        VideoFrames.of(h.account.media).peek(ServerMediaUrls.cacheKey(_file)),
        isNotNull,
      );

      // Ponowne wejście: klatka z pamięci.
      await h.pump(tester, message(attachments: [video]));
      expect(
        find.descendant(
          of: find.byType(MessageMediaPlayer),
          matching: find.byType(Image),
        ),
        findsOneWidget,
      );
    },
  );
}
