import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/src/components/rc_avatar.dart';
import 'package:rc_ui/src/components/rc_status_bullet.dart';
import 'package:rc_ui/src/components/rc_tap_target.dart';
import 'package:rc_ui/src/message/rc_pressable.dart' show RcFocusRing;
import 'package:rc_ui/src/theme/rc_metrics.dart';
import 'package:rc_ui/src/theme/rc_nav_theme.dart';

/// Górny pasek aplikacji (`.rcx-navbar`): przyciski z lewej, pole szukania
/// pośrodku i przyciski z prawej.
///
/// Zawsze w palecie nawigacji. Wysokość co najmniej 45 (padding 8/16,
/// przyciski 28 i linia 1 u dołu); większy tekst powiększa pasek. Na
/// telefonie pasek sięga pod pasek stanu systemu.
class RcAppTopBar extends StatelessWidget {
  const RcAppTopBar({
    this.leading = const [],
    this.search,
    this.trailing = const [],
    this.searchBelow = false,
    super.key,
  });

  /// Pole szukania w drugim wierszu, na całą szerokość: na wąskim oknie albo przy
  /// dużym tekście obok przycisków zostałoby za mało miejsca.
  final bool searchBelow;

  /// Zwykle `RcIconButton` (menu, nowa rozmowa).
  final List<Widget> leading;

  /// Zwykle `RcSearchField` w rozmiarze `small`; zajmuje wolne miejsce, ale
  /// nie więcej niż `RcMetrics.topBarSearchMaxWidth`.
  final Widget? search;

  /// Zwykle [RcAccountButton].
  final List<Widget> trailing;

  @override
  Widget build(BuildContext context) => RcNavScope(
    child: Builder(
      builder: (context) {
        final nav = RcNavTheme.of(context);
        final m = RcMetrics.of(context);
        final gap = SizedBox(width: m.spacing(8));
        List<Widget> spaced(List<Widget> items) => [
          for (var i = 0; i < items.length; i++) ...[if (i > 0) gap, items[i]],
        ];
        final field = search;
        final decoration = BoxDecoration(
          color: nav.surfaceDefault,
          border: Border(
            bottom: BorderSide(
              color: nav.strokeExtraLight,
              width: m.borderDefault,
            ),
          ),
        );
        return DecoratedBox(
          decoration: decoration,
          // Linia u dołu wlicza się do wysokości paska.
          child: Padding(
            padding: decoration.padding,
            child: SafeArea(
              bottom: false,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: m.topBarHeight - m.borderDefault,
                ),
                child: Padding(
                  padding: m.topBarPadding,
                  child: searchBelow && field != null
                      ? Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                ...spaced(leading),
                                const Spacer(),
                                ...spaced(trailing),
                              ],
                            ),
                            SizedBox(height: m.spacing(8)),
                            field,
                          ],
                        )
                      : Row(
                          children: [
                            ...spaced(leading),
                            Expanded(
                              child: field == null
                                  ? const SizedBox.shrink()
                                  : Padding(
                                      padding: EdgeInsets.symmetric(
                                        horizontal: m.spacing(8),
                                      ),
                                      child: Align(
                                        heightFactor: 1,
                                        child: ConstrainedBox(
                                          constraints: BoxConstraints(
                                            maxWidth: m.topBarSearchMaxWidth,
                                          ),
                                          child: field,
                                        ),
                                      ),
                                    ),
                            ),
                            ...spaced(trailing),
                          ],
                        ),
                ),
              ),
            ),
          ),
        );
      },
    ),
  );
}

/// Awatar zalogowanego użytkownika w górnym pasku: otwiera menu konta.
///
/// Wygląd 28 z kropką statusu; na dotyku obszar trafienia 48. [onPressed]
/// dostaje kontekst przycisku, żeby menu mogło się przy nim zakotwiczyć.
class RcAccountButton extends StatelessWidget {
  const RcAccountButton({
    required this.name,
    required this.semanticLabel,
    required this.onPressed,
    this.image,
    this.presence,
    this.focusNode,
    super.key,
  });

  final String name;
  final String semanticLabel;
  final ValueChanged<BuildContext>? onPressed;
  final ImageProvider? image;
  final RcPresence? presence;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) {
    final pressed = onPressed;
    return RcNavScope(
      child: Builder(
        builder: (context) => RcTapTarget(
          onTap: pressed == null ? null : () => pressed(context),
          semanticLabel: semanticLabel,
          focusNode: focusNode,
          builder: (context, state) {
            final m = RcMetrics.of(context);
            return RcFocusRing(
              visible: state.focused,
              child: RcAvatar(
                name: name,
                size: m.iconButtonSize,
                image: image,
                presence: presence,
              ),
            );
          },
        ),
      ),
    );
  }
}
