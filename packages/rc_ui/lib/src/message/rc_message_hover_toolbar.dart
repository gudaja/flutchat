import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/src/components/rc_icon_button.dart';
import 'package:rc_ui/src/components/rc_tooltip.dart';
import 'package:rc_ui/src/theme/generated/rc_colors.g.dart';
import 'package:rc_ui/src/theme/generated/rc_icons.g.dart';
import 'package:rc_ui/src/theme/rc_metrics.dart';

/// Szybka akcja wiadomości: przycisk paska nad wiadomością i akcja
/// czytnika ekranu (np. „Dodaj reakcję”, „Odpowiedz w wątku”).
@immutable
final class RcMessageAction {
  const RcMessageAction({
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  /// Ikona z `RcIcons`, np. `emojiPlus`, `quote`, `thread`, `arrowForward`.
  final IconData icon;

  /// Nazwa akcji dla czytnika i podpowiedź.
  final String label;
  final VoidCallback onPressed;
}

/// Pasek akcji nad wiadomością (desktop i web): przyciski 28 co 4, na końcu
/// ⋮ otwierające menu (`MessageToolbar.styles.scss`, wzorzec
/// `pasek-akcji-wiadomosci`).
///
/// Padding 2, ramka 1 `strokeExtraLight`, promień 4, tło `surfaceRoom`;
/// przy pięciu przyciskach 162×34. Bez cienia: wzorzec i zrzuty oryginału
/// go nie mają, choć §3.3 specyfikacji podaje `elevation1`. Pokazuje go
/// `RcMessageTile`; samodzielnie służy np. do podglądu.
class RcMessageHoverToolbar extends StatelessWidget {
  const RcMessageHoverToolbar({
    required this.actions,
    this.menuLabel,
    this.onMenu,
    this.menuOpen = false,
    super.key,
  }) : assert(onMenu == null || menuLabel != null, 'onMenu wymaga menuLabel');

  final List<RcMessageAction> actions;

  /// Nazwa przycisku ⋮, np. „Więcej”.
  final String? menuLabel;

  /// Otwiera menu; dostaje prostokąt przycisku ⋮ w układzie ekranu.
  final ValueChanged<Rect>? onMenu;

  /// Menu jest otwarte: ⋮ wygląda na wciśnięty.
  final bool menuOpen;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final menu = onMenu;
    final gap = SizedBox(width: m.spacing(4));
    return Semantics(
      container: true,
      explicitChildNodes: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: c.surfaceRoom,
          borderRadius: BorderRadius.circular(m.radiusMedium),
          border: Border.all(color: c.strokeExtraLight, width: m.borderDefault),
        ),
        child: Padding(
          // Ramka nie zajmuje miejsca w DecoratedBox: padding 2 jest od
          // jej wnętrza.
          padding: EdgeInsets.all(m.spacing(2) + m.borderDefault),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final (i, a) in actions.indexed) ...[
                if (i > 0) gap,
                RcTooltip(
                  message: a.label,
                  preferBelow: false,
                  child: RcIconButton(
                    icon: a.icon,
                    semanticLabel: a.label,
                    onPressed: a.onPressed,
                  ),
                ),
              ],
              if (menu != null) ...[
                if (actions.isNotEmpty) gap,
                Builder(
                  builder: (context) => RcTooltip(
                    message: menuLabel!,
                    preferBelow: false,
                    child: RcIconButton(
                      icon: RcIcons.kebab,
                      semanticLabel: menuLabel!,
                      active: menuOpen,
                      onPressed: () => menu(_globalRect(context)),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Prostokąt [context] w układzie ekranu.
Rect _globalRect(BuildContext context) {
  final box = context.findRenderObject()! as RenderBox;
  return box.localToGlobal(Offset.zero) & box.size;
}
