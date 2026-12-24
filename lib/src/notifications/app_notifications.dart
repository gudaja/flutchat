import 'dart:async';

import 'package:flutchat/l10n/generated/app_localizations.g.dart';
import 'package:flutchat/src/desktop/desktop_settings.dart';
import 'package:flutchat/src/desktop/desktop_shell.dart';
import 'package:flutchat/src/notifications/app_activity.dart';
import 'package:flutchat/src/notifications/missed_messages.dart';
import 'package:flutchat/src/notifications/notification_hub.dart';
import 'package:flutchat/src/notifications/notification_models.dart';
import 'package:flutchat/src/notifications/notification_platform.dart';
import 'package:flutchat/src/notifications/notification_texts.dart';
import 'package:flutchat/src/notifications/unread_badge.dart';
import 'package:flutter/foundation.dart';
import 'package:rc_core/rc_core.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Powiadomienia, licznik i okno wspólne dla całego procesu; konto podłącza się do nich
/// własnym `NotificationCenter` (`AccountServices`).
class AppNotifications {
  AppNotifications({
    required NotificationPlatform platform,
    required SharedPreferences prefs,
    NotificationTexts? texts,
    ValueListenable<AppActivity>? activity,
  }) : _prefs = prefs,
       texts = ValueNotifier(texts ?? NotificationTexts.polish),
       settings = LocalNotificationSettings(prefs),
       activity = activity ?? AppActivityMonitor() {
    hub = NotificationHub(
      platform,
      texts: this.texts.value,
      onActivate: () => shell?.showWindow(),
    );
  }

  late final NotificationHub hub;
  final SharedPreferences _prefs;

  /// Do kiedy konto [accountKey] dostało powiadomienia o wiadomościach z przerwy
  /// w połączeniu.
  MissedMessagesMark missedMark(String accountKey) =>
      PrefsMissedMessagesMark(_prefs, accountKey);

  /// Opcje tego urządzenia: powiadomienia systemowe, treść, dźwięk, zasobnik.
  final LocalNotificationSettings settings;

  /// Suma nieprzeczytanych wszystkich kont (ikona, zasobnik, tytuł).
  final UnreadBadges badges = UnreadBadges();
  final ValueListenable<AppActivity> activity;

  /// Napisy w języku interfejsu.
  final ValueNotifier<NotificationTexts> texts;

  /// Okno i zasobnik na komputerze; null gdzie indziej albo przed startem.
  DesktopShell? shell;

  /// Status bieżącego konta dla menu zasobnika.
  final ValueNotifier<UserPresence?> presence = ValueNotifier(null);

  /// Statusy, które serwer bieżącego konta pozwala wybrać (`Accounts_AllowInvisibleStatusOption`).
  final ValueNotifier<List<UserPresence>> statuses = ValueNotifier(
    trayStatuses,
  );

  /// Zamknięcie kont przed końcem procesu (Zakończ w zasobniku); ustawia je aplikacja.
  Future<void> Function()? closeAccounts;

  /// Zmiana statusu z menu zasobnika; ustawia ją bieżące konto.
  void Function(UserPresence presence)? onStatusSelected;

  /// Czy blokada aplikacji (PRF-08) ukrywa teraz treść; ustawia ją `main`.
  bool Function()? contentHidden;

  /// Opcje dla powiadomień kont: [LocalNotificationSettings.options], ale z ukrytą treścią,
  /// gdy aplikacja jest zablokowana albo zablokuje się po powrocie ([contentHidden]).
  late final ValueListenable<NotificationOptions> options = _LockAwareOptions(
    settings.options,
    () => contentHidden?.call() ?? false,
  );

  AppLocalizations? _l10n;

  /// Napisy w języku [l10n]. Woła ją każda budowa aplikacji, więc zmiana (i przerysowanie
  /// zasobnika) jest tylko przy innym języku.
  void setLanguage(AppLocalizations l10n) {
    if (identical(l10n, _l10n)) return;
    _l10n = l10n;
    final value = notificationTexts(l10n);
    texts.value = value;
    hub.updateTexts(value);
    shell?.update(texts: value);
  }

  /// Zwrócenie uwagi (miganie okna, dok) przy wzmiance albo rozmowie bezpośredniej.
  void drawAttention() {
    final shell = this.shell;
    if (shell != null) unawaited(shell.drawAttention());
  }
}

/// Napisy powiadomień, zasobnika i menu w języku [l10n].
NotificationTexts notificationTexts(AppLocalizations l10n) => NotificationTexts(
  language: l10n.localeName,
  appName: l10n.appTitle,
  hiddenContent: l10n.notificationHiddenContent,
  reply: l10n.notificationReply,
  replyPlaceholder: l10n.notificationReplyPlaceholder,
  open: l10n.notificationOpen,
  channelName: l10n.notificationChannelName,
  channelDescription: l10n.notificationChannelDescription,
  trayShow: l10n.notificationTrayShow,
  trayHide: l10n.notificationTrayHide,
  trayQuit: l10n.notificationTrayQuit,
  trayStatus: l10n.notificationTrayStatus,
  statusOnline: l10n.roomsPresenceOnline,
  statusAway: l10n.roomsPresenceAway,
  statusBusy: l10n.roomsPresenceBusy,
  statusOffline: l10n.roomsPresenceOffline,
  trayUnread: l10n.notificationTrayUnread,
  invitation: (inviter) => inviter == null
      ? l10n.notificationInviteHidden
      : l10n.notificationInvite(inviter),
);

/// [NotificationOptions] z wymuszonym `hideContent`, sprawdzanym przy każdym odczycie.
class _LockAwareOptions implements ValueListenable<NotificationOptions> {
  _LockAwareOptions(this._base, this._hidden);

  final ValueListenable<NotificationOptions> _base;
  final bool Function() _hidden;

  @override
  NotificationOptions get value {
    final base = _base.value;
    return !base.hideContent && _hidden()
        ? base.copyWith(hideContent: true)
        : base;
  }

  @override
  void addListener(VoidCallback listener) => _base.addListener(listener);

  @override
  void removeListener(VoidCallback listener) => _base.removeListener(listener);
}
