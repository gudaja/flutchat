import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/src/components/nav/rc_inset_focus_ring.dart';
import 'package:rc_ui/src/components/rc_avatar.dart';
import 'package:rc_ui/src/components/rc_badge.dart';
import 'package:rc_ui/src/components/rc_browser_context_menu.dart';
import 'package:rc_ui/src/components/rc_icon_button.dart';
import 'package:rc_ui/src/components/rc_status_bullet.dart';
import 'package:rc_ui/src/components/rc_tap_target.dart';
import 'package:rc_ui/src/message/rc_bidi.dart';
import 'package:rc_ui/src/theme/generated/rc_icons.g.dart';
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
///
/// Z [onMenu] wiersz ma menu jak `RoomMenu` oryginału: przycisk ⋮ po najechaniu myszą
/// i przy fokusie w wierszu, prawy przycisk myszy, przytrzymanie, klawisz menu
/// i Shift+F10.
class RcRoomTile extends StatefulWidget {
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
    this.onMenu,
    this.menuLabel,
    super.key,
  }) : assert(onMenu == null || menuLabel != null);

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

  /// Otwiera menu wiersza przy prostokącie `anchor` (wskaźnik albo cały wiersz);
  /// `kind` mówi, czym je otwarto (dotyk daje arkusz).
  /// Kończy się po zamknięciu menu: do tego czasu ⋮ zostaje, więc fokus ma dokąd wrócić.
  final Future<void> Function(Rect anchor, PointerDeviceKind? kind)? onMenu;

  /// Etykieta przycisku ⋮ i akcji czytnika ekranu.
  final String? menuLabel;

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
  State<RcRoomTile> createState() => _RcRoomTileState();
}

class _RcRoomTileState extends State<RcRoomTile> {
  bool _hovered = false;
  bool _focusWithin = false;
  bool _menuOpen = false;

  Future<void> _open(Rect anchor, PointerDeviceKind? kind) async {
    final menu = widget.onMenu;
    if (menu == null || _menuOpen) return;
    setState(() => _menuOpen = true);
    try {
      await menu(anchor, kind);
    } finally {
      if (mounted) setState(() => _menuOpen = false);
    }
  }

  Rect _tileRect() {
    final box = context.findRenderObject()! as RenderBox;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  void _menuForTile([PointerDeviceKind? kind]) =>
      unawaited(_open(_tileRect(), kind));

  void _onPointerDown(PointerDownEvent event) {
    if (event.kind == PointerDeviceKind.mouse &&
        event.buttons & kSecondaryMouseButton != 0) {
      // Na web bez menu przeglądarki nad menu pokoju (NAP-34).
      if (widget.onMenu != null) RcBrowserContextMenu.suppressFor(event);
      unawaited(
        _open(
          Rect.fromLTWH(event.position.dx, event.position.dy, 0, 0),
          event.kind,
        ),
      );
    }
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent || widget.onMenu == null) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    final shiftF10 =
        key == LogicalKeyboardKey.f10 &&
        HardwareKeyboard.instance.isShiftPressed;
    if (key != LogicalKeyboardKey.contextMenu && !shiftF10) {
      return KeyEventResult.ignored;
    }
    _menuForTile();
    return KeyEventResult.handled;
  }

  void _setHovered(bool value) {
    if (_hovered != value) setState(() => _hovered = value);
  }

