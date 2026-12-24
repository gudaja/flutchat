import 'package:flutchat/src/media/account_media.dart';
import 'package:flutchat/src/media/media_cache.dart';
import 'package:flutchat/src/media/server_image.dart';
import 'package:flutchat/src/room/content/code_highlight.dart';
import 'package:flutchat/src/room/content/content_env.dart';
import 'package:flutchat/src/room/content/image_attachment.dart';
import 'package:flutchat/src/room/content/message_parts.dart';
import 'package:flutchat/src/session/account.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import '../../emoji/emoji_names_fakes.dart';
import '../../helpers/fakes.dart';
import '../../helpers/media_fakes.dart';
import '../../helpers/room_admin_fakes.dart';
import '../../helpers/thread_fakes.dart';
import 'harness.dart';

Map<String, Object?> _t(String text) => {'type': 'PLAIN_TEXT', 'value': text};

Map<String, Object?> _code(String language, List<String> lines) => {
  'type': 'CODE',
  'language': language,
  'value': [
    for (final line in lines) {'type': 'CODE_LINE', 'value': _t(line)},
  ],
};

Map<String, Object?> _link(String url, String label) => {
  'type': 'PARAGRAPH',
  'value': [
    {
      'type': 'LINK',
      'value': {
        'src': _t(url),
        'label': [_t(label)],
      },
    },
  ],
};

/// Kolory wszystkich fragmentów tekstu w drzewie.
Set<Color> _spanColors(WidgetTester tester) {
  final colors = <Color>{};
  for (final text in tester.widgetList<RichText>(find.byType(RichText))) {
    text.text.visitChildren((span) {
      if (span.style?.color case final color?) colors.add(color);
      return true;
    });
  }
  return colors;
}

RcCodeColors _codeColors(WidgetTester tester) =>
    Theme.of(tester.element(find.byType(Scaffold))).extension<RcCodeColors>()!;

