import 'package:rc_core/rc_core.dart';
import 'package:test/test.dart';

/// Widoki aplikacji i rozmowy wideo w kształcie z ui-kit i core-typings 9.1.2.
void main() {
  group('UiKitView', () {
    test('pola okna i domyślne wartości', () {
      final view = UiKitView.fromJson(const {
        'id': 'V1',
        'appId': 'app-1',
        'title': {'type': 'plain_text', 'text': 'Ankieta'},
        'submit': {
          'type': 'button',
          'actionId': 'send',
          'style': 'danger',
          'text': {'type': 'plain_text', 'text': 'Wyślij'},
        },
        'blocks': <Object?>[],
        'submit_disabled': true,
        'clearOnClose': true,
        'showIcon': true,
      });
      expect(view.appId, 'app-1');
      expect(view.submit!.style, UiKitButtonStyle.danger);
      expect(view.submit!.appId, 'app-1', reason: 'akcja idzie do aplikacji');
      expect(view.close, isNull);
      expect(view.submitDisabled, isTrue);
      expect(view.clearOnClose, isTrue);
      expect(view.showIcon, isTrue);
      expect(view.notifyOnClose, isTrue);
      expect(
        UiKitView.fromJson(const {'id': 'V2', 'notifyOnClose': false})
            .notifyOnClose,
        isFalse,
      );
    });

    test('merged: nowe pola na starych, appId zostaje', () {
      final view = UiKitView.fromJson(const {
        'id': 'V1',
        'title': {'type': 'plain_text', 'text': 'A'},
        'blocks': [
          {'type': 'divider'},
        ],
      }, appId: 'app-1');
      final next = view.merged({
        'title': {'type': 'plain_text', 'text': 'B'},
      });
      expect(next.title!.text, 'B');
      expect(next.blocks, hasLength(1));
      expect(next.appId, 'app-1');
    });

    test('dispatchActionConfig elementu', () {
      final input = UiKitBlock.fromJson({
        'type': 'input',
        'blockId': 'b',
        'label': {'type': 'plain_text', 'text': 'Q'},
        'element': {
          'type': 'plain_text_input',
          'actionId': 'q',
          'dispatchActionConfig': ['on_enter_pressed', 3],
        },
      });
      expect((input as UiKitInput).element.dispatchActionConfig, [
        'on_enter_pressed',
      ]);
    });
  });

  group('UiKitServerInteraction', () {
    test('banner.open: widok z pól odpowiedzi, bez type i triggerId', () {
      final banner = UiKitServerInteraction.fromJson({
        'type': 'banner.open',
        'triggerId': 'T1',
        'appId': 'app-1',
        'viewId': 'B1',
        'variant': 'danger',
        'title': {'type': 'plain_text', 'text': 'Uwaga'},
        'blocks': <Object?>[],
      })!;
      expect(banner.viewId, 'B1');
      expect(banner.view!.id, 'B1');
      expect(banner.view!.variant, 'danger');
      expect(banner.view!.json.containsKey('triggerId'), isFalse);
    });

    test('errors: lista obiektów albo jeden obiekt', () {
      UiKitServerInteraction parse(Object? errors) =>
          UiKitServerInteraction.fromJson({
            'type': 'errors',
            'triggerId': 'T1',
            'appId': 'app-1',
            'viewId': 'V1',
            'errors': errors,
          })!;
      expect(
        parse([
          {'a': 'Zły'},
          {'b': 'Pusty', 'c': 3},
        ]).errors,
        {'a': 'Zły', 'b': 'Pusty'},
      );
      expect(parse({'a': 'Zły'}).errors, {'a': 'Zły'});
      expect(parse(null).errors, isEmpty);
    });
  });

  group('VideoConference', () {
    test('stan z liczby, koniec z endedAt, dołączeni z loginem', () {
      final call = VideoConference.fromJson(const {
        '_id': 'C1',
        'rid': 'R1',
        'type': 'direct',
        'status': 4,
        'endedAt': '2026-12-01T10:00:00.000Z',
        'createdBy': {'_id': 'U1', 'username': 'ann'},
        'users': [
          {'_id': 'U1', 'username': 'ann'},
          {'_id': 'U2'},
        ],
      });
      expect(call.status, VideoConferenceStatus.declined);
      expect(call.ended, isTrue);
      expect(call.isDirect, isTrue);
      expect(call.joinedUsers.map((u) => u.id), ['U1']);
      expect(VideoConferenceStatus.fromJson(99), VideoConferenceStatus.started);
    });
  });
}
