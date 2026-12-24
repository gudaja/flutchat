import 'dart:async';

import 'package:flutchat/l10n/generated/app_localizations.g.dart';
import 'package:flutchat/src/app/app.dart';
import 'package:flutchat/src/app/licenses.dart';
import 'package:flutchat/src/app_lock/app_lock_controller.dart';
import 'package:flutchat/src/app_lock/app_lock_store.dart';
import 'package:flutchat/src/app_lock/biometric_auth.dart';
import 'package:flutchat/src/app_lock/held_links.dart';
import 'package:flutchat/src/desktop/autostart.dart';
import 'package:flutchat/src/desktop/desktop_integration.dart';
import 'package:flutchat/src/desktop/desktop_settings.dart';
import 'package:flutchat/src/desktop/tray_icon_painter.dart';
import 'package:flutchat/src/desktop/window_placement.dart';
import 'package:flutchat/src/e2ee/screens/e2ee_media.dart';
import 'package:flutchat/src/links/link_hub.dart';
import 'package:flutchat/src/links/link_source.dart';
import 'package:flutchat/src/media/capture_recovery.dart';
import 'package:flutchat/src/media/device_camera_picker.dart';
import 'package:flutchat/src/media/temp_files.dart';
import 'package:flutchat/src/notifications/app_badge.dart';
import 'package:flutchat/src/notifications/app_notifications.dart';
import 'package:flutchat/src/notifications/notification_platform.dart';
import 'package:flutchat/src/notifications/notification_platforms.dart';
import 'package:flutchat/src/room/content/media_player.dart';
import 'package:flutchat/src/server/tls/certificate_platform.dart';
import 'package:flutchat/src/server/tls/certificate_trust.dart';
import 'package:flutchat/src/server/tls/certificate_trust_storage.dart';
import 'package:flutchat/src/session/account_database_files.dart';
import 'package:flutchat/src/session/database_encryption.dart';
import 'package:flutchat/src/session/open_account.dart';
import 'package:flutchat/src/share_in/share_files.dart';
import 'package:flutchat/src/share_in/share_in_source.dart';
import 'package:flutchat/src/share_in/share_inbox.dart';
import 'package:flutchat/src/storage/database_key_store.dart';
import 'package:flutchat/src/storage/secure_session_store.dart';
import 'package:flutchat/src/storage/settings_store.dart';
import 'package:flutchat/src/voice/voice_files.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_rest/rc_rest.dart';
import 'package:rc_ui/rc_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> main(List<String> args) async {
  // Adresy bez `#`, jak w kliencie web: `/channel/<nazwa>` prowadzi do pokoju.
  usePathUrlStrategy();
  WidgetsFlutterBinding.ensureInitialized();
  registerAssetLicenses();
  initMediaPlayback();
  // Odszyfrowane pliki odtwarzacza zostawione przez zamknięcie albo awarię.
  unawaited(sweepDecryptedMedia());
  // Katalogi nagrań głosowych po awarii; trwające nagrania innej kopii są zablokowane.
  unawaited(sweepVoiceTemp());
  // Zdjęcia z aparatu sprzed tygodnia i pliki otwarte w innej aplikacji (MED-06, MED-10).
  unawaited(sweepCapturedFiles());
  unawaited(sweepOpenedFiles());
  // Blokada kodem PIN (PRF-08): do wczytania zapisu treść jest zakryta. Odcisk palca
  // albo twarz jako druga droga, gdy platforma je ma.
  final appLock = AppLockController(
    store: SecureAppLockStore(),
    biometrics: platformBiometrics(),
  );
  unawaited(appLock.load());
  // Linki systemowe jak najwcześniej, żeby nie zgubić linku z zimnego startu; czekają
  // na odblokowanie.
  final links = LinkHub(
    source: kIsWeb ? null : HeldLinkSource(AppLinksSource(), appLock),
  );
  // Udostępnianie z innych aplikacji (SYS-05, Android): paczki też czekają na odblokowanie.
  final shareInbox = !kIsWeb && defaultTargetPlatform == TargetPlatform.android
      ? ShareInbox(
          source: ChannelShareInSource(),
          lock: appLock,
          files: createShareFiles(),
        )
      : null;
  // Ustawienia przed pierwszą klatką, żeby nie mignął zły motyw ani język.
  final prefs = await SharedPreferences.getInstance();
  final settingsStore = SettingsStore(prefs);
  // Zdjęcie z aparatu, gdy Android zamknął aplikację w czasie jego pracy (MED-10).
  if (platformCamera.supported) {
    final recovery = CaptureRecovery.shared = CaptureRecovery(
      prefs: prefs,
      camera: platformCamera,
    );
    unawaited(recovery.recover());
  }
  // Zgody na certyfikaty serwerów przed pierwszym połączeniem (KS-13).
  final certificateTrust = certificateTrustSupported
      ? CertificateTrust(storage: DeviceCertificateTrustStorage(prefs))
      : null;
  if (certificateTrust != null) installCertificateTrust(certificateTrust);
  final serverApi = DioServerApi();
  // Szyfrowanie baz kont (F-09), wybór dla całego urządzenia; w przeglądarce go nie ma.
  final databaseEncryption = kIsWeb
      ? null
      : DatabaseEncryption(
          keys: SecureDatabaseKeyStore(),
          preference: SharedDatabaseEncryptionPreference(prefs),
        );
  final language = settingsStore.read().languageCode;
  final l10n = lookupAppLocalizations(
    language != null
        ? Locale(language)
        : basicLocaleListResolution(
            WidgetsBinding.instance.platformDispatcher.locales,
            AppLocalizations.supportedLocales,
          ),
  );
  final notifications = AppNotifications(
    platform: createNotificationPlatform(),
    prefs: prefs,
    texts: notificationTexts(l10n),
  );
  notifications.contentHidden = () => appLock.hidesContent;
  unawaited(notifications.hub.initialize());
  bindBadge(notifications.badges, createBadgePresenter(title: l10n.appTitle));
  runApp(
    FlutchatApp(
      links: links,
      shareInbox: shareInbox,
      dependencies: AppDependencies(
        serverApi: serverApi,
        sessionStore: SecureSessionStore(),
        settingsStore: settingsStore,
        notifications: notifications,
        certificateTrust: certificateTrust,
        appLock: appLock,
        databaseEncryption: databaseEncryption,
        accountFactory: (session, {required onTokenRejected}) => openAccount(
          session,
          serverApi: serverApi,
          onTokenRejected: onTokenRejected,
          encryption: databaseEncryption,
        ),
        // Bazy wylogowanych kont, których nie udało się usunąć (Windows: otwarte pliki).
        onSessionsRead: finishAccountDeletions,
      ),
    ),
  );
  // Okno i zasobnik po pierwszej klatce: okno już istnieje, a ikona bierze kolory motywu.
  WidgetsBinding.instance.addPostFrameCallback((_) async {
    final colors = RcThemes.light().colors;
    notifications.shell = await startDesktopShell(
      prefs: prefs,
      settings: notifications.settings,
      unread: notifications.badges,
      texts: notifications.texts.value,
      presence: notifications.presence,
      statuses: notifications.statuses,
      onStatusSelected: (presence) =>
          notifications.onStatusSelected?.call(presence),
      // „Zakończ” z zasobnika i zamknięcie okna bez zasobnika: konta zamykają bazę
      // i połączenie, zanim proces się skończy.
      onQuit: () async => notifications.closeAccounts?.call(),
      minimumSize: minimumWindowSize,
      // Start z systemem z „tylko ikona w zasobniku” (SYS-10).
      startHidden: args.contains(startInTrayArgument),
      onTrayNotice: () {
        final texts = lookupAppLocalizations(
          Locale(settingsStore.read().languageCode ?? l10n.localeName),
        );
        unawaited(
          notifications.hub.show(
            SystemNotification(
              id: trayNoticeId,
              title: texts.trayNoticeTitle,
              body: texts.trayNoticeBody,
              // Bez celu: kliknięcie niczego nie otwiera.
              payload: '',
            ),
          ),
        );
      },
      style: TrayIconStyle(
        foreground: colors.strokeHighlight,
        badgeBackground: colors.badgeLevel4,
        badgeForeground: colors.fontWhite,
        label: RcTypography.standard().c2,
      ),
    );
  });
}
