import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/src/theme/rc_metrics.dart';
import 'package:rc_ui/src/theme/rc_nav_theme.dart';
import 'package:rc_ui/src/theme/rc_shadows.dart';

/// Układ listy pokoi i treści (`.rcx-sidebar--main`, ekrany.md §5).
///
/// Od [RcBreakpoints.md] lista stoi obok treści: 280, od 1600 320, od 1920
/// 336. Na węższym oknie jest szufladą tej szerokości nad treścią, z cieniem
/// i zasłoną; otwiera ją [drawerOpen], a klik w zasłonę i Esc wołają
/// [onDismiss]. Lista jest zawsze w palecie nawigacji. Przy zmianie
/// szerokości okna lista i treść zachowują swój stan.
class RcRoomListPane extends StatefulWidget {
  const RcRoomListPane({
    required this.list,
    required this.content,
    this.drawerOpen = false,
    this.focusOnOpen = true,
    this.onDismiss,
    this.dismissLabel,
    super.key,
  });

  /// Zawartość listy (np. nagłówki grup i wiersze).
  final Widget list;
  final Widget content;

  /// Szuflada otwarta (tylko na wąskim oknie).
  final bool drawerOpen;

  /// Czy otwarta szuflada bierze fokus. Fałsz, gdy otwiera ją pisanie w polu
  /// szukania poza szufladą: fokus zostaje wtedy w polu.
  final bool focusOnOpen;
  final VoidCallback? onDismiss;

  /// Etykieta zasłony dla czytnika ekranu (np. „Zamknij listę pokoi”).
  final String? dismissLabel;

  /// Czy na tym oknie lista jest szufladą.
  static bool usesDrawer(BuildContext context) =>
      MediaQuery.sizeOf(context).width < RcBreakpoints.md;

  /// Szerokość listy na tym oknie.
  static double widthOf(BuildContext context) {
    final m = RcMetrics.of(context);
    final window = MediaQuery.sizeOf(context).width;
    if (window >= RcBreakpoints.xxxl) return m.sidebarWidthXxxl;
    if (window >= RcBreakpoints.xxl) return m.sidebarWidthXxl;
    return m.sidebarWidth;
  }

  @override
  State<RcRoomListPane> createState() => _RcRoomListPaneState();
}

