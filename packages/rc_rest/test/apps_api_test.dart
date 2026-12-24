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

/// Okna, przyciski aplikacji i rozmowy wideo: kształty odpowiedzi z serwera 9.1.2.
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

  group('interakcje widoków', () {
    test('POST ui.interaction z ciałem i odpowiedzią modal.update', () async {
      serve(
        (_) => FakeResponse.json({
          'type': 'modal.update',
          'triggerId': 'TR1',
          'appId': 'app-1',
          'view': {'id': 'V1', 'blocks': <Object?>[]},
        }),
      );
      final body = {
        'type': 'viewSubmit',
        'viewId': 'V1',
        'triggerId': 'TR1',
        'payload': {
          'view': {'id': 'V1', 'state': <String, Object?>{}},
        },
      };
      final reply = await api.sendInteraction('app-1', body);
      final request = adapter.requests.single;
      expect(request.method, 'POST');
      expect(request.uri.path, '/chat/api/apps/ui.interaction/app-1');
      expect(request.json, body);
      expect(reply!.type, UiKitInteractionType.modalUpdate);
    });

    // Apps-Engine `viewErrorResponse` i `errorResponse` odpowiadają 200 z `success: false`;
    // to odpowiedź aplikacji (błędy pól albo „nic”), nie błąd żądania.
    test('200 z success:false i errors: błędy pól, nie wyjątek', () async {
      serve(
        (_) => FakeResponse.json({
          'success': false,
          'type': 'errors',
          'triggerId': 'TR2',
          'appId': 'app-1',
          'viewId': 'V1',
          'errors': {'name': 'Pole wymagane'},
        }),
      );
      final reply = await api.sendInteraction('app-1', {'type': 'viewSubmit'});
      expect(reply!.type, UiKitInteractionType.errors);
      expect(reply.errors, {'name': 'Pole wymagane'});
      final block = await api.sendBlockAction(
        const UiKitBlockAction(
          appId: 'app-1',
          actionId: 'a',
          messageId: 'M1',
          roomId: 'R1',
        ),
        triggerId: 'TR3',
      );
      expect(block!.type, UiKitInteractionType.errors);
    });

    test(
      '200 z samym success:false (errorResponse): brak odpowiedzi',
      () async {
        serve((_) => FakeResponse.json({'success': false}));
        expect(
          await api.sendInteraction('app-1', {'type': 'blockAction'}),
          isNull,
        );
      },
    );

    test(
      '409 (widok nie dotarł) to wyjątek; zły appId nie trafia do adresu',
      () async {
        serve(
          (_) => FakeResponse.json({
            'success': false,
            'error': 'The view update was not delivered',
          }, status: 409),
        );
        await expectLater(
          api.sendInteraction('app-1', {'type': 'viewSubmit'}),
          throwsA(isA<RcException>()),
        );
        expect(
          () => api.sendInteraction('../users.delete', const {}),
          throwsArgumentError,
        );
        expect(adapter.requests, hasLength(1));
      },
    );
  });

  group('przyciski aplikacji', () {
    test(
      'actionButtons: lista bez opakowania; pomija pozycje bez id',
      () async {
        serve(
          (_) => FakeResponse.json([
            {
              'appId': 'app-1',
              'actionId': 'summarize',
              'context': 'messageAction',
              'labelI18n': 'summarize_label',
              'variant': 'danger',
              'category': 'ai',
              'when': {
                'roomTypes': ['public_channel', 'direct'],
                'messageActionContext': ['message', 'threads'],
                'hasOnePermission': ['create-c'],
                'hasAllRoles': ['owner'],
              },
            },
            {'actionId': 'bez-aplikacji'},
          ]),
        );
        final buttons = await api.appActionButtons();
        expect(
          adapter.requests.single.uri.path,
          '/chat/api/apps/actionButtons',
        );
        final button = buttons.single;
        expect(button.id, 'app-1/summarize');
        expect(button.context, AppActionContext.messageAction);
        expect(button.danger, isTrue);
        expect(button.category, 'ai');
        expect(button.roomTypes, ['public_channel', 'direct']);
        expect(button.messageActionContexts, ['message', 'threads']);
        expect(button.hasOnePermission, ['create-c']);
        expect(button.hasAllRoles, ['owner']);
        expect(button.hasOneRole, isNull);
      },
    );

    test('serwer bez aplikacji: pusta lista i puste słowniki', () async {
      serve(
        (request) => request.uri.path.endsWith('actionButtons')
            ? FakeResponse.json(<Object?>[])
            : FakeResponse.json({'apps': <Object?>[], 'success': true}),
      );
      expect(await api.appActionButtons(), isEmpty);
      expect(await api.appTranslations(), isEmpty);
    });

    test('languages: słownik aplikacji po języku', () async {
      serve(
        (_) => FakeResponse.json({
          'apps': [
            {
              'id': 'app-1',
              'languages': {
                'en': {'summarize_label': 'Summarize'},
                'pl': {'summarize_label': 'Podsumuj', 'zly': 3},
              },
            },
          ],
          'success': true,
        }),
      );
      expect(await api.appTranslations(), {
        'app-1': {
          'en': {'summarize_label': 'Summarize'},
          'pl': {'summarize_label': 'Podsumuj'},
        },
      });
    });

    test('błąd HTTP przycisków to wyjątek', () async {
      serve((_) => FakeResponse.json({'success': false}, status: 404));
      await expectLater(api.appActionButtons(), throwsA(isA<RcException>()));
    });

    test('roles.list: id roli po nazwie', () async {
      serve(
        (_) => FakeResponse.json({
          'roles': [
            {'_id': 'admin', 'name': 'admin'},
            {'_id': 'x8Kq2', 'name': 'support'},
          ],
          'success': true,
        }),
      );
      expect(await api.roleIdsByName(), {'admin': 'admin', 'support': 'x8Kq2'});
    });
  });

  group('rozmowy wideo', () {
    List<String> paths() => [
      for (final request in adapter.requests) request.uri.pathSegments.last,
    ];

    test('serwer bez dostawcy: bez zapytania o capabilities', () async {
      serve((_) => FakeResponse.json({'data': <Object?>[], 'success': true}));
      expect(await api.videoConferenceCapabilities(), isNull);
      expect(paths(), ['video-conference.providers']);
    });

    test('capabilities dostawcy', () async {
      serve(
        (request) => FakeResponse.json(
          request.uri.path.endsWith('video-conference.providers')
              ? {
                  'data': [
                    {'key': 'jitsi', 'label': 'Jitsi'},
                  ],
                  'success': true,
                }
              : {
                  'providerName': 'jitsi',
                  'capabilities': {'mic': true},
                  'success': true,
                },
        ),
      );
      expect((await api.videoConferenceCapabilities())?.mic, isTrue);
      expect(paths(), [
        'video-conference.providers',
        'video-conference.capabilities',
      ]);
    });

    test('błąd listy dostawców nie ukrywa rozmów', () async {
      serve(
        (request) => request.uri.path.endsWith('video-conference.providers')
            ? FakeResponse.json({'success': false}, status: 404)
            : FakeResponse.json({
                'capabilities': {'cam': true},
                'success': true,
              }),
      );
      expect((await api.videoConferenceCapabilities())?.cam, isTrue);
    });

    test('dostawca nieskonfigurowany: 400 z capabilities', () async {
      serve(
        (_) => FakeResponse.json({
          'success': false,
          'error': 'no-videoconf-provider-app',
        }, status: 400),
      );
      await expectLater(
        api.videoConferenceCapabilities(),
        throwsA(isA<RcException>()),
      );
    });

    test('start, join, cancel i info', () async {
      serve((request) {
        final path = request.uri.path;
        if (path.endsWith('video-conference.start')) {
          return FakeResponse.json({
            'data': {
              'type': 'direct',
              'callId': 'C1',
              'calleeId': 'U2',
              'rid': 'R1',
              'providerName': 'jitsi',
            },
            'success': true,
          });
        }
        if (path.endsWith('video-conference.join')) {
          return FakeResponse.json({
            'url': 'https://meet.example/C1',
            'providerName': 'jitsi',
            'success': true,
          });
        }
        if (path.endsWith('video-conference.info')) {
          return FakeResponse.json({
            '_id': 'C1',
            'type': 'videoconference',
            'rid': 'R1',
            'status': 1,
            'createdBy': {'_id': 'U1', 'username': 'ann'},
            'users': [
              {'_id': 'U1', 'username': 'ann', 'name': 'Ann'},
              {'_id': 'U3', 'username': 'cid', 'joined': false},
            ],
            'providerName': 'jitsi',
            'capabilities': {'mic': true, 'cam': true},
            'success': true,
          });
        }
        return FakeResponse.json({'success': true});
      });
      final started = await api.startVideoConference('R1');
      expect(adapter.requests.last.json, {
        'roomId': 'R1',
        'allowRinging': true,
      });
      expect(started.isDirect, isTrue);
      expect(started.calleeId, 'U2');

      final url = await api.joinVideoConference('C1', mic: true, cam: false);
      expect(adapter.requests.last.json, {
        'callId': 'C1',
        'state': {'mic': true, 'cam': false},
      });
      expect(url.host, 'meet.example');

      await api.cancelVideoConference('C1');
      expect(adapter.requests.last.json, {'callId': 'C1'});

      final info = await api.videoConferenceInfo('C1');
      expect(adapter.requests.last.uri.queryParameters, {'callId': 'C1'});
      expect(info.status, VideoConferenceStatus.started);
      expect(info.ended, isFalse);
      expect(info.joinedUsers.map((u) => u.username), ['ann']);
      expect(info.capabilities.cam, isTrue);
    });
  });
}
