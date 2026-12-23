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
    this.header,
    super.key,
  });

  final String title;

  /// Treść pod tytułem przypięta razem z nim (np. znak aplikacji). Z nią tytuł stoi w
  /// miejscu, a przewija się tylko [child], jak nagłówek okna aplikacji w web.
  final Widget? header;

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
    final shadows = RcShadows.of(context);
    final fullScreen = MediaQuery.sizeOf(context).width < RcBreakpoints.sm;
    final pad = m.modalPadding;

    final footer = actions.isEmpty
        ? null
        : Padding(
            padding: EdgeInsets.fromLTRB(
              pad.left,
              m.modalHeaderGap,
              pad.right,
              0,
            ),
            // Wrap zamiast Row: długie etykiety na wąskim ekranie przechodzą
            // do następnej linii zamiast wychodzić poza okno.
            child: Wrap(
              alignment: WrapAlignment.end,
              spacing: m.modalButtonGap,
              runSpacing: m.modalButtonGap,
              children: actions,
            ),
          );

    final content = _ModalContent(
      title: title,
      header: header,
      fullScreen: fullScreen,
      footer: footer,
      close: showCloseButton
          ? _CloseButton(
              label:
                  closeLabel ??
                  MaterialLocalizations.of(context).closeButtonTooltip,
              onPressed: onClose ?? () => Navigator.maybePop(context),
            )
          : null,
      child: child,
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
            style: RcTypography.of(context).p2.copyWith(color: c.fontDefault),
            child: fullScreen ? SafeArea(child: content) : content,
          ),
        ),
      ),
    );
  }
}

/// Tytuł i treść w jednym przewijanym obszarze (długi tytuł przy dużym tekście też się
/// mieści), przycisk zamykania przypięty nad nim, przyciski stopki zawsze widoczne.
///
/// Gdy treść ciągnie się niżej, widać pasek przewijania i linię nad stopką: na wąskim
/// ekranie z dużym tekstem ważne zdania (np. ostrzeżenie) mogą być pod zgięciem.
class _ModalContent extends StatefulWidget {
  const _ModalContent({
    required this.title,
    required this.fullScreen,
    required this.footer,
    required this.close,
    required this.child,
    this.header,
  });

  final String title;
  final Widget? header;
  final bool fullScreen;
  final Widget? footer;
  final Widget? close;
  final Widget child;

  @override
  State<_ModalContent> createState() => _ModalContentState();
}

class _ModalContentState extends State<_ModalContent> {
  final _controller = ScrollController();
  bool _canScroll = false;
  bool _moreBelow = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  bool _onMetrics(ScrollMetrics metrics) {
    final canScroll = metrics.maxScrollExtent > 0;
    final moreBelow = metrics.extentAfter > 0;
    if (canScroll != _canScroll || moreBelow != _moreBelow) {
      setState(() {
        _canScroll = canScroll;
        _moreBelow = moreBelow;
      });
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final pad = m.modalPadding;
    final scaler = MediaQuery.textScalerOf(context);
    final target = math.max(m.minTapTarget, m.iconButtonSize);
    final closeSpace = widget.close == null
        ? 0.0
        : m.spacing(8) + m.iconButtonSize;

    final scrollArea = LayoutBuilder(
      builder: (context, constraints) {
        final titleStyle = _fittedTitle(
          context,
          t.h2.copyWith(color: c.fontDefault),
          maxWidth: constraints.maxWidth - pad.left - pad.right - closeSpace,
        );
        // Środek przycisku zamykania na wysokości środka pierwszej linii tytułu; jego
        // obszar trafienia na dotyku (48) wchodzi w margines okna.
        final line = scaler.scale(titleStyle.fontSize!) * titleStyle.height!;
        final title = Padding(
          padding: EdgeInsetsDirectional.only(end: closeSpace),
          child: Semantics(
            header: true,
            child: Text(widget.title, style: titleStyle),
          ),
        );
        final body = DefaultTextStyle(
          style: t.p2.copyWith(color: c.fontDefault),
          child: widget.child,
        );
        final header = widget.header;
        // Tylko przewijanie samego okna (`depth == 0`), nie list w treści.
        Widget scroll = NotificationListener<ScrollMetricsNotification>(
          onNotification: (n) => n.depth == 0 && _onMetrics(n.metrics),
          child: NotificationListener<ScrollNotification>(
            onNotification: (n) => n.depth == 0 && _onMetrics(n.metrics),
            child: Scrollbar(
              controller: _controller,
              thumbVisibility: _canScroll,
              child: ScrollConfiguration(
                // Własny pasek zamiast domyślnego na desktopie (byłyby dwa).
                behavior: ScrollConfiguration.of(context)
                    .copyWith(scrollbars: false),
                child: SingleChildScrollView(
                  controller: _controller,
                  padding: EdgeInsets.fromLTRB(
                    pad.left,
                    header == null ? pad.top : 0,
                    pad.right,
                    0,
                  ),
                  child: header != null
                      ? body
                      : Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            title,
                            SizedBox(height: m.modalHeaderGap),
                            body,
                          ],
                        ),
                ),
              ),
            ),
          ),
        );
        if (header != null) {
          scroll = Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(
                  pad.left,
                  pad.top,
                  pad.right,
                  m.modalHeaderGap,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: m.modalHeaderGap,
                  children: [title, header],
                ),
              ),
              Flexible(child: scroll),
            ],
          );
        }
        final close = widget.close;
        if (close == null) return scroll;
        return Stack(
          children: [
            // Przewijany obszar wyznacza rozmiar (okno może mieć nieograniczoną wysokość).
            scroll,
            PositionedDirectional(
              top: math.max(0, pad.top + (line - target) / 2),
              end: math.max(0, pad.right - (target - m.iconButtonSize) / 2),
              child: close,
            ),
          ],
        );
      },
    );

    final footer = DecoratedBox(
      decoration: BoxDecoration(
        border: _moreBelow
            ? Border(
                top: BorderSide(color: c.strokeLight, width: m.borderDefault),
              )
            : null,
      ),
      child: Padding(
        padding: EdgeInsets.only(bottom: pad.bottom),
        child: widget.footer,
      ),
    );

    return Column(
      mainAxisSize: widget.fullScreen ? MainAxisSize.max : MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.fullScreen)
          Expanded(child: scrollArea)
        else
          Flexible(child: scrollArea),
        footer,
      ],
    );
  }

  /// Styl tytułu, w którym najdłuższe słowo mieści się w [maxWidth]: przy dużym tekście
  /// na wąskim ekranie tytuł zmniejsza się zamiast łamać słowo w środku. Bez potrzeby
  /// zostaje bez zmian.
  TextStyle _fittedTitle(
    BuildContext context,
    TextStyle style, {
    required double maxWidth,
  }) {
    if (maxWidth <= 0) return style;
    var widest = 0.0;
    for (final word in widget.title.split(RegExp(r'\s+'))) {
      if (word.isEmpty) continue;
      final painter = TextPainter(
        text: TextSpan(text: word, style: style),
        textScaler: MediaQuery.textScalerOf(context),
        textDirection: Directionality.of(context),
        maxLines: 1,
      )..layout();
      widest = math.max(widest, painter.width);
      painter.dispose();
    }
    if (widest <= maxWidth) return style;
    // Szerokość tekstu rośnie z rozmiarem czcionki prawie liniowo; zapas na zaokrąglenia.
    return style.copyWith(fontSize: style.fontSize! * maxWidth / widest * 0.98);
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
