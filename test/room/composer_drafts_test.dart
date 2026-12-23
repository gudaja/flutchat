import 'dart:async';

import 'package:flutchat/src/room/composer/composer_drafts.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';

import 'fakes.dart';

class _Store implements DraftRepository {
  final saved = <String, StoredDraft>{};
  int writes = 0;

  @override
  Future<Map<String, StoredDraft>> readDrafts() async => Map.of(saved);

  @override
  void saveDraft(String key, StoredDraft? draft) {
    writes++;
    if (draft == null) {
      saved.remove(key);
    } else {
      saved[key] = draft;
    }
  }
}

class _Api implements RcDraftsApi {
  final calls = <String>[];
  RcException? error;

  @override
  Future<void> saveDraft(String rid, String draft, {String? threadId}) async {
    calls.add('$rid${threadId == null ? '' : '/$threadId'}=$draft');
    if (error case final error?) throw error;
  }
}

RoomEntry _withDraft(
  RoomEntry entry, {
  String? draft,
  Map<String, String> threads = const {},
}) => entry.copyWith(
  subscription: entry.subscription.copyWith(
    draft: draft,
    threadDrafts: threads,
  ),
);

void main() {
  const wait = Duration(milliseconds: 20);
  late _Store store;
  late _Api api;
  late StreamController<List<RoomEntry>> rooms;
  final opened = <ComposerDrafts>[];

  setUp(() {
    store = _Store();
    api = _Api();
    rooms = StreamController.broadcast();
  });

  tearDown(() async {
    for (final drafts in opened) {
      await drafts.close();
    }
    opened.clear();
    await rooms.close();
  });

  Future<ComposerDrafts> open(List<RoomEntry> entries) async {
    final drafts = ComposerDrafts(
      store: store,
      api: api,
      rooms: rooms.stream,
      saveDelay: Duration.zero,
      serverDelay: wait,
    );
    opened.add(drafts);
    await Future<void>.delayed(Duration.zero);
    rooms.add(entries);
    await drafts.ready;
    return drafts;
  }

  Future<void> later() => Future<void>.delayed(wait * 2);

  test(
    'szkic wraca po ponownym otwarciu (restart), pusty znika z bazy',
    () async {
      final drafts = await open([roomEntry(), roomEntry(rid: 'r2')]);
      drafts
        ..write('r1', 'w pokoju')
        ..write('r1/t1', 'w wątku')
        ..write('r2', 'chwilowy')
        ..write('r2', '');
      await drafts.close();
      opened.remove(drafts);
      expect(store.saved.keys, {'r1', 'r1/t1'});

      final again = await open([
        _withDraft(roomEntry(), draft: 'w pokoju'),
        _withDraft(roomEntry(rid: 'r2')),
      ]);
      expect(again.read('r1/t1'), 'w wątku');
    },
  );

  test('na serwer z opóźnieniem po ostatniej zmianie, raz', () async {
    final drafts = await open([roomEntry()]);
    drafts
      ..write('r1', 'a')
      ..write('r1', 'ab')
      ..write('r1', 'abc');
    expect(api.calls, isEmpty);
    await later();
    expect(api.calls, ['r1=abc']);
    // Bez zmian względem serwera nic nie idzie.
    drafts.flush('r1');
    await later();
    expect(api.calls, ['r1=abc']);
    expect(store.saved['r1'], (text: 'abc', base: 'abc'));
  });

  test('zamknięcie pola wysyła od razu, wątek z tmid', () async {
    final drafts = await open([roomEntry()]);
    drafts
      ..write('r1/t1', 'odpowiedź')
      ..flush('r1/t1');
    await Future<void>.delayed(Duration.zero);
    expect(api.calls, ['r1/t1=odpowiedź']);
  });

  test('wysłanie wiadomości usuwa szkic na serwerze', () async {
    final drafts = await open([_withDraft(roomEntry(), draft: 'stary')]);
    expect(drafts.read('r1'), 'stary');
    drafts.write('r1', '');
    await later();
    expect(api.calls, ['r1=']);
    expect(store.saved, isEmpty);
  });

  test('pokój szyfrowany: szkic nigdy nie idzie na serwer', () async {
    final drafts = await open([roomEntry(encrypted: true)]);
    drafts.write('r1', 'tajne');
    await later();
    drafts
      ..write('r1/t1', 'tajne w wątku')
      ..flush('r1')
      ..flush('r1/t1');
    await later();
    expect(api.calls, isEmpty);
    expect(store.saved['r1']?.text, 'tajne');
  });

  test('pokój jeszcze nieznany: szkic czeka na urządzeniu', () async {
    final drafts = await open([]);
    drafts
      ..write('r9', 'nie wiadomo, czy szyfrowany')
      ..flush('r9');
    await later();
    expect(api.calls, isEmpty);
  });

  test(
    'subskrypcja bez zapisanego pokoju: szkic czeka na urządzeniu',
    () async {
      final drafts = await open([roomEntry(withRoom: false)]);
      drafts
        ..write('r1', 'pokój może być szyfrowany')
        ..flush('r1');
      await later();
      expect(api.calls, isEmpty);
      expect(store.saved['r1']?.text, 'pokój może być szyfrowany');
    },
  );

  test('szkic z serwera, gdy na urządzeniu go nie ma', () async {
    final drafts = await open([
      _withDraft(roomEntry(), draft: 'z telefonu', threads: {'t1': 'wątek'}),
    ]);
    expect(drafts.read('r1'), 'z telefonu');
    expect(drafts.read('r1/t1'), 'wątek');
  });

  test('dwa urządzenia: zmiana na innym po naszym zapisie wygrywa', () async {
    store.saved['r1'] = (text: 'z komputera', base: 'wspólny');
    store.saved['r2'] = (text: 'nowszy tutaj', base: 'wspólny');
    final drafts = await open([
      _withDraft(roomEntry(), draft: 'z telefonu'),
      _withDraft(roomEntry(rid: 'r2'), draft: 'wspólny'),
    ]);
    expect(drafts.read('r1'), 'z telefonu');
    expect(store.saved.containsKey('r1'), isFalse);
    // Serwer bez zmian od naszego zapisu: zostaje szkic z urządzenia.
    expect(drafts.read('r2'), 'nowszy tutaj');
  });

  test('błąd serwera: szkic zostaje i idzie przy następnej próbie', () async {
    final drafts = await open([roomEntry()]);
    api.error = const RcNetworkException('offline');
    drafts.write('r1', 'bez sieci');
    await later();
    api.error = null;
    drafts.flush('r1');
    await Future<void>.delayed(Duration.zero);
    expect(api.calls, ['r1=bez sieci', 'r1=bez sieci']);
  });

  test('znak na liście: szkic pokoju, potem wątku, z serwera też', () async {
    final drafts = await open([
      roomEntry(),
      _withDraft(roomEntry(rid: 'r2'), threads: {'t1': 'w wątku'}),
    ]);
    final mark = drafts.listDraft('r1');
    expect(mark.value, isNull);
    drafts.write('r1', 'piszę');
    expect(mark.value, (text: 'piszę', thread: false));
    drafts
      ..write('r1', '')
      ..write('r1/t9', 'odpowiedź');
    expect(mark.value, (text: 'odpowiedź', thread: true));
    expect(drafts.listDraft('r2').value, (text: 'w wątku', thread: true));
  });

  test('cytat dla rozmowy czeka na jej pole', () async {
    final drafts = await open([]);
    final added = <String>[];
    drafts.quotesAdded.listen(added.add);
    drafts
      ..addQuote('dm', 'https://chat.example.com/channel/r1?msg=m1')
      ..addQuote('dm', 'https://chat.example.com/channel/r1?msg=m1');
    expect(added, ['dm', 'dm']);
    expect(drafts.takeQuotes('dm'), [
      'https://chat.example.com/channel/r1?msg=m1',
    ]);
    expect(drafts.takeQuotes('dm'), isEmpty);
  });
}
