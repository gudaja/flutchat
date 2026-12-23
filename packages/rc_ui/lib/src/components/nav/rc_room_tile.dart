import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/src/components/nav/rc_inset_focus_ring.dart';
import 'package:rc_ui/src/components/rc_avatar.dart';
import 'package:rc_ui/src/components/rc_badge.dart';
import 'package:rc_ui/src/components/rc_status_bullet.dart';
import 'package:rc_ui/src/components/rc_tap_target.dart';
import 'package:rc_ui/src/theme/rc_metrics.dart';
import 'package:rc_ui/src/theme/rc_nav_theme.dart';
import 'package:rc_ui/src/theme/rc_typography.dart';

/// Gęstość listy pokoi: preferencja `sidebarViewMode`, nie motyw (§2.7).
enum RcRoomTileDensity { condensed, medium, extended }

/// Wiersz listy pokoi (`fuselage/components/Sidebar/SidebarItem`).
///
/// Zawsze w palecie nawigacji ([RcNavScope]). Wysokość z `RcMetrics` jest
/// minimalna: większy tekst powiększa wiersz zamiast go ucinać. Gęstość
/// `extended` ma drugą linię z [preview] i godzinę [time] po prawej.
class RcRoomTile extends StatelessWidget {
  const RcRoomTile({
    required this.title,
    required this.onTap,
    this.density = RcRoomTileDensity.medium,
    this.icon,
    this.titleIcon,
    this.presence,
    this.avatarName,
    this.avatarImage,
    this.avatarKind = RcAvatarKind.room,
    this.preview,
    this.time,
    this.unread = false,
    this.badge,
    this.badgeVariant = RcBadgeVariant.secondary,
    this.selected = false,
    this.semanticLabel,
    this.focusNode,
    this.autofocus = false,
    super.key,
  });

  final String title;

  /// `null` wyłącza wiersz.
  final VoidCallback? onTap;
  final RcRoomTileDensity density;

  /// Ikona rodzaju pokoju przed tytułem (np. `RcIcons.hash`).
  final IconData? icon;

  /// Mała ikona zaraz za tytułem (np. klucz pokoju szyfrowanego); opis należy podać
  /// w [semanticLabel].
  final IconData? titleIcon;

  /// Obecność rozmówcy: kropka statusu zamiast [icon].
  final RcPresence? presence;

  /// Nazwa do awatara; `null` ukrywa awatar (preferencja „Avatars”).
  final String? avatarName;
  final ImageProvider? avatarImage;
  final RcAvatarKind avatarKind;

  /// Ostatnia wiadomość (tylko gęstość `extended`).
  final String? preview;

  /// Czas ostatniej aktywności (tylko gęstość `extended`).
  final String? time;

  /// Nowe wiadomości: jaśniejszy tekst w grubości 500 i wyróżniony podgląd.
  final bool unread;

  /// Tekst licznika (np. „3”); `null` bez licznika.
  final String? badge;
  final RcBadgeVariant badgeVariant;
  final bool selected;

  /// Pełny opis dla czytnika ekranu (tytuł, liczniki, podgląd). Zastępuje
  /// teksty wiersza; bez niego czytnik przeczyta je po kolei.
  final String? semanticLabel;
  final FocusNode? focusNode;
  final bool autofocus;

  /// Bok awatara w wierszu o gęstości [density] (np. do rozmiaru obrazu z serwera).
  static double avatarSizeOf(BuildContext context, RcRoomTileDensity density) {
    final m = RcMetrics.of(context);
    return switch (density) {
      RcRoomTileDensity.condensed => m.roomAvatarCondensed,
      RcRoomTileDensity.medium => m.roomAvatarMedium,
      RcRoomTileDensity.extended => m.roomAvatarExtended,
    };
  }

  @override
  Widget build(BuildContext context) => RcNavScope(
    child: RcTapTarget(
      onTap: onTap,
      semanticLabel: semanticLabel,
      excludeVisualSemantics: semanticLabel != null,
      selected: selected,
      focusNode: focusNode,
      autofocus: autofocus,
      expandHitArea: false,
      builder: _visual,
    ),
  );

  Widget _visual(BuildContext context, RcInteraction state) {
    final nav = RcNavTheme.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final extended = density == RcRoomTileDensity.extended;
    final minHeight = switch (density) {
      RcRoomTileDensity.condensed => m.roomRowCondensed,
      RcRoomTileDensity.medium => m.roomRowMedium,
      RcRoomTileDensity.extended => m.roomRowExtended,
    };
    final avatarSize = avatarSizeOf(context, density);
    final active = unread || selected;
    final color = active ? nav.fontActive : nav.fontDefault;
    final TextStyle titleStyle;
    // Zaznaczony wiersz ma tytuł jak nieprzeczytany (wzorzec sidebar-lista).
    if (m.isTouch) {
      titleStyle = active ? t.p1m : t.p1;
    } else {
      titleStyle = active ? t.p2m : t.p2;
    }
    final infoStyle = (unread ? t.c2 : t.c1).copyWith(
      color: unread ? nav.fontActive : nav.colors.fontSecondaryInfo,
    );
    final background = state.pressed || selected
        ? nav.surfaceSelected
        : state.hovered
        ? nav.surfaceHover
        : Colors.transparent;

    Widget text(String value, TextStyle style) => Text.rich(
      rcTextWithEmoji(value, style),
      maxLines: 1,
      softWrap: false,
      overflow: TextOverflow.ellipsis,
      style: style,
    );

    final status = presence;
    final kind = icon;
    final mark = status != null
        ? RcStatusBullet(status: status)
        : kind != null
        ? Icon(kind, size: m.iconSize, color: color)
        : null;
    final titleRow = Row(
      children: [
        if (mark != null) ...[
          SizedBox.square(
            dimension: m.iconSize,
            child: Center(child: mark),
          ),
          SizedBox(width: m.spacing(4)),
        ],
        if (titleIcon case final after?) ...[
          Flexible(child: text(title, titleStyle.copyWith(color: color))),
          SizedBox(width: m.spacing(4)),
          Icon(after, size: m.iconSizeSmall, color: color),
          const Spacer(),
        ] else
          Expanded(child: text(title, titleStyle.copyWith(color: color))),
        if (extended && time != null) ...[
          SizedBox(width: m.spacing(4)),
          text(time!, infoStyle),
        ],
        if (!extended && badge != null) ...[
          SizedBox(width: m.spacing(4)),
          RcBadge(label: badge!, variant: badgeVariant),
        ],
      ],
    );
    final secondRow = extended && (preview != null || badge != null)
        ? Row(
            children: [
              Expanded(child: text(preview ?? '', infoStyle)),
              if (badge != null) ...[
                SizedBox(width: m.spacing(4)),
                RcBadge(label: badge!, variant: badgeVariant),
              ],
            ],
          )
        : null;

    final name = avatarName;
    return RcInsetFocusRing(
      visible: state.focused,
      radius: m.radiusSmall,
      child: Container(
        constraints: BoxConstraints(minHeight: minHeight),
        padding: m.roomRowPadding,
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(m.radiusSmall),
        ),
        child: Row(
          children: [
            if (name != null) ...[
              RcAvatar(
                name: name,
                size: avatarSize,
                kind: avatarKind,
                image: avatarImage,
              ),
              SizedBox(width: extended ? m.roomRowGapExtended : m.roomRowGap),
            ],
            Expanded(
              child: secondRow == null
                  ? titleRow
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [titleRow, secondRow],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
