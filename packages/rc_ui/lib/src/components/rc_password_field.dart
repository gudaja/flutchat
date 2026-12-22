import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/src/components/rc_text_field.dart';
import 'package:rc_ui/src/theme/generated/rc_icons.g.dart';

/// Ikony pola hasła w jednym miejscu (później font ikon).
abstract final class _Icons {
  static const show = RcIcons.eye;
  static const hide = RcIcons.eyeOff;
}

/// Pole hasła z przyciskiem pokazywania treści.
///
/// Domyślnie podpowiada menedżerom haseł [AutofillHints.password]; przy
/// zakładaniu konta podaj [AutofillHints.newPassword]. Pola formularza
/// logowania warto objąć [AutofillGroup].
class RcPasswordField extends StatefulWidget {
  const RcPasswordField({
    required this.showLabel,
    required this.hideLabel,
    this.controller,
    this.focusNode,
    this.label,
    this.placeholder,
    this.description,
    this.errorText,
    this.isRequired = false,
    this.enabled = true,
    this.autofocus = false,
    this.autofillHints = const [AutofillHints.password],
    this.textInputAction,
    this.onChanged,
    this.onSubmitted,
    super.key,
  });

  /// Etykieta dostępności przycisku, gdy hasło jest ukryte.
  final String showLabel;

  /// Etykieta dostępności przycisku, gdy hasło jest widoczne.
  final String hideLabel;
  final TextEditingController? controller;
  final FocusNode? focusNode;
  final String? label;
  final String? placeholder;
  final String? description;
  final String? errorText;
  final bool isRequired;
  final bool enabled;
  final bool autofocus;
  final Iterable<String>? autofillHints;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  @override
  State<RcPasswordField> createState() => _RcPasswordFieldState();
}

class _RcPasswordFieldState extends State<RcPasswordField> {
  bool _visible = false;

  @override
  Widget build(BuildContext context) => RcTextField(
    controller: widget.controller,
    focusNode: widget.focusNode,
    label: widget.label,
    placeholder: widget.placeholder,
    description: widget.description,
    errorText: widget.errorText,
    isRequired: widget.isRequired,
    enabled: widget.enabled,
    autofocus: widget.autofocus,
    obscureText: !_visible,
    autocorrect: false,
    enableSuggestions: false,
    keyboardType: TextInputType.visiblePassword,
    autofillHints: widget.autofillHints,
    textInputAction: widget.textInputAction,
    onChanged: widget.onChanged,
    onSubmitted: widget.onSubmitted,
    trailing: RcFieldButton(
      icon: _visible ? _Icons.hide : _Icons.show,
      semanticLabel: _visible ? widget.hideLabel : widget.showLabel,
      onPressed: widget.enabled
          ? () => setState(() => _visible = !_visible)
          : null,
    ),
  );
}
