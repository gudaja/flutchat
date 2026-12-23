import 'package:flutchat/src/app/l10n.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

/// Adres, który przyjmie link (`isValidLink` oryginału: adres bezwzględny ze schematem).
bool isValidLinkUrl(String url) {
  final uri = Uri.tryParse(url.trim());
  return uri != null &&
      uri.hasScheme &&
      uri.toString().length > uri.scheme.length + 1;
}

/// Okno „Dodaj link” (`AddLinkComposerActionModal` oryginału): tekst (z zaznaczenia) i adres.
/// Wynik to `[tekst](adres)` do wstawienia w miejsce zaznaczenia; null po anulowaniu.
Future<String?> showAddLinkDialog(
  BuildContext context, {
  required String selectedText,
}) => showRcModal<String>(
  context: context,
  builder: (_) => AddLinkForm(selectedText: selectedText),
);

class AddLinkForm extends StatefulWidget {
  const AddLinkForm({required this.selectedText, super.key});

  final String selectedText;

  @override
  State<AddLinkForm> createState() => _AddLinkFormState();
}

class _AddLinkFormState extends State<AddLinkForm> {
  late final _text = TextEditingController(text: widget.selectedText);
  final _url = TextEditingController();

  /// Błąd adresu dopiero po pierwszej zmianie pola, jak walidacja `onChange` oryginału.
  bool _touched = false;

  @override
  void dispose() {
    _text.dispose();
    _url.dispose();
    super.dispose();
  }

  bool get _valid => isValidLinkUrl(_url.text);

  void _submit() {
    if (!_valid) {
      setState(() => _touched = true);
      return;
    }
    Navigator.of(context).pop('[${_text.text}](${_url.text.trim()})');
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final m = RcMetrics.of(context);
    final String? error;
    if (!_touched || _valid) {
      error = null;
    } else if (_url.text.trim().isEmpty) {
      error = l10n.composerLinkUrlRequired;
    } else {
      error = l10n.composerLinkUrlInvalid;
    }
    return RcModal(
      title: l10n.composerLinkTitle,
      closeLabel: l10n.close,
      actions: [
        RcButton(
          variant: RcButtonVariant.secondary,
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        RcButton(
          onPressed: _valid ? _submit : null,
          child: Text(l10n.composerLinkAdd),
        ),
      ],
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: m.spacing(16),
        children: [
          RcTextField(
            controller: _text,
            label: l10n.composerLinkText,
            autofocus: widget.selectedText.isEmpty,
            textInputAction: TextInputAction.next,
          ),
          RcTextField(
            controller: _url,
            label: l10n.composerLinkUrl,
            isRequired: true,
            autofocus: widget.selectedText.isNotEmpty,
            keyboardType: TextInputType.url,
            autocorrect: false,
            errorText: error,
            onChanged: (_) => setState(() => _touched = true),
            onSubmitted: (_) => _submit(),
          ),
        ],
      ),
    );
  }
}
