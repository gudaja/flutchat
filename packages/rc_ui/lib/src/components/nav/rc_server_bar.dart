import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/src/components/rc_avatar.dart';
import 'package:rc_ui/src/components/rc_badge.dart';
import 'package:rc_ui/src/components/rc_icon_button.dart';
import 'package:rc_ui/src/components/rc_tap_target.dart';
import 'package:rc_ui/src/components/rc_tooltip.dart';
import 'package:rc_ui/src/theme/generated/rc_colors.g.dart';
import 'package:rc_ui/src/theme/generated/rc_icons.g.dart';
import 'package:rc_ui/src/theme/rc_metrics.dart';
import 'package:rc_ui/src/theme/rc_nav_theme.dart';

/// Stan konta na pasku serwerów, który wymaga uwagi.
enum RcServerAttention {
  /// Bez uwag.
  none,

  /// Brak połączenia z serwerem.
  offline,

  /// Sesja wygasła (trzeba się zalogować ponownie).
  expired,
}

/// Jedno konto na pasku serwerów.
@immutable
final class RcServerBarItem {
  const RcServerBarItem({
    required this.id,
    required this.name,
    this.mark,
    this.wholeMark = false,
    this.detail,
    this.image,
    this.mentions = 0,
    this.unread = false,
    this.muted = false,
    this.attention = RcServerAttention.none,
    this.enabled = true,
  });

  /// Klucz konta (stały przy przeciąganiu).
  final String id;

  /// Nazwa serwera do dymka i etykiety dla czytnika; źródło litery, gdy nie ma [mark].
  final String name;

  /// Źródło litery i koloru kafla bez [image], gdy sama [name] nie odróżnia serwerów
  /// (np. kilka serwerów z domyślną nazwą).
  final String? mark;

  /// Kafel bez [image] pokazuje cały [mark] (np. port serwera pod adresem IP), a nie jego
  /// pierwszy znak.
  final bool wholeMark;

  /// Drugi wiersz dymka, np. nazwa użytkownika i adres serwera.
  final String? detail;

  /// Logo serwera; do wczytania i po błędzie widać litery.
  final ImageProvider? image;

  /// Liczba wzmianek i wiadomości bezpośrednich (pigułka).
  final int mentions;

  /// Inne nieprzeczytane (kropka, gdy nie ma [mentions]).
  final bool unread;

  /// Powiadomienia serwera wyciszone.
  final bool muted;
  final RcServerAttention attention;

  /// Fałsz: konto jeszcze się otwiera i nie da się go wybrać.
  final bool enabled;
}

/// Napisy paska dla czytnika ekranu i dymków (rc_ui nie zna tłumaczeń aplikacji).
@immutable
final class RcServerBarLabels {
  const RcServerBarLabels({
    required this.add,
    required this.mentions,
    required this.unread,
    required this.muted,
    required this.offline,
    required this.expired,
    this.shortcut,
  });

  /// Przycisk dodania konta.
  final String add;

  /// Opis liczby wzmianek, np. „3 wzmianki”.
  final String Function(int count) mentions;
  final String unread;
  final String muted;
  final String offline;
  final String expired;

  /// Skrót klawiszowy konta o numerze 1…9, np. „Ctrl+1”; null bez skrótów.
  final String Function(int number)? shortcut;
}

/// Pionowy pasek serwerów jak w kliencie Rocket.Chat na komputer: logo albo litery serwera,
/// znacznik aktywnego konta, liczba wzmianek, kropka nieprzeczytanych, przeciąganie i „+”.
///
/// Przy myszy kolejność zmienia przytrzymanie i przeciągnięcie ([onReorder]), a menu konta
/// ([onMenu]) prawy przycisk albo klawisz menu. Na dotyku przytrzymanie otwiera menu (tam
/// aplikacja daje przesuwanie w górę i w dół), tak samo jak czytnik ekranu.
class RcServerBar extends StatelessWidget {
  const RcServerBar({
    required this.items,
    required this.selectedId,
    required this.onSelect,
    required this.labels,
    this.onReorder,
    this.onAdd,
    this.onMenu,
    super.key,
  });

