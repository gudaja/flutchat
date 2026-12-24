// ARC-04: plik archiwum konta (zapis, przywrócenie, odporność na złe pliki).

import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutchat/src/local_search/archive_transfer.dart';
import 'package:flutchat/src/media/file_keeper.dart';
import 'package:flutchat/src/media/kept_files.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_e2ee/rc_e2ee.dart';
import 'package:rc_rest/rc_rest.dart';

import '../helpers/local_search_fakes.dart';
import '../helpers/media_fakes.dart';

const password = 'hasło do pliku';
final server = Uri.parse('https://chat.example');

Json room(String id) => {
  'room': {
    'id': id,
    'json': jsonEncode({'_id': id, 't': 'c', 'name': id}),
  },
  'updated': 1,
  'deleted': 1,
};

Json row(String id, {String rid = 'r1', bool e2e = false}) => {
  'id': id,
  'rid': rid,
  'ts': 1000,
  'json': jsonEncode({
    '_id': id,
    'rid': rid,
    'msg': 'treść $id',
    'ts': '2026-01-01T00:00:00.000Z',
    'u': {'_id': 'u1', 'username': 'ala'},
  }),
  'e2e': e2e ? 0 : null,
};

/// Jak baza konta: przywrócenie wiadomości włącza archiwum (a z nim kopie plików w tle).
class _EnablingArchive extends FakeArchive {
  @override
  Future<int> restoreBatch(ArchiveBatch batch) async {
    if (batch.messages.isNotEmpty && !enabled) await setEnabled(enabled: true);
    return super.restoreBatch(batch);
  }
}

KeptFile kept(String key, String messageId) =>
    KeptFile(key: key, messageId: messageId, rid: 'r1', ts: DateTime.utc(2026));

