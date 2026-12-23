import 'dart:async';

import 'package:flutchat/src/app/failures.dart';
import 'package:flutchat/src/local_search/message_search_cubit.dart';
import 'package:flutchat/src/local_search/room_search_cubit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rc_core/rc_core.dart';

import '../helpers/fakes.dart';
import '../helpers/local_search_fakes.dart';
import '../room/fakes.dart';

void main() {
  const noDelay = Duration.zero;

  group('szukanie we wszystkich pokojach', () {
    late FakeLocalSearch search;
    late MessageSearchCubit cubit;

    setUp(() {
      search = FakeLocalSearch([
        message('a', text: 'Zażółć raport', after: const Duration(days: 1)),
        message('b', text: 'raport w drugim', rid: 'r2', author: ewa),
        message('c', text: 'coś innego', after: const Duration(days: 2)),
      ]);
      cubit = MessageSearchCubit(
        search,
        now: () => t0.add(const Duration(days: 3)),
        delay: noDelay,
        pageSize: 1,
      );
    });

    tearDown(() => cubit.close());

    Future<void> settle() => Future<void>.delayed(Duration.zero);

    test('bez tekstu i filtrów nie szuka; tekst szuka od najnowszej, '
        'strony doczytują starsze', () async {
      await settle();
      expect(cubit.state.status, MessageSearchStatus.idle);
      expect(search.queries, isEmpty);
      expect(cubit.state.oldest, t0);

      cubit.setText('RAPORT');
      await settle();
      expect(cubit.state.status, MessageSearchStatus.ready);
      expect(cubit.state.hits.map((h) => h.message.id), ['a']);
      expect(cubit.state.hasMore, isTrue);
      await cubit.loadMore();
      expect(cubit.state.hits.map((h) => h.message.id), ['a', 'b']);
      expect(cubit.state.hasMore, isFalse);
    });

    test(
      'operatory w tekście (SRCH-05): osoba, pokój, plik, link, przypięte, '
      'daty i wykluczenia trafiają do zapytania; filtry pokazują ten sam stan',
      () async {
        search.authorList = [ewa, bob];
        cubit.rooms = () => [
          (rid: 'r1', name: 'general'),
          (rid: 'r2', name: 'Zespół projektowy'),
        ];
        cubit.setText(
          'raport od:ewa w:"zespol projektowy" ma:plik has:link is:pinned '
          'po:2026-12-01 before:5.12.2026 -szkic -"stara wersja"',
        );
        await settle();
        final query = search.queries.last;
        expect(query.text, 'raport');
        expect(query.exclude, ['szkic', 'stara wersja']);
        expect(query.authorId, ewa.id);
        expect(query.rids, {'r2'});
        expect(query.hasFile, isTrue);
        expect(query.hasLink, isTrue);
        expect(query.pinnedOnly, isTrue);
        // `po:` od następnego dnia, `przed:` do początku dnia (kalendarz urządzenia).
        expect(query.from, DateTime(2026, 12, 2));
        expect(query.to, DateTime(2026, 12, 5));
        expect(cubit.state.author, ewa);
        expect(cubit.state.room, (rid: 'r2', name: 'Zespół projektowy'));
        expect(cubit.state.files, isTrue);
        expect(cubit.state.operators.hasDates, isTrue);

        // Angielskie nazwy i osoba po imieniu i nazwisku.
        cubit.setText('from:"bob kowal" in:#general has:file');
        await settle();
        expect(search.queries.last.authorId, bob.id);
        expect(search.queries.last.rids, {'r1'});
        expect(search.queries.last.text, isEmpty);
      },
    );

    test(
      'operator zastępuje filtr; wybór w filtrze usuwa operator z tekstu',
      () async {
        search.authorList = [ewa, bob];
        cubit.rooms = () => [(rid: 'r1', name: 'general')];
        await cubit.setAuthor(bob);
        cubit.setText('raport od:ewa w:general ma:plik po:dziś');
        await settle();
        expect(search.queries.last.authorId, ewa.id);
        expect(cubit.state.author, ewa);

        await cubit.setAuthor(null);
        expect(cubit.state.text, 'raport w:general ma:plik po:dziś');
        expect(search.queries.last.authorId, isNull);
        expect(cubit.state.author, isNull);

        await cubit.setRoom((rid: 'r2', name: 'drugi'));
        expect(cubit.state.text, 'raport ma:plik po:dziś');
        expect(search.queries.last.rids, {'r2'});

        await cubit.setFiles(files: false);
        expect(cubit.state.text, 'raport po:dziś');
        expect(search.queries.last.hasFile, isFalse);
        expect(cubit.state.files, isFalse);

        await cubit.setDate(SearchDateRange.older);
        expect(cubit.state.text, 'raport');
        expect(
          search.queries.last.to,
          t0.add(const Duration(days: 3)).subtract(const Duration(days: 365)),
        );
      },
    );

    test('niepełny i nieznany operator: bez błędu; nazwa spoza urządzenia: '
        'puste wyniki z powodem, bez zapytania', () async {
      search.authorList = [ewa, bob];
      cubit.rooms = () => [(rid: 'r1', name: 'general')];
      cubit.setText('od:');
      await settle();
      expect(cubit.state.status, MessageSearchStatus.idle);
      expect(search.queries, isEmpty);

      cubit.setText('raport przed:2026-1');
      await settle();
      expect(cubit.state.status, MessageSearchStatus.ready);
      expect(search.queries.last.text, 'raport');
      expect(search.queries.last.to, isNull);

      cubit.setText('foo:bar');
      await settle();
      expect(search.queries.last.text, 'foo:bar');

      final count = search.queries.length;
      cubit.setText('raport od:zenon');
      await settle();
      expect(search.queries, hasLength(count));
      expect(cubit.state.status, MessageSearchStatus.ready);
      expect(cubit.state.hits, isEmpty);
      expect(cubit.state.operators.missingAuthor, 'zenon');

      cubit.setText('raport w:nieznany');
      await settle();
      expect(search.queries, hasLength(count));
      expect(cubit.state.operators.missingRoom, 'nieznany');

      // Dwa pasujące fragmentem: niejednoznaczne, więc też brak.
      cubit.rooms = () => [
        (rid: 'r1', name: 'general'),
        (rid: 'r2', name: 'generalny'),
      ];
      cubit.setText('w:gen');
      await settle();
      expect(cubit.state.operators.missingRoom, 'gen');
      cubit.setText('w:general');
      await settle();
      expect(search.queries.last.rids, {'r1'});
    });

    test('same wykluczenia szukają; kolejne strony i odświeżenie mają te same '
        'operatory', () async {
      cubit.setText('-innego ma:plik');
      await settle();
      expect(search.queries.last.exclude, ['innego']);
      expect(search.queries.last.hasFile, isTrue);
      cubit.setText('raport -drugim');
      await settle();
      expect(cubit.state.hits.map((h) => h.message.id), ['a']);
      expect(cubit.state.hasMore, isFalse);
      cubit.setText('-innego');
      await settle();
      expect(cubit.state.hits.map((h) => h.message.id), ['a']);
      await cubit.loadMore();
      expect(search.queries.last.exclude, ['innego']);
      expect(cubit.state.hits.map((h) => h.message.id), ['a', 'b']);
    });

    test('filtry osoby, pokoju, daty i plików trafiają do zapytania', () async {
      await cubit.setFilters(
        const MessageSearchFilters(
          author: ewa,
          room: (rid: 'r2', name: 'drugi'),
          date: SearchDateRange.week,
          files: true,
        ),
      );
      final query = search.queries.last;
      expect(query.authorId, ewa.id);
      expect(query.rids, {'r2'});
      expect(query.from, t0.subtract(const Duration(days: 4)));
      expect(query.to, isNull);
      expect(query.hasFile, isTrue);

      await cubit.setFilters(
        const MessageSearchFilters(date: SearchDateRange.older),
      );
      expect(search.queries.last.from, isNull);
      expect(
        search.queries.last.to,
        t0.add(const Duration(days: 3)).subtract(const Duration(days: 365)),
      );
    });

    test('własny zakres dat: od początku pierwszego do końca ostatniego dnia '
        'w strefie urządzenia', () async {
      await cubit.setFilters(
        MessageSearchFilters(
          date: SearchDateRange.custom,
          days: (first: DateTime(2026, 3), last: DateTime(2026, 3, 10)),
        ),
      );
      final query = search.queries.last;
      expect(query.from, DateTime(2026, 3));
      expect(query.to, DateTime(2026, 3, 11));
      expect(cubit.state.status, MessageSearchStatus.ready);
    });

    test('odpowiedź na stare zapytanie nie nadpisuje nowej', () async {
      search.gate = Completer<void>();
      cubit.setText('raport');
      await settle();
      cubit.setText('inne');
      await settle();
      search.gate!.complete();
      await settle();
      await settle();
      expect(cubit.state.text, 'inne');
      expect(cubit.state.hits.map((h) => h.message.id), ['c']);
    });

    test('błąd szukania i prośba o fokus', () async {
      search.error = const RcApiException('x');
      cubit.setText('raport');
      await settle();
      expect(cubit.state.status, MessageSearchStatus.failed);
      cubit.requestFocus();
      expect(cubit.state.focusRequests, 1);
    });

    test('otwarte wyniki: usunięta znika, zmieniona dostaje nową treść, '
        'niepasująca wypada', () async {
      cubit.setText('raport');
      await settle();
      await cubit.loadMore();
      expect(cubit.state.hits.map((h) => h.message.id), ['a', 'b']);

      search.change(
        'a',
        message: message(
          'a',
          text: 'Zażółć raport poprawiony',
          after: const Duration(days: 1),
        ),
      );
      await settle();
      await settle();
      expect(cubit.state.hits.first.message.text, 'Zażółć raport poprawiony');

      search.change('b');
      await settle();
      await settle();
      expect(cubit.state.hits.map((h) => h.message.id), ['a']);

      search.change(
        'a',
        message: message(
          'a',
          text: 'bez słowa',
          after: const Duration(days: 1),
        ),
      );
      await settle();
      await settle();
      expect(cubit.state.hits, isEmpty);
    });

    test('konto bez szukania lokalnego', () async {
      final none = MessageSearchCubit(null, delay: noDelay);
      addTearDown(none.close);
      expect(none.available, isFalse);
      none.setText('x');
      await settle();
      expect(none.state.status, MessageSearchStatus.idle);
    });
  });

  group('szukanie w pokoju', () {
    late FakeLocalSearch local;
    late MockRestApi rest;

    setUp(() {
      local = FakeLocalSearch([
        message('a', text: 'raport lokalny', after: const Duration(days: 1)),
        message('arch', text: 'raport sprzed lat'),
        message('x', text: 'raport w innym pokoju', rid: 'r2'),
      ]);
      rest = MockRestApi();
    });

    void serverFinds(List<Message> messages) =>
        when(
          () => rest.searchMessages(
            any(),
            any(),
            count: any(named: 'count'),
            offset: any(named: 'offset'),
          ),
        ).thenAnswer((invocation) async {
          final offset = invocation.namedArguments[#offset] as int;
          final count = invocation.namedArguments[#count] as int;
          return (
            messages: messages.skip(offset).take(count).toList(),
            total: null,
          );
        });

    RoomMessageSearchCubit cubit({bool localOnly = false}) {
      final c = RoomMessageSearchCubit(
        local: local,
        rest: rest,
        rid: 'r1',
        localOnly: () => localOnly,
        delay: noDelay,
        pageSize: 2,
      );
      addTearDown(c.close);
      return c;
    }

    Future<void> settle() => Future<void>.delayed(Duration.zero);

    test(
      'najpierw wyniki z urządzenia, potem z serwera bez powtórzeń',
      () async {
        serverFinds([
          message('a', text: 'raport lokalny'),
          message('s1', text: 'raport tylko na serwerze'),
        ]);
        final search = cubit()..search('raport');
        await settle();
        expect(search.state.results.map((r) => r.message.id), ['a', 'arch']);
        expect(search.state.oldest, t0);
        expect(search.state.hasMore, isTrue);
        verifyNever(
          () => rest.searchMessages(
            any(),
            any(),
            count: any(named: 'count'),
            offset: any(named: 'offset'),
          ),
        );

        await search.loadMore();
        expect(search.state.results.map((r) => r.message.id), [
          'a',
          'arch',
          's1',
        ]);
        final server = search.state.results.last;
        expect(server.server, isTrue);
        // Trafienia w wynikach serwera liczy szukanie lokalne.
        expect(
          server.highlights.first,
          const SearchHighlight(SearchField.text, 0, 6),
        );
        expect(search.state.hasMore, isTrue);
        await search.loadMore();
        expect(search.state.hasMore, isFalse);
      },
    );

    test(
      'wynik z urządzenia usunięty z bazy znika, wynik serwera zostaje',
      () async {
        serverFinds([message('s1', text: 'raport tylko na serwerze')]);
        final search = cubit()..search('raport');
        await settle();
        await search.loadMore();
        expect(search.state.results.map((r) => r.message.id), [
          'a',
          'arch',
          's1',
        ]);
        local.change('arch');
        await settle();
        await settle();
        expect(search.state.results.map((r) => r.message.id), ['a', 's1']);
      },
    );

    test('pokój szyfrowany: tylko wyniki z urządzenia', () async {
      serverFinds([message('s1', text: 'raport')]);
      final search = cubit(localOnly: true)..search('raport');
      await settle();
      expect(search.state.hasMore, isFalse);
      await search.loadMore();
      verifyNever(
        () => rest.searchMessages(
          any(),
          any(),
          count: any(named: 'count'),
          offset: any(named: 'offset'),
        ),
      );
    });

    test('bez sieci zostają wyniki z urządzenia, nowe zapytanie znów pyta '
        'serwer', () async {
      when(
        () => rest.searchMessages(
          any(),
          any(),
          count: any(named: 'count'),
          offset: any(named: 'offset'),
        ),
      ).thenThrow(const RcNetworkException('offline'));
      final search = cubit()..search('raport');
      await settle();
      await search.loadMore();
      expect(search.state.offline, isTrue);
      expect(search.state.hasMore, isFalse);
      expect(search.state.serverFailure, isNull);
      expect(search.state.results.map((r) => r.message.id), ['a', 'arch']);

      search.search('lokalny');
      await settle();
      expect(search.state.offline, isFalse);
      expect(search.state.hasMore, isTrue);
    });

    test('błąd serwera z ponowieniem', () async {
      when(
        () => rest.searchMessages(
          any(),
          any(),
          count: any(named: 'count'),
          offset: any(named: 'offset'),
        ),
      ).thenThrow(const RcApiException('500', statusCode: 500));
      final search = cubit()..search('raport');
      await settle();
      await search.loadMore();
      expect(search.state.serverFailure, const Failure(FailureKind.server));
      expect(search.state.hasMore, isTrue);
    });
  });
}
