import 'package:flutchat/src/app/l10n.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

/// Opis zasady hasła serwera.
String passwordRuleText(AppLocalizations l10n, PasswordRule rule) =>
    switch (rule.kind) {
      PasswordRuleKind.minLength => l10n.passwordRuleMinLength(rule.limit ?? 0),
      PasswordRuleKind.maxLength => l10n.passwordRuleMaxLength(rule.limit ?? 0),
      PasswordRuleKind.repeatingCharacters => l10n.passwordRuleRepeating(
        rule.limit ?? 0,
      ),
      PasswordRuleKind.lowercase => l10n.passwordRuleLowercase,
      PasswordRuleKind.uppercase => l10n.passwordRuleUppercase,
      PasswordRuleKind.number => l10n.passwordRuleNumber,
      PasswordRuleKind.specialCharacter => l10n.passwordRuleSpecial,
    };

/// Zasady hasła z serwera pod polem hasła, jak w oryginale (`PasswordVerifier`): przy każdej
/// znak spełnienia, a czytnik ekranu słyszy „spełnione” albo „niespełnione”.
class PasswordRulesList extends StatelessWidget {
  const PasswordRulesList({
    required this.rules,
    required this.unmet,
    super.key,
  });

  final List<PasswordRule> rules;
  final List<PasswordRule> unmet;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l10n.passwordRulesTitle,
          style: t.c1.copyWith(color: c.fontSecondaryInfo),
        ),
        for (final rule in rules)
          Builder(
            builder: (context) {
              final met = !unmet.contains(rule);
              final text = passwordRuleText(l10n, rule);
              return Semantics(
                label: met
                    ? l10n.passwordRuleMet(text)
                    : l10n.passwordRuleUnmet(text),
                excludeSemantics: true,
                child: Padding(
                  padding: EdgeInsets.only(top: m.spacing(4)),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        met ? RcIcons.check : RcIcons.cross,
                        size: m.iconSizeSmall,
                        color: met ? c.statusFontOnSuccess : c.fontDanger,
                      ),
                      SizedBox(width: m.spacing(4)),
                      Expanded(
                        child: Text(
                          text,
                          style: t.c1.copyWith(
                            color: met ? c.statusFontOnSuccess : c.fontDanger,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
      ],
    );
  }
}
