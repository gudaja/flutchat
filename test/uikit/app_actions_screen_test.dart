import 'package:flutchat/src/room/panels/room_panels.dart';
import 'package:flutchat/src/rooms/room_menu.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import '../helpers/command_fakes.dart';
import '../helpers/fakes.dart';
import '../login/entry_harness.dart' show testApp;
import '../room/fakes.dart';
import '../room/room_page_harness.dart';

/// Klient REST serwera z aplikacjami: przyciski [buttons], słowniki i dostawca rozmów
/// ([capabilities] null: brak dostawcy, jak na serwerze testowym).
class _AppsApi extends MockRestApi implements RcAppsApi, RcVideoConferenceApi {
  List<AppActionButton> buttons = const [];
  VideoConferenceCapabilities? capabilities;

  @override
  Future<List<AppActionButton>> appActionButtons() async => buttons;

  @override
  Future<AppTranslations> appTranslations() async => {
    'app-1': {
      'pl': {'summarize': 'Podsumuj', 'todo': 'Dodaj zadanie'},
    },
  };

  @override
  Future<Map<String, String>> roleIdsByName() async => const {};

  @override
  Future<VideoConferenceCapabilities> videoConferenceCapabilities() async =>
      capabilities ??
      (throw const RcApiException(
        'no-videoconf-provider-app',
        statusCode: 400,
      ));

  @override
  Future<VideoConferenceStart> startVideoConference(
    String roomId, {
    String? title,
  }) => throw UnimplementedError();

  @override
  Future<Uri> joinVideoConference(String callId, {bool? mic, bool? cam}) =>
      throw UnimplementedError();

  @override
  Future<void> cancelVideoConference(String callId) async {}

  @override
  Future<VideoConference> videoConferenceInfo(String callId) =>
      throw UnimplementedError();
}

AppActionButton _button(String id, AppActionContext context) => AppActionButton(
  appId: 'app-1',
  actionId: id,
  context: context,
  labelI18n: id,
);

