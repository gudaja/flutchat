import 'dart:async';

import 'package:flutchat/src/app/failures.dart';
import 'package:flutchat/src/permissions/permissions.dart';
import 'package:flutchat/src/permissions/room_rules.dart';
import 'package:flutchat/src/room/presence_registry.dart';
import 'package:flutchat/src/room/room_cubit.dart';
import 'package:flutchat/src/room/timeline.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rc_core/rc_core.dart';

import '../helpers/fakes.dart';
import '../helpers/room_admin_fakes.dart' show FakeRoomOperations;
import 'fakes.dart';

/// Elementy osi w skrócie: `U` nieprzeczytane, `D` dzień, `+id` kolejna w grupie.
List<String> shape(RoomState state) => [
  for (final item in state.items)
    switch (item) {
      DaySeparator() => 'D',
      UnreadSeparator() => 'U',
      SystemMessageItem(:final message) => 'S:${message.id}',
      EphemeralItem(:final message) => 'E:${message.id}',
      MessageItem(:final message, :final continuation) =>
        '${continuation ? '+' : ''}${message.id}',
    },
];

void main() {
  const minute = Duration(minutes: 1);
  late RoomTestAccount account;
  late FakeRoomRealtime realtime;
  late FakeClock clock;
  late List<RoomCubit> cubits;

  setUp(() {
    account = RoomTestAccount();
    realtime = FakeRoomRealtime();
    clock = FakeClock();
    cubits = [];
    account.rooms.current = [roomEntry()];
  });

  tearDown(() async {
    for (final cubit in cubits) {
      if (!cubit.isClosed) await cubit.close();
    }
  });

  RoomCubit create({
    String rid = 'r1',
    StateStreamable<Permissions>? permissions,
    RcRestApi? rest,
    PresenceRegistry? presence,
    RoomOperations? operations,
  }) {
    final cubit = RoomCubit(
      account: account,
      realtime: realtime,
      session: testSession(),
      rid: rid,
      permissions: permissions,
      rest: rest,
      presence: presence,
      operations: operations,
      clock: clock,
      toLocal: (instant) => instant.toUtc(),
    );
    cubits.add(cubit);
    return cubit;
  }

  void reading(RoomCubit cubit, {bool atBottom = true}) =>
      cubit.setVisibility(onTop: true, appActive: true, atBottom: atBottom);

  group('cykl życia', () {
    test('otwiera pokój w repozytorium i zamyka go przy zamknięciu', () async {
      final cubit = create();
      await settle();
      expect(account.messages.calls, ['open r1']);
      await cubit.close();
      expect(account.messages.calls, ['open r1', 'close r1']);
      expect(realtime.hasListeners, isFalse);
    });

    test('zamyka pokój także po nieudanym otwarciu', () async {
      account.messages.error = const RcApiException('baza');
      final cubit = create();
      await settle();
      account.messages.error = null;
      await cubit.close();
      expect(account.messages.calls, ['open r1', 'close r1']);
    });

    test('najpierw ładowanie, potem oś z bazy', () async {
      account.messages.timeline = [message('b', after: minute), message('a')];
      final cubit = create();
      expect(cubit.state.status, RoomStatus.loading);
      await settle();
      expect(cubit.state.status, RoomStatus.ready);
      expect(shape(cubit.state), ['+b', 'a', 'D']);
      expect(cubit.state.entry, roomEntry());
    });

    test('pokój usunięty albo bez dostępu to osobny stan', () async {
      final cubit = create();
      await settle();
      account.rooms.emit([]);
      await settle();
      expect(cubit.state.status, RoomStatus.unavailable);
      account.rooms.emit([roomEntry()]);
      await settle();
      expect(cubit.state.status, RoomStatus.ready);
    });

    test('otwarcie ukrytego pokoju przywraca go na listę, raz', () async {
      final entry = roomEntry();
      account.rooms.current = [
        entry.copyWith(subscription: entry.subscription.copyWith(open: false)),
      ];
      final operations = FakeRoomOperations();
      create(operations: operations);
      await settle();
      account.rooms.emit(account.rooms.current);
      await settle();
      expect(operations.calls, ['reopen r1']);
    });

    test('ukrycie otwartego pokoju nie przywraca go od razu', () async {
      final operations = FakeRoomOperations();
      create(operations: operations);
      await settle();
      final entry = roomEntry();
      account.rooms.emit([
        entry.copyWith(subscription: entry.subscription.copyWith(open: false)),
      ]);
      await settle();
      expect(operations.calls, isEmpty);
    });

    test('pokój nieznany od początku', () async {
      account.rooms.current = [];
      final cubit = create();
      await settle();
      expect(cubit.state.status, RoomStatus.unavailable);
    });

    test('błąd odczytu bazy', () async {
      final cubit = create();
      await settle();
      account.messages.fail(StateError('baza'));
      await settle();
      expect(cubit.state.status, RoomStatus.failed);

      // Kolejny udany odczyt kończy stan błędu.
      account.messages.setTimeline([message('a')]);
      await settle();
      expect(cubit.state.status, RoomStatus.ready);
    });

    test('okres grupowania z ustawień serwera', () async {
      account.messages.timeline = [
        message('b', after: minute * 2),
        message('a'),
      ];
      final cubit = create();
      await settle();
      expect(shape(cubit.state), ['+b', 'a', 'D']);
      account.setSettings(const ServerSettings({'Message_GroupingPeriod': 60}));
      await settle();
      expect(shape(cubit.state), ['b', 'a', 'D']);
    });

    test('ukryte wiadomości systemowe z ustawień serwera', () async {
      account
        ..messages.timeline = [message('j', systemType: 'uj')]
        ..setSettings(
          const ServerSettings({
            'Hide_System_Messages': ['uj'],
          }),
        );
      final cubit = create();
      await settle();
      expect(shape(cubit.state), isEmpty);
    });
  });

  group('separator nieprzeczytanych', () {
    final messages = [
      message('c', after: minute * 3),
      message('b', after: minute * 2),
      message('a'),
    ];

    test(
      'przy pierwszej cudzej nowszej niż lastSeen z chwili otwarcia',
      () async {
        account
          ..messages.timeline = messages
          ..rooms.current = [roomEntry(unread: 2, lastSeen: t0.add(minute))];
        final cubit = create();
        await settle();
        expect(shape(cubit.state), ['+c', 'b', 'U', 'a', 'D']);
      },
    );

    test(
      'nie przeskakuje po oznaczeniu jako przeczytany ani po nowej wiadomości',
      () async {
        account
          ..messages.timeline = messages
          ..rooms.current = [roomEntry(unread: 2, lastSeen: t0.add(minute))];
        final cubit = create();
        await settle();
        reading(cubit);
        await settle();
        expect(account.rooms.markReadCalls, 1);
        // Serwer przesuwa `ls` po oznaczeniu.
        account.rooms.emit([roomEntry(lastSeen: t0.add(minute * 10))]);
        account.messages.setTimeline([
          message('d', author: ewa, after: minute * 11),
          ...messages,
        ]);
        await settle();
        expect(shape(cubit.state), ['d', '+c', 'b', 'U', 'a', 'D']);
      },
    );

    test(
      'bez nieprzeczytanych przy otwarciu i podczas czytania: brak separatora',
      () async {
        account
          ..messages.timeline = messages
          ..rooms.current = [roomEntry(lastSeen: t0.add(minute * 5))];
        final cubit = create();
        await settle();
        reading(cubit);
        account.messages.setTimeline([
          message('d', after: minute * 6),
          ...messages,
        ]);
        account.rooms.emit([
          roomEntry(unread: 1, lastSeen: t0.add(minute * 5)),
        ]);
        await settle();
        expect(shape(cubit.state), ['+d', '+c', '+b', 'a', 'D']);
      },
    );

    test(
      'własna wiadomość zdejmuje separator, jak wysyłka w oryginale',
      () async {
        account
          ..messages.timeline = messages
          ..rooms.current = [roomEntry(unread: 2, lastSeen: t0.add(minute))];
        final cubit = create();
        await settle();
        expect(shape(cubit.state), contains('U'));
        final own = message(
          'm',
          author: me,
          after: minute * 4,
          delivery: DeliveryStatus.pending,
        );
        account.messages.setTimeline([own, ...messages]);
        await settle();
        expect(shape(cubit.state), isNot(contains('U')));

        // Później, gdy użytkownik nie czyta: separator tylko nad nowszą od własnej, także
        // gdy `ls` z serwera jeszcze się nie przesunął.
        reading(cubit, atBottom: false);
        account.messages.setTimeline([
          message('d', author: ewa, after: minute * 6),
          own.copyWith(delivery: DeliveryStatus.sent),
          ...messages,
        ]);
        account.rooms.emit([roomEntry(unread: 3, lastSeen: t0.add(minute))]);
        await settle();
        expect(shape(cubit.state).take(3), ['d', 'U', 'm']);
        expect(shape(cubit.state).where((e) => e == 'U'), hasLength(1));
      },
    );

    test('własna sprzed otwarcia (np. nieudana) zostawia separator', () async {
      account
        ..messages.timeline = [
          message(
            'f',
            author: me,
            after: minute * 4,
          ).copyWith(delivery: DeliveryStatus.failed),
          ...messages,
        ]
        ..rooms.current = [roomEntry(unread: 2, lastSeen: t0.add(minute))];
      final cubit = create();
      await settle();
      expect(shape(cubit.state), contains('U'));
    });

    test(
      'nowe wiadomości, gdy użytkownik nie czyta, dostają separator',
      () async {
        account
          ..messages.timeline = messages
          ..rooms.current = [roomEntry(lastSeen: t0.add(minute * 5))];
        final cubit = create();
        await settle();
        reading(cubit, atBottom: false);
        account.messages.setTimeline([
          message('d', author: ewa, after: minute * 6),
          ...messages,
        ]);
        account.rooms.emit([
          roomEntry(unread: 1, lastSeen: t0.add(minute * 5)),
        ]);
        await settle();
        expect(shape(cubit.state), ['d', 'U', '+c', '+b', 'a', 'D']);
      },
    );
  });

  group('oznaczanie jako przeczytany', () {
    setUp(() {
      account.rooms.current = [roomEntry(unread: 1, lastSeen: t0)];
      account.messages.timeline = [message('a', after: minute)];
    });

    test(
      'tylko gdy pokój na wierzchu, aplikacja aktywna i oś na dole',
      () async {
        final cubit = create();
        await settle();
        for (final (onTop, appActive, atBottom) in [
          (false, true, true),
          (true, false, true),
          (true, true, false),
        ]) {
          cubit.setVisibility(
            onTop: onTop,
            appActive: appActive,
            atBottom: atBottom,
          );
          await settle();
        }
        expect(account.rooms.markReadCalls, 0);
        reading(cubit);
        await settle();
        expect(account.rooms.markReadCalls, 1);
      },
    );

    test('bez pętli po własnym zdarzeniu', () async {
      final cubit = create();
      await settle();
      reading(cubit);
      await settle();
      clock.advance(const Duration(minutes: 1));
      reading(cubit);
      await settle();
      expect(account.rooms.markReadCalls, 1);
      expect(cubit.state.entry!.subscription.unread, 0);
    });

    test(
      'ograniczenie częstotliwości: kolejne najwcześniej po odstępie',
      () async {
        final cubit = create();
        await settle();
        reading(cubit);
        await settle();
        expect(account.rooms.markReadCalls, 1);

        clock.advance(const Duration(milliseconds: 500));
        account.rooms.emit([roomEntry(unread: 1, lastSeen: t0)]);
        await settle();
        account.rooms.emit([roomEntry(unread: 2, lastSeen: t0)]);
        await settle();
        expect(account.rooms.markReadCalls, 1);
        expect(clock.pendingTimers, 1);

        clock.advance(const Duration(milliseconds: 1499));
        await settle();
        expect(account.rooms.markReadCalls, 1);
        clock.advance(const Duration(milliseconds: 1));
        await settle();
        expect(account.rooms.markReadCalls, 2);
      },
    );

    test('błąd nie powoduje ponawiania w pętli', () async {
      account.rooms.markReadError = const RcNetworkException('brak sieci');
      final cubit = create();
      await settle();
      reading(cubit);
      await settle();
      clock.advance(const Duration(minutes: 5));
      await settle();
      expect(account.rooms.markReadCalls, 1);
      expect(clock.pendingTimers, 0);

      account.rooms.markReadError = null;
      reading(cubit);
      await settle();
      expect(account.rooms.markReadCalls, 2);
    });

    test('po zamknięciu nic nie oznacza', () async {
      final cubit = create();
      await settle();
      reading(cubit);
      account.rooms.emit([roomEntry(unread: 3, lastSeen: t0)]);
      await settle();
      await cubit.close();
      clock.advance(const Duration(minutes: 1));
      expect(account.rooms.markReadCalls, 1);
    });
  });

  group('kto pisze', () {
    test('tylko ten pokój, bez wątków i bez siebie', () async {
      final cubit = create();
      await settle();
      realtime
        ..emit(const TypingChanged('r1', 'bob', typing: true))
        ..emit(const TypingChanged('r1', 'ewa', typing: true))
        ..emit(const TypingChanged('r2', 'olek', typing: true))
        ..emit(const TypingChanged('r1', 'kuba', typing: true, threadId: 't'))
        ..emit(const TypingChanged('r1', 'anna', typing: true))
        ..emit(const TypingChanged('r1', 'bob', typing: true));
      expect(cubit.state.typing, ['bob', 'ewa']);
      realtime.emit(const TypingChanged('r1', 'ewa', typing: false));
      expect(cubit.state.typing, ['bob']);
    });

    test('zerwanie połączenia czyści wskaźniki', () async {
      final cubit = create();
      await settle();
      realtime.emit(const TypingChanged('r1', 'bob', typing: true));
      realtime.setStatus(RealtimeStatus.waiting);
      await settle();
      expect(cubit.state.typing, isEmpty);
      expect(cubit.state.connection, RealtimeStatus.waiting);
    });
  });

  group('obecność rozmówcy', () {
    late MockRestApi rest;

    setUp(() {
      rest = MockRestApi();
      when(() => rest.presence({'uBob456'}))
          .thenAnswer((_) async => {'uBob456': UserPresence.away});
    });

    test(
      'w rozmowie bezpośredniej: stan początkowy i zmiany na żywo',
      () async {
        final registry = PresenceRegistry(realtime);
        account.rooms.current = [
          roomEntry(rid: 'dm', type: RoomType.direct, uids: [meId, 'uBob456']),
        ];
        final cubit = create(rid: 'dm', rest: rest, presence: registry);
        await settle();
        expect(cubit.state.peerPresence, UserPresence.away);
        expect(realtime.presenceSets.last, {'uBob456'});

        realtime
          ..emit(const PresenceChanged('uEwa789', UserPresence.busy))
          ..emit(const PresenceChanged('uBob456', UserPresence.online));
        expect(cubit.state.peerPresence, UserPresence.online);

        await cubit.close();
        expect(realtime.presenceSets.last, isEmpty);
      },
    );

    test('rozmówca z rid, gdy pokój nie ma uids', () async {
      account.rooms.current = [
        roomEntry(rid: 'uBob456$meId', type: RoomType.direct, withRoom: false),
      ];
      final cubit = create(rid: 'uBob456$meId', rest: rest);
      await settle();
      expect(cubit.state.peerPresence, UserPresence.away);
    });

    test('w kanale nie ma rozmówcy', () async {
      final cubit = create(rest: rest);
      await settle();
      realtime.emit(const PresenceChanged('uBob456', UserPresence.online));
      expect(cubit.state.peerPresence, isNull);
      verifyNever(() => rest.presence(any()));
    });
  });

  group('starsze wiadomości', () {
    test('bez równoległych wywołań; znacznik początku historii', () async {
      final cubit = create();
      await settle();
      account.messages.older = Completer();
      final first = cubit.loadOlder();
      final second = cubit.loadOlder();
      expect(cubit.state.history, HistoryStatus.loading);
      await settle();
      account.messages.older!.complete(false);
      await Future.wait([first, second]);
      expect(cubit.state.history, HistoryStatus.complete);
      await cubit.loadOlder();
      expect(
        account.messages.calls.where((c) => c.startsWith('older')),
        hasLength(1),
      );
    });

    test('są jeszcze starsze: można doczytywać dalej', () async {
      final cubit = create();
      await cubit.loadOlder();
      expect(cubit.state.history, HistoryStatus.idle);
      await cubit.loadOlder();
      expect(
        account.messages.calls.where((c) => c.startsWith('older')),
        hasLength(2),
      );
    });

    test('po błędzie stan z powodem, a kolejne wywołanie ponawia', () async {
      final cubit = create();
      await settle();
      account.messages.error = const RcNetworkException('brak sieci');
      await cubit.loadOlder();
      expect(cubit.state.history, HistoryStatus.failed);
      expect(cubit.state.historyFailure, const Failure(FailureKind.network));

      account.messages.error = null;
      await cubit.loadOlder();
      expect(cubit.state.history, HistoryStatus.idle);
      expect(cubit.state.historyFailure, isNull);
    });
  });

  group('operacje na wiadomościach', () {
    final own = message('own', author: me, after: minute);
    final foreign = message('foreign');
    final failed = message(
      'failed',
      author: me,
      after: minute * 2,
      delivery: DeliveryStatus.failed,
    );

    setUp(() => account.messages.timeline = [failed, own, foreign]);

    test('dostępne operacje według reguł', () async {
      final cubit = create();
      await settle();
      expect(cubit.actionsFor(own), {
        MessageAction.edit,
        MessageAction.delete,
        MessageAction.react,
      });
      expect(cubit.actionsFor(foreign), {MessageAction.react});
      expect(cubit.actionsFor(failed), {
        MessageAction.retry,
        MessageAction.discard,
      });
      expect(cubit.lastEditableOwnMessage(), own);
    });

    test('wiadomość z archiwum urządzenia: bez operacji i bez edycji '
        'strzałką', () async {
      final archived = message(
        'archived',
        author: me,
        after: minute * 3,
      ).copyWith(archivedAt: t0);
      account.messages.timeline = [archived, own, foreign];
      final cubit = create();
      await settle();
      expect(cubit.actionsFor(archived), isEmpty);
      expect(cubit.lastEditableOwnMessage(), own);
    });

    test('limit edycji liczony zegarem cubitu', () async {
      account.setSettings(
        const ServerSettings({'Message_AllowEditing_BlockEditInMinutes': 10}),
      );
      final cubit = create();
      await settle();
      expect(cubit.actionsFor(own), contains(MessageAction.edit));
      clock.advance(minute * 11);
      expect(cubit.actionsFor(own), isNot(contains(MessageAction.edit)));
      expect(cubit.lastEditableOwnMessage(), isNull);
    });

    test('uprawnienia z cubitu uprawnień', () async {
      final permissions = _Permissions(
        const Permissions({
          PermissionIds.deleteMessage: {'user'},
        }),
      );
      final cubit = create(permissions: permissions);
      await settle();
      expect(cubit.actionsFor(foreign), isNot(contains(MessageAction.delete)));
      permissions.add(
        const Permissions({
          PermissionIds.deleteMessage: {'moderator'},
        }),
      );
      account.rooms.emit([
        roomEntry(roles: ['moderator']),
      ]);
      await settle();
      expect(cubit.actionsFor(foreign), contains(MessageAction.delete));
      expect(cubit.state.rules.permissions.loaded, isTrue);
      await permissions.close();
    });

    test('każda operacja woła repozytorium', () async {
      final cubit = create();
      await settle();
      expect(await cubit.delete('own'), isTrue);
      expect(await cubit.toggleReaction('foreign', ':+1:'), isTrue);
      expect(await cubit.edit('own', 'nowa treść'), isTrue);
      expect(await cubit.retry('failed'), isTrue);
      expect(await cubit.discard('failed'), isTrue);
      expect(await cubit.delete('failed'), isTrue);
      expect(account.messages.calls.skip(1), [
        'delete own',
        'react foreign :+1:',
        'edit own nowa treść',
        'retry failed',
        'discard failed',
        'delete failed',
      ]);
    });

    test('błąd to jednorazowe zdarzenie, a oś się nie zmienia', () async {
      final cubit = create();
      await settle();
      final failures = <RoomActionFailure>[];
      final subscription = cubit.failures.listen(failures.add);
      final before = cubit.state.items;
      account.messages.error = const RcApiException(
        'nie wolno',
        code: 'error-action-not-allowed',
      );
      expect(await cubit.delete('own'), isFalse);
      await settle();
      expect(failures, [
        const RoomActionFailure(
          MessageAction.delete,
          'own',
          Failure(FailureKind.server, code: 'error-action-not-allowed'),
        ),
      ]);
      expect(cubit.state.items, before);
      expect(cubit.state.busy, isEmpty);
      await subscription.cancel();
    });

    test('niedozwolona operacja nie idzie do serwera', () async {
      final cubit = create();
      await settle();
      final failures = <RoomActionFailure>[];
      final subscription = cubit.failures.listen(failures.add);
      expect(await cubit.delete('foreign'), isFalse);
      expect(await cubit.edit('nieznana', 'x'), isFalse);
      await settle();
      expect(failures.map((f) => (f.action, f.failure.kind)), [
        (MessageAction.delete, FailureKind.forbidden),
        (MessageAction.edit, FailureKind.forbidden),
      ]);
      expect(account.messages.calls, ['open r1']);
      await subscription.cancel();
    });

    test(
      'w trakcie operacji wiadomość jest zajęta, a druga operacja pomijana',
      () async {
        final cubit = create();
        await settle();
        account.messages.editing = Completer();
        final edit = cubit.edit('own', 'a');
        await settle();
        expect(cubit.state.busy, {'own'});
        expect(await cubit.delete('own'), isFalse);
        account.messages.editing!.complete();
        expect(await edit, isTrue);
        expect(cubit.state.busy, isEmpty);
        expect(account.messages.calls.skip(1), ['edit own a']);
      },
    );
  });

  group('szyfrowanie end-to-end', () {
    final readable = message(
      'jawna',
      author: me,
      systemType: 'e2e',
    ).copyWith(e2e: E2eMessageState.encrypted);
    final locked = message(
      'zamknieta',
      author: me,
      text: '',
      systemType: 'e2e',
      after: minute,
    ).copyWith(e2e: E2eMessageState.waitingForKey);
    final raw = message(
      'surowa',
      author: me,
      text: '',
      systemType: 'e2e',
      after: minute * 2,
    );
    final waiting = message(
      'czeka',
      author: me,
      after: minute * 3,
      delivery: DeliveryStatus.waiting,
    ).copyWith(sendBlock: E2eSendBlockReason.notReady);
    final foreignWaiting = message(
      'cudza',
      after: minute * 4,
      delivery: DeliveryStatus.waiting,
    ).copyWith(sendBlock: E2eSendBlockReason.notReady);

    setUp(
      () => account.messages.timeline = [
        foreignWaiting,
        waiting,
        raw,
        locked,
        readable,
      ],
    );

    test('bez odszyfrowanej treści nie ma edycji', () async {
      final cubit = create();
      await settle();
      expect(cubit.actionsFor(readable), contains(MessageAction.edit));
      expect(cubit.actionsFor(locked), isNot(contains(MessageAction.edit)));
      expect(cubit.actionsFor(raw), isNot(contains(MessageAction.edit)));
      expect(cubit.lastEditableOwnMessage(), readable);
    });

    test('własną wiadomość czekającą na szyfrowanie można odrzucić', () async {
      final cubit = create();
      await settle();
      expect(cubit.actionsFor(waiting), {MessageAction.discard});
      expect(cubit.actionsFor(foreignWaiting), isEmpty);
      expect(await cubit.discard('czeka'), isTrue);
      expect(account.messages.calls.last, 'discard czeka');
    });

    test('edycja zatrzymana przez szyfrowanie podaje powód', () async {
      final cubit = create();
      await settle();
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

  test('pisanie zablokowane w pokoju zarchiwizowanym', () async {
    account.rooms.current = [roomEntry(archived: true)];
    final cubit = create();
    await settle();
    expect(cubit.state.writeBlock, WriteBlock.archived);
  });
}

/// Źródło uprawnień sterowane z testu.
class _Permissions extends Cubit<Permissions> {
  _Permissions(super.initial);

  void add(Permissions permissions) => emit(permissions);
}
