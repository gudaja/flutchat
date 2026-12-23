import 'package:flutchat/src/room/composer_cubit.dart';
import 'package:flutchat/src/room/room_cubit.dart';
import 'package:flutchat/src/room/timeline.dart';
import 'package:flutchat/src/thread/thread_cubit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';

import '../helpers/fakes.dart';
import '../helpers/thread_fakes.dart';
import '../room/fakes.dart';

void main() {
  const minute = Duration(minutes: 1);
  final parent = message('p', text: 'rodzic');
  final r1 = message('r1', threadId: 'p', after: minute);
  final r2 = message('r2', threadId: 'p', after: minute * 2);
  final mine = message('r3', author: me, threadId: 'p', after: minute * 3);

  late RoomTestAccount account;
  late FakeThreadRepository threads;
  late ThreadRealtime realtime;
  late FakeClock clock;
  late List<Future<void> Function()> closers;

  ThreadSnapshot snapshot({
    Message? root,
    List<Message>? replies,
    bool hasOlder = false,
    bool loaded = true,
  }) => ThreadSnapshot(
    parent: root ?? parent,
    replies: replies ?? [r1, r2, mine],
    hasOlder: hasOlder,
    loaded: loaded,
  );

  RoomEntry entry({List<String> unread = const [], bool readOnly = false}) {
    final base = roomEntry(readOnly: readOnly);
    return RoomEntry(
      subscription: base.subscription.copyWith(unreadThreads: unread),
      room: base.room,
    );
  }

  setUp(() {
    account = RoomTestAccount(messages: ThreadMessageRepository())
      ..rooms.current = [entry()];
    threads = FakeThreadRepository()..snapshot = snapshot();
    realtime = ThreadRealtime();
    clock = FakeClock();
    closers = [];
  });

  tearDown(() async {
    for (final close in closers.reversed) {
      await close();
    }
  });

  Future<ThreadCubit> create() async {
    final cubit = ThreadCubit(
      account: account,
      threads: threads,
      realtime: realtime,
      session: testSession(),
      rid: 'r1',
      threadId: 'p',
      clock: clock,
    );
    closers.add(cubit.close);
    await settle();
    return cubit;
  }

  test('otwiera i zamyka wątek w repozytorium', () async {
    final cubit = await create();
    expect(threads.calls, ['open r1 p']);
    await cubit.close();
    closers.clear();
    expect(threads.calls, ['open r1 p', 'close r1 p']);
  });

  test('nieudane otwarcie: zamknięcie nie zdejmuje cudzego otwarcia', () async {
    threads.error = const RcNetworkException('x');
    final cubit = await create();
    threads.error = null;
    await cubit.close();
    closers.clear();
    expect(threads.calls, ['open r1 p']);
  });

  test('odpowiedzi od najnowszej, grupowane jak w pokoju', () async {
    final cubit = await create();
    expect(cubit.state.status, ThreadStatus.ready);
    expect(cubit.state.parent, parent);
    final messages = cubit.state.items.whereType<MessageItem>().toList();
    expect(messages.map((i) => i.message.id), ['r3', 'r2', 'r1']);
    // r2 po r1 od tego samego autora w odstępie minuty: ciąg dalszy grupy.
    expect(messages[1].continuation, isTrue);
    expect(messages[0].continuation, isFalse);
    expect(cubit.state.items.last, isA<DaySeparator>());
  });

  test(
    'bez rodzica i bez okna: ładowanie; po pobraniu bez rodzica: brak',
    () async {
      threads.snapshot = const ThreadSnapshot(
        parent: null,
        replies: [],
        hasOlder: false,
        loaded: false,
      );
      final cubit = await create();
      expect(cubit.state.status, ThreadStatus.loading);
      threads.setSnapshot(
        const ThreadSnapshot(
          parent: null,
          replies: [],
          hasOlder: false,
          loaded: true,
        ),
      );
      await settle();
      expect(cubit.state.status, ThreadStatus.unavailable);
    },
  );

  test('starsze odpowiedzi: stan historii jak w pokoju', () async {
    threads.snapshot = snapshot(hasOlder: true);
    final cubit = await create();
    expect(cubit.state.history, HistoryStatus.idle);
    threads.hasOlder = false;
    await cubit.loadOlder();
    expect(threads.calls, contains('older p'));
    expect(cubit.state.history, HistoryStatus.complete);
    await cubit.loadOlder();
    expect(threads.calls.where((c) => c == 'older p'), hasLength(1));
  });

  test('błąd starszej strony: stan z błędem, ponowienie', () async {
    threads.snapshot = snapshot(hasOlder: true);
    final cubit = await create();
    threads.error = const RcNetworkException('brak sieci');
    await cubit.loadOlder();
    expect(cubit.state.history, HistoryStatus.failed);
    expect(cubit.state.historyFailure, isNotNull);
  });

  group('przeczytane', () {
    test(
      'tylko gdy czyta i wątek nieprzeczytany, najwyżej co odstęp',
      () async {
        account.rooms.current = [
          entry(unread: ['p']),
        ];
        final cubit = await create();
        expect(cubit.state.unread, isTrue);
        cubit.setVisibility(onTop: true, appActive: false, atBottom: true);
        await settle();
        expect(threads.calls, isNot(contains('read p')));
        cubit.setVisibility(onTop: true, appActive: true, atBottom: true);
        await settle();
        expect(threads.calls.where((c) => c == 'read p'), hasLength(1));
        // Serwer nie zdążył: kolejna zmiana danych dopiero po odstępie.
        account.rooms.emit([
          entry(unread: ['p']),
        ]);
        await settle();
        expect(threads.calls.where((c) => c == 'read p'), hasLength(1));
        clock.advance(const Duration(seconds: 2));
        await settle();
        expect(threads.calls.where((c) => c == 'read p'), hasLength(2));
      },
    );

    test('przeczytany wątek: bez wywołania', () async {
      final cubit = await create();
      cubit.setVisibility(onTop: true, appActive: true, atBottom: true);
      await settle();
      expect(threads.calls, isNot(contains('read p')));
    });
  });

  test('pisze w tym wątku, nie w pokoju ani innym wątku', () async {
    final cubit = await create();
    realtime
      ..emit(const TypingChanged('r1', 'bob', typing: true, threadId: 'p'))
      ..emit(const TypingChanged('r1', 'ewa', typing: true))
      ..emit(const TypingChanged('r1', 'jan', typing: true, threadId: 'inny'));
    await settle();
    expect(cubit.state.typing, ['bob']);
  });

  test('obserwowanie z rodzica i przełączanie', () async {
    final cubit = await create();
    expect(cubit.state.following, isFalse);
    threads.setSnapshot(
      snapshot(root: parent.copyWith(threadParticipants: [meId])),
    );
    await settle();
    expect(cubit.state.following, isTrue);
    expect(await cubit.setFollowing(following: false), isTrue);
    expect(threads.calls, contains('follow p false'));

    threads.error = const RcForbiddenException('nie');
    final failures = <Object>[];
    cubit.followFailures.listen(failures.add);
    expect(await cubit.setFollowing(following: true), isFalse);
    await settle();
    expect(failures, hasLength(1));
  });

  test('odpowiedź z archiwum urządzenia: bez operacji i bez edycji '
      'strzałką', () async {
    final archived = message(
      'r4',
      author: me,
      threadId: 'p',
      after: minute * 4,
    ).copyWith(archivedAt: t0);
    threads.snapshot = snapshot(replies: [r1, r2, mine, archived]);
    final cubit = await create();
    expect(cubit.actionsFor(archived), isEmpty);
    expect(cubit.lastEditableOwnMessage(), mine);
  });

  test('operacje na odpowiedziach według reguł pokoju', () async {
    final cubit = await create();
    expect(cubit.actionsFor(mine), contains(MessageAction.edit));
    expect(cubit.actionsFor(r1), isNot(contains(MessageAction.edit)));
    expect(cubit.lastEditableOwnMessage(), mine);
    expect(await cubit.delete('r3'), isTrue);
    expect(account.messages.calls, contains('delete r3'));
    final failures = <RoomActionFailure>[];
    cubit.failures.listen(failures.add);
    expect(await cubit.edit('r1', 'cudza'), isFalse);
    await settle();
    expect(failures.single.action, MessageAction.edit);
  });

  group('szyfrowanie end-to-end', () {
    final readable = message(
      'jawna',
      author: me,
      threadId: 'p',
      systemType: 'e2e',
      after: minute,
    ).copyWith(e2e: E2eMessageState.encrypted);
    final locked = message(
      'zamknieta',
      author: me,
      text: '',
      threadId: 'p',
      systemType: 'e2e',
      after: minute * 2,
    ).copyWith(e2e: E2eMessageState.waitingForKey);
    final raw = message(
      'surowa',
      author: me,
      text: '',
      threadId: 'p',
      systemType: 'e2e',
      after: minute * 3,
    );
    final waiting = message(
      'czeka',
      author: me,
      threadId: 'p',
      after: minute * 4,
      delivery: DeliveryStatus.waiting,
    ).copyWith(sendBlock: E2eSendBlockReason.waitingForKey);
    final foreignWaiting = message(
      'cudza',
      threadId: 'p',
      after: minute * 5,
      delivery: DeliveryStatus.waiting,
    ).copyWith(sendBlock: E2eSendBlockReason.waitingForKey);

    setUp(
      () => threads.snapshot = snapshot(
        replies: [readable, raw, locked, waiting, foreignWaiting],
      ),
    );

    test('bez odszyfrowanej treści nie ma edycji', () async {
      final cubit = await create();
      expect(cubit.actionsFor(readable), contains(MessageAction.edit));
      expect(cubit.actionsFor(locked), isNot(contains(MessageAction.edit)));
      expect(cubit.actionsFor(raw), isNot(contains(MessageAction.edit)));
      expect(cubit.lastEditableOwnMessage(), readable);
    });

    test('własną odpowiedź czekającą na szyfrowanie można odrzucić', () async {
      final cubit = await create();
      expect(cubit.actionsFor(waiting), {MessageAction.discard});
      expect(cubit.actionsFor(foreignWaiting), isEmpty);
      expect(await cubit.discard('czeka'), isTrue);
      expect(account.messages.calls.last, 'discard czeka');
    });

    test('edycja zatrzymana przez szyfrowanie podaje powód', () async {
      final cubit = await create();
      final failures = <RoomActionFailure>[];
      final subscription = cubit.failures.listen(failures.add);
      account.messages.error = const RcE2eBlockedException(
        E2eSendBlockReason.notReady,
      );
      expect(await cubit.edit('jawna', 'x'), isFalse);
      await settle();
      expect(failures.single.e2eBlock, E2eSendBlockReason.notReady);
      expect(failures.single.action, MessageAction.edit);
      await subscription.cancel();
    });
  });

  group('pole wiadomości wątku', () {
    late ThreadCubit cubit;
    late ComposerDrafts drafts;

    Future<ComposerCubit> composer() async {
      final cubit2 = ComposerCubit(
        room: cubit,
        account: account,
        realtime: realtime,
        drafts: drafts,
      );
      closers.add(cubit2.close);
      await settle();
      return cubit2;
    }

    setUp(() async {
      drafts = ComposerDrafts();
      cubit = await create();
    });

    test('odpowiedź z tmid, opcjonalnie pokazana na kanale', () async {
      final field = await composer();
      field.setText('odpowiedź');
      expect(await field.submit(), ComposerResult.sent);
      field
        ..setShowInChannel(true)
        ..setText('na kanał');
      expect(await field.submit(), ComposerResult.sent);
      final sent = (account.messages as ThreadMessageRepository).sent;
      expect(sent.map((s) => (s.text, s.threadId, s.tshow)), [
        ('odpowiedź', 'p', false),
        ('na kanał', 'p', true),
      ]);
    });

    test(
      '„pokaż też na kanale” wyłącza się po wysyłce, po błędzie wraca',
      () async {
        final field = await composer();
        final messages = account.messages as ThreadMessageRepository;
        field
          ..setShowInChannel(true)
          ..setText('raz');
        expect(await field.submit(), ComposerResult.sent);
        expect(field.state.showInChannel, isFalse);
        field.setText('dwa');
        expect(await field.submit(), ComposerResult.sent);
        expect(messages.sent.map((s) => s.tshow), [true, false]);

        // Nieudana wysyłka przywraca tekst razem z wyborem.
        messages.error = const RcNetworkException('brak sieci');
        field
          ..setShowInChannel(true)
          ..setText('trzy');
        expect(await field.submit(), ComposerResult.failed);
        expect(field.state.text, 'trzy');
        expect(field.state.showInChannel, isTrue);
      },
    );

    test('osobny szkic dla wątku i pokoju', () async {
      final field = await composer();
      field.setText('w wątku');
      expect(drafts.read(draftKey('r1', 'p')), 'w wątku');
      expect(drafts.read('r1'), isEmpty);
      await field.close();
      final again = await composer();
      expect(again.state.text, 'w wątku');
    });

    test('pisze z threadId', () async {
      final field = await composer();
      field.setText('a');
      expect(realtime.typingIn.last, (typing: true, threadId: 'p'));
    });

    test('strzałka w górę edytuje ostatnią własną odpowiedź', () async {
      final field = await composer();
      expect(field.editLast(), isTrue);
      expect(field.state.editing, mine);
      field.setText('poprawiona');
      expect(await field.submit(), ComposerResult.edited);
      expect(account.messages.calls, contains('edit r3 poprawiona'));
    });

    test('blokada pisania z reguł pokoju', () async {
      account.rooms.emit([entry(readOnly: true)]);
      await settle();
      final field = await composer();
      expect(field.state.block, isNotNull);
    });
  });
}
