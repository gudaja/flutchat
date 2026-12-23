import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/src/components/rc_action_sheet.dart';
import 'package:rc_ui/src/components/rc_tooltip.dart';
import 'package:rc_ui/src/theme/generated/rc_colors.g.dart';
import 'package:rc_ui/src/theme/generated/rc_icons.g.dart';
import 'package:rc_ui/src/theme/rc_metrics.dart';
import 'package:rc_ui/src/theme/rc_shadows.dart';
import 'package:rc_ui/src/theme/rc_typography.dart';

/// Pozycja menu: ikona, tekst i wartość zwracana po wyborze.
@immutable
final class RcMenuItem<T> {
  const RcMenuItem({
    required this.value,
    required this.label,
    this.icon,
    this.danger = false,
    this.enabled = true,
    this.leading,
    this.selected,
  });

  final T value;
  final String label;
  final IconData? icon;

  /// Widżet przed tekstem zamiast [icon] (np. kropka statusu).
  final Widget? leading;

  /// Pozycja wyboru (opcja albo przełącznik): `true` rysuje znacznik na końcu,
  /// `false` zostawia na niego miejsce; czytnik ekranu ogłasza stan zaznaczenia.
  final bool? selected;

  /// Akcja nieodwracalna (np. „Zgłoś”, „Usuń”): tekst i ikona `fontDanger`.
  final bool danger;

  /// Nieaktywna pozycja jest widoczna, ale nie da się jej wybrać ani na niej
  /// ustawić fokusu.
  final bool enabled;
}

/// Grupa pozycji z opcjonalnym nagłówkiem; grupy rozdziela linia.
@immutable
final class RcMenuSection<T> {
  const RcMenuSection({required this.items, this.title, this.compact = false});

  /// Nagłówek sekcji (c2, `fontHint`), np. „Utwórz”.
  final String? title;
  final List<RcMenuItem<T>> items;

  /// Pozycje w rzędzie jako same znaki ([RcMenuItem.leading] albo ikona), np. szybkie
  /// reakcje; [RcMenuItem.label] w podpowiedzi i dla czytnika ekranu. Strzałki w lewo
  /// i w prawo przechodzą między nimi jak w górę i w dół.
  final bool compact;
}

/// Sposób pokazania menu.
enum RcMenuPresentation {
  /// Według szerokości okna i rodzaju wskaźnika (§3.1 specyfikacji).
  auto,

  /// Okienko przy przycisku (desktop, web ≥ 768).
  popover,

  /// Arkusz od dołu (telefon, dotyk, okno < 768).
  sheet,
}

/// Rozstrzyga [RcMenuPresentation.auto]: arkusz przy oknie węższym niż
/// [RcBreakpoints.md], przy dotyku ([pointerKind] albo profil dotykowy bez
/// podłączonej myszy), w pozostałych przypadkach okienko.
RcMenuPresentation resolveRcMenuPresentation(
  BuildContext context, {
  PointerDeviceKind? pointerKind,
}) {
  final narrow = MediaQuery.sizeOf(context).width < RcBreakpoints.md;
  final touchPointer = switch (pointerKind) {
    PointerDeviceKind.touch ||
    PointerDeviceKind.stylus ||
    PointerDeviceKind.invertedStylus => true,
    PointerDeviceKind.mouse || PointerDeviceKind.trackpad => false,
    // Bez wiedzy o wskaźniku: profil dotykowy, chyba że jest mysz.
    _ =>
      RcMetrics.of(context).isTouch &&
          !RendererBinding.instance.mouseTracker.mouseIsConnected,
  };
  return narrow || touchPointer
      ? RcMenuPresentation.sheet
      : RcMenuPresentation.popover;
}

