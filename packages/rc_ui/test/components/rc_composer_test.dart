import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import '../support/golden_matrix.dart';
import 'podstawy_support.dart';

String _counter(int length, int max) => '$length / $max';

const composerLabels = RcComposerLabels(
  send: 'Send',
  cancelEditing: 'Cancel',
  editing: 'Editing message',
  editingHint: 'esc to cancel · enter to save',
  toolbar: 'Formatting',
  moreFormatting: 'More formatting',
  bold: 'Bold',
  italic: 'Italic',
  strike: 'Strikethrough',
  inlineCode: 'Inline code',
  codeBlock: 'Multi-line code',
  bulletedList: 'Bulleted list',
  numberedList: 'Numbered list',
  link: 'Link',
  counter: _counter,
);

/// Przyciski emoji i załącznika jak w aplikacji.
List<Widget> composerLeading() => [
  RcIconButton(icon: RcIcons.emoji, semanticLabel: 'Emoji', onPressed: () {}),
];

List<Widget> composerTrailing() => [
  RcIconButton(icon: RcIcons.clip, semanticLabel: 'Attach', onPressed: () {}),
];

/// Kompozytor o stałej szerokości z własnym kontrolerem (do goldenów).
class ComposerSample extends StatefulWidget {
  const ComposerSample({
    required this.focusNode,
    this.text = '',
    this.width = 440,
    this.editing = false,
    this.blockedReason,
    this.maxLength,
    this.canSend,
    this.recording = false,
    super.key,
  });

  final FocusNode focusNode;
  final String text;
  final double width;
  final bool editing;
  final String? blockedReason;
  final int? maxLength;
  final bool? canSend;

  /// Nagrywanie wiadomości głosowej zamiast pola (pasek nieaktywny).
  final bool recording;

  @override
  State<ComposerSample> createState() => _ComposerSampleState();
}

class _ComposerSampleState extends State<ComposerSample> {
  late final _controller = TextEditingController(text: widget.text);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    width: widget.width,
    child: RcComposer(
      controller: _controller,
      focusNode: widget.focusNode,
      labels: composerLabels,
      placeholder: 'Message #general',
      onSend: (widget.canSend ?? widget.text.isNotEmpty) ? () {} : null,
      editing: widget.editing,
      onCancelEditing: () {},
      blockedReason: widget.blockedReason,
      maxLength: widget.maxLength,
      leadingActions: composerLeading(),
      trailingActions: composerTrailing(),
      toolbarEnabled: !widget.recording,
      recorder: widget.recording
          ? RcVoiceRecorder(
              time: '00:07',
              label: 'Recording voice message',
              cancelLabel: 'Cancel recording',
              finishLabel: 'Finish recording',
              onCancel: () {},
              onFinish: () {},
            )
          : null,
    ),
  );
}

/// Wiersze siatki golden: puste, z tekstem, edycja, limit, wąskie, blokada, nagrywanie.
final composerGoldenRows = [
  GoldenRow('pusty', (s, n) => ComposerSample(focusNode: n)),
  GoldenRow(
    'tekst',
    (s, n) => ComposerSample(focusNode: n, text: 'Szkic *pogrubiony* i `kod`'),
  ),
  GoldenRow(
    'edycja',
    (s, n) =>
        ComposerSample(focusNode: n, text: 'Poprawiona treść', editing: true),
  ),
  GoldenRow(
    'limit',
    (s, n) => ComposerSample(
      focusNode: n,
      text: 'Za długa wiadomość',
      maxLength: 10,
      canSend: false,
    ),
  ),
  GoldenRow(
    'wąski',
    (s, n) => ComposerSample(
      focusNode: n,
      text: 'Pierwsza linia\ndruga\ntrzecia',
      width: 280,
    ),
  ),
  GoldenRow(
    'blokada',
    (s, n) =>
        ComposerSample(focusNode: n, blockedReason: 'This room is read only'),
  ),
  GoldenRow(
    'nagrywanie',
    (s, n) => ComposerSample(focusNode: n, recording: true),
  ),
];

const composerGoldenStates = [GoldenState.normal, GoldenState.focus];

final class _Harness {
  _Harness(this.controller, this.focusNode);

  final TextEditingController controller;
  final FocusNode focusNode;
  final sent = <String>[];
  int editLast = 0;
  int cancelled = 0;
}

