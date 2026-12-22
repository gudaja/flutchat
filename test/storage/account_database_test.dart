import 'package:flutchat/src/storage/account_database.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final safe = RegExp(r'^[a-z0-9_]+$');

  test('nazwa jest stała dla klucza i bezpieczna jako plik', () {
    const key = 'aBc123XyZ@https://chat.example.com/sub/dir?x=1';
    final name = accountDatabaseName(key);

    expect(name, accountDatabaseName(key));
    expect(name, matches(safe));
    expect(name.length, lessThanOrEqualTo(120));
  });

  test('klucze różniące się wielkością liter dają różne nazwy', () {
    final a = accountDatabaseName('aBc@https://chat.example.com');
    final b = accountDatabaseName('AbC@https://chat.example.com');

    expect(a, isNot(b));
    expect(a.toLowerCase(), isNot(b.toLowerCase()));
  });

  test('różne serwery i użytkownicy dają różne nazwy', () {
    final names = {
      for (final key in [
        'u1@https://a.example.com',
        'u1@https://b.example.com',
        'u2@https://a.example.com',
        'u1@http://a.example.com',
        'u1@https://a.example.com/rc',
        'u1@https://zażółć.example.com',
      ])
        accountDatabaseName(key),
    };

    expect(names, hasLength(6));
    expect(names, everyElement(matches(safe)));
  });

  test('bardzo długie klucze są skracane, ale pozostają różne', () {
    final base = 'u1@https://chat.example.com/${'a' * 300}';
    final a = accountDatabaseName('${base}x');
    final b = accountDatabaseName('${base}y');

    expect(a.length, lessThanOrEqualTo(120));
    expect(b.length, lessThanOrEqualTo(120));
    expect(a, isNot(b));
    expect(a, matches(safe));
  });

  test('kodowanie base32 zgodne z RFC 4648 (małe litery, bez dopełnienia)', () {
    expect(accountDatabaseName('f'), 'konto_my');
    expect(accountDatabaseName('fo'), 'konto_mzxq');
    expect(accountDatabaseName('foobar'), 'konto_mzxw6ytboi');
  });
}
