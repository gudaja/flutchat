import 'package:flutchat/src/notifications/notification_models.dart';
import 'package:flutchat/src/notifications/notification_platform.dart';
import 'package:flutchat/src/notifications/notification_text.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final rows = <(String, String, String)>[
    ('zwykły tekst', 'alice: cześć', 'alice: cześć'),
    ('pogrubienie RC', 'to jest *ważne*', 'to jest ważne'),
    ('pogrubienie markdown', 'to jest **ważne**', 'to jest ważne'),
    ('kursywa', '_tak_ i __tak__', 'tak i tak'),
    ('przekreślenie', '~nie~ ~~nie~~', 'nie nie'),
    ('zagnieżdżone', '*_razem_*', 'razem'),
    ('kod w linii', 'uruchom `make` teraz', 'uruchom make teraz'),
    ('blok kodu', '```dart\nvoid main() {}\n```', 'void main() {}'),
    (
      'link markdown',
      'zobacz [dokumentację](https://x.pl/d)',
      'zobacz dokumentację',
    ),
    ('link bez opisu', 'zobacz [](https://x.pl/d)', 'zobacz https://x.pl/d'),
    ('link RC', 'zobacz <https://x.pl|stronę>', 'zobacz stronę'),
    ('obrazek', '![zrzut](https://x.pl/a.png)', 'zrzut'),
    ('znaczniki HTML', '<b>uwaga</b> <script>x</script>', 'uwaga x'),
    ('encje', 'a &lt;b&gt; &amp; c', 'a <b> & c'),
    ('emoji', 'super :thumbsup: :smile:', 'super 👍 😄'),
    ('nieznane emoji zostaje', 'hej :party_parrot:', 'hej :party_parrot:'),
    ('mnożenie nie jest pogrubieniem', '2*3*4 = 24', '2*3*4 = 24'),
    (
      'snake_case zostaje',
      'zmienna snake_case_name',
      'zmienna snake_case_name',
    ),
    ('wiele wierszy w jeden', 'a\n\n  b\tc', 'a b c'),
    ('adres zostaje', 'https://x.pl/a_b_c', 'https://x.pl/a_b_c'),
    (
      'spoiler nie ujawnia treści',
      'bob: zabójcą jest ||lokaj||!',
      'bob: zabójcą jest ░░░!',
    ),
    ('spoiler z formatowaniem', 'a ||*tajne* :smile:|| b', 'a ░░░ b'),
    ('spoiler blokowy', 'koniec:\n||\nlokaj\ni ogrodnik\n||', 'koniec: ░░░'),
    ('dwa spoilery', '||x|| i ||y||', '░░░ i ░░░'),
    ('niezamknięty spoiler zostaje', 'a || b', 'a || b'),
  ];
  for (final (name, input, expected) in rows) {
    test(name, () => expect(notificationPlainText(input), expected));
  }

  test('długi tekst kończy się wielokropkiem', () {
    final out = notificationPlainText('a' * 500, limit: 10);
    expect(out, 'aaaaaaaaa…');
  });

  test('spoiler na granicy ucięcia też ukryty', () {
    final out = notificationPlainText('${'a' * 8} ||tajemnica||', limit: 15);
    expect(out, isNot(contains('taj')));
  });

  test('bez znaków sterujących (NUL zrywa połączenie D-Bus)', () {
    expect(notificationPlainText('a\u0000b\u0007c\u001bd\u0085e'), 'abcde');
    expect(
      notificationPlainText('plik \u202Egnp.exe'),
      'plik gnp.exe',
      reason: 'wymuszenie kierunku tekstu podszywa się pod inną treść',
    );
    expect(notificationPlainText('a\u0000', limit: 100), 'a');
  });

  test('ucinanie nie rozcina emoji', () {
    final out = notificationPlainText('😀😀😀😀', limit: 3);
    expect(out, '😀😀…');
  });

  test('opis obiektów do logów bez tytułu i treści', () {
    const target = NotificationTarget(accountKey: 'konto', rid: 'r1');
    final described = [
      const SystemNotification(
        id: 1,
        title: 'Tajny pokój',
        body: 'hasło to kot',
        payload: '{}',
      ),
      const InAppBanner(
        target: target,
        title: 'Tajny pokój',
        body: 'hasło to kot',
      ),
      const NotificationResponse(
        payload: '{}',
        actionId: replyActionId,
        input: 'hasło to kot',
      ),
    ].map((o) => '$o');
    for (final text in described) {
      expect(text, isNot(contains('hasło')));
      expect(text, isNot(contains('Tajny')));
    }
  });
}
