import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/src/message/rc_emoji.dart';
import 'package:rc_ui/src/message/rc_pressable.dart';
import 'package:rc_ui/src/theme/generated/rc_colors.g.dart';
import 'package:rc_ui/src/theme/generated/rc_icons.g.dart';
import 'package:rc_ui/src/theme/rc_component_colors.dart';
import 'package:rc_ui/src/theme/rc_metrics.dart';
import 'package:rc_ui/src/theme/rc_shadows.dart';
import 'package:rc_ui/src/theme/rc_typography.dart';

// Ikony w jednym miejscu: później może je zastąpić font ikon Rocket.Chat.
abstract final class _Icons {
  static const addReaction = RcIcons.addReaction;
}

/// Jedna reakcja pod wiadomością.
@immutable
final class RcReaction {
  const RcReaction({
    required this.shortCode,
    required this.count,
    required this.label,
    this.mine = false,
  });

  /// Kod emoji jak w kluczu reakcji, np. `:thumbsup:`.
  final String shortCode;
  final int count;

  /// Kto zareagował, w języku użytkownika (czytnik ekranu i podpowiedź).
  final String label;

  /// Czy zareagował zalogowany użytkownik.
  final bool mine;

  @override
  bool operator ==(Object other) =>
      other is RcReaction &&
      other.shortCode == shortCode &&
      other.count == count &&
      other.label == label &&
      other.mine == mine;

  @override
  int get hashCode => Object.hash(shortCode, count, label, mine);
}

/// Reakcje wiadomości i opcjonalny przycisk dodania reakcji, z odstępem 4
/// i zawijaniem do kolejnych wierszy.
class RcReactionBar extends StatelessWidget {
  const RcReactionBar({
    required this.reactions,
    this.onToggle,
    this.onAdd,
    this.addLabel,
    this.emojiResolver,
    super.key,
  }) : assert(onAdd == null || addLabel != null, 'onAdd wymaga addLabel');

  final List<RcReaction> reactions;

  /// Kliknięcie reakcji (dodanie albo cofnięcie własnej).
  final ValueChanged<RcReaction>? onToggle;
  final VoidCallback? onAdd;
  final String? addLabel;
  final RcEmojiResolver? emojiResolver;

  @override
  Widget build(BuildContext context) {
    final m = RcMetrics.of(context);
    final toggle = onToggle;
    return Wrap(
      spacing: m.reactionGap,
      runSpacing: m.reactionGap,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final r in reactions)
          RcReactionChip(
            shortCode: r.shortCode,
            count: r.count,
            label: r.label,
            mine: r.mine,
            emojiResolver: emojiResolver,
            onPressed: toggle == null ? null : () => toggle(r),
          ),
        if (onAdd case final add?)
          RcAddReactionChip(label: addLabel!, onPressed: add),
      ],
    );
  }
}

/// Dymek reakcji: wys. 22, ramka 1, promień 4, emoji 14, licznik c1
/// (`MessageReactions.styles.scss:9-57`, wycinek `reakcja`).
///
/// Domyślnie tło `surfaceHover`; na hover ramka `strokeDark`; moja reakcja
/// tło `surfaceSelected` i ramka `strokeDark`.
class RcReactionChip extends StatelessWidget {
  const RcReactionChip({
    required this.shortCode,
    required this.count,
    required this.label,
    this.mine = false,
    this.onPressed,
    this.emojiResolver,
    this.focusNode,
    super.key,
  });

  final String shortCode;
  final int count;

  /// Kto zareagował; czytnik czyta tę etykietę zamiast emoji i licznika.
  final String label;
  final bool mine;
  final VoidCallback? onPressed;
  final RcEmojiResolver? emojiResolver;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final countStyle = t.c1.copyWith(
      color: mine ? c.fontDefault : RcComponentColors.of(context).reactionCount,
    );
    return DefaultTextStyle(
      style: countStyle,
      child: RcPressable(
        onPressed: onPressed,
        semanticLabel: label,
        tooltip: label,
        toggled: mine,
        focusNode: focusNode,
        builder: (context, s) => _ChipFrame(
          state: s,
          mine: mine,
          padding: EdgeInsets.symmetric(horizontal: m.reactionPaddingH),
          child: Text.rich(
            TextSpan(
              children: [
                rcEmojiSpan(
                  shortCode: shortCode,
                  size: m.reactionEmoji,
                  style: countStyle,
                  textScaler: MediaQuery.textScalerOf(context),
                  resolver: emojiResolver,
                ),
                WidgetSpan(child: SizedBox(width: m.reactionContentGap)),
                TextSpan(text: '$count'),
              ],
            ),
            style: countStyle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ),
    );
  }
}

/// Przycisk dodania reakcji 22×22 obok dymków.
class RcAddReactionChip extends StatelessWidget {
  const RcAddReactionChip({
    required this.label,
    required this.onPressed,
    this.focusNode,
    super.key,
  });

  final String label;
  final VoidCallback? onPressed;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    return RcPressable(
      onPressed: onPressed,
      semanticLabel: label,
      tooltip: label,
      focusNode: focusNode,
      builder: (context, s) => _ChipFrame(
        state: s,
        mine: false,
        padding: EdgeInsets.zero,
        child: SizedBox.square(
          dimension: m.reactionHeight - 2 * m.borderDefault,
          child: Icon(
            _Icons.addReaction,
            size: m.reactionEmoji,
            color: s.enabled ? c.secondary.font : c.secondary.fontDisabled,
          ),
        ),
      ),
    );
  }
}

class _ChipFrame extends StatelessWidget {
  const _ChipFrame({
    required this.state,
    required this.mine,
    required this.padding,
    required this.child,
  });

  final RcPressState state;
  final bool mine;
  final EdgeInsets padding;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final border = state.focused
        ? c.strokeHighlight
        : mine || state.hovered || state.pressed
        ? c.strokeDark
        : c.strokeLight;
    return Container(
      constraints: BoxConstraints(minHeight: m.reactionHeight),
      padding: padding,
      decoration: BoxDecoration(
        color: mine ? c.surfaceSelected : c.surfaceHover,
        borderRadius: BorderRadius.circular(m.radiusMedium),
        border: Border.all(color: border, width: m.borderDefault),
        boxShadow: state.focused
            ? RcShadows.of(context)
                  .focusRing(c.shadowHighlight, width: m.focusRingWidth)
            : null,
      ),
      // Wiersz dostaje minimalną wysokość dymku i centruje treść w pionie.
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [Flexible(child: child)],
      ),
    );
  }
}