/// Otwiera menu i zwraca wartość wybranej pozycji (`null` po zamknięciu bez
/// wyboru).
///
/// [context] to kontekst przycisku, który otwiera menu: okienko pojawia się
/// pod nim (albo nad nim, gdy brak miejsca) i nigdy nie wychodzi poza ekran.
/// [anchorRect] (w układzie nakładki nawigatora) zastępuje prostokąt przycisku.
/// Strzałki, Home i End przesuwają fokus, Enter i spacja wybierają, Esc
/// i kliknięcie obok zamykają. Po zamknięciu fokus wraca do przycisku.
/// Menu otwarte klawiszem ma fokus na pierwszej pozycji; otwarte myszą albo
/// dotykiem nie podświetla żadnej, a pierwsza strzałka ją wskazuje.
///
/// [pointerKind] to rodzaj wskaźnika, którym otwarto menu (jeśli znany);
/// wpływa na wybór między okienkiem a arkuszem.
///
/// [live] zmienia pozycje otwartego menu (np. po zmianie uprawnień na serwerze):
/// menu pokazuje zawsze jego bieżącą wartość, a bez pozycji zamyka się bez wyboru.
/// [sections] to wtedy tylko stan początkowy.
Future<T?> showRcMenu<T>({
  required BuildContext context,
  required List<RcMenuSection<T>> sections,
  ValueListenable<List<RcMenuSection<T>>>? live,
  String? semanticLabel,
  Rect? anchorRect,
  RcMenuPresentation presentation = RcMenuPresentation.auto,
  PointerDeviceKind? pointerKind,
  bool useRootNavigator = true,
}) async {
  // Przycisk otwarty z klawiatury woła nas, gdy Enter albo spacja jest
  // jeszcze wciśnięta. Po kliknięciu myszą tryb podświetlenia też jest
  // klawiaturowy, więc fokus na pozycji pokazałby jej ramkę bez powodu.
  final focusFirstItem =
      HardwareKeyboard.instance.logicalKeysPressed.isNotEmpty;
  final mode = presentation == RcMenuPresentation.auto
      ? resolveRcMenuPresentation(context, pointerKind: pointerKind)
      : presentation;
  if (mode == RcMenuPresentation.sheet) {
    return showRcActionSheet<T>(
      context: context,
      semanticLabel: semanticLabel,
      useRootNavigator: useRootNavigator,
      builder: (context) => _LiveSections<T>(
        initial: sections,
        live: live,
        builder: (context, sections) => RcMenuList<T>(
          sections: sections,
          semanticLabel: semanticLabel,
          focusFirstItem: focusFirstItem,
          onSelected: (value) => Navigator.of(context).pop(value),
        ),
      ),
    );
  }

  final navigator = Navigator.of(context, rootNavigator: useRootNavigator);
  final overlay = navigator.overlay!.context.findRenderObject()! as RenderBox;
  final rect =
      anchorRect ??
      () {
        final box = context.findRenderObject()! as RenderBox;
        return MatrixUtils.transformRect(
          box.getTransformTo(overlay),
          Offset.zero & box.size,
        );
      }();
  final previous = FocusManager.instance.primaryFocus;
  final result = await navigator.push(
    _PopoverRoute<T>(
      anchor: rect,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      reduceMotion: MediaQuery.disableAnimationsOf(context),
      builder: (context) => _LiveSections<T>(
        initial: sections,
        live: live,
        builder: (context, sections) => RcMenuPanel<T>(
          sections: sections,
          semanticLabel: semanticLabel,
          focusFirstItem: focusFirstItem,
          onSelected: (value) => Navigator.of(context).pop(value),
        ),
      ),
    ),
  );
  if (previous != null && previous.context != null) previous.requestFocus();
  return result;
}

/// Treść menu z bieżącymi sekcjami [live] (albo stałymi [initial]); bez pozycji zamyka
/// trasę menu.
class _LiveSections<T> extends StatefulWidget {
  const _LiveSections({
    required this.initial,
    required this.live,
    required this.builder,
  });

  final List<RcMenuSection<T>> initial;
  final ValueListenable<List<RcMenuSection<T>>>? live;
  final Widget Function(BuildContext context, List<RcMenuSection<T>> sections)
  builder;

  @override
  State<_LiveSections<T>> createState() => _LiveSectionsState<T>();
}

class _LiveSectionsState<T> extends State<_LiveSections<T>> {
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    widget.live?.addListener(_changed);
  }

  @override
  void dispose() {
    widget.live?.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (!mounted || _closing) return;
    final empty = widget.live!.value.every((s) => s.items.isEmpty);
    if (!empty) {
      setState(() {});
      return;
    }
    // Nic do wyboru: menu znika, jakby zamknięto je bez wyboru.
    _closing = true;
    final route = ModalRoute.of(context);
    if (route != null && route.isActive) {
      Navigator.of(context).removeRoute(route);
    }
  }

  @override
  Widget build(BuildContext context) {
    final sections = [
      for (final section in widget.live?.value ?? widget.initial)
        if (section.items.isNotEmpty) section,
    ];
    return widget.builder(context, sections);
  }
}

