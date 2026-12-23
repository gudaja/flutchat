// Układ od prawej do lewej (I18N-03): komponenty, kierunek akapitów
// wiadomości i wstawki od lewej.
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/md.dart';
import 'package:rc_ui/rc_ui.dart';

import 'components/podstawy_support.dart';
import 'message/support.dart';

const _rtl = TextDirection.rtl;
const _ltr = TextDirection.ltr;

Widget _dir(TextDirection direction, Widget child) =>
    Directionality(textDirection: direction, child: child);

/// Treść wiadomości w kierunku [direction].
Future<void> _pumpBody(
  WidgetTester tester,
  List<MdBlock> blocks, {
  TextDirection direction = _ltr,
  RcMessageBodyOptions? options,
}) => tester.pumpWidget(
  messageApp(
    _dir(
      direction,
      RcMessageBody(blocks: blocks, options: options ?? testOptions()),
    ),
  ),
);

/// Akapit (RenderParagraph) z tekstem zawierającym [text].
RenderParagraph _paragraph(WidgetTester tester, String text) => tester
    .renderObjectList<RenderParagraph>(find.byType(RichText))
    .firstWhere((p) => p.text.toPlainText().contains(text));

void main() {
  group('pierwszy silny znak', () {
    test('kierunek jak dir="auto"', () {
      expect(rcFirstStrongDirection('שלום world'), _rtl);
      expect(rcFirstStrongDirection('مرحبا'), _rtl);
      expect(rcFirstStrongDirection('Ala ma کتاب'), _ltr);
      expect(rcFirstStrongDirection('Żółć'), _ltr);
      expect(rcFirstStrongDirection('Привет'), _ltr);
      expect(rcFirstStrongDirection('日本語'), _ltr);
      // Cyfry, znaki przestankowe, emoji i cyfry arabskie nie są silne.
      expect(rcFirstStrongDirection('123, (!) 🙂 ٣٤ — שלום'), _rtl);
      expect(rcFirstStrongDirection('42 :) 🙂'), isNull);
      expect(rcFirstStrongDirection(''), isNull);
      // Treść izolowana (jak element z własnym dir) jest pomijana.
      expect(rcFirstStrongDirection('\u2066abc\u2069 שלום'), _rtl);
    });

    test('nazwa jako wstawka tylko przy znakach przeciwnego kierunku', () {
      expect(rcBidiIsolate('anna_k (1)', _ltr), 'anna_k (1)');
      expect(rcBidiIsolate('אנה', _rtl), 'אנה');
      expect(rcBidiIsolate('anna_k (1)', _rtl), '\u2068anna_k (1)\u2069');
      expect(rcBidiIsolate('אנה 2', _ltr), '\u2068אנה 2\u2069');
      expect(rcLtrIsolate('a.pl/x', _ltr), 'a.pl/x');
      expect(rcLtrIsolate('a.pl/x', _rtl), '\u2066a.pl/x\u2069');
    });
  });

  group('akapit wiadomości: kierunek z pierwszego silnego znaku', () {
    testWidgets('hebrajski akapit w interfejsie od lewej jest od prawej', (
      tester,
    ) async {
      await _pumpBody(tester, const [
        MdParagraph([MdText('שלום לכולם')]),
        MdParagraph([MdText('Dzień dobry')]),
        MdParagraph([MdText('42 🙂')]),
      ]);
      expect(_paragraph(tester, 'שלום').textDirection, _rtl);
      expect(_paragraph(tester, 'Dzień').textDirection, _ltr);
      expect(_paragraph(tester, '42').textDirection, _ltr);
      // Tekst od prawej stoi przy prawej krawędzi treści.
      final body = tester.getRect(find.byType(RcMessageBody));
      final hebrew = _paragraph(tester, 'שלום');
      final box = hebrew.getBoxesForSelection(
        const TextSelection(baseOffset: 0, extentOffset: 4),
      );
      final right = hebrew.localToGlobal(Offset(box.first.right, 0)).dx;
      expect(right, closeTo(body.right, 1));
    });

    testWidgets('łaciński akapit w interfejsie od prawej jest od lewej, '
        'akapit bez silnego znaku idzie za otoczeniem', (tester) async {
      await _pumpBody(tester, direction: _rtl, const [
        MdParagraph([MdText('Hello')]),
        MdParagraph([MdText('42 🙂')]),
        MdHeading(2, [MdText('مرحبا')]),
      ]);
      expect(_paragraph(tester, 'Hello').textDirection, _ltr);
      expect(_paragraph(tester, '42').textDirection, _rtl);
      expect(_paragraph(tester, 'مرحبا').textDirection, _rtl);
    });

    testWidgets('adres w akapicie od prawej jest wstawką od lewej; '
        'link dostaje adres bez znaków izolacji', (tester) async {
      final taps = <String>[];
      final url = Uri.parse('https://example.com/a?b=1');
      await _pumpBody(tester, [
        MdParagraph([const MdText('ראה '), MdLink(url.toString(), const [])]),
      ], options: testOptions(onLinkTap: taps.add));
      final text = _paragraph(tester, 'ראה').text.toPlainText();
      expect(text, 'ראה \u2066$url\u2069');
      await tester.tapOnText(find.textRange.ofSubstring('example'));
      expect(taps, [url.toString()]);
    });

    testWidgets('kod w linii i blok kodu zawsze od lewej', (tester) async {
      await _pumpBody(tester, direction: _rtl, const [
        MdParagraph([MdText('קוד '), MdInlineCode('a = b;')]),
        MdCode([MdCodeLine('x = 1;')]),
      ]);
      expect(_paragraph(tester, 'a = b;').textDirection, _ltr);
      expect(_paragraph(tester, 'x = 1;').textDirection, _ltr);
      // Kod bloku stoi przy lewej krawędzi bloku, przycisk kopiowania po prawej.
      final block = tester.getRect(find.byType(RcCodeBlock));
      final code = tester.getRect(
        find.descendant(
          of: find.byType(RcCodeBlock),
          matching: find.byType(SingleChildScrollView),
        ),
      );
      expect(code.left, lessThan(block.left + 2));
      final copy = tester.getRect(find.bySemanticsLabel(testLabels.copyCode));
      expect(copy.center.dx, greaterThan(block.center.dx));
    });

    testWidgets('punkt listy po arabsku ma znacznik po prawej', (tester) async {
      await _pumpBody(tester, const [
        MdUnorderedList([
          MdListItem([MdText('مرحبا')]),
          MdListItem([MdText('Cześć')]),
        ]),
      ]);
      final arabic = tester.getRect(find.textContaining('مرحبا'));
      final latin = tester.getRect(find.textContaining('Cześć'));
      final markers = tester
          .widgetList<Text>(find.byType(Text))
          .where((t) => t.data == '•' || t.data == '◦')
          .map((t) => t.data)
          .toList();
      expect(markers, hasLength(2));
      final first = tester.getRect(find.text(markers.first!).first);
      final second = tester.getRect(find.text(markers.last!).last);
      expect(first.left, greaterThan(arabic.right - 1));
      expect(second.right, lessThan(latin.left + 1));
    });
  });

  group('komponenty od prawej do lewej', () {
    testWidgets('awatar: kropka statusu i wycięcie w lewym dolnym rogu', (
      tester,
    ) async {
      for (final direction in [_ltr, _rtl]) {
        await tester.pumpWidget(
          rcApp(
            RcThemes.light(),
            _dir(
              direction,
              const RcAvatar(
                name: 'alice',
                size: 36,
                presence: RcPresence.online,
              ),
            ),
          ),
        );
        final avatar = tester.getRect(find.byType(RcAvatar));
        final bullet = tester.getRect(find.byType(RcStatusBullet));
        final clip = tester.widget<ClipPath>(
          find.descendant(
            of: find.byType(RcAvatar),
            matching: find.byType(ClipPath),
          ),
        );
        final path = clip.clipper!.getClip(avatar.size);
        final corner = Offset(bullet.width / 2, avatar.height - 2);
        final mirrored = Offset(avatar.width - bullet.width / 2, corner.dy);
        if (direction == _rtl) {
          expect(bullet.left, avatar.left, reason: 'RTL');
          expect(path.contains(corner), isFalse, reason: 'RTL');
          expect(path.contains(mirrored), isTrue, reason: 'RTL');
        } else {
          expect(bullet.right, avatar.right, reason: 'LTR');
          expect(path.contains(corner), isTrue, reason: 'LTR');
          expect(path.contains(mirrored), isFalse, reason: 'LTR');
        }
      }
    });

    testWidgets('pasek serwerów: znacznik aktywnego konta przy początku, '
        'licznik wzmianek przy końcu', (tester) async {
      final labels = RcServerBarLabels(
        add: 'Dodaj',
        mentions: (count) => '$count wzmianki',
        unread: 'nieprzeczytane',
        muted: 'wyciszony',
        offline: 'offline',
        expired: 'wygasła',
      );
      for (final direction in [_ltr, _rtl]) {
        await tester.pumpWidget(
          rcApp(
            RcThemes.light(),
            nav: true,
            _dir(
              direction,
              SizedBox(
                height: 200,
                child: RcServerBar(
                  items: const [
                    RcServerBarItem(id: 'a', name: 'Firma', mentions: 3),
                  ],
                  selectedId: 'a',
                  onSelect: (_) {},
                  labels: labels,
                ),
              ),
            ),
          ),
        );
        final avatar = tester.getRect(find.byType(RcAvatar));
        final badge = tester.getRect(find.byType(RcBadge));
        final indicator = tester.getRect(find.byType(AnimatedContainer));
        if (direction == _rtl) {
          expect(badge.center.dx, lessThan(avatar.center.dx), reason: 'RTL');
          expect(indicator.left, greaterThan(avatar.right), reason: 'RTL');
        } else {
          expect(badge.center.dx, greaterThan(avatar.center.dx));
          expect(indicator.right, lessThan(avatar.left));
        }
      }
    });

    testWidgets('pole adresu i e-maila zawsze od lewej, zwykłe za otoczeniem', (
      tester,
    ) async {
      TextDirection direction(TextInputType? type) {
        final field = find.byWidgetPredicate(
          (w) => w is RcTextField && w.keyboardType == type,
        );
        final editable = find.descendant(
          of: field,
          matching: find.byType(EditableText),
        );
        return tester
            .state<EditableTextState>(editable)
            .renderEditable
            .textDirection;
      }

      await tester.pumpWidget(
        rcApp(
          RcThemes.light(),
          _dir(
            _rtl,
            const SizedBox(
              width: 300,
              child: Column(
                children: [
                  RcTextField(label: 'Adres', keyboardType: TextInputType.url),
                  RcTextField(
                    label: 'E-mail',
                    keyboardType: TextInputType.emailAddress,
                  ),
                  RcTextField(label: 'Imię'),
                ],
              ),
            ),
          ),
        ),
      );
      expect(direction(TextInputType.url), _ltr);
      expect(direction(TextInputType.emailAddress), _ltr);
      expect(direction(null), _rtl);
    });

    testWidgets('nazwy osób i pokoi są wstawkami w układzie od prawej '
        '(„@anna”, nie „anna@”); od lewej bez zmian', (tester) async {
      Future<List<String>> texts(TextDirection direction) async {
        await tester.pumpWidget(
          rcApp(
            RcThemes.light(),
            _dir(
              direction,
              SizedBox(
                width: 400,
                child: Column(
                  children: [
                    const RcMessageTile(
                      name: 'Anna K.',
                      username: '@anna',
                      body: Text('treść'),
                      semanticLabel: 'treść',
                    ),
                    RcRoomTile(title: 'zespół (2)', onTap: () {}),
                    const RcRoomHeader(title: 'zespół (2)'),
                  ],
                ),
              ),
            ),
          ),
        );
        return [
              for (final p in tester.renderObjectList<RenderParagraph>(
                find.byType(RichText),
              ))
                p.text.toPlainText(),
            ]
            .where((t) => t.toLowerCase().contains('ann') || t.contains('zesp'))
            .toList();
      }

      expect(await texts(_ltr), [
        'Anna K.',
        '@anna',
        'zespół (2)',
        'zespół (2)',
      ]);
      expect(await texts(_rtl), [
        '\u2068Anna K.\u2069',
        '\u2068@anna\u2069',
        '\u2068zespół (2)\u2069',
        '\u2068zespół (2)\u2069',
      ]);
    });

    testWidgets('nagłówek grupy: zwinięta strzałka wskazuje koniec wiersza', (
      tester,
    ) async {
      await tester.pumpWidget(
        rcApp(
          RcThemes.light(),
          nav: true,
          _dir(
            _rtl,
            RcRoomGroupHeader(
              title: 'Kanały',
              expanded: false,
              onToggle: () {},
            ),
          ),
        ),
      );
      final icon = find.byIcon(RcDirectionalIcons.chevronRight);
      expect(icon, findsOneWidget);
      expect(
        find.descendant(of: icon, matching: find.byType(Transform)),
        findsOneWidget,
      );
    });
  });
}