void main() {
  late FakeArchive source;
  late MemoryKeptFiles sourceFiles;

  setUp(() {
    source = FakeArchive()
      ..exported = [
        ArchiveBatch(rooms: [room('r1'), room('r2')]),
        ArchiveBatch(messages: [row('m1'), row('m2'), row('m3', e2e: true)]),
        ArchiveBatch(messages: [row('m4', rid: 'r2')]),
      ];
    sourceFiles = MemoryKeptFiles()
      ..put(kept('/file-upload/a/obraz.png', 'm1'), List.filled(70000, 1))
      ..put(kept('/file-upload/b/tajny.pdf', 'm3'), [9, 9, 9]);
  });

  ArchiveTransfer transfer(
    FakeArchive archive, {
    KeptFiles? files,
    FileKeeper? keeper,
    Uri? at,
    String user = 'me',
  }) => ArchiveTransfer(
    archive: archive,
    server: at ?? server,
    userId: user,
    kept: files,
    keeper: keeper,
  );

  Future<Uint8List> export({bool files = false}) async {
    final out = BytesBuilder();
    await transfer(
      source,
      files: sourceFiles,
    ).export(password, files: files).forEach(out.add);
    return out.takeBytes();
  }

  Stream<List<int>> Function() reader(List<int> bytes) =>
      () => Stream.fromIterable([
        for (var i = 0; i < bytes.length; i += 4096)
          bytes.sublist(i, (i + 4096).clamp(0, bytes.length)),
      ]);

  Matcher fails(ArchiveTransferError error) => throwsA(
    isA<ArchiveTransferException>().having((e) => e.error, 'error', error),
  );

  test('zapis i przywrócenie na czystym profilu: porcje, kopie plików, także '
      'z pokoi szyfrowanych (szyfrogram: klucz odtwarza baza z treści '
      'wiadomości)', () async {
    final file = await export(files: true);
    expect(String.fromCharCodes(file.sublist(0, 8)), 'FLUTARCH');
    // Treść jest zaszyfrowana: ani wiadomości, ani adresów plików nie widać.
    expect(latin1.decode(file), isNot(contains('treść')));
    expect(latin1.decode(file), isNot(contains('obraz.png')));

    final target = FakeArchive();
    final targetFiles = MemoryKeptFiles();
    final phases = <RestorePhase>{};
    final result = await transfer(target, files: targetFiles).restore(
      reader(file),
      password,
      onProgress: (phase, _) => phases.add(phase),
    );
    expect(result, (messages: 4, files: 2, skipped: 0, locked: 0));
    expect(phases, {RestorePhase.checking, RestorePhase.restoring});
    expect(
      [for (final b in target.restored) b.toJson()],
      [for (final b in source.exported) b.toJson()],
    );
    expect(targetFiles.has('/file-upload/a/obraz.png'), isTrue);
    final secret = targetFiles.open('/file-upload/b/tajny.pdf')!;
    expect(await secret.body.expand((c) => c).toList(), [9, 9, 9]);
    final copy = targetFiles.open('/file-upload/a/obraz.png')!;
    expect(await copy.body.expand((c) => c).length, 70000);

    // Ponowne przywrócenie (wznowienie) niczego nie dodaje.
    expect(
      await transfer(
        target,
        files: targetFiles,
      ).restore(reader(file), password),
      (messages: 0, files: 0, skipped: 0, locked: 0),
    );
  });

  test('kopie tylko wiadomości z pliku, których to urządzenie nie zna jako '
      'usuniętych', () async {
    sourceFiles
      // Kopia została po wiadomości, której już nie ma w bazie.
      ..put(kept('/file-upload/c/usunieta.png', 'm9'), [5, 5])
      ..put(kept('/file-upload/d/m2.png', 'm2'), [6, 6]);
    source.missing = {'m9'};
    final target = FakeArchive()..missing = {'m2'};
    final targetFiles = MemoryKeptFiles();
    final result = await transfer(
      target,
      files: targetFiles,
    ).restore(reader(await export(files: true)), password);
    expect(result!.files, 2);
    expect([for (final f in targetFiles.entries) f.messageId], ['m1', 'm3']);
  });

  test('przywrócone kopie mieszczą się w limitach tego urządzenia, najnowsze '
      'pierwsze', () async {
    KeptFile at(String key, String id, int day) => KeptFile(
      key: key,
      messageId: id,
      rid: 'r1',
      ts: DateTime.utc(2026, 1, day),
    );
    sourceFiles
      ..put(at('/file-upload/c/nowszy.png', 'm2', 2), List.filled(60000, 2))
      ..put(at('/file-upload/d/duzy.png', 'm4', 3), List.filled(200000, 3));
    final target = FakeArchive()
      ..files = const KeptFilesSettings(
        mode: KeptFilesMode.all,
        maxBytes: 100000,
        maxFileBytes: 150000,
      );
    final targetFiles = MemoryKeptFiles();
    final result = await transfer(
      target,
      files: targetFiles,
    ).restore(reader(await export(files: true)), password);
    // Za duży plik pominięty, starszy obraz (70 000 B) nie mieści się obok nowszego,
    // a mały plik z pokoju szyfrowanego (3 B) tak. Wynik mówi o obu pominiętych.
    expect(result!.files, 2);
    expect(result.skipped, 2);
    expect([for (final f in targetFiles.entries) f.messageId], ['m2', 'm3']);
  });

  group('kopie większe niż limit jednego pliku: decyzja przed zapisem', () {
    late FakeArchive target;
    late MemoryKeptFiles targetFiles;
    late List<LargeFiles> asked;

    setUp(() {
      sourceFiles.put(
        kept('/file-upload/d/duzy.png', 'm4'),
        List.filled(200000, 3),
      );
      target = FakeArchive()
        ..files = const KeptFilesSettings(
          mode: KeptFilesMode.all,
          maxBytes: null,
          maxFileBytes: 150000,
        );
      targetFiles = MemoryKeptFiles();
      asked = [];
    });

    Future<RestoreSummary?> restore(bool? answer) async =>
        transfer(target, files: targetFiles).restore(
          reader(await export(files: true)),
          password,
          onLarge: (large) async {
            asked.add(large);
            // Pytanie przed zapisem: baza i kopie jeszcze bez zmian.
            expect(target.restored, isEmpty);
            expect(targetFiles.entries, isEmpty);
            return answer;
          },
        );

    test('przywrócenie mimo limitu zapisuje także duży plik', () async {
      final result = await restore(true);
      expect(asked, [(count: 1, bytes: 200000, limit: 150000)]);
      expect(result, (messages: 4, files: 3, skipped: 0, locked: 0));
      expect(targetFiles.has('/file-upload/d/duzy.png'), isTrue);
    });

    test('pominięcie: wynik liczy pominięte', () async {
      final result = await restore(false);
      expect(result, (messages: 4, files: 2, skipped: 1, locked: 0));
      expect(targetFiles.has('/file-upload/d/duzy.png'), isFalse);
    });

    test('zamknięcie pytania przerywa bez zmian', () async {
      expect(await restore(null), isNull);
      expect(target.restored, isEmpty);
      expect(targetFiles.entries, isEmpty);
    });

    test('bez dużych plików nie pyta', () async {
      target.files = const KeptFilesSettings(
        mode: KeptFilesMode.all,
        maxBytes: null,
        maxFileBytes: null,
      );
      expect((await restore(null))!.files, 3);
      expect(asked, isEmpty);
    });
  });

  test('kopie z opuszczonych pokoi szyfrowanych nie trafiają do pliku: inne '
      'urządzenie nie ma klucza pokoju', () async {
    source.locked = {'m3'};
    var locked = -1;
    final out = BytesBuilder();
    await transfer(source, files: sourceFiles)
        .export(password, files: true, onLocked: (count) => locked = count)
        .forEach(out.add);
    expect(locked, 1);
    final targetFiles = MemoryKeptFiles();
    final result = await transfer(
      FakeArchive(),
      files: targetFiles,
    ).restore(reader(out.takeBytes()), password);
    expect(result!.files, 1);
    expect(targetFiles.has('/file-upload/b/tajny.pdf'), isFalse);
  });

  test(
    'kopie z pokoju szyfrowanego, który trafia tu do opuszczonych, nie są '
    'przywracane: bez klucza pokoju się nie otworzą; wynik je liczy',
    () async {
      final file = await export(files: true);
      // Baza tego urządzenia po porcjach z pliku: pokój r1 nieznany, więc opuszczony.
      final target = FakeArchive()..locked = {'m3'};
      final targetFiles = MemoryKeptFiles();
      final result = await transfer(
        target,
        files: targetFiles,
      ).restore(reader(file), password);
      expect(result, (messages: 4, files: 1, skipped: 0, locked: 1));
      expect(targetFiles.has('/file-upload/a/obraz.png'), isTrue);
      expect(targetFiles.has('/file-upload/b/tajny.pdf'), isFalse);
    },
  );

  test('przywracanie podaje bazie chwilę zapisu pliku (stan pokoi z '
      'pliku)', () async {
    final at = DateTime.utc(2026, 3, 4, 5, 6);
    final out = BytesBuilder();
    await ArchiveTransfer(
      archive: source,
      server: server,
      userId: 'me',
      now: () => at,
    ).export(password).forEach(out.add);
    final target = FakeArchive();
    await transfer(target).restore(reader(out.takeBytes()), password);
    // Tylko zapis, nie sprawdzanie pliku.
    expect(target.restoreStarts, [at]);
  });

  test('kopia pliku idzie na dysk porcjami: odczyt pliku archiwum nie '
      'wyprzedza zapisu', () async {
    sourceFiles.put(
      kept('/file-upload/c/film.mp4', 'm2'),
      List.filled(4 << 20, 4),
    );
    final file = await export(files: true);
    var read = 0;
    final slow = _SlowKeptFiles(() => read);
    await transfer(FakeArchive(), files: slow).restore(
      reader(file),
      password,
      onProgress: (phase, bytes) {
        if (phase == RestorePhase.restoring) read = bytes;
      },
    );
    expect(slow.has('/file-upload/c/film.mp4'), isTrue);
    expect(slow.maxAhead, lessThan(512 * 1024));
  });

  test('błąd zapisu kopii przed odczytem treści kończy przywracanie błędem, '
      'nie zawiesza go', () async {
    final result = transfer(
      FakeArchive(),
      files: _BrokenKeptFiles(),
    ).restore(reader(await export(files: true)), password);
    await expectLater(result, throwsA(isA<FileSystemException>()));
  });

  test('bez kopii plików, gdy nie wybrano', () async {
    final target = MemoryKeptFiles();
    final result = await transfer(
      FakeArchive(),
      files: target,
    ).restore(reader(await export()), password);
    expect(result!.files, 0);
    expect(target.entries, isEmpty);
  });

  group('zły plik: jasny błąd i żadnej zmiany', () {
    late FakeArchive target;
    late MemoryKeptFiles targetFiles;

    setUp(() {
      target = FakeArchive();
      targetFiles = MemoryKeptFiles();
    });

    Future<void> expectFails(
      List<int> file,
      ArchiveTransferError error, {
      String pass = password,
      Uri? at,
      String user = 'me',
    }) async {
      await expectLater(
        transfer(
          target,
          files: targetFiles,
          at: at,
          user: user,
        ).restore(reader(file), pass),
        fails(error),
      );
      expect(target.restored, isEmpty);
      expect(targetFiles.entries, isEmpty);
    }

    test('złe hasło', () async {
      await expectFails(
        await export(files: true),
        ArchiveTransferError.wrongPassword,
        pass: 'inne',
      );
    });

    test('inne konto albo serwer', () async {
      final file = await export(files: true);
      await expectFails(file, ArchiveTransferError.otherAccount, user: 'ktoś');
      await expectFails(
        file,
        ArchiveTransferError.otherAccount,
        at: Uri.parse('https://inny.example'),
      );
    });

    test('obcy plik', () async {
      await expectFails(
        utf8.encode('{"rooms": []}'),
        ArchiveTransferError.notArchive,
      );
      await expectFails(const [], ArchiveTransferError.notArchive);
    });

    test('uszkodzenie pod koniec: wcześniejsze porcje też nie trafiają do '
        'bazy', () async {
      final file = await export(files: true);
      final damaged = Uint8List.fromList(file)..[file.length - 20] ^= 1;
      await expectFails(damaged, ArchiveTransferError.corrupted);
      await expectFails(
        file.sublist(0, file.length - 100),
        ArchiveTransferError.corrupted,
      );
    });

    // Plik poprawnie zaszyfrowany tym hasłem, ale z treścią nie z tej aplikacji.
    Future<List<int>> sealed(List<List<int>> records) async {
      final out = BytesBuilder();
      await sealStream(Stream.fromIterable(records), password).forEach(out.add);
      return out.takeBytes();
    }

    List<int> record(int kind, Object payload) {
      final bytes = payload is List<int>
          ? payload
          : utf8.encode(jsonEncode(payload));
      return [
        kind,
        ...(ByteData(4)..setUint32(0, bytes.length)).buffer.asUint8List(),
        ...bytes,
      ];
    }

    final meta = {'format': 1, 'server': '$server', 'userId': 'me'};

    test(
      'bez zakończenia, ze złą liczbą wiadomości albo złym wierszem',
      () async {
        final batch = ArchiveBatch(messages: [row('m1')]).toJson();
        await expectFails(
          await sealed([record(1, meta), record(2, batch)]),
          ArchiveTransferError.corrupted,
        );
        await expectFails(
          await sealed([
            record(1, meta),
            record(2, batch),
            record(6, {'rooms': 0, 'messages': 2, 'files': 0}),
          ]),
          ArchiveTransferError.corrupted,
        );
        await expectFails(
          await sealed([
            record(1, meta),
            record(2, {
              'messages': [
                {'id': 'm1', 'rid': 'r1', 'ts': 1, 'json': 'nie json'},
              ],
            }),
            record(6, {'rooms': 0, 'messages': 1, 'files': 0}),
          ]),
          ArchiveTransferError.corrupted,
        );
      },
    );

    test('rekord większy niż dopuszczalny', () async {
      await expectFails(
        await sealed([
          record(1, meta),
          [2, 0xff, 0xff, 0xff, 0xff],
        ]),
        ArchiveTransferError.corrupted,
      );
    });

    test('nowsza wersja formatu', () async {
      await expectFails(
        await sealed([
          record(1, {...meta, 'format': 2}),
        ]),
        ArchiveTransferError.unsupported,
      );
    });
  });

  test('przerwane przywracanie kończy ponowne przywrócenie tego samego '
      'pliku', () async {
    final file = await export();
    final target = _FailingArchive()..failAt = 2;
    await expectLater(
      transfer(target).restore(reader(file), password),
      throwsA(isA<RcNetworkException>()),
    );
    expect(target.restoredIds, {'m1', 'm2', 'm3'});
    final result = await transfer(target).restore(reader(file), password);
    expect(result!.messages, 1);
    expect(target.restoredIds, {'m1', 'm2', 'm3', 'm4'});
  });

  test('kopie w tle czekają do końca przywracania: plik z archiwum nie jest '
      'pobierany drugi raz z serwera', () async {
    final urls = ServerMediaUrls(server);
    const link = '/file-upload/a/obraz.png';
    final key = ServerMediaUrls.cacheKey(urls.file(link)!);
    sourceFiles = MemoryKeptFiles()
      ..put(kept(key, 'm1'), List.filled(70000, 1));
    final file = await export(files: true);

    final target = _EnablingArchive()
      ..files = const KeptFilesSettings(
        mode: KeptFilesMode.all,
        maxBytes: null,
        maxFileBytes: null,
      )
      ..withFiles = [
        Message(
          id: 'm1',
          rid: 'r1',
          ts: DateTime.utc(2026),
          author: const UserRef(id: 'u1'),
          attachments: const [Attachment(type: 'file', titleLink: link)],
        ),
      ];
    final targetFiles = MemoryKeptFiles();
    final network = FakeMediaClient()
      ..serve(urls.file(link)!, FakeMedia(List.filled(70000, 2)));
    final keeper = FileKeeper(
      archive: target,
      kept: targetFiles,
      network: network,
      urls: urls,
      delay: Duration.zero,
    )..start();
    addTearDown(keeper.stop);

    // Wolny odczyt pliku (jak z dużego pliku na telefonie): kopie w tle mają czas ruszyć.
    Stream<List<int>> slow() => reader(file)().asyncMap((chunk) async {
      await Future<void>.delayed(const Duration(milliseconds: 1));
      return chunk;
    });
    final result = await transfer(
      target,
      files: targetFiles,
      keeper: keeper,
    ).restore(slow, password);
    expect(result!.files, 1);
    for (var i = 0; i < 200; i++) {
      await Future<void>.delayed(Duration.zero);
    }
    expect(network.requests, isEmpty);
    final copy = targetFiles.open(key)!;
    expect(await copy.body.expand((c) => c).toSet(), {1});
  });
}