/// Okienko z treścią z [builder] przy prostokącie [anchorRect] (w układzie
/// nakładki nawigatora), ułożone jak menu z [showRcMenu]: pod nim albo nad
/// nim, zawsze w obrębie ekranu. Wygląd okienka rysuje [builder]. Esc
/// i kliknięcie obok zamykają je; fokus wraca potem tam, gdzie był.
Future<T?> showRcPopover<T>({
  required BuildContext context,
  required Rect anchorRect,
  required WidgetBuilder builder,
  bool useRootNavigator = true,
}) async {
  final previous = FocusManager.instance.primaryFocus;
  final result = await Navigator.of(context, rootNavigator: useRootNavigator)
      .push(
        _PopoverRoute<T>(
          anchor: anchorRect,
          barrierLabel: MaterialLocalizations.of(context)
              .modalBarrierDismissLabel,
          reduceMotion: MediaQuery.disableAnimationsOf(context),
          builder: builder,
        ),
      );
  if (previous != null && previous.context != null) previous.requestFocus();
  return result;
}

/// Okienko menu: [RcMenuList] na tle `surfaceLight` z ramką i cieniem
/// `elevation2`, szerokie na najdłuższą pozycję (co najmniej
/// `RcMetrics.menuMinWidth`). Przewija się, gdy brak miejsca w pionie.
class RcMenuPanel<T> extends StatelessWidget {
  const RcMenuPanel({
    required this.sections,
    required this.onSelected,
    this.semanticLabel,
    this.autofocus = true,
    this.focusFirstItem = true,
    super.key,
  });

  final List<RcMenuSection<T>> sections;
  final ValueChanged<T> onSelected;
  final String? semanticLabel;
  final bool autofocus;

