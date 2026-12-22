import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import '../support/golden_matrix.dart';
import 'podstawy_support.dart';

/// Obraz, którego wczytanie test kończy ręcznie (bez sieci).
class _ManualImage extends ImageProvider<_ManualImage> {
  final _completer = Completer<ImageInfo>();

  void succeed(ui.Image image) => _completer.complete(ImageInfo(image: image));

  void fail() => _completer.completeError(StateError('404'));

  @override
  Future<_ManualImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(_ManualImage key, ImageDecoderCallback _) =>
      OneFrameImageStreamCompleter(_completer.future);
}

Finder get _initial =>
    find.descendant(of: find.byType(RcAvatar), matching: find.byType(Text));

Color _fill(WidgetTester tester) => tester
    .widget<ColoredBox>(
      find.descendant(
        of: find.byType(RcAvatar),
        matching: find.byType(ColoredBox),
      ),
    )
    .color;

void main() {
  group('inicjał', () {
    test('pierwsza litera albo cyfra, wielka', () {
      expect(RcAvatar.initialOf('alice'), 'A');
      expect(RcAvatar.initialOf('łukasz'), 'Ł');
      expect(RcAvatar.initialOf('@bob'), 'B');
      expect(RcAvatar.initialOf('  _#general'), 'G');
      expect(RcAvatar.initialOf('42-team'), '4');
      expect(RcAvatar.initialOf('Ölçer'), 'Ö');
    });

    test('emoji, flagi, ZWJ i pary surogatów zostają w całości', () {
      expect(RcAvatar.initialOf('👨‍👩‍👧 rodzina'), '👨‍👩‍👧');
      expect(RcAvatar.initialOf('🇵🇱 kadra'), '🇵🇱');
      expect(RcAvatar.initialOf('👍🏽ok'), '👍🏽');
      expect(RcAvatar.initialOf('😀'), '😀');
      // Litera spoza BMP (para surogatów) i litera ze znakiem łączącym.
      expect(RcAvatar.initialOf('𝒜lpha'), '𝒜');
      expect(RcAvatar.initialOf('e\u0301clair'), 'E\u0301');
      expect(RcAvatar.initialOf('#😀'), '😀');
    });

    test('jeden znak także po zmianie wielkości liter', () {
      expect(RcAvatar.initialOf('ßtraße'), 'ß');
    });

    test('pusty, gdy nie ma znaku na inicjał', () {
      expect(RcAvatar.initialOf(''), '');
      expect(RcAvatar.initialOf('  '), '');
      expect(RcAvatar.initialOf('#_-.'), '');
      expect(RcAvatar.initialOf('\u200F\u00A0«»'), '');
    });

    test('pomija niewidoczne znaki i interpunkcję spoza ASCII', () {
      // Znaki kierunku tekstu, twarde i szerokie spacje, BOM, samotny znak
      // łączący: inaczej awatar miałby pusty albo mylący inicjał.
      expect(RcAvatar.initialOf('\u200Ebob'), 'B');
      expect(RcAvatar.initialOf('\u00A0bob'), 'B');
      expect(RcAvatar.initialOf('\u3000李'), '李');
      expect(RcAvatar.initialOf('\uFEFFx'), 'X');
      expect(RcAvatar.initialOf('\u0301abc'), 'A');
      expect(RcAvatar.initialOf('«zespół»'), 'Z');
      expect(RcAvatar.initialOf('¿qué?'), 'Q');
      // Symbole spoza ASCII (emoji) nadal są inicjałem.
      expect(RcAvatar.initialOf('\u200E😀'), '😀');
      expect(RcAvatar.initialOf('#️⃣ kanał'), '#️⃣');
    });
  });

  group('kolor z nazwy', () {
    test('stały i w zakresie palety', () {
      // Wartości zapisane na sztywno: zmiana algorytmu zmieniłaby kolory
      // wszystkich użytkowników.
      expect(RcAvatar.colorIndexOf('alice', 7), 6);
      expect(RcAvatar.colorIndexOf('bob', 7), 4);
      expect(RcAvatar.colorIndexOf('carol', 7), isNot(4));
      expect(RcAvatar.colorIndexOf('', 7), 0);
      for (var i = 0; i < 200; i++) {
        final index = RcAvatar.colorIndexOf('user$i', 7);
        expect(index, inInclusiveRange(0, 6));
      }
    });

    test('nazwy rozkładają się na całą paletę', () {
      final used = {
        for (var i = 0; i < 100; i++) RcAvatar.colorIndexOf('user$i', 7),
      };
      expect(used, hasLength(7));
    });

    test('inicjał ma kontrast co najmniej 4,5 w każdej palecie', () {
      for (final (name, palette) in [
        ('light', rcPaletteLight),
        ('dark', rcPaletteDark),
        ('high-contrast', rcPaletteHighContrast),
        ('black', rcPaletteBlack),
        ('nav', rcPaletteNav),
      ]) {
        final colors = RcAvatar.palette(palette);
        for (var i = 0; i < colors.length; i++) {
          final sample = [for (var k = 0; k < 400; k++) 'n$k']
              .firstWhere((n) => RcAvatar.colorIndexOf(n, colors.length) == i);
          final (bg, fg) = RcAvatar.colorsFor(sample, palette);
          expect(bg, colors[i]);
          expect(
            contrastRatio(fg, bg),
            greaterThanOrEqualTo(4.5),
            reason: '$name, kolor $i',
          );
        }
      }
    });

    testWidgets('tło z palety, inicjał w kolorze o lepszym kontraście', (
      tester,
    ) async {
      await tester.pumpWidget(
        rcApp(RcThemes.light(), const RcAvatar(name: 'alice', size: 28)),
      );
      final (bg, fg) = RcAvatar.colorsFor('alice', rcPaletteLight);
      expect(_fill(tester), bg);
      expect(tester.widget<Text>(_initial).style!.color, fg);
      expect(tester.widget<Text>(_initial).data, 'A');
    });
  });

  group('wymiary i promień (§3.1)', () {
    for (final (size, radius) in [
      (16.0, 2.0),
      (18.0, 2.0),
      (20.0, 4.0),
      (28.0, 4.0),
      (36.0, 4.0),
      (48.0, 4.0),
      (124.0, 8.0),
    ]) {
      testWidgets('$size → promień $radius', (tester) async {
        await tester.pumpWidget(
          rcApp(RcThemes.light(), RcAvatar(name: 'alice', size: size)),
        );
        expect(tester.getSize(find.byType(RcAvatar)), Size.square(size));
        final clip = tester.renderObject<RenderClipPath>(
          find.descendant(
            of: find.byType(RcAvatar),
            matching: find.byType(ClipPath),
          ),
        );
        final path = clip.clipper!.getClip(Size.square(size));
        // Róg: punkt (r/4, r/4) leży poza zaokrągleniem, (r, r) w środku.
        expect(path.contains(Offset(radius / 4, radius / 4)), isFalse);
        expect(path.contains(Offset(radius, radius)), isTrue);
        if (radius < 8) {
          final bigger = radius * 2;
          expect(path.contains(Offset(bigger / 4, bigger / 4)), isTrue);
        }
      });
    }

    testWidgets('skala 1,5: promień według rozmiaru bez skali', (tester) async {
      final theme = RcThemes.light(metrics: RcMetrics.desktop().scaled(1.5));
      // 18 × 1,5 = 27, ale to nadal klasa 18 z promieniem 2.
      await tester.pumpWidget(
        rcApp(theme, const RcAvatar(name: 'alice', size: 27)),
      );
      final clip = tester.renderObject<RenderClipPath>(
        find.descendant(
          of: find.byType(RcAvatar),
          matching: find.byType(ClipPath),
        ),
      );
      final path = clip.clipper!.getClip(const Size.square(27));
      expect(path.contains(const Offset(1.5, 1.5)), isTrue);
    });

    testWidgets('typografia inicjału rośnie z rozmiarem', (tester) async {
      final t = RcTypography.standard();
      for (final (size, style) in [
        (16.0, t.micro),
        (20.0, t.c2),
        (24.0, t.p2b),
        (28.0, t.h4),
        (36.0, t.h3),
        (40.0, t.h2),
        (48.0, t.h1),
        (124.0, t.hero),
      ]) {
        await tester.pumpWidget(
          rcApp(RcThemes.light(), RcAvatar(name: 'alice', size: size)),
        );
        expect(
          tester.widget<Text>(_initial).style!.fontSize,
          style.fontSize,
          reason: '$size',
        );
      }
    });

    testWidgets('duża skala tekstu: inicjał mieści się w awatarze', (
      tester,
    ) async {
      await tester.pumpWidget(
        rcApp(
          RcThemes.light(),
          const RcAvatar(name: '👨‍👩‍👧 rodzina', size: 16),
          textScale: 2,
        ),
      );
      expect(tester.takeException(), isNull);
      final avatar = tester.getRect(find.byType(RcAvatar));
      final glyph = tester.getRect(_initial);
      expect(
        avatar.inflate(0.01).contains(glyph.topLeft) &&
            avatar.inflate(0.01).contains(glyph.bottomRight),
        isTrue,
        reason: '$glyph poza $avatar',
      );
    });
  });

  group('zastępczy bez inicjału', () {
    testWidgets('surfaceNeutral i ikona rodzaju', (tester) async {
      final icons = <IconData?>{};
      for (final kind in RcAvatarKind.values) {
        await tester.pumpWidget(
          rcApp(RcThemes.dark(), RcAvatar(name: '#', size: 28, kind: kind)),
        );
        expect(_fill(tester), rcPaletteDark.surfaceNeutral);
        final icon = tester.widget<Icon>(find.byType(Icon));
        expect(icon.color, rcPaletteDark.fontSecondaryInfo);
        icons.add(icon.icon);
      }
      expect(icons, hasLength(RcAvatarKind.values.length));
    });
  });

  group('obraz', () {
    testWidgets('inicjał do czasu wczytania, potem obraz', (tester) async {
      final image = _ManualImage();
      await tester.pumpWidget(
        rcApp(
          RcThemes.light(),
          RcAvatar(name: 'alice', size: 36, image: image),
        ),
      );
      expect(_initial, findsOneWidget);
      final picture = await tester.runAsync(() => createTestImage(width: 4));
      image.succeed(picture!);
      await tester.idle();
      await tester.pump();
      expect(_initial, findsNothing);
      expect(tester.widget<RawImage>(find.byType(RawImage)).image, isNotNull);
      expect(tester.getSize(find.byType(RawImage)), const Size.square(36));
    });

    testWidgets('po błędzie zostaje inicjał', (tester) async {
      final image = _ManualImage();
      await tester.pumpWidget(
        rcApp(RcThemes.light(), RcAvatar(name: 'bob', size: 36, image: image)),
      );
      image.fail();
      await tester.idle();
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(_initial, findsOneWidget);
      expect(tester.widget<Text>(_initial).data, 'B');
    });
  });

  group('obecność', () {
    testWidgets('kropka w prawym dolnym rogu, wycięcie w awatarze', (
      tester,
    ) async {
      for (final (size, bullet, gap) in [(36.0, 12.0, 2.0), (20.0, 8.0, 1.0)]) {
        await tester.pumpWidget(
          rcApp(
            RcThemes.light(),
            RcAvatar(name: 'alice', size: size, presence: RcPresence.busy),
          ),
        );
        final avatar = tester.getRect(find.byType(RcAvatar));
        final dot = tester.getRect(find.byType(RcStatusBullet));
        expect(avatar.size, Size.square(size));
        expect(dot.size, Size.square(bullet));
        expect(dot.bottomRight, avatar.bottomRight);
        expect(
          tester.widget<RcStatusBullet>(find.byType(RcStatusBullet)).status,
          RcPresence.busy,
        );
        final clip = tester.renderObject<RenderClipPath>(
          find.descendant(
            of: find.byType(RcAvatar),
            matching: find.byType(ClipPath),
          ),
        );
        final path = clip.clipper!.getClip(Size.square(size));
        final center = Offset(size - bullet / 2, size - bullet / 2);
        // Odstęp wokół kropki jest wycięty, dalej awatar jest pełny.
        expect(
          path.contains(center - Offset(bullet / 2 + gap / 2, 0)),
          isFalse,
        );
        expect(path.contains(center - Offset(bullet / 2 + gap + 1, 0)), isTrue);
      }
    });

    testWidgets('bez obecności bez kropki i bez wycięcia', (tester) async {
      await tester.pumpWidget(
        rcApp(RcThemes.light(), const RcAvatar(name: 'alice', size: 36)),
      );
      expect(find.byType(RcStatusBullet), findsNothing);
      final clip = tester.renderObject<RenderClipPath>(
        find.descendant(
          of: find.byType(RcAvatar),
          matching: find.byType(ClipPath),
        ),
      );
      expect(
        clip.clipper!
            .getClip(const Size.square(36))
            .contains(const Offset(30, 30)),
        isTrue,
      );
    });
  });

  testWidgets('semantyka: obraz z etykietą albo pominięty', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      rcApp(
        RcThemes.light(),
        const Row(
          children: [
            RcAvatar(
              name: 'alice',
              size: 28,
              presence: RcPresence.online,
              semanticLabel: 'alice, dostępna',
            ),
            RcAvatar(name: 'bob', size: 28),
          ],
        ),
      ),
    );
    expect(
      tester.getSemantics(find.byType(RcAvatar).first),
      matchesSemantics(label: 'alice, dostępna', isImage: true),
    );
    expect(find.bySemanticsLabel('A'), findsNothing);
    expect(find.bySemanticsLabel('B'), findsNothing);
    handle.dispose();
  });

  canaryTest(
    'RcAvatar',
    rcAvatarGoldenRows,
    states: const [GoldenState.normal],
  );
}

/// Wiersze siatki golden awatara (też dla testu kanarka).
final rcAvatarGoldenRows = [
  GoldenRow(
    'rozmiary',
    (_, _) => Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 8,
      children: [
        for (final size in [16.0, 20.0, 28.0, 36.0, 48.0])
          RcAvatar(name: 'alice', size: size),
      ],
    ),
  ),
  GoldenRow(
    'paleta',
    (_, _) => Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 8,
      children: [
        for (final name in [
          'ivan',
          'frank',
          'carol',
          'dave',
          'bob',
          'liam',
          'alice',
        ])
          RcAvatar(name: name, size: 28),
        const RcAvatar(name: '🇵🇱 kadra', size: 28),
      ],
    ),
  ),
  GoldenRow(
    'bez inicjału',
    (_, _) => Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 8,
      children: [
        for (final kind in RcAvatarKind.values)
          RcAvatar(name: '#', size: 28, kind: kind),
      ],
    ),
  ),
  GoldenRow(
    'obecność',
    (_, _) => Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 8,
      children: [
        for (final p in RcPresence.values)
          RcAvatar(name: p.name, size: 36, presence: p),
        const RcAvatar(name: 'alice', size: 20, presence: RcPresence.online),
      ],
    ),
  ),
];
