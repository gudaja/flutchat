import 'package:flutchat/src/room/content/uikit_content.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import '../../helpers/command_fakes.dart';
import '../fakes.dart' show RoomTestAccount;
import 'harness.dart';

Map<String, Object?> _plain(String text) => {
  'type': 'plain_text',
  'text': text,
};

final _blocks = <Object?>[
  {
    'type': 'section',
    'blockId': 's1',
    'appId': 'app-1',
    'text': {'type': 'mrkdwn', 'text': '*Ankieta* z _blokami_'},
    'accessory': {
      'type': 'button',
      'actionId': 'vote',
      'text': _plain('Głosuj'),
      'value': 'v1',
    },
  },
  {'type': 'divider'},
  {
    'type': 'context',
    'elements': [_plain('kontekst bloku')],
  },
  {
    'type': 'actions',
    'blockId': 'a1',
    'appId': 'app-1',
    'elements': [
      {
        'type': 'button',
        'actionId': 'del',
        'style': 'danger',
        'text': _plain('Usuń'),
        'confirm': {
          'title': _plain('Na pewno?'),
          'text': _plain('Tej operacji nie cofniesz'),
          'confirm': _plain('Tak'),
          'deny': _plain('Nie'),
          'style': 'danger',
        },
      },
      {
        'type': 'button',
        'actionId': 'site',
        'text': _plain('Strona'),
        'url': 'https://example.com/a',
      },
      {
        'type': 'static_select',
        'actionId': 'pick',
        'placeholder': _plain('Wybierz opcję'),
        'options': [
          {'text': _plain('Jeden'), 'value': '1'},
          {'text': _plain('Dwa'), 'value': '2'},
        ],
      },
    ],
  },
];