  @override
  Widget build(BuildContext context) {
    final w = widget;
    final menu = w.onMenu;
    final m = RcMetrics.of(context);
    // Jak w oryginale ⋮ jest tylko pod myszą i przy fokusie w wierszu; na dotyku menu
    // otwiera przytrzymanie.
    final showMenu =
        menu != null && !m.isTouch && (_hovered || _focusWithin || _menuOpen);
    Widget tile = RcTapTarget(
      onTap: w.onTap,
      onLongPress: menu == null
          ? null
          : () => _menuForTile(PointerDeviceKind.touch),
      semanticLabel: w.semanticLabel,
      excludeVisualSemantics: w.semanticLabel != null,
      selected: w.selected,
      focusNode: w.focusNode,
      autofocus: w.autofocus,
      expandHitArea: false,
      builder: (context, state) => _visual(context, state, menu: showMenu),
    );
    if (menu == null) return RcNavScope(child: tile);
    tile = Stack(
      children: [
        tile,
        if (showMenu)
          PositionedDirectional(
            end: m.roomRowPadding.right,
            top: 0,
            bottom: 0,
            child: Center(
              child: Builder(
                builder: (button) => RcIconButton(
                  icon: RcIcons.kebab,
                  size: RcIconButtonSize.small,
                  semanticLabel: w.menuLabel!,
                  onPressed: () {
                    final box = button.findRenderObject()! as RenderBox;
                    unawaited(
                      _open(box.localToGlobal(Offset.zero) & box.size, null),
                    );
                  },
                ),
              ),
            ),
          ),
      ],
    );
    return RcNavScope(
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        includeSemantics: false,
        onFocusChange: (value) => setState(() => _focusWithin = value),
        onKeyEvent: _onKey,
        child: MouseRegion(
          onEnter: (_) => _setHovered(true),
          onExit: (_) => _setHovered(false),
          child: Listener(onPointerDown: _onPointerDown, child: tile),
        ),
      ),
    );
  }

  Widget _visual(
    BuildContext context,
    RcInteraction state, {
    required bool menu,
  }) {
    final w = widget;
    final nav = RcNavTheme.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final extended = w.density == RcRoomTileDensity.extended;
    final minHeight = switch (w.density) {
      RcRoomTileDensity.condensed => m.roomRowCondensed,
      RcRoomTileDensity.medium => m.roomRowMedium,
      RcRoomTileDensity.extended => m.roomRowExtended,
    };
    final avatarSize = RcRoomTile.avatarSizeOf(context, w.density);
    final active = w.unread || w.selected;
    final color = active ? nav.fontActive : nav.fontDefault;
    final TextStyle titleStyle;
    // Zaznaczony wiersz ma tytuł jak nieprzeczytany (wzorzec sidebar-lista).
    if (m.isTouch) {
      titleStyle = active ? t.p1m : t.p1;
    } else {
      titleStyle = active ? t.p2m : t.p2;
    }
    final infoStyle = (w.unread ? t.c2 : t.c1).copyWith(
      color: w.unread ? nav.fontActive : nav.colors.fontSecondaryInfo,
    );
    final background = state.pressed || w.selected
        ? nav.surfaceSelected
        : state.hovered || _hovered
        ? nav.surfaceHover
        : Colors.transparent;

    // Nazwa pokoju jako wstawka (jak `<bdi>`), gdy pisana w innym kierunku.
    final direction = Directionality.of(context);
    Widget text(String value, TextStyle style) => Text.rich(
      rcTextWithEmoji(value, style),
      maxLines: 1,
      softWrap: false,
      overflow: TextOverflow.ellipsis,
      style: style,
    );

    final status = w.presence;
    final kind = w.icon;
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
        if (w.titleIcon case final after?) ...[
          Flexible(
            child: text(
              rcBidiIsolate(w.title, direction),
              titleStyle.copyWith(color: color),
            ),
          ),
          SizedBox(width: m.spacing(4)),
          Icon(after, size: m.iconSizeSmall, color: color),
          const Spacer(),
        ] else
          Expanded(
            child: text(
              rcBidiIsolate(w.title, direction),
              titleStyle.copyWith(color: color),
            ),
          ),
        if (extended && w.time != null) ...[
          SizedBox(width: m.spacing(4)),
          text(w.time!, infoStyle),
        ],
        if (!extended && w.badge != null) ...[
          SizedBox(width: m.spacing(4)),
          RcBadge(label: w.badge!, variant: w.badgeVariant),
        ],
      ],
    );
    final secondRow = extended && (w.preview != null || w.badge != null)
        ? Row(
            children: [
              Expanded(child: text(w.preview ?? '', infoStyle)),
              if (w.badge != null) ...[
                SizedBox(width: m.spacing(4)),
                RcBadge(label: w.badge!, variant: w.badgeVariant),
              ],
            ],
          )
        : null;

    final name = w.avatarName;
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
                kind: w.avatarKind,
                image: w.avatarImage,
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
            // Miejsce na przycisk ⋮ leżący nad wierszem.
            if (menu) SizedBox(width: m.spacing(4) + m.iconButtonSizeSmall),
          ],
        ),
      ),
    );
  }
}
