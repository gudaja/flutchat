import 'dart:ui' show Tristate;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import '../support/golden_matrix.dart';
import 'nav_support.dart';
import 'podstawy_support.dart';

Finder get _visual => find
    .descendant(of: find.byType(RcRoomTile), matching: find.byType(Container))
    .first;

BoxDecoration _decoration(WidgetTester tester) =>
    tester.widget<Container>(_visual).decoration! as BoxDecoration;

TextStyle _titleStyle(WidgetTester tester, String title) =>
    tester.widget<Text>(find.text(title)).textSpan!.style!;

/// Pierścień fokusu to jedyny `foregroundPainter` w wierszu.
bool _ringVisible(WidgetTester tester) => tester
    .widgetList<CustomPaint>(
      find.descendant(
        of: find.byType(RcRoomTile),
        matching: find.byType(CustomPaint),
      ),
    )
    .any((paint) => paint.foregroundPainter != null);

RcRoomTile _tile({
  RcRoomTileDensity density = RcRoomTileDensity.medium,
  VoidCallback? onTap,
  bool unread = false,
  bool selected = false,
  String? badge,
  String? preview = 'Ty: cześć',
  String? time = '12:30',
  RcPresence? presence,
  String? avatarName = 'general',
  String? semanticLabel,
  FocusNode? focusNode,
}) => RcRoomTile(
  title: 'general',
  onTap: onTap ?? () {},
  density: density,
  icon: RcIcons.hash,
  presence: presence,
  avatarName: avatarName,
  preview: preview,
  time: time,
  unread: unread,
  selected: selected,
  badge: badge,
  badgeVariant: badge == null
      ? RcBadgeVariant.secondary
      : RcBadgeVariant.danger,
  semanticLabel: semanticLabel,
  focusNode: focusNode,
);

Widget _app(
  Widget tile, {
  RcThemeBundle? theme,
  double textScale = 1,
  double width = 280,
}) => rcApp(
  theme ?? RcThemes.light(),
  SizedBox(width: width, child: tile),
  textScale: textScale,
);