void main() {
  late FakeUiKitApi api;
  late ContentHarness h;

  setUp(() {
    api = FakeUiKitApi();
    h = ContentHarness(uiKit: api);
  });
  tearDown(() => h.close());

  Message withBlocks({DateTime? updatedAt, List<Object?>? blocks}) =>
      message(text: 'Bloki')
          .copyWith(blocks: blocks ?? _blocks, updatedAt: updatedAt);

  Future<void> finish(WidgetTester tester) async {
    // Identyfikatory wyzwalaczy wygasają po 5 s.
    await tester.pump(const Duration(seconds: 6));
  }

  testWidgets('bloki zamiast treści: sekcja, linia, kontekst i akcje', (
    tester,
  ) async {
    await h.pump(tester, withBlocks());
    expect(find.text('Bloki'), findsNothing, reason: 'tekst tylko bez bloków');
    expect(allText(tester), contains('Ankieta z blokami'));
    expect(find.byType(RcDivider), findsOneWidget);
    expect(find.text('kontekst bloku'), findsOneWidget);
    expect(find.text('Głosuj'), findsOneWidget);
    expect(find.text('Wybierz opcję'), findsOneWidget);
    // Bloki wiadomości mają szerokość bloku wiadomości jak w web (NAP-31).
    final blocks = find.byType(RcUiKitBlocks);
    expect(tester.widget<RcUiKitBlocks>(blocks).message, isTrue);
    expect(
      // Linia zajmuje całą szerokość bloków.
      tester.getSize(find.byType(RcDivider)).width,
      lessThanOrEqualTo(RcMetrics.of(tester.element(blocks)).linkPreviewWidth),
    );
  });

  testWidgets('przycisk: akcja do aplikacji, w trakcie nieaktywny', (
    tester,
  ) async {
    await h.pump(tester, withBlocks());
    await tester.tap(find.text('Głosuj'));
    await tester.pump();
    final (action, triggerId) = api.actions.single;
    expect(action.actionId, 'vote');
    expect(action.value, 'v1');
    expect(action.messageId, 'm1');
    expect(triggerId, isNotEmpty);
    final button = find.ancestor(
      of: find.text('Głosuj'),
      matching: find.byType(RcButton),
    );
    expect(tester.widget<RcButton>(button).onPressed, isNull);

    api.replies.single.complete(null);
    await tester.pump();
    await tester.pump();
    expect(tester.widget<RcButton>(button).onPressed, isNotNull);
    await finish(tester);
  });

  testWidgets('wiadomość z archiwum (usunięta z serwera albo z opuszczonego '
      'pokoju): bloki widać, akcje nieaktywne i nic nie idzie do aplikacji', (
    tester,
  ) async {
    await h.pump(
      tester,
      withBlocks().copyWith(archivedAt: DateTime.utc(2026, 12, 20)),
    );
    expect(find.text('Głosuj'), findsOneWidget);
    final button = find.ancestor(
      of: find.text('Głosuj'),
      matching: find.byType(RcButton),
    );
    expect(tester.widget<RcButton>(button).onPressed, isNull);
    await tester.tap(find.text('Głosuj'), warnIfMissed: false);
    await tester.pump();
    expect(api.actions, isEmpty);
  });

  testWidgets('błąd aplikacji: komunikat', (tester) async {
    await h.pump(tester, withBlocks());
    await tester.tap(find.text('Głosuj'));
    await tester.pump();
    api.replies.single.completeError(const RcApiException('x'));
    await tester.pump();
    await tester.pump();
    expect(find.text('Coś poszło nie tak'), findsOneWidget);
    await finish(tester);
  });

  testWidgets('potwierdzenie: Nie nic nie wysyła, Tak wysyła; klawiatura', (
    tester,
  ) async {
    await h.pump(tester, withBlocks());
    await tester.tap(find.text('Usuń'));
    await tester.pumpAndSettle();
    expect(find.text('Na pewno?'), findsOneWidget);
    expect(find.text('Tej operacji nie cofniesz'), findsOneWidget);
    // Fokus na „Nie”: Enter anuluje.
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.text('Na pewno?'), findsNothing);
    expect(api.actions, isEmpty);

    await tester.tap(find.text('Usuń'));
    await tester.pumpAndSettle();
    final yes = find.ancestor(
      of: find.text('Tak'),
      matching: find.byType(RcButton),
    );
    expect(tester.widget<RcButton>(yes).variant, RcButtonVariant.danger);
    await tester.tap(yes);
    await tester.pumpAndSettle();
    expect(api.actions.single.$1.actionId, 'del');
    api.replies.single.complete(null);
    await finish(tester);
  });

  testWidgets('przycisk z adresem otwiera link; lista wysyła wybór', (
    tester,
  ) async {
    await h.pump(tester, withBlocks());
    await tester.tap(find.text('Strona'));
    await tester.pumpAndSettle();
    expect(h.calls, contains('link https://example.com/a'));
    // Przycisk z adresem też zgłasza akcję aplikacji (jak web).
    expect(api.actions.single.$1.actionId, 'site');
    api.replies.single.complete(null);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Wybierz opcję'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dwa').last);
    await tester.pumpAndSettle();
    expect(api.actions.last.$1.actionId, 'pick');
    expect(api.actions.last.$1.value, '2');
    api.replies.last.complete(null);
    await finish(tester);
  });

  testWidgets('nowe bloki po zmianie wiadomości', (tester) async {
    await h.pump(tester, withBlocks());
    await h.pump(
      tester,
      withBlocks(
        updatedAt: DateTime.utc(2025, 2),
        blocks: [
          {'type': 'section', 'text': _plain('Głosowanie zakończone')},
        ],
      ),
    );
    expect(find.text('Głosowanie zakończone'), findsOneWidget);
    expect(find.text('Głosuj'), findsNothing);
  });

  testWidgets('wybór z nowej wersji wiadomości zamiast starego', (
    tester,
  ) async {
    List<Object?> select(String initial) => [
      {
        'type': 'actions',
        'appId': 'app-1',
        'elements': [
          {
            'type': 'static_select',
            'actionId': 'pick',
            'initialOption': {'text': _plain(initial), 'value': initial},
            'options': [
              {'text': _plain('Jeden'), 'value': 'Jeden'},
              {'text': _plain('Dwa'), 'value': 'Dwa'},
            ],
          },
        ],
      },
    ];
    await h.pump(tester, withBlocks(blocks: select('Jeden')));
    expect(find.text('Jeden'), findsOneWidget);
    // Aplikacja zmienia wybór w wiadomości (np. po głosie innej osoby).
    await h.pump(
      tester,
      withBlocks(updatedAt: DateTime.utc(2025, 2), blocks: select('Dwa')),
    );
    expect(find.text('Dwa'), findsOneWidget);
    expect(find.text('Jeden'), findsNothing);
  });

  testWidgets('skala 2 i szerokość 320: bez przepełnień', (tester) async {
    await h.pump(tester, withBlocks(), width: 320, textScale: 2);
    expect(tester.takeException(), isNull);
  });

  group('stare przyciski załącznika', () {
    Attachment actions() => const Attachment(
      text: 'nieużywany tekst',
      actions: [
        {
          'type': 'button',
          'text': 'Wyślij',
          'msg': '/topic x',
          'msg_in_chat_window': true,
        },
        {
          'type': 'button',
          'text': 'Wpisz',
          'msg': 'odpowiedź',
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
        {'type': 'button', 'text': 'Strona', 'url': 'https://example.com/b'},
      ],
    );

    testWidgets('wysyłka z pominięciem komend; pole, cytat i link', (
      tester,
    ) async {
      final data = RoomTestAccount();
      h = ContentHarness(data: data);
      await h.pump(tester, message(attachments: [actions()]));
      expect(hasUiKitBlocks(message()), isFalse);

      await tester.tap(find.text('Wyślij'));
      await tester.pumpAndSettle();
      // Tekst idzie wprost do pokoju, także gdy wygląda jak komenda.
      expect(data.messages.calls, ['send r1 /topic x']);

      await tester.tap(find.text('Wpisz'));
      await tester.tap(find.text('Cytuj'));
      await tester.tap(find.text('Strona'));
      await tester.pumpAndSettle();
      expect(h.calls, [
        'do pola odpowiedź',
        'cytat m0',
        'link https://example.com/b',
      ]);
    });

    testWidgets('nieudana wysyłka: komunikat', (tester) async {
      final data = RoomTestAccount();
      data.messages.error = const RcNetworkException('offline');
      h = ContentHarness(data: data);
      await h.pump(tester, message(attachments: [actions()]));
      await tester.tap(find.text('Wyślij'));
      await tester.pumpAndSettle();
      expect(find.byType(SnackBar), findsOneWidget);
    });
  });
}
