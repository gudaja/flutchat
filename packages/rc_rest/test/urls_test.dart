import 'package:rc_rest/rc_rest.dart';
import 'package:test/test.dart';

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
}
