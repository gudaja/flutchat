import 'dart:async';

import 'package:flutchat/src/uikit/uikit_cubit.dart';
import 'package:flutchat/src/uikit/uikit_triggers.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';

import '../helpers/command_fakes.dart';
import '../room/fakes.dart';

UiKitServerInteraction _modal(String triggerId, {String appId = 'app-1'}) =>
    UiKitServerInteraction.fromJson({
      'type': 'modal.open',
      'triggerId': triggerId,
      'appId': appId,
      'view': {'id': 'v1', 'blocks': <Object?>[]},
    })!;

Message _withBlocks() => message('m1', threadId: 't1').copyWith(
  blocks: [
    {
      'type': 'actions',
      'appId': 'app-1',
      'blockId': 'b1',
      'elements': [
        {
          'type': 'button',
          'actionId': 'go',
          'text': {'type': 'plain_text', 'text': 'Idź'},
          'value': 'v',
        },
        {
          'type': 'button',
          'actionId': 'site',
          'text': {'type': 'plain_text', 'text': 'Strona'},
          'url': 'https://example.com',
        },
        {
          'type': 'static_select',
          'actionId': 'pick',
          'options': [
            {
              'text': {'type': 'plain_text', 'text': 'A'},
              'value': 'a',
            },
          ],
        },
      ],
    },
    {
      'type': 'video_conf',
      'callId': 'call1',
      'blockId': 'call1',
      'appId': 'videoconf-core',
    },
    {
      'type': 'actions',
      'appId': 'videoconf-core',
      'blockId': 'call1',
      'elements': [
        {
          'type': 'button',
          'actionId': 'join',
          'text': {'type': 'plain_text', 'text': 'Dołącz'},
        },
      ],
    },
    {
      'type': 'actions',
      'appId': '../zły',
      'elements': [
        {
          'type': 'button',
          'actionId': 'x',
          'text': {'type': 'plain_text', 'text': 'X'},
        },
      ],
    },
  ],
  attachments: [
    const Attachment(
      actions: [
        {'type': 'button', 'text': 'Strona', 'url': 'https://a.b'},
        {
          'type': 'button',
          'text': 'Tak',
          'msg': 'tak',
          'msg_in_chat_window': true,
        },
        {
          'type': 'button',
          'text': 'Pole',
          'msg': 'szkic',
          'msg_in_chat_window': true,
          'msg_processing_type': 'respondWithMessage',
        },
        {
          'type': 'button',
          'text': 'Cytuj',
          'msg_in_chat_window': true,
          'msg_processing_type': 'respondWithQuotedMessage',
          'msgId': 'm0',
        },
      ],
    ),
  ],
);

