import 'package:material_ui/material_ui.dart';

/// Motyw bez przejść między stronami, gdy system prosi o ograniczenie ruchu.
///
/// Trasy wejścia (serwer, logowanie, rejestracja, zaproszenie) używają zwykłych stron
/// Material; bez tego przesuwają się i blakną mimo `disableAnimations`.
ThemeData? reduceMotion(ThemeData? theme, {required bool disableAnimations}) {
  if (theme == null || !disableAnimations) return theme;
  return theme.copyWith(
    pageTransitionsTheme: PageTransitionsTheme(
      builders: {
        for (final platform in TargetPlatform.values)
          platform: const _NoPageTransition(),
      },
    ),
  );
}

class _NoPageTransition extends PageTransitionsBuilder {
  const _NoPageTransition();

  @override
  Duration get transitionDuration => Duration.zero;

  @override
  Duration get reverseTransitionDuration => Duration.zero;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => child;
}
