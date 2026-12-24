@Tags(['golden'])
library;

import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutchat/src/room/content/media_player.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import '../../helpers/media_fakes.dart';
import '../../login/golden_frames.dart';
import 'harness.dart';

final _server = Uri.parse('https://chat.example.com');

/// Okno zapisu, które od razu zapisuje w „pobranych”.
class _Picker extends FilePickerPlatform {
  @override
  bool get supportsSaveFileFromStream => true;

  @override
  Future<Uri?> saveFileFromStream({
    required String fileName,
    required Stream<Uint8List> data,
    required String mimeType,
    String? dialogTitle,
    String? initialDirectory,
    void Function(FilePickerStatus)? onFileSaving,
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async {
    await data.drain<void>();
    return Uri.file('/pobrane/$fileName');
  }
}

/// Chwytacz z klatką filmu w kolorze [color] (16:9, wypełnia podgląd).
final class _Grabber implements VideoFrameGrabber {
  _Grabber(this.color);

  final Color color;

  @override
  Future<VideoFrame?> grab(Uri url, Map<String, String> headers) async =>
      VideoFrame(
        image: solidPng(16, 9, color),
        duration: const Duration(minutes: 1, seconds: 30),
      );
}

/// Odtwarzacz z obrazem w kolorze, bez dekodowania.
final class _Playback implements MediaPlayback {
  final _status = ValueNotifier(const PlaybackStatus());

  @override
  ValueListenable<PlaybackStatus> get status => _status;

  @override
  Future<void> open(
    Uri url, {
    Map<String, String> headers = const {},
    bool play = true,
  }) async => _status.value = PlaybackStatus(
    playing: play,
    position: const Duration(seconds: 12),
    duration: const Duration(minutes: 1, seconds: 30),
  );

  @override
  Future<void> play() async {}

  @override
  Future<void> pause() async {}

  @override
  Future<void> seek(Duration position) async {}

  @override
  Future<void> setRate(double rate) async {}

  @override
  Widget video(BuildContext context) =>
      ColoredBox(color: RcColors.of(context).primary.background);

  @override
  Future<void> dispose() async {}
}

Attachment _file(String name) => Attachment(
  type: 'file',
  title: name,
  titleLink: '/file-upload/P/$name',
  size: 14,
  format: name.split('.').last,
);

/// Pobrane pliki (zwykły i program), SVG bez podglądu i wideo z pierwszą klatką.
List<Message> _messages() => [
  message(
    id: 'svg',
    text: 'Rysunek',
    attachments: [imageAttachment(name: 'rysunek.svg', width: 160, height: 90)],
  ),
  message(id: 'txt', attachments: [_file('notatka.txt')]),
  message(id: 'exe', attachments: [_file('instalator.exe')]),
  message(
    id: 'mp4',
    attachments: [
      const Attachment(
        type: 'file',
        title: 'film.mp4',
        titleLink: '/file-upload/V/film.mp4',
        videoUrl: '/file-upload/V/film.mp4',
        videoType: 'video/mp4',
      ),
    ],
  ),
];

Widget _screen(ContentHarness h) => Builder(
  // Suwak odtwarzacza potrzebuje `Material`, jak na ekranie pokoju.
  builder: (context) => Material(
    color: RcColors.of(context).surfaceRoom,
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 16,
        children: [for (final m in _messages()) h.parts(m)],
      ),
    ),
  ),
);

void main() {
  setUpAll(loadGoldenFonts);
  setUp(() {
    FilePickerPlatform.instance = _Picker();
    mediaPlaybackFactory = ({required video}) => _Playback();
  });
  tearDown(() {
    mediaPlaybackFactory = null;
    videoFrameGrabber = null;
  });

  void serve(ContentHarness h) {
    h.media.serve(
      _server.resolve('/file-upload/F1/rysunek.svg'),
      FakeMedia(
        utf8.encode(
          '<svg xmlns="http://www.w3.org/2000/svg"><script>x()</script></svg>',
        ),
        contentType: 'image/svg+xml',
      ),
    );
    for (final path in ['P/notatka.txt', 'P/instalator.exe', 'V/film.mp4']) {
      h.media.serve(
        _server.resolve('/file-upload/$path'),
        FakeMedia(List.filled(14, 65)),
      );
    }
  }

  for (final id in goldenThemeIds) {
    for (final profile in RcInputProfile.values) {
      testWidgets('pliki, SVG i wideo: $id, ${profile.name}', (tester) async {
        // Folder pliku ma tylko komputer.
        if (profile == RcInputProfile.desktop) {
          debugDefaultTargetPlatformOverride = TargetPlatform.linux;
        }
        final h = ContentHarness();
        addTearDown(h.close);
        serve(h);
        final theme = RcThemes.byId(
          id,
          metrics: RcMetrics.forProfile(profile),
        )!;
        // Podgląd filmu to klatka z chwytacza (f39), w kolorze dawnej atrapy odtwarzacza.
        videoFrameGrabber = _Grabber(theme.colors.primary.background);
        await expectGoldenFrames(
          tester,
          theme: theme,
          screens: [_screen(h)],
          file: 'goldens/pliki/${id}_${profile.name}.png',
          prepare: () async {
            await loadImages(tester);
            for (final button in find.bySemanticsLabel('Pobierz').evaluate()) {
              await tester.tap(find.byElementPredicate((e) => e == button));
            }
            await tester.pump(const Duration(milliseconds: 300));
            await tester.pumpAndSettle();
            await loadImages(tester);
          },
        );
        debugDefaultTargetPlatformOverride = null;
      });

      testWidgets('wideo na pełnym ekranie: $id, ${profile.name}', (
        tester,
      ) async {
        final h = ContentHarness();
        addTearDown(h.close);
        final theme = RcThemes.byId(
          id,
          metrics: RcMetrics.forProfile(profile),
        )!;
        videoFrameGrabber = _Grabber(theme.colors.primary.background);
        final frame = goldenFrame(profile);
        await h.pump(
          tester,
          _messages().last,
          width: frame.width,
          height: frame.height,
          theme: theme,
        );
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pumpAndSettle();
        await tester.tap(find.bySemanticsLabel('Pełny ekran'));
        await tester.pumpAndSettle();

        await expectLater(
          find.byType(Navigator).first,
          matchesGoldenFile('goldens/pelny_ekran/${id}_${profile.name}.png'),
        );
      });
    }
  }
}