void main() {
  group('UiKitTriggers', () {
    test('odpowiedź tylko dla znanego triggerId i tylko raz', () async {
      final clock = FakeClock();
      final events = StreamController<RealtimeEvent>();
      var n = 0;
      final triggers = UiKitTriggers(
        events: events.stream,
        clock: clock,
        newId: () => 't${n++}',
      );
      final received = <UiKitServerInteraction>[];
      triggers.interactions.listen(received.add);

      final id = triggers.create('app-1');
      expect(triggers.isPending(id), isTrue);
      expect(triggers.handle(_modal('obcy')), isFalse);
      events.add(UiKitInteractionReceived(_modal(id)));
      await pumpEventQueue();
      expect(received, hasLength(1));
      expect(triggers.handle(_modal(id)), isFalse, reason: 'drugi raz');

      final late = triggers.create('app-1');
      clock.advance(const Duration(seconds: 5));
      expect(triggers.isPending(late), isFalse);
      expect(triggers.handle(_modal(late)), isFalse, reason: 'po czasie');
      expect(received, hasLength(1));

      await triggers.close();
      await events.close();
    });
  });

  group('UiKitCubit', () {
    late FakeUiKitApi api;
    late UiKitTriggers triggers;
    late List<UiKitServerInteraction> received;

    setUp(() {
      api = FakeUiKitApi();
      var n = 0;
      triggers = UiKitTriggers(newId: () => 'tr${n++}');
      received = [];
      triggers.interactions.listen(received.add);
    });

    tearDown(() => triggers.close());

    UiKitCubit cubit({Duration timeout = const Duration(seconds: 5)}) {
      final cubit = UiKitCubit(
        message: _withBlocks(),
        api: api,
        triggers: triggers,
        timeout: timeout,
      );
      addTearDown(cubit.close);
      return cubit;
    }

    UiKitElement element(UiKitCubit c, int block, int index) =>
        (c.state.blocks[block] as UiKitActions).elements[index];

    test('bloki i stare akcje z wiadomości', () {
      final c = cubit();
      expect(c.state.blocks, hasLength(4));
      expect(c.state.blocks[1], isA<UiKitVideoConference>());
      expect(c.state.attachmentActions.single, hasLength(4));
    });

    test('akcja: ciało, blokada podwójnego kliknięcia, odpowiedź', () async {
      final c = cubit();
      final go = element(c, 0, 0);
      expect(await c.action(go), const UiKitNothing());
      expect(c.state.busy, isTrue);
      expect(await c.action(go), const UiKitNothing());
      expect(api.actions, hasLength(1), reason: 'drugie kliknięcie pominięte');
      final (action, triggerId) = api.actions.single;
      expect(action.toJson(triggerId), {
        'type': 'blockAction',
        'actionId': 'go',
        'payload': {'blockId': 'b1', 'value': 'v'},
        'container': {'type': 'message', 'id': 'm1'},
        'mid': 'm1',
        'rid': 'r1',
        'tmid': 't1',
        'triggerId': 'tr0',
      });
      api.replies.single.complete(_modal(triggerId));
      await pumpEventQueue();
      expect(c.state.busy, isFalse);
      expect(c.state.error, isNull);
      expect(received.single.view!.id, 'v1');
    });

    test(
      'zmiana pokoju w trakcie czekania: odpowiedź bez błędu, okno jak w web '
      '(UIK-02)',
      () async {
        final c = cubit();
        await c.action(element(c, 0, 0));
        final triggerId = api.actions.single.$2;
        // Wiadomość znika z ekranu (inny pokój): ekran zamyka cubit.
        await c.close();
        api.replies.single.complete(_modal(triggerId));
        await pumpEventQueue();
        expect(c.isClosed, isTrue);
        // Okno aplikacji należy do konta, więc i tak się otwiera.
        expect(received.single.view!.id, 'v1');
      },
    );

    test('zamknięcie konta w trakcie czekania: czas mija bez błędu', () async {
      final c = cubit(timeout: const Duration(milliseconds: 10));
      await c.action(element(c, 0, 0));
      await c.close();
      await triggers.close();
      await Future<void>.delayed(const Duration(milliseconds: 30));
      api.replies.single.complete(null);
      await pumpEventQueue();
      expect(c.isClosed, isTrue);
    });

    test('wybór z listy wysyła wybraną wartość', () async {
      final c = cubit();
      await c.action(element(c, 0, 2), value: 'a');
      expect(api.actions.single.$1.value, 'a');
      expect(api.actions.single.$1.actionId, 'pick');
    });

    test('przycisk z adresem: otwórz adres i wyślij akcję', () async {
      final c = cubit();
      expect(
        await c.action(element(c, 0, 1)),
        UiKitOpenUrl(Uri.parse('https://example.com')),
      );
      expect(api.actions.single.$1.actionId, 'site');
    });

    test('po czasie: błąd timeout, potem można spróbować znowu', () async {
      final c = cubit(timeout: const Duration(milliseconds: 20));
      await c.action(element(c, 0, 0));
      await Future<void>.delayed(const Duration(milliseconds: 80));
      expect(c.state.busy, isFalse);
      expect(c.state.error, UiKitActionError.timeout);
      expect(c.state.errorSerial, 1);
      await c.action(element(c, 0, 0));
      expect(api.actions, hasLength(2));
      expect(c.state.error, isNull);
      api.replies.last.completeError(
        const RcApiException('HTTP 500', statusCode: 500),
      );
      await pumpEventQueue();
      expect(c.state.error, UiKitActionError.failed);
      expect(c.state.errorSerial, 2);
    });

    test('akcje wbudowane obsługuje klient, nie aplikacja', () async {
      final c = cubit();
      expect(
        await c.action(element(c, 2, 0)),
        const UiKitCoreOutcome(UiKitCoreAction.joinVideoConference, 'call1'),
      );
      expect(api.actions, isEmpty);
    });

    test('zły appId: nic nie jest wysyłane', () async {
      final c = cubit();
      expect(await c.action(element(c, 3, 0)), const UiKitNothing());
      expect(api.actions, isEmpty);
      expect(c.state.busy, isFalse);
    });

    test('stare akcje: adres, wysłanie, pole, cytat', () {
      final c = cubit();
      final actions = c.state.attachmentActions.single;
      expect(
        c.attachmentAction(actions[0]),
        UiKitOpenUrl(Uri.parse('https://a.b')),
      );
      expect(c.attachmentAction(actions[1]), const UiKitSendMessage('tak'));
      expect(c.attachmentAction(actions[2]), const UiKitFillComposer('szkic'));
      expect(c.attachmentAction(actions[3]), const UiKitQuoteMessage('m0'));
      expect(api.actions, isEmpty);
    });
  });
}
