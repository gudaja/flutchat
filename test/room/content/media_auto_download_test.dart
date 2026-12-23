import 'dart:async';

import 'package:flutchat/src/media/server_image.dart';
import 'package:flutchat/src/room/content/image_attachment.dart';
import 'package:flutchat/src/room/content/media_player.dart';
import 'package:flutchat/src/room/content/playback.dart';
import 'package:flutchat/src/settings/media_auto_download.dart';
import 'package:flutchat/src/settings/media_auto_download_scope.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../../helpers/media_fakes.dart';
import 'harness.dart';

final _server = Uri.parse('https://chat.example.com');

/// Odtwarzacz, który tylko zapisuje otwarcia.
final class _Playback implements MediaPlayback {
  _Playback(this.log);

  final List<String> log;
  final _status = ValueNotifier(const PlaybackStatus());

  @override
  ValueListenable<PlaybackStatus> get status => _status;

  @override
  Future<void> open(
    Uri url, {
    Map<String, String> headers = const {},
    bool play = true,
  }) async {
    log.add(play ? 'odtwarzanie' : 'pierwsza klatka');
    _status.value = PlaybackStatus(playing: play);
  }

  @override
  Future<void> play() async => log.add('play');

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

/// Obrazy w wiadomościach według ustawienia pobierania (MED-11).
void main() {
  late ContentHarness h;

  setUp(() {
    h = ContentHarness();
    h.media.serve(
      _server.resolve('/file-upload/F1/zdjecie.png'),
      FakeMedia(tinyPng),
    );
  });
  tearDown(() => h.close());

  const never = MediaAutoDownloadSettings(mode: MediaAutoDownloadMode.never);
  final preview = fixtureMessage('att-image').attachments.single.imagePreview;
  final image = message(
    attachments: [imageAttachment(preview: preview, size: 1536)],
  );

  /// Części [message] w zakresie z ustawieniem [settings] i siecią [network].
  Widget scoped(
    Message message, {
    MediaAutoDownloadSettings settings = never,
    Stream<MediaNetwork>? network,
  }) => app(
    MediaAutoDownloadScope(
      settings: settings,
      network: network,
      child: Scaffold(body: SingleChildScrollView(child: h.parts(message))),
    ),
  );

  Iterable<ResizeImage> thumbs(WidgetTester tester) => tester
      .widgetList<Image>(find.byType(Image))
      .map((i) => i.image)
      .whereType<ResizeImage>();

  Future<void> pumpScoped(WidgetTester tester, Widget widget) async {
    tester.view
      ..physicalSize = const Size(600, 800)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(widget);
    await tester.pumpAndSettle();
  }

  testWidgets('„nigdy”: rozmyty podgląd z rozmiarem, dotknięcie wczytuje', (
    tester,
  ) async {
    await pumpScoped(tester, scoped(image));

    expect(thumbs(tester), isEmpty);
    expect(find.byType(ImageFiltered), findsOneWidget);
    expect(find.text('1,5 KB'), findsWidgets);
    expect(
      find.bySemanticsLabel(RegExp(r'Wczytaj obraz \(1,5 KB\)')),
      findsOneWidget,
    );
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    expect(h.media.requests, isEmpty);

    await tester.tap(find.byType(AttachmentImageBox));
    await tester.pump();
    await loadImages(tester);

    final server = thumbs(tester).single.imageProvider as ServerImage;
    expect(server.url.path, '/file-upload/F1/zdjecie.png');
    expect(h.media.requests.map((u) => u.path), [
      '/file-upload/F1/zdjecie.png',
    ]);
    expect(find.bySemanticsLabel(RegExp('Wczytaj obraz')), findsNothing);
  });

  testWidgets('dotknięty obraz zostaje odblokowany po zniknięciu z ekranu', (
    tester,
  ) async {
    final shown = ValueNotifier<Message?>(image);
    addTearDown(shown.dispose);
    await pumpScoped(
      tester,
      app(
        MediaAutoDownloadScope(
          settings: never,
          child: Scaffold(
            body: ValueListenableBuilder(
              valueListenable: shown,
              builder: (context, message, _) => message == null
                  ? const SizedBox.shrink()
                  : SingleChildScrollView(child: h.parts(message)),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byType(AttachmentImageBox));
    await tester.pump();
    expect(thumbs(tester), hasLength(1));

    shown.value = null;
    await tester.pump();
    // Bez obrazu w pamięci: liczy się samo odblokowanie.
    PaintingBinding.instance.imageCache
      ..clear()
      ..clearLiveImages();
    shown.value = image;
    await tester.pump();

    expect(thumbs(tester), hasLength(1));
  });

  testWidgets('obraz już w pamięci pokazuje się od razu', (tester) async {
    await pumpScoped(
      tester,
      scoped(image, settings: const MediaAutoDownloadSettings()),
    );
    await loadImages(tester);
    expect(thumbs(tester), hasLength(1));

    await pumpScoped(tester, const SizedBox.shrink());
    await pumpScoped(tester, scoped(image));

    expect(thumbs(tester), hasLength(1));
    expect(find.bySemanticsLabel(RegExp('Wczytaj obraz')), findsNothing);
  });

  testWidgets('„tylko Wi‑Fi”: czeka w sieci komórkowej, wczytuje po zmianie', (
    tester,
  ) async {
    final network = StreamController<MediaNetwork>();
    addTearDown(network.close);
    final shown = ValueNotifier<Message?>(null);
    addTearDown(shown.dispose);
    await pumpScoped(
      tester,
      app(
        MediaAutoDownloadScope(
          settings: const MediaAutoDownloadSettings(
            mode: MediaAutoDownloadMode.unmetered,
          ),
          network: network.stream,
          child: Scaffold(
            body: ValueListenableBuilder(
              valueListenable: shown,
              builder: (context, message, _) => message == null
                  ? const SizedBox.shrink()
                  : SingleChildScrollView(child: h.parts(message)),
            ),
          ),
        ),
      ),
    );
    network.add(MediaNetwork.metered);
    await tester.pumpAndSettle();
    shown.value = image;
    await tester.pumpAndSettle();
    expect(thumbs(tester), isEmpty);
    expect(find.byType(ImageFiltered), findsOneWidget);

    network.add(MediaNetwork.unmetered);
    await tester.pumpAndSettle();
    expect(thumbs(tester), hasLength(1));
  });

  testWidgets('limit rozmiaru pliku', (tester) async {
    await pumpScoped(
      tester,
      scoped(image, settings: const MediaAutoDownloadSettings(maxBytes: 1024)),
    );
    expect(thumbs(tester), isEmpty);

    await pumpScoped(
      tester,
      scoped(image, settings: const MediaAutoDownloadSettings(maxBytes: 2048)),
    );
    expect(thumbs(tester), hasLength(1));
  });

  testWidgets('preferencja konta autoImageLoad działa także bez zakresu', (
    tester,
  ) async {
    await h.account.preferences.updatePreferences({
      PreferenceKeys.autoImageLoad: false,
    });

    await h.pump(tester, image);

    expect(thumbs(tester), isEmpty);
    expect(find.byType(ImageFiltered), findsOneWidget);
  });

  testWidgets('obraz z integracji też czeka; bez rozmiaru sam napis', (
    tester,
  ) async {
    final integration = message(
      attachments: [
        const Attachment(
          title: 'Wykres',
          imageUrl: '/file-upload/F1/zdjecie.png',
        ),
      ],
    );
    await pumpScoped(tester, scoped(integration));

    expect(thumbs(tester), isEmpty);
    expect(find.text('Wczytaj obraz'), findsOneWidget);

    await tester.tap(find.byType(AttachmentImageBox));
    await tester.pump();
    expect(thumbs(tester), hasLength(1));
  });

  group('pierwsza klatka filmu', () {
    late List<String> log;
    setUp(() {
      log = [];
      mediaPlaybackFactory = ({required video}) => _Playback(log);
    });
    tearDown(() => mediaPlaybackFactory = null);

    final film = message(
      attachments: [
        const Attachment(
          type: 'file',
          title: 'f.mp4',
          titleLink: '/file-upload/V1/f.mp4',
          videoUrl: '/file-upload/V1/f.mp4',
          videoType: 'video/mp4',
          size: 50 << 20,
        ),
      ],
    );

    testWidgets(
      'bez zgody czeka na „Odtwórz”, potem wczytuje po zmianie sieci',
      (tester) async {
        final network = StreamController<MediaNetwork>();
        addTearDown(network.close);
        await pumpScoped(
          tester,
          scoped(
            film,
            settings: const MediaAutoDownloadSettings(
              mode: MediaAutoDownloadMode.unmetered,
            ),
            network: network.stream,
          ),
        );
        network.add(MediaNetwork.metered);
        await tester.pumpAndSettle();
        await tester.pump(const Duration(seconds: 1));
        expect(log, isEmpty);

        network.add(MediaNetwork.unmetered);
        await tester.pumpAndSettle();
        await tester.pump(const Duration(seconds: 1));
        expect(log, ['pierwsza klatka']);
      },
    );

    testWidgets('limit rozmiaru: „Odtwórz” otwiera film od razu', (
      tester,
    ) async {
      await pumpScoped(
        tester,
        scoped(
          film,
          settings: const MediaAutoDownloadSettings(maxBytes: 20 << 20),
        ),
      );
      await tester.pump(const Duration(seconds: 1));
      expect(log, isEmpty);

      await tester.tap(find.bySemanticsLabel('Odtwórz f.mp4'));
      await tester.pump();
      expect(log, ['odtwarzanie']);
    });
  });
}
