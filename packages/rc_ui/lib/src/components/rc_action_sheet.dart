import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/src/theme/generated/rc_colors.g.dart';
import 'package:rc_ui/src/theme/rc_metrics.dart';
import 'package:rc_ui/src/theme/rc_shadows.dart';

/// Arkusz od dołu (klient mobilny: `ActionSheet`; web < 768: menu na całą
/// szerokość, zrzut 09 390).
///
/// Tło `surfaceLight`, ramka i cień `elevation2`, górne rogi 8. Na profilu
/// dotykowym ma uchwyt (obszar 28). Treść przewija się, gdy jest wyższa niż
/// ekran.
class RcActionSheet extends StatelessWidget {
  const RcActionSheet({required this.child, this.semanticLabel, super.key});

  final Widget child;

  /// Nazwa arkusza dla czytnika ekranu (np. tytuł menu).
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final shadows = RcShadows.of(context);
    final radius = Radius.circular(m.radiusLarge);
    final side = BorderSide(
      color: shadows.elevationBorder,
      width: m.borderDefault,
    );
    final border = Border(top: side, left: side, right: side);
    return Semantics(
      scopesRoute: true,
      namesRoute: semanticLabel != null,
      explicitChildNodes: true,
      label: semanticLabel,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: c.surfaceLight,
          borderRadius: BorderRadius.vertical(top: radius),
          border: border,
          boxShadow: shadows.elevation2,
        ),
        // Treść zaczyna się za ramką, nie pod nią.
        child: Padding(
          padding: border.dimensions,
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (m.isTouch)
                  SizedBox(
                    height: m.sheetHandleArea,
                    child: Center(
                      child: Container(
                        width: m.sheetHandleWidth,
                        height: m.sheetHandleThickness,
                        decoration: BoxDecoration(
                          color: c.strokeMedium,
                          borderRadius: BorderRadius.circular(m.radiusFull),
                        ),
                      ),
                    ),
                  )
                else
                  SizedBox(height: m.spacing(8)),
                Flexible(child: SingleChildScrollView(child: child)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Otwiera [RcActionSheet] z treścią z [builder].
///
/// Zasłona `surfaceOverlay`; zamyka ją dotknięcie zasłony, Esc i przeciągnięcie
/// w dół, a wynik przekazany do `Navigator.pop` wraca z `Future`. Po
/// zamknięciu fokus wraca do elementu, który go miał przed otwarciem.
Future<T?> showRcActionSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  String? semanticLabel,
  bool useRootNavigator = true,
}) async {
  final c = RcColors.of(context);
  final m = RcMetrics.of(context);
  final media = MediaQuery.of(context);
  final previous = FocusManager.instance.primaryFocus;
  final result = await showModalBottomSheet<T>(
    context: context,
    useRootNavigator: useRootNavigator,
    isScrollControlled: true,
    useSafeArea: true,
    // Wygląd rysuje RcActionSheet; Material daje gesty, animację i semantykę.
    backgroundColor: Colors.transparent,
    barrierColor: c.surfaceOverlay,
    elevation: 0,
    shape: const RoundedRectangleBorder(),
    clipBehavior: Clip.none,
    constraints: BoxConstraints(
      // Pasek górny zostaje widoczny, żeby było wiadomo, gdzie jest arkusz.
      maxHeight: media.size.height - media.padding.top - m.topBarHeight,
    ),
    sheetAnimationStyle: media.disableAnimations
        ? AnimationStyle.noAnimation
        : null,
    builder: (context) =>
        RcActionSheet(semanticLabel: semanticLabel, child: builder(context)),
  );
  _restoreFocus(previous);
  return result;
}

void _restoreFocus(FocusNode? node) {
  if (node != null && node.context != null && node.canRequestFocus) {
    node.requestFocus();
  }
}
