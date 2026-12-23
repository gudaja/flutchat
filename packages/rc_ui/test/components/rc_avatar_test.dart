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
  group('jak obraz zastępczy serwera', () {
    // Odczytane z `/avatar/<nazwa>` serwera testowego Rocket.Chat 9.1.2
    // (`fill` prostokąta i tekst SVG); `general` z `/avatar/room/GENERAL`.
    const server = {
      'a': (0xFF7F1B9F, 'A'),
      'ab': (0xFFB68D00, 'A'),
      'abc': (0xFFE26D0E, 'A'),
      'abcd': (0xFF10529E, 'A'),
      'alice': (0xFF6C727A, 'A'),
      'abcdef': (0xFF158D65, 'A'),
      'xyz-abc': (0xFF7F1B9F, 'X'),
      'abcdefghijkl': (0xFF158D65, 'A'),
      'bob': (0xFFE26D0E, 'B'),
      'zz': (0xFFB68D00, 'Z'),
      '123': (0xFFE26D0E, '1'),
      '_x': (0xFFB68D00, '_'),
      'general': (0xFF7F1B9F, 'G'),
    };

    for (final MapEntry(key: name, value: (color, letter)) in server.entries) {
      testWidgets('$name → $letter na #${color.toRadixString(16)}', (
        tester,
      ) async {
        for (final theme in [RcThemes.light(), RcThemes.black()]) {
          await tester.pumpWidget(rcApp(theme, RcAvatar(name: name, size: 28)));
          expect(_fill(tester), Color(color));
          final text = tester.widget<Text>(_initial);
          expect(text.data, letter);
          expect(text.style!.color, const Color(0xFFFFFFFF));
        }
      });
    }

    test('inicjał: pierwszy znak wielką literą, emoji w całości', () {
      expect(RcAvatar.initialOf('łukasz'), 'Ł');
      expect(RcAvatar.initialOf('@bob'), '@');
      expect(RcAvatar.initialOf(' x'), ' ');
      expect(RcAvatar.initialOf('😀 ok'), '😀');
      expect(RcAvatar.initialOf(''), '');
    });

    test('kolor z długości nazwy w jednostkach UTF-16', () {
      expect(RcAvatar.colorIndexOf('😀', 6), 2);
      expect(RcAvatar.colorIndexOf('', 6), 0);
      expect(RcAvatar.colorIndexOf('abcdefg', 6), 1);
    });

    testWidgets('inicjał: bok / 1,6, zwykła grubość, bez skali tekstu', (
      tester,
    ) async {
      for (final size in [16.0, 28.0, 36.0, 124.0]) {
        await tester.pumpWidget(
          rcApp(
            RcThemes.light(),
            RcAvatar(name: 'alice', size: size),
            textScale: 2,
          ),
        );
        final text = tester.widget<Text>(_initial);
        expect(text.style!.fontSize, size / 1.6, reason: '$size');
        expect(text.style!.fontWeight, FontWeight.normal);
        expect(text.textScaler, TextScaler.noScaling);
      }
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

    testWidgets('duża skala tekstu: inicjał mieści się w awatarze', (
      tester,
    ) async {
      await tester.pumpWidget(
        rcApp(
          RcThemes.light(),
          const RcAvatar(name: 'ßtraße', size: 16),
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
          rcApp(RcThemes.dark(), RcAvatar(name: '', size: 28, kind: kind)),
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
          RcAvatar(name: '', size: 28, kind: kind),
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