void main() {
  late ContentHarness h;

  setUp(() => h = ContentHarness());
  tearDown(() => h.close());

  group('kod', () {
    testWidgets('blok z językiem dostaje kolory motywu po wczytaniu gramatyk', (
      tester,
    ) async {
      await h.pump(tester, fixtureMessage('md-code-block'));

      expect(CodeHighlighting.isReady, isTrue);
      expect(_spanColors(tester), contains(_codeColors(tester).keyword));
      expect(allText(tester), contains("print('hi');"));
    });

    testWidgets('blok bez języka (none) zostaje zwykłym tekstem', (
      tester,
    ) async {
      await h.pump(tester, fixtureMessage('md-code-block-nolang'));

      final c = _codeColors(tester);
      expect(
        _spanColors(tester).intersection({c.keyword, c.string, c.title}),
        isEmpty,
      );
      expect(allText(tester), contains('plain code'));
    });

    testWidgets('za długi kod nie jest kolorowany', (tester) async {
      final line = 'void f() {}' * (maxHighlightedCode ~/ 10);
      await h.pump(
        tester,
        message(
          text: line,
          md: [
            _code('dart', [line]),
          ],
        ),
      );

      expect(_spanColors(tester), isNot(contains(_codeColors(tester).keyword)));
    });

    testWidgets('nieznany język i brak języka nie są kolorowane', (
      tester,
    ) async {
      // Gramatyki wczytuje pierwszy blok kodu z językiem.
      await h.pump(tester, fixtureMessage('md-code-block'));
      expect(CodeHighlighting.wants('dart'), isTrue);
      expect(CodeHighlighting.wants('JS'), isTrue);
      expect(CodeHighlighting.wants('none'), isFalse);
      expect(CodeHighlighting.wants(''), isFalse);
      expect(CodeHighlighting.wants('nie-ma-takiego'), isFalse);
      const style = TextStyle();
      const colors = RcCodeColors.github(border: Color(0x00000000));
      expect(
        CodeHighlighting.highlight(
          'x',
          'nie-ma-takiego',
          colors,
          style,
        ).toPlainText(),
        'x',
      );
    });
  });

  group('linki', () {
    test('dozwolone schematy i ścieżki serwera', () {
      final env = ContentEnv(
        account: h.account,
        useRealName: false,
        actions: h.actions,
      );
      expect(env.safeLink('https://example.com/a'), 'https://example.com/a');
      expect(env.safeLink('HTTP://example.com'), 'HTTP://example.com');
      expect(env.safeLink('mailto:test@example.com'), isNotNull);
      expect(env.safeLink('tel:+48123'), isNotNull);
      expect(
        env.safeLink('/file-upload/F1/a.txt'),
        'https://chat.example.com/file-upload/F1/a.txt',
      );
      expect(env.safeLink('javascript:alert(1)'), isNull);
      expect(env.safeLink('ftp://example.com/plik'), isNull);
      expect(env.safeLink('file:///etc/passwd'), isNull);
    });

    test('ścieżka bez hosta prowadzi na serwer, nie na CDN plików', () {
      final api = MockRestApi();
      when(() => api.session).thenReturn(testSession());
      final account = Account(
        api: api,
        realtime: MockRealtime(),
        data: FakeAccountRepository(),
        threads: FakeThreadRepository(),
        operations: FakeMessageOperations(),
        roomOperations: FakeRoomOperations(),
        emojiStore: FakeEmojiRepository(),
        openMedia: () => AccountMedia(
          session: api.session,
          api: api,
          settings: () =>
              const ServerSettings({'CDN_PREFIX': 'https://cdn.example.com'}),
          client: FakeMediaClient(),
          cache: MemoryMediaCache(),
          clearImages: () {},
        ),
      );
      final env = ContentEnv(
        account: account,
        useRealName: false,
        actions: h.actions,
      );
      // Pliki idą przez CDN, ale link do wiadomości to strona serwera.
      expect(
        account.media.urls.file('/file-upload/F1/a.txt')?.host,
        'cdn.example.com',
      );
      expect(
        env.safeLink('/channel/general?msg=m1'),
        'https://chat.example.com/channel/general?msg=m1',
      );
    });

    testWidgets('link z treści trafia do akcji tylko z dozwolonym schematem', (
      tester,
    ) async {
      await h.pump(
        tester,
        message(
          text: 'linki',
          md: [
            _link('https://example.com', 'dobry'),
            _link('ftp://example.com', 'zły'),
          ],
        ),
      );

      await tester.tapOnText(find.textRange.ofSubstring('dobry'));
      await tester.tapOnText(find.textRange.ofSubstring('zły'));

      expect(h.calls, ['link https://example.com']);
    });

    testWidgets('wzmianki osoby i pokoju trafiają do akcji', (tester) async {
      await h.pump(tester, fixtureMessage('md-mentions'));

      await tester.tapOnText(find.textRange.ofSubstring('r-features-u2'));
      await tester.tapOnText(find.textRange.ofSubstring('r-features-md'));

      expect(h.calls, [
        'osoba r-features-u2',
        'pokój 6b2ae109dc182f7c261753af',
      ]);
    });
  });

  Message reacted(Map<String, List<String>> reactions) => message(
    text: 'hej',
    reactions: {
      for (final MapEntry(:key, :value) in reactions.entries)
        key: Reaction(usernames: value),
    },
  );

  group('reakcje', () {
    // Nazwy emoji się nie wczytują: etykiety z kodów.
    useEmojiNames(FakeEmojiNamesBundle.pending);

    testWidgets('użycie emoji nie buduje treści i reakcji od nowa', (
      tester,
    ) async {
      await h.pump(
        tester,
        reacted({
          ':tada:': ['bob'],
        }),
      );
      RcMessageBody body() => tester.widget(find.byType(RcMessageBody));
      RcReactionBar bar() => tester.widget(find.byType(RcReactionBar));
      final (firstBody, firstBar) = (body(), bar());

      h.account.emoji.markUsed('tada');
      await tester.pumpAndSettle();
      expect(h.account.emoji.state.recentCodes.first, 'tada');
      expect(identical(body(), firstBody), isTrue);
      expect(identical(bar(), firstBar), isTrue);

      // Nowe własne emoji zmieniają, co da się narysować.
      h.emoji.setCustom(const [
        CustomEmoji(id: 'e1', name: 'kot', extension: 'png'),
      ]);
      await tester.pumpAndSettle();
      expect(identical(body(), firstBody), isFalse);
      expect(identical(bar(), firstBar), isFalse);
    });

    testWidgets('liczba, moja reakcja i kto zareagował', (tester) async {
      await h.pump(
        tester,
        reacted({
          ':tada:': ['bob', 'anna', 'bob'],
          ':x:': [],
          '  ': ['anna'],
        }),
      );

      final tada = find.bySemanticsLabel('Reakcja tada: Ty i bob');
      expect(tada, findsOneWidget);
      expect(find.byType(RcReactionChip), findsOneWidget);
      final chip = tester.widget<RcReactionChip>(find.byType(RcReactionChip));
      expect((chip.count, chip.mine), (2, true));

      await tester.tap(tada);
      await tester.tap(find.bySemanticsLabel('Dodaj reakcję'));
      expect(h.calls, ['reakcja m1 :tada:', 'dodaj reakcję m1']);
    });

    testWidgets('kod reakcji czytany bez podkreśleń, jak w opisie wiadomości', (
      tester,
    ) async {
      await h.pump(
        tester,
        reacted({
          ':white_check_mark:': ['bob'],
        }),
      );
      expect(
        find.bySemanticsLabel('Reakcja white check mark: bob'),
        findsOneWidget,
      );
    });

    testWidgets('nowa własna nazwa zmienia „Ty” i wzmianki bez ponownego '
        'otwarcia (NAP-15)', (tester) async {
      await h.pump(
        tester,
        reacted({
          ':tada:': ['ania'],
        }),
      );
      RcMessageBody body() => tester.widget(find.byType(RcMessageBody));
      expect(body().options.myUsername, 'anna');
      expect(find.bySemanticsLabel('Reakcja tada: ania'), findsOneWidget);

      final me = h.account.me;
      me.value = me.value.copyWith(username: 'ania');
      await tester.pumpAndSettle();

      expect(body().options.myUsername, 'ania');
      expect(find.bySemanticsLabel('Reakcja tada: Ty'), findsOneWidget);
      final chip = tester.widget<RcReactionChip>(find.byType(RcReactionChip));
      expect(chip.mine, isTrue);
    });

    testWidgets('długa lista osób kończy się liczbą', (tester) async {
      await h.pump(
        tester,
        reacted({
          ':+1:': [for (var i = 0; i < 12; i++) 'u$i'],
        }),
      );

      expect(
        find.bySemanticsLabel(
          'Reakcja +1: u0, u1, u2, u3, u4, u5, u6, u7, u8, u9 '
          'i jeszcze 2 osoby',
        ),
        findsOneWidget,
      );
      expect(
        tester.widget<RcReactionChip>(find.byType(RcReactionChip)).mine,
        isFalse,
      );
    });

    testWidgets('bez akcji dodawania nie ma przycisku', (tester) async {
      h.actions = MessagePartsActions(
        onReaction: (id, code) => h.calls.add('reakcja $id $code'),
        onLink: (_, _) {},
        onUserMention: (_) {},
        onRoomMention: (_) {},
      );
      await h.pump(
        tester,
        reacted({
          ':tada:': ['bob'],
        }),
      );

      expect(find.bySemanticsLabel('Dodaj reakcję'), findsNothing);
      expect(find.bySemanticsLabel('Reakcja tada: bob'), findsOneWidget);
    });

    testWidgets('same puste reakcje: brak paska', (tester) async {
      final parts = await h.pump(
        tester,
        reacted({
          ':x:': [],
          '': ['anna'],
        }),
      );
      expect(parts.reactions, isNull);
    });

    testWidgets('reakcja z klawiatury', (tester) async {
      await h.pump(
        tester,
        reacted({
          ':tada:': ['bob'],
        }),
      );

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();

      expect(h.calls, ['reakcja m1 :tada:']);
    });
  });

  group('reakcje z nazwami emoji', () {
    final bundle = useEmojiNames(FakeEmojiNamesBundle.real);
    List<String> requests() => bundle().requests;

    testWidgets('wiadomość bez reakcji nie wczytuje nazw', (tester) async {
      await h.pump(tester, message(text: 'hej :tada:'));
      await tester.pumpAndSettle();
      expect(requests(), isEmpty);
    });

    testWidgets('etykieta reakcji z polską nazwą po wczytaniu nazw', (
      tester,
    ) async {
      await h.pump(
        tester,
        reacted({
          ':tada:': ['bob'],
          ':wave_tone5:': ['anna'],
        }),
      );
      expect(requests(), ['assets/emoji/names_pl.txt']);
      await tester.pumpAndSettle();

      expect(
        find.bySemanticsLabel('Reakcja tuba z konfetti: bob'),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel('Reakcja machająca dłoń: karnacja ciemna: Ty'),
        findsOneWidget,
      );
      expect(requests(), hasLength(1));
    });

    testWidgets('własne emoji serwera o kodzie znaku zostaje przy kodzie', (
      tester,
    ) async {
      h.media.serve(
        Uri.parse('https://chat.example.com/emoji-custom/tada.png'),
        FakeMedia(tinyPng),
      );
      h.emoji.setCustom(const [
        CustomEmoji(id: 'e1', name: 'tada', extension: 'png'),
      ]);
      await h.pump(
        tester,
        reacted({
          ':tada:': ['bob'],
        }),
      );
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Reakcja tada: bob'), findsOneWidget);
    });
  });

  group('wątek', () {
    testWidgets('liczba odpowiedzi, otwarcie i obserwowanie', (tester) async {
      await h.pump(
        tester,
        message(
          text: 'start',
          threadCount: 2,
          threadLastReplyAt: DateTime(2020, 3, 4, 10),
          threadParticipants: ['uBob', 'uAnna'],
        ),
      );

      expect(allText(tester), contains('2 odpowiedzi, '));
      await tester.tap(find.text('Zobacz wątek'));
      await tester.tap(find.bySemanticsLabel('Przestań obserwować wątek'));
      await tester.pump();

      expect(h.calls, ['wątek m1']);
      expect(h.threads.calls, ['follow m1 false']);
    });

    testWidgets('nieobserwowany wątek z fixture serwera', (tester) async {
      await h.pump(tester, fixtureMessage('thread-root'));

      expect(allText(tester), contains('2 odpowiedzi'));
      await tester.tap(find.bySemanticsLabel('Obserwuj wątek'));
      await tester.pump();
      expect(h.threads.calls.single, endsWith(' true'));
    });

    testWidgets('odpowiedź w wątku i wiadomość bez odpowiedzi: brak wiersza', (
      tester,
    ) async {
      for (final m in [
        fixtureMessage('thread-reply'),
        message(threadCount: 3, threadId: 'm0'),
        message(threadCount: -1),
      ]) {
        final parts = await h.pump(tester, m);
        expect(parts.thread, isNull, reason: m.id);
      }
    });

    testWidgets('bez otwierania wątków: bez przycisku obserwowania', (
      tester,
    ) async {
      h.actions = MessagePartsActions(
        onReaction: (_, _) {},
        onLink: (_, _) {},
        onUserMention: (_) {},
        onRoomMention: (_) {},
      );
      await h.pump(tester, message(threadCount: 1));

      expect(find.bySemanticsLabel('Obserwuj wątek'), findsNothing);
      expect(allText(tester), contains('1 odpowiedź'));
    });
  });

  testWidgets('kafelek dyskusji otwiera jej pokój', (tester) async {
    await h.pump(tester, fixtureMessage('sys-discussion-created'));

    expect(allText(tester), contains('1 wiadomość'));
    await tester.tap(find.text('Zobacz dyskusję'));

    expect(h.calls, ['pokój 6b2ae147dc182f7c26175434']);
  });

  group('podgląd linku', () {
    testWidgets('tytuł, opis, obraz z obcego hosta i otwarcie', (tester) async {
      final m = fixtureMessage('url-preview');
      await h.pump(tester, m);

      final meta = m.urls.single.meta;
      expect(find.text(meta['ogTitle']! as String), findsOneWidget);
      final image = tester
          .widgetList<Image>(find.byType(Image))
          .map((i) => i.image)
          .whereType<ServerImage>()
          .single;
      expect(image.url, Uri.parse(meta['ogImage']! as String));

      await tester.tap(find.text(meta['ogTitle']! as String));
      expect(h.calls, ['link https://github.com/RocketChat/Rocket.Chat']);

      await tester.tap(find.bySemanticsLabel('Zwiń'));
      await tester.pumpAndSettle();
      expect(find.byType(RcLinkPreviewCard), findsNothing);
      expect(find.text('Podgląd linku'), findsOneWidget);
    });

    testWidgets('pominięte: ignoreParse, inny schemat, brak danych', (
      tester,
    ) async {
      final parts = await h.pump(
        tester,
        message(
          text: 'x',
          urls: const [
            UrlPreview(
              url: 'https://a.example',
              ignoreParse: true,
              meta: {'ogTitle': 'A'},
            ),
            UrlPreview(url: 'javascript:alert(1)', meta: {'ogTitle': 'B'}),
            UrlPreview(url: 'https://c.example'),
          ],
        ),
      );
      expect(parts.linkPreview, isNull);
    });

    testWidgets('obraz podglądu tylko http(s), względny względem strony', (
      tester,
    ) async {
      await h.pump(
        tester,
        message(
          text: 'x',
          urls: const [
            UrlPreview(
              url: 'https://a.example/strona/',
              meta: {'ogTitle': 'A', 'ogImage': 'obraz.png'},
            ),
            UrlPreview(
              url: 'https://b.example',
              meta: {'ogTitle': 'B', 'ogImage': 'javascript:alert(1)'},
            ),
          ],
        ),
      );

      final images = tester
          .widgetList<Image>(find.byType(Image))
          .map((i) => i.image)
          .whereType<ServerImage>()
          .map((i) => '${i.url}');
      expect(images, ['https://a.example/strona/obraz.png']);
    });
  });

  group('odporność', () {
    final weird = message(
      attachments: [
        const Attachment(),
        const Attachment(type: 'file'),
        imageAttachment(width: -5, height: 0),
        imageAttachment(width: double.nan, height: double.infinity),
        imageAttachment(width: 100000, height: 1),
        imageAttachment(width: 1, height: 100000),
        imageAttachment(name: 'x' * 500),
        const Attachment(
          color: 'zzz',
          title: '  ',
          titleLink: 'javascript:alert(1)',
          fields: [
            42,
            null,
            {'title': 7, 'value': null},
            {'title': 'Ok', 'value': 'tak', 'short': 'nie bool'},
          ],
        ),
        const Attachment(messageLink: '%%%', text: 'cytat bez autora'),
      ],
      urls: const [
        UrlPreview(meta: {'ogTitle': 'brak adresu'}),
      ],
      reactions: const {
        ':a:': Reaction(usernames: ['']),
      },
      threadCount: 99999,
    );

    for (final (width, scale) in [(320.0, 1.0), (320.0, 1.5), (320.0, 2.0)]) {
      testWidgets('wszystkie fixtures i dziwne dane: $width px, skala $scale', (
        tester,
      ) async {
        for (final name in allMessageFixtures()) {
          await h.pump(
            tester,
            fixtureMessage(name),
            width: width,
            height: 2000,
            textScale: scale,
          );
          expect(tester.takeException(), isNull, reason: name);
        }
        await h.pump(
          tester,
          weird,
          width: width,
          height: 4000,
          textScale: scale,
        );
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('bogata wiadomość w oknie 320 przy skali 2', (tester) async {
      final m = message(
        text: 'Zdjęcie i plik',
        attachments: [
          imageAttachment(width: 1200, height: 800),
          fixtureMessage('att-file').attachments.single,
        ],
        urls: fixtureMessage('url-preview').urls,
        reactions: const {
          ':tada:': Reaction(usernames: ['anna', 'bob']),
          ':thumbsup:': Reaction(usernames: ['bob']),
        },
        threadCount: 12,
        threadLastReplyAt: DateTime(2020),
      );
      await h.pump(tester, m, width: 320, height: 3000, textScale: 2);
      await loadImages(tester);

      expect(tester.takeException(), isNull);
      final box = tester.getRect(find.byType(AttachmentImageBox));
      expect(box.width, lessThanOrEqualTo(320));
    });
  });
}
