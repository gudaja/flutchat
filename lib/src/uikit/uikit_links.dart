import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/room/content/content_env.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';
import 'package:url_launcher/url_launcher.dart';

/// Otwiera adres od aplikacji (przycisk okna, panelu albo banera, rozmowa wideo) w
/// przeglądarce systemu. Tylko http i https z hostem; gdy widoczny tekst udaje inny adres,
/// najpierw pyta i pokazuje prawdziwy host, jak link w wiadomości.
Future<void> openAppLink(
  BuildContext context,
  String url, {
  String? label,
}) async {
  final uri = uiKitSafeUrl(url);
  if (uri == null) return;
  if (misleadingLinkHost(url, label) case final host?) {
    final l10n = context.l10n;
    final open = await showRcModal<bool>(
      context: context,
      builder: (context) => RcModal(
        title: l10n.contentLinkCheckTitle,
        actions: [
          RcButton(
            variant: RcButtonVariant.secondary,
            autofocus: true,
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.cancel),
          ),
          RcButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.contentLinkCheckOpen),
          ),
        ],
        child: Text(l10n.contentLinkCheckBody(host)),
      ),
    );
    if (open != true) return;
  }
  await launchUrl(uri, mode: LaunchMode.externalApplication);
}
