import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/src/components/rc_button.dart';
import 'package:rc_ui/src/components/rc_checkbox.dart';
import 'package:rc_ui/src/components/rc_divider.dart';
import 'package:rc_ui/src/components/rc_icon_button.dart';
import 'package:rc_ui/src/components/rc_menu.dart';
import 'package:rc_ui/src/components/rc_tap_target.dart';
import 'package:rc_ui/src/components/rc_text_field.dart';
import 'package:rc_ui/src/components/rc_toggle.dart';
import 'package:rc_ui/src/theme/generated/rc_colors.g.dart';
import 'package:rc_ui/src/theme/generated/rc_icons.g.dart';
import 'package:rc_ui/src/theme/rc_metrics.dart';
import 'package:rc_ui/src/theme/rc_typography.dart';

/// Teksty interfejsu bloków UiKit.
@immutable
final class RcUiKitLabels {
  const RcUiKitLabels({
    required this.selectPlaceholder,
    required this.datePlaceholder,
    required this.more,
    required this.videoConference,
  });

  /// Pusta lista wyboru bez własnego `placeholder`, np. „Wybierz”.
  final String selectPlaceholder;

  /// Data bez wartości, np. „Wybierz datę”.
  final String datePlaceholder;

  /// Menu `overflow` dla czytnika ekranu, np. „Więcej”.
  final String more;

  /// Nagłówek bloku `video_conf`, np. „Rozmowa wideo”.
  final String videoConference;
}

/// Wszystko, czego bloki potrzebują od aplikacji: teksty, obrazy i akcje.
@immutable
final class RcUiKitScope {
  const RcUiKitScope({
    required this.labels,
    required this.text,
    required this.plain,
    required this.image,
    required this.onAction,
    this.busy = false,
    this.pickDate,
    this.valueOf,
    this.onChanged,
    this.onSubmit,
    this.errors = const {},
    this.videoConference,
  });

  final RcUiKitLabels labels;

  /// Tekst bloku: `mrkdwn` jako treść wiadomości, `plain_text` jako zwykły tekst w stylu.
  final Widget Function(BuildContext context, UiKitText text, TextStyle style)
  text;

  /// Tekst jednowierszowy (przycisk, opcja), już przetłumaczony.
  final String Function(UiKitText text) plain;

  /// Obraz spod adresu http(s) z bloku.
  final ImageProvider Function(Uri url) image;

  /// Akcja użytkownika na elemencie z wybraną wartością (opcja, data, lista wartości, tekst).
  final void Function(UiKitElement element, Object? value) onAction;

  /// Trwa poprzednia akcja: elementy są nieaktywne.
  final bool busy;

  /// Wybór daty (domyślnie okno Material); zwraca `rrrr-mm-dd` albo null.
  final Future<String?> Function(BuildContext context, String? initial)?
  pickDate;

  /// Bieżąca wartość elementu w formularzu okna albo panelu; null: wartość początkowa
  /// z bloku.
  final Object? Function(UiKitElement element)? valueOf;

  /// Zmiana wartości w formularzu (okno, panel). Bez niej każda zmiana jest akcją
  /// [onAction], jak w wiadomości. Z nią elementy bloku `input` tylko zmieniają stan,
  /// chyba że `dispatchActionConfig` każe wysłać akcję.
  final void Function(UiKitElement element, Object? value)? onChanged;

  /// Enter w jednowierszowym polu bloku `input`: wysłanie formularza.
  final VoidCallback? onSubmit;

  /// Błędy pól od aplikacji (`actionId` → tekst).
  final Map<String, String> errors;

  /// Blok `video_conf` (stan rozmowy, dołączenie); bez niego sama karta z nagłówkiem.
  final Widget Function(BuildContext context, UiKitVideoConference block)?
  videoConference;
}

/// Bloki UiKit wiadomości jak `fuselage-ui-kit` w powierzchni wiadomości: `section`,
/// `divider`, `context`, `actions`, `image`, `preview`, `input` i `video_conf`. Bloki
/// nieznane są pomijane.
class RcUiKitBlocks extends StatelessWidget {
  const RcUiKitBlocks({required this.blocks, required this.scope, super.key});

  final List<UiKitBlock> blocks;
  final RcUiKitScope scope;