/// Zapis porcji numer [failAt] (od zera) raz kończy się błędem sieci/dysku.
class _FailingArchive extends FakeArchive {
  int? failAt;
  int _count = 0;

  @override
  Future<int> restoreBatch(ArchiveBatch batch) async {
    if (_count++ == failAt) {
      failAt = null;
      throw const RcNetworkException('przerwano');
    }
    return super.restoreBatch(batch);
  }
}

/// Wolny dysk: każda porcja kopii zapisuje się z opóźnieniem. [maxAhead]: o ile najwięcej
/// odczyt pliku archiwum wyprzedził zapis kopii.
class _SlowKeptFiles extends MemoryKeptFiles {
  _SlowKeptFiles(this._read);

  final int Function() _read;
  int maxAhead = 0;

  @override
  Future<KeptFile> keep(
    KeptFile file,
    Stream<List<int>> body, {
    int? maxBytes,
    String? contentType,
  }) {
    var written = 0;
    return super.keep(
      file,
      body.asyncMap((chunk) async {
        await Future<void>.delayed(const Duration(milliseconds: 1));
        written += chunk.length;
        maxAhead = max(maxAhead, _read() - written);
        return chunk;
      }),
      maxBytes: maxBytes,
      contentType: contentType,
    );
  }
}

/// Dysk pełny: zapis kopii kończy się błędem, zanim przeczyta treść.
class _BrokenKeptFiles extends MemoryKeptFiles {
  @override
  Future<KeptFile> keep(
    KeptFile file,
    Stream<List<int>> body, {
    int? maxBytes,
    String? contentType,
  }) async => throw const FileSystemException('brak miejsca');
}
