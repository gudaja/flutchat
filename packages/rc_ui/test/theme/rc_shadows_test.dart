import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

void main() {
  final light = RcShadows.fromColors(rcPaletteLight);
  final dark = RcShadows.fromColors(rcPaletteDark);

  test('elevation z tokenów cieni', () {
    expect(light.elevation1, [
      BoxShadow(color: rcPaletteLight.shadowElevation1, blurRadius: 12),
    ]);
    expect(light.elevation2, [
      BoxShadow(color: rcPaletteLight.shadowElevation2x, blurRadius: 2),
      BoxShadow(color: rcPaletteLight.shadowElevation2y, blurRadius: 12),
    ]);
    expect(light.elevationBorder, rcPaletteLight.shadowElevationBorder);
  });

  test('pierścień fokusu 2 px w podanym kolorze', () {
    final ring = light.focusRing(rcPaletteLight.shadowHighlight);
    expect(ring.single.spreadRadius, 2);
    expect(ring.single.blurRadius, 0);
    expect(ring.single.color, rcPaletteLight.shadowHighlight);
  });

  test('copyWith i lerp', () {
    expect(light.copyWith(), light);
    expect(
      light.copyWith(elevationBorder: dark.elevationBorder).elevation1,
      light.elevation1,
    );
    expect(light.lerp(dark, 0), light);
    expect(light.lerp(dark, 1), dark);
    expect(light.lerp(null, .5), same(light));
    expect(
      light.lerp(dark, .5).elevation1.single.color,
      Color.lerp(
        rcPaletteLight.shadowElevation1,
        rcPaletteDark.shadowElevation1,
        .5,
      ),
    );
  });
}
