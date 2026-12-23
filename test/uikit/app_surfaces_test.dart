import 'dart:async';

import 'package:flutchat/src/session/account.dart';
import 'package:flutchat/src/uikit/app_surfaces.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import '../helpers/command_fakes.dart';
import '../helpers/fakes.dart';
import '../login/entry_harness.dart';
import '../room/fakes.dart';

/// Klient REST z aplikacjami i rozmowami: [capabilities] null to serwer bez dostawcy.
class _Api extends Mock implements RcRestApi, RcAppsApi, RcVideoConferenceApi {
  _Api(this._session);

  final Session _session;
  VideoConferenceCapabilities? capabilities;

  @override
  Session get session => _session;

  @override
  Future<List<AppActionButton>> appActionButtons() async => const [];

  @override
  Future<AppTranslations> appTranslations() async => const {};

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
  }) async => const VideoConferenceStart(type: 'videoconference', callId: 'c');

  @override
  Future<Uri> joinVideoConference(
    String callId, {
    bool? mic,
    bool? cam,
  }) async => Uri.parse('https://meet.example/$callId');

  @override
  Future<void> cancelVideoConference(String callId) async {}

  @override
  Future<VideoConference> videoConferenceInfo(String callId) =>
      throw UnimplementedError();
}

class _Realtime extends Mock implements RcRealtime, RcVideoConferenceSignals {
  final events$ = StreamController<RealtimeEvent>.broadcast();
  final sent = <String>[];

  @override
  Stream<RealtimeEvent> get events => events$.stream;

  @override
  Stream<RealtimeStatus> get statusChanges =>
      Stream.value(RealtimeStatus.connected);

  @override
  Future<void> sendVideoConferenceSignal(
    String toUserId,
    String action, {
    required String callId,
    required String uid,
    required String rid,
  }) async => sent.add('$toUserId $action $callId');
}

/// Widok okna z polem tekstowym i przyciskami wysłania i anulowania.
Json _modalView({String id = 'v1'}) => {
  'id': id,
  'title': {'type': 'plain_text', 'text': 'Nowe zgłoszenie'},
  'submit': {
    'type': 'button',
    'actionId': 'send',
    'style': 'primary',
    'text': {'type': 'plain_text', 'text': 'Wyślij'},
  },
  'close': {
    'type': 'button',
    'actionId': 'cancel',
    'text': {'type': 'plain_text', 'text': 'Anuluj zgłoszenie'},
  },
  'blocks': [
    {
      'type': 'input',
      'blockId': 'b1',
      'label': {'type': 'plain_text', 'text': 'Tytuł'},
      'element': {'type': 'plain_text_input', 'actionId': 'title'},
    },
  ],
};

class _Harness {
  _Harness({bool provider = false}) {
    if (provider) api.capabilities = const VideoConferenceCapabilities();
    rooms.emit([
      roomEntry(
        rid: 'dm',
        type: RoomType.direct,
        uids: const ['uAbC123', 'u2'],
      ),
    ]);
  }

  final session = testSession();
  late final api = _Api(session);
  final realtime = _Realtime();
  final uiKit = FakeUiKitApi();
  final rooms = FakeRoomRepository();
  late final Account account = testAccount(
    api: api,
    realtime: realtime,
    data: FakeAccountRepository(rooms: rooms),
    uiKit: uiKit,
  );
  final field = FocusNode(debugLabel: 'pole');

  /// Odpowiedź aplikacji na działanie użytkownika (znany triggerId).
  void reply(String type, {Json? view, Json extra = const {}}) {
    final trigger = account.uiKitTriggers.create('app-1');
    account.uiKitTriggers.handle(
      UiKitServerInteraction.fromJson({
        'type': type,
        'triggerId': trigger,
        'appId': 'app-1',
        'view': ?view,
        ...extra,
      })!,
    );
  }

  Widget app() => testApp(
    Scaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppSurfaces(account: account, selectedRid: null),
          Expanded(
            child: Center(
              child: SizedBox(
                width: 200,
                child: TextField(focusNode: field, autofocus: true),
              ),
            ),
          ),
        ],
      ),
    ),
  );

  Future<void> close() async {
    await account.close();
    await realtime.events$.close();
    field.dispose();
  }
}

