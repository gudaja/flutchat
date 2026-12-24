import 'dart:io';

import 'package:flutchat/src/room/content/file_card.dart';
import 'package:flutchat/src/room/content/media_player.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import '../../helpers/media_fakes.dart';
import 'harness.dart';

/// Odtwarzacz w pamięci: zapisuje wywołania, stan ustawia test.
final class _FakePlayback implements MediaPlayback {
  _FakePlayback(this.log, {required this.isVideo});

  final List<String> log;
  final bool isVideo;
  final _status = ValueNotifier(const PlaybackStatus());
  Map<String, String>? headers;

  void set(PlaybackStatus status) => _status.value = status;

  @override
  ValueListenable<PlaybackStatus> get status => _status;

  @override
  Future<void> open(
    Uri url, {
    Map<String, String> headers = const {},
    bool play = true,
  }) async {
    this.headers = headers;
    log.add('open ${url.path}${play ? '' : ' (pierwsza klatka)'}');
    set(PlaybackStatus(playing: play, duration: const Duration(seconds: 90)));
  }

  @override
  Future<void> play() async {
    log.add('play');
    set(_status.value.copyWith(playing: true));
  }

  @override
  Future<void> pause() async {
    log.add('pause');
    set(_status.value.copyWith(playing: false));
  }

  @override
  Future<void> seek(Duration position) async {
    log.add('seek ${position.inSeconds}');
    set(_status.value.copyWith(position: position));
  }

  @override
  Future<void> setRate(double rate) async {
    log.add('rate $rate');
    set(_status.value.copyWith(rate: rate));
  }

  @override
  Widget video(BuildContext context) =>
      const SizedBox.expand(key: Key('obraz'));

  @override
  Future<void> dispose() async => log.add('dispose');
}

/// Chwytacz klatek w pamięci: dziennik ścieżek plików.
final class _Grabber implements VideoFrameGrabber {
  _Grabber(this.frame);

  VideoFrame? frame;
  final log = <String>[];

  @override
  Future<VideoFrame?> grab(Uri url, Map<String, String> headers) async {
    log.add(url.path);
    return frame;
  }
}

Attachment _audio(String name) => Attachment(
  type: 'file',
  title: name,
  titleLink: '/file-upload/A$name/$name',
  audioUrl: '/file-upload/A$name/$name',
  audioType: 'audio/ogg',
  size: 2048,
);

Attachment _video(String name) => Attachment(
  type: 'file',
  title: name,
  titleLink: '/file-upload/V$name/$name',
  videoUrl: '/file-upload/V$name/$name',
  videoType: 'video/mp4',
);