  @override
  Widget build(BuildContext context) {
    final m = RcMetrics.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: m.spacing(8),
      children: [for (final block in blocks) ?_block(context, block)],
    );
  }

  Widget? _block(BuildContext context, UiKitBlock block) => switch (block) {
    UiKitSection() => _Section(block: block, scope: scope),
    UiKitDivider() => const RcDivider(),
    UiKitContext(:final elements) => RcUiKitContextRow(
      elements: elements,
      scope: scope,
    ),
    UiKitActions(:final elements) => Wrap(
      spacing: RcMetrics.of(context).spacing(8),
      runSpacing: RcMetrics.of(context).spacing(8),
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final element in elements)
          if (RcUiKitElement.supports(element))
            RcUiKitElement(element: element, scope: scope),
      ],
    ),
    UiKitImageBlock() => _ImageBlock(block: block, scope: scope),
    UiKitPreview() => _Preview(block: block, scope: scope),
    UiKitInput() => _Input(block: block, scope: scope),
    UiKitVideoConference() =>
      scope.videoConference?.call(context, block) ??
          RcUiKitVideoConferenceCard(label: scope.labels.videoConference),
    UiKitUnknownBlock() => null,
  };
}

class _Section extends StatelessWidget {
  const _Section({required this.block, required this.scope});

  final UiKitSection block;
  final RcUiKitScope scope;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final style = t.p2.copyWith(color: c.fontDefault);
    final fields = block.fields;
    final content = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: m.spacing(8),
      children: [
        if (block.text case final text?) scope.text(context, text, style),
        if (fields.isNotEmpty)
          // Pola stoją po dwa w wierszu, jak siatka `fuselage-ui-kit`.
          for (var i = 0; i < fields.length; i += 2)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: m.spacing(16),
              children: [
                Expanded(child: scope.text(context, fields[i], style)),
                Expanded(
                  child: i + 1 < fields.length
                      ? scope.text(context, fields[i + 1], style)
                      : const SizedBox.shrink(),
                ),
              ],
            ),
      ],
    );
    final accessory = block.accessory;
    if (accessory == null || !RcUiKitElement.supports(accessory)) {
      return content;
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: m.spacing(16),
      children: [
        Expanded(child: content),
        RcUiKitElement(element: accessory, scope: scope, accessory: true),
      ],
    );
  }
}

/// Blok `context`: małe teksty i obrazki w jednym wierszu (zawijanym).
class RcUiKitContextRow extends StatelessWidget {
  const RcUiKitContextRow({
    required this.elements,
    required this.scope,
    super.key,
  });

  final List<UiKitElement> elements;
  final RcUiKitScope scope;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final style = t.c1.copyWith(color: c.fontHint);
    return Wrap(
      spacing: m.spacing(8),
      runSpacing: m.spacing(4),
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final element in elements)
          switch (element) {
            // Tekst `mrkdwn` to treść wiadomości na całą szerokość; w wierszu kontekstu
            // zajmuje tyle, ile potrzebuje (jak w web).
            UiKitTextElement(:final text) => IntrinsicWidth(
              child: scope.text(context, text, style),
            ),
            UiKitImageElement(:final imageUrl, :final altText) => _Image(
              url: imageUrl,
              alt: altText,
              scope: scope,
              size: Size.square(m.iconSize),
            ),
            _ => const SizedBox.shrink(),
          },
      ],
    );
  }
}

class _Image extends StatelessWidget {
  const _Image({
    required this.url,
    required this.alt,
    required this.scope,
    required this.size,
  });

  final Uri url;
  final String alt;
  final RcUiKitScope scope;
  final Size size;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    return Semantics(
      image: true,
      label: alt,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(m.radiusMedium),
        child: SizedBox.fromSize(
          size: size,
          child: ColoredBox(
            color: c.surfaceNeutral,
            child: Image(
              image: scope.image(url),
              fit: BoxFit.cover,
              excludeFromSemantics: true,
              errorBuilder: (context, error, stack) => const SizedBox.shrink(),
            ),
          ),
        ),
      ),
    );
  }
}

class _ImageBlock extends StatelessWidget {
  const _ImageBlock({required this.block, required this.scope});

