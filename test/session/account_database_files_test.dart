import 'dart:io';

import 'package:flutchat/src/session/account_database_files_io.dart';
import 'package:flutchat/src/storage/account_database.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory dir;
  final anna = accountDatabaseName('anna@https://a.pl');
  final bob = accountDatabaseName('bob@https://a.pl');

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('flutchat_bazy');
  });

  tearDown(() async {
    if (dir.existsSync()) await dir.delete(recursive: true);
  });

  void database(String name) {
    for (final suffix in ['', '-wal', '-shm']) {
      File('${dir.path}/$name.sqlite$suffix').writeAsStringSync('x');
    }
  }

  /// Zajęty `-wal` (jak otwarty plik na Windows): usunięcie się nie uda.
  void busyWal(String name) {
    final wal = File('${dir.path}/$name.sqlite-wal');
    if (wal.existsSync()) wal.deleteSync();
    Directory(wal.path).createSync();
  }

  void freeWal(String name) =>
      Directory('${dir.path}/$name.sqlite-wal').deleteSync();

  List<String> files() =>
      [for (final f in dir.listSync()) f.uri.pathSegments.last]..sort();

  test(
    'wylogowanie usuwa bazę konta z -wal i -shm, a nie innego konta',
    () async {
      database(anna);
      database(bob);
      await deleteAccountDatabase(anna, directory: dir.path);
      expect(files(), ['$bob.sqlite', '$bob.sqlite-shm', '$bob.sqlite-wal']);
    },
  );

  test('nieudane usunięcie (plik zajęty) kończy start; baza nie zostaje bez '
      'dziennika', () async {
    database(anna);
    database(bob);
    busyWal(anna);
    await deleteAccountDatabase(anna, directory: dir.path);
    expect(File('${dir.path}/$anna.sqlite').existsSync(), isTrue);

    // Kolejny start, plik nadal zajęty: nic się nie zmienia.
    await finishAccountDeletions({}, directory: dir.path);
    expect(File('${dir.path}/$anna.sqlite').existsSync(), isTrue);

    freeWal(anna);
    await finishAccountDeletions({'bob@https://a.pl'}, directory: dir.path);
    expect(files(), ['$bob.sqlite', '$bob.sqlite-shm', '$bob.sqlite-wal']);
  });

  test(
    'konto zalogowane ponownie zachowuje bazę: przy starcie i od razu',
    () async {
      database(anna);
      busyWal(anna);
      await deleteAccountDatabase(anna, directory: dir.path);
      await finishAccountDeletions({'anna@https://a.pl'}, directory: dir.path);
      freeWal(anna);
      // Znacznik zniknął: kolejny start bez sesji Anny też nie usuwa bazy.
      await finishAccountDeletions({}, directory: dir.path);
      expect(File('${dir.path}/$anna.sqlite').existsSync(), isTrue);

      // Ponowne logowanie w tym samym uruchomieniu, zanim baza zniknęła.
      busyWal(anna);
      await deleteAccountDatabase(anna, directory: dir.path);
      cancelAccountDeletion(anna, directory: dir.path);
      freeWal(anna);
      await finishAccountDeletions({}, directory: dir.path);
      expect(File('${dir.path}/$anna.sqlite').existsSync(), isTrue);
    },
  );

  test('ponowne logowanie po zwolnieniu plików usuwa starą bazę (zaszyfrowana '
      'byłaby bez klucza)', () async {
    database(anna);
    database(bob);
    busyWal(anna);
    await deleteAccountDatabase(anna, directory: dir.path);
    freeWal(anna);
    cancelAccountDeletion(anna, directory: dir.path);
    expect(files(), ['$bob.sqlite', '$bob.sqlite-shm', '$bob.sqlite-wal']);

    // Bez znacznika (zwykłe otwarcie konta) baza zostaje.
    cancelAccountDeletion(bob, directory: dir.path);
    expect(files(), hasLength(3));
  });

  test('przy starcie znika tylko baza ze znacznikiem', () async {
    database(anna);
    await finishAccountDeletions({}, directory: dir.path);
    expect(files(), hasLength(3));
  });
}
