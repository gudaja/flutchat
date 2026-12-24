import 'dart:ui' as ui;

import 'package:flutchat/src/branding/app_mark.g.dart';
import 'package:flutchat/src/notifications/unread_badge.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

/// Kolory i krój ikony w zasobniku. Aplikacja bierze je z motywu (np. `RcColors`
/// i `RcTypography`), bo ikona ma pasować do jej wyglądu.
@immutable
final class TrayIconStyle {
  const TrayIconStyle({
    required this.foreground,
    required this.badgeBackground,
    required this.badgeForeground,
    required this.label,
  });

  /// Znak aplikacji (dymek ze skrzydłem).
  final Color foreground;

  /// Kółko licznika.
  final Color badgeBackground;
  final Color badgeForeground;

  /// Krój cyfr licznika; rozmiar i kolor ustala rysowanie.
  final TextStyle label;

  @override
  bool operator ==(Object other) =>
      other is TrayIconStyle &&
      other.foreground == foreground &&
      other.badgeBackground == badgeBackground &&
      other.badgeForeground == badgeForeground &&
      other.label == label;

  @override
  int get hashCode =>
      Object.hash(foreground, badgeBackground, badgeForeground, label);
}

/// Tekst w kółku licznika ikony: `1`…`9`, `9+`, a null dla samej kropki albo braku.
String? trayBadgeText(UnreadSummary unread) => unread.count <= 0
    ? null
    : unread.count > 9
    ? '9+'
    : '${unread.count}';

/// Ikona zasobnika jako PNG o boku [size] px: znak aplikacji, a przy nieprzeczytanych kółko
/// z liczbą (wzmianki i rozmowy bezpośrednie) albo kropka (reszta), jak w kliencie desktop.
Future<Uint8List> renderTrayIcon(
  UnreadSummary unread,
  TrayIconStyle style, {
  int size = 64,
}) async {
  final s = size.toDouble();
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder, Offset.zero & Size(s, s));
  canvas.saveLayer(Offset.zero & Size(s, s), Paint());

  // Znak na całą szerokość ikony, przesunięty w dół: w prawym górnym rogu jest licznik.
  final scale = s / 768;
  canvas
    ..save()
    ..translate(s / 2, s * 0.54)
    ..scale(scale)
    ..translate(-512, -512)
    ..drawPath(appMarkPath(), Paint()..color = style.foreground)
    ..restore();

  final text = trayBadgeText(unread);
  if (!unread.isEmpty) {
    final radius = text == null ? s * 0.18 : s * 0.27;
    final center = Offset(s - radius, radius);
    // Przerwa wokół kółka, żeby odcinało się od znaku.
    canvas.drawCircle(
      center,
      radius + s * 0.06,
      Paint()..blendMode = BlendMode.clear,
    );
    canvas.drawCircle(center, radius, Paint()..color = style.badgeBackground);
    if (text != null) {
      final painter = TextPainter(
        text: TextSpan(
          text: text,
          style: style.label.copyWith(
            color: style.badgeForeground,
            fontSize: radius * (text.length > 1 ? 1.0 : 1.3),
            fontWeight: FontWeight.w700,
            height: 1,
          ),
        ),
        // rc-kierunek-ok: liczba w obrazku ikony zasobnika, nie układ okna
        textDirection: TextDirection.ltr,
      )..layout();
      painter.paint(
        canvas,
        center - Offset(painter.width / 2, painter.height / 2),
      );
      painter.dispose();
    }
  }
  canvas.restore();

  final image = await recorder.endRecording().toImage(size, size);
  try {
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    return data!.buffer.asUint8List();
  } finally {
    image.dispose();
  }
}