  /// Zob. [RcMenuList.focusFirstItem].
  final bool focusFirstItem;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final shadows = RcShadows.of(context);
    final border = Border.all(
      color: shadows.elevationBorder,
      width: m.borderDefault,
    );
    return ConstrainedBox(
      constraints: BoxConstraints(minWidth: m.menuMinWidth),
      child: IntrinsicWidth(
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: c.surfaceLight,
            borderRadius: BorderRadius.circular(m.radiusMedium),
            border: border,
            boxShadow: shadows.elevation2,
          ),
          // Treść zaczyna się za ramką, nie pod nią.
          child: Padding(
            padding: border.dimensions,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(m.radiusMedium),
              child: SingleChildScrollView(
                child: RcMenuList<T>(
                  sections: sections,
                  onSelected: onSelected,
                  semanticLabel: semanticLabel,
                  autofocus: autofocus,
                  focusFirstItem: focusFirstItem,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Lista sekcji menu z obsługą klawiatury, bez tła (wspólna dla okienka
/// i arkusza).
class RcMenuList<T> extends StatefulWidget {
  const RcMenuList({
    required this.sections,
    required this.onSelected,
    this.semanticLabel,
    this.autofocus = true,
    this.focusFirstItem = true,
    super.key,
  });

  final List<RcMenuSection<T>> sections;
  final ValueChanged<T> onSelected;
  final String? semanticLabel;

  /// Fokus w menu po zbudowaniu (strzałki i Esc działają od razu).
  final bool autofocus;

  /// Przy [autofocus]: `true` ustawia fokus na pierwszej aktywnej pozycji
  /// (menu otwarte klawiaturą), `false` na samej liście, bez podświetlenia
  /// pozycji (menu otwarte myszą albo dotykiem).
  final bool focusFirstItem;

  @override
  State<RcMenuList<T>> createState() => _RcMenuListState<T>();
}

class _RcMenuListState<T> extends State<RcMenuList<T>> {
  final List<FocusNode> _nodes = [];
  final _listNode = FocusNode(debugLabel: 'RcMenuList', skipTraversal: true);

  List<RcMenuItem<T>> get _items => [
    for (final s in widget.sections) ...s.items,
  ];

  void _syncNodes() {
    final count = _items.length;
    while (_nodes.length > count) {
      _nodes.removeLast().dispose();
    }
    while (_nodes.length < count) {
      _nodes.add(FocusNode(debugLabel: 'RcMenuItem ${_nodes.length}'));
    }
  }

  @override
  void initState() {
    super.initState();
    _syncNodes();
  }

  @override
  void didUpdateWidget(RcMenuList<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncNodes();
  }

  @override
  void dispose() {
    for (final n in _nodes) {
      n.dispose();
    }
    _listNode.dispose();
    super.dispose();
  }

  void _move(_MenuMove move) {
    final items = _items;
    final enabled = [
      for (var i = 0; i < items.length; i++)
        if (items[i].enabled) i,
    ];
    if (enabled.isEmpty) return;
    final current = enabled.indexWhere((i) => _nodes[i].hasPrimaryFocus);
    final next = switch (move) {
      _MenuMove.first => 0,
      _MenuMove.last => enabled.length - 1,
      _MenuMove.next => current < 0 ? 0 : (current + 1) % enabled.length,
      _MenuMove.previous =>
        current < 0
            ? enabled.length - 1
            : (current - 1 + enabled.length) % enabled.length,
    };
    // Fokus i przewinięcie do pozycji, jak przy przejściu Tab.
    FocusTraversalPolicy.defaultTraversalRequestFocusCallback(
      _nodes[enabled[next]],
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final items = _items;
    final firstEnabled = items.indexWhere((i) => i.enabled);

    final children = <Widget>[];
    var index = 0;
    for (final (s, section) in widget.sections.indexed) {
      if (s > 0) {
        children.add(
          ExcludeSemantics(
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: m.spacing(4)),
              child: Container(
                height: m.borderDefault,
                color: c.strokeExtraLight,
              ),
            ),
          ),
        );
      }
      if (section.title != null) {
        children.add(
          Semantics(
            header: true,
            child: Container(
              constraints: BoxConstraints(minHeight: m.menuItemHeight),
              padding: EdgeInsets.symmetric(horizontal: m.menuItemPaddingH),
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                section.title!,
                style: t.c2.copyWith(color: c.fontHint),
              ),
            ),
          ),
        );
      }
      final tiles = <Widget>[
        for (final item in section.items)
          () {
            final i = index++;
            return RcMenuItemTile(
              item: item,
              focusNode: _nodes[i],
              autofocus:
                  widget.autofocus &&
                  widget.focusFirstItem &&
                  i == firstEnabled,
              role: SemanticsRole.menuItem,
              compact: section.compact,
              onPressed: item.enabled
                  ? () => widget.onSelected(item.value)
                  : null,
            );
          }(),
      ];
      if (section.compact) {
        // Znak w rzędzie w tej samej kolumnie co ikony zwykłych pozycji.
        final inset = math.max(
          0.0,
          m.menuItemPaddingH - (m.menuItemHeight - m.iconSize) / 2,
        );
        children.add(
          Padding(
            padding: EdgeInsets.symmetric(horizontal: inset),
            child: Wrap(children: tiles),
          ),
        );
      } else {
        children.addAll(tiles);
      }
    }
    final rtl = Directionality.of(context) == TextDirection.rtl;

    return Semantics(
      role: SemanticsRole.menu,
      container: true,
      explicitChildNodes: true,
      label: widget.semanticLabel,
      child: Shortcuts(
        shortcuts: {
          const SingleActivator(LogicalKeyboardKey.arrowDown):
              const _MoveIntent(_MenuMove.next),
          const SingleActivator(LogicalKeyboardKey.arrowUp): const _MoveIntent(
            _MenuMove.previous,
          ),
          const SingleActivator(LogicalKeyboardKey.home): const _MoveIntent(
            _MenuMove.first,
          ),
          const SingleActivator(LogicalKeyboardKey.end): const _MoveIntent(
            _MenuMove.last,
          ),
          // Rząd znaków (sekcja `compact`): w lewo i w prawo jak w górę i w dół.
          const SingleActivator(LogicalKeyboardKey.arrowRight): _MoveIntent(
            rtl ? _MenuMove.previous : _MenuMove.next,
          ),
          const SingleActivator(LogicalKeyboardKey.arrowLeft): _MoveIntent(
            rtl ? _MenuMove.next : _MenuMove.previous,
          ),
        },
        child: Actions(
          actions: {
            _MoveIntent: CallbackAction<_MoveIntent>(
              onInvoke: (intent) => _move(intent.move),
            ),
          },
          // Węzeł listy pod Shortcuts: z fokusem na nim strzałki też działają.
          child: Focus(
            focusNode: _listNode,
            autofocus: widget.autofocus && !widget.focusFirstItem,
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: m.menuPaddingV),
              // Okienko i arkusz nie leżą w Material.
              child: DefaultTextStyle(
                style: t.p2.copyWith(color: c.fontDefault),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: children,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

enum _MenuMove { next, previous, first, last }

class _MoveIntent extends Intent {
  const _MoveIntent(this.move);

  final _MenuMove move;
}

/// Jedna pozycja menu: 28 na desktopie, 48 na dotyku; hover `surfaceHover`,
/// fokus klawiatury dodatkowo ramka `strokeHighlight`.
class RcMenuItemTile extends StatefulWidget {
  const RcMenuItemTile({
    required this.item,
    required this.onPressed,
    this.focusNode,
    this.autofocus = false,
    this.role,
    this.compact = false,
    super.key,
  });

  final RcMenuItem<Object?> item;

  /// Sam znak w kwadracie wysokości pozycji, etykieta w podpowiedzi i semantyce
  /// (zob. [RcMenuSection.compact]).
  final bool compact;

  /// Rola dla czytnika ekranu; [RcMenuList] ustawia
  /// [SemanticsRole.menuItem]. Poza menu zostaw `null` (pozycja menu musi
  /// leżeć w węźle o roli menu).
  final SemanticsRole? role;

  /// `null` dla pozycji nieaktywnej.
  final VoidCallback? onPressed;
  final FocusNode? focusNode;
  final bool autofocus;

  @override
  State<RcMenuItemTile> createState() => _RcMenuItemTileState();
}

class _RcMenuItemTileState extends State<RcMenuItemTile> {
  bool _hovered = false;
  bool _focused = false;
  bool _pressed = false;

  // Enter na web daje ButtonActivateIntent zamiast ActivateIntent.
  late final Map<Type, Action<Intent>> _actions = {
    ActivateIntent: CallbackAction<ActivateIntent>(
      onInvoke: (_) => widget.onPressed?.call(),
    ),
    ButtonActivateIntent: CallbackAction<ButtonActivateIntent>(
      onInvoke: (_) => widget.onPressed?.call(),
    ),
  };

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final item = widget.item;
    final enabled = widget.onPressed != null;
    final color = !enabled
        ? c.fontDisabled
        : item.danger
        ? c.fontDanger
        : c.fontDefault;
    final style = t.p2.copyWith(color: color);
    final lineHeight = style.fontSize! * style.height!;
    final paddingV = math.max(0.0, (m.menuItemHeight - lineHeight) / 2);
    final background = !enabled
        ? Colors.transparent
        : _pressed
        ? c.surfaceSelected
        : _hovered || _focused
        ? c.surfaceHover
        : Colors.transparent;

    final glyph = item.leading != null
        ? SizedBox.square(
            dimension: m.iconSize,
            child: Center(child: item.leading),
          )
        : item.icon != null
        ? Icon(item.icon, size: m.iconSize, color: color)
        : null;
    final tile = widget.compact
        ? Container(
            constraints: BoxConstraints.tightFor(
              width: m.menuItemHeight,
              height: m.menuItemHeight,
            ),
            alignment: Alignment.center,
            color: background,
            foregroundDecoration: enabled && _focused
                ? BoxDecoration(
                    border: Border.all(
                      color: c.strokeHighlight,
                      width: m.borderDefault,
                    ),
                  )
                : null,
            // Znak bez semantyki: czytnik słyszy samą etykietę.
            child: glyph == null ? null : ExcludeSemantics(child: glyph),
          )
        : Container(
            constraints: BoxConstraints(minHeight: m.menuItemHeight),
            padding: EdgeInsets.symmetric(
              horizontal: m.menuItemPaddingH,
              vertical: paddingV,
            ),
            color: background,
            foregroundDecoration: enabled && _focused
                ? BoxDecoration(
                    border: Border.all(
                      color: c.strokeHighlight,
                      width: m.borderDefault,
                    ),
                  )
                : null,
            child: Row(
              children: [
                if (item.leading case final leading?) ...[
                  SizedBox.square(
                    dimension: m.iconSize,
                    child: Center(child: leading),
                  ),
                  SizedBox(width: m.menuItemGap),
                ] else if (item.icon != null) ...[
                  Icon(item.icon, size: m.iconSize, color: color),
                  SizedBox(width: m.menuItemGap),
                ],
                if (item.selected == null)
                  Flexible(child: Text(item.label, style: style))
                else ...[
                  Expanded(child: Text(item.label, style: style)),
                  SizedBox(width: m.menuItemGap),
                  if (item.selected!)
                    Icon(RcIcons.check, size: m.iconSize, color: c.fontInfo)
                  else
                    SizedBox(width: m.iconSize),
                ],
              ],
            ),
          );

    final semantics = Semantics(
      role: widget.role,
      container: true,
      button: true,
      enabled: enabled,
      checked: item.selected,
      label: widget.compact ? item.label : null,
      child: FocusableActionDetector(
        enabled: enabled,
        focusNode: widget.focusNode,
        autofocus: widget.autofocus,
        actions: _actions,
        mouseCursor: enabled
            ? SystemMouseCursors.click
            : SystemMouseCursors.basic,
        onShowFocusHighlight: (value) => setState(() => _focused = value),
        child: MouseRegion(
          onEnter: (_) => setState(() => _hovered = enabled),
          onExit: (_) => setState(() => _hovered = false),
          child: Listener(
            onPointerDown: (_) => setState(() => _pressed = enabled),
            onPointerUp: (_) => setState(() => _pressed = false),
            onPointerCancel: (_) => setState(() => _pressed = false),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: widget.onPressed,
              child: tile,
            ),
          ),
        ),
      ),
    );
    if (!widget.compact) return semantics;
    // Znak w semantyce zastępuje etykieta (podpowiedź nie dubluje jej czytnikowi).
    return RcTooltip(message: item.label, child: semantics);
  }
}

class _PopoverRoute<T> extends PopupRoute<T> {
  _PopoverRoute({
    required this.anchor,
    required this.builder,
    required this.barrierLabel,
    required this.reduceMotion,
  });

  final Rect anchor;
  final WidgetBuilder builder;
  final bool reduceMotion;

  @override
  final String barrierLabel;

  @override
  Color? get barrierColor => null;

  @override
  bool get barrierDismissible => true;

  @override
  Duration get transitionDuration =>
      reduceMotion ? Duration.zero : const Duration(milliseconds: 120);

  @override
  Duration get reverseTransitionDuration =>
      reduceMotion ? Duration.zero : const Duration(milliseconds: 75);

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    final m = RcMetrics.of(context);
    final media = MediaQuery.of(context);
    return CustomSingleChildLayout(
      delegate: _PopoverLayout(
        anchor: anchor,
        // Wycięcia ekranu i klawiatura ekranowa też są „poza ekranem”.
        safe: media.padding + media.viewInsets,
        margin: m.menuScreenMargin,
        gap: m.menuAnchorGap,
        textDirection: Directionality.of(context),
      ),
      child: builder(context),
    );
  }

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => FadeTransition(opacity: animation, child: child);
}

/// Pod przyciskiem (wyrównane do jego początku), a gdy brak miejsca nad nim
/// albo przy końcu; zawsze w obrębie ekranu z marginesem.
class _PopoverLayout extends SingleChildLayoutDelegate {
  _PopoverLayout({
    required this.anchor,
    required this.safe,
    required this.margin,
    required this.gap,
    required this.textDirection,
  });

  final Rect anchor;
  final EdgeInsets safe;
  final double margin;
  final double gap;
  final TextDirection textDirection;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      BoxConstraints.loose(
        Size(
          math.max(0, constraints.maxWidth - safe.horizontal - 2 * margin),
          math.max(0, constraints.maxHeight - safe.vertical - 2 * margin),
        ),
      );

  @override
  Offset getPositionForChild(Size size, Size child) {
    final left = safe.left + margin;
    final right = size.width - safe.right - margin;
    final top = safe.top + margin;
    final bottom = size.height - safe.bottom - margin;

    final atStart = textDirection == TextDirection.ltr
        ? anchor.left
        : anchor.right - child.width;
    final atEnd = textDirection == TextDirection.ltr
        ? anchor.right - child.width
        : anchor.left;
    var x = atStart;
    if (x < left || x + child.width > right) x = atEnd;
    x = x.clamp(left, math.max(left, right - child.width));

    final below = anchor.bottom + gap;
    final above = anchor.top - gap - child.height;
    var y = below + child.height <= bottom
        ? below
        : above >= top
        ? above
        : bottom - anchor.bottom >= anchor.top - top
        ? below
        : above;
    y = y.clamp(top, math.max(top, bottom - child.height));
    return Offset(x, y);
  }

  @override
  bool shouldRelayout(_PopoverLayout old) =>
      anchor != old.anchor ||
      safe != old.safe ||
      margin != old.margin ||
      gap != old.gap ||
      textDirection != old.textDirection;
}
