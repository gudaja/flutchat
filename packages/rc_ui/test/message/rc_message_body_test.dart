import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/md.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import '../support/golden_matrix.dart';
import 'golden_rows.dart';
import 'support.dart';

/// Liść [TextSpan] z dokładnie tym tekstem.
TextSpan _span(WidgetTester tester, String text) {
  for (final rt in tester.widgetList<RichText>(find.byType(RichText))) {
    TextSpan? found;
    rt.text.visitChildren((span) {
      if (span is TextSpan && span.text == text) {
        found = span;
        return false;
      }
      return true;
    });
    if (found case final span?) return span;
  }
  throw StateError('Brak spanu „$text”');
}

/// Dotyka środka [text] w akapicie, z pominięciem etykiet semantyki
/// (`find.textRange` widzi etykietę spoilera zamiast maski).
Future<void> _tapText(WidgetTester tester, String text) async {
  for (final p in tester.renderObjectList<RenderParagraph>(
    find.byType(RichText),
  )) {
    final start = p.text
        .toPlainText(includeSemanticsLabels: false)
        .indexOf(text);
    if (start < 0) continue;
    final box = p
        .getBoxesForSelection(
          TextSelection(baseOffset: start, extentOffset: start + text.length),
        )
        .first;
    await tester.tapAt(p.localToGlobal(box.toRect().center));
    return;
  }
  throw StateError('Brak tekstu „$text”');
}

/// Etykiety wszystkich węzłów semantyki treści.
List<String> _labels(WidgetTester tester) {
  final out = <String>[];
  void visit(SemanticsNode node) {
    if (node.label.isNotEmpty) out.add(node.label);
    node.visitChildren((child) {
      visit(child);
      return true;
    });
  }

  visit(tester.getSemantics(find.byType(RcMessageBody)));
  return out;
}

Future<void> _pump(
  WidgetTester tester,
  List<MdBlock> blocks, {
  RcMessageBodyOptions? options,
  RcThemeBundle? theme,
  double width = 600,
}) async {
  await tester.pumpWidget(
    messageApp(
      RcMessageBody(blocks: blocks, options: options ?? testOptions()),
      theme: theme,
      width: width,
    ),
  );
}

String? _clipboard;

void _mockClipboard(WidgetTester tester) {
  _clipboard = null;
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    SystemChannels.platform,
    (call) async {
      if (call.method == 'Clipboard.setData') {
        _clipboard =
            (call.arguments as Map<Object?, Object?>)['text'] as String?;
      }
      return null;
    },
  );
  addTearDown(
    () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      null,
    ),
  );
}

void _keyboardHighlight() {
  FocusManager.instance.highlightStrategy =
      FocusHighlightStrategy.alwaysTraditional;
  addTearDown(
    () => FocusManager.instance.highlightStrategy =
        FocusHighlightStrategy.automatic,
  );
}

const _alice = UserRef(id: 'u-alice', username: 'alice', name: 'Alice A');
const _me = UserRef(id: 'u-me', username: 'ja', name: 'Ja Sam');
const _general = ChannelRef(id: 'c1', name: 'general');

