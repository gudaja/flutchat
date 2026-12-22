import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/src/components/rc_text_field.dart';
import 'package:rc_ui/src/theme/generated/rc_icons.g.dart';

/// Ikony pola szukania w jednym miejscu (później font ikon).
abstract final class _Icons {
  static const search = RcIcons.magnifier;
  static const clear = RcIcons.cross;
}

/// Pole szukania: lupa, a przy wpisanym tekście przycisk czyszczenia.
///
/// Esc czyści niepuste pole; przy pustym polu Esc idzie wyżej (np. zamyka
/// okno). Rozmiar [RcTextFieldSize.small] to pole z paska nawigacji.
class RcSearchField extends StatefulWidget {
  const RcSearchField({
    required this.clearLabel,
    this.controller,
    this.focusNode,
    this.label,
    this.placeholder,
    this.size = RcTextFieldSize.regular,
    this.enabled = true,
    this.autofocus = false,
    this.onChanged,
    this.onSubmitted,
    super.key,
  });

  /// Etykieta dostępności przycisku czyszczenia.
  final String clearLabel;
  final TextEditingController? controller;
  final FocusNode? focusNode;

  /// Etykieta dostępności pola (bez widocznej etykiety nad polem).
  final String? label;
  final String? placeholder;
  final RcTextFieldSize size;
  final bool enabled;
  final bool autofocus;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  @override
  State<RcSearchField> createState() => _RcSearchFieldState();
}

class _RcSearchFieldState extends State<RcSearchField> {
  TextEditingController? _ownController;

  TextEditingController get _controller =>
      widget.controller ?? (_ownController ??= TextEditingController());

  late final _clearAction = _ClearAction(this);

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onText);
  }

  @override
  void didUpdateWidget(RcSearchField oldWidget) {
    super.didUpdateWidget(oldWidget);
    final old = oldWidget.controller ?? _ownController;
    if (old != _controller) {
      old?.removeListener(_onText);
      _controller.addListener(_onText);
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_onText);
    _ownController?.dispose();
    super.dispose();
  }

  void _onText() => setState(() {});

  void _clear() {
    _controller.clear();
    widget.onChanged?.call('');
  }

  @override
  Widget build(BuildContext context) {
    final empty = _controller.text.isEmpty;
    return Actions(
      actions: {DismissIntent: _clearAction},
      child: RcTextField(
        semanticLabel: widget.label,
        controller: _controller,
        focusNode: widget.focusNode,
        placeholder: widget.placeholder,
        size: widget.size,
        enabled: widget.enabled,
        autofocus: widget.autofocus,
        keyboardType: TextInputType.text,
        textInputAction: TextInputAction.search,
        onChanged: widget.onChanged,
        onSubmitted: widget.onSubmitted,
        trailing: empty || !widget.enabled
            ? const Icon(_Icons.search)
            : RcFieldButton(
                icon: _Icons.clear,
                semanticLabel: widget.clearLabel,
                onPressed: _clear,
              ),
      ),
    );
  }
}

/// Esc czyści niepuste pole, a przy pustym przekazuje zamiar wyżej (np. do
/// okna, które się zamknie). Wyłączona akcja nie wystarczy: Actions szuka
/// tylko najbliższej akcji danego typu, nawet nieaktywnej.
class _ClearAction extends DismissAction {
  _ClearAction(this._state);

  final _RcSearchFieldState _state;

  @override
  Object? invoke(DismissIntent intent) {
    if (_state.widget.enabled && _state._controller.text.isNotEmpty) {
      _state._clear();
      return null;
    }
    return Actions.maybeInvoke(_state.context, intent);
  }
}
