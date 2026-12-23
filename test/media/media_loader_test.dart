import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutchat/src/media/account_media.dart';
import 'package:flutchat/src/media/download.dart';
import 'package:flutchat/src/media/media_cache.dart';
import 'package:flutchat/src/media/media_loader.dart';
import 'package:flutchat/src/media/server_image.dart';
import 'package:flutchat/src/media/svg_raster.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_rest/rc_rest.dart';

import '../helpers/fakes.dart';
import '../helpers/media_fakes.dart';

void main() {
  final urls = ServerMediaUrls(testServerUrl);
  late FakeMediaClient client;
  late MemoryMediaCache cache;
  late MediaLoader loader;

  setUp(() {
    client = FakeMediaClient();
    cache = MemoryMediaCache();
    loader = MediaLoader(
      accountKey: 'anna@https://chat.example.com',
      client: client,
      cache: cache,
      maxBytes: 1000,
    );
  });

  group('MediaLoader', () {
    test(
      'awatar bez zdjęcia (SVG z inicjałem) to AvatarPhotoMissing, zapamiętany',
      () async {
        final avatar = urls.userAvatar('carol', devicePixels: 64);
        client.serve(avatar, FakeMedia.svg());
        for (var i = 0; i < 2; i++) {
          await expectLater(
            loader.load(avatar, kind: ServerImageKind.avatar),
            throwsA(isA<AvatarPhotoMissing>()),
          );
        }
        expect(client.requests, hasLength(1));
      },
    );

    test('zdjęcie z pamięci po pierwszym pobraniu, klucz bez tokenu', () async {
      final avatar = urls.userAvatar('anna', etag: 'E1');
      client.serve(avatar, FakeMedia(tinyPng));
      final first = await loader.load(avatar, kind: ServerImageKind.avatar);
      final second = await loader.load(avatar, kind: ServerImageKind.avatar);
      expect(first.bytes, tinyPng);
      expect(second.bytes, tinyPng);
      expect(client.requests, hasLength(1));
      expect(
        (await cache.read(ServerMediaUrls.cacheKey(avatar)))!.bytes,
        tinyPng,
      );
      // Nowy etag to nowy klucz: pobranie od nowa.
      final changed = urls.userAvatar('anna', etag: 'E2');
      client.serve(changed, FakeMedia(tinyPng));
      await loader.load(changed, kind: ServerImageKind.avatar);
      expect(client.requests, hasLength(2));
    });

    test('SVG załącznika to nie brak zdjęcia', () async {
      final url = urls.file('/file-upload/F/a.svg')!;
      client.serve(url, FakeMedia.svg());
      final media = await loader.load(url);
      expect(media.isSvg, isTrue);
    });

    test('błędy nie są zapamiętywane', () async {
      final url = urls.file('/file-upload/F/a.png')!;
      client.serve(url, const RcForbiddenException('GET: HTTP 403'));
      await expectLater(loader.load(url), throwsA(isA<RcForbiddenException>()));
      client.serve(url, FakeMedia(tinyPng));
      expect((await loader.load(url)).bytes, tinyPng);
      expect(client.requests, hasLength(2));
    });

    test('jednoczesne żądania dzielą jedno pobranie', () async {
      final url = urls.file('/file-upload/F/a.png')!;
      client
        ..serve(url, FakeMedia(tinyPng))
        ..gate = Completer<void>();
      final loads = [loader.load(url), loader.load(url), loader.load(url)];
      await Future<void>.delayed(Duration.zero);
      client.gate!.complete();
      final results = await Future.wait(loads);
      expect(results.map((r) => r.bytes), everyElement(tinyPng));
      expect(client.requests, hasLength(1));
    });

    test('za duży obraz i postęp', () async {
      final big = urls.file('/file-upload/F/big.png')!;
      client.serve(big, FakeMedia(Uint8List(1001)));
      await expectLater(loader.load(big), throwsA(isA<MediaTooLarge>()));
      final ok = urls.file('/file-upload/F/ok.png')!;
      client
        ..chunkSize = 100
        ..serve(ok, FakeMedia(Uint8List(300)));
      final progress = <int>[];
      await loader.load(
        ok,
        onProgress: (received, total) {
          progress.add(received);
          expect(total, 300);
        },
      );
      expect(progress, [100, 200, 300]);
    });
  });

  group('MediaLoader: przerwanie, ważność, za duży plik', () {
    test('za duży: treść nie jest doczytywana, tylko porzucana', () async {
      final url = urls.file('/file-upload/F/ogromny.gif')!;
      var cancelled = false;
      var listened = false;
      final body = StreamController<List<int>>(
        onListen: () => listened = true,
        onCancel: () => cancelled = true,
      );
      final big = _StreamClient(
        (_) => MediaResponse(body: body.stream, length: 300 * 1024 * 1024),
      );
      final loader = MediaLoader(
        accountKey: 'a',
        client: big,
        cache: cache,
        maxBytes: 1000,
      );
      await expectLater(loader.load(url), throwsA(isA<MediaTooLarge>()));
      await Future<void>.delayed(Duration.zero);
      expect(listened, isTrue);
      // `drain` słuchałby do końca (300 MB) bez przerwania.
      expect(cancelled, isTrue);
    });

    test('close przerywa trwające pobranie i nic nie zapisuje', () async {
      final url = urls.file('/file-upload/F/a.png')!;
      client
        ..serve(url, FakeMedia(tinyPng))
        ..gate = Completer<void>();
      final loading = loader.load(url);
      final withCancel = loader.load(url, cancel: RcCancelToken());
      await Future<void>.delayed(Duration.zero);
      loader.close();
      client.gate!.complete();
      await expectLater(loading, throwsA(isA<RcCancelledException>()));
      await expectLater(withCancel, throwsA(isA<RcCancelledException>()));
      expect(await cache.read(ServerMediaUrls.cacheKey(url)), isNull);
      await expectLater(loader.load(url), throwsA(isA<RcCancelledException>()));
    });

    test('awatar bez etag jest pobierany od nowa po czasie ważności', () async {
      var now = DateTime(2026, 12, 23, 12);
      final loader = MediaLoader(
        accountKey: 'a',
        client: client,
        cache: cache,
        now: () => now,
      );
      final noEtag = urls.userAvatar('bob', devicePixels: 64);
      final withEtag = urls.userAvatar('bob', devicePixels: 64, etag: 'E1');
      client
        ..serve(noEtag, FakeMedia.svg())
        ..serve(withEtag, FakeMedia(tinyPng));
      await expectLater(
        loader.load(noEtag, kind: ServerImageKind.avatar),
        throwsA(isA<AvatarPhotoMissing>()),
      );
      await loader.load(withEtag, kind: ServerImageKind.avatar);
      expect(client.requests, hasLength(2));

      // W czasie ważności z pamięci.
      now = now.add(const Duration(minutes: 30));
      await expectLater(
        loader.load(noEtag, kind: ServerImageKind.avatar),
        throwsA(isA<AvatarPhotoMissing>()),
      );
      expect(client.requests, hasLength(2));

      // Po czasie ważności od nowa: B ustawił zdjęcie.
      now = now.add(const Duration(hours: 1));
      client.serve(noEtag, FakeMedia(tinyPng));
      expect(
        (await loader.load(noEtag, kind: ServerImageKind.avatar)).bytes,
        tinyPng,
      );
      // Adres z etag i załącznik się nie zmieniają.
      await loader.load(withEtag, kind: ServerImageKind.avatar);
      expect(client.requests, hasLength(3));

      // Bez sieci zostaje starsza wersja.
      now = now.add(const Duration(hours: 2));
      client.serve(noEtag, const RcNetworkException('brak sieci'));
      expect(
        (await loader.load(noEtag, kind: ServerImageKind.avatar)).bytes,
        tinyPng,
      );
      expect(client.requests, hasLength(4));
    });
  });

  group('ServerImage', () {
    test('równość: konto i adres bez tokenu', () {
      final other = MediaLoader(
        accountKey: 'bob@https://chat.example.com',
        client: client,
        cache: cache,
      );
      final url = urls.userAvatar('anna');
      final withToken = url.replace(
        queryParameters: {'rc_uid': 'u', 'rc_token': 't'},
      );
      expect(ServerImage(loader, url), ServerImage(loader, withToken));
      expect(ServerImage(loader, url), isNot(ServerImage(other, url)));
      expect(
        ServerImage(loader, url, kind: ServerImageKind.avatar),
        isNot(ServerImage(loader, url)),
      );
      expect(
        ServerImage(loader, withToken).toString(),
        isNot(contains('rc_token')),
      );
    });

    testWidgets('błąd nie zostaje w pamięci obrazów Fluttera', (tester) async {
      final url = urls.file('/file-upload/F/a.png')!;
      client.serve(url, const RcNetworkException('brak sieci'));
      Future<Object?> resolve() async {
        final done = Completer<Object?>();
        ServerImage(loader, url)
            .resolve(ImageConfiguration.empty)
            .addListener(
              ImageStreamListener(
                (image, _) => done.complete(image),
                onError: (error, _) => done.complete(error),
              ),
            );
        return done.future;
      }

      await tester.runAsync(() async {
        expect(await resolve(), isA<RcNetworkException>());
        await Future<void>.delayed(const Duration(milliseconds: 10));
        expect(
          PaintingBinding.instance.imageCache.containsKey(
            ServerImage(loader, url),
          ),
          isFalse,
        );
        // Sieć wróciła: ten sam klucz pobiera od nowa.
        client.serve(url, FakeMedia(tinyPng));
        expect(await resolve(), isA<ImageInfo>());
      });
      expect(client.requests, hasLength(2));
    });

    testWidgets('zdjęcie się rysuje, brak zdjęcia daje errorBuilder', (
      tester,
    ) async {
      final photo = urls.userAvatar('anna');
      final none = urls.userAvatar('carol');
      client
        ..serve(photo, FakeMedia(tinyPng))
        ..serve(none, FakeMedia.svg());
      final errors = <Object>[];
      Widget image(Uri url, Key key) => Image(
        key: key,
        image: ServerImage(loader, url, kind: ServerImageKind.avatar),
        errorBuilder: (context, error, stack) {
          errors.add(error);
          return const Text('inicjał');
        },
      );
      await tester.runAsync(() async {
        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: Column(
              children: [
                image(photo, const Key('zdjęcie')),
                image(none, const Key('brak')),
              ],
            ),
          ),
        );
        for (var i = 0; i < 50 && errors.isEmpty; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pump();
      expect(errors.single, isA<AvatarPhotoMissing>());
      expect(find.text('inicjał'), findsOneWidget);
      final painted = tester.widget<RawImage>(
        find.descendant(
          of: find.byKey(const Key('zdjęcie')),
          matching: find.byType(RawImage),
        ),
      );
      expect(painted.image, isNotNull);
    });
  });

  group('SVG', () {
    Uint8List svg(String body) => utf8.encode(
      '<svg xmlns="http://www.w3.org/2000/svg" '
      'xmlns:xlink="http://www.w3.org/1999/xlink" width="40" height="20">'
      '$body</svg>',
    );

    test('bezpieczne przechodzi, niebezpieczne i za duże nie', () {
      expect(
        () => safeSvgText(
          svg(
            '<defs><linearGradient id="g"/></defs> '
            '<rect width="40" height="20" fill="url(#g)"/><use href="#g"/> '
            '<image href="data:image/png;base64,AAAA"/>',
          ),
        ),
        returnsNormally,
      );
      for (final body in [
        '<script>alert(1)</script>',
        '<image href="https://example.com/a.png"/>',
        '<image xlink:href="file:///etc/passwd"/>',
        '<image href="data:image/svg+xml;base64,AAAA"/>',
        '<rect style="fill: url(https://example.com/x)"/>',
        '<foreignObject><p>html</p></foreignObject>',
        '<a href="javascript:alert(1)"><rect/></a>',
      ]) {
        expect(
          () => safeSvgText(svg(body)),
          throwsA(isA<UnsupportedImageFormat>()),
          reason: body,
        );
      }
      expect(
        () => safeSvgText(
          utf8.encode(
            '<?xml version="1.0"?><!DOCTYPE svg [<!ENTITY x "x">]><svg/>',
          ),
        ),
        throwsA(isA<UnsupportedImageFormat>()),
      );
      expect(
        () => safeSvgText(svg('<!--${'x' * maxSvgBytes}-->')),
        throwsA(isA<UnsupportedImageFormat>()),
      );
    });

    test('rozpoznane po treści, gdy serwer podał typ tekstowy', () {
      expect(LoadedMedia(svg(''), contentType: 'text/plain').isSvg, isTrue);
      expect(
        LoadedMedia(utf8.encode('\uFEFF <?xml version="1.0"?>\n<svg/>')).isSvg,
        isTrue,
      );
      expect(LoadedMedia(svg(''), contentType: 'image/png').isSvg, isFalse);
      expect(LoadedMedia(tinyPng, contentType: 'text/plain').isSvg, isFalse);
    });

    testWidgets('bezpieczne rysuje się jako obraz, niebezpieczne daje błąd', (
      tester,
    ) async {
      final good = urls.file('/file-upload/F/a.svg')!;
      final bad = urls.file('/file-upload/F/b.svg')!;
      client
        ..serve(
          good,
          FakeMedia(
            svg('<rect width="40" height="20"/>'),
            contentType: 'text/plain',
          ),
        )
        ..serve(
          bad,
          FakeMedia(
            svg('<script>alert(1)</script>'),
            contentType: 'image/svg+xml',
          ),
        );
      Future<Object?> resolve(Uri url) {
        final done = Completer<Object?>();
        ServerImage(loader, url)
            .resolve(ImageConfiguration.empty)
            .addListener(
              ImageStreamListener(
                (image, _) => done.complete(image),
                onError: (error, _) => done.complete(error),
              ),
            );
        return done.future;
      }

      await tester.runAsync(() async {
        final image = await resolve(good);
        expect(image, isA<ImageInfo>());
        // Proporcje z SVG, a rozmiar dość duży na podgląd.
        final info = image! as ImageInfo;
        expect(info.image.width, 2 * info.image.height);
        expect(info.image.width, greaterThanOrEqualTo(512));
        expect(await resolve(bad), isA<UnsupportedImageFormat>());
      });
    });
  });

  group('AccountMedia', () {
    test(
      'obrazy z adresów serwera bez tokenu i czyszczenie po wylogowaniu',
      () async {
        final media = AccountMedia(
          session: testSession(),
          api: FakeUploadApi(),
          settings: () => const ServerSettings({}),
          client: client,
          cache: cache,
        );
        final avatar = media.userAvatar(
          'anna',
          size: 32,
          devicePixelRatio: 2,
          etag: 'E',
        ) as ServerImage;
        expect(
          avatar.url.toString(),
          'https://chat.example.com/avatar/anna?size=64&etag=E',
        );
        expect(avatar.kind, ServerImageKind.avatar);
        final room =
            media.roomAvatar('R', size: 40, devicePixelRatio: 1) as ServerImage;
        expect(room.url.path, '/avatar/room/R');
        final attachment =
            media.attachmentImage('/file-upload/F/a.png')! as ServerImage;
        expect(attachment.url.path, '/file-upload/F/a.png');
        expect(media.attachmentImage('javascript:x'), isNull);
        final emoji = media.customEmoji(
          const CustomEmoji(id: 'E', name: 'kot', extension: 'gif'),
        ) as ServerImage;
        expect(emoji.url.path, '/emoji-custom/kot.gif');
        for (final image in [avatar, room, attachment, emoji]) {
          expect(image.url.toString(), isNot(contains('tajny-token')));
        }
        await cache.write('k', CachedMedia(tinyPng));
        await media.wipe();
        expect(await cache.read('k'), isNull);
      },
    );
  });

  group('pobieranie', () {
    final url = urls.file('/file-upload/F/raport.pdf')!;

    test('do strumienia z postępem i nazwą z serwera', () async {
      client
        ..chunkSize = 4
        ..serve(
          url,
          FakeMedia(
            utf8.encode('0123456789'),
            contentType: 'application/pdf',
            fileName: 'raport.pdf',
          ),
        );
      final sink = StreamController<List<int>>();
      final received = sink.stream.expand((c) => c).toList();
      final progress = <DownloadProgress>[];
      final result = await downloadTo(
        client,
        url,
        sink,
        onProgress: progress.add,
      );
      await sink.close();
      expect(utf8.decode(await received), '0123456789');
      expect(result.bytes, 10);
      expect(result.fileName, 'raport.pdf');
      expect(progress.map((p) => p.received), [4, 8, 10]);
      expect(progress.last.total, 10);
    });

    test('do pliku: gotowy dopiero po całości, przerwanie i błąd nie zostawiają plików', () async {
      final dir = await Directory.systemTemp.createTemp('flutchat_download');
      addTearDown(() => dir.delete(recursive: true));
      final path = '${dir.path}/raport.pdf';
      client
        ..chunkSize = 3
        ..serve(
          url,
          FakeMedia(utf8.encode('zawartość'), contentType: 'application/pdf'),
        );
      final result = await downloadToFile(client, url, path);
      expect(utf8.decode(File(path).readAsBytesSync()), 'zawartość');
      expect(result.bytes, utf8.encode('zawartość').length);
      expect(File('$path.part').existsSync(), isFalse);

      final cancel = RcCancelToken();
      final second = '${dir.path}/drugi.pdf';
      await expectLater(
        downloadToFile(
          client,
          url,
          second,
          cancel: cancel,
          onProgress: (_) => cancel.cancel(),
        ),
        throwsA(isA<RcCancelledException>()),
      );
      expect(File(second).existsSync(), isFalse);
      expect(File('$second.part').existsSync(), isFalse);

      client.serve(url, const RcForbiddenException('HTTP 403'));
      await expectLater(
        downloadToFile(client, url, second),
        throwsA(isA<RcForbiddenException>()),
      );

      // Zła ścieżka: błąd od razu (a nie nieobsłużony błąd w strefie i czekanie bez końca),
      // także gdy treść przychodzi z sieci po chwili.
      var cancelled = false;
      final slow = StreamController<List<int>>(
        onCancel: () => cancelled = true,
      );
      Timer(const Duration(milliseconds: 50), () => slow.add([1, 2, 3]));
      await expectLater(
        downloadToFile(
          _StreamClient((_) => MediaResponse(body: slow.stream)),
          url,
          '${dir.path}/brak/katalogu/plik.pdf',
        ).timeout(const Duration(seconds: 5)),
        throwsA(isA<FileSystemException>()),
      );
      expect(cancelled, isTrue);
      expect(dir.listSync().map((e) => e.uri.pathSegments.last), [
        'raport.pdf',
      ]);
    });
  });
}

/// Klient z odpowiedzią budowaną przez test (np. strumień kontrolowany przez test).
final class _StreamClient implements RcMediaClient {
  _StreamClient(this.respond);

  final MediaResponse Function(Uri url) respond;

  @override
  bool isTrusted(Uri url) => true;

  @override
  Future<MediaResponse> open(Uri url, {RcCancelToken? cancel}) async =>
      respond(url);
}
