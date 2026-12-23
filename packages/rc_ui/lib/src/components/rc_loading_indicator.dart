import 'package:material_ui/material_ui.dart';

/// Wspólny wskaźnik ładowania bez znanego postępu (A11Y-01).
///
/// Czytnik słyszy [label] (np. „Wczytywanie…”) zamiast pustego elementu. Gdy system prosi o
/// ograniczenie ruchu (`MediaQuery.disableAnimationsOf`), łuk stoi w miejscu: żadnego obrotu
/// ani zegara, który co klatkę budzi aplikację. Kolor i grubość z motywu
/// (`ProgressIndicatorThemeData`), rozmiar jak w `CircularProgressIndicator` albo z rodzica.
class RcLoadingIndicator extends StatelessWidget {
  const RcLoadingIndicator({
    required this.label,
    this.color,
    this.strokeWidth,
    super.key,
  });

  /// Etykieta dla czytnika ekranu.
  final String label;

  /// Kolor łuku; null: z motywu.
  final Color? color;

  /// Grubość łuku; null: z motywu.
  final double? strokeWidth;

  /// Część okręgu widoczna w nieruchomym wskaźniku.
  static const stillArc = 0.75;

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return Semantics(
      label: label,
      container: true,
      child: ExcludeSemantics(
        child: still
            ? CircularProgressIndicator(
                value: stillArc,
                color: color,
                strokeWidth: strokeWidth,
              )
            : CircularProgressIndicator(color: color, strokeWidth: strokeWidth),
      ),
    );
  }
}
