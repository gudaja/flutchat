import 'dart:async';

import 'package:flutchat/src/app/failures.dart';
import 'package:flutchat/src/app/l10n.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

/// Przewijana treść panelu z odstępem 24 jak `ContextualbarScrollableContent` oryginału.
class PanelScroll extends StatelessWidget {
  const PanelScroll({required this.children, super.key});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final m = RcMetrics.of(context);
    return ListView(
      padding: EdgeInsets.all(m.spacing(24)),
      children: [
        for (final (i, child) in children.indexed) ...[
          if (i > 0) SizedBox(height: m.spacing(16)),
          child,
        ],
      ],
    );
  }
}

/// Pole informacji: etykieta p2b i tekst, który można zaznaczyć (`InfoPanelField`).
class InfoField extends StatelessWidget {
  const InfoField({required this.label, required this.text, super.key});

  final String label;
  final String text;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: t.p2b.copyWith(color: c.fontTitlesLabels)),
        SizedBox(height: m.spacing(8)),
        SelectableText(text, style: t.p2.copyWith(color: c.fontDefault)),
      ],
    );
  }
}

/// Wiersz przełącznika z etykietą i opisem, jak w formularzach oryginału.
class ToggleRow extends StatelessWidget {
  const ToggleRow({
    required this.label,
    required this.value,
    required this.onChanged,
    this.description,
    super.key,
  });

  final String label;
  final String? description;
  final bool value;

  /// Null wyłącza przełącznik.
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final enabled = onChanged != null;
    return MergeSemantics(
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: t.p2m.copyWith(
                    color: enabled ? c.fontTitlesLabels : c.fontDisabled,
                  ),
                ),
                if (description case final description?) ...[
                  SizedBox(height: m.fieldHintGap),
                  Text(
                    description,
                    style: t.c1.copyWith(color: c.fontSecondaryInfo),
                  ),
                ],
              ],
            ),
          ),
          SizedBox(width: m.spacing(16)),
          // Nazwę daje tekst obok: MergeSemantics z etykietą przełącznika czytałby ją dwa razy.
          RcToggle(value: value, onChanged: onChanged),
        ],
      ),
    );
  }
}

/// Pole wyboru jednej z [options]: wygląda jak pole tekstowe ze strzałką, wybór w menu.
class SelectField<T> extends StatelessWidget {
  const SelectField({
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
    this.showLabel = true,
    super.key,
  });

  final String label;
  final T value;
  final List<(T, String)> options;
  final ValueChanged<T>? onChanged;

  /// Fałsz: etykieta tylko dla czytnika ekranu (np. filtr obok pola szukania).
  final bool showLabel;

  Future<void> _open(BuildContext context) async {
    final box = context.findRenderObject()! as RenderBox;
    final rect = box.localToGlobal(Offset.zero) & box.size;
    final choice = await showRcMenu<T>(
      context: context,
      semanticLabel: label,
      anchorRect: rect,
      pointerKind: PointerDeviceKind.mouse,
      sections: [
        RcMenuSection(
          items: [
            for (final (option, text) in options)
              RcMenuItem(
                value: option,
                label: text,
                icon: option == value ? RcIcons.check : null,
              ),
          ],
        ),
      ],
    );
    if (choice != null) onChanged?.call(choice);
  }

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final current = options.where((o) => o.$1 == value).firstOrNull?.$2 ?? '';
    final enabled = onChanged != null;
    final field = Builder(
      builder: (anchor) => RcTapTarget(
        onTap: enabled ? () => unawaited(_open(anchor)) : null,
        semanticLabel: '$label: $current',
        // Wartość jest już w etykiecie; bez tego czytnik przeczyta ją dwa razy.
        excludeVisualSemantics: true,
        builder: (context, state) => Container(
          constraints: BoxConstraints(minHeight: m.inputHeight),
          padding: EdgeInsets.symmetric(horizontal: m.inputPaddingH),
          decoration: BoxDecoration(
            color: enabled ? c.surfaceLight : c.surfaceDisabled,
            borderRadius: BorderRadius.circular(m.radiusMedium),
            border: Border.all(
              color: state.focused
                  ? c.strokeHighlight
                  : state.hovered
                  ? c.strokeMedium
                  : c.strokeLight,
              width: m.borderDefault,
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  current,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: t.p2.copyWith(
                    color: enabled ? c.fontDefault : c.fontDisabled,
                  ),
                ),
              ),
              Icon(
                RcIcons.chevronDown,
                size: m.iconSize,
                color: c.fontSecondaryInfo,
              ),
            ],
          ),
        ),
      ),
    );
    if (!showLabel) return field;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ExcludeSemantics(
          child: Text(label, style: t.p2m.copyWith(color: c.fontTitlesLabels)),
        ),
        SizedBox(height: m.fieldLabelGap),
        field,
      ],
    );
  }
}

/// Potwierdzenie działania, którego nie da się cofnąć. Zwraca, czy potwierdzono.
Future<bool> confirmAction(
  BuildContext context, {
  required String title,
  required String body,
  required String confirm,
  bool danger = true,
}) async {
  final l10n = context.l10n;
  final result = await showRcModal<bool>(
    context: context,
    builder: (context) => RcModal(
      title: title,
      closeLabel: l10n.close,
      actions: [
        RcButton(
          variant: RcButtonVariant.secondary,
          size: RcButtonSize.medium,
          autofocus: true,
          onPressed: () => Navigator.pop(context, false),
          child: Text(l10n.cancel),
        ),
        RcButton(
          variant: danger ? RcButtonVariant.danger : RcButtonVariant.primary,
          size: RcButtonSize.medium,
          onPressed: () => Navigator.pop(context, true),
          child: Text(confirm),
        ),
      ],
      child: Text(body),
    ),
  );
  return result ?? false;
}

/// Komunikat o nieudanej operacji na dole ekranu.
void showActionFailure(BuildContext context, RcException error) =>
    showFailure(context, Failure.fromRc(error));

void showFailure(BuildContext context, Failure failure) {
  final text = failureMessage(context.l10n, failure);
  ScaffoldMessenger.maybeOf(context)
      ?.showSnackBar(SnackBar(content: Text(text)));
}

/// Krótka informacja na dole ekranu (np. „Skopiowano”).
void showNotice(BuildContext context, String text) =>
    ScaffoldMessenger.maybeOf(context)
        ?.showSnackBar(SnackBar(content: Text(text)));
