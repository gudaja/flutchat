import 'dart:convert';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Najmniejsze okno na komputerze, jak w kliencie Electron (`minWidth`, `minHeight`).
const minimumWindowSize = Size(400, 400);

/// Położenie i rozmiar okna do przywrócenia przy następnym starcie.
@immutable
final class WindowPlacement {
  const WindowPlacement(this.bounds, {this.maximized = false});

  /// Prostokąt okna w pikselach logicznych ekranu (bez maksymalizacji).
  final Rect bounds;
  final bool maximized;

  Map<String, Object> toJson() => {
    'x': bounds.left,
    'y': bounds.top,
    'w': bounds.width,
    'h': bounds.height,
    'max': maximized,
  };

  /// Null dla uszkodzonych danych.
  static WindowPlacement? fromJson(Object? json) {
    if (json case {
      'x': final num x,
      'y': final num y,
      'w': final num w,
      'h': final num h,
    }) {
      final rect = Rect.fromLTWH(
        x.toDouble(),
        y.toDouble(),
        w.toDouble(),
        h.toDouble(),
      );
      if (!rect.isFinite || rect.width <= 0 || rect.height <= 0) return null;
      return WindowPlacement(rect, maximized: (json as Map)['max'] == true);
    }
    return null;
  }

  /// Położenie, które da się bezpiecznie przywrócić na ekranach o rozmiarach [screens]
  /// (piksele logiczne): rozmiar co najmniej [minimumSize] i nie większy niż największy
  /// ekran, a pasek tytułu choć trochę widoczny. Gdy okno wypadłoby poza ekrany (np. odłączony
  /// monitor), zostaje sam rozmiar i [bounds] ma środek w punkcie zero: przywracający okno
  /// powinien je wtedy wyśrodkować ([keepsPosition] fałsz).
  ///
  /// Flutter nie podaje położenia ekranów, tylko ich rozmiary, więc obszar ekranów to
  /// przybliżenie: ekrany obok siebie w poziomie.
  WindowPlacement fit(List<Size> screens, {Size minimumSize = Size.zero}) {
    if (screens.isEmpty) return this;
    final maxWidth = screens
        .map((s) => s.width)
        .reduce((a, b) => a > b ? a : b);
    final maxHeight = screens
        .map((s) => s.height)
        .reduce((a, b) => a > b ? a : b);
    final totalWidth = screens.fold<double>(0, (sum, s) => sum + s.width);
    final width = bounds.width.clamp(minimumSize.width, maxWidth).toDouble();
    final height = bounds.height
        .clamp(minimumSize.height, maxHeight)
        .toDouble();
    const grip = 48.0;
    final visible =
        bounds.left + width > grip &&
        bounds.left < totalWidth - grip &&
        bounds.top >= -grip / 2 &&
        bounds.top < maxHeight - grip;
    return WindowPlacement(
      visible
          ? Rect.fromLTWH(bounds.left, bounds.top, width, height)
          : Rect.fromCenter(center: Offset.zero, width: width, height: height),
      maximized: maximized,
    );
  }

  /// Fałsz, gdy [fit] odrzucił położenie i okno trzeba wyśrodkować.
  bool get keepsPosition => bounds.center != Offset.zero;

  @override
  bool operator ==(Object other) =>
      other is WindowPlacement &&
      other.bounds == bounds &&
      other.maximized == maximized;

  @override
  int get hashCode => Object.hash(bounds, maximized);

  @override
  String toString() => 'WindowPlacement($bounds, maks.: $maximized)';
}

/// [WindowPlacement] w `shared_preferences`.
class WindowPlacementStore {
  WindowPlacementStore(this._prefs);

  static const _key = 'okno.polozenie';

  final SharedPreferences _prefs;

  WindowPlacement? read() {
    final raw = _prefs.get(_key);
    if (raw is! String) return null;
    try {
      return WindowPlacement.fromJson(jsonDecode(raw));
    } on FormatException {
      return null;
    }
  }

  Future<void> write(WindowPlacement placement) =>
      _prefs.setString(_key, jsonEncode(placement.toJson()));
}
