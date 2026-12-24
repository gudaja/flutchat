// F-09: otwarcie konta na prawdziwym pliku bazy z szyfrowaniem.
import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutchat/src/downloads/download_log.dart';
import 'package:flutchat/src/session/account.dart';
import 'package:flutchat/src/session/database_encryption.dart';
import 'package:flutchat/src/session/open_account.dart';
import 'package:flutchat/src/storage/account_database.dart';
import 'package:flutchat/src/storage/database_cipher.dart';
import 'package:flutchat/src/storage/database_key_store.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rc_core/rc_core.dart';

import '../helpers/fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  late MockServerApi serverApi;
  late MockRestApi rest;
  late MockRealtime realtime;
  late StreamController<RealtimeStatus> status;
  late MemoryDatabaseKeyStore keys;
  late DatabaseEncryption encryption;
  final session = testSession();

  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);
  tearDownAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = false);

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('f42_open');
    // drift_flutter pyta o katalog plików tymczasowych SQLite.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (_) async => dir.path,
        );
    serverApi = MockServerApi();
    rest = MockRestApi();
    realtime = MockRealtime();
    status = StreamController.broadcast();
    when(() => rest.session).thenReturn(session);
    when(rest.subscriptions).thenAnswer(
      (_) async => (updated: <Subscription>[], removedIds: <String>[]),
    );
    when(rest.rooms)
        .thenAnswer((_) async => (updated: <Room>[], removedIds: <String>[]));
    when(() => realtime.statusChanges).thenAnswer((_) => status.stream);
    when(() => realtime.events).thenAnswer((_) => const Stream.empty());
    when(realtime.stop).thenAnswer((_) async {});
    keys = MemoryDatabaseKeyStore();
    encryption = DatabaseEncryption(
      keys: keys,
      preference: MemoryDatabaseEncryptionPreference(true),
      directory: () => dir.path,
    );
  });

  tearDown(() async {
    encryption.dispose();
    await status.close();
    await dir.delete(recursive: true);
  });

  String path() =>
      '${dir.path}/${accountDatabaseName(session.accountKey)}.sqlite';

  Future<Account> open() => openAccount(
    session,
    serverApi: serverApi,
    onTokenRejected: () {},
    encryption: encryption,
    rest: rest,
    realtime: realtime,
    databaseDirectory: dir.path,
  );

  test(
    'nowe konto przy włączonym szyfrowaniu: baza zaszyfrowana od początku',
    () async {
      final account = await open();
      await account.close();

      expect(databaseFileState(path()), DatabaseFileState.encrypted);
      expect(keys.keys[session.accountKey], matches(hexKeyPattern));
    },
  );

  test(
    'lista pobrań w zaszyfrowanej bazie konta: nazwy plików nie leżą jawnie',
    () async {
      final account = await open();
      final log = account.downloads;
      await log.load();
      final id = log.started(
        handle: _Handle(),
        link: '/file-upload/E/tajny-plan-pokoju.txt',
        name: 'tajny-plan-pokoju.txt',
      );
      log.finished(id, savedTo: Uri.file('/pobrane/tajny-plan-pokoju.txt'));
      await account.close();

      expect(databaseFileState(path()), DatabaseFileState.encrypted);
      for (final suffix in ['', '-wal']) {
        final file = File('${path()}$suffix');
        if (!file.existsSync()) continue;
        expect(
          String.fromCharCodes(file.readAsBytesSync()).contains('tajny-plan'),
          isFalse,
        );
      }
      final again = await open();
      await again.downloads.load();
      expect(again.downloads.records.single.name, 'tajny-plan-pokoju.txt');
      await again.close();
    },
  );

  test('brak klucza: konto nie otwiera połączeń, baza zostaje', () async {
    final account = await open();
    await account.close();
    final before = File(path()).readAsBytesSync();
    keys.keys.clear();
    clearInteractions(realtime);

    await expectLater(open(), throwsA(isA<DatabaseKeyException>()));

    verifyNever(() => realtime.statusChanges);
    expect(File(path()).readAsBytesSync(), before);
    expect(encryption.problems.keys, [session.accountKey]);
  });

  test('wylogowanie usuwa bazę i jej klucz', () async {
    final account = await open();
    await account.wipe();
    await account.close();
    await account.deleteDatabase();

    expect(File(path()).existsSync(), isFalse);
    expect(keys.keys, isEmpty);
  });
}

final class _Handle implements DownloadHandle {
  @override
  void cancel() {}
}
