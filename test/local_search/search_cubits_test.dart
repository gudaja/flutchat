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
