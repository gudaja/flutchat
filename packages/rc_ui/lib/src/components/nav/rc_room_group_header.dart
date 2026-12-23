import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/src/components/nav/rc_inset_focus_ring.dart';
import 'package:rc_ui/src/components/rc_tap_target.dart';
import 'package:rc_ui/src/theme/generated/rc_icons.g.dart';
import 'package:rc_ui/src/theme/rc_directional_icons.dart';
import 'package:rc_ui/src/theme/rc_metrics.dart';
import 'package:rc_ui/src/theme/rc_nav_theme.dart';
import 'package:rc_ui/src/theme/rc_typography.dart';

/// Nagłówek grupy listy pokoi (`.rcx-sidebar-collapse-group__bar`), np.
/// „Kanały”, z opcjonalnym zwijaniem.
///
/// Zawsze w palecie nawigacji. Z [onToggle] nagłówek zawiera przycisk ze
/// strzałką, nazwą grupy i stanem rozwinięcia dla czytnika ekranu (wzorzec
/// akordeonu z WAI-ARIA); bez niego to sam tekst.
class RcRoomGroupHeader extends StatelessWidget {
  const RcRoomGroupHeader({
    required this.title,
    this.expanded = true,
    this.onToggle,
    this.focusNode,
    super.key,
  });

  final String title;
  final bool expanded;
  final VoidCallback? onToggle;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) {
    final toggle = onToggle;
    // Nagłówek, a w nim przycisk ze stanem rozwinięcia, który bierze nazwę z tekstu.
    // Węzeł z obiema rolami przeglądarka dostaje jako sam nagłówek, bez przycisku
    // i stanu; przycisk z osobnym nagłówkiem w środku nie ma nazwy (AT-SPI).
    return RcNavScope(
      child: toggle == null
          ? Builder(
              builder: (context) => _visual(
                context,
                const RcInteraction(enabled: false),
                heading: true,
              ),
            )
          : Semantics(
              container: true,
              header: true,
              // Bez poziomu silnik web robi z nagłówka z dziećmi <header>
              // (punkt orientacyjny „banner”), z poziomem <h2>.
              headingLevel: 2,
              child: RcTapTarget(
                onTap: toggle,
                focusNode: focusNode,
                expandHitArea: false,
                builder: (context, state) => Semantics(
                  expanded: expanded,
                  child: _visual(context, state, heading: false),
                ),
              ),
            ),
    );
  }

  Widget _visual(
    BuildContext context,
    RcInteraction state, {
    required bool heading,
  }) {
    final nav = RcNavTheme.of(context);
    final m = RcMetrics.of(context);
    final color = nav.colors.fontHint;
    final background = state.pressed
        ? nav.surfaceSelected
        : state.hovered
        ? nav.surfaceHover
        : Colors.transparent;
    return RcInsetFocusRing(
      visible: state.focused,
      radius: m.radiusSmall,
      child: Container(
        constraints: BoxConstraints(minHeight: m.groupHeaderHeight),
        padding: m.groupHeaderPadding,
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(m.radiusSmall),
        ),
        child: Row(
          children: [
            Flexible(
              child: Semantics(
                container: heading,
                header: heading,
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: RcTypography.of(context).c1.copyWith(color: color),
                ),
              ),
            ),
            if (onToggle != null) ...[
              SizedBox(width: m.spacing(4)),
              Icon(
                expanded
                    ? RcIcons.chevronDown
                    : RcDirectionalIcons.chevronRight,
                size: m.iconSizeSmall,
                color: color,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
