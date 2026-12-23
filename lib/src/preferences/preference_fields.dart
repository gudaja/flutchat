import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

/// Rozwijana sekcja strony preferencji (`Accordion` oryginału): nagłówek h4 ze strzałką,
/// linie nad i pod sekcją.
class PreferenceSection extends StatefulWidget {
  const PreferenceSection({
    required this.title,
    required this.children,
    this.initiallyExpanded = false,
    super.key,
  });

  final String title;
  final List<Widget> children;
  final bool initiallyExpanded;

  @override
  State<PreferenceSection> createState() => _PreferenceSectionState();
}

class _PreferenceSectionState extends State<PreferenceSection> {
  late bool _expanded = widget.initiallyExpanded;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final gap = m.spacing(24);
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: c.strokeExtraLight, width: m.borderDefault),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Nagłówek, a w nim przycisk ze stanem rozwinięcia, który bierze nazwę z tekstu
          // (akordeon WAI-ARIA). Węzeł z obiema rolami przeglądarka dostaje jako sam
          // nagłówek, a przycisk z osobnym nagłówkiem w środku nie ma nazwy (AT-SPI).
          Semantics(
            container: true,
            header: true,
            child: RcTapTarget(
              onTap: () => setState(() => _expanded = !_expanded),
              builder: (context, state) => Semantics(
                expanded: _expanded,
                child: Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: m.spacing(8),
                    vertical: gap,
                  ),
                  color: state.hovered ? c.surfaceHover : null,
                  foregroundDecoration: state.focused
                      ? BoxDecoration(
                          border: Border.all(
                            color: c.strokeHighlight,
                            width: m.focusRingWidth,
                          ),
                        )
                      : null,
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          widget.title,
                          style: t.h4.copyWith(color: c.fontTitlesLabels),
                        ),
                      ),
                      ExcludeSemantics(
                        child: Icon(
                          _expanded ? RcIcons.chevronUp : RcIcons.chevronDown,
                          size: m.iconSize,
                          color: c.fontDefault,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (_expanded)
            Padding(
              padding: EdgeInsetsDirectional.only(
                start: m.spacing(8),
                end: m.spacing(8),
                bottom: gap,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (i, child) in widget.children.indexed) ...[
                    if (i > 0) SizedBox(height: gap),
                    child,
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Etykieta i opis pola preferencji.
class _FieldLabel extends StatelessWidget {
  const _FieldLabel({required this.label, this.description});

  final String label;
  final String? description;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final t = RcTypography.of(context);
    final description = this.description;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: t.p2m.copyWith(color: c.fontTitlesLabels)),
        if (description != null)
          Text(description, style: t.c1.copyWith(color: c.fontHint)),
      ],
    );
  }
}

/// Przełącznik z etykietą (cały wiersz przełącza).
class PreferenceToggle extends StatelessWidget {
  const PreferenceToggle({
    required this.label,
    required this.value,
    required this.onChanged,
    this.description,
    super.key,
  });

  final String label;
  final String? description;
  final bool value;

  /// Null: przełącznik nieaktywny.
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final m = RcMetrics.of(context);
    final change = onChanged;
    return MergeSemantics(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: change == null ? null : () => change(!value),
        child: Row(
          children: [
            Expanded(
              child: _FieldLabel(label: label, description: description),
            ),
            SizedBox(width: m.spacing(16)),
            RcToggle(value: value, onChanged: change),
          ],
        ),
      ),
    );
  }
}

/// Wybór jednej z opcji: pole jak pole tekstowe, które otwiera menu z zaznaczoną opcją.
class PreferenceSelect<T> extends StatelessWidget {
  const PreferenceSelect({
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
    this.description,
    super.key,
  });

  final String label;
  final String? description;
  final T value;

  /// Wartość i jej nazwa, w kolejności menu.
  final List<(T, String)> options;
  final ValueChanged<T>? onChanged;

  String get _current =>
      options.where((o) => o.$1 == value).firstOrNull?.$2 ?? '';

  Future<void> _open(BuildContext context) async {
    final change = onChanged;
    if (change == null) return;
    final chosen = await showRcMenu<T>(
      context: context,
      semanticLabel: label,
      sections: [
        RcMenuSection(
          items: [
            for (final (option, name) in options)
              RcMenuItem(value: option, label: name, selected: option == value),
          ],
        ),
      ],
    );
    if (chosen != null && chosen != value) change(chosen);
  }

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final enabled = onChanged != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ExcludeSemantics(
          child: _FieldLabel(label: label, description: description),
        ),
        SizedBox(height: m.fieldLabelGap),
        Builder(
          builder: (context) => RcTapTarget(
            onTap: enabled ? () => _open(context) : null,
            semanticLabel: '$label: $_current',
            excludeVisualSemantics: true,
            builder: (context, state) => Container(
              constraints: BoxConstraints(minHeight: m.inputHeight),
              padding: EdgeInsets.symmetric(horizontal: m.inputPaddingH),
              decoration: BoxDecoration(
                color: enabled ? c.surfaceLight : c.surfaceDisabled,
                borderRadius: BorderRadius.circular(m.radiusDefault),
                border: Border.all(
                  color: state.focused
                      ? c.strokeHighlight
                      : state.hovered
                      ? c.strokeMedium
                      : c.strokeLight,
                  width: state.focused ? m.focusRingWidth : m.borderDefault,
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _current,
                      style: t.p2.copyWith(
                        color: enabled ? c.fontDefault : c.fontDisabled,
                      ),
                    ),
                  ),
                  Icon(
                    RcIcons.chevronDown,
                    size: m.iconSize,
                    color: c.fontDefault,
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
