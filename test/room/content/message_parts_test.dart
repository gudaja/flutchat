import 'dart:async';

import 'package:flutchat/l10n/generated/app_localizations.g.dart';
import 'package:flutchat/src/app/theme.dart';
import 'package:flutchat/src/media/server_image.dart';
import 'package:flutchat/src/room/content/message_parts.dart';
import 'package:flutchat/src/session/account.dart';
import 'package:flutchat/src/storage/settings_store.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import '../../helpers/fakes.dart';
import '../../helpers/media_fakes.dart';

Map<String, Object?> _t(String text) => {'type': 'PLAIN_TEXT', 'value': text};

/// „Cześć @bob, zajrzyj na #general i https://example.com :smile: :firma_logo:”.
final _message = Message(
  id: 'm1',
  rid: 'r1',
  text: 'Cześć @bob, zajrzyj na #general i https://example.com :smile: :firma_logo:',
  ts: DateTime.utc(2026, 12, 22, 10),
  author: const UserRef(id: 'uBob', username: 'bob'),
  mentions: const [UserRef(id: 'uBob', username: 'bob', name: 'Bob Kowal')],
  channels: const [ChannelRef(id: 'rGen', name: 'general')],
  md: [
    {
      'type': 'PARAGRAPH',
      'value': [
        _t('Cześć '),
        {'type': 'MENTION_USER', 'value': _t('bob')},
        _t(', zajrzyj na '),
        {'type': 'MENTION_CHANNEL', 'value': _t('general')},
        _t(' i '),
        {
          'type': 'LINK',
          'value': {
            'src': _t('https://example.com'),
            'label': [_t('https://example.com')],
          },
        },
        _t(' '),
        {'type': 'EMOJI', 'value': _t('smile'), 'shortCode': 'smile'},
        _t(' '),
        {'type': 'EMOJI', 'value': _t('firma_logo'), 'shortCode': 'firma_logo'},
      ],
    },
  ],
);

void main() {
  late FakeEmojiRepository emoji;
  late Account account;
  late List<String> calls;

  setUp(() {
    final api = MockRestApi();
    when(() => api.session).thenReturn(testSession());
    final realtime = MockRealtime();
    when(() => realtime.statusChanges).thenAnswer((_) => const Stream.empty());
    when(() => realtime.events).thenAnswer((_) => const Stream.empty());
    emoji = FakeEmojiRepository();
    final media = FakeMediaClient()
      ..serve(
        Uri.parse('https://chat.example.com/emoji-custom/firma_logo.gif'),
        FakeMedia(tinyPng),
      );
    account = testAccount(
      mediaClient: media,
      api: api,
      realtime: realtime,
      data: FakeAccountRepository(),
      emoji: emoji,
    );
    calls = [];
  });

  // Bez czekania: subskrypcje powstały w udawanym czasie testu widżetów.
  tearDown(() => unawaited(account.close()));

  late final actions = MessagePartsActions(
    onReaction: (id, code) => calls.add('reakcja $id $code'),
    onLink: (url, _) => calls.add('link $url'),
    onUserMention: (username) => calls.add('osoba $username'),
    onRoomMention: (room) => calls.add('pokój $room'),
  );

  Future<MessageParts> pump(
    WidgetTester tester, {
    double width = 600,
    double textScale = 1,
  }) async {
    tester.view
      ..physicalSize = Size(width, 600)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late MessageParts parts;
    await tester.pumpWidget(
      MaterialApp(
        theme: themesFor(
          AppThemeMode.light,
          platform: TargetPlatform.linux,
        ).theme,
        locale: const Locale('pl'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        home: MediaQuery.withClampedTextScaling(
          minScaleFactor: textScale,
          maxScaleFactor: textScale,
          child: Scaffold(
            body: Builder(
              builder: (context) {
                parts = buildMessageParts(
                  context,
                  _message,
                  account: account,
                  useRealName: false,
                  actions: actions,
                );
                return SingleChildScrollView(child: parts.body);
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return parts;
  }

  String text(WidgetTester tester) => tester
      .widgetList<RichText>(find.byType(RichText))
      .map((w) => w.text.toPlainText())
      .join();

  testWidgets('treść z md, emoji z katalogu konta; reszta części pusta', (
    tester,
  ) async {
    final parts = await pump(tester);

    expect(parts.attachments, isNull);
    expect(parts.linkPreview, isNull);
    expect(parts.reactions, isNull);
    expect(parts.thread, isNull);
    expect(find.byType(RcMessageBody), findsOneWidget);
    expect(text(tester), contains('Cześć'));
    expect(text(tester), contains('😄'));
    // Nieznane emoji zostaje tekstem autora.
    expect(text(tester), contains(':firma_logo:'));
  });

  testWidgets('własne emoji serwera pojawia się po zmianie listy', (
    tester,
  ) async {
    await pump(tester);
    expect(find.byType(Image), findsNothing);

    emoji.setCustom([
      const CustomEmoji(id: 'e1', name: 'firma_logo', extension: 'gif'),
    ]);
    await tester.pumpAndSettle();

    final image = tester.widget<Image>(find.byType(Image)).image;
    expect((image as ServerImage).url.path, '/emoji-custom/firma_logo.gif');
    expect(text(tester), isNot(contains(':firma_logo:')));
  });

  testWidgets('link i wzmianki trafiają do akcji', (tester) async {
    await pump(tester);

    for (final text in ['bob', 'general', 'https://example.com']) {
      await tester.tapOnText(find.textRange.ofSubstring(text));
      await tester.pumpAndSettle();
    }

    expect(calls, ['osoba bob', 'pokój rGen', 'link https://example.com']);
  });

  testWidgets('link z klawiatury: Tab i Enter', (tester) async {
    await pump(tester);
    final links = <String>[];
    for (var i = 0; i < 4 && links.isEmpty; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      links.addAll(calls);
    }
    // Pierwszy przystanek to wzmianka o osobie.
    expect(calls.first, 'osoba bob');
  });

  for (final scale in [1.5, 2.0]) {
    testWidgets('tekst ×$scale na 320 px bez przepełnienia', (tester) async {
      await pump(tester, width: 320, textScale: scale);
      expect(tester.takeException(), isNull);
    });
  }
}
