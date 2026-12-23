// ARC-04: plik archiwum konta (zapis, przywrócenie, odporność na złe pliki).

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutchat/src/local_search/archive_transfer.dart';
import 'package:flutchat/src/media/kept_files.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_e2ee/rc_e2ee.dart';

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
    Uri? at,
    String user = 'me',
  }) => ArchiveTransfer(
    archive: archive,
    server: at ?? server,
    userId: user,
    kept: files,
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

  test('zapis i przywrócenie na czystym profilu: porcje, kopie plików bez '
      'plików z pokoi szyfrowanych', () async {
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
    expect(result, (messages: 4, files: 1));
    expect(phases, {RestorePhase.checking, RestorePhase.restoring});
    expect(
      [for (final b in target.restored) b.toJson()],
      [for (final b in source.exported) b.toJson()],
    );
    expect(targetFiles.has('/file-upload/a/obraz.png'), isTrue);
    expect(targetFiles.has('/file-upload/b/tajny.pdf'), isFalse);
    final copy = targetFiles.open('/file-upload/a/obraz.png')!;
    expect(await copy.body.expand((c) => c).length, 70000);

    // Ponowne przywrócenie (wznowienie) niczego nie dodaje.
    expect(
      await transfer(
        target,
        files: targetFiles,
      ).restore(reader(file), password),
      (messages: 0, files: 0),
    );
  });

  test('bez kopii plików, gdy nie wybrano', () async {
    final target = MemoryKeptFiles();
    final result = await transfer(
      FakeArchive(),
      files: target,
    ).restore(reader(await export()), password);
    expect(result.files, 0);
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
    expect(result.messages, 1);
    expect(target.restoredIds, {'m1', 'm2', 'm3', 'm4'});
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
