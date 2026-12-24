import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutchat/src/e2ee/e2ee_files.dart';
import 'package:flutchat/src/e2ee/screens/e2ee_temp_io.dart';
import 'package:flutchat/src/room/content/media_player.dart';
import 'package:flutchat/src/room/content/shared_playback.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_e2ee/rc_e2ee.dart';
import 'package:rc_ui/rc_ui.dart';

import '../../helpers/media_fakes.dart';
import 'harness.dart';

/// Wspólny odtwarzacz wideo z dziennikiem (jak w aplikacji: zatrzymanie i ponowne otwarcie).
final class _Reusable implements ReusablePlayback {
  _Reusable(this.log);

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
    log.add('open ${url.pathSegments.last}');
    _status.value = PlaybackStatus(
      playing: play,
      duration: const Duration(seconds: 90),
      rate: _status.value.rate,
    );
  }

  @override
  Future<void> play() async {
    log.add('play');
    _status.value = _status.value.copyWith(playing: true);
  }

  @override
  Future<void> pause() async {
    log.add('pause');
    _status.value = _status.value.copyWith(playing: false);
  }

  @override
  Future<void> seek(Duration position) async {
    log.add('seek ${position.inSeconds}');
    _status.value = _status.value.copyWith(position: position);
  }

  @override
  Future<void> setRate(double rate) async {
    log.add('rate $rate');
    _status.value = _status.value.copyWith(rate: rate);
  }

  @override
  Future<void> stop() async {
    log.add('stop');
    _status.value = PlaybackStatus(rate: _status.value.rate);
  }

  @override
  Widget video(BuildContext context) => const SizedBox.expand();

  @override
  Future<void> dispose() async => log.add('dispose');
}

/// Chwytacz klatek z dziennikiem nazw plików i bramką.
final class _Grabber implements VideoFrameGrabber {
  final log = <String>[];
  Completer<void>? gate;
  VideoFrame? result;

  @override
  Future<VideoFrame?> grab(Uri url, Map<String, String> headers) async {
    log.add(url.pathSegments.last);
    await gate?.future;
    return result ??
        VideoFrame(
          image: solidPng(16, 9, const Color(0xFF0000FF)),
          duration: const Duration(seconds: 90),
        );
  }
}

/// SHA-256 napisu „abc” (wektor testowy FIPS 180-2).
const _abcSha256 =
    'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad';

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

Attachment _video(String name) => Attachment(
  type: 'file',
  title: name,
  titleLink: '/file-upload/V$name/$name',
  videoUrl: '/file-upload/V$name/$name',
  videoType: 'video/mp4',
);

Attachment _secretVideo(String name) => Attachment(
  type: 'file',
  title: name,
  titleLink: '/file-upload/S$name/$name',
  videoUrl: '/file-upload/S$name/$name',
  videoType: 'video/mp4',
  hashes: const {'sha256': _abcSha256},
  encryption: _encryption,
);

/// Katalogi z odszyfrowanymi plikami tego procesu.
Set<String> _decryptedDirs() => {
  for (final entry in Directory.systemTemp.listSync())
    if (entry is Directory &&
        entry.uri.pathSegments
            .lastWhere((s) => s.isNotEmpty)
            .startsWith('$e2eTempPrefix$pid-'))
      entry.path,
};

Future<void> _settleIo(WidgetTester tester, bool Function() done) async {
  for (var i = 0; i < 100 && !done(); i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump();
  }
}

