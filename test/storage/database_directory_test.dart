import 'package:flutchat/src/storage/database_directory_io.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  String? linux(Map<String, String> env) => databaseDirectoryFor(
    linux: true,
    windows: false,
    environment: env,
    separator: '/',
  );

  test('Linux: XDG_DATA_HOME, a bez niego ~/.local/share', () {
    expect(
      linux({'XDG_DATA_HOME': '/dane', 'HOME': '/home/a'}),
      '/dane/flutchat/bazy',
    );
    expect(linux({'HOME': '/home/a'}), '/home/a/.local/share/flutchat/bazy');
    expect(
      linux({'XDG_DATA_HOME': 'wzgledna', 'HOME': '/home/a'}),
      '/home/a/.local/share/flutchat/bazy',
    );
    expect(linux({}), isNull);
  });

  test('Windows: APPDATA', () {
    expect(
      databaseDirectoryFor(
        linux: false,
        windows: true,
        environment: {'APPDATA': r'C:\Users\a\AppData\Roaming'},
        separator: r'\',
      ),
      r'C:\Users\a\AppData\Roaming\flutchat\bazy',
    );
  });

  test('pozostałe systemy: katalog domyślny', () {
    expect(
      databaseDirectoryFor(
        linux: false,
        windows: false,
        environment: {'HOME': '/Users/a'},
        separator: '/',
      ),
      isNull,
    );
  });
}
