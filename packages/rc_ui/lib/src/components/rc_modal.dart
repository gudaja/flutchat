import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/src/theme/generated/rc_colors.g.dart';
import 'package:rc_ui/src/theme/generated/rc_icons.g.dart';
import 'package:rc_ui/src/theme/rc_metrics.dart';
import 'package:rc_ui/src/theme/rc_shadows.dart';
import 'package:rc_ui/src/theme/rc_typography.dart';

/// Ikony okna w jednym miejscu (później font ikon).
abstract final class _Icons {
  static const close = RcIcons.cross;
}

/// Okno modalne fuselage (wzorzec `modal`): tytuł h2, przewijana treść
/// i przyciski przy prawej krawędzi.
///
/// Na ekranie od [RcBreakpoints.sm] okno ma 608 (640 z marginesem 16 jak
/// `.rcx-modal` w DOM), promień 8, ramkę i cień `elevation2`. Węższy ekran
/// zajmuje w całości. Zwykle otwierane przez [showRcModal].
class RcModal extends StatelessWidget {
  const RcModal({
    required this.title,
    required this.child,
    this.actions = const [],
    this.showCloseButton = true,
    this.onClose,
    this.closeLabel,
    super.key,
  });

  final String title;

  /// Treść (p2, `fontDefault`); przewija się, gdy nie mieści się w oknie.
  final Widget child;

  /// Przyciski stopki, zwykle `RcButton` (anuluj, potwierdź).
  final List<Widget> actions;
  final bool showCloseButton;

  /// Domyślnie zamyka bieżącą trasę (`Navigator.maybePop`).
  final VoidCallback? onClose;

  /// Etykieta przycisku zamykania; domyślnie z [MaterialLocalizations].
  final String? closeLabel;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final shadows = RcShadows.of(context);
    final fullScreen = MediaQuery.sizeOf(context).width < RcBreakpoints.sm;
    final pad = m.modalPadding;

    // Przycisk zamykania leży nad nagłówkiem: jego obszar trafienia na dotyku
    // (48) wchodzi w margines okna i nie powiększa nagłówka. Środek przycisku
    // jest na wysokości środka pierwszej linii tytułu.
    final line =
        MediaQuery.textScalerOf(context).scale(t.h2.fontSize!) * t.h2.height!;
    final target = math.max(m.minTapTarget, m.iconButtonSize);
    final header = Stack(
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(pad.left, pad.top, pad.right, 0),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    title,
                    style: t.h2.copyWith(color: c.fontDefault),
                  ),
                ),
              ),
              if (showCloseButton)
                SizedBox(width: m.spacing(8) + m.iconButtonSize),
            ],
          ),
        ),
        if (showCloseButton)
          PositionedDirectional(
            top: math.max(0, pad.top + (line - target) / 2),
            end: math.max(0, pad.right - (target - m.iconButtonSize) / 2),
            child: _CloseButton(
              label:
                  closeLabel ??
                  MaterialLocalizations.of(context).closeButtonTooltip,
              onPressed: onClose ?? () => Navigator.maybePop(context),
            ),
          ),
      ],
    );

    final body = SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(pad.left, m.modalHeaderGap, pad.right, 0),
      child: DefaultTextStyle(
        style: t.p2.copyWith(color: c.fontDefault),
        child: child,
      ),
    );

    final footer = Padding(
      padding: EdgeInsets.fromLTRB(
        pad.left,
        actions.isEmpty ? 0 : m.modalHeaderGap,
        pad.right,
        pad.bottom,
      ),
      // Wrap zamiast Row: długie etykiety na wąskim ekranie przechodzą
      // do następnej linii zamiast wychodzić poza okno.
      child: actions.isEmpty
          ? null
          : Wrap(
              alignment: WrapAlignment.end,
              spacing: m.modalButtonGap,
              runSpacing: m.modalButtonGap,
              children: actions,
            ),
    );

    final content = Column(
      mainAxisSize: fullScreen ? MainAxisSize.max : MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        header,
        if (fullScreen) Expanded(child: body) else Flexible(child: body),
        footer,
      ],
    );

    final radius = fullScreen ? 0.0 : m.radiusLarge;
    final border = fullScreen
        ? null
        : Border.all(color: shadows.elevationBorder, width: m.borderDefault);
    return Semantics(
      scopesRoute: true,
      namesRoute: true,
      explicitChildNodes: true,
      label: title,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: c.surfaceLight,
          borderRadius: BorderRadius.circular(radius),
          border: border,
          boxShadow: fullScreen ? null : shadows.elevation2,
        ),
        // Treść zaczyna się za ramką, nie pod nią.
        child: Padding(
          padding: border?.dimensions ?? EdgeInsets.zero,
          // Trasa okna nie ma Material: bez tego tekst dostałby styl awaryjny.
          child: DefaultTextStyle(
            style: t.p2.copyWith(color: c.fontDefault),
            child: fullScreen ? SafeArea(child: content) : content,
          ),
        ),
      ),
    );
  }
}