void main() {
  late _Harness h;

  Future<void> pumpApp(WidgetTester tester, {bool provider = false}) async {
    h = _Harness(provider: provider);
    addTearDown(h.close);
    await tester.pumpWidget(h.app());
    await tester.pumpAndSettle();
  }

  testWidgets('bez aplikacji i dostawcy nic nie widać i nic nie zajmuje '
      'miejsca', (tester) async {
    await pumpApp(tester);
    expect(tester.getSize(find.byType(AppSurfaces)).height, 0);
    expect(find.byType(RcUiKitBanner), findsNothing);
    expect(find.byType(RcVideoConfPopup), findsNothing);
    expect(h.account.videoConf!.state.available, isFalse);
  });

  group('okno aplikacji', () {
    testWidgets('otwarcie: tytuł, znak aplikacji; Esc wysyła viewClosed, a '
        'fokus wraca', (tester) async {
      await pumpApp(tester);
      expect(h.field.hasFocus, isTrue);
      h.reply('modal.open', view: _modalView());
      await tester.pumpAndSettle();
      expect(find.text('Nowe zgłoszenie'), findsOneWidget);
      expect(find.text('Od aplikacji'), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(find.text('Nowe zgłoszenie'), findsOneWidget, reason: 'czeka');
      final (appId, body) = h.uiKit.interactions.single;
      expect(appId, 'app-1');
      expect(body['type'], 'viewClosed');
      expect((body['payload']! as Json)['isCleared'], isTrue);
      h.uiKit.interactionReplies.single.complete(null);
      await tester.pumpAndSettle();
      expect(find.text('Nowe zgłoszenie'), findsNothing);
      expect(h.field.hasFocus, isTrue);
    });

    testWidgets('długa treść: tytuł i znak aplikacji stoją przy przewijaniu '
        '(NAP-31)', (tester) async {
      await pumpApp(tester);
      h.reply(
        'modal.open',
        view: {
          ..._modalView(),
          'blocks': [
            for (var i = 0; i < 40; i++)
              {
                'type': 'section',
                'text': {'type': 'plain_text', 'text': 'Wiersz $i'},
              },
          ],
        },
      );
      await tester.pumpAndSettle();
      final title = tester.getTopLeft(find.text('Nowe zgłoszenie'));
      final mark = tester.getTopLeft(find.text('Od aplikacji'));
      await tester.scrollUntilVisible(
        find.text('Wiersz 39'),
        200,
        scrollable: find
            .descendant(
              of: find.byType(RcModal),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(tester.getTopLeft(find.text('Nowe zgłoszenie')), title);
      expect(tester.getTopLeft(find.text('Od aplikacji')), mark);
      expect(find.text('Wiersz 0').hitTestable(), findsNothing);
    });

    testWidgets('wysłanie: wpisana wartość w stanie, błąd pola pod polem', (
      tester,
    ) async {
      await pumpApp(tester);
      h.reply('modal.open', view: _modalView());
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(EditableText).last, 'Awaria');
      await tester.tap(find.text('Wyślij'));
      await tester.pump();
      final body = h.uiKit.interactions.single.$2;
      expect(body['type'], 'viewSubmit');
      expect(((body['payload']! as Json)['view']! as Json)['state'], {
        'b1': {'title': 'Awaria'},
      });
      h.uiKit.interactionReplies.single.complete(
        UiKitServerInteraction.fromJson({
          'type': 'errors',
          'triggerId': body['triggerId'],
          'appId': 'app-1',
          'viewId': 'v1',
          'errors': [
            {'title': 'Tytuł jest za krótki'},
          ],
        }),
      );
      await tester.pumpAndSettle();
      expect(find.text('Tytuł jest za krótki'), findsOneWidget);
      expect(find.text('Nowe zgłoszenie'), findsOneWidget);

      // Poprawianie pola zdejmuje błąd, a fokus zostaje w polu (UIK-02).
      await tester.enterText(find.byType(EditableText).last, 'Awaria serwera');
      await tester.pump();
      expect(find.text('Tytuł jest za krótki'), findsNothing);
      final field = tester.widget<EditableText>(find.byType(EditableText).last);
      expect(field.focusNode.hasFocus, isTrue);
      expect(field.controller.text, 'Awaria serwera');
    });

    testWidgets('przycisk close: viewClosed bez isCleared; modal.close od '
        'aplikacji zamyka okno', (tester) async {
      await pumpApp(tester);
      h.reply('modal.open', view: _modalView());
      await tester.pumpAndSettle();
      await tester.tap(find.text('Anuluj zgłoszenie'));
      await tester.pump();
      expect(
        (h.uiKit.interactions.single.$2['payload']! as Json)['isCleared'],
        isFalse,
      );
      h.reply('modal.close', extra: {'viewId': 'v1'});
      await tester.pumpAndSettle();
      expect(find.text('Nowe zgłoszenie'), findsNothing);
      h.uiKit.interactionReplies.single.complete(null);
      await tester.pumpAndSettle();
    });

    testWidgets('odpowiedź z obcym triggerId niczego nie otwiera', (
      tester,
    ) async {
      await pumpApp(tester);
      h.account.uiKitTriggers.handle(
        UiKitServerInteraction.fromJson({
          'type': 'modal.open',
          'triggerId': 'nieznany',
          'appId': 'app-1',
          'view': _modalView(),
        })!,
      );
      h.realtime.events$.add(
        UiKitInteractionReceived(
          UiKitServerInteraction.fromJson({
            'type': 'modal.open',
            'triggerId': 'nieznany',
            'appId': 'app-1',
            'view': _modalView(),
          })!,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Nowe zgłoszenie'), findsNothing);
    });

    testWidgets('modal.open z id otwartego okna pokazuje nowe okno', (
      tester,
    ) async {
      await pumpApp(tester);
      h.reply('modal.open', view: _modalView());
      await tester.pumpAndSettle();
      // Aplikacja otwiera od nowa okno o tym samym id (np. drugi krok formularza).
      h.reply(
        'modal.open',
        view: {
          ..._modalView(),
          'title': {'type': 'plain_text', 'text': 'Krok drugi'},
        },
      );
      await tester.pumpAndSettle();
      expect(h.account.uiKitViews!.state.modals, hasLength(1));
      expect(find.text('Krok drugi'), findsOneWidget);
    });
  });

  group('baner aplikacji', () {
    testWidgets('pod paskiem, bez zabierania fokusu; zamknięcie wysyła '
        'viewClosed', (tester) async {
      await pumpApp(tester);
      h.reply(
        'banner.open',
        extra: {
          'viewId': 'b1',
          'variant': 'info',
          'title': {'type': 'plain_text', 'text': 'Przerwa techniczna'},
          'blocks': [
            {
              'type': 'section',
              'text': {'type': 'plain_text', 'text': 'Dziś o 22:00'},
            },
          ],
        },
      );
      await tester.pumpAndSettle();
      expect(find.text('Przerwa techniczna'), findsOneWidget);
      expect(find.text('Dziś o 22:00'), findsOneWidget);
      expect(h.field.hasFocus, isTrue);
      await tester.tap(find.bySemanticsLabel('Zamknij'));
      await tester.pump();
      expect(h.uiKit.interactions.single.$2['type'], 'viewClosed');
      h.uiKit.interactionReplies.single.complete(null);
      await tester.pumpAndSettle();
      expect(find.text('Przerwa techniczna'), findsNothing);
    });
  });

  group('rozmowy wideo', () {
    testWidgets('połączenie przychodzące: okienko bez zabierania fokusu, '
        'odebranie wysyła accepted', (tester) async {
      await pumpApp(tester, provider: true);
      h.realtime.events$.add(
        const VideoConferenceSignal(
          action: 'call',
          callId: 'c1',
          uid: 'u2',
          rid: 'dm',
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Połączenie przychodzące od'), findsOneWidget);
      expect(h.field.hasFocus, isTrue);
      expect(
        find.bySemanticsLabel('Połączenie przychodzące od dm'),
        findsOneWidget,
      );
      await tester.tap(find.text('Odbierz'));
      await tester.pump();
      expect(h.realtime.sent, ['u2 accepted c1']);
      expect(find.text('Połączenie przychodzące od'), findsNothing);
      // Bez potwierdzenia dzwoniącego odebranie wygasa.
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
    });

    testWidgets('rozpoczęcie: okienko z fokusem na „Zadzwoń”, Esc chowa', (
      tester,
    ) async {
      await pumpApp(tester, provider: true);
      await h.account.videoConf!.requestStart('dm');
      await tester.pumpAndSettle();
      expect(find.text('Rozpocznij rozmowę'), findsOneWidget);
      final start = find.ancestor(
        of: find.text('Zadzwoń'),
        matching: find.byType(RcButton),
      );
      expect(
        Focus.of(tester.element(find.text('Zadzwoń'))).hasFocus,
        isTrue,
        reason: 'okienko otwarte przyciskiem dostaje fokus',
      );
      expect(start, findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text('Rozpocznij rozmowę'), findsNothing);
    });
  });

  group('skala tekstu i wąskie okno', () {
    for (final scale in [1.5, 2.0]) {
      testWidgets('skala $scale, szerokość 320: okno, baner i okienko bez '
          'przepełnień', (tester) async {
        setView(tester, const Size(320, 640), textScale: scale);
        await pumpApp(tester, provider: true);
        h
          ..reply(
            'banner.open',
            extra: {
              'viewId': 'b1',
              'title': {'type': 'plain_text', 'text': 'Komunikat aplikacji'},
              'blocks': <Object?>[],
            },
          )
          ..reply('modal.open', view: _modalView());
        h.realtime.events$.add(
          const VideoConferenceSignal(
            action: 'call',
            callId: 'c1',
            uid: 'u2',
            rid: 'dm',
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('Nowe zgłoszenie'), findsOneWidget);
        await tester.pump(const Duration(seconds: 10));
        await tester.pumpAndSettle();
      });
    }
  });
}
