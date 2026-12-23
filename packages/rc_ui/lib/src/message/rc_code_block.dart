import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/src/message/rc_message_options.dart';
import 'package:rc_ui/src/message/rc_pressable.dart';
import 'package:rc_ui/src/theme/generated/rc_colors.g.dart';
import 'package:rc_ui/src/theme/generated/rc_icons.g.dart';
import 'package:rc_ui/src/theme/rc_code_colors.dart';
import 'package:rc_ui/src/theme/rc_metrics.dart';
import 'package:rc_ui/src/theme/rc_shadows.dart';
import 'package:rc_ui/src/theme/rc_typography.dart';

// Ikony w jednym miejscu: później może je zastąpić font ikon Rocket.Chat.
abstract final class _Icons {
  static const copy = RcIcons.copy;
}

/// Blok kodu: padding 13, ramka 1, mono 13/20, kolory `RcCodeColors`
/// (DOM `pre code`, wycinek `blok-kodu`).
///
/// Długie linie przewijają się poziomo. Przycisk kopiowania (28) jest
/// widoczny na dotyku zawsze, na desktopie po najechaniu albo przy fokusie.
class RcCodeBlock extends StatefulWidget {
  const RcCodeBlock({
    required this.code,
    required this.copyLabel,
    this.language,
    this.highlighter = rcPlainCodeHighlighter,
    this.onCopied,
    this.copyable = true,
    super.key,
  });

  final String code;
  final String? language;

  /// Etykieta przycisku kopiowania dla czytnika i podpowiedzi.
  final String copyLabel;
  final RcCodeHighlighter highlighter;

  /// Po skopiowaniu do schowka.
  final ValueChanged<String>? onCopied;

  /// `false` ukrywa przycisk kopiowania (np. w zakrytym spoilerze).
  final bool copyable;

  @override
  State<RcCodeBlock> createState() => _RcCodeBlockState();
}

class _RcCodeBlockState extends State<RcCodeBlock> {
  bool _hovered = false;
  bool _buttonFocused = false;

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: widget.code));
    widget.onCopied?.call(widget.code);
  }

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final code = RcCodeColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);

    final text = Padding(
      padding: EdgeInsets.all(m.codeBlockPadding),
      child: Text.rich(
        widget.highlighter(widget.code, widget.language, code, t.monoBlock),
        softWrap: false,
      ),
    );

    final children = <Widget>[
      SingleChildScrollView(scrollDirection: Axis.horizontal, child: text),
    ];
    if (widget.copyable) {
      final visible = m.isTouch || _hovered || _buttonFocused;
      children.add(
        PositionedDirectional(
          top: m.spacing(4),
          end: m.spacing(4),
          child: Opacity(
            opacity: visible ? 1 : 0,
            alwaysIncludeSemantics: true,
            child: Focus(
              skipTraversal: true,
              canRequestFocus: false,
              onFocusChange: (f) => setState(() => _buttonFocused = f),
              child: _CopyButton(
                label: widget.copyLabel,
                onPressed: _copy,
                background: code.background,
                colors: c,
              ),
            ),
          ),
        ),
      );
    }

    // Kod zawsze od lewej, także w układzie od prawej do lewej (jak `dir="ltr"`
    // bloku kodu w oryginale); przycisk kopiowania zostaje po prawej.
    return Directionality(
      // rc-kierunek-ok: kod zawsze od lewej do prawej
      textDirection: TextDirection.ltr,
      child: DefaultTextStyle(
        style: t.monoBlock.copyWith(color: code.text),
        child: MouseRegion(
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() => _hovered = false),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: code.background,
              border: Border.all(color: code.border, width: m.borderDefault),
            ),
            child: Padding(
              padding: EdgeInsets.all(m.borderDefault),
              child: Stack(children: children),
            ),
          ),
        ),
      ),
    );
  }
}

class _CopyButton extends StatelessWidget {
  const _CopyButton({
    required this.label,
    required this.onPressed,
    required this.background,
    required this.colors,
  });

  final String label;
  final VoidCallback onPressed;
  final Color background;
  final RcColors colors;

  @override
  Widget build(BuildContext context) {
    final m = RcMetrics.of(context);
    final v = colors.secondary;
    return RcPressable(
      onPressed: onPressed,
      semanticLabel: label,
      tooltip: label,
      builder: (context, s) => Container(
        width: m.iconButtonSize,
        height: m.iconButtonSize,
        decoration: BoxDecoration(
          color: s.pressed
              ? v.backgroundPress
              : s.hovered
              ? v.backgroundHover
              : background,
          borderRadius: BorderRadius.circular(m.radiusMedium),
          border: s.focused
              ? Border.all(
                  color: colors.strokeHighlight,
                  width: m.borderDefault,
                )
              : null,
          boxShadow: s.focused
              ? RcShadows.of(context)
                    .focusRing(colors.shadowHighlight, width: m.focusRingWidth)
              : null,
        ),
        child: Icon(_Icons.copy, size: m.iconSize, color: v.font),
      ),
    );
  }
}