void main() {
  group('wymiary (§3.2)', () {
    for (final (profile, heights, avatars, padding) in [
      (RcInputProfile.desktop, [28.0, 36.0, 44.0], [20.0, 28.0, 36.0], 12.0),
      (RcInputProfile.touch, [52.0, 64.0, 76.0], [36.0, 36.0, 36.0], 16.0),
    ]) {
      testWidgets('${profile.name}: wysokości, awatary i padding', (
        tester,
      ) async {
        for (final (i, density) in RcRoomTileDensity.values.indexed) {
          await tester.pumpWidget(
            _app(
              _tile(density: density),
              theme: RcThemes.light(metrics: RcMetrics.forProfile(profile)),
            ),
          );
          expect(tester.getSize(find.byType(RcRoomTile)).height, heights[i]);
          expect(
            tester.getSize(find.byType(RcAvatar)),
            Size.square(avatars[i]),
          );
          expect(
            tester.getTopLeft(find.byType(RcAvatar)).dx -
                tester.getTopLeft(find.byType(RcRoomTile)).dx,
            padding,
          );
          expect(_decoration(tester).borderRadius, BorderRadius.circular(2));
        }
      });
    }

    testWidgets('odstęp awatar–treść 4, w extended 8', (tester) async {
      for (final (density, gap) in [
        (RcRoomTileDensity.condensed, 4.0),
        (RcRoomTileDensity.medium, 4.0),
        (RcRoomTileDensity.extended, 8.0),
      ]) {
        await tester.pumpWidget(_app(_tile(density: density)));
        final avatar = tester.getRect(find.byType(RcAvatar));
        final icon = tester.getRect(find.byIcon(RcIcons.hash));
        expect(icon.left - avatar.right, gap, reason: density.name);
      }
    });

    testWidgets('skala 1,5 mnoży wysokość i awatar', (tester) async {
      await tester.pumpWidget(
        _app(
          _tile(density: RcRoomTileDensity.extended),
          theme: RcThemes.light(metrics: RcMetrics.desktop().scaled(1.5)),
          width: 420,
        ),
      );
      expect(tester.getSize(find.byType(RcAvatar)), const Size.square(54));
      expect(
        tester.getSize(find.byType(RcRoomTile)).height,
        greaterThanOrEqualTo(66),
      );
    });

    testWidgets('extended: podgląd i godzina; medium bez nich', (tester) async {
      await tester.pumpWidget(
        _app(_tile(density: RcRoomTileDensity.extended, badge: '3')),
      );
      expect(find.text('Ty: cześć'), findsOneWidget);
      expect(find.text('12:30'), findsOneWidget);
      // Licznik w drugiej linii, pod godziną.
      expect(
        tester.getCenter(find.byType(RcBadge)).dy,
        greaterThan(tester.getCenter(find.text('12:30')).dy),
      );

      await tester.pumpWidget(_app(_tile(badge: '3')));
      expect(find.text('Ty: cześć'), findsNothing);
      expect(find.text('12:30'), findsNothing);
      expect(find.byType(RcBadge), findsOneWidget);
    });

    testWidgets('Linux: ❤️ w podglądzie z kroju emoji', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      await tester.pumpWidget(
        _app(
          _tile(density: RcRoomTileDensity.extended, preview: 'Ty: ❤️ dzięki'),
        ),
      );
      final span = tester.widget<Text>(find.text('Ty: ❤️ dzięki')).textSpan!;
      debugDefaultTargetPlatformOverride = null;
      final heart = (span as TextSpan).children!.cast<TextSpan>().firstWhere(
        (s) => s.text == '❤️',
      );
      expect(heart.style!.fontFamily, 'Noto Color Emoji');
    });

    testWidgets('bez awatara i z kropką statusu zamiast ikony', (tester) async {
      await tester.pumpWidget(
        _app(_tile(avatarName: null, presence: RcPresence.away)),
      );
      expect(find.byType(RcAvatar), findsNothing);
      expect(find.byType(RcStatusBullet), findsOneWidget);
      expect(find.byIcon(RcIcons.hash), findsNothing);
    });

    testWidgets('ikona za tytułem (np. pokój szyfrowany), licznik przy '
        'prawej krawędzi', (tester) async {
      await tester.pumpWidget(
        _app(
          RcRoomTile(
            title: 'tajne',
            onTap: () {},
            icon: RcIcons.hashLock,
            titleIcon: RcIcons.key,
            badge: '2',
          ),
        ),
      );
      final key = find.byIcon(RcIcons.key);
      expect(key, findsOneWidget);
      expect(
        tester.getTopLeft(key).dx,
        greaterThan(tester.getTopRight(find.text('tajne')).dx),
      );
      expect(
        tester.getCenter(find.byType(RcBadge)).dx,
        greaterThan(tester.getCenter(key).dx + 40),
      );
    });
  });

  group('stany → tokeny (paleta nawigacji)', () {
    testWidgets('zwykły, nieprzeczytany, zaznaczony', (tester) async {
      final nav = RcThemes.light().nav;
      await tester.pumpWidget(_app(_tile()));
      expect(_decoration(tester).color, Colors.transparent);
      expect(_titleStyle(tester, 'general').color, nav.fontDefault);
      expect(_titleStyle(tester, 'general').fontWeight, FontWeight.w400);
      // Paleta nawigacji także w jasnym motywie treści.
      expect(nav.fontDefault, rcPaletteNav.fontDefault);

      await tester.pumpWidget(_app(_tile(unread: true)));
      expect(_titleStyle(tester, 'general').color, nav.fontActive);
      expect(_titleStyle(tester, 'general').fontWeight, FontWeight.w500);

      await tester.pumpWidget(_app(_tile(selected: true)));
      expect(_decoration(tester).color, nav.surfaceSelected);
      expect(_titleStyle(tester, 'general').color, nav.fontActive);
      expect(_titleStyle(tester, 'general').fontWeight, FontWeight.w500);
    });

    testWidgets('hover, wciśnięcie i fokus', (tester) async {
      useKeyboardFocusHighlight();
      final node = testFocusNode();
      final nav = RcThemes.dark().nav;
      await tester.pumpWidget(
        _app(_tile(focusNode: node), theme: RcThemes.dark()),
      );
      final mouse = await addMouse(tester);
      await mouse.moveTo(tester.getCenter(find.byType(RcRoomTile)));
      await tester.pump();
      expect(_decoration(tester).color, nav.surfaceHover);
      await mouse.down(tester.getCenter(find.byType(RcRoomTile)));
      await tester.pump();
      expect(_decoration(tester).color, nav.surfaceSelected);
      await mouse.up();
      await mouse.moveTo(const Offset(600, 600));
      await tester.pump();
      expect(_decoration(tester).color, Colors.transparent);

      expect(_ringVisible(tester), isFalse);
      await focus(tester, node);
      expect(_ringVisible(tester), isTrue);
    });

    testWidgets('licznik: wariant i tekst', (tester) async {
      await tester.pumpWidget(_app(_tile(badge: '12')));
      final badge = tester.widget<RcBadge>(find.byType(RcBadge));
      expect(badge.label, '12');
      expect(badge.variant, RcBadgeVariant.danger);
    });
  });

  group('zachowanie', () {
    testWidgets('dotknięcie, Enter i spacja wywołują onTap', (tester) async {
      var taps = 0;
      final node = testFocusNode();
      await tester.pumpWidget(
        _app(_tile(onTap: () => taps++, focusNode: node)),
      );
      await tester.tap(find.byType(RcRoomTile));
      await focus(tester, node);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      expect(taps, 3);
    });

    testWidgets('semantyka: przycisk z etykietą i zaznaczeniem', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        _app(
          _tile(
            selected: true,
            badge: '3',
            semanticLabel: 'general, 3 nieprzeczytane',
          ),
        ),
      );
      final data = tester
          .getSemantics(find.byType(RcRoomTile))
          .getSemanticsData();
      expect(data.label, 'general, 3 nieprzeczytane');
      expect(data.flagsCollection.isButton, isTrue);
      expect(data.flagsCollection.isSelected, Tristate.isTrue);
      handle.dispose();
    });

    for (final scale in [1.5, 2.0]) {
      testWidgets('tekst ×$scale w oknie 320: bez przepełnień', (tester) async {
        tester.view
          ..physicalSize = const Size(320, 600)
          ..devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        for (final profile in RcInputProfile.values) {
          for (final density in RcRoomTileDensity.values) {
            await tester.pumpWidget(
              _app(
                _tile(
                  density: density,
                  unread: true,
                  badge: '999+',
                  presence: RcPresence.online,
                ),
                theme: RcThemes.light(metrics: RcMetrics.forProfile(profile)),
                textScale: scale,
                width: 320,
              ),
            );
            expect(tester.takeException(), isNull);
            // Wiersz rośnie z tekstem, nie ucina go.
            final title = tester.getRect(find.text('general'));
            final row = tester.getRect(find.byType(RcRoomTile));
            expect(row.top <= title.top && title.bottom <= row.bottom, isTrue);
          }
        }
      });
    }
  });

  canaryTest('RcRoomTile', [
    for (final density in RcRoomTileDensity.values)
      ...rcRoomTileGoldenRows(density),
  ], states: rcRoomTileGoldenStates);
}

