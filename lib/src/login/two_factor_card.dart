import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/login/entry_layout.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

/// Karta drugiego składnika logowania: jedno pole na kod albo hasło. Wspólna dla logowania
/// hasłem i logowania zewnętrznego, żeby oba wyglądały i działały tak samo.
///
/// Pole jest wyłączone w czasie żądania ([busy]) i traci fokus; po odpowiedzi ekran woła
/// [TwoFactorCardState.responded] (stan przez [GlobalKey]), bo zajętość potrafi zmienić się
/// dwa razy w jednej klatce. Esc działa jak „Wróć”.
class TwoFactorCard extends StatefulWidget {
  const TwoFactorCard({
    required this.method,
    required this.busy,
    required this.onSubmit,
    required this.onBack,
    this.codeSent = false,
    this.error,
    this.onResend,
    super.key,
  });

  final TwoFactorMethod? method;
  final bool busy;

  /// Serwer wysłał kod e-mailem.
  final bool codeSent;

  /// Komunikat błędu pod polem.
  final String? error;
  final ValueChanged<String> onSubmit;
  final VoidCallback onBack;

  /// Ponowne wysłanie kodu e-mailem; null chowa przycisk.
  final VoidCallback? onResend;

  @override
  State<TwoFactorCard> createState() => TwoFactorCardState();
}

/// Stan karty; [responded] woła ekran po każdej odpowiedzi serwera.
class TwoFactorCardState extends State<TwoFactorCard> {
  final _code = TextEditingController();
  final _codeFocus = FocusNode();

  /// Serwer odpowiedział, a krok kodu został: po złym kodzie pole jest czyszczone, a fokus
  /// wraca do pola (wyłączone w czasie żądania przyjmie go dopiero po przebudowie).
  void responded({required bool invalidCode}) {
    if (invalidCode) _code.clear();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _codeFocus.requestFocus();
    });
  }

  @override
  void dispose() {
    _code.dispose();
    _codeFocus.dispose();
    super.dispose();
  }

  void _submit() => widget.onSubmit(_code.text);

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final m = RcMetrics.of(context);
    final busy = widget.busy;
    final method = widget.method;
    final isPassword = method == TwoFactorMethod.password;
    final gap = SizedBox(height: m.spacing(16));
    final label = isPassword
        ? l10n.loginPasswordLabel
        : l10n.twoFactorCodeLabel;
    final field = isPassword
        ? RcPasswordField(
            controller: _code,
            focusNode: _codeFocus,
            label: label,
            isRequired: true,
            showLabel: l10n.loginShowPassword,
            hideLabel: l10n.loginHidePassword,
            autofocus: true,
            enabled: !busy,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _submit(),
          )
        : RcTextField(
            controller: _code,
            focusNode: _codeFocus,
            label: label,
            isRequired: true,
            autofocus: true,
            enabled: !busy,
            autocorrect: false,
            enableSuggestions: false,
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.done,
            autofillHints: const [AutofillHints.oneTimeCode],
            onSubmitted: (_) => _submit(),
          );
    final error = widget.error;
    return Actions(
      actions: {
        DismissIntent: CallbackAction<DismissIntent>(
          onInvoke: (_) => busy ? null : widget.onBack(),
        ),
      },
      child: RcCard(
        title: Text(l10n.twoFactorTitle),
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(switch (method) {
              TwoFactorMethod.email =>
                widget.codeSent ? l10n.twoFactorEmailSent : l10n.twoFactorEmail,
              TwoFactorMethod.password => l10n.twoFactorPassword,
              _ => l10n.twoFactorTotp,
            }),
            gap,
            field,
            if (error != null) ...[
              gap,
              EntryNotice(error, kind: EntryNoticeKind.error),
            ],
          ],
        ),
        footer: EntryButtons(
          children: [
            RcButton(
              onPressed: busy ? null : _submit,
              child: Text(busy ? l10n.twoFactorChecking : l10n.twoFactorVerify),
            ),
            if (method == TwoFactorMethod.email && widget.onResend != null)
              RcButton(
                variant: RcButtonVariant.secondary,
                onPressed: busy ? null : widget.onResend,
                child: Text(l10n.twoFactorResend),
              ),
            RcButton(
              variant: RcButtonVariant.secondary,
              onPressed: busy ? null : widget.onBack,
              child: Text(l10n.back),
            ),
          ],
        ),
      ),
    );
  }
}