  final List<RcServerBarItem> items;
  final String? selectedId;
  final ValueChanged<String> onSelect;
  final RcServerBarLabels labels;

  /// Nowa kolejność: element z `oldIndex` na miejsce `newIndex` (liczone po jego usunięciu).
  final void Function(int oldIndex, int newIndex)? onReorder;
  final VoidCallback? onAdd;

  /// Menu konta przy elemencie `anchor` (wylogowanie, wyciszenie, motyw).
  final void Function(String id, BuildContext anchor)? onMenu;

  /// Szerokość paska dla [metrics]: kafel i odstępy po bokach.
  static double widthFor(RcMetrics metrics) =>
      _tileSize(metrics) + metrics.spacing(16);

  static double _tileSize(RcMetrics m) => m.buttonHeightLarge;

  @override
  Widget build(BuildContext context) => RcNavScope(
    child: Builder(
      builder: (context) {
        final m = RcMetrics.of(context);
        final nav = RcNavTheme.of(context);
        final list = ReorderableListView.builder(
          buildDefaultDragHandles: false,
          padding: EdgeInsets.symmetric(vertical: m.spacing(8)),
          itemCount: items.length,
          onReorderItem: (from, to) => onReorder?.call(from, to),
          proxyDecorator: (child, _, _) => child,
          itemBuilder: (context, index) {
            final item = items[index];
            final tile = _ServerTile(
              item: item,
              selected: item.id == selectedId,
              number: index + 1,
              labels: labels,
              onSelect: item.enabled ? () => onSelect(item.id) : null,
              onMenu: onMenu == null
                  ? null
                  : (anchor) => onMenu!(item.id, anchor),
            );
            return KeyedSubtree(
              key: ValueKey(item.id),
              // Na dotyku przytrzymanie otwiera menu (z przesuwaniem), przy myszy przeciąga.
              child: onReorder == null || m.profile == RcInputProfile.touch
                  ? tile
                  : ReorderableDelayedDragStartListener(
                      index: index,
                      child: tile,
                    ),
            );
          },
        );
        // Material, nie samo tło: pasek stoi obok Scaffoldu, a litery kafli potrzebują
        // domyślnego stylu tekstu (bez niego ostrzegawcze żółte podkreślenie).
        return Material(
          color: nav.surfaceDefault,
          child: SizedBox(
            width: widthFor(m),
            child: Column(
              children: [
                Expanded(child: list),
                if (onAdd != null)
                  Padding(
                    padding: EdgeInsets.only(bottom: m.spacing(8)),
                    child: RcTooltip(
                      message: labels.add,
                      child: RcIconButton(
                        icon: RcIcons.plus,
                        semanticLabel: labels.add,
                        onPressed: onAdd,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

class _ServerTile extends StatelessWidget {
  const _ServerTile({
    required this.item,
    required this.selected,
    required this.number,
    required this.labels,
    required this.onSelect,
    required this.onMenu,
  });

  final RcServerBarItem item;
  final bool selected;
  final int number;
  final RcServerBarLabels labels;
  final VoidCallback? onSelect;
  final void Function(BuildContext anchor)? onMenu;

  String get _semantics => [
    item.name,
    ?item.detail,
    if (item.mentions > 0)
      labels.mentions(item.mentions)
    else if (item.unread)
      labels.unread,
    if (item.muted) labels.muted,
    if (item.attention == RcServerAttention.offline) labels.offline,
    if (item.attention == RcServerAttention.expired) labels.expired,
  ].join(', ');

  String get _tooltip {
    final shortcut = number <= 9 ? labels.shortcut?.call(number) : null;
    return [
      if (shortcut == null) item.name else '${item.name} ($shortcut)',
      ?item.detail,
      if (item.attention == RcServerAttention.offline) labels.offline,
      if (item.attention == RcServerAttention.expired) labels.expired,
    ].join('\n');
  }

  @override
  Widget build(BuildContext context) {
    final m = RcMetrics.of(context);
    final nav = RcNavTheme.of(context);
    final c = RcColors.of(context);
    final size = RcServerBar._tileSize(m);
    final indicatorWidth = m.spacing(4);
    final menu = onMenu;
    final touch = m.profile == RcInputProfile.touch;
    final tile = RcTapTarget(
      onTap: onSelect,
      onLongPress: touch && menu != null ? () => menu(context) : null,
      selected: selected,
      semanticLabel: _semantics,
      excludeVisualSemantics: true,
      builder: (context, state) {
        final avatar = RcAvatar(
          name: item.mark ?? item.name,
          letters: item.wholeMark ? item.mark : null,
          size: size,
          kind: RcAvatarKind.group,
          image: item.image,
        );
        final badge = item.mentions > 0
            ? RcBadge(
                label: item.mentions > 99 ? '99+' : '${item.mentions}',
                variant: RcBadgeVariant.danger,
              )
            : item.unread
            ? const RcBadge.small(variant: RcBadgeVariant.primary)
            : null;
        final corner = switch (item.attention) {
          RcServerAttention.expired => RcIcons.circleExclamation,
          RcServerAttention.offline => RcIcons.signal,
          RcServerAttention.none when !item.enabled => RcIcons.cloudArrowDown,
          RcServerAttention.none => item.muted ? RcIcons.bellOff : null,
        };
        final highlight = state.hovered || state.focused;
        return SizedBox(
          height: size + m.spacing(8),
          child: Row(
            children: [
              // Znacznik aktywnego konta (przy kropce nieprzeczytanych krótszy, jak w oryginale).
              SizedBox(
                width: m.spacing(8),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: AnimatedContainer(
                    duration: MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : kThemeAnimationDuration,
                    width: indicatorWidth,
                    height: selected
                        ? size
                        : highlight
                        ? size / 2
                        : 0,
                    decoration: BoxDecoration(
                      color: nav.fontActive,
                      borderRadius: BorderRadiusDirectional.horizontal(
                        end: Radius.circular(m.radiusFull),
                      ),
                    ),
                  ),
                ),
              ),
              DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(m.radiusMedium),
                  border: state.focused
                      ? Border.all(
                          color: c.strokeHighlight,
                          width: m.borderMedium,
                        )
                      : null,
                ),
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    avatar,
                    if (badge != null)
                      PositionedDirectional(
                        top: -m.spacing(4),
                        end: -m.spacing(4),
                        child: badge,
                      ),
                    if (corner != null)
                      PositionedDirectional(
                        bottom: -m.spacing(6),
                        end: -m.spacing(6),
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: nav.surfaceDefault,
                            shape: BoxShape.circle,
                          ),
                          child: Padding(
                            padding: EdgeInsets.all(m.borderMedium),
                            child: Icon(
                              corner,
                              size: m.iconSizeSmall,
                              color: item.attention == RcServerAttention.expired
                                  ? c.statusFontOnDanger
                                  : nav.fontDefault,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
    final withMenu = menu == null
        ? tile
        : Builder(
            builder: (anchor) => GestureDetector(
              onSecondaryTap: () => menu(anchor),
              child: Actions(
                actions: {
                  _MenuIntent: CallbackAction<_MenuIntent>(
                    onInvoke: (_) => menu(anchor),
                  ),
                },
                child: Shortcuts(
                  shortcuts: const {
                    SingleActivator(LogicalKeyboardKey.contextMenu):
                        _MenuIntent(),
                    SingleActivator(LogicalKeyboardKey.f10, shift: true):
                        _MenuIntent(),
                  },
                  // Czytnik ekranu: menu długim przytrzymaniem zamiast prawego przycisku.
                  child: Semantics(
                    onLongPress: () => menu(anchor),
                    child: tile,
                  ),
                ),
              ),
            ),
          );
    // Dymek tylko przy myszy: na dotyku przytrzymanie należy do menu.
    return touch ? withMenu : RcTooltip(message: _tooltip, child: withMenu);
  }
}

class _MenuIntent extends Intent {
  const _MenuIntent();
}