  final UiKitImageBlock block;
  final RcUiKitScope scope;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: m.spacing(4),
      children: [
        if (block.title case final title?)
          scope.text(context, title, t.c1.copyWith(color: c.fontHint)),
        ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: m.attachmentImageMaxWidth,
            maxHeight: m.attachmentImageMaxHeight,
          ),
          child: Semantics(
            image: true,
            label: block.altText,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(m.radiusMedium),
              child: Image(
                image: scope.image(block.imageUrl),
                fit: BoxFit.contain,
                excludeFromSemantics: true,
                errorBuilder: (context, error, stack) => SizedBox.square(
                  dimension: m.attachmentImageFallback,
                  child: ColoredBox(color: c.surfaceNeutral),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Blok `preview`: karta z obrazem (u góry) albo miniaturą (z boku), tytułem, opisem
/// i stopką.
class _Preview extends StatelessWidget {
  const _Preview({required this.block, required this.scope});

  final UiKitPreview block;
  final RcUiKitScope scope;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final link = block.externalUrl;
    final titleStyle = t.p2b.copyWith(
      color: link == null ? c.fontTitlesLabels : c.fontInfo,
    );
    final texts = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: m.spacing(4),
      children: [
        for (final title in block.title) scope.text(context, title, titleStyle),
        for (final text in block.description)
          scope.text(context, text, t.c1.copyWith(color: c.fontDefault)),
        if (block.footer case final footer?)
          RcUiKitContextRow(elements: footer.elements, scope: scope),
      ],
    );
    final image = block.image;
    final thumb = block.thumb;
    final card = Container(
      width: m.linkPreviewWidth,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(m.radiusMedium),
        border: Border.all(color: c.strokeExtraLight, width: m.borderDefault),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (image != null)
            SizedBox(
              height: m.linkPreviewImageHeight,
              child: Image(
                image: scope.image(image.url),
                fit: BoxFit.cover,
                excludeFromSemantics: true,
                errorBuilder: (context, error, stack) =>
                    ColoredBox(color: c.surfaceNeutral),
              ),
            ),
          Padding(
            padding: m.linkPreviewPadding,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: m.spacing(8),
              children: [
                if (thumb != null && image == null)
                  _Image(
                    url: thumb.url,
                    alt: '',
                    scope: scope,
                    size: Size.square(m.filePreviewIcon),
                  ),
                Expanded(child: texts),
              ],
            ),
          ),
        ],
      ),
    );
    return Align(alignment: AlignmentDirectional.centerStart, child: card);
  }
}

class _Input extends StatelessWidget {
  const _Input({required this.block, required this.scope});

  final UiKitInput block;
  final RcUiKitScope scope;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final element = block.element;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: m.fieldLabelGap,
      children: [
        scope.text(
          context,
          block.label,
          t.p2m.copyWith(color: c.fontTitlesLabels),
        ),
        if (RcUiKitElement.supports(element))
          RcUiKitElement(
            element: element,
            scope: scope,
            label: block.label,
            input: true,
          ),
        // Pole tekstowe pokazuje błąd samo (z ramką), reszta pod elementem.
        if (scope.errors[element.actionId] case final error?
            when element is! UiKitTextInput)
          Semantics(
            liveRegion: true,
            child: Text(error, style: t.c1.copyWith(color: c.fontDanger)),
          ),
        if (block.hint case final hint?)
          scope.text(context, hint, t.c1.copyWith(color: c.fontHint)),
      ],
    );
  }
}

/// Karta `video_conf` bez stanu rozmowy: sam nagłówek (także w trakcie wczytywania).
class RcUiKitVideoConferenceCard extends StatelessWidget {
  const RcUiKitVideoConferenceCard({required this.label, super.key});

