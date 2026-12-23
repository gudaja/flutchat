import 'package:rc_core/rc_core.dart';
import 'package:rc_data/rc_data.dart';
import 'package:rc_data/src/search/local_search.dart';
import 'package:rc_data/src/search/search_text.dart';
import 'package:test/test.dart';

import 'support/harness.dart';

const jan = UserRef(id: 'jan', username: 'jan.kowalski', name: 'Jan Łąkowski');

/// Szukanie lokalne (SRCH-06).
void main() {
  late Harness h;

  void closeHarness() => tearDown(() async {
    expect(h.errors, isEmpty);
    await h.dispose();
  });

  Future<List<String>> texts(
    String text, {
    MessageSearchQuery? query,
    int limit = 30,
  }) async {
    final page = await h.account.search.search(
      query ?? MessageSearchQuery(text: text),
      limit: limit,
    );
    return [for (final hit in page.hits) hit.message.text];
  }

  /// Pokój `r1` z wiadomościami, pobrany i otwarty.
  Future<void> room(List<String> messages, {UserRef? author}) async {
    h.server.addRoom('r1');
    for (final text in messages) {
      h.server.post('r1', text, author: author);
    }
    await h.connect();
    await h.messages.openRoom('r1');
    await h.idle();
  }

  group('ujednolicenie tekstu', () {
    test('małe litery i bez znaków diakrytycznych, długość bez zmian', () {
      const text = 'Zażółć GĘŚLĄ jaźń, Łódź, Ærøskøbing, Straße, Șțefan';
      final folded = foldForSearch(text);
      expect(folded, 'zazolc gesla jazn, lodz, æroskobing, straße, stefan');
      expect(folded.length, text.length);
    });

    test('słowa, frazy w cudzysłowach (także polskich) i bez powtórzeń', () {
      expect(searchTerms('  Ala   ma kota ala '), ['ala', 'ma', 'kota']);
      expect(searchTerms('x "gęślą jaźń" „Łódź Kaliska” "'), [
        'x',
        'gesla jazn',
        'lodz kaliska',
      ]);
      expect(searchTerms('""  '), isEmpty);
    });
  });

  group('wyszukiwanie', () {
    closeHarness();
    test(
      'bez względu na wielkość liter i znaki diakrytyczne, także ł',
      () async {
        h = Harness();
        await room(['Zażółć gęślą jaźń', 'coś innego']);
        for (final query in ['zazolc', 'ZAŻÓŁĆ', 'GESLA', 'jaźń', 'Zazółc']) {
          expect(await texts(query), ['Zażółć gęślą jaźń'], reason: query);
        }
        final page = await h.account.search.search(
          const MessageSearchQuery(text: 'zolc'),
        );
        expect(page.hits.single.highlights, [
          const SearchHighlight(SearchField.text, 2, 6),
        ]);
      },
    );

    test('fragmenty słów, wiele słów w dowolnej kolejności, fraza', () async {
      h = Harness();
      await room(['Zażółć gęślą jaźń', 'gęś i jaźń osobno', 'nic']);
      expect(await texts('jaźń zażó'), ['Zażółć gęślą jaźń']);
      expect(await texts('ślą zaż'), ['Zażółć gęślą jaźń']);
      expect(await texts('jazn ges'), [
        'gęś i jaźń osobno',
        'Zażółć gęślą jaźń',
      ]);
      expect(await texts('"gesla jazn"'), ['Zażółć gęślą jaźń']);
      expect(await texts('"jazn gesla"'), isEmpty);
      expect(await texts('„gęślą jaźń”'), ['Zażółć gęślą jaźń']);
      final page = await h.account.search.search(
        const MessageSearchQuery(text: 'jaźń zaż'),
      );
      expect(page.hits.single.highlights, [
        const SearchHighlight(SearchField.text, 0, 3),
        const SearchHighlight(SearchField.text, 13, 17),
      ]);
    });

    test('słowa krótsze niż trzy znaki i znaki specjalne bez błędów', () async {
      h = Harness();
      await room([
        'wzrost o 100% w Q4',
        'plik a_b.txt i ścieżka c:\\dir',
        'zwykły tekst "AND" OR NOT NEAR(x y) * ^',
      ]);
      expect(await texts('q4'), ['wzrost o 100% w Q4']);
      expect(await texts('0%'), ['wzrost o 100% w Q4']);
      expect(await texts('a_b'), ['plik a_b.txt i ścieżka c:\\dir']);
      expect(await texts(r'c:\'), ['plik a_b.txt i ścieżka c:\\dir']);
      expect(await texts('_'), ['plik a_b.txt i ścieżka c:\\dir']);
      expect(await texts('NEAR(x'), [
        'zwykły tekst "AND" OR NOT NEAR(x y) * ^',
      ]);
      for (final query in [
        '"',
        '""',
        '"AND"',
        'AND',
        'OR NOT',
        '*',
        '(',
        ')',
        'a:b',
        "'",
        '%',
        r'\',
        '^x',
        'col:*',
        '{body}: x',
        '-',
        '+',
        'NEAR',
        '"""',
        '\u0000',
      ]) {
        await h.account.search.search(MessageSearchQuery(text: query));
      }
    });

    test('mniej niż trzy znaki poza podstawową płaszczyzną (emoji)', () async {
      h = Harness();
      await room(['brawo 👍👍', 'tak 😀a', 'nic']);
      // Dwa emoji to cztery jednostki UTF-16, ale dwa znaki: za mało na trygram.
      expect(await texts('👍👍'), ['brawo 👍👍']);
      expect(await texts('😀a'), ['tak 😀a']);
    });

    test('autor, tytuł i opis załącznika, nazwa pliku', () async {
      h = Harness();
      h.server.addRoom('r1');
      h.server.post('r1', 'od Jana', author: jan);
      final m = h.server.post('r1', 'z załącznikiem');
      h.server.messages[m.id] = m.copyWith(
        attachments: const [
          Attachment(
            type: 'file',
            title: 'Sprawozdanie roczne.pdf',
            titleLink: '/f/1',
            description: 'Wersja dla zarządu',
          ),
        ],
        files: const [MessageFile(id: 'f1', name: 'sprawozdanie-2026.pdf')],
      );
      await h.connect();
      await h.messages.openRoom('r1');
      await h.idle();

      expect(await texts('kowalski'), ['od Jana']);
      expect(await texts('łąkow'), ['od Jana']);
      expect(await texts('zarzadu'), ['z załącznikiem']);
      expect(await texts('roczne'), ['z załącznikiem']);
      expect(await texts('2026.pdf'), ['z załącznikiem']);
      final page = await h.account.search.search(
        const MessageSearchQuery(text: 'sprawozdanie'),
      );
      expect(page.hits.single.highlights, [
        const SearchHighlight(SearchField.attachmentTitle, 0, 12),
        const SearchHighlight(SearchField.fileName, 0, 12),
      ]);
      final author = await h.account.search.search(
        const MessageSearchQuery(text: 'kowal'),
      );
      expect(author.hits.single.highlights, [
        const SearchHighlight(SearchField.author, 4, 9),
      ]);
    });

    test('filtry: osoba, pokój, daty, plik, link, przypięte', () async {
      h = Harness();
      h.server.addRoom('r1');
      h.server.addRoom('r2');
      final first = h.server.post('r1', 'raport pierwszy');
      h.server.clock += 1000;
      h.server.post('r1', 'raport od Jana', author: jan);
      final link = h.server.post('r2', 'raport: https://example.com/r');
      final withFile = h.server.post('r2', 'raport w pliku');
      h.server.messages[withFile.id] = withFile.copyWith(
        files: const [MessageFile(id: 'f1', name: 'r.pdf')],
      );
      final pinned = h.server.post('r2', 'raport przypięty');
      h.server.messages[pinned.id] = pinned.copyWith(pinned: true);
      await h.connect();
      for (final rid in ['r1', 'r2']) {
        await h.messages.openRoom(rid);
      }
      await h.idle();

      expect(await texts('raport'), [
        'raport przypięty',
        'raport w pliku',
        'raport: https://example.com/r',
        'raport od Jana',
        'raport pierwszy',
      ]);
      Future<List<String>> filtered(MessageSearchQuery query) =>
          texts('', query: query);
      expect(
        await filtered(
          const MessageSearchQuery(text: 'raport', authorId: 'jan'),
        ),
        ['raport od Jana'],
      );
      expect(await filtered(const MessageSearchQuery(authorId: 'jan')), [
        'raport od Jana',
      ]);
      expect(
        await filtered(const MessageSearchQuery(text: 'rap', rids: {'r1'})),
        ['raport od Jana', 'raport pierwszy'],
      );
      expect(
        await filtered(const MessageSearchQuery(text: 'rap', rids: {})),
        isEmpty,
      );
      expect(await filtered(MessageSearchQuery(text: 'raport', to: link.ts)), [
        'raport od Jana',
        'raport pierwszy',
      ]);
      expect(
        await filtered(
          MessageSearchQuery(
            from: first.ts,
            to: first.ts.add(const Duration(milliseconds: 1)),
          ),
        ),
        ['raport pierwszy'],
      );
      expect(
        await filtered(MessageSearchQuery(text: 'raport', from: link.ts)),
        ['raport przypięty', 'raport w pliku', 'raport: https://example.com/r'],
      );
      expect(await filtered(const MessageSearchQuery(hasFile: true)), [
        'raport w pliku',
      ]);
      expect(await filtered(const MessageSearchQuery(hasLink: true)), [
        'raport: https://example.com/r',
      ]);
      expect(await filtered(const MessageSearchQuery(pinnedOnly: true)), [
        'raport przypięty',
      ]);
      expect(
        await filtered(
          const MessageSearchQuery(text: 'pierwszy', pinnedOnly: true),
        ),
        isEmpty,
      );
    });

    test(
      'wykluczenia (SRCH-05): słowa i frazy, krótkie i długie, z indeksem '
      'i bez dodatniego słowa; tekst wykluczenia nie jest składnią',
      () async {
        h = Harness();
        await room([
          'raport szkic wersji',
          'raport gotowy',
          'raport stara wersja',
          'ok raport',
          'Zażółć raport',
          r'raport 100% "AND" NOT x_y',
        ]);
        Future<List<String>> excluding(String text, List<String> exclude) =>
            texts(
              '',
              query: MessageSearchQuery(text: text, exclude: exclude),
            );
        expect(await excluding('raport', ['szkic']), [
          r'raport 100% "AND" NOT x_y',
          'Zażółć raport',
          'ok raport',
          'raport stara wersja',
          'raport gotowy',
        ]);
        // Fraza wyklucza się tylko w całości; fragment słowa też wyklucza.
        expect(await excluding('raport', ['stara wersja', 'zkic', 'GOTOW']), [
          r'raport 100% "AND" NOT x_y',
          'Zażółć raport',
          'ok raport',
        ]);
        // Krótkie słowa (poza indeksem trygramów) i ogonki bez znaczenia.
        expect(await excluding('rap', ['ok', 'zazolc', '%', 'x_']), [
          'raport stara wersja',
          'raport gotowy',
          'raport szkic wersji',
        ]);
        // Bez słowa do szukania: same wykluczenia.
        expect(await excluding('', ['raport']), isEmpty);
        expect(
          await excluding('', ['wersj', 'ok', '"and"', 'zażółć', 'gotowy']),
          isEmpty,
        );
        expect(await excluding('', ['   ', '']), hasLength(6));
        // Składnia FTS5 i LIKE w wykluczeniu to zwykły tekst.
        expect(await excluding('raport', ['NOT', '"']), [
          'Zażółć raport',
          'ok raport',
          'raport stara wersja',
          'raport gotowy',
          'raport szkic wersji',
        ]);
        // Sprawdzenie wyników po zmianie bierze wykluczenia pod uwagę.
        final page = await h.account.search.search(
          const MessageSearchQuery(text: 'raport'),
        );
        final fresh = await h.account.search.recheck(
          const MessageSearchQuery(text: 'raport', exclude: ['wersj']),
          page.hits,
        );
        expect(fresh.map((hit) => hit.message.text), [
          r'raport 100% "AND" NOT x_y',
          'Zażółć raport',
          'ok raport',
          'raport gotowy',
        ]);
      },
    );

    test(
      'najstarsza wiadomość na urządzeniu, w pokoju i we wszystkich',
      () async {
        h = Harness();
        h.server.addRoom('r1');
        h.server.addRoom('r2');
        final first = h.server.post('r1', 'najstarsza');
        h.server.clock += 60000;
        final second = h.server.post('r2', 'w drugim');
        await h.connect();
        expect(await h.account.search.oldest(), isNull);
        for (final rid in ['r1', 'r2']) {
          await h.messages.openRoom(rid);
        }
        await h.idle();
        expect(await h.account.search.oldest(), first.ts);
        expect(await h.account.search.oldest(rids: {'r2'}), second.ts);
        expect(await h.account.search.oldest(rids: {'r3'}), isNull);
        expect(await h.account.search.oldest(rids: {}), isNull);
      },
    );

    test(
      'autorzy z bazy: od ostatnio piszących, bez ogonków i wielkości liter',
      () async {
        h = Harness();
        const ola = UserRef(id: 'ola', username: 'ola', name: 'Aleksandra Żak');
        await room(['od Jana', 'od Oli', 'od innej'], author: jan);
        h.server.post('r1', 'od Oli', author: ola);
        await h.idle();
        final all = await h.account.search.authors();
        expect(all.map((u) => u.id), ['ola', 'jan']);
        expect(all.first, ola);
        expect((await h.account.search.authors(text: 'ŁĄK')).single, jan);
        expect((await h.account.search.authors(text: 'zak')).single, ola);
        expect((await h.account.search.authors(text: 'kowal')).single, jan);
        expect(await h.account.search.authors(limit: 1), [ola]);
        expect(await h.account.search.authors(text: 'nikt'), isEmpty);
      },
    );

    test('trafienia w wiadomości spoza bazy (wyniki serwera)', () {
      h = Harness();
      final message = Message(
        id: 'x',
        rid: 'r1',
        text: 'Zażółć gęślą jaźń',
        ts: DateTime.utc(2026),
        author: jan,
      );
      expect(h.account.search.highlight(message, 'zolc "gesla"'), [
        const SearchHighlight(SearchField.text, 2, 6),
        const SearchHighlight(SearchField.text, 7, 12),
      ]);
      expect(h.account.search.highlight(message, ''), isEmpty);
    });

    test('strony od najnowszej, bez powtórzeń i luk', () async {
      h = Harness();
      h.server.addRoom('r1');
      for (var i = 0; i < 7; i++) {
        h.server.post('r1', 'wspólne $i');
      }
      // Kilka wiadomości z tej samej milisekundy: też bez powtórzeń i luk.
      h.server.step = 0;
      final same = [
        for (var i = 0; i < 3; i++) h.server.post('r1', 'razem $i'),
      ];
      await h.connect();
      await h.messages.openRoom('r1');
      await h.idle();
      final seen = <String>[];
      String? next;
      var pages = 0;
      do {
        final page = await h.account.search.search(
          const MessageSearchQuery(text: 'wspólne'),
          next: next,
          limit: 3,
        );
        seen.addAll([for (final hit in page.hits) hit.message.text]);
        next = page.next;
        pages++;
      } while (next != null);
      expect(pages, 3);
      expect(seen, [for (var i = 6; i >= 0; i--) 'wspólne $i']);

      final together = <String>[];
      next = null;
      do {
        final page = await h.account.search.search(
          const MessageSearchQuery(text: 'razem'),
          next: next,
          limit: 1,
        );
        together.addAll([for (final hit in page.hits) hit.message.id]);
        next = page.next;
      } while (next != null);
      expect(together, unorderedEquals([for (final m in same) m.id]));
    });

    test('dwa słowa krótkie: tylko porównanie treści', () async {
      h = Harness();
      await room(['ab cd', 'ab', 'cd ab x']);
      expect(await texts('cd ab'), ['cd ab x', 'ab cd']);
    });
  });

  group('aktualność indeksu', () {
    closeHarness();
    test('edycja, usunięcie, wiadomość systemowa i niewysłana', () async {
      h = Harness();
      await room(['przed edycją', 'do usunięcia']);
      final edited = h.server.roomMessages('r1').first;
      h.server.edit(edited.id, 'po poprawce');
      await h.idle();
      expect(await texts('edycj'), isEmpty);
      expect(await texts('poprawce'), ['po poprawce']);

      final removed = h.server
          .roomMessages('r1')
          .firstWhere((m) => m.text == 'do usunięcia');
      h.server.remove(removed.id);
      await h.idle();
      expect(await texts('usuniecia'), isEmpty);
      expect(
        await h.db.customSelect('SELECT * FROM search_docs').get(),
        hasLength(1),
      );

      h.server.fail('sendMessage', const RcNetworkException('offline'));
      h.realtime.disconnect();
      await h.messages.send('r1', 'niewysłana poprawka');
      await h.idle();
      expect(await texts('poprawka'), isEmpty);
    });

    test('szyfrowane: po odszyfrowaniu, bez klucza nie', () async {
      late FakeCipher cipher;
      h = Harness(e2ee: (server) => cipher = FakeCipher(server));
      h.server.addRoom('r1', type: RoomType.privateGroup, encrypted: true);
      final m = h.server.postEncrypted(
        'r1',
        fakeEncrypt('k1', {'msg': 'tajny raport'}),
      );
      await h.connect();
      await h.messages.openRoom('r1');
      await h.idle();
      await h.account.whenDecrypted();
      expect(await texts('raport'), isEmpty);

      cipher.giveKey('r1');
      await h.idle();
      await h.account.whenDecrypted();
      await h.idle();
      expect(await texts('tajny'), ['tajny raport']);
      final docs = await h.db
          .customSelect('SELECT body FROM search_docs')
          .get();
      expect(docs.single.read<String>('body'), contains('tajny raport'));

      h.server.remove(m.id);
      await h.idle();
      expect(await texts('tajny'), isEmpty);
      expect(
        await h.db.customSelect('SELECT * FROM search_docs').get(),
        isEmpty,
      );
    });

    test('wiadomości archiwalne zostają w wynikach, wylogowanie czyści indeks', () async {
      h = Harness(
        settings: const {
          'RetentionPolicy_Enabled': true,
          'RetentionPolicy_AppliesToChannels': true,
          'RetentionPolicy_TTL_Channels': 10000,
        },
      );
      h.server.addRoom('r1');
      h.server.post('r1', 'stara notatka');
      await h.account.archive.setEnabled(enabled: true);
      await h.connect();
      await h.messages.openRoom('r1');
      await h.idle();
      h.server.clock += 20000;
      h.server.prune('r1', before: ms(h.server.clock - 10000));
      await h.idle();
      final hit = (await h.account.search.search(
        const MessageSearchQuery(text: 'notatka'),
      )).hits.single;
      expect(hit.message.archivedAt, isNotNull);

      await h.account.wipe();
      expect(
        await h.db.customSelect('SELECT * FROM search_docs').get(),
        isEmpty,
      );
      expect(
        await h.db
            .customSelect(
              "SELECT rowid FROM message_fts WHERE message_fts MATCH 'notatka'",
            )
            .get(),
        isEmpty,
      );
    });

    test(
      'budowa w tle porcjami dla danych sprzed indeksu, od zapisanego miejsca',
      () async {
        h = Harness(
          config: const SyncConfig(
            retryDelay: Duration(milliseconds: 5),
            roomWatchWait: Duration(milliseconds: 50),
            searchIndexBatch: 2,
            searchIndexDelay: Duration.zero,
          ),
        );
        await room([for (var i = 0; i < 7; i++) 'stare $i']);
        // Jak po migracji: wiadomości są, indeksu nie ma.
        Future<void> dropIndex(String cursor) async {
          await h.db.customStatement('DELETE FROM search_docs');
          await h.db.customStatement(
            'INSERT OR REPLACE INTO server_cache (kind, id, value) '
            "VALUES ('search', 'build', ?)",
            ['"$cursor"'],
          );
        }

        await dropIndex('');
        expect(await texts('stare'), isEmpty);
        final search = h.account.search as SyncedLocalSearch;
        final states = Recorder(search.watchIndex());
        addTearDown(states.cancel);
        await search.start();
        expect(await texts('stare'), hasLength(7));
        expect(
          states.values.last,
          const SearchIndexState(ready: true, indexed: 7),
        );
        expect(states.values.where((s) => !s.ready), hasLength(greaterThan(3)));
        expect(
          await h.db
              .customSelect("SELECT * FROM server_cache WHERE kind = 'search'")
              .get(),
          isEmpty,
        );

        // Przerwana budowa rusza od zapisanego miejsca (`_id` ostatniej zaindeksowanej).
        final ids = [for (final m in h.server.roomMessages('r1')) m.id]..sort();
        await dropIndex(ids[3]);
        await search.start();
        expect(
          await texts('stare'),
          [
            for (final m in h.server.roomMessages('r1'))
              if (m.id.compareTo(ids[3]) > 0) m.text,
          ].reversed.toList(),
        );
      },
    );
  });
}
