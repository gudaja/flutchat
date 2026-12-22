import 'dart:typed_data';

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import '../support/golden_matrix.dart';
import 'podstawy_support.dart';

const _shot = ValueKey('shot');

/// Piksele RGBA kropki w [theme] (bez tła: przezroczyste poza kształtem).
Future<ByteData> _render(
  WidgetTester tester,
  RcThemeBundle theme,
  RcPresence status,
) async {
  await tester.pumpWidget(
    rcApp(
      theme,
      RepaintBoundary(
        key: _shot,
        child: RcStatusBullet(status: status),
      ),
    ),
  );
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(_shot),
  );
  return (await tester.runAsync(() async {
    final image = await boundary.toImage();
    final data = await image.toByteData();
    image.dispose();
    return data!;
  }))!;
}

void main() {
  group('wymiary', () {
    testWidgets('12, mały 8, skala 1,5', (tester) async {
      await tester.pumpWidget(
        rcApp(
          RcThemes.light(),
          const RcStatusBullet(status: RcPresence.online),
        ),
      );
      expect(tester.getSize(find.byType(RcStatusBullet)), const Size(12, 12));
      await tester.pumpWidget(
        rcApp(
          RcThemes.light(),
          const RcStatusBullet(status: RcPresence.online, small: true),
        ),
      );
      expect(tester.getSize(find.byType(RcStatusBullet)), const Size(8, 8));
      await tester.pumpWidget(
        rcApp(
          RcThemes.light(metrics: RcMetrics.desktop().scaled(1.5)),
          const RcStatusBullet(status: RcPresence.online),
        ),
      );
      expect(tester.getSize(find.byType(RcStatusBullet)), const Size(18, 18));
    });
  });

  testWidgets('kolory statusów z tokenów statusBullet*', (tester) async {
    final theme = RcThemes.dark(metrics: RcMetrics.desktop().scaled(4));
    final c = theme.colors;
    for (final (status, color) in [
      (RcPresence.online, c.statusBulletOnline),
      (RcPresence.away, c.statusBulletAway),
      (RcPresence.busy, c.statusBulletBusy),
      (RcPresence.offline, c.statusBulletOffline),
      (RcPresence.disabled, c.statusBulletDisabled),
      (RcPresence.loading, c.statusBulletLoading),
    ]) {
      final px = await _render(tester, theme, status);
      // Lewy brzeg na wysokości środka leży w każdym kształcie.
      const x = 3;
      const y = 24;
      final rgba = px.getUint32((y * 48 + x) * 4);
      expect(
        rgba,
        (color.toARGB32() << 8 | 0xFF) & 0xFFFFFFFF,
        reason: status.name,
      );
    }
  });

  testWidgets('kształty różne przy jednym kolorze (czytelne bez koloru)', (
    tester,
  ) async {
    final base = RcThemes.light(metrics: RcMetrics.desktop().scaled(8));
    const one = Color(0xFF808080);
    final mono = base.copyWith(
      colors: base.colors.copyWith(
        statusBulletOnline: one,
        statusBulletAway: one,
        statusBulletBusy: one,
        statusBulletOffline: one,
        statusBulletDisabled: one,
        statusBulletLoading: one,
      ),
    );
    final shots = <RcPresence, Uint8List>{
      for (final s in RcPresence.values)
        s: (await _render(tester, mono, s)).buffer.asUint8List(),
    };
    for (final a in RcPresence.values) {
      for (final b in RcPresence.values.where((b) => b.index > a.index)) {
        var differing = 0;
        for (var i = 3; i < shots[a]!.length; i += 4) {
          if ((shots[a]![i] - shots[b]![i]).abs() > 128) differing++;
        }
        // Co najmniej 2% powierzchni 96×96 różni się kryciem.
        expect(differing, greaterThan(96 * 96 ~/ 50), reason: '$a vs $b');
      }
    }
  });

  testWidgets('wysoki kontrast: obwódka statusBulletBorder', (tester) async {
    for (final (theme, bordered) in [
      (RcThemes.highContrast(metrics: RcMetrics.desktop().scaled(4)), true),
      (RcThemes.light(metrics: RcMetrics.desktop().scaled(4)), false),
    ]) {
      final px = await _render(tester, theme, RcPresence.busy);
      final c = theme.colors;
      // Kolor obwódki HC (fontTitlesLabels) w każdym motywie.
      final ring = [
        for (final shift in [16, 8, 0])
          c.fontTitlesLabels.toARGB32() >> shift & 0xFF,
      ];
      var count = 0;
      for (var i = 0; i < px.lengthInBytes; i += 4) {
        // Linia 1 px jest wygładzana: dopuszczamy prawie pełne krycie.
        final close = [
          for (var k = 0; k < 3; k++) (px.getUint8(i + k) - ring[k]).abs() <= 8,
        ].every((v) => v);
        if (close && px.getUint8(i + 3) >= 0xF0) count++;
      }
      // Obwód 48 px ma ok. 150 pikseli.
      expect(count, bordered ? greaterThan(20) : 0, reason: theme.id);
    }
  });

  testWidgets('semantyka: etykieta tylko gdy podana', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      rcApp(
        RcThemes.light(),
        const Row(
          children: [
            RcStatusBullet(status: RcPresence.away, semanticLabel: 'Zaraz'),
            RcStatusBullet(status: RcPresence.busy),
          ],
        ),
      ),
    );
    expect(find.bySemanticsLabel('Zaraz'), findsOneWidget);
    expect(
      tester.getSemantics(find.byType(RcStatusBullet).last).label,
      isNot('Zaraz'),
    );
    handle.dispose();
  });

  canaryTest(
    'RcStatusBullet',
    rcStatusBulletGoldenRows,
    states: const [GoldenState.normal],
  );
}

/// Wiersze siatki golden statusu: rozmiar 12, 8 i powiększony.
final rcStatusBulletGoldenRows = [
  for (final s in RcPresence.values)
    GoldenRow(
      s.name,
      (_, _) => Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 8,
        children: [
          RcStatusBullet(status: s),
          RcStatusBullet(status: s, small: true),
          // Powiększenie pokazuje kształt w goldenie.
          Builder(
            builder: (context) => Theme(
              data: Theme.of(context).copyWith(
                extensions: [
                  ...Theme.of(context).extensions.values,
                  RcMetrics.of(context).scaled(4),
                ],
              ),
              child: RcStatusBullet(status: s),
            ),
          ),
        ],
      ),
    ),
];