void main() {
  late ContentHarness h;
  late List<String> log;
  late List<_FakePlayback> players;

  setUp(() {
    h = ContentHarness();
    log = [];
    players = [];
    mediaPlaybackFactory = ({required video}) {
      final player = _FakePlayback(log, isVideo: video);
      players.add(player);
      return player;
    };
  });
  tearDown(() {
    mediaPlaybackFactory = null;
    h.close();
  });

  Finder play(String name) => find.bySemanticsLabel('Odtwórz $name');

  /// Plik [name] na serwerze testowym (z przekierowaniem do [redirectedTo]).
  void serve(String name, {Uri? redirectedTo}) => h.media.serve(
    Uri.parse('https://chat.example.com/file-upload/A$name/$name'),
    FakeMedia([1], contentType: 'audio/ogg', redirectedTo: redirectedTo),
  );

  testWidgets('bez odtwarzacza na platformie dźwięk to karta pliku', (
    tester,
  ) async {
    mediaPlaybackFactory = null;
    await h.pump(tester, message(attachments: [_audio('a.ogg')]));
    expect(find.byType(MessageMediaPlayer), findsNothing);
    expect(find.byType(FileCard), findsOneWidget);
  });

  testWidgets('plik pobiera się dopiero po Odtwórz, z ciasteczkiem sesji', (
    tester,
  ) async {
    serve('a.ogg');
    await h.pump(tester, message(attachments: [_audio('a.ogg')]));
    expect(find.byType(MessageMediaPlayer), findsOneWidget);
    expect(log, isEmpty);
    expect(h.media.requests, isEmpty);

    await tester.tap(play('a.ogg'));
    await tester.pump();
    expect(log, ['open /file-upload/Aa.ogg/a.ogg']);
    // Token w nagłówku, nie w adresie.
    expect(players.single.headers!['Cookie'], contains('rc_uid=uAnna'));
    expect(find.text('1:30'), findsOneWidget);
    expect(find.bySemanticsLabel('Wstrzymaj a.ogg'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Wstrzymaj a.ogg'));
    await tester.pump();
    await tester.tap(play('a.ogg'));
    await tester.pump();
    expect(log, ['open /file-upload/Aa.ogg/a.ogg', 'pause', 'play']);
  });

  testWidgets('KS-13: odtwarzacz dostaje adres pośrednika, bez ciasteczka', (
    tester,
  ) async {
    final relayed = <(Uri, Map<String, String>)>[];
    mediaSourceRelay = (url, headers) async {
      relayed.add((url, headers));
      return (
        Uri.parse('http://127.0.0.1:9/token/a.ogg'),
        const <String, String>{},
      );
    };
    addTearDown(() => mediaSourceRelay = null);
    serve('a.ogg');
    await h.pump(tester, message(attachments: [_audio('a.ogg')]));
    await tester.tap(play('a.ogg'));
    await tester.pump();

    expect(relayed.single.$1.path, '/file-upload/Aa.ogg/a.ogg');
    expect(relayed.single.$2['Cookie'], contains('rc_uid=uAnna'));
    expect(log, ['open /token/a.ogg']);
    expect(players.single.headers, isEmpty);
  });

  testWidgets(
    'pośrednik odtwarzacza nie wstał: komunikat i „Spróbuj ponownie”, '
    'nigdy adres serwera w odtwarzaczu',
    (tester) async {
      var fail = true;
      mediaSourceRelay = (url, headers) async {
        if (fail) throw const SocketException('brak gniazda');
        return (
          Uri.parse('http://127.0.0.1:9/token/a.ogg'),
          const <String, String>{},
        );
      };
      addTearDown(() => mediaSourceRelay = null);
      serve('a.ogg');
      await h.pump(tester, message(attachments: [_audio('a.ogg')]));
      await tester.tap(play('a.ogg'));
      await tester.pumpAndSettle();

      expect(log.where((entry) => entry.startsWith('open')), isEmpty);
      expect(log, ['dispose']);
      expect(find.textContaining('lokalnego pośrednika'), findsOneWidget);
      final retry = find.widgetWithText(RcButton, 'Spróbuj ponownie');
      expect(retry, findsOneWidget);

      fail = false;
      await tester.tap(retry);
      await tester.pumpAndSettle();
      expect(log.last, 'open /token/a.ogg');
      expect(find.textContaining('lokalnego pośrednika'), findsNothing);
      expect(retry, findsNothing);
    },
  );

  testWidgets('KS-13: odtwarzacz znika razem z wiadomością: adres pośrednika '
      'zwolniony', (tester) async {
    final local = Uri.parse('http://127.0.0.1:9/token/a.ogg');
    final released = <Uri>[];
    mediaSourceRelay = (url, headers) async =>
        (local, const <String, String>{});
    mediaSourceRelease = released.add;
    addTearDown(() {
      mediaSourceRelay = null;
      mediaSourceRelease = null;
    });
    serve('a.ogg');
    await h.pump(tester, message(attachments: [_audio('a.ogg')]));
    await tester.tap(play('a.ogg'));
    await tester.pump();
    expect(released, isEmpty);

    await tester.pumpWidget(const SizedBox());
    expect(released, [local]);
    expect(log.last, 'dispose');
  });

  testWidgets('przekierowanie do obcego hosta: odtwarzacz bez ciasteczka', (
    tester,
  ) async {
    // Odtwarzacz sam idzie za przekierowaniem i wysyła nagłówki do każdego hosta, więc
    // dostaje od razu adres celu, a ciasteczko tylko, gdy cel jest serwerem.
    final s3 = Uri.parse('https://s3.obcy.pl/bucket/a.ogg?sig=1');
    serve('a.ogg', redirectedTo: s3);
    await h.pump(tester, message(attachments: [_audio('a.ogg')]));
    await tester.tap(play('a.ogg'));
    await tester.pump();
    expect(log, ['open /bucket/a.ogg']);
    expect(players.single.headers, isEmpty);
  });

  testWidgets('sprawdzenie adresu nie pobiera całego pliku', (tester) async {
    // Strumień dio po anulowaniu subskrypcji czyta dalej, więc połączenie zamyka dopiero
    // przerwanie żądania.
    serve('a.ogg');
    await h.pump(tester, message(attachments: [_audio('a.ogg')]));
    await tester.tap(play('a.ogg'));
    await tester.pump();
    expect(log, ['open /file-upload/Aa.ogg/a.ogg']);
    expect(h.media.cancels.single?.isCancelled, isTrue);
  });

  testWidgets('plik niedostępny: odtwarzacz bez ciasteczka', (tester) async {
    await h.pump(tester, message(attachments: [_audio('a.ogg')]));
    await tester.tap(play('a.ogg'));
    await tester.pump();
    expect(players.single.headers, isEmpty);
  });

  testWidgets('naraz gra jeden: drugi wstrzymuje pierwszy', (tester) async {
    await h.pump(
      tester,
      message(attachments: [_audio('a.ogg'), _audio('b.ogg')]),
    );
    await tester.tap(play('a.ogg'));
    await tester.pump();
    await tester.tap(play('b.ogg'));
    await tester.pump();
    expect(log, [
      'open /file-upload/Aa.ogg/a.ogg',
      'pause',
      'open /file-upload/Ab.ogg/b.ogg',
    ]);
    expect(play('a.ogg'), findsOneWidget);
  });

  testWidgets('prędkość w kółko, przewijanie paskiem i klawiaturą', (
    tester,
  ) async {
    await h.pump(tester, message(attachments: [_audio('a.ogg')]));
    await tester.tap(play('a.ogg'));
    await tester.pump();

    await tester.tap(find.bySemanticsLabel('Prędkość odtwarzania: 1x'));
    await tester.pump();
    expect(log.last, 'rate 1.25');
    expect(find.text('1,25x'), findsOneWidget);
    players.single.set(players.single.status.value.copyWith(rate: 2));
    await tester.pump();
    await tester.tap(find.text('2x'));
    expect(log.last, 'rate 0.5');

    await tester.tap(find.byType(Slider));
    await tester.pump();
    expect(log.last, 'seek 45');
    expect(find.text('0:45'), findsOneWidget);

    // Tab do suwaka: strzałka przesuwa pozycję.
    bool sliderFocused() {
      final focused = FocusManager.instance.primaryFocus?.context;
      return focused != null &&
          find
              .ancestor(
                of: find.byElementPredicate((e) => e == focused),
                matching: find.byType(Slider),
              )
              .evaluate()
              .isNotEmpty;
    }

    for (var i = 0; i < 8 && !sliderFocused(); i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
    }
    expect(sliderFocused(), isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(log.last, startsWith('seek '));
    expect(log.last, isNot('seek 45'));
  });

  testWidgets('błąd odtwarzania: komunikat zamiast sterowania', (tester) async {
    await h.pump(tester, message(attachments: [_audio('a.ogg')]));
    await tester.tap(play('a.ogg'));
    await tester.pump();
    players.single.set(const PlaybackStatus(failed: true));
    await tester.pump();
    expect(find.text('Nie udało się odtworzyć pliku.'), findsOneWidget);
    expect(find.byType(Slider), findsNothing);
  });

  testWidgets('wideo: zaślepka do Odtwórz, potem obraz odtwarzacza', (
    tester,
  ) async {
    await h.pump(tester, message(attachments: [_video('f.mp4')]));
    expect(find.byKey(const Key('obraz')), findsNothing);
    expect(log, isEmpty);
    await tester.tap(play('f.mp4'));
    await tester.pump();
    expect(players.single.isVideo, isTrue);
    expect(find.byKey(const Key('obraz')), findsOneWidget);
  });

  testWidgets('wideo pokazuje pierwszą klatkę, gdy kafelek stoi na ekranie', (
    tester,
  ) async {
    await h.pump(tester, message(attachments: [_video('f.mp4')]));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    expect(log, ['open /file-upload/Vf.mp4/f.mp4 (pierwsza klatka)']);
    expect(find.byKey(const Key('obraz')), findsOneWidget);
    expect(play('f.mp4'), findsOneWidget);

    await tester.tap(play('f.mp4'));
    await tester.pump();
    expect(log.last, 'play');
    expect(find.bySemanticsLabel('Wstrzymaj f.mp4'), findsOneWidget);
  });

  testWidgets('wideo na pełnym ekranie: klawisze i powrót', (tester) async {
    await h.pump(tester, message(attachments: [_video('f.mp4')]));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();

    await tester.tap(find.bySemanticsLabel('Pełny ekran'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Zamknij pełny ekran'), findsOneWidget);
    // Ten sam odtwarzacz: obraz w wiadomości i na pełnym ekranie.
    expect(players, hasLength(1));

    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(log.last, 'play');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(log.last, 'seek 5');
    await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
    await tester.pump();
    expect(log.last, 'pause');

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Zamknij pełny ekran'), findsNothing);
    // Po kliknięciu myszą fokus wraca na przycisk, a nie na inną wiadomość osi.
    expect(
      FocusManager.instance.primaryFocus?.context
          ?.findAncestorWidgetOfExactType<RcIconButton>()
          ?.semanticLabel,
      'Pełny ekran',
    );
  });

  testWidgets('klawisze w odtwarzaczu: K, strzałki, F', (tester) async {
    await h.pump(tester, message(attachments: [_video('f.mp4')]));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    for (var i = 0; i < 8; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      if (FocusManager.instance.primaryFocus?.context
              ?.findAncestorWidgetOfExactType<RcIconButton>()
              ?.semanticLabel ==
          'Odtwórz f.mp4') {
        break;
      }
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
    await tester.pump();
    expect(log.last, 'play');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(log.last, 'seek 5');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();
    expect(log.last, 'seek 0');
    await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Zamknij pełny ekran'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Zamknij pełny ekran'), findsNothing);
    // Fokus wraca tam, gdzie był przed pełnym ekranem.
    expect(
      FocusManager.instance.primaryFocus?.context
          ?.findAncestorWidgetOfExactType<RcIconButton>()
          ?.semanticLabel,
      'Wstrzymaj f.mp4',
    );
  });

  for (final (scale, width) in [(1.0, 320.0), (1.5, 320.0), (2.0, 320.0)]) {
    testWidgets('skala $scale, szerokość $width: bez przepełnień', (
      tester,
    ) async {
      await h.pump(
        tester,
        message(
          attachments: [_audio('dlugi-plik-dzwiekowy.ogg'), _video('f.mp4')],
        ),
        width: width,
        textScale: scale,
        theme: RcThemes.light(metrics: RcMetrics.touch()),
      );
      await tester.tap(play('dlugi-plik-dzwiekowy.ogg'));
      await tester.pump();
      expect(tester.takeException(), isNull);
    });
  }

  group('f39: podgląd z klatki', () {
    late _Grabber grabber;

    setUp(() {
      grabber = _Grabber(
        VideoFrame(
          image: solidPng(16, 9, const Color(0xFF0000FF)),
          duration: const Duration(minutes: 1, seconds: 30),
        ),
      );
      videoFrameGrabber = grabber;
    });
    tearDown(() => videoFrameGrabber = null);

    Finder still() => find.descendant(
      of: find.byType(MessageMediaPlayer),
      matching: find.byType(Image),
    );

    testWidgets('kafelek pokazuje klatkę i długość, bez odtwarzacza', (
      tester,
    ) async {
      await h.pump(tester, message(attachments: [_video('f.mp4')]));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      expect(grabber.log, ['/file-upload/Vf.mp4/f.mp4']);
      expect(still(), findsOneWidget);
      expect(find.text('1:30'), findsOneWidget);
      expect(players, isEmpty);
      expect(log, isEmpty);

      await tester.tap(play('f.mp4'));
      await tester.pump();
      expect(log, ['open /file-upload/Vf.mp4/f.mp4']);
      expect(find.byKey(const Key('obraz')), findsOneWidget);
      expect(still(), findsNothing);
    });

    testWidgets('najwyżej jeden odtwarzacz wideo: następny zwalnia poprzedni', (
      tester,
    ) async {
      await h.pump(
        tester,
        message(attachments: [_video('a.mp4'), _video('b.mp4')]),
      );
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      expect(still(), findsNWidgets(2));

      await tester.tap(play('a.mp4'));
      await tester.pump();
      await tester.tap(play('b.mp4'));
      await tester.pump();
      expect(log, [
        'open /file-upload/Va.mp4/a.mp4',
        'dispose',
        'open /file-upload/Vb.mp4/b.mp4',
      ]);
      // Pierwszy kafelek wrócił do klatki.
      expect(still(), findsOneWidget);
      expect(find.byKey(const Key('obraz')), findsOneWidget);
      expect(play('a.mp4'), findsOneWidget);
    });

    testWidgets('kafelek, który zniknął przed swoją kolejką, nie robi klatki', (
      tester,
    ) async {
      await h.pump(tester, message(attachments: [_video('f.mp4')]));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
      expect(grabber.log, isEmpty);
    });

    testWidgets('bez klatki (kodek, sieć): spokojna zaślepka, nie błąd', (
      tester,
    ) async {
      grabber.frame = null;
      await h.pump(tester, message(attachments: [_video('f.mp4')]));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      expect(grabber.log, hasLength(1));
      expect(still(), findsNothing);
      expect(find.byIcon(RcIcons.video), findsOneWidget);
      expect(find.text('Nie udało się odtworzyć pliku.'), findsNothing);
      expect(play('f.mp4'), findsOneWidget);
    });

    testWidgets('ponowne wejście do pokoju: klatka od razu, bez chwytacza', (
      tester,
    ) async {
      await h.pump(tester, message(attachments: [_video('f.mp4')]));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox());

      await h.pump(tester, message(attachments: [_video('f.mp4')]));
      expect(still(), findsOneWidget);
      expect(grabber.log, hasLength(1));
    });

    testWidgets('pełny ekran z klatki otwiera odtwarzacz zatrzymany', (
      tester,
    ) async {
      await h.pump(tester, message(attachments: [_video('f.mp4')]));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Pełny ekran'));
      await tester.pumpAndSettle();
      expect(log, ['open /file-upload/Vf.mp4/f.mp4 (pierwsza klatka)']);
      expect(find.bySemanticsLabel('Zamknij pełny ekran'), findsOneWidget);
    });

    testWidgets('przewinięcie i prędkość pod klatką trafiają do odtwarzacza', (
      tester,
    ) async {
      await h.pump(tester, message(attachments: [_video('f.mp4')]));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      await tester.tap(find.text('1x'));
      await tester.pump();
      expect(find.text('1,25x'), findsOneWidget);
      expect(players, isEmpty);

      await tester.tap(find.byType(Slider));
      await tester.pumpAndSettle();
      expect(log, [
        'open /file-upload/Vf.mp4/f.mp4 (pierwsza klatka)',
        'rate 1.25',
        'seek 45',
      ]);
    });

    testWidgets('dźwięk bez zmian: własny odtwarzacz, bez klatek', (
      tester,
    ) async {
      await h.pump(tester, message(attachments: [_audio('a.ogg')]));
      await tester.pump(const Duration(seconds: 1));
      expect(grabber.log, isEmpty);
      await tester.tap(play('a.ogg'));
      await tester.pump();
      expect(log, ['open /file-upload/Aa.ogg/a.ogg']);
    });
  });

  test('czas i kolejne prędkości', () {
    expect(playbackTimeText(const Duration(seconds: 65)), '1:05');
    expect(playbackTimeText(const Duration(hours: 1, seconds: 5)), '1:00:05');
    expect(nextPlaybackRate(1), 1.25);
    expect(nextPlaybackRate(2), 0.5);
  });
}
