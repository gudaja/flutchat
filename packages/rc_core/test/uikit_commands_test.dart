import 'package:rc_core/rc_core.dart';
import 'package:test/test.dart';

void main() {
  group('SlashCommand.fromJson', () {
    test('uprawnienie jako napis i jako lista (commands.list 9.1.2)', () {
      final one = SlashCommand.fromJson(const {
        'command': 'archive',
        'params': '#channel',
        'description': 'Archive',
        'permission': 'archive-room',
        'clientOnly': false,
        'providesPreview': false,
      });
      expect(one.permissions, ['archive-room']);
      final many = SlashCommand.fromJson(const {
        'command': 'kick',
        'permission': ['remove-user', 'kick-user'],
        'providesPreview': true,
        'appId': 'giphy-app',
      });
      expect(many.permissions, ['remove-user', 'kick-user']);
      expect(many.providesPreview, isTrue);
      expect(many.appId, 'giphy-app');
      expect(many.params, '');
    });

    test('SlashCommandCall: tmid i triggerId tylko gdy są', () {
      const call = SlashCommandCall(command: 'topic', params: 'x', roomId: 'r');
      expect(call.toJson(), {'command': 'topic', 'params': 'x', 'roomId': 'r'});
      const inThread = SlashCommandCall(
        command: 'topic',
        params: 'x',
        roomId: 'r',
        threadId: 't',
        triggerId: 'tr',
      );
      expect(inThread.toJson(), containsPair('tmid', 't'));
      expect(inThread.toJson(), containsPair('triggerId', 'tr'));
    });
  });

  group('bloki UiKit', () {
    test('blok rozmowy wideo jak w wiadomości VideoConfService', () {
      final blocks = parseUiKitBlocks([
        {
          'type': 'video_conf',
          'blockId': 'call1',
          'callId': 'call1',
          'appId': 'videoconf-core',
        },
      ]);
      expect(blocks, [
        const UiKitVideoConference(
          callId: 'call1',
          blockId: 'call1',
          appId: 'videoconf-core',
        ),
      ]);
    });

    test('time_picker, linear_scale i callout jak w ui-kit 3.0 (NAP-31)', () {
      final blocks = parseUiKitBlocks([
        {
          'type': 'actions',
          'appId': 'app-1',
          'blockId': 'b1',
          'elements': [
            {
              'type': 'time_picker',
              'actionId': 'godzina',
              'initialTime': '09:30',
              'timezone': 'Europe/Warsaw',
              'placeholder': {'type': 'plain_text', 'text': 'Kiedy?'},
            },
            {'type': 'timepicker', 'actionId': 'stara'},
            {
              'type': 'linear_scale',
              'actionId': 'ocena',
              'minValue': 1,
              'maxValue': 5,
              'initialValue': 3,
              'preLabel': {'type': 'plain_text', 'text': 'źle'},
              'postLabel': {'type': 'plain_text', 'text': 'dobrze'},
            },
            {'type': 'linear_scale', 'actionId': 'domyślna'},
          ],
        },
        {
          'type': 'callout',
          'appId': 'app-1',
          'blockId': 'c1',
          'variant': 'warning',
          'title': {'type': 'plain_text', 'text': 'Uwaga'},
          'text': {'type': 'mrkdwn', 'text': '*Pilne*'},
          'accessory': {
            'type': 'button',
            'actionId': 'ok',
            'text': {'type': 'plain_text', 'text': 'OK'},
          },
        },
        {
          'type': 'callout',
          'text': {'type': 'plain_text', 'text': 'bez wariantu'},
        },
        {'type': 'callout'},
      ]);
      final elements = (blocks[0] as UiKitActions).elements;
      final time = elements[0] as UiKitTimePicker;
      expect(
        (time.initialTime, time.timezone, time.placeholder?.text, time.appId),
        ('09:30', 'Europe/Warsaw', 'Kiedy?', 'app-1'),
      );
      expect(elements[1], isA<UiKitTimePicker>());
      final scale = elements[2] as UiKitLinearScale;
      expect(scale.values, [1, 2, 3, 4, 5]);
      expect(
        (scale.initialValue, scale.preLabel?.text, scale.postLabel?.text),
        (3, 'źle', 'dobrze'),
      );
      expect((elements[3] as UiKitLinearScale).values, [
        for (var i = 0; i <= 10; i++) i,
      ]);
      final callout = blocks[1] as UiKitCallout;
      expect(callout.variant, UiKitCalloutVariant.warning);
      expect(callout.title?.text, 'Uwaga');
      expect(callout.text, isA<UiKitMarkdown>());
      expect((callout.accessory! as UiKitButton).appId, 'app-1');
      expect((blocks[2] as UiKitCallout).variant, UiKitCalloutVariant.neutral);
      expect(blocks[3], isA<UiKitUnknownBlock>());
    });

    test('skala: najwyżej 100 przycisków i co najmniej jeden', () {
      expect(
        const UiKitLinearScale(maxValue: 1000).values,
        hasLength(UiKitLinearScale.maxButtons),
      );
      expect(const UiKitLinearScale(minValue: 5, maxValue: 1).values, [5]);
    });

    test('conditional: bloki dla silnika rocket.chat, inne znikają', () {
      Map<String, Object?> divider(String id) => {
        'type': 'divider',
        'blockId': id,
      };
      final blocks = parseUiKitBlocks([
        divider('a'),
        {
          'type': 'conditional',
          'when': {
            'engine': ['rocket.chat'],
          },
          'render': [divider('rc'), divider('rc2')],
        },
        {
          'type': 'conditional',
          'when': {
            'engine': ['livechat'],
          },
          'render': [divider('livechat')],
        },
        {
          'type': 'conditional',
          'render': [divider('zawsze')],
        },
      ]);
      expect([for (final b in blocks) b.blockId], ['a', 'rc', 'rc2', 'zawsze']);
    });

    test('section z mrkdwn, polami i przyciskiem; akcje dziedziczą appId', () {
      final blocks = parseUiKitBlocks([
        {
          'type': 'section',
          'appId': 'app-1',
          'blockId': 'b1',
          'text': {'type': 'mrkdwn', 'text': '*hej*'},
          'fields': [
            {'type': 'plain_text', 'text': 'a', 'emoji': true},
          ],
          'accessory': {
            'type': 'button',
            'actionId': 'go',
            'text': {'type': 'plain_text', 'text': 'Idź'},
            'value': 'v',
            'style': 'primary',
          },
        },
        {'type': 'divider'},
        {
          'type': 'actions',
          'appId': 'app-1',
          'blockId': 'b2',
          'elements': [
            {
              'type': 'button',
              'actionId': 'link',
              'text': {'type': 'plain_text', 'text': 'Strona'},
              'url': 'https://example.com/x',
            },
            {
              'type': 'button',
              'actionId': 'evil',
              'text': {'type': 'plain_text', 'text': 'Zły'},
              'url': 'javascript:alert(1)',
            },
          ],
        },
      ]);
      expect(blocks, hasLength(3));
      final section = blocks[0] as UiKitSection;
      expect(section.text, isA<UiKitMarkdown>());
      expect(section.text!.text, '*hej*');
      expect(section.fields.single, isA<UiKitPlainText>());
      final button = section.accessory! as UiKitButton;
      expect(button.appId, 'app-1');
      expect(button.blockId, 'b1');
      expect(button.style, UiKitButtonStyle.primary);
      expect(button.isInteractive, isTrue);
      expect(blocks[1], isA<UiKitDivider>());
      final actions = blocks[2] as UiKitActions;
      final link = actions.elements[0] as UiKitButton;
      expect(link.url, Uri.parse('https://example.com/x'));
      expect((actions.elements[1] as UiKitButton).url, isNull);
    });

    test('nieznane i uszkodzone bloki nie przerywają odczytu', () {
      final blocks = parseUiKitBlocks([
        {'type': 'carousel', 'blockId': 'x'},
        {'type': 'section', 'text': 42},
        'nie obiekt',
        {
          'type': 'actions',
          'elements': [
            {'type': 'rating', 'actionId': 'r'},
          ],
        },
      ]);
      expect(blocks, hasLength(3));
      expect(blocks[0], isA<UiKitUnknownBlock>());
      expect((blocks[0] as UiKitUnknownBlock).type, 'carousel');
      final actions = blocks[2] as UiKitActions;
      expect(actions.elements.single, isA<UiKitUnknownElement>());
      expect(parseUiKitBlocks(null), isEmpty);
      expect(parseUiKitBlocks({'type': 'section'}), isEmpty);
    });

    test('isValidUiKitAppId i uiKitSafeUrl', () {
      expect(isValidUiKitAppId('a1b2-c_3'), isTrue);
      expect(isValidUiKitAppId('../users'), isFalse);
      expect(isValidUiKitAppId(''), isFalse);
      expect(isValidUiKitAppId(null), isFalse);
      expect(uiKitSafeUrl('http://a.b/c'), isNotNull);
      expect(uiKitSafeUrl('HTTPS://a.b'), isNotNull);
      expect(uiKitSafeUrl('javascript:alert(1)'), isNull);
      expect(uiKitSafeUrl('file:///etc/passwd'), isNull);
      expect(uiKitSafeUrl('/relative'), isNull);
    });
  });

  group('interakcje', () {
    test('blockAction: ciało jak ActionManager web', () {
      const action = UiKitBlockAction(
        appId: 'app-1',
        actionId: 'go',
        blockId: 'b1',
        value: 'v',
        messageId: 'm1',
        roomId: 'r1',
        threadId: 't1',
      );
      expect(action.toJson('tr1'), {
        'type': 'blockAction',
        'actionId': 'go',
        'payload': {'blockId': 'b1', 'value': 'v'},
        'container': {'type': 'message', 'id': 'm1'},
        'mid': 'm1',
        'rid': 'r1',
        'tmid': 't1',
        'triggerId': 'tr1',
      });
    });

    test('odpowiedzi: modal.open, banner.open, errors, nie-UiKit', () {
      final modal = UiKitServerInteraction.fromJson({
        'type': 'modal.open',
        'triggerId': 'tr',
        'appId': 'app-1',
        'view': {
          'id': 'v1',
          'title': {'type': 'plain_text', 'text': 'Tytuł'},
          'blocks': [
            {'type': 'divider'},
          ],
          'submit': {
            'type': 'button',
            'actionId': 'ok',
            'text': {'type': 'plain_text', 'text': 'OK'},
          },
        },
      })!;
      expect(modal.type, UiKitInteractionType.modalOpen);
      expect(modal.view!.id, 'v1');
      expect(modal.view!.appId, 'app-1');
      expect(modal.view!.submit!.appId, 'app-1');
      expect(modal.viewId, 'v1');

      final banner = UiKitServerInteraction.fromJson({
        'type': 'banner.open',
        'triggerId': 'tr',
        'appId': 'app-1',
        'viewId': 'b1',
        'blocks': [
          {'type': 'divider'},
        ],
      })!;
      expect(banner.view!.blocks, hasLength(1));
      expect(banner.viewId, 'b1');

      final errors = UiKitServerInteraction.fromJson({
        'type': 'errors',
        'triggerId': 'tr',
        'appId': 'app-1',
        'viewId': 'v1',
        'errors': [
          {'name': 'Za krótkie'},
        ],
      })!;
      expect(errors.errors, {'name': 'Za krótkie'});

      expect(UiKitServerInteraction.fromJson({'success': true}), isNull);
      expect(UiKitServerInteraction.fromJson(null), isNull);
      expect(
        UiKitServerInteraction.fromJson({'type': 'nowy.typ', 'triggerId': 't'})!
            .type,
        UiKitInteractionType.unknown,
      );
    });
  });

  group('stare akcje załączników', () {
    test('filtr jak web: button z napisem/obrazkiem i adresem albo msg', () {
      final actions = parseAttachmentActions([
        {'type': 'button', 'text': 'Strona', 'url': 'https://a.b'},
        {
          'type': 'button',
          'text': 'Wyślij',
          'msg': 'tak',
          'msg_in_chat_window': true,
        },
        {
          'type': 'button',
          'image_url': 'https://a.b/i.png',
          'msg': 'pole',
          'msg_in_chat_window': true,
          'msg_processing_type': 'respondWithMessage',
        },
        {
          'type': 'button',
          'text': 'Cytuj',
          'msg_in_chat_window': true,
          'msg_processing_type': 'respondWithQuotedMessage',
          'msgId': 'm1',
        },
        // Odrzucane:
        {'type': 'button', 'text': 'Zły', 'url': 'javascript:alert(1)'},
        {'type': 'button', 'text': 'Nic nie robi'},
        {'type': 'button', 'url': 'https://a.b'},
        {'type': 'select', 'text': 'x', 'url': 'https://a.b'},
        'tekst',
      ]);
      expect(actions, hasLength(4));
      expect(actions[0].url, Uri.parse('https://a.b'));
      expect(actions[1].processing, AttachmentActionProcessing.sendMessage);
      expect(actions[1].message, 'tak');
      expect(actions[2].imageUrl, Uri.parse('https://a.b/i.png'));
      expect(
        actions[2].processing,
        AttachmentActionProcessing.respondWithMessage,
      );
      expect(actions[3].messageId, 'm1');
      expect(parseAttachmentActions(null), isEmpty);
    });
  });
}