Future<_Harness> _pump(
  WidgetTester tester, {
  RcInputProfile profile = RcInputProfile.desktop,
  String theme = 'light',
  String text = '',
  double width = 600,
  bool editing = false,
  bool canSend = true,
  bool? sendOnEnter,
  String? blockedReason,
  int? maxLength,
  Widget? quote,
  Widget? attachments,
  double textScale = 1,
  bool actions = true,
  VoidCallback? onLink,
  VoidCallback? onKatex,
  Widget? recorder,
  bool toolbarEnabled = true,
}) async {
  final controller = TextEditingController(text: text);
  addTearDown(controller.dispose);
  final node = testFocusNode();
  final h = _Harness(controller, node);
  await tester.pumpWidget(
    rcApp(
      goldenTheme(theme, profile),
      SizedBox(
        width: width,
        child: ListenableBuilder(
          listenable: controller,
          builder: (context, _) => RcComposer(
            controller: controller,
            focusNode: node,
            labels: composerLabels,
            placeholder: 'Message #general',
            onSend: canSend && controller.text.trim().isNotEmpty
                ? () => h.sent.add(controller.text)
                : null,
            editing: editing,
            onCancelEditing: () => h.cancelled++,
            onEditLast: () => h.editLast++,
            blockedReason: blockedReason,
            maxLength: maxLength,
            quote: quote,
            attachments: attachments,
            sendOnEnter: sendOnEnter,
            leadingActions: actions ? composerLeading() : const [],
            trailingActions: actions ? composerTrailing() : const [],
            onLink: onLink,
            onKatex: onKatex,
            recorder: recorder,
            toolbarEnabled: toolbarEnabled,
          ),
        ),
      ),
      textScale: textScale,
    ),
  );
  return h;
}

Finder get _frame => find
    .descendant(
      of: find.byType(RcComposer),
      matching: find.byWidgetPredicate(
        (w) =>
            w is DecoratedBox &&
            w.decoration is BoxDecoration &&
            (w.decoration as BoxDecoration).border != null,
      ),
    )
    .first;

BoxDecoration _frameDecoration(WidgetTester tester) =>
    tester.widget<DecoratedBox>(_frame).decoration as BoxDecoration;

Finder _button(String label) => find.bySemanticsLabel(label);

Future<void> _key(
  WidgetTester tester,
  LogicalKeyboardKey key, {
  List<LogicalKeyboardKey> modifiers = const [],
}) async {
  for (final m in modifiers) {
    await tester.sendKeyDownEvent(m);
  }
  await tester.sendKeyEvent(key);
  for (final m in modifiers.reversed) {
    await tester.sendKeyUpEvent(m);
  }
  await tester.pump();
}

