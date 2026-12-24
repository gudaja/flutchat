import 'dart:async';

import 'package:flutchat/src/app/account_services.dart';
import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/desktop/autostart.dart';
import 'package:flutchat/src/desktop/desktop_settings.dart';
import 'package:flutchat/src/preferences/preference_fields.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

/// Sekcja „Okno i uruchamianie” (SYS-10) na Linuksie, Windows i macOS: zamykanie do
/// zasobnika, uruchamianie razem z systemem i start z samą ikoną w zasobniku. Bez okna
/// i zasobnika (telefon, przeglądarka, testy) jej nie ma.
class DesktopStartupSection extends StatelessWidget {
  const DesktopStartupSection({super.key});

  @override
  Widget build(BuildContext context) {
    final notifications = AccountServicesScope.maybeOf(context)?.notifications;
    final shell = notifications?.shell;
    if (notifications == null || shell == null) return const SizedBox.shrink();
    return DesktopStartupPanel(
      settings: notifications.settings,
      hasTray: shell.hasTray,
      startup: shell.startup,
    );
  }
}

/// Treść [DesktopStartupSection] z podanymi ustawieniami (testy).
class DesktopStartupPanel extends StatelessWidget {
  const DesktopStartupPanel({
    required this.settings,
    required this.hasTray,
    this.startup,
    this.platform,
    super.key,
  });

  final LocalNotificationSettings settings;

  /// Ikona w zasobniku działa (bez niej nie ma czego chować).
  final bool hasTray;
  final DesktopStartup? startup;
  final TargetPlatform? platform;

  @override
  Widget build(BuildContext context) {
    final startup = this.startup;
    if (!hasTray && !(startup?.supported ?? false)) {
      return const SizedBox.shrink();
    }
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final t = RcTypography.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([settings.closeToTray, ?startup]),
      builder: (context, _) => PreferenceSection(
        title: l10n.preferencesStartupSection,
        children: [
          if (hasTray)
            PreferenceToggle(
              label: l10n.preferencesCloseToTray,
              description: l10n.preferencesCloseToTrayHint,
              value: settings.closeToTray.value,
              onChanged: settings.setCloseToTray,
            ),
          if (startup != null && startup.supported) ...[
            PreferenceToggle(
              label: l10n.preferencesLaunchAtStartup,
              value: startup.enabled,
              onChanged: (on) => unawaited(startup.setEnabled(enabled: on)),
            ),
            if (startup.failed)
              Semantics(
                container: true,
                liveRegion: true,
                child: Text(
                  (platform ?? defaultTargetPlatform) == TargetPlatform.macOS
                      ? l10n.preferencesLaunchAtStartupApproval
                      : l10n.preferencesLaunchAtStartupFailed,
                  style: t.p2.copyWith(color: c.fontDanger),
                ),
              ),
            if (hasTray && startup.supportsStartArguments && startup.enabled)
              PreferenceToggle(
                label: l10n.preferencesStartInTray,
                value: startup.startInTray,
                onChanged: (on) =>
                    unawaited(startup.setStartInTray(enabled: on)),
              ),
          ],
        ],
      ),
    );
  }
}
