import 'package:rc_core/rc_core.dart';
import 'package:rc_rest/rc_rest.dart';
import 'package:test/test.dart';

Session _session(String base) => Session(
  baseUrl: Uri.parse(base),
  userId: 'uid1',
  authToken: 'tok/+=1',
  me: const Me(id: 'uid1', username: 'alice'),
);

void main() {
  group('normalizeServerAddress', () {
    final cases = {
      'chat.firma.pl': 'https://chat.firma.pl',
      '  chat.firma.pl/  ': 'https://chat.firma.pl',
      'Chat.Firma.PL': 'https://chat.firma.pl',
      'https://chat.firma.pl///': 'https://chat.firma.pl',
      'http://chat.firma.pl': 'http://chat.firma.pl',
      'HTTP://chat.firma.pl:8080/': 'http://chat.firma.pl:8080',
      'chat.firma.pl:3000': 'https://chat.firma.pl:3000',
      'https://firma.pl/chat/': 'https://firma.pl/chat',
      r'firma.pl\chat\': 'https://firma.pl/chat',
      'https://firma.pl/a/b?x=1#frag': 'https://firma.pl/a/b',
      'https://user:pass@firma.pl/chat': 'https://firma.pl/chat',
      'localhost:3000': 'http://localhost:3000',
      '127.0.0.1:3000': 'http://127.0.0.1:3000',
      'https://localhost:3000': 'https://localhost:3000',
      'open': 'https://open.rocket.chat',
      'ab': 'https://ab',
      'https://chat.firma.pl:443': 'https://chat.firma.pl',
    };
    for (final MapEntry(:key, :value) in cases.entries) {
      test('"$key" -> $value', () {
        expect(normalizeServerAddress(key).toString(), value);
      });
    }

    for (final bad in ['', '   ', 'ftp://firma.pl', 'https://', 'http://:80']) {
      test('odrzuca "$bad"', () {
        expect(
          () => normalizeServerAddress(bad),
          throwsA(isA<FormatException>()),
        );
      });
    }
  });

  group('apiUri', () {
    test('zachowuje podkatalog i koduje zapytanie', () {
      final uri = apiUri(Uri.parse('https://firma.pl/chat'), 'rooms.history', {
        'roomId': 'a b',
        'count': '5',
      });
      expect(
        uri.toString(),
        'https://firma.pl/chat/api/v1/rooms.history?roomId=a+b&count=5',
      );
    });

    test('bez podkatalogu i bez zapytania', () {
      expect(
        apiUri(Uri.parse('http://127.0.0.1:3000'), 'me').toString(),
        'http://127.0.0.1:3000/api/v1/me',
      );
    });
  });

  group('avatary', () {
    test('użytkownik z rozmiarem, etagiem i tokenem w zapytaniu', () {
      final uri = userAvatarUrl(
        _session('https://firma.pl/chat'),
        'jan.kowalski',
        size: 96,
        etag: 'E1',
      );
      expect(uri.path, '/chat/avatar/jan.kowalski');
      expect(uri.queryParameters, {
        'format': 'png',
        'size': '96',
        'etag': 'E1',
        'rc_uid': 'uid1',
        'rc_token': 'tok/+=1',
      });
    });

    test('pokój bez opcjonalnych parametrów', () {
      final uri = roomAvatarUrl(_session('https://firma.pl'), 'RID');
      expect(uri.path, '/avatar/room/RID');
      expect(uri.queryParameters.keys, ['format', 'rc_uid', 'rc_token']);
    });
  });

  group('protectedFileUrl', () {
    final session = _session('https://firma.pl/chat');

    test('ścieżka względna z serwera dostaje podkatalog i token', () {
      final uri = protectedFileUrl(session, '/file-upload/F1/zdjęcie 1.png')!;
      expect(uri.scheme, 'https');
      expect(uri.host, 'firma.pl');
      expect(uri.pathSegments, ['chat', 'file-upload', 'F1', 'zdjęcie 1.png']);
      expect(uri.queryParameters, {'rc_uid': 'uid1', 'rc_token': 'tok/+=1'});
    });

    test('zachowuje istniejące parametry zapytania', () {
      final uri = protectedFileUrl(session, '/file-upload/F1/a.png?download')!;
      expect(uri.queryParameters, containsPair('download', ''));
      expect(uri.queryParameters, containsPair('rc_uid', 'uid1'));
    });

    test('pełny adres tego samego serwera dostaje token', () {
      final uri = protectedFileUrl(
        session,
        'https://firma.pl/chat/file-upload/F1/a.png',
      )!;
      expect(uri.path, '/chat/file-upload/F1/a.png');
      expect(uri.queryParameters['rc_token'], 'tok/+=1');
    });

    test('obcy serwer nie dostaje tokenu', () {
      final uri = protectedFileUrl(session, 'https://cdn.example.com/a.png')!;
      expect(uri.toString(), 'https://cdn.example.com/a.png');
      final other = protectedFileUrl(session, 'http://firma.pl/x.png')!;
      expect(other.queryParameters, isEmpty);
    });

    test('adres bez http(s) albo bez hosta to null', () {
      expect(protectedFileUrl(session, 'javascript:alert(1)'), isNull);
      expect(protectedFileUrl(session, '//evil.example.com/a.png'), isNull);
    });
  });
}
