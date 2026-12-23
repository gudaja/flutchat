import 'dart:async';

import 'package:flutchat/src/app/routes.dart';
import 'package:flutchat/src/desktop/desktop_shell.dart';
import 'package:flutchat/src/notifications/app_notifications.dart';
import 'package:flutchat/src/notifications/notification_banners.dart';
import 'package:flutchat/src/notifications/notification_center.dart';
import 'package:flutchat/src/notifications/notification_models.dart';
import 'package:flutchat/src/notifications/sound_player.dart';
import 'package:flutchat/src/preferences/appearance_sync.dart';
import 'package:flutchat/src/profile/auto_away.dart';
import 'package:flutchat/src/profile/flutter_activity_source.dart';
import 'package:flutchat/src/room/panels/room_panels.dart';
import 'package:flutchat/src/rooms/room_list_top_bar.dart';
import 'package:flutchat/src/session/account.dart';
import 'package:flutchat/src/settings/settings_cubit.dart';
import 'package:flutchat/src/storage/settings_store.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

/// Usługi zalogowanego konta dostępne dla ekranów.
class AccountServicesScope extends InheritedWidget {
  const AccountServicesScope({
    required this.appearance,
    required this.notifications,
    required this.center,
    required super.child,
    super.key,
  });

  /// Motyw i rozmiar czcionki z synchronizacją na serwer.
  final AppearanceSync? appearance;

  /// Powiadomienia procesu (opcje urządzenia, zgoda, zasobnik); null w testach bez nich.
  final AppNotifications? notifications;
  final NotificationCenter? center;

  static AccountServicesScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AccountServicesScope>();

  @override
  bool updateShouldNotify(AccountServicesScope old) =>
      old.appearance != appearance ||
      old.notifications != notifications ||
      old.center != center;
}

/// Rozmowa widoczna przy adresie z parametrami [pathParameters]: pokój, otwarty wątek i czy widać oś
/// (wąskie okno: panel wątku ją zasłania).
@visibleForTesting
VisibleConversation? visibleConversation(
  Map<String, String> pathParameters, {
  required bool besideContent,
}) {
  final rid = pathParameters['rid'];
  if (rid == null) return null;
  final thread = pathParameters['panel'] == RoomPanelIds.thread
      ? pathParameters['param']
      : null;
  return VisibleConversation(
    rid,
    threadId: thread,
    timelineVisible: thread == null || besideContent,
  );
}

/// Adres celu powiadomienia: pokój, wątek, a dla wiadomości `?msg=`.
String notificationLocation(NotificationTarget target) {
  final thread = target.threadId;
  final path = thread == null
      ? Routes.room(target.rid)
      : Routes.roomPanel(target.rid, RoomPanelIds.thread, thread);
  final message = target.messageId;
  return message == null || thread != null
      ? path
      : Uri(
          path: path,
          queryParameters: {Routes.messageParam: message},
        ).toString();
}

/// Usługi konta przez cały czas zalogowania (nad nawigatorem): synchronizacja wyglądu,
/// automatyczny status „zaraz wracam”, powiadomienia z banerami, licznik i status w zasobniku.
class AccountServices extends StatefulWidget {
  const AccountServices({
    required this.account,
    required this.router,
    required this.settingsStore,
    required this.child,
    this.notifications,
    this.autoAway = true,
    this.popups,
    super.key,
  });

  final Account account;
  final GoRouter router;
  final SettingsStore settingsStore;
  final AppNotifications? notifications;

  /// Automatyczny status (wyłączany w testach widżetów).
  final bool autoAway;

  /// Liczba otwartych menu i okien: baner chowa się pod nimi.
  final ValueListenable<int>? popups;
  final Widget child;

  @override
  State<AccountServices> createState() => _AccountServicesState();
}

class _AccountServicesState extends State<AccountServices> {
  late final AppearanceSync _appearance;
  AutoAwayController? _autoAway;
  FlutterActivitySource? _activity;
  NotificationCenter? _center;
  StreamSubscription<NotificationTarget>? _openRequests;
  StreamSubscription<OwnStatus>? _status;
  StreamSubscription<ServerSettings>? _settings;

  Account get _account => widget.account;