/// Otwiera [RcModal] zbudowane przez [builder] i zwraca wynik
/// `Navigator.pop`.
///
/// Esc i kliknięcie zasłony (`surfaceOverlay`) zamykają okno, chyba że
/// [dismissible] jest `false`. Fokus klawiatury zostaje w oknie, a po
/// zamknięciu wraca do elementu, który go miał przed otwarciem.
Future<T?> showRcModal<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool dismissible = true,
  bool useRootNavigator = true,
}) async {
  final c = RcColors.of(context);
  final previous = FocusManager.instance.primaryFocus;
  final reduceMotion = MediaQuery.disableAnimationsOf(context);
  final result = await showGeneralDialog<T>(
    context: context,
    useRootNavigator: useRootNavigator,
    barrierDismissible: dismissible,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: c.surfaceOverlay,
    transitionDuration: reduceMotion
        ? Duration.zero
        : const Duration(milliseconds: 150),
    transitionBuilder: (context, animation, _, child) =>
        FadeTransition(opacity: animation, child: child),
    pageBuilder: (context, _, _) => _ModalLayout(child: builder(context)),
  );
  if (previous != null && previous.context != null) previous.requestFocus();
  return result;
}

/// Wyśrodkowane okno 608 z marginesem 16 albo cały ekran poniżej
/// [RcBreakpoints.sm].
class _ModalLayout extends StatelessWidget {
  const _ModalLayout({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final m = RcMetrics.of(context);
    final margin = m.modalMarginNarrow;
    final layout = MediaQuery.sizeOf(context).width < RcBreakpoints.sm
        ? child
        : SafeArea(
            child: Center(
              child: Padding(
                padding: EdgeInsets.all(margin),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: m.modalWidth - 2 * margin,
                  ),
                  child: child,
                ),
              ),
            ),
          );
    // Trasa okna nie omija klawiatury ekranowej sama: bez tego pola
    // i przyciski okna lądowałyby pod nią.
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: MediaQuery.removeViewInsets(
        context: context,
        removeBottom: true,
        child: layout,
      ),
    );
  }
}

/// Przycisk zamykania okna: 28×28, ikona 20, kolory przycisku secondary bez
/// tła. Lokalny, dopóki nie ma wspólnego `RcIconButton`.
class _CloseButton extends StatefulWidget {
  const _CloseButton({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  State<_CloseButton> createState() => _CloseButtonState();
}

class _CloseButtonState extends State<_CloseButton> {
  bool _hovered = false;
  bool _focused = false;
  bool _pressed = false;

  // Enter na web daje ButtonActivateIntent zamiast ActivateIntent.
  late final Map<Type, Action<Intent>> _actions = {
    ActivateIntent: CallbackAction<ActivateIntent>(
      onInvoke: (_) => widget.onPressed(),
    ),
    ButtonActivateIntent: CallbackAction<ButtonActivateIntent>(
      onInvoke: (_) => widget.onPressed(),
    ),
  };

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final v = c.secondary;
    final background = _pressed
        ? v.backgroundPress
        : _hovered
        ? v.backgroundHover
        : Colors.transparent;
    return Semantics(
      button: true,
      label: widget.label,
      child: FocusableActionDetector(
        actions: _actions,
        mouseCursor: SystemMouseCursors.click,
        onShowFocusHighlight: (value) => setState(() => _focused = value),
        child: MouseRegion(
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() => _hovered = false),
          child: Listener(
            onPointerDown: (_) => setState(() => _pressed = true),
            onPointerUp: (_) => setState(() => _pressed = false),
            onPointerCancel: (_) => setState(() => _pressed = false),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: widget.onPressed,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minWidth: m.minTapTarget,
                  minHeight: m.minTapTarget,
                ),
                child: Align(
                  widthFactor: 1,
                  heightFactor: 1,
                  child: Container(
                    width: m.iconButtonSize,
                    height: m.iconButtonSize,
                    decoration: BoxDecoration(
                      color: background,
                      borderRadius: BorderRadius.circular(m.radiusMedium),
                      border: Border.all(
                        color: _focused ? c.strokeHighlight : background,
                        width: m.borderDefault,
                      ),
                      boxShadow: _focused
                          ? RcShadows.of(context).focusRing(
                              c.shadowHighlight,
                              width: m.focusRingWidth,
                            )
                          : null,
                    ),
                    child: ExcludeSemantics(
                      child: Icon(
                        _Icons.close,
                        size: m.iconSize,
                        color: v.font,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
