import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:test/test.dart';

import 'support/harness.dart';

/// Szkice pól wiadomości, przerwane wysyłki plików i lista pobrań w bazie konta.
void main() {
  late Directory dir;
  late File file;
  final opened = <Harness>[];

  setUp(() async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    dir = await Directory.systemTemp.createTemp('rc_data_drafts');
    file = File('${dir.path}/konto.sqlite');
  });

  tearDown(() async {
    for (final h in opened) {
      await h.dispose();
    }
    opened.clear();
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = false;
    await dir.delete(recursive: true);
  });

  Harness open() {
    final h = Harness(executor: NativeDatabase(file));
    opened.add(h);
    return h;
  }

  Future<void> close(Harness h) async {
    opened.remove(h);
    expect(h.errors, isEmpty);
    await h.dispose();
  }

  test('szkice zostają po ponownym otwarciu, usunięty znika', () async {
    final h = open();
    expect(await h.account.readDrafts(), isEmpty);
    h.account
      ..saveDraft('R1', (text: 'w pokoju', base: null))
      ..saveDraft('R1/T1', (text: 'w wątku', base: 'z serwera'))
      ..saveDraft('R2', (text: 'chwilowy', base: null))
      ..saveDraft('R2', null);
    await close(h);
    final again = open();
    expect(await again.account.readDrafts(), {
      'R1': (text: 'w pokoju', base: null),
      'R1/T1': (text: 'w wątku', base: 'z serwera'),
    });
  });

  test('wylogowanie usuwa szkice', () async {
    final h = open();
    h.account.saveDraft('R1', (text: 'tajne', base: null));
    await h.account.readDrafts();
    await h.account.wipe();
    expect(await h.account.readDrafts(), isEmpty);
    // Spóźniony zapis po wylogowaniu niczego nie przywraca.
    h.account.saveDraft('R1', (text: 'tajne', base: null));
    expect(await h.account.readDrafts(), isEmpty);
    await close(h);
    expect(await open().account.readDrafts(), isEmpty);
  });

  test(
    'przerwane wysyłki zostają po ponownym otwarciu, wylogowanie je usuwa',
    () async {
      final h = open();
      h.account
        ..savePendingUpload('U1', {'rid': 'R1', 'path': 'plik.pdf'})
        ..savePendingUpload('U2', {'rid': 'R1'})
        ..savePendingUpload('U2', null);
      await close(h);
      final again = open();
      expect(await again.account.readPendingUploads(), {
        'U1': {'rid': 'R1', 'path': 'plik.pdf'},
      });
      // Szkice i wysyłki to osobne rodzaje wpisów.
      expect(await again.account.readDrafts(), isEmpty);
      await again.account.wipe();
      expect(await again.account.readPendingUploads(), isEmpty);
    },
  );

  test(
    'lista pobrań zostaje po ponownym otwarciu, wylogowanie ją usuwa',
    () async {
      final h = open();
      h.account
        ..saveDownload('D1', {'name': 'tajny-plan.txt', 'state': 'done'})
        ..saveDownload('D2', {'name': 'chwilowy.txt'})
        ..saveDownload('D2', null);
      await close(h);
      final again = open();
      expect(await again.account.readDownloads(), {
        'D1': {'name': 'tajny-plan.txt', 'state': 'done'},
      });
      expect(await again.account.readPendingUploads(), isEmpty);
      await again.account.wipe();
      expect(await again.account.readDownloads(), isEmpty);
      again.account.saveDownload('D3', {'name': 'po wylogowaniu'});
      expect(await again.account.readDownloads(), isEmpty);
      await close(again);
      // Nazwa pliku nie zostaje w pliku bazy (bezpieczne usuwanie stron).
      final raw = await file.readAsBytes();
      expect(String.fromCharCodes(raw).contains('tajny-plan'), isFalse);
    },
  );
}
