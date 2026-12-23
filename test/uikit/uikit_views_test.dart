import 'dart:async';

import 'package:flutchat/src/uikit/uikit_cubit.dart' show UiKitActionError;
import 'package:flutchat/src/uikit/uikit_triggers.dart';
import 'package:flutchat/src/uikit/uikit_views.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';

import '../helpers/command_fakes.dart';
import '../room/fakes.dart';

/// Widok okna w kształcie z ui-kit 9.1.2: pole tekstowe, wybór i przełączniki w blokach
/// `input`, przycisk w `actions`, sekcja z dodatkiem (bez stanu).
Json _view(String id, {Json extra = const {}}) => {
  'id': id,
  'appId': 'app-1',
  'type': 'modal',
  'title': {'type': 'plain_text', 'text': 'Zgłoszenie'},
  'submit': {
    'type': 'button',
    'actionId': 'send',
    'text': {'type': 'plain_text', 'text': 'Wyślij'},
  },
  'close': {
    'type': 'button',
    'actionId': 'cancel',
    'text': {'type': 'plain_text', 'text': 'Anuluj'},
  },
  'blocks': [
    {
      'type': 'input',
      'blockId': 'b-title',
      'label': {'type': 'plain_text', 'text': 'Tytuł'},
      'element': {
        'type': 'plain_text_input',
        'actionId': 'title',
        'initialValue': 'Start',
      },
    },
    {
      'type': 'input',
      'blockId': 'b-kind',
      'label': {'type': 'plain_text', 'text': 'Rodzaj'},
      'element': {
        'type': 'static_select',
        'actionId': 'kind',
        'initialOption': {
          'text': {'type': 'plain_text', 'text': 'Błąd'},
          'value': 'bug',
        },
        'options': [
          {
            'text': {'type': 'plain_text', 'text': 'Błąd'},
            'value': 'bug',
          },
          {
            'text': {'type': 'plain_text', 'text': 'Pomysł'},
            'value': 'idea',
          },
        ],
      },
    },
    {
      'type': 'input',
      'blockId': 'b-flags',
      'label': {'type': 'plain_text', 'text': 'Opcje'},
      'element': {
        'type': 'checkbox',
        'actionId': 'flags',
        'options': [
          {
            'text': {'type': 'plain_text', 'text': 'Pilne'},
            'value': 'urgent',
          },
        ],
      },
    },
    {
      'type': 'actions',
      'blockId': 'b-actions',
      'elements': [
        {
          'type': 'button',
          'actionId': 'refresh',
          'value': 'r',
          'text': {'type': 'plain_text', 'text': 'Odśwież'},
        },
      ],
    },
  ],
  ...extra,
};

UiKitServerInteraction _interaction(
  String type,
  String triggerId, {
  Json? view,
  Json extra = const {},
}) => UiKitServerInteraction.fromJson({
  'type': type,
  'triggerId': triggerId,
  'appId': 'app-1',
  'view': ?view,
  ...extra,
})!;

