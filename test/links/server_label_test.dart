import 'package:flutchat/src/links/server_address.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  String label(String uri) => serverLabel(Uri.parse(uri));

  test('host z portem i podścieżką, bez końcowego ukośnika', () {
    expect(label('https://chat.example.com'), 'chat.example.com');
    expect(label('https://chat.example.com/'), 'chat.example.com');
    expect(
      label('https://chat.example.com:8443/rc/'),
      'chat.example.com:8443/rc',
    );
    expect(label('https://Chat.Example.com:443'), 'chat.example.com');
  });

  test('punycode bez zamiany, http widoczne, IPv6 w nawiasach', () {
    expect(label('https://xn--pple-43d.com'), 'xn--pple-43d.com');
    expect(label('http://10.0.0.5:3000'), 'http://10.0.0.5:3000');
    expect(label('https://[::1]:3000/rc'), '[::1]:3000/rc');
  });

  test('w zdaniu bez łamania po myślniku i ukośniku', () {
    expect(
      serverLabelInline(Uri.parse('https://xn--pple-43d.com:8443/rc')),
      'xn-\u2060-\u2060pple-\u206043d.com:8443/\u2060rc',
    );
  });
}