/// Stany w goldenach wiersza (wyłączony wygląda jak zwykły).
const rcRoomTileGoldenStates = [
  GoldenState.normal,
  GoldenState.hover,
  GoldenState.focus,
  GoldenState.pressed,
];

/// Wiersze siatki golden jednej gęstości.
List<GoldenRow> rcRoomTileGoldenRows(RcRoomTileDensity density) => [
  for (final (label, tile) in [
    (
      'zwykły',
      (FocusNode node) => RcRoomTile(
        title: 'flutchat-history',
        onTap: () {},
        density: density,
        icon: RcIcons.hash,
        avatarName: 'flutchat-history',
        preview: 'Ty: wiadomość testowa',
        time: '12:30',
        focusNode: node,
      ),
    ),
    (
      'wzmianka',
      (FocusNode node) => RcRoomTile(
        title: 'general',
        onTap: () {},
        density: density,
        icon: RcIcons.hash,
        avatarName: 'general',
        preview: 'bob: @alice zobacz',
        time: 'Wczoraj',
        unread: true,
        badge: '12',
        badgeVariant: RcBadgeVariant.danger,
        focusNode: node,
      ),
    ),
    (
      'zaznaczony',
      (FocusNode node) => RcRoomTile(
        title: 'flutchat-private',
        onTap: () {},
        density: density,
        icon: RcIcons.hashLock,
        avatarName: 'flutchat-private',
        preview: 'Brak wiadomości',
        time: '15.12.2026',
        selected: true,
        focusNode: node,
      ),
    ),
    (
      'rozmowa',
      (FocusNode node) => RcRoomTile(
        title: 'bob',
        onTap: () {},
        density: density,
        presence: RcPresence.away,
        avatarName: 'bob',
        avatarKind: RcAvatarKind.user,
        preview: 'cytat - lista - link',
        time: '9:39',
        unread: true,
        badge: '3',
        badgeVariant: RcBadgeVariant.warning,
        focusNode: node,
      ),
    ),
    (
      'bez awatara',
      (FocusNode node) => RcRoomTile(
        title: 'zespół',
        onTap: () {},
        density: density,
        icon: RcIcons.team,
        preview: 'Odpowiedź w wątku',
        time: 'Niedziela',
        unread: true,
        badge: '1',
        badgeVariant: RcBadgeVariant.primary,
        focusNode: node,
      ),
    ),
  ])
    GoldenRow('${density.name} $label', (s, node) => navStrip(tile(node))),
];
