import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/src/theme/generated/rc_colors.g.dart';
import 'package:rc_ui/src/theme/rc_component_colors.dart';
import 'package:rc_ui/src/theme/rc_metrics.dart';
import 'package:rc_ui/src/theme/rc_shadows.dart';
import 'package:rc_ui/src/theme/rc_typography.dart';

/// Wysokość pola: 40 w formularzu, 28 w pasku nawigacji.
enum RcTextFieldSize { regular, small }

/// Pole tekstowe fuselage (`styles/variables/input-colors.scss`).
///
/// Pod spodem jest [TextField], więc działają IME, zaznaczanie, schowek,
/// autouzupełnianie i czytniki ekranu. Ramkę, tło i pierścień fokusu rysuje
/// to pole z tokenów motywu, a [TextField] dostaje dekorację bez ramki.
///
/// Etykieta, opis i błąd trafiają do semantyki pola: czytnik czyta je razem
/// z treścią. Pole wypełnia dostępną szerokość, więc w [Row] trzeba je
/// owinąć w [Expanded].
class RcTextField extends StatefulWidget {
  const RcTextField({
    this.controller,
    this.focusNode,
    this.label,
    this.semanticLabel,
    this.placeholder,
    this.description,
    this.errorText,
    this.isRequired = false,
    this.leading,
    this.trailing,
    this.size = RcTextFieldSize.regular,
    this.enabled = true,
    this.readOnly = false,
    this.autofocus = false,
    this.obscureText = false,
    this.autocorrect = true,
    this.enableSuggestions = true,
    this.keyboardType,
    this.textInputAction,
    this.textCapitalization = TextCapitalization.none,
    this.autofillHints,
    this.inputFormatters,
    this.maxLines = 1,
    this.minLines,
    this.onChanged,
    this.onSubmitted,
    this.onEditingComplete,
    super.key,
  });

  final TextEditingController? controller;
  final FocusNode? focusNode;

  /// Etykieta nad polem (p2m), także etykieta dostępności.
  final String? label;

  /// Etykieta dostępności, gdy pole nie ma widocznej etykiety [label].
  final String? semanticLabel;

  /// Tekst zastępczy w pustym polu (`fontHint`).
  final String? placeholder;

  /// Opis pod polem (c1, `fontSecondaryInfo`); przy błędzie zastępuje go
  /// [errorText].
  final String? description;

  /// Błąd: czerwona ramka, pierścień `shadowDanger` i tekst pod polem.
  final String? errorText;

  /// Gwiazdka przy etykiecie i flaga „wymagane” w semantyce.
  final bool isRequired;

  /// Ikona przed tekstem (np. lupa); dostaje kolor i rozmiar ikon pola.
  final Widget? leading;

  /// Ikona albo przycisk za tekstem (np. [RcFieldButton]).
  final Widget? trailing;

  final RcTextFieldSize size;
  final bool enabled;
  final bool readOnly;
  final bool autofocus;
  final bool obscureText;
  final bool autocorrect;
  final bool enableSuggestions;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final TextCapitalization textCapitalization;
  final Iterable<String>? autofillHints;
  final List<TextInputFormatter>? inputFormatters;

  /// `null` pozwala rosnąć bez ograniczenia; 1 to pole jednowierszowe.
  final int? maxLines;
  final int? minLines;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final VoidCallback? onEditingComplete;

  bool get hasError => errorText != null;

  @override
  State<RcTextField> createState() => _RcTextFieldState();
}

class _RcTextFieldState extends State<RcTextField> {
  FocusNode? _ownFocusNode;
  bool _hovered = false;

