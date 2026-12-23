import 'package:rc_core/rc_core.dart';
import 'package:rc_rest/rc_rest.dart';
import 'package:test/test.dart';

import 'support/fake_adapter.dart';
import 'support/fake_clock.dart';

const _me = 'tvz9qvyjeZygcYaNn';

final _session = Session(
  baseUrl: Uri.parse('https://firma.pl/chat'),
  userId: _me,
  authToken: 'TOKEN-abc123',
  me: const Me(id: _me, username: 'r-rest-u2'),
);

/// Komendy slash i UiKit (blok f6-markdown-komendy w [DioRestApi]).
void main() {
  late FakeAdapter adapter;
  late DioRestApi api;

  void serve(Handler handler) {
    adapter = FakeAdapter(handler);
    api = DioRestApi(
      _session,
      dio: fakeDio(adapter),
      rateLimit: RateLimitPolicy(clock: FakeRetryClock()),
    );
  }

  group('komendy', () {
    test('commands.list: strona, uprawnienia, appsLoaded', () async {
      serve(
        (_) => FakeResponse.json({
          'commands': [
            {
              'command': 'archive',
              'params': '#channel',
              'description': 'Archive',
              'permission': 'archive-room',
              'clientOnly': false,
              'providesPreview': false,
            },
            {'brak': 'nazwy'},
          ],
          'appsLoaded': true,
          'offset': 50,
          'count': 1,
          'total': 51,
          'success': true,
        }),
      );
      final page = await api.commands(offset: 50);
      final request = adapter.requests.single;
      expect(request.method, 'GET');
      expect(request.endpoint, 'commands.list');
      expect(request.uri.queryParameters, {'count': '50', 'offset': '50'});
      expect(page.commands.single.command, 'archive');
      expect(page.commands.single.permissions, ['archive-room']);
      expect(page.total, 51);
      expect(page.appsLoaded, isTrue);
    });

    test('commands.list przed załadowaniem aplikacji', () async {
      serve((_) => FakeResponse.json({'appsLoaded': false, 'success': true}));
      final page = await api.commands();
      expect(page.appsLoaded, isFalse);
      expect(page.commands, isEmpty);
    });

    test('commands.run: ciało z tmid i triggerId; błąd serwera', () async {
      serve((_) => FakeResponse.json({'success': true}));
      await api.runCommand(
        const SlashCommandCall(
          command: 'topic',
          params: ' nowy',
          roomId: 'R1',
          threadId: 'T1',
          triggerId: 'TR1',
        ),
      );
      final request = adapter.requests.single;
      expect(request.method, 'POST');
      expect(request.endpoint, 'commands.run');
      expect(request.json, {
        'command': 'topic',
        'params': ' nowy',
        'roomId': 'R1',
        'tmid': 'T1',
        'triggerId': 'TR1',
      });

      serve(
        (_) => FakeResponse.json({
          'success': false,
          'error': CommandErrorMessages.notFound,
        }, status: 400),
      );
      await expectLater(
        api.runCommand(
          const SlashCommandCall(command: 'nie-ma', params: '', roomId: 'R1'),
        ),
        throwsA(
          isA<RcApiException>().having(
            (e) => e.message,
            'message',
            contains(CommandErrorMessages.notFound),
          ),
        ),
      );
    });

    test('commands.preview: GET z parametrami i POST z pozycją', () async {
      serve(
        (request) => request.method == 'GET'
            ? FakeResponse.json({
                'preview': {
                  'i18nTitle': 'Giphy',
                  'items': [
                    {'id': 'g1', 'type': 'image', 'value': 'https://g/1.gif'},
                  ],
                },
                'success': true,
              })
            : FakeResponse.json({'success': true}),
      );
      final preview = await api.commandPreview('giphy', 'kot', 'R1');
      final get = adapter.requests.single;
      expect(get.endpoint, 'commands.preview');
      expect(get.uri.queryParameters, {
        'command': 'giphy',
        'params': 'kot',
        'roomId': 'R1',
      });
      expect(preview!.i18nTitle, 'Giphy');
      final item = preview.items.single;
      expect(item.type, CommandPreviewType.image);

      await api.runCommandPreview(
        const SlashCommandCall(
          command: 'giphy',
          params: 'kot',
          roomId: 'R1',
          triggerId: 'TR',
        ),
        item,
      );
      final post = adapter.requests.last;
      expect(post.method, 'POST');
      expect(post.json['previewItem'], {
        'id': 'g1',
        'type': 'image',
        'value': 'https://g/1.gif',
      });
      expect(post.json['triggerId'], 'TR');
    });

    test('commands.preview bez podglądu daje null', () async {
      serve((_) => FakeResponse.json({'success': true}));
      expect(await api.commandPreview('giphy', '', 'R1'), isNull);
    });
  });

  group('UiKit', () {
    const action = UiKitBlockAction(
      appId: 'app-1',
      actionId: 'go',
      blockId: 'b1',
      value: 'v',
      messageId: 'M1',
      roomId: 'R1',
    );

    test('ui.interaction: adres poza /api/v1, ciało i odpowiedź', () async {
      serve(
        (_) => FakeResponse.json({
          'type': 'modal.open',
          'triggerId': 'TR1',
          'appId': 'app-1',
          'view': {'id': 'V1', 'blocks': <Object?>[]},
        }),
      );
      final interaction = await api.sendBlockAction(action, triggerId: 'TR1');
      final request = adapter.requests.single;
      expect(request.method, 'POST');
      expect(request.uri.path, '/chat/api/apps/ui.interaction/app-1');
      expect(request.headers['X-Auth-Token'], 'TOKEN-abc123');
      expect(request.json, action.toJson('TR1'));
      expect(interaction!.type, UiKitInteractionType.modalOpen);
      expect(interaction.view!.id, 'V1');
    });

    test('pusta odpowiedź aplikacji daje null', () async {
      serve((_) => FakeResponse.json(<String, Object?>{}));
      expect(await api.sendBlockAction(action, triggerId: 'TR1'), isNull);
    });

    test('zły appId nie trafia do adresu', () async {
      serve((_) => FakeResponse.json(<String, Object?>{}));
      const evil = UiKitBlockAction(
        appId: '../v1/users.delete',
        actionId: 'go',
        messageId: 'M1',
        roomId: 'R1',
      );
      expect(
        () => api.sendBlockAction(evil, triggerId: 'TR1'),
        throwsArgumentError,
      );
      expect(adapter.requests, isEmpty);
    });
  });
}