  final String label;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: Container(
        width: m.linkPreviewWidth,
        padding: m.linkPreviewPadding,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(m.radiusMedium),
          border: Border.all(color: c.strokeExtraLight, width: m.borderDefault),
        ),
        child: Row(
          spacing: m.spacing(8),
          children: [
            Icon(RcIcons.video, size: m.iconSize, color: c.fontSecondaryInfo),
            Expanded(
              child: Text(
                label,
                style: t.p2b.copyWith(color: c.fontTitlesLabels),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Element interaktywny bloku: przycisk, lista wyboru, menu `overflow`, data, pole tekstu,
/// przełączniki albo obrazek.
class RcUiKitElement extends StatelessWidget {
  const RcUiKitElement({
    required this.element,
    required this.scope,
    this.accessory = false,
    this.label,
    this.input = false,
    super.key,
  });

  final UiKitElement element;
  final RcUiKitScope scope;

  /// Element bloku `input`: w formularzu zmiana wartości nie jest akcją.
  final bool input;

  /// Element z boku sekcji (obrazek ma wtedy stały rozmiar).
  final bool accessory;

  /// Etykieta bloku `input` dla czytnika ekranu.
  final UiKitText? label;

  /// Czy element ma widok (nieznane i tekstowe elementy nie mają).
  static bool supports(UiKitElement element) => switch (element) {
    UiKitButton() ||
    UiKitSelect() ||
    UiKitOverflow() ||
    UiKitDatePicker() ||
    UiKitTextInput() ||
    UiKitToggle() ||
    UiKitImageElement() => true,
    UiKitTextElement() || UiKitUnknownElement() => false,
  };

  @override
  Widget build(BuildContext context) {
    final m = RcMetrics.of(context);
    final enabled = !scope.busy;
    final act = uiKitChangeHandler(element, scope, input: input);
    final key = ValueKey((element.blockId, element.actionId));
    return switch (element) {
      UiKitButton(:final text, :final style) => RcButton(
        size: RcButtonSize.small,
        variant: switch (style) {
          UiKitButtonStyle.primary => RcButtonVariant.primary,
          UiKitButtonStyle.danger => RcButtonVariant.danger,
          UiKitButtonStyle.success => RcButtonVariant.success,
          _ => RcButtonVariant.secondary,
        },
        onPressed: enabled ? () => act(null) : null,
        child: Text(scope.plain(text)),
      ),
      final UiKitSelect select => _Select(
        key: key,
        select: select,
        scope: scope,
        label: label,
        onChanged: act,
      ),
      UiKitOverflow(:final options) => Builder(
        builder: (button) => RcIconButton(
          icon: RcIcons.kebab,
          semanticLabel: scope.labels.more,
          onPressed: enabled
              ? () async {
                  final value = await showRcMenu<String>(
                    context: button,
                    semanticLabel: scope.labels.more,
                    sections: [
                      RcMenuSection(
                        items: [
                          for (final option in options)
                            RcMenuItem(
                              value: option.value,
                              label: scope.plain(option.text),
                            ),
                        ],
                      ),
                    ],
                  );
                  if (value != null) act(value);
                }
              : null,
        ),
      ),
      final UiKitDatePicker picker => _DatePicker(
        key: key,
        picker: picker,
        scope: scope,
        onChanged: act,
      ),
      final UiKitTextInput field => _TextInput(
        key: key,
        input: field,
        scope: scope,
        label: label,
        inInput: input,
      ),
      final UiKitToggle toggle => _Toggles(
        key: key,
        toggle: toggle,
        scope: scope,
        onChanged: act,
      ),
      UiKitImageElement(:final imageUrl, :final altText) => _Image(
        url: imageUrl,
        alt: altText,
        scope: scope,
        size: Size.square(
          accessory ? m.filePreviewIcon : m.attachmentImageFallback,
        ),
      ),
      UiKitTextElement() || UiKitUnknownElement() => const SizedBox.shrink(),
    };
  }
}

/// Co robi wybór wartości w elemencie: zmienia stan formularza
/// ([RcUiKitScope.onChanged]) i wysyła akcję ([RcUiKitScope.onAction]) poza blokiem
/// `input`, w wiadomości albo przy `on_item_selected` (jak `useUiKitState` w
/// fuselage-ui-kit).
ValueChanged<Object?> uiKitChangeHandler(
  UiKitElement element,
  RcUiKitScope scope, {
  required bool input,
}) => (value) {
  final changed = scope.onChanged;
  changed?.call(element, value);
  if (changed == null ||
      !input ||
      element.dispatchActionConfig.contains('on_item_selected')) {
    scope.onAction(element, value);
  }
};

/// Wartości z formularza ([RcUiKitScope.valueOf]) jako lista napisów; bez nich [fallback].
List<String> _valuesOf(Object? value, List<String> fallback) => switch (value) {
  final String one => [one],
  final List<Object?> many => List.unmodifiable(many.whereType<String>()),
  _ => fallback,
};

/// Pole wyboru wyglądające jak `RcTextField` małe: wartość i strzałka; otwiera menu opcji.
class _SelectField extends StatelessWidget {
  const _SelectField({
    required this.text,
    required this.icon,
    required this.onTap,
    required this.semanticLabel,
    this.placeholder = false,
  });

  final String text;
  final IconData icon;
  final VoidCallback? onTap;
  final String semanticLabel;
  final bool placeholder;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final enabled = onTap != null;
    return RcTapTarget(
      onTap: onTap,
      semanticLabel: semanticLabel,
      expandHitArea: false,
      builder: (context, state) => Container(
        height: m.inputHeightSmall,
        constraints: BoxConstraints(minWidth: m.menuMinWidth),
        padding: EdgeInsets.symmetric(horizontal: m.inputPaddingHSmall),
        decoration: BoxDecoration(
          color: enabled ? c.surfaceLight : c.surfaceDisabled,
          borderRadius: BorderRadius.circular(m.radiusMedium),
          border: Border.all(
            color: state.focused
                ? c.strokeHighlight
                : state.hovered
                ? c.strokeDark
                : c.strokeLight,
            width: m.borderDefault,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: m.spacing(8),
          children: [
            Flexible(
              child: Text(
                text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: t.p2.copyWith(
                  color: !enabled
                      ? c.fontDisabled
                      : placeholder
                      ? c.fontHint
                      : c.fontDefault,
                ),
              ),
            ),
            Icon(
              icon,
              size: m.iconSizeSmall,
              color: enabled ? c.fontSecondaryInfo : c.fontDisabled,
            ),
          ],
        ),
      ),
    );
  }
}

/// `static_select` i `multi_static_select`: wybór w menu. Przy wielokrotnym każdy wybór
/// dodaje albo zdejmuje opcję i wysyła całą listę.
class _Select extends StatefulWidget {
  const _Select({
    required this.select,
    required this.scope,
    required this.onChanged,
    this.label,
    super.key,
  });

  final UiKitSelect select;
  final RcUiKitScope scope;
  final ValueChanged<Object?> onChanged;
  final UiKitText? label;

  @override
  State<_Select> createState() => _SelectState();
}

class _SelectState extends State<_Select> {
  late List<String> _values = _valuesOf(
    widget.scope.valueOf?.call(widget.select),
    widget.select.initialValues,
  );

  List<UiKitOption> get _all => [
    ...widget.select.options,
    for (final group in widget.select.optionGroups) ...group.options,
  ];

  Future<void> _open(BuildContext button) async {
    final scope = widget.scope;
    final select = widget.select;
    RcMenuItem<String> item(UiKitOption option) => RcMenuItem(
      value: option.value,
      label: scope.plain(option.text),
      icon: _values.contains(option.value) ? RcIcons.check : null,
    );
    final value = await showRcMenu<String>(
      context: button,
      semanticLabel: _title,
      sections: [
        if (select.options.isNotEmpty)
          RcMenuSection(items: [for (final o in select.options) item(o)]),
        for (final group in select.optionGroups)
          RcMenuSection(
            title: scope.plain(group.label),
            items: [for (final o in group.options) item(o)],
          ),
      ],
    );
    if (value == null || !mounted) return;
    final List<String> next;
    if (select.multiple) {
      next = _values.contains(value)
          ? [..._values.where((v) => v != value)]
          : [..._values, value];
      final max = select.maxSelectItems;
      if (max != null && next.length > max) return;
    } else {
      next = [value];
    }
    setState(() => _values = next);
    widget.onChanged(select.multiple ? next : value);
  }

  String get _title => switch (widget.label ?? widget.select.placeholder) {
    final text? => widget.scope.plain(text),
    null => widget.scope.labels.selectPlaceholder,
  };

  @override
  Widget build(BuildContext context) {
    final scope = widget.scope;
    final chosen = [
      for (final option in _all)
        if (_values.contains(option.value)) scope.plain(option.text),
    ];
    final placeholder = switch (widget.select.placeholder) {
      final text? => scope.plain(text),
      null => scope.labels.selectPlaceholder,
    };
    return Builder(
      builder: (button) => _SelectField(
        text: chosen.isEmpty ? placeholder : chosen.join(', '),
        placeholder: chosen.isEmpty,
        icon: RcIcons.chevronDown,
        semanticLabel: [
          _title,
          ?(chosen.isEmpty ? null : chosen.join(', ')),
        ].join(': '),
        onTap: scope.busy ? null : () => unawaited(_open(button)),
      ),
    );
  }
}

class _DatePicker extends StatefulWidget {
  const _DatePicker({
    required this.picker,
    required this.scope,
    required this.onChanged,
    super.key,
  });

  final UiKitDatePicker picker;
  final RcUiKitScope scope;
  final ValueChanged<Object?> onChanged;

  @override
  State<_DatePicker> createState() => _DatePickerState();
}

class _DatePickerState extends State<_DatePicker> {
  late String? _value = switch (widget.scope.valueOf?.call(widget.picker)) {
    final String value => value,
    _ => widget.picker.initialDate,
  };

  Future<void> _pick() async {
    final pick = widget.scope.pickDate ?? _materialDate;
    final value = await pick(context, _value);
    if (value == null || !mounted) return;
    setState(() => _value = value);
    widget.onChanged(value);
  }

  @override
  Widget build(BuildContext context) {
    final scope = widget.scope;
    final placeholder = switch (widget.picker.placeholder) {
      final text? => scope.plain(text),
      null => scope.labels.datePlaceholder,
    };
    return _SelectField(
      text: _value ?? placeholder,
      placeholder: _value == null,
      icon: RcIcons.calendar,
      semanticLabel: [placeholder, ?_value].join(': '),
      onTap: scope.busy ? null : () => unawaited(_pick()),
    );
  }
}

/// Data w formacie UiKit (`rrrr-mm-dd`).
String uiKitDate(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';

Future<String?> _materialDate(BuildContext context, String? initial) async {
  final now = DateTime.now();
  final date = await showDatePicker(
    context: context,
    initialDate: DateTime.tryParse(initial ?? '') ?? now,
    firstDate: DateTime(now.year - 100),
    lastDate: DateTime(now.year + 100),
  );
  return date == null ? null : uiKitDate(date);
}

/// Pole tekstowe. W wiadomości wartość idzie do aplikacji po Enter. W formularzu (blok
/// `input` okna albo panelu) każda zmiana trafia do stanu, Enter wysyła formularz, a akcję
/// wysyłają tylko `on_character_entered` (przy każdej zmianie) i `on_enter_pressed`.
/// Wysokość pola `multiline` w wierszach: `TextAreaInput rows={6}` w fuselage-ui-kit.
const _multilineRows = 6;

class _TextInput extends StatefulWidget {
  const _TextInput({
    required this.input,
    required this.scope,
    required this.inInput,
    this.label,
    super.key,
  });

  final UiKitTextInput input;
  final RcUiKitScope scope;
  final bool inInput;
  final UiKitText? label;

  @override
  State<_TextInput> createState() => _TextInputState();
}

class _TextInputState extends State<_TextInput> {
  late final _controller = TextEditingController(
    text: switch (widget.scope.valueOf?.call(widget.input)) {
      final String value => value,
      _ => widget.input.initialValue,
    },
  );

  bool get _form => widget.inInput && widget.scope.onChanged != null;

  bool _dispatches(String when) =>
      widget.input.dispatchActionConfig.contains(when);

  void _changed(String value) {
    widget.scope.onChanged?.call(widget.input, value);
    if (_form && _dispatches('on_character_entered')) {
      widget.scope.onAction(widget.input, value);
    }
  }

  void _submitted(String value) {
    if (!_form || _dispatches('on_enter_pressed')) {
      widget.scope.onAction(widget.input, value);
    } else {
      widget.scope.onSubmit?.call();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final input = widget.input;
    final scope = widget.scope;
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: RcMetrics.of(context).modalWidth),
      child: RcTextField(
        controller: _controller,
        size: RcTextFieldSize.small,
        enabled: !scope.busy,
        semanticLabel: switch (widget.label) {
          final label? => scope.plain(label),
          null => null,
        },
        placeholder: switch (input.placeholder) {
          final text? => scope.plain(text),
          null => null,
        },
        errorText: scope.errors[input.actionId],
        maxLines: input.multiline ? null : 1,
        minLines: input.multiline ? _multilineRows : null,
        keyboardType: switch (input.kind) {
          UiKitTextInputKind.number => TextInputType.numberWithOptions(
            decimal: input.decimalAllowed,
            signed: true,
          ),
          UiKitTextInputKind.email => TextInputType.emailAddress,
          UiKitTextInputKind.url => TextInputType.url,
          UiKitTextInputKind.plain =>
            input.multiline ? TextInputType.multiline : TextInputType.text,
        },
        onChanged: _changed,
        onSubmitted: _submitted,
      ),
    );
  }
}

/// `toggle_switch`, `checkbox` i `radio_button`: każda zmiana wysyła wybrane wartości
/// (przy `radio_button` jedną).
class _Toggles extends StatefulWidget {
  const _Toggles({
    required this.toggle,
    required this.scope,
    required this.onChanged,
    super.key,
  });

  final UiKitToggle toggle;
  final RcUiKitScope scope;
  final ValueChanged<Object?> onChanged;

  @override
  State<_Toggles> createState() => _TogglesState();
}

class _TogglesState extends State<_Toggles> {
  late List<String> _values = _valuesOf(
    widget.scope.valueOf?.call(widget.toggle),
    widget.toggle.initialValues,
  );

  void _set(String value, bool on) {
    final toggle = widget.toggle;
    final radio = toggle.kind == UiKitToggleKind.radio;
    final next = radio
        ? [if (on) value]
        : on
        ? [..._values, value]
        : [..._values.where((v) => v != value)];
    setState(() => _values = next);
    widget.onChanged(radio ? next.firstOrNull : next);
  }

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final scope = widget.scope;
    final enabled = !scope.busy;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: m.spacing(4),
      children: [
        for (final option in widget.toggle.options)
          if (widget.toggle.kind == UiKitToggleKind.toggleSwitch)
            Row(
              mainAxisSize: MainAxisSize.min,
              spacing: m.spacing(8),
              children: [
                RcToggle(
                  value: _values.contains(option.value),
                  semanticLabel: scope.plain(option.text),
                  onChanged: enabled ? (on) => _set(option.value, on) : null,
                ),
                // Etykieta przełącza jak etykieta pola wyboru; czytnik ma ją w przełączniku.
                ExcludeSemantics(
                  child: GestureDetector(
                    onTap: enabled
                        ? () => _set(
                            option.value,
                            !_values.contains(option.value),
                          )
                        : null,
                    child: Text(
                      scope.plain(option.text),
                      style: t.p2.copyWith(
                        color: enabled ? c.fontDefault : c.fontDisabled,
                      ),
                    ),
                  ),
                ),
              ],
            )
          else
            RcCheckbox(
              value: _values.contains(option.value),
              radio: widget.toggle.kind == UiKitToggleKind.radio,
              onChanged: enabled
                  ? (on) => _set(option.value, on ?? false)
                  : null,
              label: Text(
                scope.plain(option.text),
                style: t.p2.copyWith(color: c.fontDefault),
              ),
            ),
      ],
    );
  }
}

/// Stare przyciski załącznika (`attachments[].actions`): przyciski albo obrazki w rzędzie.
class RcAttachmentActions extends StatelessWidget {
  const RcAttachmentActions({
    required this.actions,
    required this.onPressed,
    required this.image,
    this.busy = false,
    super.key,
  });

  final List<AttachmentAction> actions;
  final ValueChanged<AttachmentAction> onPressed;
  final ImageProvider Function(Uri url) image;

  /// Trwa poprzednia akcja (np. wysyłka wiadomości): przyciski są nieaktywne.
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    return Wrap(
      spacing: m.spacing(8),
      runSpacing: m.spacing(8),
      children: [
        for (final action in actions)
          if (action.imageUrl case final url?)
            RcTapTarget(
              onTap: busy ? null : () => onPressed(action),
              semanticLabel: action.text,
              expandHitArea: false,
              builder: (context, state) => DecoratedBox(
                position: DecorationPosition.foreground,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(m.radiusMedium),
                  border: state.focused
                      ? Border.all(
                          color: c.strokeHighlight,
                          width: m.focusRingWidth,
                        )
                      : null,
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(m.radiusMedium),
                  child: SizedBox.square(
                    dimension: m.filePreviewIcon,
                    child: Image(
                      image: image(url),
                      fit: BoxFit.cover,
                      excludeFromSemantics: true,
                      errorBuilder: (context, error, stack) =>
                          ColoredBox(color: c.surfaceNeutral),
                    ),
                  ),
                ),
              ),
            )
          else
            RcButton(
              size: RcButtonSize.small,
              variant: RcButtonVariant.secondary,
              onPressed: busy ? null : () => onPressed(action),
              child: Text(action.text),
            ),
      ],
    );
  }
}
