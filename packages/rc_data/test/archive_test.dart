import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_data/rc_data.dart';
import 'package:rc_data/src/db/database.dart';
import 'package:test/test.dart';

import 'support/harness.dart';

/// Polityka przechowywania serwera: kanały, limit 10 s (czas atrapy w milisekundach).
const retention = <String, Object?>{
  'RetentionPolicy_Enabled': true,
  'RetentionPolicy_AppliesToChannels': true,
  'RetentionPolicy_TTL_Channels': 10000,
};

const maxAge = 10000;

const file = Attachment(type: 'file', title: 'raport.pdf', titleLink: '/f');

void main() {
  late Harness h;

  tearDown(() async {
    expect(h.errors, isEmpty);
    await h.dispose();
  });

  /// Archiwum włączone, a pokój `r1` wyłączony z pobierania (ARC-07): wiadomości zachowuje
  /// tylko archiwum, bez uzgadniania przez pobieranie.
  Future<void> enableWithoutDownload() async {
    await h.account.archive.setRoomExcluded('r1', excluded: true);
    await h.account.archive.setEnabled(enabled: true);
  }

  /// Pokój `r1` z trzema starymi wiadomościami, otwarty, a potem czas mija ponad limit
  /// i pojawia się nowa wiadomość.
  Future<void> oldRoom({bool archive = true}) async {
    h.server.addRoom('r1');
    for (final text in ['stara 1', 'stara 2', 'stara 3']) {
      h.server.post('r1', text);
    }
    if (archive) await enableWithoutDownload();
    await h.connect();
    await h.messages.openRoom('r1');
    await h.idle();
    h.server.clock += 2 * maxAge;
    h.server.post('r1', 'nowa');
    await h.idle();
  }

  /// Czyszczenie po terminie: jak zadanie serwera, granica = teraz - limit.
  Future<List<String>> pruneOld({bool filesOnly = false}) async {
    final ids = h.server.prune(
      'r1',
      before: ms(h.server.clock - maxAge),
      filesOnly: filesOnly,
    );
    await h.idle();
    return ids;
  }

  test(
    'NAP-36: czyszczenie samych plików zastępuje załącznik, wiadomość zostaje',
    () async {
      h = Harness(settings: retention);
      h.server.addRoom('r1');
      final m = h.server.post('r1', 'z plikiem');
      h.server.messages[m.id] = m.copyWith(
        attachments: const [file],
        files: const [MessageFile(id: 'f1', name: 'raport.pdf')],
      );
      await h.connect();
      await h.messages.openRoom('r1');
      await h.idle();
      expect((await h.local(m.id))!.files, hasLength(1));

      h.server.clock += 2 * maxAge;
      final ids = await pruneOld(filesOnly: true);
      expect(ids, [m.id]);

      final local = (await h.local(m.id))!;
      expect(local.text, 'z plikiem');
      expect(local.files, isEmpty);
      expect(local.attachments.single.type, 'removed-file');
      expect(local.archivedAt, isNull);
      expect(await h.timelineTexts('r1'), ['z plikiem']);
    },
  );

  group('ARC-03 kopie plików', () {
    Future<Message> withFile() async {
      h.server.addRoom('r1');
      final m = h.server.post('r1', 'z plikiem');
      h.server.messages[m.id] = m.copyWith(
        attachments: const [file],
        files: const [MessageFile(id: 'f1', name: 'raport.pdf')],
      );
      return m;
    }

    test('przy archiwum czyszczenie samych plików zachowuje dawne załączniki, '
        'a serwer ich nie podmieni', () async {
      h = Harness(settings: retention);
      final m = await withFile();
      await h.account.archive.setEnabled(enabled: true);
      await h.connect();
      await h.messages.openRoom('r1');
      await h.idle();

      h.server.clock += 2 * maxAge;
      await pruneOld(filesOnly: true);
      var local = (await h.local(m.id))!;
      expect(local.attachments.single.type, 'removed-file');
      expect(local.prunedAttachments, [file]);

      // Nowa wersja z serwera (edycja) i podrobione pole od serwera: dawne załączniki zostają
      // takie, jakie zna urządzenie.
      final edited = h.server.edit(m.id, 'z plikiem, poprawione');
      await h.idle();
      h.realtime.serverEvent(
        MessageChanged(
          edited.copyWith(
            prunedAttachments: const [
              Attachment(type: 'file', titleLink: '/x'),
            ],
          ),
        ),
      );
      await h.idle();
      local = (await h.local(m.id))!;
      expect(local.text, 'z plikiem, poprawione');
      expect(local.prunedAttachments, [file]);
    });

    test('pliki usunięte, gdy pokoju nikt nie obserwował: dawne załączniki '
        'zostają po pobraniu nowej wersji', () async {
      h = Harness(settings: retention);
      final m = await withFile();
      await h.account.archive.setEnabled(enabled: true);
      await h.connect();
      await h.messages.openRoom('r1');
      await h.idle();
      await h.messages.closeRoom('r1');
      await h.idle();

      // Serwer zastępuje plik bez zdarzenia dla tego klienta i bez zmiany `_updatedAt`.
      h.server.messages[m.id] = h.server.messages[m.id]!.copyWith(
        files: const [],
        attachments: const [
          Attachment(type: 'removed-file', text: 'Plik usunięty'),
        ],
      );
      await h.messages.openRoom('r1');
      await h.idle();
      final local = (await h.local(m.id))!;
      expect(local.attachments.single.type, 'removed-file');
      expect(local.prunedAttachments, [file]);
    });

    test(
      'bez archiwum dawnych załączników nie ma, a serwer ich nie poda',
      () async {
        h = Harness(settings: retention);
        final m = await withFile();
        h.server.messages[m.id] = h.server.messages[m.id]!.copyWith(
          prunedAttachments: const [file],
        );
        await h.connect();
        await h.messages.openRoom('r1');
        await h.idle();
        expect((await h.local(m.id))!.prunedAttachments, isNull);

        h.server.clock += 2 * maxAge;
        await pruneOld(filesOnly: true);
        expect((await h.local(m.id))!.prunedAttachments, isNull);
      },
    );

    test('wiadomości z plikami od najnowszej, stronami, także z archiwum; '
        'usunięte ręcznie', () async {
      h = Harness(settings: retention);
      h.server.addRoom('r1');
      final ids = <String>[];
      for (final text in ['a', 'b', 'c']) {
        final m = h.server.post('r1', text);
        h.server.messages[m.id] = m.copyWith(attachments: const [file]);
        ids.add(m.id);
      }
      h.server.post('r1', 'bez pliku');
      await h.account.archive.setEnabled(enabled: true);
      await h.connect();
      await h.messages.openRoom('r1');
      await h.idle();
      h.server.clock += 2 * maxAge;
      h.server.post('r1', 'nowa');
      await h.idle();

      final archive = h.account.archive;
      final first = await archive.messagesWithFiles(limit: 2);
      expect([for (final m in first.messages) m.text], ['c', 'b']);
      final second = await archive.messagesWithFiles(
        next: first.next,
        limit: 2,
      );
      expect([for (final m in second.messages) m.text], ['a']);
      expect(second.next, isNull);

      // Usunięta przez serwer po terminie zostaje w archiwum, usunięta ręcznie znika.
      h.server.prune(
        'r1',
        before: ms(h.server.clock - maxAge),
        keep: (m) => m.id != ids[0],
      );
      h.server.remove(ids[1]);
      await h.idle();
      expect(await archive.missingMessages({...ids, 'nieznana'}), {
        ids[1],
        'nieznana',
      });
      final all = await archive.messagesWithFiles();
      expect([for (final m in all.messages) m.text], ['c', 'a']);
      expect(all.messages.last.archivedAt, isNotNull);
    });

    test('kopie plików opuszczonego pokoju zostają; po usunięciu jego historii '
        '(bez znaczników usunięcia) są do usunięcia', () async {
      h = Harness(settings: retention);
      final m = await withFile();
      final old = h.server.post('r1', 'stara');
      h.server.addRoom('r2');
      final other = h.server.post('r2', 'w innym pokoju');
      await h.account.archive.setEnabled(enabled: true);
      await h.connect();
      await h.messages.openRoom('r1');
      await h.messages.openRoom('r2');
      await h.idle();
      final archive = h.account.archive;
      expect(await archive.missingMessages({m.id, old.id, other.id}), isEmpty);

      h.server.kick('r1');
      await h.idle();
      expect(await h.local(m.id), isNotNull);
      expect(await archive.missingMessages({m.id, old.id, other.id}), isEmpty);

      // Usunięcie historii kasuje dane pokoju razem ze znacznikami usunięcia.
      await archive.deleteLeftRoom('r1');
      await h.idle();
      expect(await h.local(m.id), isNull);
      expect(await archive.missingMessages({m.id, old.id, other.id}), {
        m.id,
        old.id,
      });
    });

    test('ustawienia: domyślnie wyłączone, zmiana i odczyt', () async {
      h = Harness();
      final archive = h.account.archive;
      expect(
        await archive.watchFileSettings().first,
        const KeptFilesSettings(),
      );
      const changed = KeptFilesSettings(
        mode: KeptFilesMode.images,
        maxBytes: null,
        maxFileBytes: 10,
      );
      await archive.setFileSettings(changed);
      expect(await archive.watchFileSettings().first, changed);
      expect(
        KeptFilesSettings.fromJson(const {'mode': 'zły', 'maxBytes': -1}),
        const KeptFilesSettings(),
      );
    });
  });

  group('ARC-01 archiwum', () {
    test('bez archiwum czyszczenie po terminie usuwa jak dotąd', () async {
      h = Harness(settings: retention);
      await oldRoom(archive: false);
      await pruneOld();
      expect(await h.timelineTexts('r1'), ['nowa']);
      expect(await h.stored('r1'), hasLength(1));
    });

    test('z archiwum wiadomości usunięte po terminie zostają, oznaczone, w kolejności', () async {
      h = Harness(settings: retention);
      await oldRoom();
      final ids = await pruneOld();
      expect(ids, hasLength(3));
      expect(h.server.roomMessages('r1'), hasLength(1));

      final timeline = await h.timeline('r1');
      expect(
        [for (final m in timeline) m.text],
        ['nowa', 'stara 3', 'stara 2', 'stara 1'],
      );
      expect(
        [for (final m in timeline) m.archivedAt != null],
        [false, true, true, true],
      );

      // Kolejne uzupełnienia (zmiany, kosz, pełne pobranie) ich nie usuwają.
      h.realtime.disconnect();
      h.server.clock += maxAge;
      h.server.post('r1', 'po przerwie');
      h.realtime.connect();
      await h.idle();
      expect(await h.timelineTexts('r1'), [
        'po przerwie',
        'nowa',
        'stara 3',
        'stara 2',
        'stara 1',
      ]);
    });

    test('ręczne usunięcia zawsze znikają', () async {
      h = Harness(settings: retention);
      await oldRoom();
      final old = h.server.roomMessages('r1').where((m) => m.text != 'nowa');
      final [first, second, third] = old.toList()
        ..sort((a, b) => a.ts.compareTo(b.ts));

      // Autor albo moderator: jedna wiadomość, choć starsza niż limit.
      h.server.remove(first.id);
      // Czyszczenie przez administratora: zdarzenie bez kryteriów zadania.
      h.server.removeMany('r1', [second.id]);
      // Moderacja zgłoszeń (`deleteReportedMessages`): tylko `$gt` od teraz.
      h.server.messages.remove(third.id);
      h.realtime.serverEvent(
        MessagesDeleted('r1', ids: [third.id], after: ms(h.server.clock)),
      );
      await h.idle();
      expect(await h.timelineTexts('r1'), ['nowa']);
    });

    test(
      'czyszczenie ręczne z datami do dawna nie jest archiwizowane',
      () async {
        h = Harness(settings: retention);
        await oldRoom();
        final ids = [
          for (final m in h.server.roomMessages('r1'))
            if (m.text != 'nowa') m.id,
        ];
        for (final id in ids) {
          h.server.messages.remove(id);
        }
        // `rooms.cleanHistory` z wybranym zakresem: granica daleko od „teraz - limit”.
        h.realtime.serverEvent(
          MessagesDeleted(
            'r1',
            ids: ids,
            after: ms(0),
            before: ms(h.server.clock - maxAge),
          ),
        );
        await h.idle();
        expect(await h.timelineTexts('r1'), ['nowa']);
      },
    );

    test('czyszczenie przez administratora do granicy polityki znika (domyślny początek)', () async {
      h = Harness(settings: retention);
      await oldRoom();
      final ids = [
        for (final m in h.server.roomMessages('r1'))
          if (m.text != 'nowa') m.id,
      ];
      for (final id in ids) {
        h.server.messages.remove(id);
      }
      // Formularz czyszczenia: początek domyślny (0001-01-01 00:00 w strefie przeglądarki,
      // tu UTC+1), bez „włącznie”, koniec wybrany akurat na „teraz - limit”.
      h.realtime.serverEvent(
        MessagesDeleted(
          'r1',
          ids: ids,
          after: DateTime.utc(0, 12, 31, 23),
          before: ms(h.server.clock - maxAge),
        ),
      );
      await h.idle();
      expect(await h.timelineTexts('r1'), ['nowa']);
    });

    test(
      'kosz po przerwie: po terminie do archiwum, nowsze usunięte',
      () async {
        h = Harness(settings: retention);
        await oldRoom();
        h.realtime.disconnect();
        final fresh = h.server.post('r1', 'świeża');
        h.server.prune('r1', before: ms(h.server.clock - maxAge));
        h.server.remove(fresh.id);
        h.realtime.connect();
        await h.idle();
        expect(await h.timelineTexts('r1'), [
          'nowa',
          'stara 3',
          'stara 2',
          'stara 1',
        ]);
      },
    );

    test('limitu nie da się ustalić: zwykłe usunięcie', () async {
      h = Harness();
      await oldRoom();
      await pruneOld();
      expect(await h.timelineTexts('r1'), ['nowa']);
    });

    test('własna polityka pokoju (overrideGlobal, dni)', () async {
      h = Harness(settings: const {'RetentionPolicy_Enabled': true});
      h.server.addRoom('r1');
      h.server.changeRoom(
        'r1',
        (room) => room.copyWith(
          retention: const {
            'enabled': true,
            'overrideGlobal': true,
            'maxAge': 1,
          },
        ),
      );
      h.server.post('r1', 'stara');
      await h.account.archive.setEnabled(enabled: true);
      await h.connect();
      await h.messages.openRoom('r1');
      await h.idle();
      h.server.clock += const Duration(days: 2).inMilliseconds;
      h.server.post('r1', 'nowa');
      h.server.prune(
        'r1',
        before: ms(h.server.clock - const Duration(days: 1).inMilliseconds),
      );
      await h.idle();
      expect(await h.timelineTexts('r1'), ['nowa', 'stara']);
    });

    test('własna polityka pokoju bez excludePinned nie usuwa przypiętych (domyślnie serwera)', () async {
      h = Harness(settings: const {'RetentionPolicy_Enabled': true});
      h.server.addRoom('r1');
      h.server.changeRoom(
        'r1',
        (room) => room.copyWith(
          retention: const {
            'enabled': true,
            'overrideGlobal': true,
            'maxAge': 1,
          },
        ),
      );
      final pinned = h.server.post('r1', 'przypięta');
      h.server.messages[pinned.id] = pinned.copyWith(pinned: true);
      await h.account.archive.setEnabled(enabled: true);
      await h.connect();
      await h.messages.openRoom('r1');
      await h.idle();
      h.server.clock += const Duration(days: 2).inMilliseconds;
      h.server.post('r1', 'nowa');
      await h.idle();

      // Zadanie serwera pomija przypięte (`excludePinned` domyślnie włączone), więc
      // usunięcie w przerwie połączenia jest ręczne.
      h.realtime.disconnect();
      h.server.remove(pinned.id);
      h.realtime.connect();
      await h.idle();
      expect(await h.local(pinned.id), isNull);
    });

    test(
      'przypięte i wątki zostają poza archiwum, gdy polityka ich nie usuwa',
      () async {
        h = Harness(
          settings: {...retention, 'RetentionPolicy_DoNotPrunePinned': true},
        );
        await oldRoom();
        final pinned = h.server
            .roomMessages('r1')
            .firstWhere((m) => m.text == 'stara 1');
        final updated = pinned.copyWith(
          pinned: true,
          updatedAt: h.server.tick(),
        );
        h.server.messages[pinned.id] = updated;
        h.realtime.serverEvent(MessageChanged(updated));
        await h.idle();
        // Zdarzenie podaje też przypiętą (np. starszy serwer): nie trafia do archiwum.
        h.server.messages.remove(pinned.id);
        h.realtime.serverEvent(
          MessagesDeleted(
            'r1',
            ids: [pinned.id],
            after: DateTime.utc(1),
            before: ms(h.server.clock - maxAge),
            inclusive: true,
          ),
        );
        await h.idle();
        expect(await h.local(pinned.id), isNull);
        expect(await h.timelineTexts('r1'), ['nowa', 'stara 3', 'stara 2']);
      },
    );

    test('przeżywa pobranie pokoju od nowa i wyłączenie archiwum', () async {
      h = Harness(settings: retention);
      await oldRoom();
      await pruneOld();
      await h.messages.closeRoom('r1');
      // Czyszczenie bez listy w nieotwartym pokoju: pokój pobierany od nowa.
      h.realtime.emit(const MessagesDeleted('r1'));
      await h.idle();
      expect(await h.roomSync('r1'), isNull);
      expect(await h.stored('r1'), hasLength(3));

      await h.messages.openRoom('r1');
      await h.idle();
      // Historia serwera kończy się na pierwszej stronie, dalej jest archiwum.
      expect(await h.timelineTexts('r1'), [
        'nowa',
        'stara 3',
        'stara 2',
        'stara 1',
      ]);
      expect(await h.messages.loadOlder('r1'), isFalse);

      // Wyłączenie nie usuwa zebranych; robi to dopiero wyczyszczenie archiwum.
      await h.account.archive.setEnabled(enabled: false);
      expect(await h.stored('r1'), hasLength(4));
      await h.account.archive.clearArchived();
      expect(await h.timelineTexts('r1'), ['nowa']);
    });

    group('po długiej przerwie wiadomość usunięta ręcznie przed terminem nie '
        'trafia do archiwum (kosz serwera)', () {
      /// Pokój z wiadomością, którą autor usunie w przerwie, i dwiema, które serwer
      /// usunie po terminie.
      /// [removed]: tyle innych wiadomości usuniętych jeszcze przed pobraniem pokoju (kosz
      /// ma je przed usunięciami z przerwy).
      Future<Message> room({
        SyncConfig config = fastConfig,
        int removed = 0,
      }) async {
        h = Harness(settings: retention, config: config);
        h.server.addRoom('r1');
        final manual = h.server.post('r1', 'usunięta ręcznie');
        h.server.post('r1', 'stara 1');
        h.server.post('r1', 'stara 2');
        for (var i = 0; i < removed; i++) {
          h.server.remove(h.server.post('r1', 'wcześniej usunięta $i').id);
        }
        await enableWithoutDownload();
        await h.connect();
        await h.messages.openRoom('r1');
        await h.idle();
        return manual;
      }

      /// Przerwa: usunięcie ręczne przed terminem, potem nowe wiadomości i czyszczenie
      /// serwera po terminie. Zdarzenia nie docierają.
      Future<void> gap(Message manual, {int posts = 1}) async {
        h.server.remove(manual.id);
        h.server.clock += 2 * maxAge;
        for (var i = 0; i < posts; i++) {
          h.server.post('r1', 'nowa $i');
        }
        h.server.prune('r1', before: ms(h.server.clock - maxAge));
      }

      Future<List<String>> archived() async => [
        for (final m in await h.stored('r1'))
          if (m.archivedAt != null) m.text,
      ]..sort();

      test('pokój nieotwarty pobierany od nowa', () async {
        final manual = await room();
        await h.messages.closeRoom('r1');
        await gap(manual);
        h.realtime.emit(const MessagesDeleted('r1'));
        await h.idle();
        expect(await h.local(manual.id), isNull);
        expect(await archived(), ['stara 1', 'stara 2']);
      });

      test('kosz przeglądany od znacznika usunięć pokoju: starsze usunięcia, '
          'które urządzenie już zna, nie zabierają limitu stron', () async {
        final manual = await room(
          removed: 4,
          config: const SyncConfig(
            overlap: Duration(milliseconds: 1),
            retryDelay: Duration(milliseconds: 5),
            roomWatchWait: Duration(milliseconds: 50),
            backgroundSyncRequests: 1000,
            maxSyncPages: 1,
            syncPageSize: 2,
          ),
        );
        // Urządzenie zna usunięcia do teraz, jak po uzgodnieniu w trakcie pracy.
        await (h.db.update(
          h.db.roomSyncStates,
        )..where((s) => s.rid.equals('r1'))).write(
          RoomSyncStatesCompanion(deletedCursor: Value(h.server.clock)),
        );
        h.realtime.disconnect();
        await gap(manual, posts: 5);
        h.realtime.connect();
        await h.idle();
        expect(await h.local(manual.id), isNull);
        expect(await archived(), ['stara 1', 'stara 2']);
      });

      test('za dużo zmian: pokój pobierany od nowa', () async {
        final manual = await room(
          config: const SyncConfig(
            retryDelay: Duration(milliseconds: 5),
            roomWatchWait: Duration(milliseconds: 50),
            backgroundSyncRequests: 1000,
            maxSyncPages: 1,
            syncPageSize: 2,
          ),
        );
        h.realtime.disconnect();
        await gap(manual, posts: 5);
        h.realtime.connect();
        await h.idle();
        expect(await h.local(manual.id), isNull);
        expect(await archived(), ['stara 1', 'stara 2']);
        expect(await h.timelineTexts('r1'), [
          for (var i = 4; i >= 0; i--) 'nowa $i',
          'stara 2',
          'stara 1',
        ]);
      });
    });

    test(
      'stronicowanie łączy historię serwera z archiwum bez luk i dubli',
      () async {
        h = Harness(
          settings: retention,
          config: const SyncConfig(
            retryDelay: Duration(milliseconds: 5),
            roomWatchWait: Duration(milliseconds: 50),
            historyPageSize: 4,
          ),
        );
        h.server.addRoom('r1');
        for (var i = 0; i < 10; i++) {
          h.server.post('r1', 'a$i');
        }
        await enableWithoutDownload();
        await h.connect();
        await h.messages.openRoom('r1');
        await h.idle();
        while (await h.messages.loadOlder('r1')) {}
        h.server.clock += 2 * maxAge;
        for (var i = 0; i < 10; i++) {
          h.server.post('r1', 'b$i');
        }
        await pruneOld();

        // Od nowa, jak po długiej przerwie: oś zaczyna od najnowszej strony serwera.
        await h.messages.closeRoom('r1');
        h.realtime.emit(const MessagesDeleted('r1'));
        await h.idle();
        await h.messages.openRoom('r1');
        await h.idle();
        final lengths = [(await h.timeline('r1')).length];
        while (await h.messages.loadOlder('r1')) {
          lengths.add((await h.timeline('r1')).length);
        }
        expect(await h.timelineTexts('r1'), [
          for (var i = 9; i >= 0; i--) 'b$i',
          for (var i = 9; i >= 0; i--) 'a$i',
        ]);
        // Kilka stron, każda dokłada wiadomości: archiwum też idzie stronami.
        expect(lengths.length, greaterThan(3));
        for (var i = 1; i < lengths.length; i++) {
          expect(lengths[i], greaterThan(lengths[i - 1]));
        }
      },
    );

    group('druga karta przeglądarki (wspólna baza)', () {
      /// Konto [h] i druga karta na tej samej bazie; zdarzenia serwera dostaje [h].
      Future<Harness> twoTabs() async {
        final dir = await Directory.systemTemp.createTemp('rc_data_tabs');
        addTearDown(() => dir.delete(recursive: true));
        driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
        addTearDown(
          () => driftRuntimeOptions.dontWarnAboutMultipleDatabases = false,
        );
        final file = File('${dir.path}/konto.sqlite');
        h = Harness(
          settings: retention,
          executor: NativeDatabase(file),
          sharedDatabase: true,
        );
        // Jedna karta zakłada bazę, druga otwiera gotową.
        await h.db.customSelect('SELECT 1').get();
        final other = Harness(
          settings: retention,
          executor: NativeDatabase(file),
          server: h.server,
          sharedDatabase: true,
        );
        addTearDown(other.dispose);
        h.server.realtime = h.realtime;
        return other;
      }

      test('archiwum włączone w drugiej karcie działa od razu', () async {
        final other = await twoTabs();
        h.server.addRoom('r1');
        for (final text in ['stara 1', 'stara 2', 'stara 3']) {
          h.server.post('r1', text);
        }
        await h.connect();
        await h.messages.openRoom('r1');
        await h.idle();
        await other.account.archive.setEnabled(enabled: true);
        h.server.clock += 2 * maxAge;
        h.server.post('r1', 'nowa');
        await h.idle();

        await pruneOld();
        expect(await h.timelineTexts('r1'), [
          'nowa',
          'stara 3',
          'stara 2',
          'stara 1',
        ]);
      });

      test(
        'pokój pobierany z drugiej karty: pobranie od nowa tu go nie czyści',
        () async {
          final other = await twoTabs();
          h.server.addRoom('r1');
          for (var i = 0; i < 5; i++) {
            h.server.post('r1', 'w$i');
          }
          await h.connect();
          await h.messages.openRoom('r1');
          await h.idle();
          await h.messages.closeRoom('r1');
          await other.account.archive.download(rids: {'r1'});

          h.realtime.emit(const MessagesDeleted('r1'));
          await h.idle();
          expect(await h.stored('r1'), hasLength(5));
        },
      );

      test(
        'anulowanie w drugiej karcie nie wraca przez zapis postępu',
        () async {
          final other = await twoTabs();
          h.server.addRoom('r1');
          for (var i = 0; i < 5; i++) {
            h.server.post('r1', 'w$i');
          }
          await h.connect();
          final gate = Completer<void>();
          h.server.gates['history'] = gate.future;
          await h.account.archive.download(rids: {'r1'});
          await pumpEventQueue();
          expect(h.server.count('history'), 1);

          await other.account.archive.cancelDownload();
          gate.complete();
          await h.idle();
          expect(
            (await h.account.archive.watchDownload().first).rooms,
            isEmpty,
          );
          expect(
            await (h.db.select(
              h.db.serverCache,
            )..where((r) => r.kind.equals('archive'))).get(),
            isEmpty,
          );
          expect(h.server.count('history'), 1);
        },
      );
    });

    test('przeżywa restart z bazą na dysku', () async {
      final dir = await Directory.systemTemp.createTemp('rc_data_archive');
      addTearDown(() => dir.delete(recursive: true));
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
      addTearDown(
        () => driftRuntimeOptions.dontWarnAboutMultipleDatabases = false,
      );
      final db = File('${dir.path}/konto.sqlite');
      h = Harness(settings: retention, executor: NativeDatabase(db));
      await oldRoom();
      await pruneOld();
      final server = h.server;
      await h.account.stop();
      await h.dispose();

      h = Harness(
        settings: retention,
        executor: NativeDatabase(db),
        server: server,
      );
      await h.connect();
      await h.messages.openRoom('r1');
      await h.idle();
      expect(await h.account.archive.watchEnabled().first, isTrue);
      expect(await h.timelineTexts('r1'), [
        'nowa',
        'stara 3',
        'stara 2',
        'stara 1',
      ]);
    });

    test('wylogowanie usuwa archiwum i ustawienie', () async {
      h = Harness(settings: retention);
      await oldRoom();
      await pruneOld();
      await h.account.wipe();
      expect(await h.db.select(h.db.messages).get(), isEmpty);
      expect(await h.db.select(h.db.serverCache).get(), isEmpty);
    });

    test(
      'wyjście z pokoju zostawia jego archiwum (ARC-09), skasowanie pokoju je '
      'usuwa',
      () async {
        h = Harness(settings: retention);
        await oldRoom();
        await pruneOld();
        final stored = await h.stored('r1');
        h.server.kick('r1');
        await h.idle();
        expect(await h.stored('r1'), hasLength(stored.length));
        h.server.deleteRoom('r1');
        await h.idle();
        expect(await h.stored('r1'), isEmpty);
      },
    );

    test('wątek usunięty po terminie zostaje z odpowiedziami', () async {
      h = Harness(
        settings: {...retention, 'RetentionPolicy_DoNotPruneThreads': false},
      );
      h.server.addRoom('r1');
      final parent = h.server.post('r1', 'pytanie');
      h.server.post('r1', 'odpowiedź 1', threadId: parent.id);
      h.server.post('r1', 'odpowiedź 2', threadId: parent.id);
      await h.account.archive.setEnabled(enabled: true);
      await h.connect();
      await h.messages.openRoom('r1');
      await h.threads.openThread('r1', parent.id);
      await h.idle();
      expect(await h.replyTexts('r1', parent.id), [
        'odpowiedź 1',
        'odpowiedź 2',
      ]);
      await h.threads.closeThread('r1', parent.id);
      await h.messages.closeRoom('r1');
      h.server.clock += 2 * maxAge;
      h.server.post('r1', 'nowa');
      h.server.prune('r1', before: ms(h.server.clock - maxAge));
      expect(h.server.messages, hasLength(1));

      await h.messages.openRoom('r1');
      await h.idle();
      h.server.calls.clear();
      await h.threads.openThread('r1', parent.id);
      await h.idle();
      expect(await h.replyTexts('r1', parent.id), [
        'odpowiedź 1',
        'odpowiedź 2',
      ]);
      expect((await h.thread('r1', parent.id)).parent?.archivedAt, isNotNull);
      expect(h.server.calls.where((c) => c.startsWith('thread')), isEmpty);
    });

    test('skok do wiadomości archiwalnej pod historią serwera', () async {
      h = Harness(
        settings: retention,
        config: const SyncConfig(
          retryDelay: Duration(milliseconds: 5),
          roomWatchWait: Duration(milliseconds: 50),
          historyPageSize: 4,
        ),
      );
      await oldRoom();
      await pruneOld();
      for (var i = 0; i < 10; i++) {
        h.server.post('r1', 'n$i');
      }
      await h.messages.closeRoom('r1');
      h.realtime.emit(const MessagesDeleted('r1'));
      await h.idle();
      await h.messages.openRoom('r1');
      await h.idle();
      final target = (await h.stored('r1'))
          .firstWhere((m) => m.text == 'stara 2');
      final window = await h.operations.openWindow('r1', target.id);
      final snapshot = await window.watch().first;
      expect(snapshot.joined, isFalse);
      expect([for (final m in snapshot.messages) m.text], contains('stara 2'));
      expect(snapshot.messages.first.text, isNot('n9'));
      await window.close();
    });
  });
}
