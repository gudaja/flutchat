import 'dart:async';

import 'package:flutchat/src/server/tls/certificate_dialog.dart';
import 'package:flutchat/src/server/tls/certificate_trust.dart';
import 'package:material_ui/material_ui.dart';

/// [CertificateTrust] dla ekranów (ustawienia, ekran serwera); null: bez zaufania do
/// certyfikatów (testy, przeglądarka bez niego).
class CertificateTrustScope extends InheritedNotifier<CertificateTrust> {
  const CertificateTrustScope({
    required CertificateTrust super.notifier,
    required super.child,
    super.key,
  });

  static CertificateTrust? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<CertificateTrustScope>()
      ?.notifier;
}

/// Pyta o zgodę, gdy certyfikat odrzucił serwer zalogowanego konta ([knownServers]) albo
/// adres z wcześniejszą zgodą (certyfikat się zmienił). Inne adresy (CDN, cel
/// przekierowania, obce obrazy, także inny port hosta konta) nie dostają okna. Jedno okno
/// naraz; odmowa obowiązuje dla całej pary host:port do końca działania programu, także dla
/// kolejnego innego certyfikatu ([CertificateTrust.decline]). Zdanie można zmienić na ekranie
/// serwera albo w ustawieniach.
class CertificatePrompt extends StatefulWidget {
  const CertificatePrompt({
    required this.trust,
    required this.knownServers,
    required this.dialogContext,
    required this.child,
    super.key,
  });

  final CertificateTrust trust;

  /// Pary host:port ([hostPortOf]) serwerów zalogowanych kont.
  final Set<String> Function() knownServers;

  /// Kontekst pod nawigatorem, w którym da się otworzyć okno.
  final BuildContext? Function() dialogContext;
  final Widget child;

  @override
  State<CertificatePrompt> createState() => _CertificatePromptState();
}

class _CertificatePromptState extends State<CertificatePrompt> {
  late StreamSubscription<CertificateRejection> _subscription;
  bool _asking = false;

  @override
  void initState() {
    super.initState();
    _subscription = widget.trust.rejections.listen(_onRejection);
  }

  @override
  void didUpdateWidget(CertificatePrompt oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.trust != widget.trust) {
      unawaited(_subscription.cancel());
      _subscription = widget.trust.rejections.listen(_onRejection);
    }
  }

  @override
  void dispose() {
    unawaited(_subscription.cancel());
    super.dispose();
  }

  Future<void> _onRejection(CertificateRejection rejection) async {
    final details = rejection.details;
    final trust = widget.trust;
    if (_asking || trust.isDeclined(details.hostPort)) return;
    final known =
        rejection.previous != null ||
        widget.knownServers().contains(details.hostPort);
    if (!known) return;
    final context = widget.dialogContext();
    if (context == null || !context.mounted) return;
    _asking = true;
    try {
      if (await askCertificateTrust(context, rejection)) {
        await trust.trust(details);
      } else {
        trust.decline(details.hostPort);
      }
    } finally {
      _asking = false;
    }
  }

  @override
  Widget build(BuildContext context) =>
      CertificateTrustScope(notifier: widget.trust, child: widget.child);
}