  FocusNode get _focusNode =>
      widget.focusNode ?? (_ownFocusNode ??= FocusNode());

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_onFocus);
  }

  @override
  void didUpdateWidget(RcTextField oldWidget) {
    super.didUpdateWidget(oldWidget);
    final old = oldWidget.focusNode ?? _ownFocusNode;
    if (old != _focusNode) {
      old?.removeListener(_onFocus);
      _focusNode.addListener(_onFocus);
    }
    if (!widget.enabled) _hovered = false;
  }

  @override
  void dispose() {
    _focusNode.removeListener(_onFocus);
    _ownFocusNode?.dispose();
    super.dispose();
  }

  void _onFocus() => setState(() {});

  void _setHovered(bool value) {
    if (_hovered != value && (widget.enabled || !value)) {
      setState(() => _hovered = value);
    }
  }

  bool get _addressInput => switch (widget.keyboardType) {
    TextInputType.url || TextInputType.emailAddress => true,
    _ => false,
  };

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final enabled = widget.enabled;
    final focused = enabled && _focusNode.hasFocus;
    final error = widget.hasError;

    final border = error && enabled
        ? c.strokeError
        : focused
        ? c.strokeHighlight
        : _hovered && !widget.readOnly
        ? c.strokeDark
        : RcComponentColors.of(context).inputBorder;
    final textStyle = t.p2.copyWith(
      color: enabled ? c.fontTitlesLabels : c.fontDisabled,
    );
    final small = widget.size == RcTextFieldSize.small;
    final height = small ? m.inputHeightSmall : m.inputHeight;
    final paddingH = small ? m.inputPaddingHSmall : m.inputPaddingH;
    // Pionowy odstęp tak, żeby przy skali 1 pole miało dokładnie [height];
    // większy tekst powiększa pole zamiast się w nim nie mieścić.
    final lineHeight = textStyle.fontSize! * textStyle.height!;
    final paddingV = ((height - 2 * m.borderDefault - lineHeight) / 2).clamp(
      0.0,
      double.infinity,
    );

    final name = widget.label ?? widget.semanticLabel;
    final placeholder = widget.placeholder;
    final hintStyle = t.p2.copyWith(
      color: enabled ? c.fontHint : c.fontDisabled,
    );
    // Podpowiedź powtarzająca nazwę pola (np. „Szukaj” w polu „Szukaj”) czytnik
    // przeczytałby dwa razy: widać ją, ale bez semantyki.
    final echo =
        name != null && placeholder != null && placeholder.startsWith(name);
    final field = Semantics(
      label: name,
      hint: widget.errorText ?? widget.description,
      isRequired: widget.isRequired ? true : null,
      // TextField wymaga przodka Material; przezroczysty niczego nie rysuje,
      // więc pole działa też poza Scaffold (np. w oknie RcModal).
      child: Material(
        type: MaterialType.transparency,
        child: TextField(
          controller: widget.controller,
          focusNode: _focusNode,
          enabled: enabled,
          readOnly: widget.readOnly,
          autofocus: widget.autofocus,
          obscureText: widget.obscureText,
          autocorrect: widget.autocorrect,
          enableSuggestions: widget.enableSuggestions,
          keyboardType: widget.keyboardType,
          // Adres i e-mail zawsze od lewej, także w układzie od prawej
          // (inaczej `https://` pokazuje się jako `//:https`).
          textDirection: _addressInput ? TextDirection.ltr : null,
          textInputAction: widget.textInputAction,
          textCapitalization: widget.textCapitalization,
          autofillHints: widget.autofillHints,
          inputFormatters: widget.inputFormatters,
          maxLines: widget.obscureText ? 1 : widget.maxLines,
          minLines: widget.minLines,
          onChanged: widget.onChanged,
          onSubmitted: widget.onSubmitted,
          onEditingComplete: widget.onEditingComplete,
          style: textStyle,
          cursorColor: c.strokeHighlight,
          cursorErrorColor: c.strokeHighlight,
          decoration:
              InputDecoration.collapsed(
                hintText: echo ? null : placeholder,
                hint: echo
                    ? ExcludeSemantics(
                        child: Text(
                          placeholder,
                          style: hintStyle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      )
                    : null,
                hintStyle: hintStyle,
                hintMaxLines: 1,
              ).copyWith(
                contentPadding: EdgeInsets.symmetric(vertical: paddingV),
                // Ramki z inputDecorationTheme rysowałyby drugi prostokąt w środku.
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                disabledBorder: InputBorder.none,
                errorBorder: InputBorder.none,
                focusedErrorBorder: InputBorder.none,
              ),
        ),
      ),
    );

    final iconColor = enabled ? c.fontDefault : c.fontDisabled;
    Widget icon(Widget child) => IconTheme.merge(
      data: IconThemeData(color: iconColor, size: m.iconSize),
      child: child,
    );

    final box = Container(
      constraints: BoxConstraints(minHeight: height),
      padding: EdgeInsets.symmetric(horizontal: paddingH),
      decoration: BoxDecoration(
        color: enabled ? c.surfaceLight : c.surfaceDisabled,
        borderRadius: BorderRadius.circular(m.radiusMedium),
        border: Border.all(color: border, width: m.borderDefault),
        boxShadow: focused
            ? RcShadows.of(context).focusRing(
                error ? c.shadowDanger : c.shadowHighlight,
                width: m.focusRingWidth,
              )
            : null,
      ),
      child: Row(
        children: [
          if (widget.leading != null) ...[
            icon(widget.leading!),
            SizedBox(width: m.spacing(8)),
          ],
          Expanded(child: field),
          if (widget.trailing != null) ...[
            SizedBox(width: m.spacing(8)),
            icon(widget.trailing!),
          ],
        ],
      ),
    );

    final below = widget.errorText ?? widget.description;
    // Własny styl domyślny: pole działa też tam, gdzie nie ma Scaffold.
    return DefaultTextStyle(
      style: t.p2.copyWith(color: c.fontDefault),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.label != null)
            Padding(
              padding: EdgeInsets.only(bottom: m.fieldLabelGap),
              // Etykieta jest już w semantyce pola; tu tylko wygląd.
              child: ExcludeSemantics(
                child: Text.rich(
                  TextSpan(
                    text: widget.label,
                    children: [
                      if (widget.isRequired)
                        TextSpan(
                          text: ' *',
                          style: t.p2m.copyWith(color: c.fontDanger),
                        ),
                    ],
                  ),
                  style: t.p2m.copyWith(
                    color: enabled ? c.fontTitlesLabels : c.fontDisabled,
                  ),
                ),
              ),
            ),
          MouseRegion(
            cursor: enabled && !widget.readOnly
                ? SystemMouseCursors.text
                : MouseCursor.defer,
            onEnter: (_) => _setHovered(true),
            onExit: (_) => _setHovered(false),
            // Kliknięcie w margines pola też ustawia w nim kursor. Czytnik
            // ekranu ma własną akcję pola; tu byłby pusty węzeł „dotknij”.
            child: GestureDetector(
              excludeFromSemantics: true,
              onTap: enabled ? _focusNode.requestFocus : null,
              child: box,
            ),
          ),
          if (below != null)
            Padding(
              padding: EdgeInsets.only(top: m.fieldHintGap),
              child: ExcludeSemantics(
                child: Text(
                  below,
                  style: t.c1.copyWith(
                    color: error ? c.fontDanger : c.fontSecondaryInfo,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Mały przycisk z ikoną wewnątrz pola (pokaż hasło, wyczyść).
///
/// Tymczasowy odpowiednik `RcIconButton` w rozmiarze mieszczącym się
/// w polu 28: ikona 20 i 2 px odstępu (24 × 24, minimum WCAG 2.5.8).
class RcFieldButton extends StatefulWidget {
  const RcFieldButton({
    required this.icon,
    required this.semanticLabel,
    required this.onPressed,
    this.toggled,
    super.key,
  });

  final IconData icon;
  final String semanticLabel;
  final VoidCallback? onPressed;

  /// Stan przełącznika dla czytnika ekranu (np. „hasło widoczne”).
  final bool? toggled;

  @override
  State<RcFieldButton> createState() => _RcFieldButtonState();
}

class _RcFieldButtonState extends State<RcFieldButton> {
  bool _hovered = false;
  bool _pressed = false;
  bool _focused = false;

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
    final enabled = widget.onPressed != null;
    final v = c.secondary;
    final background = !enabled
        ? Colors.transparent
        : _pressed
        ? v.backgroundPress
        : _hovered
        ? v.backgroundHover
        : Colors.transparent;
    final side = m.iconSize + 2 * m.spacing(2);
    return Semantics(
      button: true,
      enabled: enabled,
      toggled: widget.toggled,
      label: widget.semanticLabel,
      child: FocusableActionDetector(
        enabled: enabled,
        actions: _actions,
        mouseCursor: enabled
            ? SystemMouseCursors.click
            : SystemMouseCursors.basic,
        onShowFocusHighlight: (value) => setState(() => _focused = value),
        onShowHoverHighlight: (value) => setState(() => _hovered = value),
        child: Listener(
          onPointerDown: (_) => setState(() => _pressed = enabled),
          onPointerUp: (_) => setState(() => _pressed = false),
          onPointerCancel: (_) => setState(() => _pressed = false),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onPressed,
            child: Container(
              width: side,
              height: side,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: background,
                borderRadius: BorderRadius.circular(m.radiusSmall),
                boxShadow: enabled && _focused
                    ? RcShadows.of(context)
                          .focusRing(c.shadowHighlight, width: m.focusRingWidth)
                    : null,
              ),
              child: ExcludeSemantics(
                child: Icon(
                  widget.icon,
                  size: m.iconSize,
                  color: enabled ? v.font : v.fontDisabled,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