  @override
  void initState() {
    super.initState();
    final account = _account;
    _appearance = AppearanceSync(
      preferences: account.preferences,
      settings: context.read<SettingsCubit>(),
      store: widget.settingsStore,
      accountKey: account.session.accountKey,
      reconnects: account.realtime.statusChanges
          .where((status) => status == RealtimeStatus.connected)
          .skip(1),
    );
    if (widget.autoAway) {
      final activity = _activity = FlutterActivitySource();
      _autoAway = AutoAwayController(
        realtime: account.realtime,
        source: activity,
        preferences: account.preferences.preferences,
        preferenceChanges: account.preferences.watchPreferences(),
        awayInBackground:
            !kIsWeb &&
            (defaultTargetPlatform == TargetPlatform.android ||
                defaultTargetPlatform == TargetPlatform.iOS),
      );
    }
    final notifications = widget.notifications;
    if (notifications != null) _startNotifications(notifications);
  }

  void _startNotifications(AppNotifications n) {
    final account = _account;
    final key = account.session.accountKey;
    final center = _center = NotificationCenter(
      hub: n.hub,
      accountKey: key,
      ownUserId: account.session.userId,
      ownUsername: account.session.me.username,
      events: account.realtime.events,
      rooms: account.data.rooms.watchRooms(),
      preferences: account.preferences.watchPreferences(),
      status: account.preferences.watchStatus(),
      sendReply: (rid, text, {threadId}) async {
        await account.data.messages.send(rid, text, threadId: threadId);
      },
      lookupMessage: account.api.message,
      options: n.settings.options,
      activity: n.activity,
      sound: createSoundPlayer(account.session.baseUrl),
      drawAttention: n.drawAttention,
      texts: n.texts.value,
    );
    void unread() => n.badges.set(key, center.unread.value);
    center.unread.addListener(unread);
    unread();
    _openRequests = center.openRequests.listen(
      (target) => widget.router.go(notificationLocation(target)),
    );
    widget.router.routerDelegate.addListener(_updateVisible);
    _status = account.preferences.watchStatus().listen(
      (status) => n.presence.value = status.presence,
      onError: (Object _) {},
    );
    n.onStatusSelected = (presence) =>
        unawaited(_setStatus(account.preferences, presence));
    _settings = account.data.watchSettings().listen(
      (settings) => n.statuses.value = presetPresences(settings),
      onError: (Object _) {},
    );
    n.texts.addListener(_updateTexts);
    unawaited(n.hub.askPermissionIfNeeded());
  }

  void _updateTexts() {
    final n = widget.notifications;
    if (n != null) _center?.texts = n.texts.value;
  }

  static Future<void> _setStatus(
    PreferencesRepository preferences,
    UserPresence presence,
  ) async {
    try {
      await preferences.setStatus(presence, text: '');
    } on RcException catch (error) {
      debugPrint('Status z zasobnika: ${error.runtimeType}');
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _updateVisible();
  }

  void _updateVisible() {
    final center = _center;
    if (center == null || !mounted) return;
    final params =
        widget.router.routerDelegate.currentConfiguration.pathParameters;
    center.setVisibleConversation(
      visibleConversation(
        params,
        besideContent: RcContextualBarLayout.besideContent(context),
      ),
    );
  }

  @override
  void dispose() {
    widget.router.routerDelegate.removeListener(_updateVisible);
    unawaited(_appearance.close());
    unawaited(_autoAway?.dispose());
    _activity?.dispose();
    unawaited(_openRequests?.cancel());
    unawaited(_status?.cancel());
    unawaited(_settings?.cancel());
    final n = widget.notifications;
    if (n != null) {
      n.texts.removeListener(_updateTexts);
      n.badges.remove(_account.session.accountKey);
      n.presence.value = null;
      n.statuses.value = trayStatuses;
      n.onStatusSelected = null;
    }
    unawaited(_center?.close(clearNotifications: true));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final center = _center;
    final scope = AccountServicesScope(
      appearance: _appearance,
      notifications: widget.notifications,
      center: center,
      child: widget.child,
    );
    if (center == null) return scope;
    final media = _account.media;
    return NotificationBanners(
      banners: center.banners,
      onOpen: center.openBanner,
      closeLabel: MaterialLocalizations.of(context).closeButtonLabel,
      popups: widget.popups,
      avatar: (username, size) => media.userAvatar(
        username,
        size: size,
        devicePixelRatio: MediaQuery.devicePixelRatioOf(context),
      ),
      child: scope,
    );
  }
}
