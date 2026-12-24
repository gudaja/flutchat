import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/preferences/preference_fields.dart';
import 'package:flutchat/src/server/tls/certificate_dialog.dart';
import 'package:flutchat/src/server/tls/certificate_platform.dart';
import 'package:flutchat/src/server/tls/certificate_prompt.dart';
import 'package:flutchat/src/server/tls/server_certificates_dialog.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

/// Sekcja preferencji (na urządzeniu, wspólna dla kont): zapisane zgody na certyfikaty
/// z usuwaniem i serwery z własnym urzędem albo certyfikatem klienta. W przeglądarce opis,
/// co zrobić. Bez [CertificateTrustScope] poza przeglądarką nic nie pokazuje.
class CertificatesSection extends StatelessWidget {
  const CertificatesSection({
    this.supported = certificateTrustSupported,
    this.usesProxy = connectionUsesProxy,
    super.key,
  });

  /// Czy aplikacja sama sprawdza certyfikaty (poza przeglądarką).
  final bool supported;

  /// Czy połączenia z parą host:port idą przez pośrednika sieciowego.
  final bool Function(String hostPort) usesProxy;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final t = RcTypography.of(context);
    final m = RcMetrics.of(context);
    final trust = CertificateTrustScope.maybeOf(context);
    Text note(String text) =>
        Text(text, style: t.p2.copyWith(color: c.fontSecondaryInfo));
    if (!supported) {
      return PreferenceSection(
        title: l10n.certSettingsTitle,
        children: [note(l10n.certSettingsWeb)],
      );
    }
    if (trust == null) return const SizedBox.shrink();
    final date = DateFormat.yMMMd(Localizations.localeOf(context).toString());
    final pins = trust.pins;
    final servers = trust.configuredServers;
    final declined = trust.declined;

    Widget entry({
      required String title,
      required List<Widget> lines,
      required Widget action,
    }) => Padding(
      padding: EdgeInsets.only(bottom: m.spacing(12)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: MergeSemantics(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: t.p2m.copyWith(color: c.fontDefault)),
                  ...lines,
                ],
              ),
            ),
          ),
          SizedBox(width: m.spacing(8)),
          action,
        ],
      ),
    );

    return PreferenceSection(
      title: l10n.certSettingsTitle,
      children: [
        if (pins.isEmpty && servers.isEmpty && declined.isEmpty)
          note(l10n.certSettingsEmpty),
        for (final rejection in declined)
          entry(
            title: rejection.details.hostPort,
            lines: [
              Text(
                l10n.certSettingsDeclined,
                style: t.c1.copyWith(color: c.fontDanger),
              ),
              Text(
                rejection.details.fingerprintLines,
                style: t.mono.copyWith(color: c.fontSecondaryInfo),
              ),
            ],
            action: _ReviewButton(
              label: l10n.certReviewLabel(rejection.details.hostPort),
              text: l10n.certReview,
              onPressed: () async {
                if (await askCertificateTrust(context, rejection)) {
                  await trust.trust(rejection.details);
                }
              },
            ),
          ),
        for (final pin in pins)
          entry(
            title: pin.hostPort,
            lines: [
              Text(
                l10n.certSettingsPinned(date.format(pin.notAfter.toLocal())),
                style: t.c1.copyWith(color: c.fontHint),
              ),
              Text(
                pin.fingerprintLines,
                style: t.mono.copyWith(color: c.fontSecondaryInfo),
              ),
            ],
            action: RcIconButton(
              icon: RcIcons.trash,
              semanticLabel: l10n.certRemovePin(pin.hostPort),
              onPressed: () => trust.forget(pin.hostPort),
            ),
          ),
        for (final hostPort in servers)
          entry(
            title: hostPort,
            lines: [
              Text(
                [
                  ?trust.authorityFor(hostPort)?.name,
                  ?trust.clientFor(hostPort)?.name,
                ].join(', '),
                style: t.c1.copyWith(color: c.fontHint),
              ),
              Text(
                l10n.certSettingsFiles,
                style: t.c1.copyWith(color: c.fontHint),
              ),
              if (usesProxy(hostPort))
                Text(
                  l10n.certProxyShort,
                  style: t.c1.copyWith(color: c.fontDanger),
                ),
            ],
            action: RcIconButton(
              icon: RcIcons.edit,
              semanticLabel: l10n.certEdit(hostPort),
              onPressed: () => showServerCertificatesDialog(
                context,
                trust: trust,
                hostPort: hostPort,
                usesProxy: usesProxy,
              ),
            ),
          ),
      ],
    );
  }
}

/// Przycisk tekstowy z pełną etykietą dla czytnika (adres serwera w nazwie przycisku).
class _ReviewButton extends StatelessWidget {
  const _ReviewButton({
    required this.label,
    required this.text,
    required this.onPressed,
  });

  final String label;
  final String text;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Semantics(
    label: label,
    button: true,
    onTap: onPressed,
    excludeSemantics: true,
    child: RcButton(
      variant: RcButtonVariant.secondary,
      size: RcButtonSize.small,
      onPressed: onPressed,
      child: Text(text),
    ),
  );
}
