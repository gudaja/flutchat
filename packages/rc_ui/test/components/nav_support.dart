// Wspólne narzędzia testów komponentów nawigacji (pasek, lista pokoi).
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

/// Pas tła nawigacji o szerokości [width] (np. fragment listy pokoi).
Widget navStrip(Widget child, {double width = 240}) => SizedBox(
  width: width,
  child: RcNavScope(
    child: Builder(
      builder: (context) => ColoredBox(
        color: RcNavTheme.of(context).surfaceDefault,
        child: child,
      ),
    ),
  ),
);