void main() {
  late RoomPageDeps deps;
  late _AppsApi api;
  late FakeUiKitApi uiKit;

  Future<void> pump(
    WidgetTester tester, {
    List<AppActionButton> buttons = const [],
    bool provider = false,
  }) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(1100, 700);
    addTearDown(tester.view.reset);
    api = _AppsApi()
      ..buttons = buttons
      ..capabilities = provider ? const VideoConferenceCapabilities() : null;
    deps =
        RoomPageDeps(
            restApi: api,
            messages: conversation(3),
            session: Session(
              baseUrl: testServerUrl,
              userId: meId,
              authToken: 'tajny-token',
              me: const Me(id: meId, username: 'anna', roles: ['user']),
            ),
          )
          ..permissions = {
            'call-management': {'user'},
          };
    uiKit = FakeUiKitApi();
    deps.uiKit = uiKit;
    await deps.start();
    await tester.pumpWidget(roomApp(deps, panels: roomPanels));
    await tester.pumpAndSettle();
  }

  final header = find.byType(RcRoomHeader);
  Finder action(String label) =>
      find.descendant(of: header, matching: find.bySemanticsLabel(label));

  testWidgets('serwer bez aplikacji i dostawcy: nagłówek, menu i pole jak '
      'dotąd', (tester) async {
    await pump(tester);
    expect(action('Rozmowa wideo'), findsNothing);
    await tester.tap(action('Opcje'));
    await tester.pumpAndSettle();
    expect(find.text('Aplikacje'), findsNothing);
    expect(find.bySemanticsLabel('Aplikacje'), findsNothing);
  });

  testWidgets('dostawca rozmów: przycisk w nagłówku otwiera rozpoczęcie', (
    tester,
  ) async {
    await pump(tester, provider: true);
    expect(action('Rozmowa wideo'), findsOneWidget);
    await tester.tap(action('Rozmowa wideo'));
    await tester.pumpAndSettle();
    expect(deps.account.videoConf!.state.startRid, 'r1');
  });

  testWidgets('przycisk aplikacji w menu „więcej”: etykieta ze słownika, '
      'actionButton z pokojem', (tester) async {
    await pump(
      tester,
      buttons: [_button('summarize', AppActionContext.roomAction)],
    );
    await tester.tap(action('Opcje'));
    await tester.pumpAndSettle();
    expect(find.text('Aplikacje'), findsOneWidget);
    await tester.tap(find.text('Podsumuj'));
    await tester.pumpAndSettle();
    expect(uiKit.interactions.single.$2, {
      'type': 'actionButton',
      'actionId': 'summarize',
      'rid': 'r1',
      'payload': {'context': 'roomAction'},
      'triggerId': uiKit.interactions.single.$2['triggerId'],
    });
    uiKit.interactionReplies.single.complete(null);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('otwarte menu „więcej” zmienia przyciski aplikacji od razu po '
      'zmianie uprawnienia na serwerze', (tester) async {
    await pump(
      tester,
      buttons: [
        const AppActionButton(
          appId: 'app-1',
          actionId: 'summarize',
          context: AppActionContext.roomAction,
          labelI18n: 'summarize',
          hasOnePermission: ['f17-perm'],
        ),
      ],
    );
    await tester.tap(action('Opcje'));
    await tester.pumpAndSettle();
    expect(find.text('Podsumuj'), findsNothing);

    deps.realtime.emit(const PermissionChanged('f17-perm', {'user'}));
    await tester.pumpAndSettle();
    expect(find.text('Podsumuj'), findsOneWidget);

    deps.realtime.emit(const PermissionChanged('f17-perm', null));
    await tester.pumpAndSettle();
    expect(find.text('Podsumuj'), findsNothing);
    // Reszta menu zostaje otwarta.
    expect(find.byType(RcMenuPanel<Object>), findsOneWidget);
  });

  testWidgets('przycisk aplikacji w menu wiadomości i w polu pisania', (
    tester,
  ) async {
    await pump(
      tester,
      buttons: [
        _button('summarize', AppActionContext.messageAction),
        _button('todo', AppActionContext.messageBoxAction),
      ],
    );
    final tile = find.ancestor(
      of: find.text('Wiadomość 1'),
      matching: find.byType(RcMessageTile),
    );
    final gesture = await tester.startGesture(
      tester.getCenter(tile),
      kind: PointerDeviceKind.mouse,
      buttons: kSecondaryMouseButton,
    );
    await gesture.up();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Podsumuj'));
    await tester.pumpAndSettle();
    final message = uiKit.interactions.single.$2;
    expect(message['mid'], isNotNull);
    expect(message['payload'], {'context': 'messageAction'});

    await tester.enterText(find.byType(EditableText).last, 'szkic');
    await tester.tap(find.bySemanticsLabel('Aplikacje'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dodaj zadanie'));
    await tester.pumpAndSettle();
    expect(uiKit.interactions.last.$2['payload'], {
      'context': 'messageBoxAction',
      'message': 'szkic',
    });
    for (final reply in uiKit.interactionReplies) {
      reply.complete(null);
    }
    await tester.pump(const Duration(seconds: 5));
  });

  group('menu pokoju na liście (NAP-32)', () {
    Future<void> openMenu(WidgetTester tester, RoomEntry entry) async {
      await tester.pumpWidget(
        testApp(
          Builder(
            builder: (context) => Center(
              child: TextButton(
                onPressed: () => showRoomMenu(
                  context,
                  account: deps.account,
                  entry: entry,
                  title: entry.subscription.name,
                  anchor: const Rect.fromLTWH(10, 10, 0, 0),
                  open: false,
                  closeRoom: () {},
                  settings: const ServerSettings({}),
                ),
                child: const Text('menu'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('menu'));
      await tester.pumpAndSettle();
    }

    testWidgets('przycisk roomSideBarAction w sekcji „Aplikacje”, wybór '
        'wysyła actionButton z tym pokojem', (tester) async {
      await pump(
        tester,
        buttons: [
          _button('summarize', AppActionContext.roomSideBarAction),
          _button('todo', AppActionContext.roomAction),
        ],
      );
      await openMenu(tester, testRoom('r7', 'inny'));
      expect(find.text('Ukryj'), findsOneWidget);
      expect(find.text('Aplikacje'), findsOneWidget);
      expect(find.text('Podsumuj'), findsOneWidget);
      // Przycisk nagłówka pokoju nie trafia do menu na liście.
      expect(find.text('Dodaj zadanie'), findsNothing);
      await tester.tap(find.text('Podsumuj'));
      await tester.pumpAndSettle();
      final message = uiKit.interactions.single.$2;
      expect(message['rid'], 'r7');
      expect(message['actionId'], 'summarize');
      expect(message['payload'], {'context': 'roomSideBarAction'});
      uiKit.interactionReplies.single.complete(null);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('otwarte menu dostaje uprawnienia, które przyszły po '
        'otwarciu', (tester) async {
      await pump(tester);
      await openMenu(tester, testRoom('r7', 'inny'));
      expect(find.text('Ukryj'), findsOneWidget);
      expect(find.text('Opuść pokój'), findsNothing);
      deps.realtime.emit(const PermissionChanged('leave-c', {'user'}));
      await tester.pumpAndSettle();
      expect(find.text('Opuść pokój'), findsOneWidget);
    });

    testWidgets('warunki przycisku sprawdzane dla pokoju z listy', (
      tester,
    ) async {
      await pump(
        tester,
        buttons: [
          const AppActionButton(
            appId: 'app-1',
            actionId: 'summarize',
            context: AppActionContext.roomSideBarAction,
            labelI18n: 'summarize',
            roomTypes: ['direct'],
          ),
        ],
      );
      await openMenu(tester, testRoom('r7', 'inny'));
      expect(find.text('Podsumuj'), findsNothing);
      await tester.tapAt(const Offset(1, 1));
      await tester.pumpAndSettle();
      await openMenu(tester, testRoom('r8', 'ewa', type: RoomType.direct));
      expect(find.text('Podsumuj'), findsOneWidget);
    });
  });
}