class _RcRoomListPaneState extends State<RcRoomListPane>
    with SingleTickerProviderStateMixin {
  // Szuflada wysuwa się jak w oryginale (`transform 0.3s`).
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 300),
    value: widget.drawerOpen ? 1 : 0,
  );
  final _scope = FocusScopeNode(debugLabel: 'RcRoomListPane');
  bool _focusOnScreenAfterClose = false;

  @override
  void initState() {
    super.initState();
    _scope.addListener(_onScopeFocus);
    if (widget.drawerOpen) _focusDrawerLater();
  }

  /// Zamknięta szuflada oddaje fokus zakresowi trasy. Gdy treść nie ma czego
  /// wziąć do fokusu (np. sama zachęta), Tab utknąłby w pustym zakresie, więc
  /// fokus idzie na pierwszy element ekranu (zwykle przycisk listy). Po
  /// mikrozadaniu: inni słuchacze tej samej zmiany fokusu mogą go jeszcze
  /// przestawić.
  void _onScopeFocus() {
    if (!_focusOnScreenAfterClose || _scope.hasFocus) return;
    _focusOnScreenAfterClose = false;
    scheduleMicrotask(() {
      if (!mounted ||
          widget.drawerOpen ||
          FocusManager.instance.primaryFocus is! FocusScopeNode) {
        return;
      }
      FocusTraversalGroup.of(context)
          .findFirstFocus(FocusScope.of(context), ignoreCurrentFocus: true)
          ?.requestFocus();
    });
  }

  /// Fokus do otwartej szuflady (po klatce, gdy przestała być wyłączona
  /// z fokusu), żeby Esc i Tab działały w niej. Przy klawiaturze i myszy
  /// na pierwszy element (np. pole szukania), przy dotyku na samą szufladę:
  /// pole tekstowe otworzyłoby klawiaturę ekranową.
  void _focusDrawerLater() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!mounted ||
        !widget.drawerOpen ||
        !widget.focusOnOpen ||
        !RcRoomListPane.usesDrawer(context) ||
        _scope.hasFocus) {
      return;
    }
    final keyboard =
        FocusManager.instance.highlightMode == FocusHighlightMode.traditional;
    final first = keyboard
        ? FocusTraversalGroup.of(context).findFirstFocus(_scope)
        : null;
    (first ?? _scope).requestFocus();
  });

  @override
  void didUpdateWidget(RcRoomListPane oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.drawerOpen == oldWidget.drawerOpen) return;
    if (widget.drawerOpen) _focusDrawerLater();
    _focusOnScreenAfterClose =
        !widget.drawerOpen &&
        _scope.hasFocus &&
        RcRoomListPane.usesDrawer(context) &&
        FocusManager.instance.highlightMode == FocusHighlightMode.traditional;
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = widget.drawerOpen ? 1 : 0;
    } else if (widget.drawerOpen) {
      _controller.forward();
    } else {
      _controller.reverse();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _scope
      ..removeListener(_onScopeFocus)
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final drawer = RcRoomListPane.usesDrawer(context);
    final open = drawer && widget.drawerOpen;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    // Tab krąży tylko w szufladzie; lista obok treści to zwykła część ekranu.
    _scope.traversalEdgeBehavior = drawer
        ? TraversalEdgeBehavior.closedLoop
        : TraversalEdgeBehavior.parentScope;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = math.min(
          RcRoomListPane.widthOf(context),
          constraints.maxWidth,
        );
        final pane = FocusScope(
          node: _scope,
          child: RcNavScope(
            child: Builder(
              builder: (context) => DecoratedBox(
                decoration: BoxDecoration(
                  color: RcNavTheme.of(context).surfaceDefault,
                  boxShadow: drawer ? RcShadows.of(context).elevation2 : null,
                ),
                child: widget.list,
              ),
            ),
          ),
        );
        return CallbackShortcuts(
          bindings: {
            if (open && widget.onDismiss != null)
              const SingleActivator(LogicalKeyboardKey.escape):
                  widget.onDismiss!,
          },
          child: AnimatedBuilder(
            animation: _controller,
            builder: (context, _) {
              final t = drawer
                  ? Curves.easeOut.transform(_controller.value)
                  : 1.0;
              return Stack(
                children: [
                  PositionedDirectional(
                    start: drawer ? 0 : width,
                    top: 0,
                    end: 0,
                    bottom: 0,
                    child: ExcludeFocus(
                      excluding: open,
                      child: ExcludeSemantics(
                        excluding: open,
                        child: widget.content,
                      ),
                    ),
                  ),
                  PositionedDirectional(
                    start: 0,
                    top: 0,
                    end: 0,
                    bottom: 0,
                    child: drawer && t > 0
                        ? _Scrim(
                            opacity: t,
                            label: widget.dismissLabel,
                            onTap: widget.onDismiss,
                          )
                        : const SizedBox.shrink(),
                  ),
                  PositionedDirectional(
                    start: 0,
                    top: 0,
                    bottom: 0,
                    width: width,
                    child: Offstage(
                      offstage: drawer && t == 0,
                      child: ExcludeFocus(
                        excluding: drawer && !widget.drawerOpen,
                        child: FractionalTranslation(
                          translation: Offset((1 - t) * (rtl ? 1 : -1), 0),
                          child: pane,
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        );
      },
    );
  }
}

/// Zasłona pod szufladą: kolor `surfaceOverlay` palety nawigacji.
class _Scrim extends StatelessWidget {
  const _Scrim({
    required this.opacity,
    required this.label,
    required this.onTap,
  });

  final double opacity;
  final String? label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    label: label,
    button: onTap != null,
    onTap: onTap,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      excludeFromSemantics: true,
      child: Opacity(
        opacity: opacity,
        child: ColoredBox(color: RcNavTheme.of(context).colors.surfaceOverlay),
      ),
    ),
  );
}
