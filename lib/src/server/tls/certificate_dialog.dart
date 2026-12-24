import 'dart:async';

import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/server/tls/certificate_trust.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

/// Okna otwarte teraz, po parze host:port i odcisku: to samo pytanie z dwóch miejsc (ekran
/// serwera i pytanie dla zalogowanego konta) pokazuje jedno okno.
final _open = <String, Future<bool>>{};

/// Okno zgody na certyfikat, który nie przeszedł sprawdzenia: adres, dla kogo i przez kogo
/// wystawiony, ważność i odcisk SHA-256. Domyślny (z fokusem) jest przycisk „Anuluj”;
/// Escape i zamknięcie okna też odmawiają. Zwraca, czy użytkownik zaufał certyfikatowi
/// (zgodę zapisuje wołający).
Future<bool> askCertificateTrust(
  BuildContext context,
  CertificateRejection rejection,
) {
  final key = '${rejection.details.hostPort}|${rejection.details.sha256}';
  return _open[key] ??= () async {
    try {
      final trusted = await showRcModal<bool>(
        context: context,
        builder: (context) => CertificateDialog(rejection: rejection),
      );
      return trusted ?? false;
    } finally {
      unawaited(_open.remove(key));
    }
  }();
}

class CertificateDialog extends StatelessWidget {
  const CertificateDialog({required this.rejection, super.key});

  final CertificateRejection rejection;

  /// Najdłuższy pokazywany podmiot i wystawca.
  static const _nameLength = 256;

  /// Podmiot i wystawcę wpisuje właściciel certyfikatu, czyli także napastnik: ciągi
  /// odstępów udawałyby osobne wiersze okna, a bardzo długa nazwa spychałaby odcisk
  /// pod przyciski. Znaki sterujące i spoza ASCII przychodzą już jako `\xHH`.
  static String _name(String value) {
    final text = value.replaceAll(RegExp(r'\s+'), ' ');
    return text.length <= _nameLength
        ? text
        : '${text.substring(0, _nameLength)}…';
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final t = RcTypography.of(context);
    final m = RcMetrics.of(context);
    final details = rejection.details;
    final previous = rejection.previous;
    final changed = rejection.changed;
    final expired = rejection.expired;
    final date = DateFormat.yMMMd(Localizations.localeOf(context).toString());
    final gap = SizedBox(height: m.spacing(12));

    Widget row(String label, String value, {bool mono = false}) => Padding(
      padding: EdgeInsets.only(top: m.spacing(8)),
      child: MergeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: t.c2.copyWith(color: c.fontHint)),
            SelectableText(
              value,
              style: (mono ? t.mono : t.p2).copyWith(color: c.fontDefault),
            ),
          ],
        ),
      ),
    );

    return RcModal(
      title: changed
          ? l10n.certChangedTitle
          : expired
          ? l10n.certExpiredTitle
          : l10n.certTitle,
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
          variant: RcButtonVariant.danger,
          size: RcButtonSize.medium,
          onPressed: () => Navigator.pop(context, true),
          child: Text(l10n.certTrust),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            changed
                ? l10n.certChangedIntro(details.host)
                : expired && previous != null
                ? l10n.certExpiredIntro(
                    details.host,
                    date.format(previous.savedAt.toLocal()),
                    date.format(details.notAfter.toLocal()),
                  )
                : l10n.certIntro(details.host),
            style: t.p2.copyWith(
              color: changed || expired ? c.fontDanger : c.fontDefault,
            ),
          ),
          gap,
          row(l10n.certAddress, details.hostPort),
          row(l10n.certSubject, _name(details.subject)),
          row(l10n.certIssuer, _name(details.issuer)),
          row(
            l10n.certValidity,
            l10n.certValidityRange(
              date.format(details.notBefore.toLocal()),
              date.format(details.notAfter.toLocal()),
            ),
          ),
          if (!details.validAt(DateTime.now()))
            Padding(
              padding: EdgeInsets.only(top: m.spacing(4)),
              child: Text(
                l10n.certNotValidNow,
                style: t.c1.copyWith(color: c.fontDanger),
              ),
            ),
          row(l10n.certFingerprint, details.fingerprintLines, mono: true),
          if (changed && previous != null)
            row(
              l10n.certPreviousFingerprint,
              previous.fingerprintLines,
              mono: true,
            ),
        ],
      ),
    );
  }
}
