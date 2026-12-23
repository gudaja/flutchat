import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_rest/rc_rest.dart';
import 'package:test/test.dart';

import 'support/fake_adapter.dart';
import 'support/fake_clock.dart';

const _token = 'TOKEN-tajny-123';
const _uid = 'uid42';

Session _session(String base) => Session(
  baseUrl: Uri.parse(base),
  userId: _uid,
  authToken: _token,
  me: const Me(id: _uid, username: 'anna'),
);

/// Atrapa adaptera dla plików: odpowiedzi binarne, przekierowania, przerwanie.
class _MediaAdapter implements HttpClientAdapter {
  _MediaAdapter(this.handler);

  final FutureOr<ResponseBody> Function(RequestOptions options) handler;
  final requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    final response = handler(options);
    if (cancelFuture == null) return response;
    return Future.any([
      Future.value(response),
      cancelFuture.then<ResponseBody>(
        (_) => throw DioException.requestCancelled(
          requestOptions: options,
          reason: 'test',
        ),
      ),
    ]);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _bytes(
  List<int> bytes, {
  int status = 200,
  String type = 'image/png',
  Map<String, List<String>> headers = const {},
}) => ResponseBody(
  Stream.value(Uint8List.fromList(bytes)),
  status,
  headers: {
    Headers.contentTypeHeader: [type],
    Headers.contentLengthHeader: ['${bytes.length}'],
    ...headers,
  },
);

ResponseBody _redirect(String location, {int status = 302}) => ResponseBody(
  const Stream.empty(),
  status,
  headers: {
    'location': [location],
  },
);

String? _cookie(RequestOptions options) => options.headers['cookie'] as String?;

void main() {
  group('ServerMediaUrls', () {
    final urls = ServerMediaUrls(Uri.parse('https://firma.pl/chat'));

    test('awatar użytkownika: bez format=png i bez tokenu, rozmiar w górę', () {
      final uri = urls.userAvatar('anna.nowak', devicePixels: 80, etag: 'E1');
      expect(
        uri.toString(),
        'https://firma.pl/chat/avatar/anna.nowak?size=96&etag=E1',
      );
      expect(uri.queryParameters, isNot(contains('format')));
      expect(urls.userAvatar('a b/c').path, '/chat/avatar/a%20b%2Fc');
      expect(
        urls.userAvatar('x', devicePixels: 5000).queryParameters['size'],
        '512',
      );
      expect(urls.userAvatar('x').hasQuery, isFalse);
    });

    test('awatar pokoju', () {
      expect(
        urls.roomAvatar('RID', devicePixels: 32).toString(),
        'https://firma.pl/chat/avatar/room/RID?size=32',
      );
    });

    test('plik względny w podkatalogu, bez dublowania podkatalogu', () {
      expect(
        urls.file('/file-upload/F1/duzy%20%C5%BC.png').toString(),
        'https://firma.pl/chat/file-upload/F1/duzy%20%C5%BC.png',
      );
      expect(
        urls.file('/chat/file-upload/F1/a.png').toString(),
        'https://firma.pl/chat/file-upload/F1/a.png',
      );
      expect(
        urls.file('/file-upload/F1/a.png?download').toString(),
        'https://firma.pl/chat/file-upload/F1/a.png?download',
      );
    });

    test(
      'pełny adres zostaje, inne schematy i adresy bez schematu odpadają',
      () {
        expect(
          urls.file('https://obcy.pl/x.png#f').toString(),
          'https://obcy.pl/x.png',
        );
        expect(urls.file('javascript:alert(1)'), isNull);
        expect(urls.file('//evil.example.com/a.png'), isNull);
        expect(urls.file(''), isNull);
      },
    );

    test('CDN: plik przez CDN z podkatalogiem, host CDN zaufany', () {
      final cdn = ServerMediaUrls(
        Uri.parse('https://firma.pl/chat'),
        cdnPrefix: '//cdn.firma.pl/',
      );
      final uri = cdn.file('/file-upload/F1/a.png')!;
      expect(uri.toString(), 'https://cdn.firma.pl/chat/file-upload/F1/a.png');
      expect(cdn.isTrusted(uri), isTrue);
      expect(urls.isTrusted(uri), isFalse);
      // Awatary idą zawsze do serwera.
      expect(cdn.userAvatar('a').host, 'firma.pl');
    });

    test('CDN z ustawień; pusty i zły CDN_PREFIX nie zmieniają adresów', () {
      final fromSettings = ServerMediaUrls.fromSettings(
        Uri.parse('https://firma.pl'),
        const ServerSettings({'CDN_PREFIX': 'https://cdn.x.pl'}),
      );
      expect(fromSettings.cdn.toString(), 'https://cdn.x.pl');
      for (final prefix in ['', '   ', 'ftp://x', 'nie adres']) {
        expect(
          ServerMediaUrls(Uri.parse('https://firma.pl'), cdnPrefix: prefix).cdn,
          isNull,
        );
      }
    });

    test('CDN po http przy serwerze po https jest pomijany', () {
      final https = ServerMediaUrls(
        Uri.parse('https://firma.pl'),
        cdnPrefix: 'http://cdn.firma.pl',
      );
      expect(https.cdn, isNull);
      final file = https.file('/file-upload/ID/x.png')!;
      expect(file.toString(), 'https://firma.pl/file-upload/ID/x.png');
      expect(
        https.isTrusted(Uri.parse('http://cdn.firma.pl/file-upload/ID/x.png')),
        isFalse,
      );
      // Serwer po http: CDN po http nie obniża niczego.
      final http = ServerMediaUrls(
        Uri.parse('http://firma.lan'),
        cdnPrefix: 'http://cdn.firma.lan',
      );
      expect(http.cdn.toString(), 'http://cdn.firma.lan');
    });

    test('obrazek własnego emoji z etag', () {
      const emoji = CustomEmoji(
        id: 'E',
        name: 'zażółć gęś',
        extension: 'gif',
        etag: 'a1b2c3',
      );
      expect(
        urls.customEmoji(emoji).toString(),
        'https://firma.pl/chat/emoji-custom/za%C5%BC%C3%B3%C5%82%C4%87%20g%C4%99%C5%9B.gif?etag=a1b2c3',
      );
    });

    test('zaufany tylko ten sam schemat, host i port', () {
      final base = ServerMediaUrls(Uri.parse('https://firma.pl:8443'));
      expect(base.isTrusted(Uri.parse('https://FIRMA.pl:8443/x')), isTrue);
      expect(base.isTrusted(Uri.parse('http://firma.pl:8443/x')), isFalse);
      expect(base.isTrusted(Uri.parse('https://firma.pl/x')), isFalse);
      expect(
        base.isTrusted(Uri.parse('https://firma.pl.evil.com:8443/')),
        isFalse,
      );
    });

    test('token w zapytaniu tylko dla zaufanego; klucz pamięci bez tokenu', () {
      final session = _session('https://firma.pl/chat');
      final own = urls.withCredentials(
        urls.file('/file-upload/F/a.png?download')!,
        session,
      );
      expect(own.queryParameters, containsPair('rc_token', _token));
      expect(own.queryParameters, containsPair('rc_uid', _uid));
      expect(own.queryParameters, contains('download'));
      final foreign = Uri.parse('https://obcy.pl/a.png');
      expect(urls.withCredentials(foreign, session), foreign);
      expect(ServerMediaUrls.cacheKey(own), isNot(contains(_token)));
      expect(
        ServerMediaUrls.cacheKey(
          urls.withCredentials(urls.userAvatar('a'), session),
        ),
        'https://firma.pl/chat/avatar/a',
      );
      expect(
        ServerMediaUrls.cacheKey(own),
        'https://firma.pl/chat/file-upload/F/a.png?download',
      );
    });
  });

  group('DioMediaClient', () {
    final session = _session('https://firma.pl/chat');
    final urls = ServerMediaUrls(session.baseUrl);
    late _MediaAdapter adapter;

    DioMediaClient client(
      FutureOr<ResponseBody> Function(RequestOptions) handler, {
      bool inQuery = false,
    }) {
      adapter = _MediaAdapter(handler);
      return DioMediaClient(
        session,
        urls,
        dio: Dio()..httpClientAdapter = adapter,
        credentialsInQuery: inQuery,
      );
    }

    test('poza web: cookie do serwera, adres bez tokenu', () async {
      final media = client(
        (_) => _bytes(
          [1, 2, 3],
          headers: {
            'content-disposition': [
              "attachment; filename*=UTF-8''duzy%20%C5%BC.png",
            ],
          },
        ),
      );
      final response = await media.open(urls.file('/file-upload/F/a.png')!);
      expect(await response.body.expand((c) => c).toList(), [1, 2, 3]);
      expect(response.contentType, 'image/png');
      expect(response.length, 3);
      expect(response.fileName, 'duzy ż.png');
      final request = adapter.requests.single;
      expect(_cookie(request), 'rc_uid=$_uid; rc_token=$_token');
      expect(request.uri.toString(), isNot(contains(_token)));
      expect(request.headers, isNot(contains('X-Auth-Token')));
    });

    test('web: token w zapytaniu, bez cookie', () async {
      final media = client((_) => _bytes([1]), inQuery: true);
      await (await media.open(urls.userAvatar('anna'))).body.drain<void>();
      final request = adapter.requests.single;
      expect(request.uri.queryParameters['rc_token'], _token);
      expect(_cookie(request), isNull);
    });

    for (final inQuery in [false, true]) {
      test('obcy host nie dostaje tokenu (zapytanie: $inQuery)', () async {
        final media = client((_) => _bytes([1]), inQuery: inQuery);
        await (await media.open(Uri.parse('https://obcy.pl/x.png'))).body
            .drain<void>();
        final request = adapter.requests.single;
        expect(_cookie(request), isNull);
        expect(request.uri.toString(), 'https://obcy.pl/x.png');
      });
    }

    test(
      'przekierowanie do obcego hosta bez tokenu, powrót do serwera z tokenem',
      () async {
        final media = client((options) {
          return switch (options.uri.host) {
            'firma.pl' when options.uri.path.endsWith('a.png') => _redirect(
              'https://s3.obcy.pl/bucket/a.png?sig=1',
            ),
            's3.obcy.pl' => _redirect(
              'https://firma.pl/chat/inny.png',
              status: 307,
            ),
            _ => _bytes([9]),
          };
        });
        final response = await media.open(urls.file('/file-upload/F/a.png')!);
        expect(await response.body.expand((c) => c).toList(), [9]);
        expect(response.url.toString(), 'https://firma.pl/chat/inny.png');
        expect(adapter.requests.map((r) => r.uri.host), [
          'firma.pl',
          's3.obcy.pl',
          'firma.pl',
        ]);
        expect(adapter.requests.map(_cookie), [isNotNull, isNull, isNotNull]);
        expect(adapter.requests[1].uri.toString(), isNot(contains(_token)));
      },
    );

    test('przekierowanie względne i za dużo przekierowań', () async {
      final media = client((_) => _redirect('/chat/znowu'));
      await expectLater(
        media.open(urls.file('/file-upload/F/a.png')!),
        throwsA(isA<RcApiException>()),
      );
      expect(adapter.requests, hasLength(DioMediaClient.maxRedirects + 1));
      expect(adapter.requests.last.uri.path, '/chat/znowu');
    });

    test('403, 404 i 503 jako RcException bez tokenu w komunikacie', () async {
      for (final (status, matcher) in [
        (403, isA<RcForbiddenException>()),
        (404, isA<RcApiException>().having((e) => e.statusCode, 'status', 404)),
        (503, isA<RcNetworkException>()),
      ]) {
        final media = client(
          (_) => _bytes(const [], status: status),
          inQuery: true,
        );
        final error = await media
            .open(urls.file('/file-upload/F/a.png')!)
            .then<Object>((_) => 'brak błędu', onError: (Object e) => e);
        expect(error, matcher);
        expect(error.toString(), isNot(contains(_token)));
      }
    });

    test('błąd sieci i przerwanie', () async {
      final failing = client(
        (options) => throw DioException.connectionError(
          requestOptions: options,
          reason: 'x',
        ),
      );
      await expectLater(
        failing.open(urls.userAvatar('a')),
        throwsA(
          isA<RcNetworkException>().having(
            (e) => e.message,
            'message',
            isNot(contains(_token)),
          ),
        ),
      );
      final never = Completer<ResponseBody>();
      final media = client((_) => never.future);
      final cancel = RcCancelToken();
      final opening = media.open(urls.userAvatar('a'), cancel: cancel);
      cancel.cancel();
      await expectLater(opening, throwsA(isA<RcCancelledException>()));
    });

    test('nazwa z Content-Disposition', () {
      expect(contentDispositionFileName(null), isNull);
      expect(
        contentDispositionFileName('attachment; filename="a b.txt"'),
        'a b.txt',
      );
      expect(
        contentDispositionFileName(
          'attachment; filename="x.txt"; filename*=UTF-8\'\'%C5%BC.txt',
        ),
        'ż.txt',
      );
      expect(
        contentDispositionFileName('attachment; filename=../../etc/passwd'),
        'passwd',
      );
      expect(contentDispositionFileName('attachment; filename=".."'), isNull);
      expect(
        contentDispositionFileName("attachment; filename*=UTF-8''%zz.txt"),
        isNull,
      );
    });

    test('Content-Disposition: inne kodowanie i złe UTF-8 bez wyjątku', () {
      // Poprawne RFC 5987 w ISO-8859-1: dekodowanie jak UTF-8 rzucało FormatException.
      expect(
        contentDispositionFileName(
          "attachment; filename*=ISO-8859-1''caf%E9.txt",
        ),
        'café.txt',
      );
      // Złe UTF-8: zostaje nazwa z filename albo nic.
      expect(
        contentDispositionFileName(
          "attachment; filename=\"b.txt\"; filename*=UTF-8''caf%E9.txt",
        ),
        'b.txt',
      );
      expect(
        contentDispositionFileName("attachment; filename*=UTF-8''caf%E9.txt"),
        isNull,
      );
      expect(
        contentDispositionFileName("attachment; filename*=KOI8-R''%C1.txt"),
        isNull,
      );
    });

    test('Content-Disposition: nazwa bezpieczna na każdym systemie', () {
      String? name(String encoded) =>
          contentDispositionFileName("attachment; filename*=UTF-8''$encoded");
      // Strumień ADS w Windows.
      expect(name('C%3Aevil.exe'), 'C_evil.exe');
      // Odwrócenie kierunku tekstu udające inne rozszerzenie.
      expect(name('%E2%80%AEtxt.exe'), 'txt.exe');
      // NUL i inne znaki sterujące.
      expect(name('a%00b%0A.txt'), 'ab.txt');
      expect(name('a%3Cb%3E%22%7C%3F%2A.txt'), 'a_b_____.txt');
      // Końcowe kropki i spacje, nazwy zarezerwowane Windows.
      expect(name('raport.txt.%20.'), 'raport.txt');
      expect(name('CON'), '_CON');
      expect(name('nul.txt'), '_nul.txt');
      expect(name('com1.tar.gz'), '_com1.tar.gz');
      expect(name('console.txt'), 'console.txt');
      expect(name('%00%E2%80%AE'), isNull);
      expect(name('...'), isNull);
    });

    test('open: nagłówek z innym kodowaniem nie przerywa pobrania', () async {
      final media = client(
        (_) => _bytes(
          [1],
          headers: {
            'content-disposition': [
              "attachment; filename*=ISO-8859-1''caf%E9.txt",
            ],
          },
        ),
      );
      final response = await media.open(urls.file('/file-upload/F/a')!);
      expect(response.fileName, 'café.txt');
      await response.body.drain<void>();
    });
  });

  group('DioRestApi: pliki i emoji', () {
    late FakeAdapter adapter;
    late DioRestApi api;
    final session = _session('https://firma.pl/chat');

    void serve(Handler handler) {
      adapter = FakeAdapter(handler);
      api = DioRestApi(
        session,
        dio: fakeDio(adapter),
        rateLimit: RateLimitPolicy(clock: FakeRetryClock()),
      );
    }

    final uploaded = FakeResponse.json({
      'file': {'_id': 'F1', 'url': '/file-upload/F1/a.png'},
      'success': true,
    });

    test(
      'uploadMedia: multipart z nazwą, typem i treścią, czas serwera',
      () async {
        serve(
          (_) => FakeResponse(
            uploaded.status,
            uploaded.body,
            headers: {
              'date': ['Tue, 22 Dec 2026 23:00:14 GMT'],
            },
          ),
        );
        final progress = <(int, int)>[];
        final file = await api.uploadMedia(
          'R1',
          fileName: 'zdjęcie ż.png',
          length: 4,
          read: () => Stream.value(const [1, 2, 3, 4]),
          onProgress: (sent, total) => progress.add((sent, total)),
        );
        expect(file.id, 'F1');
        expect(file.url, '/file-upload/F1/a.png');
        expect(file.serverTime, DateTime.utc(2026, 12, 22, 23, 0, 14));
        final request = adapter.requests.single;
        expect(request.uri.path, '/chat/api/v1/rooms.media/R1');
        expect(request.headers['X-Auth-Token'], _token);
        final body = latin1.decode(request.bytes);
        expect(body, contains('name="file"'));
        expect(
          body,
          contains('filename="${latin1.decode(utf8.encode('zdjęcie ż.png'))}"'),
        );
        expect(body, contains('content-type: image/png'));
        expect(request.bytes, containsAllInOrder(const [1, 2, 3, 4]));
        expect(progress, isNotEmpty);
        expect(progress.last.$1, progress.last.$2);
      },
    );

    test(
      'uploadMedia: typ bez podtypu ze źródła nie rzuca FormatException',
      () async {
        serve((_) => uploaded);
        final file = await api.uploadMedia(
          'R1',
          fileName: 'a.png',
          length: 1,
          mimeType: 'image',
          read: () => Stream.value(const [1]),
        );
        expect(file.id, 'F1');
        expect(
          latin1.decode(adapter.requests.single.bytes),
          contains('content-type: image/png'),
        );
      },
    );

    test('uploadMedia po 429 czyta plik od nowa', () async {
      var calls = 0;
      serve((_) {
        if (calls++ == 0) {
          return FakeResponse.json({
            'success': false,
            'error': 'Error, too many requests. Please slow down. You must wait 1 seconds before trying this endpoint again. [error-too-many-requests]',
          }, status: 429);
        }
        return uploaded;
      });
      var reads = 0;
      final file = await api.uploadMedia(
        'R1',
        fileName: 'a.txt',
        length: 1,
        read: () {
          reads++;
          return Stream.value(const [65]);
        },
      );
      expect(file.id, 'F1');
      expect(reads, 2);
      expect(adapter.requests, hasLength(2));
    });

    test('uploadMedia: odmowa typu i przerwanie', () async {
      serve(
        (_) => FakeResponse.json({
          'success': false,
          'error': 'File type is not accepted. [error-invalid-file-type]',
          'errorType': 'error-invalid-file-type',
        }, status: 400),
      );
      await expectLater(
        api.uploadMedia(
          'R1',
          fileName: 'a.svg',
          length: 1,
          read: () => Stream.value(const [1]),
        ),
        throwsA(
          isA<RcApiException>().having(
            (e) => e.code,
            'code',
            'error-invalid-file-type',
          ),
        ),
      );
      final never = Completer<FakeResponse>();
      serve((_) => never.future);
      final cancel = RcCancelToken()..cancel();
      await expectLater(
        api.uploadMedia(
          'R1',
          fileName: 'a.txt',
          length: 1,
          read: () => Stream.value(const [1]),
          cancel: cancel,
        ),
        throwsA(isA<RcCancelledException>()),
      );
    });

    test('confirmMedia: pola żądania, wiadomość z pliku', () async {
      serve(
        (_) => FakeResponse.json({
          'message': {
            '_id': 'M1',
            'rid': 'R1',
            'msg': 'tekst',
            'ts': '2026-12-22T23:00:14.125Z',
            'u': {'_id': _uid, 'username': 'anna'},
            'tmid': 'T1',
            'files': [
              {'_id': 'F1', 'name': 'a.png', 'type': 'image/png', 'size': 5},
            ],
          },
          'success': true,
        }),
      );
      final message = await api.confirmMedia(
        'R1',
        'F1',
        text: 'tekst',
        description: 'opis',
        threadId: 'T1',
      );
      expect(message.id, 'M1');
      expect(message.files.single.id, 'F1');
      final request = adapter.requests.single;
      expect(request.uri.path, '/chat/api/v1/rooms.mediaConfirm/R1/F1');
      expect(request.json, {
        'msg': 'tekst',
        'description': 'opis',
        'tmid': 'T1',
      });
    });

    test('confirmMedia po błędzie sieci nie ponawia', () async {
      serve((request) => throw networkError(request));
      await expectLater(
        api.confirmMedia('R1', 'F1'),
        throwsA(isA<RcNetworkException>()),
      );
      expect(adapter.requests, hasLength(1));
    });

    test('customEmojis: zmiany, usunięcia i najnowszy czas', () async {
      serve(
        (_) => FakeResponse.json({
          'emojis': {
            'update': [
              {
                '_id': 'E1',
                'name': 'parrot',
                'aliases': ['papuga'],
                'extension': 'gif',
                'etag': 'abc',
                '_updatedAt': '2026-12-22T20:00:00.000Z',
              },
              {'_id': 'E2', 'name': 'bez-rozszerzenia'},
            ],
            'remove': [
              {
                '_id': 'E3',
                '_deletedAt': '2026-12-22T21:00:00.000Z',
                '_updatedAt': '2026-12-22T19:00:00.000Z',
              },
            ],
          },
          'success': true,
        }),
      );
      final changes = await api.customEmojis(
        updatedSince: DateTime.utc(2026, 12, 2),
      );
      expect(changes.updated.single.codes, ['parrot', 'papuga']);
      expect(changes.updated.single.etag, 'abc');
      expect(changes.removedIds, ['E3']);
      expect(changes.latest, DateTime.utc(2026, 12, 22, 21));
      expect(
        adapter.requests.single.uri.queryParameters['updatedSince'],
        '2026-12-02T00:00:00.000Z',
      );
    });
  });
}