void main() {
  late FakeUiKitApi api;
  late UiKitTriggers triggers;
  late UiKitViewsCubit views;
  late FakeClock clock;

  setUp(() {
    api = FakeUiKitApi();
    clock = FakeClock();
    var n = 0;
    triggers = UiKitTriggers(newId: () => 'tr${n++}');
    views = UiKitViewsCubit(api: api, triggers: triggers, clock: clock);
  });

  tearDown(() async {
    await views.close();
    await triggers.close();
  });

  /// Okno otwarte odpowiedzią na akcję użytkownika (strumień z triggerId).
  Future<void> openModal(String id, {Json extra = const {}}) async {
    final trigger = triggers.create('app-1');
    triggers.handle(
      _interaction('modal.open', trigger, view: _view(id, extra: extra)),
    );
    await pumpEventQueue();
  }

  group('otwieranie', () {
    test('modal.open tylko ze znanym triggerId; wartości początkowe', () async {
      triggers.handle(_interaction('modal.open', 'obcy', view: _view('v1')));
      await pumpEventQueue();
      expect(views.state.views, isEmpty, reason: 'bez działania użytkownika');

      await openModal('v1');
      final open = views.state.modals.single;
      expect(open.id, 'v1');
      // Web 9.1.2 wysyła każdy blok z polem, puste jako `{}` (sprawdzone na żywo):
      // aplikacje destrukturyzują `state.<blok>.<pole>` i bez bloku rzucają TypeError.
      expect(open.formState, {
        'b-title': {'title': 'Start'},
        'b-kind': {'kind': 'bug'},
        'b-flags': <String, Object?>{},
        'b-actions': <String, Object?>{},
      });
    });

    test('modal.open zamyka inne okna tej aplikacji', () async {
      await openModal('v1');
      await openModal('v2');
      expect(views.state.modals.map((v) => v.id), ['v2']);
    });

    test('modal.push: najwyżej trzy okna aplikacji naraz', () async {
      await openModal('v1');
      for (final id in ['v2', 'v3', 'v4']) {
        final trigger = triggers.create('app-1');
        views.apply(_interaction('modal.push', trigger, view: _view(id)));
      }
      expect(views.state.modals.map((v) => v.id), ['v1', 'v2', 'v4']);
    });

    test('banner.open z polami widoku wprost; widać pierwszy', () {
      for (final id in ['b1', 'b2']) {
        views.apply(
          UiKitServerInteraction.fromJson({
            'type': 'banner.open',
            'triggerId': 't',
            'appId': 'app-1',
            'viewId': id,
            'variant': 'warning',
            'blocks': <Object?>[],
          })!,
        );
      }
      expect(views.state.banner!.id, 'b1');
      expect(views.state.banner!.view.variant, 'warning');
      views.apply(_interaction('banner.close', 't', extra: {'viewId': 'b1'}));
      expect(views.state.banner!.id, 'b2');
    });

    test('contextual_bar.open: panel i zdarzenie dla ekranu', () async {
      final opened = <String>[];
      views.barOpened.listen(opened.add);
      views.apply(_interaction('contextual_bar.open', 't', view: _view('p1')));
      await pumpEventQueue();
      expect(opened, ['p1']);
      expect(views.state.view('p1')!.surface, UiKitSurface.contextualBar);
    });
  });

  group('aktualizacja i błędy', () {
    test('modal.update nakłada pola; wpisane wartości zostają', () async {
      await openModal('v1');
      final title =
          (views.state.modals.single.view.blocks.first as UiKitInput).element;
      views.setValue('v1', title, 'Moje');
      views.apply(
        _interaction(
          'modal.update',
          't',
          view: {
            'id': 'v1',
            'title': {'type': 'plain_text', 'text': 'Nowy tytuł'},
          },
        ),
      );
      final open = views.state.modals.single;
      expect(open.view.title!.text, 'Nowy tytuł');
      expect(open.view.blocks, hasLength(4), reason: 'bloki z poprzedniego');
      expect(open.formState['b-title'], {'title': 'Moje'});
    });

    test('errors: lista albo obiekt błędów na polach widoku', () async {
      await openModal('v1');
      views.apply(
        _interaction(
          'errors',
          't',
          extra: {
            'viewId': 'v1',
            'errors': [
              {'title': 'Za krótki'},
            ],
          },
        ),
      );
      expect(views.state.modals.single.errors, {'title': 'Za krótki'});
      views.apply(
        _interaction(
          'errors',
          't',
          extra: {
            'viewId': 'v1',
            'errors': {'kind': 'Wybierz'},
          },
        ),
      );
      expect(views.state.modals.single.errors, {'kind': 'Wybierz'});
    });

    test('zmiana pola zdejmuje jego błąd, inne zostają (UIK-02)', () async {
      await openModal('v1');
      views.apply(
        _interaction(
          'errors',
          't',
          extra: {
            'viewId': 'v1',
            'errors': {'title': 'Za krótki', 'kind': 'Wybierz'},
          },
        ),
      );
      const title = UiKitTextInput(blockId: 'b-title', actionId: 'title');
      views.setValue('v1', title, 'Dłuższy tytuł');
      expect(views.state.modals.single.errors, {'kind': 'Wybierz'});
      expect(views.state.modals.single.values['title']?.value, 'Dłuższy tytuł');
      views.setValue('v1', title, 'Jeszcze dłuższy');
      expect(views.state.modals.single.errors, {'kind': 'Wybierz'});
    });
  });

  group('wysłanie i zamknięcie', () {
    test('viewSubmit: ciało jak web; odpowiedź errors zostawia okno', () async {
      await openModal('v1');
      final kind =
          (views.state.modals.single.view.blocks[1] as UiKitInput).element;
      views.setValue('v1', kind, 'idea');
      final submit = views.submit('v1');
      final (appId, body) = api.interactions.single;
      expect(appId, 'app-1');
      expect(body['type'], 'viewSubmit');
      expect(body['viewId'], 'v1');
      expect(body['triggerId'], 'tr1');
      final sent = (body['payload']! as Json)['view']! as Json;
      expect(sent['id'], 'v1');
      expect(sent['state'], {
        'b-title': {'title': 'Start'},
        'b-kind': {'kind': 'idea'},
        'b-flags': <String, Object?>{},
        'b-actions': <String, Object?>{},
      });
      expect(views.state.busy, isTrue);
      api.interactionReplies.single.complete(
        _interaction(
          'errors',
          'tr1',
          extra: {
            'viewId': 'v1',
            'errors': [
              {'title': 'Zły'},
            ],
          },
        ),
      );
      await submit;
      expect(views.state.busy, isFalse);
      expect(views.state.modals.single.errors, {'title': 'Zły'});
    });

    test('viewSubmit: pusta odpowiedź zamyka okno', () async {
      await openModal('v1');
      final submit = views.submit('v1');
      api.interactionReplies.single.complete(null);
      await submit;
      expect(views.state.views, isEmpty);
    });

    test('submit_disabled: bez wysłania', () async {
      await openModal('v1', extra: {'submit_disabled': true});
      await views.submit('v1');
      expect(api.interactions, isEmpty);
    });

    test('odpowiedź z treści REST obsłużona raz (bez strumienia)', () async {
      await openModal('v1');
      final submit = views.submit('v1');
      final reply = _interaction(
        'modal.update',
        'tr1',
        view: {
          'id': 'v1',
          'title': {'type': 'plain_text', 'text': 'Krok 2'},
        },
      );
      api.interactionReplies.single.complete(reply);
      await submit;
      expect(views.state.modals.single.view.title!.text, 'Krok 2');
      expect(triggers.handle(reply), isFalse, reason: 'triggerId zużyty');
    });

    test('viewClosed: krzyżyk to isCleared, przycisk close nie', () async {
      await openModal('v1');
      final closing = views.closeView('v1');
      final body = api.interactions.single.$2;
      expect(body['type'], 'viewClosed');
      final payload = body['payload']! as Json;
      expect(payload['viewId'], 'v1');
      expect(payload['isCleared'], isTrue);
      expect((payload['view']! as Json)['state'], isA<Json>());
      api.interactionReplies.single.complete(null);
      await closing;
      expect(views.state.views, isEmpty);

      await openModal('v2');
      unawaited(views.closeView('v2', cleared: false));
      expect(
        (api.interactions.last.$2['payload']! as Json)['isCleared'],
        isFalse,
      );
    });

    test('notifyOnClose: false zamyka bez pytania aplikacji', () async {
      await openModal('v1', extra: {'notifyOnClose': false});
      await views.closeView('v1');
      expect(api.interactions, isEmpty);
      expect(views.state.views, isEmpty);
    });

    test('po czasie: okno znika, błąd timeout', () async {
      final short = UiKitViewsCubit(
        api: api,
        triggers: triggers,
        timeout: const Duration(milliseconds: 20),
      );
      addTearDown(short.close);
      final errors = <UiKitActionError>[];
      short.errors.listen(errors.add);
      final trigger = triggers.create('app-1');
      short.apply(_interaction('modal.open', trigger, view: _view('v1')));
      await short.submit('v1');
      await pumpEventQueue();
      expect(errors, [UiKitActionError.timeout]);
      expect(short.state.views, isEmpty);
    });

    test('błąd serwera: okno zostaje, błąd failed', () async {
      await openModal('v1');
      final errors = <UiKitActionError>[];
      views.errors.listen(errors.add);
      final submit = views.submit('v1');
      api.interactionReplies.single.completeError(
        const RcApiException(
          'The view update was not delivered',
          statusCode: 409,
        ),
      );
      await submit;
      await pumpEventQueue();
      expect(errors, [UiKitActionError.failed]);
      expect(views.state.modals.single.id, 'v1');
    });
  });

  group('akcje', () {
    test('blockAction z kontenerem view; baner znika po akcji', () async {
      await openModal('v1');
      final refresh = (views.state.modals.single.view.blocks[3] as UiKitActions)
          .elements
          .single;
      final action = views.action('v1', refresh);
      expect(api.interactions.single.$2, {
        'type': 'blockAction',
        'actionId': 'refresh',
        'container': {'type': 'view', 'id': 'v1'},
        'payload': {'blockId': 'b-actions', 'value': 'r'},
        'triggerId': 'tr1',
      });
      api.interactionReplies.single.complete(null);
      await action;
      expect(views.state.modals, hasLength(1), reason: 'okno zostaje');

      views.apply(
        UiKitServerInteraction.fromJson({
          'type': 'banner.open',
          'triggerId': 't',
          'appId': 'app-1',
          'viewId': 'b1',
          'blocks': [
            {
              'type': 'actions',
              'blockId': 'bb',
              'elements': [
                {
                  'type': 'button',
                  'actionId': 'ok',
                  'text': {'type': 'plain_text', 'text': 'OK'},
                },
              ],
            },
          ],
        })!,
      );
      final ok = (views.state.banner!.view.blocks.single as UiKitActions)
          .elements
          .single;
      final pressed = views.action('b1', ok);
      api.interactionReplies.last.complete(null);
      await pressed;
      expect(views.state.banner, isNull);
    });

    test('on_character_entered: akcja po 700 ms bez zmian', () async {
      await openModal(
        'v1',
        extra: {
          'blocks': [
            {
              'type': 'input',
              'blockId': 'b-q',
              'label': {'type': 'plain_text', 'text': 'Szukaj'},
              'element': {
                'type': 'plain_text_input',
                'actionId': 'q',
                'dispatchActionConfig': ['on_character_entered'],
              },
            },
          ],
        },
      );
      final q =
          (views.state.modals.single.view.blocks.single as UiKitInput).element;
      unawaited(views.action('v1', q, value: 'a'));
      clock.advance(const Duration(milliseconds: 300));
      unawaited(views.action('v1', q, value: 'ab'));
      clock.advance(const Duration(milliseconds: 699));
      expect(api.interactions, isEmpty);
      clock.advance(const Duration(milliseconds: 1));
      expect((api.interactions.single.$2['payload']! as Json)['value'], 'ab');
    });

    test('actionButton: kontekst, wiadomość i tekst pola', () async {
      const button = AppActionButton(
        appId: 'app-1',
        actionId: 'summarize',
        context: AppActionContext.messageBoxAction,
        labelI18n: 'summarize',
      );
      unawaited(
        views.actionButton(button, rid: 'r1', threadId: 't1', text: 'szkic'),
      );
      expect(api.interactions.single.$2, {
        'type': 'actionButton',
        'actionId': 'summarize',
        'rid': 'r1',
        'tmid': 't1',
        'payload': {'context': 'messageBoxAction', 'message': 'szkic'},
        'triggerId': 'tr0',
      });
    });

    test('przycisk z menu konta: bez pokoju, jak w web', () {
      const button = AppActionButton(
        appId: 'app-1',
        actionId: 'profile',
        context: AppActionContext.userDropdownAction,
        labelI18n: 'profile',
      );
      unawaited(views.actionButton(button));
      expect(api.interactions.single.$2, {
        'type': 'actionButton',
        'actionId': 'profile',
        'payload': {'context': 'userDropdownAction'},
        'triggerId': 'tr0',
      });
    });
  });

  test('odpowiedź po zamknięciu konta nie rzuca', () async {
    const button = AppActionButton(
      appId: 'app-1',
      actionId: 'tasks',
      context: AppActionContext.roomAction,
      labelI18n: 'tasks',
    );
    final pending = views.actionButton(button, rid: 'r1');
    final trigger = api.interactions.single.$2['triggerId']! as String;
    final closing = views.close();
    api.interactionReplies.single.complete(
      _interaction('contextual_bar.open', trigger, view: _view('p1')),
    );
    await pending;
    await closing;
    expect(views.isClosed, isTrue);
  });
}