void main() {
  late ContentHarness h;
  late List<String> log;
  late _Grabber grabber;

  setUp(() {
    h = ContentHarness();
    log = [];
    grabber = _Grabber();
    videoFrameGrabber = grabber;
    mediaPlaybackFactory = sharedVideoFactory(
      ({required video}) => _Reusable(log),
      stills: true,
    );
  });
  tearDown(() {
    mediaPlaybackFactory = null;
    videoFrameGrabber = null;
    mediaSourceRelay = null;
    mediaSourceRelease = null;
    h.close();
  });

  Finder play(String name) => find.bySemanticsLabel('Odtwórz $name');

  /// Kafelki znikają, a wspólny odtwarzacz zwalnia się po minucie bez widoku.
  Future<void> finish(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(minutes: 2));
  }

  Future<void> serveSecret(WidgetTester tester, List<String> names) async {
    final secret = (await attachmentSecret(
      Attachment(encryption: _encryption),
    ))!;
    final encrypted = (await tester.runAsync(
      () => decryptFileBytes(utf8.encode('abc'), secret),
    ))!;
    for (final name in names) {
      h.media.serve(
        Uri.parse('https://chat.example.com/file-upload/S$name/$name'),
        FakeMedia(encrypted, contentType: 'video/mp4'),
      );
    }
  }

  testWidgets('kafelek odebrany w trakcie odszyfrowania nie zostawia '
      'jawnego pliku', (tester) async {
    await serveSecret(tester, ['a.mp4', 'b.mp4']);
    final before = _decryptedDirs();
    await h.pump(
      tester,
      message(attachments: [_secretVideo('a.mp4'), _secretVideo('b.mp4')]),
    );
    final gate = h.media.gate = Completer<void>();
    await tester.tap(play('a.mp4'));
    await tester.pump();
    await tester.tap(play('b.mp4'));
    await tester.pump();
    h.media.gate = null;
    gate.complete();
    await _settleIo(tester, () => log.contains('open b.mp4'));
    // a.mp4 już nie gra: jego plik nie może zostać.
    await _settleIo(
      tester,
      () => _decryptedDirs().difference(before).length <= 1,
    );
    expect(_decryptedDirs().difference(before), hasLength(1));

    await tester.tap(play('a.mp4'));
    await _settleIo(tester, () => log.contains('open a.mp4'));
    await tester.pumpWidget(const SizedBox());
    await _settleIo(tester, () => _decryptedDirs().difference(before).isEmpty);
    expect(_decryptedDirs().difference(before), isEmpty);
    await finish(tester);
  });

  testWidgets('kafelek odebrany w trakcie pytania pośrednika zwalnia adres', (
    tester,
  ) async {
    final registered = <Uri>[];
    final released = <Uri>[];
    final gates = <String, Completer<void>>{};
    var n = 0;
    mediaSourceRelay = (url, headers) async {
      final name = url.pathSegments.last;
      final local = Uri.parse('http://127.0.0.1:9/t${n++}/$name');
      registered.add(local);
      await gates[name]?.future;
      return (local, const <String, String>{});
    };
    mediaSourceRelease = released.add;
    await h.pump(
      tester,
      message(attachments: [_video('a.mp4'), _video('b.mp4')]),
    );
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    final slow = gates['a.mp4'] = Completer<void>();
    await tester.tap(play('a.mp4'));
    await tester.pump();
    await tester.tap(play('b.mp4'));
    await tester.pump();
    gates.remove('a.mp4');
    slow.complete();
    await tester.pump();
    await tester.tap(play('a.mp4'));
    await tester.pump();
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    expect(registered.where((u) => !released.contains(u)), isEmpty);
    expect(log.where((e) => e.startsWith('open')), [
      'open b.mp4',
      'open a.mp4',
    ]);
    await finish(tester);
  });

  testWidgets('film szyfrowany po wyjściu: plik znika od razu, gdy chwytacz '
      'robi klatkę innego filmu', (tester) async {
    await serveSecret(tester, ['s.mp4']);
    final before = _decryptedDirs();
    await h.pump(
      tester,
      message(attachments: [_secretVideo('s.mp4'), _video('u.mp4')]),
    );
    final slow = grabber.gate = Completer<void>();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    expect(grabber.log, ['u.mp4']);
    await tester.tap(play('s.mp4'));
    await _settleIo(tester, () => log.contains('open s.mp4'));
    expect(_decryptedDirs().difference(before), hasLength(1));

    await tester.pumpWidget(const SizedBox());
    await _settleIo(tester, () => _decryptedDirs().difference(before).isEmpty);
    final left = _decryptedDirs().difference(before);
    grabber.gate = null;
    slow.complete();
    await _settleIo(tester, () => false);
    expect(left, isEmpty, reason: 'jawny plik po wyjściu z pokoju');
    expect(grabber.log, ['u.mp4']);
    await finish(tester);
  });

  testWidgets('film szyfrowany po wyjściu: klatka z pliku, gdy chwytacz '
      'jest wolny', (tester) async {
    await serveSecret(tester, ['s.mp4']);
    final before = _decryptedDirs();
    await h.pump(tester, message(attachments: [_secretVideo('s.mp4')]));
    await tester.tap(play('s.mp4'));
    await _settleIo(tester, () => log.contains('open s.mp4'));
    await tester.pumpWidget(const SizedBox());
    await _settleIo(tester, () => _decryptedDirs().difference(before).isEmpty);
    expect(_decryptedDirs().difference(before), isEmpty);
    // Odszyfrowany plik odtwarzacza.
    expect(grabber.log, ['media']);
    await finish(tester);
  });

  testWidgets('cofnięta zgoda na pobieranie zatrzymuje prośby o klatkę w '
      'kolejce', (tester) async {
    Widget tile(String name, {required bool allowed}) => MessageMediaPlayer(
      key: ValueKey(name),
      media: h.account.media,
      link: '/file-upload/V$name/$name',
      title: name,
      video: true,
      firstFrame: allowed,
    );
    Future<void> show({required bool allowed}) => tester.pumpWidget(
      app(
        Scaffold(
          body: SingleChildScrollView(
            child: Column(
              children: [
                tile('a.mp4', allowed: allowed),
                tile('b.mp4', allowed: allowed),
              ],
            ),
          ),
        ),
      ),
    );
    final slow = grabber.gate = Completer<void>();
    await show(allowed: true);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    expect(grabber.log, ['a.mp4']);
    // Sieć komórkowa.
    await show(allowed: false);
    grabber.gate = null;
    slow.complete();
    await tester.pump(const Duration(seconds: 1));
    expect(grabber.log, ['a.mp4']);

    // Zgoda wraca: klatka b.mp4 powstaje.
    await show(allowed: true);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    expect(grabber.log, ['a.mp4', 'b.mp4']);
    await finish(tester);
  });

  testWidgets('film odebrany przez inny wraca w tym samym miejscu i z tą samą '
      'prędkością', (tester) async {
    await h.pump(
      tester,
      message(attachments: [_video('a.mp4'), _video('b.mp4')]),
    );
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    await tester.tap(play('a.mp4'));
    await tester.pump();
    await tester.tap(find.bySemanticsLabel('Prędkość odtwarzania: 1x').first);
    await tester.pump();
    await tester.tap(find.byType(Slider).first);
    await tester.pump();
    expect(log.sublist(log.length - 2), ['rate 1.25', 'seek 45']);

    await tester.tap(play('b.mp4'));
    await tester.pump();
    // Pod klatką miejsce i prędkość, w których film stanął.
    expect(find.text('0:45'), findsOneWidget);
    expect(find.text('1,25x'), findsOneWidget);

    await tester.tap(play('a.mp4'));
    await tester.pump();
    final reopened = log.sublist(log.lastIndexOf('open a.mp4'));
    expect(reopened, containsAll(<String>['rate 1.25', 'seek 45']));
    await finish(tester);
  });

  Finder still() => find.descendant(
    of: find.byType(MessageMediaPlayer),
    matching: find.byType(Image),
  );

  testWidgets(
    'bez obrazu klatki (np. libmpv bez filtrów): zaślepka z długością '
    'i prędkością',
    (tester) async {
      grabber.result = VideoFrame(
        image: Uint8List(0),
        duration: const Duration(minutes: 1, seconds: 30),
      );
      await h.pump(tester, message(attachments: [_video('a.mp4')]));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      expect(still(), findsNothing);
      expect(find.byIcon(RcIcons.video), findsOneWidget);
      expect(find.text('1:30'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Prędkość odtwarzania: 1x'));
      await tester.pump();
      expect(find.text('1,25x'), findsOneWidget);
      await finish(tester);
    },
  );

  testWidgets('film krótszy niż sekunda: długość 0:01, nie 0:00', (
    tester,
  ) async {
    grabber.result = VideoFrame(
      image: solidPng(16, 9, const Color(0xFF0000FF)),
      duration: const Duration(milliseconds: 320),
    );
    await h.pump(tester, message(attachments: [_video('a.mp4')]));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(find.text('0:01'), findsOneWidget);
    expect(find.text('0:00'), findsOneWidget);
    await finish(tester);
  });

  testWidgets('brak sieci: klatka nie jest robiona ani pamiętana jako '
      'niemożliwa', (tester) async {
    final url = Uri.parse('https://chat.example.com/file-upload/Va.mp4/a.mp4');
    h.media.serve(url, const RcNetworkException('brak sieci'));
    await h.pump(tester, message(attachments: [_video('a.mp4')]));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(grabber.log, isEmpty);

    // Sieć wróciła: przy następnym pokazaniu kafelka klatka powstaje.
    h.media.serve(url, FakeMedia([1], contentType: 'video/mp4'));
    await tester.pumpWidget(const SizedBox());
    await h.pump(tester, message(attachments: [_video('a.mp4')]));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(grabber.log, ['a.mp4']);
    expect(still(), findsOneWidget);
    await finish(tester);
  });
}