void main() {
  setUpAll(loadMaterialIcons);

  group('wymiary (§3.3)', () {
    testWidgets('desktop: ramka 90, pole 52, pasek 36', (tester) async {
      await _pump(tester);
      expect(tester.getSize(_frame), const Size(600, 90));
      expect(tester.getSize(find.byType(TextField)).height, 52);
      final d = _frameDecoration(tester);
      expect(d.borderRadius, BorderRadius.circular(4));
      expect((d.border! as Border).top.width, 1);
    });

    testWidgets('dotyk: pole 48, obszar przycisków 48', (tester) async {
      await _pump(tester, profile: RcInputProfile.touch);
      expect(tester.getSize(find.byType(TextField)).height, 48);
      expect(tester.getSize(_button('Send')).height, 48);
    });

    testWidgets('pole rośnie z tekstem do composerMaxHeight', (tester) async {
      final h = await _pump(tester);
      h.controller.text = 'a\nb\nc';
      await tester.pump();
      // Trzy linie po 20 i po 16 odstępu.
      expect(tester.getSize(find.byType(TextField)).height, 92);
      h.controller.text = List.filled(30, 'linia').join('\n');
      await tester.pump();
      expect(tester.getSize(find.byType(TextField)).height, 200);
      expect(tester.takeException(), isNull);
    });
  });

  group('pasek akcji', () {
    testWidgets('szeroki: całe formatowanie', (tester) async {
      await _pump(tester);
      for (final label in [
        'Emoji',
        'Bold',
        'Italic',
        'Strikethrough',
        'Inline code',
        'Multi-line code',
        'Bulleted list',
        'Numbered list',
        'Link',
        'Attach',
      ]) {
        expect(_button(label), findsOneWidget, reason: label);
      }
      expect(_button('More formatting'), findsNothing);
    });

    testWidgets('wąski: pogrubienie i ⋯ z resztą w menu', (tester) async {
      final h = await _pump(tester, width: 320, text: 'abc');
      expect(_button('Bold'), findsOneWidget);
      expect(_button('Italic'), findsNothing);
      expect(_button('Attach'), findsOneWidget);

      h.controller.selection = const TextSelection(
        baseOffset: 0,
        extentOffset: 3,
      );
      await tester.tap(_button('More formatting'));
      await tester.pumpAndSettle();
      for (final label in [
        'Italic',
        'Strikethrough',
        'Inline code',
        'Multi-line code',
        'Bulleted list',
        'Numbered list',
        'Link',
      ]) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      await tester.tap(find.text('Italic'));
      await tester.pumpAndSettle();
      expect(h.controller.text, '_abc_');
      expect(
        h.controller.selection,
        const TextSelection(baseOffset: 1, extentOffset: 4),
      );
      expect(h.focusNode.hasFocus, isTrue);
    });

    testWidgets('najwęższy: całe formatowanie w ⋯, akcje zostają na pasku', (
      tester,
    ) async {
      final h = await _pump(
        tester,
        width: 240,
        text: 'abc',
        profile: RcInputProfile.touch,
      );
      expect(_button('Bold'), findsNothing);
      expect(_button('Attach'), findsOneWidget);
      expect(tester.getRect(_button('Attach')).right, lessThan(240));

      h.controller.selection = const TextSelection(
        baseOffset: 0,
        extentOffset: 3,
      );
      await tester.tap(_button('More formatting'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bold'));
      await tester.pumpAndSettle();
      expect(h.controller.text, '*abc*');
    });

    testWidgets('KaTeX tylko z onKatex, na końcu formatowania', (tester) async {
      await _pump(tester);
      expect(_button('KaTeX'), findsNothing);
      var katex = 0;
      await _pump(tester, width: 700, onKatex: () => katex++);
      expect(
        tester.getCenter(_button('KaTeX')).dx,
        greaterThan(tester.getCenter(_button('Link')).dx),
      );
      expect(
        tester.getCenter(_button('KaTeX')).dx,
        lessThan(tester.getCenter(_button('Attach')).dx),
      );
      await tester.tap(_button('KaTeX'));
      expect(katex, 1);
    });

    testWidgets('wąski: KaTeX w menu ⋯', (tester) async {
      var katex = 0;
      await _pump(tester, width: 320, onKatex: () => katex++);
      await tester.tap(_button('More formatting'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('KaTeX'));
      await tester.pumpAndSettle();
      expect(katex, 1);
    });

    testWidgets('link z onLink pyta rodzica zamiast wstawiać []()', (
      tester,
    ) async {
      var asked = 0;
      final h = await _pump(tester, text: 'abc', onLink: () => asked++);
      await tester.tap(_button('Link'));
      await tester.pump();
      expect(asked, 1);
      expect(h.controller.text, 'abc');
    });

    testWidgets('nagrywanie: zamiast pola, formatowanie i skróty nieaktywne', (
      tester,
    ) async {
      final h = await _pump(
        tester,
        text: 'abc',
        recorder: const SizedBox(height: 52, child: Text('00:03')),
        toolbarEnabled: false,
      );
      expect(find.byType(TextField), findsNothing);
      expect(find.text('00:03'), findsOneWidget);
      await tester.tap(_button('Bold'));
      await tester.pump();
      expect(h.controller.text, 'abc');
      expect(
        tester.getSemantics(_button('Bold')),
        isSemantics(hasEnabledState: true, isEnabled: false),
      );
    });

    testWidgets('przycisk formatowania nie zabiera fokusu polu', (
      tester,
    ) async {
      final h = await _pump(tester, text: 'raz dwa');
      await tester.tap(find.byType(TextField));
      await tester.pump();
      h.controller.selection = const TextSelection(
        baseOffset: 4,
        extentOffset: 7,
      );
      await tester.tap(_button('Bold'));
      await tester.pump();
      expect(h.controller.text, 'raz *dwa*');
      expect(
        h.controller.selection,
        const TextSelection(baseOffset: 5, extentOffset: 8),
      );
      expect(h.focusNode.hasFocus, isTrue);
    });

    testWidgets('wysyłanie aktywne tylko z onSend', (tester) async {
      final semantics = tester.ensureSemantics();
      final h = await _pump(tester);
      expect(
        tester.getSemantics(_button('Send')),
        isSemantics(isButton: true, isEnabled: false),
      );
      h.controller.text = 'cześć';
      await tester.pump();
      expect(
        tester.getSemantics(_button('Send')),
        isSemantics(isButton: true, isEnabled: true),
      );
      await tester.tap(_button('Send'));
      expect(h.sent, ['cześć']);
      semantics.dispose();
    });

    testWidgets('aktywne wysyłanie ma tło primary, nieaktywne szarą ikonę', (
      tester,
    ) async {
      final h = await _pump(tester);
      Icon send() => tester.widget<Icon>(find.byIcon(RcDirectionalIcons.send));
      const p = rcPaletteLight;
      expect(send().color, p.secondary.fontDisabled);
      h.controller.text = 'x';
      await tester.pump();
      expect(send().color, p.primary.font);
      final box = tester.widget<Container>(
        find
            .ancestor(
              of: find.byIcon(RcDirectionalIcons.send),
              matching: find.byType(Container),
            )
            .first,
      );
      expect((box.decoration! as BoxDecoration).color, p.primary.background);
    });
  });

  group('stany', () {
    testWidgets('spoczynek, hover i fokus ramki', (tester) async {
      final h = await _pump(tester);
      const p = rcPaletteLight;
      Color border() => (_frameDecoration(tester).border! as Border).top.color;
      expect(border(), p.strokeLight);
      expect(_frameDecoration(tester).boxShadow, isNull);

      final mouse = await addMouse(tester);
      await mouse.moveTo(tester.getCenter(find.byType(TextField)));
      await tester.pump();
      expect(border(), p.strokeDark);
      await mouse.moveTo(const Offset(1000, 800));
      await tester.pump();

      h.focusNode.requestFocus();
      await tester.pump();
      expect(border(), p.strokeHighlight);
      final ring = _frameDecoration(tester).boxShadow!.single;
      expect(ring.color, p.shadowHighlight);
      expect(ring.spreadRadius, 2);
    });

    testWidgets('wysoki kontrast: ramka w spoczynku strokeDark', (
      tester,
    ) async {
      await _pump(tester, theme: 'high-contrast');
      expect(
        (_frameDecoration(tester).border! as Border).top.color,
        rcPaletteHighContrast.strokeDark,
      );
    });

    testWidgets('edycja: znacznik, podpowiedź, tło i anulowanie', (
      tester,
    ) async {
      final h = await _pump(tester, editing: true, text: 'stara');
      expect(find.text('Editing message'), findsOneWidget);
      expect(find.text('esc to cancel · enter to save'), findsOneWidget);
      final field = tester.widget<ColoredBox>(
        find
            .ancestor(
              of: find.byType(TextField),
              matching: find.byType(ColoredBox),
            )
            .first,
      );
      expect(field.color, rcPaletteLight.statusBackgroundWarning2);
      await tester.tap(find.text('Cancel'));
      expect(h.cancelled, 1);
    });

    testWidgets('edycja na dotyku bez podpowiedzi klawiszy', (tester) async {
      await _pump(tester, editing: true, profile: RcInputProfile.touch);
      expect(find.text('Editing message'), findsOneWidget);
      expect(find.text('esc to cancel · enter to save'), findsNothing);
    });

    testWidgets('blokada: ramka z powodem zamiast pola', (tester) async {
      await _pump(tester, blockedReason: 'Ten pokój jest tylko do odczytu.');
      expect(find.byType(TextField), findsNothing);
      expect(find.text('Ten pokój jest tylko do odczytu.'), findsOneWidget);
      expect(_button('Send'), findsNothing);
    });

    testWidgets('licznik dopiero po przekroczeniu limitu (bez spacji)', (
      tester,
    ) async {
      final h = await _pump(tester, maxLength: 5, text: '  12345  ');
      expect(find.text('5 / 5'), findsNothing);
      h.controller.text = '123456';
      await tester.pump();
      final counter = tester.widget<Text>(find.text('6 / 5'));
      expect(counter.style!.color, rcPaletteLight.fontDanger);
    });

    testWidgets('cytat nad ramką, załączniki między polem a paskiem', (
      tester,
    ) async {
      await _pump(
        tester,
        quote: const Text('cytat'),
        attachments: const Text('plik.pdf'),
      );
      final quote = tester.getRect(find.text('cytat'));
      final field = tester.getRect(find.byType(TextField));
      final file = tester.getRect(find.text('plik.pdf'));
      final bold = tester.getRect(_button('Bold'));
      expect(quote.bottom, lessThanOrEqualTo(tester.getRect(_frame).top));
      expect(file.top, greaterThanOrEqualTo(field.bottom));
      expect(file.bottom, lessThanOrEqualTo(bold.top));
    });
  });

  group('klawiatura', () {
    testWidgets('desktop: Enter wysyła, Shift+Enter daje nową linię', (
      tester,
    ) async {
      final h = await _pump(tester, text: 'raz');
      h.focusNode.requestFocus();
      await tester.pump();
      await _key(
        tester,
        LogicalKeyboardKey.enter,
        modifiers: [LogicalKeyboardKey.shiftLeft],
      );
      expect(h.controller.text, 'raz\n');
      expect(h.sent, isEmpty);
      await tester.enterText(find.byType(TextField), 'raz\ndwa');
      await _key(tester, LogicalKeyboardKey.enter);
      expect(h.sent, ['raz\ndwa']);
      expect(h.controller.text, 'raz\ndwa');
    });

    // Kursor schodzi o linię poniżej widocznej części pełnego pola.
    for (final (name, action) in [
      (
        'Shift+Enter',
        (WidgetTester tester) => _key(
          tester,
          LogicalKeyboardKey.enter,
          modifiers: [LogicalKeyboardKey.shiftLeft],
        ),
      ),
      (
        'blok kodu',
        (WidgetTester tester) => tester.tap(_button('Multi-line code')),
      ),
    ]) {
      testWidgets('$name w pełnym polu przewija do kursora', (tester) async {
        final h = await _pump(
          tester,
          text: List.filled(30, 'linia').join('\n'),
        );
        h.focusNode.requestFocus();
        await tester.pumpAndSettle();
        final scroll = tester
            .state<ScrollableState>(
              find.descendant(
                of: find.byType(TextField),
                matching: find.byType(Scrollable),
              ),
            )
            .position;
        final before = scroll.pixels;
        expect(before, scroll.maxScrollExtent);
        await action(tester);
        await tester.pumpAndSettle();
        expect(h.controller.text, contains('linia\n'));
        expect(scroll.pixels, greaterThan(before));
      });
    }

    testWidgets('desktop: Enter bez treści nic nie wstawia', (tester) async {
      final h = await _pump(tester, text: ' ');
      h.focusNode.requestFocus();
      await tester.pump();
      await _key(tester, LogicalKeyboardKey.enter);
      expect(h.sent, isEmpty);
      expect(h.controller.text, ' ');
    });

    testWidgets('dotyk: Enter nie wysyła', (tester) async {
      final h = await _pump(tester, text: 'raz', profile: RcInputProfile.touch);
      h.focusNode.requestFocus();
      await tester.pump();
      await _key(tester, LogicalKeyboardKey.enter);
      expect(h.sent, isEmpty);
    });

    testWidgets('sendOnEnter nadpisuje profil', (tester) async {
      final h = await _pump(tester, text: 'raz', sendOnEnter: false);
      h.focusNode.requestFocus();
      await tester.pump();
      await _key(tester, LogicalKeyboardKey.enter);
      expect(h.sent, isEmpty);
    });

    testWidgets('Enter w trakcie składania znaków (IME) nie wysyła', (
      tester,
    ) async {
      final h = await _pump(tester);
      h.focusNode.requestFocus();
      await tester.pump();
      h.controller.value = const TextEditingValue(
        text: 'にほ',
        selection: TextSelection.collapsed(offset: 2),
        composing: TextRange(start: 0, end: 2),
      );
      await tester.pump();
      await _key(tester, LogicalKeyboardKey.enter);
      expect(h.sent, isEmpty);
      expect(h.controller.text, 'にほ');

      h.controller.value = h.controller.value.copyWith(
        composing: TextRange.empty,
      );
      await tester.pump();
      await _key(tester, LogicalKeyboardKey.enter);
      expect(h.sent, ['にほ']);
    });

    testWidgets('strzałka w górę tylko w pustym polu', (tester) async {
      final h = await _pump(tester);
      h.focusNode.requestFocus();
      await tester.pump();
      await _key(tester, LogicalKeyboardKey.arrowUp);
      expect(h.editLast, 1);
      h.controller.text = 'x';
      await tester.pump();
      await _key(tester, LogicalKeyboardKey.arrowUp);
      expect(h.editLast, 1);
    });

    testWidgets('Esc anuluje tylko edycję', (tester) async {
      final h = await _pump(tester, editing: true, text: 'abc');
      h.focusNode.requestFocus();
      await tester.pump();
      await _key(tester, LogicalKeyboardKey.escape);
      expect(h.cancelled, 1);

      final other = await _pump(tester, text: 'abc');
      other.focusNode.requestFocus();
      await tester.pump();
      await _key(tester, LogicalKeyboardKey.escape);
      expect(other.cancelled, 0);
    });

    for (final (platform, modifier) in [
      (TargetPlatform.linux, LogicalKeyboardKey.controlLeft),
      (TargetPlatform.windows, LogicalKeyboardKey.controlLeft),
      (TargetPlatform.macOS, LogicalKeyboardKey.metaLeft),
    ]) {
      testWidgets('${platform.name}: skróty B, I i Shift+X', (tester) async {
        debugDefaultTargetPlatformOverride = platform;
        final h = await _pump(tester, text: 'abc');
        h.focusNode.requestFocus();
        await tester.pump();
        h.controller.selection = const TextSelection(
          baseOffset: 0,
          extentOffset: 3,
        );
        await _key(tester, LogicalKeyboardKey.keyB, modifiers: [modifier]);
        expect(h.controller.text, '*abc*');
        await _key(tester, LogicalKeyboardKey.keyI, modifiers: [modifier]);
        expect(h.controller.text, '*_abc_*');
        await _key(
          tester,
          LogicalKeyboardKey.keyX,
          modifiers: [modifier, LogicalKeyboardKey.shiftLeft],
        );
        expect(h.controller.text, '*_~abc~_*');
        await _key(tester, LogicalKeyboardKey.keyB, modifiers: [modifier]);
        // Pogrubienie zdejmuje się tylko wokół zaznaczenia.
        expect(h.controller.text, '*_~*abc*~_*');
        expect(
          h.controller.selection,
          const TextSelection(baseOffset: 4, extentOffset: 7),
        );
        debugDefaultTargetPlatformOverride = null;
      });
    }

    group('Linux: Enter przez metodę wprowadzania', () {
      // GTK wysyła klawisz do aplikacji, zanim przyśle jego tekst: Enter dociera, gdy w polu
      // nie ma jeszcze ostatnich liter. Akcja pola przychodzi po nich.
      Future<_Harness> pumpLinux(
        WidgetTester tester, {
        String text = '',
      }) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.linux;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        final controller = TextEditingController(text: text);
        addTearDown(controller.dispose);
        final h = _Harness(controller, testFocusNode());
        await tester.pumpWidget(
          rcApp(
            goldenTheme('light', RcInputProfile.desktop),
            SizedBox(
              width: 600,
              child: RcComposer(
                controller: controller,
                focusNode: h.focusNode,
                labels: composerLabels,
                placeholder: 'Message #general',
                onSend: () => h.sent.add(controller.text),
                canSend: text.isNotEmpty,
              ),
            ),
          ),
        );
        h.focusNode.requestFocus();
        await tester.pump();
        return h;
      }

      testWidgets(
        'akcja pola nie restartuje połączenia z metodą wprowadzania',
        (tester) async {
          final h = await pumpLinux(tester, text: 'raz');
          expect(
            tester.testTextInput.setClientArgs!['inputAction'],
            'TextInputAction.unspecified',
          );
          await tester.sendKeyEvent(LogicalKeyboardKey.enter);
          tester.testTextInput.log.clear();
          await tester.testTextInput.receiveAction(TextInputAction.unspecified);
          await tester.pump();
          expect(h.sent, ['raz']);
          // Nowy klient gubi litery, które metoda wprowadzania już przyjęła.
          expect(
            tester.testTextInput.log.map((c) => c.method),
            isNot(contains('TextInput.setClient')),
          );
          debugDefaultTargetPlatformOverride = null;
        },
      );

      testWidgets('Enter przed tekstem ostatnich liter wysyła całość', (
        tester,
      ) async {
        final h = await pumpLinux(tester);
        tester.testTextInput.updateEditingValue(
          const TextEditingValue(
            text: 'ra',
            selection: TextSelection.collapsed(offset: 2),
          ),
        );
        // Klawisz idzie dalej, do metody wprowadzania.
        expect(await tester.sendKeyEvent(LogicalKeyboardKey.enter), isFalse);
        expect(h.sent, isEmpty);
        // Bez nowej klatki: przycisk jest jeszcze nieaktywny, a wysłać trzeba.
        tester.testTextInput.updateEditingValue(
          const TextEditingValue(
            text: 'raz',
            selection: TextSelection.collapsed(offset: 3),
          ),
        );
        await tester.testTextInput.receiveAction(TextInputAction.unspecified);
        expect(h.sent, ['raz']);
        debugDefaultTargetPlatformOverride = null;
      });

      testWidgets('Shift+Enter wstawia nową linię za ostatnią literą', (
        tester,
      ) async {
        final h = await pumpLinux(tester, text: 'r');
        await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
        expect(await tester.sendKeyEvent(LogicalKeyboardKey.enter), isFalse);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
        tester.testTextInput.updateEditingValue(
          const TextEditingValue(
            text: 'raz',
            selection: TextSelection.collapsed(offset: 3),
          ),
        );
        await tester.testTextInput.receiveAction(TextInputAction.unspecified);
        expect(h.controller.text, 'raz\n');
        expect(h.sent, isEmpty);
        // Następny Enter bez modyfikatora znów wysyła.
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.testTextInput.receiveAction(TextInputAction.unspecified);
        expect(h.sent, ['raz\n']);
        debugDefaultTargetPlatformOverride = null;
      });

      testWidgets('litery wpisane zaraz po nowej linii zostają za nią', (
        tester,
      ) async {
        final h = await pumpLinux(tester);
        void update(String text) => tester.testTextInput.updateEditingValue(
          TextEditingValue(
            text: text,
            selection: TextSelection.collapsed(offset: text.length),
          ),
        );
        update('raz');
        await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
        await tester.testTextInput.receiveAction(TextInputAction.unspecified);
        expect(h.controller.text, 'raz\n');
        // Metoda wprowadzania nie zna jeszcze nowej linii.
        update('razd');
        update('razdw');
        expect(h.controller.text, 'raz\ndw');
        // Już ją zna.
        update('raz\ndwa');
        expect(h.controller.text, 'raz\ndwa');
        update('raz\ndwa!');
        expect(h.controller.text, 'raz\ndwa!');
        debugDefaultTargetPlatformOverride = null;
      });

      testWidgets(
        'litera dopisana do tekstu przeniesionego przez pole zostaje',
        (tester) async {
          final h = await pumpLinux(tester);
          void update(String text) => tester.testTextInput.updateEditingValue(
            TextEditingValue(
              text: text,
              selection: TextSelection.collapsed(offset: text.length),
            ),
          );
          update('raz');
          await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
          await tester.sendKeyEvent(LogicalKeyboardKey.enter);
          await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
          await tester.testTextInput.receiveAction(TextInputAction.unspecified);
          update('razk');
          update('razko');
          expect(h.controller.text, 'raz\nko');
          // Metoda wprowadzania przyjęła „raz⏎k” od pola, ale nie „raz⏎ko”.
          update('raz\nkn');
          expect(h.controller.text, 'raz\nkon');
          // Pole wyczyszczone z pominięciem formatera też jest punktem wyjścia.
          h.controller.clear();
          await tester.pump();
          update('raz\nkonx');
          expect(h.controller.text, 'x');
          update('y');
          expect(h.controller.text, 'xy');
          debugDefaultTargetPlatformOverride = null;
        },
      );

      testWidgets('Enter w trakcie składania znaków zostaje metodzie', (
        tester,
      ) async {
        final h = await pumpLinux(tester);
        h.controller.value = const TextEditingValue(
          text: 'にほ',
          selection: TextSelection.collapsed(offset: 2),
          composing: TextRange(start: 0, end: 2),
        );
        await tester.pump();
        expect(await tester.sendKeyEvent(LogicalKeyboardKey.enter), isFalse);
        expect(h.sent, isEmpty);
        expect(h.controller.text, 'にほ');
        debugDefaultTargetPlatformOverride = null;
      });

      group('Enter zjedzone przez metodę wprowadzania', () {
        // Enter dotarł, zanim pole dostało składane znaki; metoda wprowadzania zatwierdziła
        // nim składanie i akcji pola nie przysłała.
        Future<void> enter(WidgetTester tester, {bool shift = false}) async {
          if (shift) {
            await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
          }
          expect(await tester.sendKeyEvent(LogicalKeyboardKey.enter), isFalse);
          if (shift) await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
        }

        void compose(WidgetTester tester, String text) {
          tester.testTextInput.updateEditingValue(
            TextEditingValue(
              text: text,
              selection: TextSelection.collapsed(offset: text.length),
              composing: TextRange(start: 0, end: text.length),
            ),
          );
          tester.testTextInput.updateEditingValue(
            TextEditingValue(
              text: text,
              selection: TextSelection.collapsed(offset: text.length),
            ),
          );
        }

        testWidgets('potem Shift+Enter łamie linię', (tester) async {
          final h = await pumpLinux(tester);
          await enter(tester);
          compose(tester, 'hqi');
          await enter(tester, shift: true);
          await tester.testTextInput.receiveAction(TextInputAction.unspecified);
          expect(h.sent, isEmpty);
          expect(h.controller.text, 'hqi\n');
          debugDefaultTargetPlatformOverride = null;
        });

        testWidgets('po Shift+Enter Enter wysyła', (tester) async {
          final h = await pumpLinux(tester);
          await enter(tester, shift: true);
          compose(tester, 'hqi');
          await enter(tester);
          await tester.testTextInput.receiveAction(TextInputAction.unspecified);
          expect(h.sent, ['hqi']);
          expect(h.controller.text, 'hqi');
          debugDefaultTargetPlatformOverride = null;
        });

        testWidgets(
          'Shift+Enter po składaniu zatwierdzonym innym klawiszem łamie linię',
          (tester) async {
            final h = await pumpLinux(tester);
            // Składanie zatwierdziła spacja, a Shift+Enter dostaje akcję.
            await enter(tester, shift: true);
            compose(tester, 'hqi');
            await tester.testTextInput.receiveAction(
              TextInputAction.unspecified,
            );
            expect(h.sent, isEmpty);
            expect(h.controller.text, 'hqi\n');
            debugDefaultTargetPlatformOverride = null;
          },
        );
      });

      group('Enter oddany drugi raz przez metodę wprowadzania', () {
        // IBus i Fcitx bez przechwytywania klawiszy oddają nieobsłużony klawisz drugi raz
        // (to samo zdarzenie GDK, ten sam czas), a akcję pola przysyłają raz.

        /// Enter z czasem [stamp] (symulator daje wszystkim zdarzeniom czas zero).
        Future<void> enterAt(WidgetTester tester, Duration stamp) async {
          for (final down in [true, false]) {
            // Tędy silnik przekazuje zdarzenie klawisza (przed wiadomością kanału).
            tester.binding.platformDispatcher.onKeyData!(
              ui.KeyData(
                type: down ? ui.KeyEventType.down : ui.KeyEventType.up,
                physical: PhysicalKeyboardKey.enter.usbHidUsage,
                logical: LogicalKeyboardKey.enter.keyId,
                timeStamp: stamp,
                character: null,
                synthesized: false,
              ),
            );
            await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
              SystemChannels.keyEvent.name,
              SystemChannels.keyEvent.codec.encodeMessage(
                KeyEventSimulator.getKeyData(
                  LogicalKeyboardKey.enter,
                  platform: 'linux',
                  isDown: down,
                ),
              ),
              (_) {},
            );
          }
        }

        testWidgets('kopia Enter nie zostaje w kolejce', (tester) async {
          final h = await pumpLinux(tester, text: 'x');
          await enterAt(tester, const Duration(milliseconds: 10));
          await enterAt(tester, const Duration(milliseconds: 10));
          await tester.testTextInput.receiveAction(TextInputAction.unspecified);
          expect(h.sent, ['x']);
          await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
          await enterAt(tester, const Duration(milliseconds: 400));
          await enterAt(tester, const Duration(milliseconds: 400));
          await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
          await tester.testTextInput.receiveAction(TextInputAction.unspecified);
          expect(h.sent, ['x']);
          expect(h.controller.text, 'x\n');
          debugDefaultTargetPlatformOverride = null;
        });

        testWidgets('dwa szybkie Enter z różnym czasem czekają oba', (
          tester,
        ) async {
          final h = await pumpLinux(tester, text: 'x');
          await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
          await enterAt(tester, const Duration(milliseconds: 10));
          await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
          await enterAt(tester, const Duration(milliseconds: 11));
          await tester.testTextInput.receiveAction(TextInputAction.unspecified);
          expect(h.controller.text, 'x\n');
          await tester.testTextInput.receiveAction(TextInputAction.unspecified);
          expect(h.sent, ['x\n']);
          debugDefaultTargetPlatformOverride = null;
        });
      });

      testWidgets('dotyk: Enter to nowa linia metody wprowadzania', (
        tester,
      ) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.linux;
        final h = await _pump(
          tester,
          text: 'raz',
          profile: RcInputProfile.touch,
        );
        h.focusNode.requestFocus();
        await tester.pump();
        expect(
          tester.testTextInput.setClientArgs!['inputAction'],
          'TextInputAction.newline',
        );
        await _key(tester, LogicalKeyboardKey.enter);
        expect(h.sent, isEmpty);
        debugDefaultTargetPlatformOverride = null;
      });
    });

    testWidgets('Enter woła onSend także przy nieaktywnym przycisku', (
      tester,
    ) async {
      final controller = TextEditingController();
      addTearDown(controller.dispose);
      final node = testFocusNode();
      var sent = 0;
      await tester.pumpWidget(
        rcApp(
          goldenTheme('light', RcInputProfile.desktop),
          SizedBox(
            width: 600,
            child: RcComposer(
              controller: controller,
              focusNode: node,
              labels: composerLabels,
              placeholder: 'Message #general',
              onSend: () => sent++,
              canSend: false,
            ),
          ),
        ),
      );
      expect(
        tester.getSemantics(_button('Send')),
        isSemantics(isButton: true, isEnabled: false),
      );
      node.requestFocus();
      await tester.pump();
      await _key(tester, LogicalKeyboardKey.enter);
      expect(sent, 1);
    });

    testWidgets('Tab przechodzi z pola do przycisków paska', (tester) async {
      final h = await _pump(tester, text: 'x');
      h.focusNode.requestFocus();
      await tester.pump();
      await _key(tester, LogicalKeyboardKey.tab);
      expect(h.focusNode.hasFocus, isFalse);
      final focused = FocusManager.instance.primaryFocus!.context!;
      expect(
        find.ancestor(
          of: find.byElementPredicate((e) => e == focused),
          matching: find.byType(RcComposer),
        ),
        findsOneWidget,
      );
    });
  });

  group('semantyka', () {
    testWidgets('pole z etykietą, przyciski z nazwami', (tester) async {
      final semantics = tester.ensureSemantics();
      await _pump(tester);
      expect(
        tester.getSemantics(find.byType(TextField)),
        isSemantics(label: 'Message #general', isTextField: true),
      );
      for (final label in ['Bold', 'Link', 'Send', 'Emoji']) {
        expect(
          tester.getSemantics(_button(label)),
          isSemantics(label: label, isButton: true),
        );
      }
      semantics.dispose();
    });

    testWidgets('licznik i blokada są ogłaszane', (tester) async {
      final semantics = tester.ensureSemantics();
      await _pump(tester, maxLength: 1, text: 'abc');
      expect(
        tester.getSemantics(find.text('3 / 1')),
        isSemantics(isLiveRegion: true),
      );
      await _pump(tester, blockedReason: 'Zablokowano');
      expect(
        tester.getSemantics(find.text('Zablokowano')),
        isSemantics(isLiveRegion: true),
      );
      semantics.dispose();
    });
  });

  group('skala tekstu i wąskie okno', () {
    for (final profile in RcInputProfile.values) {
      for (final scale in [1.5, 2.0]) {
        testWidgets('${profile.name}, skala $scale, szer. 320', (tester) async {
          await _pump(
            tester,
            profile: profile,
            width: 320,
            textScale: scale,
            editing: true,
            maxLength: 3,
            text: 'bardzo długi tekst wiadomości',
          );
          expect(tester.takeException(), isNull);
          await _pump(
            tester,
            profile: profile,
            width: 320,
            textScale: scale,
            blockedReason: List.filled(6, 'Nie możesz tu pisać.').join(' '),
          );
          expect(tester.takeException(), isNull);
        });
      }
    }

    testWidgets('pasek przewija się, gdy nawet wąski wariant się nie mieści', (
      tester,
    ) async {
      await _pump(tester, width: 160, profile: RcInputProfile.touch);
      expect(tester.takeException(), isNull);
      expect(
        find.descendant(
          of: find.byType(RcComposer),
          matching: find.byType(SingleChildScrollView),
        ),
        findsOneWidget,
      );
    });
  });
}
