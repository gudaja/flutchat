import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/app_lock/pin_hash.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

/// Pole kodu PIN: cyfry, ukryte, bez podpowiedzi klawiatury i bez autouzupełniania.
class PinField extends StatelessWidget {
  const PinField({
    required this.controller,
    required this.label,
    this.focusNode,
    this.errorText,
    this.autofocus = false,
    this.enabled = true,
    this.textInputAction,
    this.onChanged,
    this.onSubmitted,
    super.key,
  });

  final TextEditingController controller;
  final FocusNode? focusNode;
  final String label;
  final String? errorText;
  final bool autofocus;
  final bool enabled;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) => RcTextField(
    controller: controller,
    focusNode: focusNode,
    label: label,
    errorText: errorText,
    autofocus: autofocus,
    enabled: enabled,
    obscureText: true,
    autocorrect: false,
    enableSuggestions: false,
    autofillHints: const [],
    keyboardType: TextInputType.number,
    textInputAction: textInputAction,
    inputFormatters: [
      FilteringTextInputFormatter.digitsOnly,
      LengthLimitingTextInputFormatter(pinLength),
    ],
    onChanged: onChanged,
    onSubmitted: onSubmitted,
  );
}

/// Formularz nowego kodu: opcjonalnie obecny kod, nowy i powtórzony. [onSubmit] dostaje
/// obecny (albo null) i nowy kod; zwraca komunikat błędu albo null przy sukcesie.
class PinSetupForm extends StatefulWidget {
  const PinSetupForm({
    required this.onSubmit,
    required this.submitLabel,
    this.askCurrent = false,
    this.onCancel,
    super.key,
  });

  final Future<String?> Function(String? current, String pin) onSubmit;
  final String submitLabel;
  final bool askCurrent;

  /// Null: bez przycisku „Anuluj” (blokada wymagana przez serwer).
  final VoidCallback? onCancel;

  @override
  State<PinSetupForm> createState() => _PinSetupFormState();
}

class _PinSetupFormState extends State<PinSetupForm> {
  final _current = TextEditingController();
  final _pin = TextEditingController();
  final _repeat = TextEditingController();
  final _pinFocus = FocusNode();
  final _repeatFocus = FocusNode();
  String? _currentError;
  String? _pinError;
  String? _repeatError;
  bool _busy = false;

  @override
  void dispose() {
    _current.dispose();
    _pin.dispose();
    _repeat.dispose();
    _pinFocus.dispose();
    _repeatFocus.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final l10n = context.l10n;
    final current = widget.askCurrent ? _current.text : null;
    setState(() {
      _currentError = current != null && !isValidPin(current)
          ? l10n.appLockPinLength(pinLength)
          : null;
      _pinError = isValidPin(_pin.text)
          ? null
          : l10n.appLockPinLength(pinLength);
      _repeatError = _pinError == null && _repeat.text != _pin.text
          ? l10n.appLockPinMismatch
          : null;
    });
    if (_currentError != null || _pinError != null || _repeatError != null) {
      return;
    }
    setState(() => _busy = true);
    final error = await widget.onSubmit(current, _pin.text);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _currentError = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final m = RcMetrics.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      spacing: m.spacing(16),
      children: [
        if (widget.askCurrent)
          PinField(
            controller: _current,
            label: l10n.appLockCurrentPin,
            errorText: _currentError,
            autofocus: true,
            enabled: !_busy,
            textInputAction: TextInputAction.next,
            onSubmitted: (_) => _pinFocus.requestFocus(),
          ),
        PinField(
          controller: _pin,
          focusNode: _pinFocus,
          label: l10n.appLockNewPin(pinLength),
          errorText: _pinError,
          autofocus: !widget.askCurrent,
          enabled: !_busy,
          textInputAction: TextInputAction.next,
          onSubmitted: (_) => _repeatFocus.requestFocus(),
        ),
        PinField(
          controller: _repeat,
          focusNode: _repeatFocus,
          label: l10n.appLockRepeatPin,
          errorText: _repeatError,
          enabled: !_busy,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _submit(),
        ),
        Wrap(
          alignment: WrapAlignment.end,
          spacing: m.spacing(8),
          runSpacing: m.spacing(8),
          children: [
            if (widget.onCancel case final cancel?)
              RcButton(
                variant: RcButtonVariant.secondary,
                size: RcButtonSize.medium,
                onPressed: _busy ? null : cancel,
                child: Text(l10n.cancel),
              ),
            RcButton(
              size: RcButtonSize.medium,
              onPressed: _busy ? null : _submit,
              child: Text(widget.submitLabel),
            ),
          ],
        ),
      ],
    );
  }
}
