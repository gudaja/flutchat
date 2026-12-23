import 'dart:async';

import 'package:flutchat/src/message_lists/message_links.dart';
import 'package:flutchat/src/message_lists/message_list_cubit.dart';
import 'package:flutchat/src/room/composer_cubit.dart';
import 'package:flutchat/src/room/room_cubit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rc_core/rc_core.dart';

import '../helpers/fakes.dart';
import '../helpers/thread_fakes.dart';
import '../room/fakes.dart';

void main() {
  late MockRestApi rest;

  setUpAll(() => registerFallbackValue(ThreadFilter.all));

  setUp(() => rest = MockRestApi());

  List<Message> page(int from, int count) => [
    for (var i = from; i < from + count; i++) message('m$i'),
  ];

  MessageListCubit cubit(MessageListKind kind, {int pageSize = 2}) {
    final created = MessageListCubit(
      rest: rest,
      rid: 'r1',
      kind: kind,
      pageSize: pageSize,
      searchDelay: const Duration(milliseconds: 10),
    );
    addTearDown(created.close);
    return created;
  }

  test('przypięte: strony do łącznej liczby, bez powtórek', () async {
    when(() => rest.pinnedMessages('r1', count: 2))
        .thenAnswer((_) async => (messages: page(0, 2), total: 3));
    // Lista przesunęła się o jedną: m1 wraca na drugiej stronie.
    when(() => rest.pinnedMessages('r1', count: 2, offset: 2))
        .thenAnswer((_) async => (messages: page(1, 2), total: 3));
    final list = cubit(MessageListKind.pinned);
    await list.refresh();
    expect(list.state.status, MessageListStatus.ready);
    expect(list.state.hasMore, isTrue);
    await list.loadMore();
    expect(list.state.messages.map((m) => m.id), ['m0', 'm1', 'm2']);
    expect(list.state.hasMore, isFalse);
    await list.loadMore();
    verify(() => rest.pinnedMessages('r1', count: 2, offset: 2)).called(1);
  });

  test('strona samych powtórek nie zatrzymuje stronicowania', () async {
    when(() => rest.pinnedMessages('r1', count: 2))
        .thenAnswer((_) async => (messages: page(0, 2), total: 5));
    // Dwie nowe przypięte na początku listy: druga strona powtarza pierwszą.
    when(() => rest.pinnedMessages('r1', count: 2, offset: 2))
        .thenAnswer((_) async => (messages: page(0, 2), total: 7));
    when(() => rest.pinnedMessages('r1', count: 2, offset: 4))
        .thenAnswer((_) async => (messages: page(2, 2), total: 7));
    final list = cubit(MessageListKind.pinned);
    await list.refresh();
    await list.loadMore();
    await list.loadMore();
    expect(list.state.messages.map((m) => m.id), ['m0', 'm1', 'm2', 'm3']);
    verify(() => rest.pinnedMessages('r1', count: 2, offset: 2)).called(1);
  });

  test('usunięta z listy przesuwa kolejną stronę o jedną', () async {
    when(() => rest.pinnedMessages('r1', count: 2))
        .thenAnswer((_) async => (messages: page(0, 2), total: 4));
    // Po odpięciu m1 serwer ma m0, m2, m3: druga strona od przesunięcia 1.
    when(() => rest.pinnedMessages('r1', count: 2, offset: 1))
        .thenAnswer((_) async => (messages: page(2, 2), total: 3));
    final list = cubit(MessageListKind.pinned);
    await list.refresh();
    list.replace(message('m1'), remove: true);
    await list.loadMore();
    expect(list.state.messages.map((m) => m.id), ['m0', 'm2', 'm3']);
    expect(list.state.hasMore, isFalse);
  });

  test('gwiazdki i wzmianki z odpowiednich metod', () async {
    when(() => rest.starredMessages('r1', count: 2))
        .thenAnswer((_) async => (messages: page(0, 1), total: 1));
    when(() => rest.mentionedMessages('r1', count: 2))
        .thenAnswer((_) async => (messages: page(5, 1), total: 1));
    final starred = cubit(MessageListKind.starred);
    final mentions = cubit(MessageListKind.mentions);
    await starred.refresh();
    await mentions.refresh();
    expect(starred.state.messages.single.id, 'm0');
    expect(mentions.state.messages.single.id, 'm5');
    expect(mentions.state.hasMore, isFalse);
  });

  test(
    'wyszukiwanie: bez tekstu nic, z opóźnieniem, bez łącznej liczby',
    () async {
      when(() => rest.searchMessages('r1', 'ala', count: 2))
          .thenAnswer((_) async => (messages: page(0, 2), total: null));
      when(() => rest.searchMessages('r1', 'ala', count: 2, offset: 2))
          .thenAnswer((_) async => (messages: page(2, 1), total: null));
      final search = cubit(MessageListKind.search);
      await search.refresh();
      expect(search.state.status, MessageListStatus.idle);
      search
        ..search('a')
        ..search('al')
        ..search('ala');
      await Future<void>.delayed(const Duration(milliseconds: 30));
      verifyNever(() => rest.searchMessages('r1', 'a', count: 2));
      expect(search.state.messages, hasLength(2));
      // Pełna strona bez łącznej liczby: może być więcej.
      expect(search.state.hasMore, isTrue);
      await search.loadMore();
      expect(search.state.hasMore, isFalse);
    },
  );

  test(
    'kolejna strona w trakcie opóźnienia wyszukiwania nie miesza zapytań',
    () async {
      when(() => rest.searchMessages('r1', 'ala', count: 2))
          .thenAnswer((_) async => (messages: page(0, 2), total: null));
      when(() => rest.searchMessages('r1', 'kot', count: 2))
          .thenAnswer((_) async => (messages: page(50, 2), total: null));
      when(() => rest.searchMessages('r1', 'kot', count: 2, offset: 2))
          .thenAnswer((_) async => (messages: page(52, 2), total: null));
      final search = cubit(MessageListKind.search);
      search.search('ala');
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(search.state.messages.map((m) => m.id), ['m0', 'm1']);
      // Nowy tekst czeka na opóźnienie, a lista na dole prosi o kolejną stronę.
      search.search('kot');
      await search.loadMore();
      expect(search.state.messages.map((m) => m.id), ['m0', 'm1']);
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(search.state.messages.map((m) => m.id), ['m50', 'm51']);
      verifyNever(() => rest.searchMessages('r1', 'kot', count: 2, offset: 2));
    },
  );

  test('odpowiedź na nieaktualne zapytanie jest odrzucana', () async {
    final slow = Completer<MessagePage>();
    when(() => rest.searchMessages('r1', 'stare', count: 2))
        .thenAnswer((_) => slow.future);
    when(() => rest.searchMessages('r1', 'nowe', count: 2))
        .thenAnswer((_) async => (messages: page(9, 1), total: null));
    final search = cubit(MessageListKind.search);
    search.search('stare');
    await Future<void>.delayed(const Duration(milliseconds: 20));
    search.search('nowe');
    await Future<void>.delayed(const Duration(milliseconds: 20));
    slow.complete((messages: page(0, 2), total: null));
    await Future<void>.delayed(Duration.zero);
    expect(search.state.messages.map((m) => m.id), ['m9']);
  });

  test('wątki: filtr i tekst idą do serwera', () async {
    when(
      () => rest.threads(
        'r1',
        filter: any(named: 'filter'),
        text: any(named: 'text'),
        count: any(named: 'count'),
        offset: any(named: 'offset'),
      ),
    ).thenAnswer((_) async => (messages: page(0, 1), total: 1));
    final threads = cubit(MessageListKind.threads);
    await threads.refresh();
    await threads.setFilter(ThreadFilter.unread);
    threads.search('błąd');
    await Future<void>.delayed(const Duration(milliseconds: 30));
    verifyInOrder([
      () => rest.threads('r1', count: 2),
      () => rest.threads('r1', filter: ThreadFilter.unread, count: 2),
      () => rest.threads(
        'r1',
        filter: ThreadFilter.unread,
        text: 'błąd',
        count: 2,
      ),
    ]);
  });

  test('błąd: stan z błędem, podmiana i usunięcie z listy', () async {
    when(() => rest.pinnedMessages('r1', count: 2))
        .thenThrow(const RcNetworkException('brak sieci'));
    final list = cubit(MessageListKind.pinned);
    await list.refresh();
    expect(list.state.status, MessageListStatus.failed);
    when(() => rest.pinnedMessages('r1', count: 2))
        .thenAnswer((_) async => (messages: page(0, 2), total: 2));
    await list.refresh();
    list.replace(message('m0', text: 'nowa'));
    expect(list.state.messages.first.text, 'nowa');
    list.replace(message('m1'), remove: true);
    expect(list.state.messages.map((m) => m.id), ['m0']);
    expect(list.state.total, 1);
  });

  test('kafelek dyskusji z wiadomości discussion-created', () {
    final tile = Message(
      id: 'd',
      rid: 'r1',
      text: 'Dyskusja',
      ts: t0,
      author: bob,
      systemType: 'discussion-created',
      discussionId: 'drid',
      discussionCount: 3,
      discussionLastMessageAt: t0,
    );
    expect(
      DiscussionTileData.of(tile),
      DiscussionTileData(
        discussionRid: 'drid',
        name: 'Dyskusja',
        messageCount: 3,
        lastMessageAt: t0,
      ),
    );
    expect(DiscussionTileData.of(message('x')), isNull);
  });

  group('cytaty w polu wiadomości', () {
    const link = 'https://a/channel/x?msg=1';

    test('przy edycji cytaty nie wystarczą do wysłania', () {
      final editing = ComposerState(
        quotes: const [link],
        editing: message('m1'),
      );
      expect(editing.canSubmit, isFalse);
      expect(const ComposerState(quotes: [link]).canSubmit, isTrue);
    });

    test('długość liczona razem z cytatami, jak na serwerze', () {
      final text = 'a' * 90;
      final state = ComposerState(
        text: text,
        quotes: const [link],
        maxLength: 100,
      );
      expect(quoteText(state.quotes, text).length, greaterThan(100));
      expect(state.isTooLong, isTrue);
      expect(state.canSubmit, isFalse);
      // Edycja nie dokleja cytatów.
      expect(
        ComposerState(
          text: text,
          quotes: const [link],
          maxLength: 100,
          editing: message('m1'),
        ).isTooLong,
        isFalse,
      );
    });

    test('wysłane przed treścią, puste pole z cytatem też', () async {
      final account = RoomTestAccount(messages: ThreadMessageRepository())
        ..rooms.current = [roomEntry()];
      final realtime = ThreadRealtime();
      final room = RoomCubit(
        account: account,
        realtime: realtime,
        session: testSession(),
        rid: 'r1',
        clock: FakeClock(),
      );
      final field = ComposerCubit(
        room: room,
        account: account,
        realtime: realtime,
        drafts: ComposerDrafts(),
      );
      addTearDown(() async {
        await field.close();
        await room.close();
      });
      await settle();
      field
        ..addQuote('https://a/channel/x?msg=1')
        ..addQuote('https://a/channel/x?msg=1')
        ..addQuote('https://a/channel/x?msg=2')
        ..setText('odpowiedź');
      expect(field.state.quotes, hasLength(2));
      expect(await field.submit(), ComposerResult.sent);
      expect(field.state.quotes, isEmpty);
      field.addQuote('https://a/channel/x?msg=3');
      expect(field.state.canSubmit, isTrue);
      expect(await field.submit(), ComposerResult.sent);
      final sent = (account.messages as ThreadMessageRepository).sent;
      expect(sent.map((s) => (s.text, s.threadId, s.tshow)), [
        (
          '[ ](https://a/channel/x?msg=1) [ ](https://a/channel/x?msg=2)\n'
              'odpowiedź',
          null,
          false,
        ),
        ('[ ](https://a/channel/x?msg=3)', null, false),
      ]);
      // W pokoju „pokaż na kanale” nie ma znaczenia.
      field.setShowInChannel(true);
      expect(field.state.showInChannel, isFalse);
    });
  });
}
