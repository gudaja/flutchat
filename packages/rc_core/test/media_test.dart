import 'package:rc_core/rc_core.dart';
import 'package:test/test.dart';

void main() {
  group('FileUploadRules', () {
    final rules = FileUploadRules.fromSettings(
      const ServerSettings({
        'FileUpload_Enabled': true,
        'FileUpload_Enabled_Direct': false,
        'FileUpload_MaxFileSize': 100,
        'FileUpload_MediaTypeWhiteList': ' image/* , application/pdf ',
        'FileUpload_MediaTypeBlackList': 'image/svg+xml',
      }),
    );

    test('ustawienia serwera', () {
      expect(rules.whiteList, ['image/*', 'application/pdf']);
      expect(rules.blackList, ['image/svg+xml']);
      expect(rules.maxFileSize, 100);
      expect(rules.enabledInDirect, isFalse);
    });

    test('kolejność odmów i typy', () {
      expect(rules.check(fileName: 'a.png', size: 10), isNull);
      expect(rules.check(fileName: 'a.PDF', size: 10), isNull);
      expect(
        rules.check(fileName: 'a.png', size: 10, direct: true),
        UploadRejection.disabledInDirect,
      );
      expect(rules.check(fileName: 'a.png', size: 0), UploadRejection.empty);
      expect(
        rules.check(fileName: 'a.png', size: 101),
        UploadRejection.tooLarge,
      );
      expect(
        rules.check(fileName: 'a.svg', size: 1),
        UploadRejection.typeNotAllowed,
      );
      expect(
        rules.check(fileName: 'a.txt', size: 1),
        UploadRejection.typeNotAllowed,
      );
      expect(
        rules.check(fileName: 'bez', size: 1),
        UploadRejection.typeNotAllowed,
      );
      // Podany typ wygrywa z rozszerzeniem, chyba że to application/octet-stream (jak serwer).
      expect(
        rules.check(fileName: 'a.txt', size: 1, mimeType: 'image/png'),
        isNull,
      );
      expect(
        rules.check(
          fileName: 'a.svg',
          size: 1,
          mimeType: 'application/octet-stream',
        ),
        UploadRejection.typeNotAllowed,
      );
    });

    test(
      'domyślne bez ustawień i limit: -1 bez limitu, 0 odrzuca wszystko',
      () {
        const open = FileUploadRules();
        expect(open.check(fileName: 'x.bin', size: 1 << 40), isNull);
        expect(
          const FileUploadRules(maxFileSize: 0).check(fileName: 'a', size: 1),
          UploadRejection.tooLarge,
        );
        expect(
          FileUploadRules.fromSettings(
            const ServerSettings({'FileUpload_MediaTypeWhiteList': '*'}),
          ).whiteList,
          isEmpty,
        );
        expect(
          FileUploadRules.fromSettings(
            const ServerSettings({'FileUpload_Enabled': false}),
          ).check(fileName: 'a.png', size: 1),
          UploadRejection.disabled,
        );
      },
    );
  });

  test('typ MIME z rozszerzenia i z parametrami', () {
    expect(mimeTypeForFileName('zdjęcie.JPG'), 'image/jpeg');
    expect(mimeTypeForFileName('archiwum.tar.gz'), 'application/gzip');
    expect(mimeTypeForFileName('bez'), isNull);
    expect(mimeTypeForFileName('kropka.'), isNull);
    expect(
      effectiveMimeType('a.txt', 'Text/Plain; charset=utf-8'),
      'text/plain',
    );
    expect(effectiveMimeType('nieznany.xyz', null), 'application/octet-stream');
  });

  test('typ ze źródła bez podtypu albo ze spacją jak brak typu', () {
    // Taki typ rzucał FormatException przy budowie nagłówka części multipart.
    expect(effectiveMimeType('a.png', 'image'), 'image/png');
    expect(
      effectiveMimeType('a.xyz', 'application/x-foo bar'),
      'application/octet-stream',
    );
    expect(effectiveMimeType('a.png', '/png'), 'image/png');
    expect(
      effectiveMimeType('a', 'application/vnd.ms-excel'),
      'application/vnd.ms-excel',
    );
  });

  test('CustomEmoji z JSON i z powrotem', () {
    final emoji = CustomEmoji.fromJson({
      '_id': 'E1',
      'name': 'kot',
      'aliases': ['cat', '', 3],
      'extension': 'png',
      'etag': 'a1',
      '_updatedAt': '2026-12-22T20:00:00.000Z',
    })!;
    expect(emoji.codes, ['kot', 'cat']);
    expect(emoji.updatedAt, DateTime.utc(2026, 12, 22, 20));
    expect(CustomEmoji.fromJson(emoji.toJson()), emoji);
    expect(CustomEmoji.fromJson({'name': 'x', 'extension': 'png'}), isNull);
    expect(CustomEmoji.fromJson({'_id': 'E', 'name': 'x'}), isNull);
  });

  test('RcCancelToken i RcCancelledException jako błąd sieci', () async {
    final token = RcCancelToken();
    expect(token.isCancelled, isFalse);
    token
      ..cancel()
      ..cancel();
    expect(token.isCancelled, isTrue);
    await token.whenCancelled;
    const RcException error = RcCancelledException('x');
    expect(error, isA<RcNetworkException>());
  });
}
