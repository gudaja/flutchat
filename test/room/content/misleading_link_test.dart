import 'package:flutchat/src/room/content/content_env.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('tekst wyglądający jak adres innego hosta daje prawdziwy host', () {
    const url = 'https://zly.example/login';
    expect(misleadingLinkHost(url, 'https://bank.example'), 'zly.example');
    expect(misleadingLinkHost(url, 'bank.example/konto'), 'zly.example');
    expect(misleadingLinkHost(url, 'www.bank.example'), 'zly.example');
    // „а” cyrylicą.
    expect(misleadingLinkHost(url, 'bаnk.example'), 'zly.example');
  });

  test('zwykły tekst albo ten sam host: bez pytania', () {
    const url = 'https://www.docs.example/a';
    expect(misleadingLinkHost(url, null), isNull);
    expect(misleadingLinkHost(url, 'dokumentacja'), isNull);
    expect(misleadingLinkHost(url, 'zobacz tutaj'), isNull);
    expect(misleadingLinkHost(url, 'https://docs.example/b'), isNull);
    expect(misleadingLinkHost(url, 'DOCS.example'), isNull);
    expect(
      misleadingLinkHost('mailto:a@zly.example', 'a@bank.example'),
      isNull,
    );
  });
}