void main() {
  const light = rcPaletteLight;

  group('formatowanie w linii', () {
    testWidgets('pogrubienie, kursywa, przekreślenie i kod w linii', (
      tester,
    ) async {
      await _pump(
        tester,
        para([
          const MdBold([MdText('gruby')]),
          const MdItalic([MdText('pochyły')]),
          const MdStrike([
            MdBold([MdText('oba')]),
          ]),
          const MdInlineCode('kod'),
        ]),
      );
      expect(_span(tester, 'gruby').style!.fontWeight, FontWeight.w700);
      expect(_span(tester, 'pochyły').style!.fontStyle, FontStyle.italic);
      final both = _span(tester, 'oba').style!;
      expect(both.fontWeight, FontWeight.w700);
      expect(both.decoration, TextDecoration.lineThrough);
      expect(both.color, light.fontDefault);

      // Kod w linii: ramka strokeExtraLight, tło surfaceNeutral, mono.
      final code = tester.widget<DecoratedBox>(
        find.descendant(
          of: find.byType(RcInlineCode),
          matching: find.byType(DecoratedBox),
        ),
      );
      final d = code.decoration as BoxDecoration;
      expect(d.color, light.surfaceNeutral);
      expect((d.border! as Border).top.color, light.strokeExtraLight);
      expect(
        DefaultTextStyle.of(tester.element(find.text('kod'))).style.fontFamily,
        RcTypography.standard().mono.fontFamily,
      );
      // Ramka obejmuje wysokość czcionki, nie całej linii (19 w DOM).
      expect(tester.getSize(find.byType(RcInlineCode)).height, lessThan(20));
    });

    testWidgets('nagłówki mają rozmiar poziomu i flagę nagłówka', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await _pump(tester, const [
        MdHeading(1, [MdText('H1')]),
        MdHeading(3, [MdText('H3')]),
        MdHeading(6, [MdText('H6')]),
      ]);
      final t = RcTypography.standard();
      expect(_span(tester, 'H1').style!.fontSize, t.h1.fontSize);
      expect(_span(tester, 'H3').style!.fontSize, t.h3.fontSize);
      expect(_span(tester, 'H6').style!.fontSize, t.h5.fontSize);
      expect(
        tester.getSemantics(find.text('H1')),
        matchesSemantics(label: 'H1', isHeader: true),
      );
      handle.dispose();
    });

    testWidgets('wzory są tekstem źródłowym, MdFallback zwykłym tekstem', (
      tester,
    ) async {
      await _pump(tester, const [
        MdParagraph([MdInlineKatex(r'x^2'), MdFallback('?nieznane?')]),
        MdKatex('\n\\int x\n'),
      ]);
      expect(
        _span(tester, r'x^2').style!.fontFamily,
        RcTypography.standard().monoBlock.fontFamily,
      );
      expect(_span(tester, '?nieznane?').style!.color, light.fontDefault);
      expect(_span(tester, r'\int x'), isNotNull);
    });

    testWidgets('czas z formatTimestamp; bez niego zapis z rc_core', (
      tester,
    ) async {
      final time = MdTimestamp(
        DateTime.utc(2023, 11, 14, 22, 13, 20),
        MdTimestampFormat.shortTime,
      );
      await _pump(tester, para([time]));
      expect(_span(tester, testTime(time)), isNotNull);
      await _pump(
        tester,
        para([time]),
        options: const RcMessageBodyOptions(labels: testLabels),
      );
      expect(
        _span(
          tester,
          plainText([
            MdParagraph([time]),
          ]),
        ),
        isNotNull,
      );
    });

    testWidgets('highlight: trafienia bez względu na wielkość liter', (
      tester,
    ) async {
      final theme = RcThemes.light();
      await _pump(
        tester,
        para(const [
          MdText('Ala ma KOTA i kota, '),
          MdBold([MdText('kot')]),
          MdText(' a.b'),
        ]),
        options: const RcMessageBodyOptions(
          labels: testLabels,
          highlight: ' kot ',
        ),
        theme: theme,
      );
      final marked = theme.colors.statusBackgroundWarning;
      expect(_span(tester, 'KOT').style!.backgroundColor, marked);
      expect(_span(tester, 'kot').style!.backgroundColor, marked);
      // Jasne tło we wszystkich motywach: tekst ciemny, czytelny także w ciemnym.
      expect(_span(tester, 'KOT').style!.color, theme.colors.fontPureBlack);
      expect(_span(tester, 'Ala ma ').style!.backgroundColor, isNull);
      // Kropka w szukanym tekście to zwykły znak, nie dowolny.
      await _pump(
        tester,
        para(const [MdText('a.b axb')]),
        options: const RcMessageBodyOptions(labels: testLabels, highlight: '.'),
      );
      expect(_span(tester, '.').style!.backgroundColor, isNotNull);
      expect(_span(tester, 'b axb').style!.backgroundColor, isNull);
    });

    testWidgets('kolor: próbka w kolorze z treści i zapis szesnastkowy', (
      tester,
    ) async {
      await _pump(tester, para(const [MdColor(255, 0, 0, 128)]));
      expect(_span(tester, '#ff000080'), isNotNull);
      final swatch = tester.widget<DecoratedBox>(
        find.byWidgetPredicate(
          (w) =>
              w is DecoratedBox &&
              (w.decoration as BoxDecoration?)?.color ==
                  const Color.fromARGB(128, 255, 0, 0),
        ),
      );
      expect(swatch, isNotNull);
    });
  });

  group('linki', () {
    testWidgets('onLinkTap dostaje też widoczny tekst linku', (tester) async {
      final opened = <(String, String)>[];
      await _pump(
        tester,
        para(const [
          MdLink('https://zly.example', [
            MdBold([MdText('https://bank.example')]),
          ]),
          MdText(' '),
          MdLink('https://dart.dev', []),
        ]),
        options: RcMessageBodyOptions(
          labels: testLabels,
          onLinkTap: (url, label) => opened.add((url, label)),
        ),
      );
      await tester.tapOnText(find.textRange.ofSubstring('bank.example'));
      await tester.tapOnText(find.textRange.ofSubstring('https://dart.dev'));
      expect(opened, [
        ('https://zly.example', 'https://bank.example'),
        ('https://dart.dev', 'https://dart.dev'),
      ]);
    });

    testWidgets('dotknięcie wywołuje onLinkTap z adresem, rc_ui nic nie '
        'otwiera', (tester) async {
      final opened = <String>[];
      await _pump(
        tester,
        para(const [
          MdText('Zobacz '),
          MdLink('https://flutter.dev', [
            MdBold([MdText('Flutter')]),
          ]),
          MdText(' i '),
          MdLink('https://dart.dev', []),
        ]),
        options: testOptions(onLinkTap: opened.add),
      );
      final style = _span(tester, 'Flutter').style!;
      expect(style.color, light.fontInfo);
      expect(style.decoration, TextDecoration.underline);
      expect(style.fontWeight, FontWeight.w700);
      await tester.tapOnText(find.textRange.ofSubstring('Flutter'));
      await tester.tapOnText(find.textRange.ofSubstring('https://dart.dev'));
      expect(opened, ['https://flutter.dev', 'https://dart.dev']);
    });

    testWidgets('adres z niedozwolonym schematem jest zwykłym tekstem', (
      tester,
    ) async {
      final opened = <String>[];
      await _pump(
        tester,
        para(const [
          MdLink('javascript:alert(1)', [MdText('kliknij')]),
          MdImage('file:///etc/passwd', alt: 'obraz'),
        ]),
        options: testOptions(onLinkTap: opened.add),
      );
      for (final text in ['kliknij', 'obraz']) {
        final span = _span(tester, text);
        expect(span.recognizer, isNull, reason: text);
        expect(span.style!.color, light.fontDefault, reason: text);
      }
      await tester.tapOnText(find.textRange.ofSubstring('kliknij'));
      expect(opened, isEmpty);
    });

    testWidgets('obraz w treści jest linkiem z tekstem alternatywnym', (
      tester,
    ) async {
      final opened = <String>[];
      await _pump(
        tester,
        para(const [
          MdImage('https://example.com/a.png', alt: 'logo'),
          MdText(' '),
          MdImage('https://example.com/b.png'),
        ]),
        options: testOptions(onLinkTap: opened.add),
      );
      expect(find.byType(Image), findsNothing);
      await tester.tapOnText(find.textRange.ofSubstring('logo'));
      expect(opened, ['https://example.com/a.png']);
      expect(_span(tester, 'https://example.com/b.png').recognizer, isNotNull);
    });

    testWidgets('klawiatura: Tab przechodzi po linkach, Enter otwiera, '
        'fokus ma ramkę', (tester) async {
      _keyboardHighlight();
      final opened = <String>[];
      await _pump(
        tester,
        [
          const MdParagraph([
            MdLink('https://a.example', [MdText('pierwszy')]),
            MdText(' tekst '),
            MdLink('https://b.example', [MdText('drugi')]),
          ]),
          const MdParagraph([MdUserMention('alice', user: _alice)]),
        ],
        options: testOptions(
          onLinkTap: opened.add,
          onUserMentionTap: (m) => opened.add('@${m.username}'),
        ),
      );
      Finder focusPainter() => find.byWidgetPredicate(
        (w) => w is CustomPaint && w.foregroundPainter != null,
      );
      expect(focusPainter(), findsNothing);

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(focusPainter(), findsOneWidget);
      expect(
        tester.renderObject(focusPainter()),
        paints
          ..rrect(color: light.shadowHighlight)
          ..rrect(color: light.strokeHighlight),
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      // Wzmianka ma szerszy cień w kolorze strokeExtraLightHighlight.
      expect(
        tester.renderObject(focusPainter()),
        paints
          ..rrect(color: light.strokeExtraLightHighlight)
          ..rrect(color: light.strokeHighlight),
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      expect(opened, ['https://a.example', 'https://b.example', '@alice']);
    });
  });

  group('wzmianki', () {
    testWidgets('kolory: o mnie, inni, @all, kanał; nierozpoznane jako tekst', (
      tester,
    ) async {
      final tapped = <String>[];
      await _pump(
        tester,
        para([
          const MdUserMention('ja', user: _me),
          const MdText(' '),
          const MdUserMention('alice', user: _alice),
          const MdText(' '),
          const MdUserMention('all'),
          const MdText(' '),
          const MdUserMention('nikt'),
          const MdText(' '),
          const MdChannelMention('general', channel: _general),
          const MdText(' '),
          const MdChannelMention('brak'),
        ]),
        options: testOptions(
          myUserId: 'u-me',
          onUserMentionTap: (m) => tapped.add(m.username),
          onChannelMentionTap: (m) => tapped.add('#${m.name}'),
        ),
      );
      expect(_span(tester, 'ja').style!.color, light.statusFontOnDanger);
      expect(_span(tester, 'alice').style!.color, light.statusFontOnWarning);
      expect(_span(tester, 'all').style!.color, light.statusFontOnService1);
      expect(_span(tester, 'general').style!.color, light.statusFontOnInfo);
      expect(_span(tester, 'general').style!.fontWeight, FontWeight.w700);
      for (final plain in ['@nikt', '#brak']) {
        expect(_span(tester, plain).recognizer, isNull, reason: plain);
        expect(_span(tester, plain).style!.color, light.fontDefault);
      }
      await tester.tapOnText(find.textRange.ofSubstring('alice'));
      await tester.tapOnText(find.textRange.ofSubstring('general'));
      expect(tapped, ['alice', '#general']);
    });

    testWidgets('o mnie po nazwie użytkownika; imię przy useRealName', (
      tester,
    ) async {
      await _pump(
        tester,
        para(const [MdUserMention('ja', user: _me)]),
        options: testOptions(myUsername: 'ja'),
      );
      expect(_span(tester, 'ja').style!.color, light.statusFontOnDanger);
      await _pump(
        tester,
        para(const [MdUserMention('alice', user: _alice)]),
        options: const RcMessageBodyOptions(
          labels: testLabels,
          useRealName: true,
        ),
      );
      expect(_span(tester, 'Alice A'), isNotNull);
    });
  });

  group('emoji', () {
    testWidgets('unicode wprost, kod przez resolver, null jako tekst autora', (
      tester,
    ) async {
      final image = previewImage(light);
      await _pump(
        tester,
        para(const [
          MdEmoji(unicode: '👍'),
          MdEmoji(shortCode: 'smile', source: ':smile:'),
          MdEmoji(shortCode: 'parrot', source: ':parrot:'),
          MdEmoji(shortCode: 'nieznane', source: ':nieznane:'),
          MdEmoji(shortCode: 'brak'),
        ]),
        options: testOptions(
          emojiResolver: RcEmojiResolver(
            (code) => switch (code) {
              'smile' => const RcUnicodeEmoji('😄'),
              'parrot' => RcImageEmoji(image),
              _ => null,
            },
          ),
        ),
      );
      expect(_span(tester, '👍'), isNotNull);
      expect(_span(tester, '😄'), isNotNull);
      expect(_span(tester, ':nieznane:'), isNotNull);
      expect(_span(tester, ':brak:'), isNotNull);
      final img = tester.widget<Image>(find.byType(Image));
      expect(img.image, image);
      // Obraz zajmuje wysokość linii p2 (20).
      expect(img.width, 20);
    });

    testWidgets('Linux: emoji kolorowym krojem, cyfry i # w tekście nie', (
      tester,
    ) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      await _pump(
        tester,
        para([
          const MdText('#1 i 2 '),
          const MdEmoji(unicode: '❤️'),
          const MdEmoji(shortCode: 'smile', source: ':smile:'),
        ]),
        options: testOptions(
          emojiResolver: RcEmojiResolver(
            (code) => code == 'smile' ? const RcUnicodeEmoji('😄') : null,
          ),
        ),
      );
      expect(_span(tester, '❤️').style!.fontFamily, 'Noto Color Emoji');
      expect(_span(tester, '😄').style!.fontFamily, 'Noto Color Emoji');
      expect(
        _span(tester, '#1 i 2 ').style!.fontFamily,
        isNot('Noto Color Emoji'),
      );
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets('wiadomość z samych emoji ma większy tekst', (tester) async {
      await _pump(tester, const [
        MdBigEmoji([MdEmoji(unicode: '🚀')]),
        MdParagraph([MdEmoji(unicode: '🎉')]),
      ]);
      expect(
        _span(tester, '🚀').style!.fontSize,
        greaterThan(_span(tester, '🎉').style!.fontSize!),
      );
    });
  });

  group('spoiler', () {
    testWidgets('w linii: zakryty, czytnik czyta etykietę, kliknięcie '
        'odsłania', (tester) async {
      final handle = tester.ensureSemantics();
      await _pump(
        tester,
        para(const [
          MdText('Koniec: '),
          MdSpoiler([
            MdText('tajne '),
            MdBold([MdText('słowo')]),
          ]),
        ]),
      );
      expect(find.textContaining('tajne', findRichText: true), findsNothing);
      final hidden = _span(tester, '••••• •••••');
      expect(hidden.semanticsLabel, testLabels.spoiler);
      expect(hidden.style!.backgroundColor, hidden.style!.color);
      final labels = _labels(tester);
      expect(labels, contains(testLabels.spoiler));
      expect(labels.join(' '), isNot(contains('tajne')));

      await _tapText(tester, '•••••');
      await tester.pump();
      expect(_span(tester, 'tajne '), isNotNull);
      expect(_span(tester, 'słowo').style!.fontWeight, FontWeight.w700);
      handle.dispose();
    });

    testWidgets('w linii: Tab i Enter odsłaniają', (tester) async {
      await _pump(
        tester,
        para(const [
          MdSpoiler([MdText('tajne')]),
        ]),
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(_span(tester, 'tajne'), isNotNull);
    });

    testWidgets('blokowy: zakryty bez treści dla czytnika; klik i Enter '
        'odsłaniają', (tester) async {
      final handle = tester.ensureSemantics();
      const blocks = [
        MdSpoilerBlock([
          MdParagraph([
            MdLink('https://x.example', [MdText('link')]),
          ]),
          MdCode([MdCodeLine('sekret()')]),
        ]),
      ];
      final opened = <String>[];
      await _pump(tester, blocks, options: testOptions(onLinkTap: opened.add));
      expect(find.textContaining('sekret', findRichText: true), findsNothing);
      expect(find.textContaining('link', findRichText: true), findsNothing);
      final labels = _labels(tester);
      expect(labels, contains(testLabels.spoiler));
      expect(labels.join(' '), isNot(contains('sekret')));
      // Zakryty kod nie ma przycisku kopiowania.
      expect(find.bySemanticsLabel(testLabels.copyCode), findsNothing);

      await tester.tap(find.byType(RcMessageBody));
      await tester.pump();
      expect(find.textContaining('sekret', findRichText: true), findsWidgets);
      expect(opened, isEmpty);

      // Nowa treść jest znowu zakryta; Enter ją odsłania.
      await _pump(tester, const [
        MdSpoilerBlock([
          MdParagraph([MdText('inne')]),
        ]),
      ]);
      expect(find.textContaining('inne', findRichText: true), findsNothing);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(find.textContaining('inne', findRichText: true), findsOneWidget);
      handle.dispose();
    });

    testWidgets('kolejne spoilery odsłaniają się osobno', (tester) async {
      await _pump(
        tester,
        para(const [
          MdSpoiler([MdText('jeden')]),
          MdText(' '),
          MdSpoiler([MdText('dwa trzy')]),
        ]),
      );
      await _tapText(tester, '••• ••••');
      await tester.pump();
      expect(_span(tester, 'dwa trzy'), isNotNull);
      expect(find.textContaining('jeden', findRichText: true), findsNothing);
    });

    for (final (name, spoiler) in [
      (
        'w linii',
        const MdParagraph([
          MdText('a '),
          MdSpoiler([MdText('tajne')]),
        ]),
      ),
      (
        'blokowy',
        const MdSpoilerBlock([
          MdParagraph([MdText('tajne')]),
        ]),
      ),
    ]) {
      testWidgets('$name: po odsłonięciu klawiaturą fokus przechodzi do '
          'następnego celu, zamiast zniknąć', (tester) async {
        final opened = <String>[];
        await _pump(tester, [
          const MdParagraph([
            MdLink('https://przed.example', [MdText('przed')]),
          ]),
          spoiler,
          const MdParagraph([
            MdLink('https://po.example', [MdText('po')]),
          ]),
        ], options: testOptions(onLinkTap: opened.add));
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pump();
        expect(find.textContaining('tajne', findRichText: true), findsWidgets);
        // Zwolniony węzeł fokusu zostawiał fokus na zakresie ekranu, więc
        // kolejny Tab zaczynał od początku.
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        expect(opened, ['https://po.example']);
      });
    }
  });

  group('blok kodu', () {
    testWidgets('kopiowanie do schowka, onCodeCopied i podpięty highlighter', (
      tester,
    ) async {
      _mockClipboard(tester);
      final copied = <String>[];
      final highlighted = <String?>[];
      await _pump(
        tester,
        const [
          MdCode([
            MdCodeLine('void main() {'),
            MdCodeLine('}'),
          ], language: 'dart'),
        ],
        options: testOptions(
          onCodeCopied: copied.add,
          codeHighlighter: (code, language, colors, style) {
            highlighted.add(language);
            return TextSpan(
              text: code,
              style: style.copyWith(color: colors.keyword),
            );
          },
        ),
      );
      expect(highlighted, ['dart']);
      expect(
        _span(tester, 'void main() {\n}').style!.color,
        RcThemes.light().code.keyword,
      );
      await tester.tap(find.bySemanticsLabel(testLabels.copyCode));
      await tester.pump();
      expect(_clipboard, 'void main() {\n}');
      expect(copied, ['void main() {\n}']);
    });

    testWidgets('domyślnie bez kolorowania, w RcCodeColors.text', (
      tester,
    ) async {
      await _pump(tester, const [
        MdCode([MdCodeLine('x = 1')]),
      ]);
      final code = RcThemes.light().code;
      expect(_span(tester, 'x = 1').style!.color, code.text);
      final box = tester.widget<DecoratedBox>(
        find
            .descendant(
              of: find.byType(RcCodeBlock),
              matching: find.byType(DecoratedBox),
            )
            .first,
      );
      expect((box.decoration as BoxDecoration).color, code.background);
      // Padding 13 + ramka 1 nad i pod linią 20.
      expect(tester.getSize(find.byType(RcCodeBlock)).height, 48);
    });

    testWidgets('przycisk kopiowania: desktop po najechaniu albo fokusie, '
        'dotyk zawsze', (tester) async {
      double opacity() => tester
          .widget<Opacity>(
            find.ancestor(
              of: find.bySemanticsLabel(testLabels.copyCode),
              matching: find.byType(Opacity),
            ),
          )
          .opacity;
      const blocks = [
        MdCode([MdCodeLine('x')]),
      ];
      await _pump(tester, blocks);
      expect(opacity(), 0);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      await mouse.moveTo(tester.getCenter(find.byType(RcCodeBlock)));
      await tester.pump();
      expect(opacity(), 1);
      await mouse.moveTo(const Offset(990, 790));
      await tester.pump();
      expect(opacity(), 0);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(opacity(), 1);

      await _pump(
        tester,
        blocks,
        theme: RcThemes.light(metrics: RcMetrics.touch()),
      );
      expect(opacity(), 1);
    });
  });

  group('listy i tabele', () {
    testWidgets('numer z węzła, zadania z flagą zaznaczenia', (tester) async {
      final handle = tester.ensureSemantics();
      await _pump(tester, const [
        MdOrderedList([
          MdListItem([MdText('pięć')], number: 5),
          MdListItem([MdText('sześć')], number: 6),
        ]),
        MdTasks([
          MdTask([MdText('zrobione')], done: true),
          MdTask([MdText('otwarte')], done: false),
        ]),
      ]);
      expect(find.text('5.'), findsOneWidget);
      expect(find.text('6.'), findsOneWidget);
      final checks = find.byWidgetPredicate(
        (w) => w is Semantics && w.properties.checked != null,
      );
      expect(
        tester.widgetList<Semantics>(checks).map((s) => s.properties.checked),
        [true, false],
      );
      // Znaczniki nie trafiają do zaznaczanego tekstu.
      expect(
        normalizeText(selectableText(tester, find.byType(RcMessageBody))),
        'pięćsześćzrobioneotwarte',
      );
      handle.dispose();
    });

    testWidgets('komórka bez wyrównania zaczyna się od początku tekstu, '
        'z wyrównaniem jak w treści', (tester) async {
      await tester.pumpWidget(
        messageApp(
          Directionality(
            textDirection: TextDirection.rtl,
            child: RcMessageBody(
              blocks: const [
                MdTable(
                  header: [
                    MdTableCell([MdText('bez')]),
                    MdTableCell([MdText('lewo')], align: MdTableAlign.left),
                    MdTableCell([MdText('prawo')], align: MdTableAlign.right),
                  ],
                  rows: [],
                ),
              ],
              options: testOptions(),
            ),
          ),
        ),
      );
      TextAlign align(String text) => tester
          .widget<RichText>(find.text(text, findRichText: true))
          .textAlign;
      expect(align('bez'), TextAlign.start);
      expect(align('lewo'), TextAlign.left);
      expect(align('prawo'), TextAlign.right);
    });

    testWidgets('szeroka tabela przewija się poziomo na 280', (tester) async {
      useView(tester);
      final cells = [
        for (var i = 0; i < 6; i++) MdTableCell([MdText('kolumna numer $i')]),
      ];
      await _pump(tester, [
        MdTable(header: cells, rows: [MdTableRow(cells.sublist(2))]),
      ], width: 280);
      expect(tester.takeException(), isNull);
      final scroll = find.descendant(
        of: find.byType(RcMessageBody),
        matching: find.byType(Scrollable),
      );
      expect(
        tester.widget<Scrollable>(scroll).axisDirection,
        AxisDirection.right,
      );
      expect(tester.getSize(find.byType(RcMessageBody)).width, 280);
      expect(tester.getSize(find.byType(Table)).width, greaterThan(280));
    });
  });

  group('układ', () {
    testWidgets('5000 znaków bez spacji nie psuje układu na 280', (
      tester,
    ) async {
      useView(tester);
      final long = 'x' * 5000;
      await _pump(
        tester,
        [
          MdParagraph([MdText(long)]),
          MdParagraph([MdInlineCode(long)]),
          MdParagraph([MdLink('https://example.com/$long', const [])]),
          MdParagraph([
            MdBold([MdText(long)]),
          ]),
          MdCode([MdCodeLine(long)]),
          MdQuote([
            MdParagraph([MdText(long)]),
          ]),
          MdTable(
            header: [
              MdTableCell([MdText(long)]),
            ],
            rows: const [],
          ),
          MdUnorderedList([
            MdListItem([MdText(long)]),
          ]),
        ],
        width: 280,
        options: testOptions(onLinkTap: (_) {}),
      );
      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byType(RcMessageBody)).width, 280);
      // Kod przewija się poziomo, tabela ma kolumnę o ograniczonej szerokości.
      expect(
        tester.getSize(find.byType(Table)).width,
        lessThanOrEqualTo(RcMetrics.desktop().tableCellMaxWidth + 2),
      );
    });

    testWidgets('bardzo głębokie zagnieżdżenie nie zabiera szerokości', (
      tester,
    ) async {
      useView(tester);
      MdBlock quote = const MdParagraph([MdText('najgłębszy cytat')]);
      for (var i = 0; i < 40; i++) {
        quote = MdQuote([quote]);
      }
      MdListBlock list = const MdUnorderedList([
        MdListItem([MdText('najgłębsza lista')]),
      ]);
      for (var i = 0; i < 40; i++) {
        list = MdOrderedList([
          MdListItem([MdText('poziom $i')], nested: [list]),
        ]);
      }
      List<MdInline> inline = const [MdText('najgłębszy tekst')];
      for (var i = 0; i < 40; i++) {
        inline = [if (i.isEven) MdBold(inline) else MdSpoiler(inline)];
      }
      await _pump(tester, [quote, list, MdParagraph(inline)], width: 280);
      expect(tester.takeException(), isNull);
      for (final text in ['najgłębszy cytat', 'najgłębsza lista']) {
        final width = tester
            .getSize(find.textContaining(text, findRichText: true))
            .width;
        expect(width, greaterThan(150), reason: text);
      }
    });
  });

  testWidgets('zaznaczanie: cała treść daje się skopiować', (tester) async {
    _mockClipboard(tester);
    await _pump(tester, [
      const MdParagraph([
        MdText('Pierwsza '),
        MdBold([MdText('linia')]),
      ]),
      const MdParagraph([MdUserMention('alice', user: _alice)]),
    ]);
    // Grupy zaznaczania dołączają do obszaru klatkę później.
    await tester.pump();
    // Te same akcje co Ctrl+A i Ctrl+C w obszarze zaznaczania.
    final inside = tester.element(find.byType(RichText).first);
    Actions.invoke(
      inside,
      const SelectAllTextIntent(SelectionChangedCause.keyboard),
    );
    await tester.pump();
    Actions.invoke(inside, CopySelectionTextIntent.copy);
    await tester.pump();
    expect(_clipboard, contains('Pierwsza linia'));
    expect(_clipboard, contains('alice'));

    // Bez zaznaczania (np. przodek ma własny SelectionArea).
    await tester.pumpWidget(
      messageApp(
        RcMessageBody(
          blocks: para(const [MdText('x')]),
          options: testOptions(),
          selectable: false,
        ),
      ),
    );
    expect(find.byType(SelectableRegion), findsNothing);
  });

  testWidgets('zaznaczanie: skopiowane bloki, punkty i wiersze tabeli '
      'są w osobnych liniach', (tester) async {
    _mockClipboard(tester);
    await _pump(tester, const [
      MdParagraph([MdText('Pierwsza')]),
      MdParagraph([MdText('Druga '), MdInlineCode('kod'), MdText(' po')]),
      MdUnorderedList([
        MdListItem(
          [MdText('punkt')],
          nested: [
            MdOrderedList([
              MdListItem([MdText('pod')]),
            ]),
          ],
        ),
        MdListItem([MdText('drugi')]),
      ]),
      MdCode([MdCodeLine('a()'), MdCodeLine('b()')]),
      MdQuote([
        MdParagraph([MdText('cytat')]),
        MdParagraph([MdText('dalej')]),
      ]),
      MdTable(
        header: [
          MdTableCell([MdText('A')]),
          MdTableCell([MdText('B')]),
        ],
        rows: [
          MdTableRow([
            MdTableCell([MdText('1')]),
            MdTableCell([MdText('2')]),
          ]),
        ],
      ),
    ]);
    // Grupy zaznaczania i przewijany kod dołączają do obszaru klatkę później.
    await tester.pump();
    final inside = tester.element(find.byType(RichText).first);
    Actions.invoke(
      inside,
      const SelectAllTextIntent(SelectionChangedCause.keyboard),
    );
    await tester.pump();
    Actions.invoke(inside, CopySelectionTextIntent.copy);
    await tester.pump();
    expect(
      _clipboard,
      'Pierwsza\nDruga kod po\npunkt\npod\ndrugi\na()\nb()\ncytat\ndalej\n'
      'A\tB\n1\t2',
    );
  });

  testWidgets('recognizery gestów są zwalniane przy przebudowie i usunięciu', (
    tester,
  ) async {
    var alive = 0;
    void listener(ObjectEvent event) {
      if (event.object is! TapGestureRecognizer) return;
      if (event is ObjectCreated) alive++;
      if (event is ObjectDisposed) alive--;
    }

    FlutterMemoryAllocations.instance.addListener(listener);
    addTearDown(
      () => FlutterMemoryAllocations.instance.removeListener(listener),
    );
    final blocks = para([
      for (var i = 0; i < 20; i++) MdLink('https://e.example/$i', const []),
      const MdSpoiler([MdText('s')]),
    ]);
    final options = testOptions(onLinkTap: (_) {});
    await _pump(tester, blocks, options: options);
    final initial = alive;
    expect(initial, greaterThanOrEqualTo(21));
    // Zmiana motywu przebudowuje spany: stare recognizery znikają.
    for (final theme in [RcThemes.dark(), RcThemes.black(), RcThemes.light()]) {
      await _pump(tester, blocks, options: options, theme: theme);
      expect(alive, initial);
    }
    await tester.pumpWidget(const SizedBox.shrink());
    expect(alive, 0);
  });

  testWidgets(
    'przebudowa rodzica z tymi samymi danymi nie przebudowuje treści',
    (tester) async {
      final options = testOptions();
      final blocks = para(const [MdText('x')]);
      final counter = ValueNotifier(0);
      addTearDown(counter.dispose);
      await tester.pumpWidget(
        messageApp(
          ValueListenableBuilder(
            valueListenable: counter,
            builder: (_, _, _) =>
                RcMessageBody(blocks: blocks, options: options),
          ),
        ),
      );
      final before = tester.widget<RichText>(find.byType(RichText).first);
      counter.value++;
      await tester.pump();
      expect(
        identical(tester.widget<RichText>(find.byType(RichText).first), before),
        isTrue,
      );
    },
  );

  group('kanarek: na ekranie tylko kolory motywu (§2.10)', () {
    final rows = {
      'treść': () => messageBodyGoldenRows(
        goldenInlineFixtures.where((n) => n != 'md-color.json').toList(),
      ),
      'bloki': () => messageBodyGoldenRows(goldenBlockFixtures),
    };
    for (final MapEntry(key: name, value: build) in rows.entries) {
      testWidgets(name, (tester) async {
        final canary = RcThemes.canary();
        final cleanup = await pumpGoldenMatrix(
          tester,
          theme: canary,
          rows: build(),
          states: const [GoldenState.normal, GoldenState.hover],
        );
        final foreign = await foreignColors(tester, themeColors(canary));
        await cleanup();
        expect(foreign, isEmpty);
        final fixed = await colorsIgnoringTheme(
          tester,
          canary: canary,
          rows: build(),
          states: const [GoldenState.normal, GoldenState.hover],
        );
        expect(fixed, isEmpty);
      });
    }
  });
}
