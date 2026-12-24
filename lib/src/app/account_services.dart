import 'dart:async';

import 'package:flutchat/src/app/routes.dart';
import 'package:flutchat/src/desktop/desktop_shell.dart';
import 'package:flutchat/src/notifications/app_notifications.dart';
import 'package:flutchat/src/notifications/notification_banners.dart';
import 'package:flutchat/src/notifications/notification_center.dart';
import 'package:flutchat/src/notifications/notification_models.dart';
import 'package:flutchat/src/notifications/sound_player.dart';
import 'package:flutchat/src/notifications/unread_badge.dart';
import 'package:flutchat/src/preferences/appearance_sync.dart';
import 'package:flutchat/src/profile/auto_away.dart';
import 'package:flutchat/src/profile/flutter_activity_source.dart';
import 'package:flutchat/src/room/panels/room_panels.dart';
import 'package:flutchat/src/rooms/room_list_top_bar.dart';
import 'package:flutchat/src/session/account.dart';
import 'package:flutchat/src/session/session_cubit.dart';
import 'package:flutchat/src/settings/settings_cubit.dart';
import 'package:flutchat/src/storage/settings_store.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

/// Usługi aktywnego konta dostępne dla ekranów.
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

/// Konto na pasku serwerów: nazwa i logo serwera, nieprzeczytane, połączenie.
@immutable
final class AccountSummary {
  const AccountSummary({
    required this.name,
    this.logo,
    this.unread = UnreadSummary.none,
    this.offline = false,
  });

  /// `Site_Name` serwera; do czasu ustawień host serwera.
  final String name;

  /// Ścieżka logo serwera (`Assets_favicon_192`) do wczytania przez pliki konta.
  final String? logo;
  final UnreadSummary unread;

  /// Brak połączenia na żywo (czekanie na kolejną próbę).
  final bool offline;

  AccountSummary copyWith({
    String? name,
    String? Function()? logo,
    UnreadSummary? unread,
    bool? offline,
  }) => AccountSummary(
    name: name ?? this.name,
    logo: logo == null ? this.logo : logo(),
    unread: unread ?? this.unread,
    offline: offline ?? this.offline,
  );

  @override
  bool operator ==(Object other) =>
      other is AccountSummary &&
      other.name == name &&
      other.logo == logo &&
      other.unread == unread &&
      other.offline == offline;

  @override
  int get hashCode => Object.hash(name, logo, unread, offline);
}

/// Podsumowania wszystkich otwartych kont (klucz konta) dla paska serwerów.
class AccountsOverview extends ChangeNotifier {
  Map<String, AccountSummary> _value = const {};

  Map<String, AccountSummary> get value => _value;

  AccountSummary? operator [](String accountKey) => _value[accountKey];

  /// Ostatnie nazwy serwerów, także kont już zamkniętych (wygasła sesja).
  final _names = <String, String>{};

  /// Nazwa serwera konta także bez podsumowania (zamknięte po wygaśnięciu sesji): ostatnia
  /// znana, nazwa innego konta tego samego serwera albo host.
  String nameOf(AccountEntry entry, Iterable<AccountEntry> accounts) =>
      _value[entry.key]?.name ??
      _names[entry.key] ??
      accounts
          .where((other) => other.session.baseUrl == entry.session.baseUrl)
          .map((other) => _value[other.key]?.name)
          .nonNulls
          .firstOrNull ??
      entry.session.baseUrl.host;

  void _set(String accountKey, AccountSummary summary) {
    _names[accountKey] = summary.name;
    if (_value[accountKey] == summary) return;
    _value = {..._value, accountKey: summary};
    notifyListeners();
  }

  void _remove(String accountKey) {
    if (!_value.containsKey(accountKey)) return;
    _value = {..._value}..remove(accountKey);
    notifyListeners();
  }
}

/// [AccountsOverview] dla ekranów (pasek serwerów w `RoomsShell`).
class AccountsOverviewScope extends InheritedNotifier<AccountsOverview> {
  const AccountsOverviewScope({
    required AccountsOverview overview,
    required super.child,
    super.key,
  }) : super(notifier: overview);

  static AccountsOverview? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<AccountsOverviewScope>()
      ?.notifier;
}

/// Nazwa serwera z ustawień: `Site_Name`, a bez niego host adresu.
String serverDisplayName(ServerSettings settings, Uri baseUrl) {
  final name = settings.text('Site_Name').trim();
  return name.isEmpty ? baseUrl.host : name;
}

/// Nazwa serwera w powiadomieniu konta [key] przy kilku kontach.
///
/// Wiele serwerów ma domyślną nazwę „Rocket.Chat”; przy powtórzonej nazwie dochodzi adres,
/// a przy kilku kontach na tym samym serwerze także nazwa użytkownika.
@visibleForTesting
String? notificationServerLabel(
  String key,
  List<({String key, String name, Uri baseUrl, String username})> accounts,
) {
  final own = accounts.where((a) => a.key == key).firstOrNull;
  if (own == null) return null;
  final same = accounts.where((a) => a.key != key && a.name == own.name);
  if (same.isEmpty) return own.name;
  final url = own.baseUrl;
  final address = url.hasPort ? '${url.host}:${url.port}' : url.host;
  return same.any((a) => a.baseUrl == url)
      ? '${own.name} (${own.username}@$address)'
      : '${own.name} ($address)';
}

/// Ścieżka logo serwera z ustawienia zasobu `Assets_favicon_192`.
///
/// Tylko własne logo serwera: domyślne (`defaultUrl`) jest takie samo na każdym serwerze
/// Rocket.Chat, więc pasek pokazuje wtedy litery, po których serwery da się odróżnić.
String? serverLogoPath(ServerSettings settings) =>
    switch (settings.values['Assets_favicon_192']) {
      {'url': final String url} when url.isNotEmpty => url,
      _ => null,
    };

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

/// Usługi wszystkich otwartych kont (nad nawigatorem): powiadomienia z banerami, licznik,
/// automatyczny status „zaraz wracam” i podsumowanie dla paska serwerów, każde konto osobno.
/// Dla aktywnego konta dodatkowo synchronizacja wyglądu oraz status i statusy w zasobniku.
///
/// Wymaga nad sobą [SessionCubit] i [SettingsCubit].
class AccountServices extends StatefulWidget {
  const AccountServices({
    required this.router,
    required this.settingsStore,
    required this.child,
    this.notifications,
    this.autoAway = true,
    this.popups,
    this.onOpenTarget,
    super.key,
  });

  final GoRouter router;
  final SettingsStore settingsStore;
  final AppNotifications? notifications;

  /// Automatyczny status (wyłączany w testach widżetów).
  final bool autoAway;

  /// Liczba otwartych menu i okien: baner chowa się pod nimi.
  final ValueListenable<int>? popups;

  /// Kliknięte powiadomienie albo baner: otwarcie celu na jego koncie. Domyślnie zwykłe
  /// przejście (jedno konto).
  final void Function(NotificationTarget target)? onOpenTarget;
  final Widget child;

  @override
  State<AccountServices> createState() => _AccountServicesState();
}

class _AccountServicesState extends State<AccountServices> {
  late final SessionCubit _session = context.read<SessionCubit>();
  late final SettingsCubit _settingsCubit = context.read<SettingsCubit>();
  final _runtimes = <String, _AccountRuntime>{};
  final _overview = AccountsOverview();
  final _banners = StreamController<InAppBanner>.broadcast();
  FlutterActivitySource? _activity;
  StreamSubscription<SessionState>? _sessionChanges;
  StreamSubscription<AppSettings>? _settingsChanges;

  /// Aktywne konto i jego usługi.
  Account? _active;
  AppearanceSync? _appearance;
  StreamSubscription<OwnStatus>? _trayStatus;
  StreamSubscription<ServerSettings>? _trayStatuses;
  bool _askedPermission = false;

  /// Po `initState`: wolno już czytać zależności i przebudowywać.
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _sessionChanges = _session.stream.listen(_sync);
    _settingsChanges = _settingsCubit.stream.listen((_) => _updateBadges());
    widget.router.routerDelegate.addListener(_updateVisible);
    widget.notifications?.texts.addListener(_updateTexts);
    _sync(_session.state);
    _ready = true;
  }

  void _sync(SessionState state) {
    if (!mounted) return;
    final open = {for (final account in state.openAccounts) account: true};
    for (final entry in _runtimes.entries.toList()) {
      if (!open.containsKey(entry.value.account)) {
        _runtimes.remove(entry.key);
        entry.value.dispose();
        _overview._remove(entry.key);
        widget.notifications?.badges.remove(entry.key);
      }
    }
    for (final account in state.openAccounts) {
      final key = account.session.accountKey;
      if (_runtimes[key]?.account == account) continue;
      final runtime = _runtimes[key] = _start(account);
      _overview._set(key, runtime.summary);
    }
    if (!identical(state.account, _active)) _activate(state.account);
    _updateBadges();
  }

  _AccountRuntime _start(Account account) {
    final key = account.session.accountKey;
    final autoAway = widget.autoAway;
    if (autoAway) _activity ??= FlutterActivitySource();
    final n = widget.notifications;
    final runtime = _AccountRuntime(
      account,
      notifications: n,
      activity: autoAway ? _activity : null,
      muted: () => _settingsCubit.state.mutedAccounts.contains(key),
      serverLabel: () {
        final state = _session.state;
        if (!state.multiple) return null;
        return notificationServerLabel(key, [
          for (final entry in state.accounts)
            (
              key: entry.key,
              name: _overview.nameOf(entry, state.accounts),
              baseUrl: entry.session.baseUrl,
              username: entry.session.me.username,
            ),
        ]);
      },
      onOpen: _open,
      onBanner: _banners.add,
      onSummary: (summary) {
        _overview._set(key, summary);
        _updateBadges();
      },
    );
    if (n != null && !_askedPermission) {
      _askedPermission = true;
      unawaited(n.hub.askPermissionIfNeeded());
    }
    return runtime;
  }

  void _open(NotificationTarget target) {
    final open = widget.onOpenTarget;
    if (open != null) return open(target);
    widget.router.go(notificationLocation(target));
  }

  /// Wspólny licznik (zasobnik, ikona, tytuł): suma kont bez wyciszonych.
  void _updateBadges() {
    final badges = widget.notifications?.badges;
    if (badges == null) return;
    final muted = _settingsCubit.state.mutedAccounts;
    for (final MapEntry(:key, value: runtime) in _runtimes.entries) {
      badges.set(
        key,
        muted.contains(key) ? UnreadSummary.none : runtime.summary.unread,
      );
    }
  }

  /// Usługi tylko dla aktywnego konta: wygląd, status i statusy w zasobniku.
  void _activate(Account? account) {
    final previous = _active;
    _active = account;
    unawaited(_appearance?.close());
    _appearance = null;
    unawaited(_trayStatus?.cancel());
    unawaited(_trayStatuses?.cancel());
    _trayStatus = null;
    _trayStatuses = null;
    final n = widget.notifications;
    if (account == null) {
      if (n != null) {
        n.presence.value = null;
        n.statuses.value = trayStatuses;
        n.onStatusSelected = null;
      }
    } else {
      _appearance = AppearanceSync(
        preferences: account.preferences,
        settings: _settingsCubit,
        store: widget.settingsStore,
        accountKey: account.session.accountKey,
        reconnects: account.realtime.statusChanges
            .where((status) => status == RealtimeStatus.connected)
            .skip(1),
        // Przy kilku kontach motyw idzie za serwerem aktywnego konta: wybór z innego konta
        // nie trafia na ten serwer.
        pushLocalChanges: () => !_session.state.multiple,
      );
      if (n != null) {
        _trayStatus = account.preferences.watchStatus().listen(
          (status) => n.presence.value = status.presence,
          onError: (Object _) {},
        );
        n.onStatusSelected = (presence) =>
            unawaited(_setStatus(account.preferences, presence));
        _trayStatuses = account.data.watchSettings().listen(
          (settings) => n.statuses.value = presetPresences(settings),
          onError: (Object _) {},
        );
      }
    }
    if (!_ready) return;
    _updateVisible();
    if (mounted) setState(() {});
    if (previous != null && account != null) {
      // Obrazy poprzedniego konta nie zostają w pamięci (żywe zostają, dopóki są na ekranie).
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => PaintingBinding.instance.imageCache.clear(),
      );
    }
  }

  void _updateTexts() {
    final n = widget.notifications;
    if (n == null) return;
    for (final runtime in _runtimes.values) {
      runtime.center?.texts = n.texts.value;
    }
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

  /// Widoczna rozmowa należy do aktywnego konta; w pozostałych żadna.
  void _updateVisible() {
    if (!mounted || !_ready) return;
    final params =
        widget.router.routerDelegate.currentConfiguration.pathParameters;
    final visible = visibleConversation(
      params,
      besideContent: RcContextualBarLayout.besideContent(context),
    );
    for (final runtime in _runtimes.values) {
      runtime.center?.setVisibleConversation(
        identical(runtime.account, _active) ? visible : null,
      );
    }
  }

  @override
  void dispose() {
    _ready = false;
    widget.router.routerDelegate.removeListener(_updateVisible);
    widget.notifications?.texts.removeListener(_updateTexts);
    unawaited(_sessionChanges?.cancel());
    unawaited(_settingsChanges?.cancel());
    _activate(null);
    for (final MapEntry(:key, value: runtime) in _runtimes.entries) {
      runtime.dispose();
      widget.notifications?.badges.remove(key);
    }
    _runtimes.clear();
    _activity?.dispose();
    unawaited(_banners.close());
    _overview.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final active = _active;
    final center = active == null
        ? null
        : _runtimes[active.session.accountKey]?.center;
    final scope = AccountsOverviewScope(
      overview: _overview,
      child: AccountServicesScope(
        appearance: _appearance,
        notifications: widget.notifications,
        center: center,
        child: widget.child,
      ),
    );
    if (widget.notifications == null) return scope;
    return NotificationBanners(
      banners: _banners.stream,
      onOpen: (banner) =>
          _runtimes[banner.target.accountKey]?.center?.openBanner(banner),
      closeLabel: MaterialLocalizations.of(context).closeButtonLabel,
      popups: widget.popups,
      avatar: (banner, size) {
        final sender = banner.senderUsername;
        final account = _runtimes[banner.target.accountKey]?.account;
        if (sender == null || account == null) return null;
        return account.media.userAvatar(
          sender,
          size: size,
          devicePixelRatio: MediaQuery.devicePixelRatioOf(context),
        );
      },
      child: scope,
    );
  }
}

/// Usługi jednego otwartego konta, niezależnie od tego, czy jest aktywne.
class _AccountRuntime {
  _AccountRuntime(
    this.account, {
    required AppNotifications? notifications,
    required ActivitySource? activity,
    required bool Function() muted,
    required String? Function() serverLabel,
    required void Function(NotificationTarget target) onOpen,
    required void Function(InAppBanner banner) onBanner,
    required this.onSummary,
  }) : summary = AccountSummary(name: account.session.baseUrl.host) {
    final n = notifications;
    if (n != null) {
      final center = this.center = NotificationCenter(
        hub: n.hub,
        accountKey: account.session.accountKey,
        ownUserId: account.session.userId,
        // Nazwa na bieżąco: po zmianie nazwy wzmianki rozpoznają się bez ponownego logowania.
        ownUsername: () => account.me.value.username,
        serverLabel: serverLabel,
        muted: muted,
        events: account.realtime.events,
        rooms: account.data.rooms.watchRooms(),
        preferences: account.preferences.watchPreferences(),
        status: account.preferences.watchStatus(),
        sendReply: (rid, text, {threadId}) async {
          await account.data.messages.send(rid, text, threadId: threadId);
        },
        lookupMessage: account.api.message,
        options: n.options,
        activity: n.activity,
        sound: createSoundPlayer(account.session.baseUrl),
        drawAttention: n.drawAttention,
        locked: () => n.contentHidden?.call() ?? false,
        texts: n.texts.value,
        // Wiadomości z czasu przerwy w połączeniu, gdy aplikacja jest w tle.
        connection: account.realtime.statusChanges,
        missedMark: n.missedMark(account.session.accountKey),
      );
      void unread() => _update(summary.copyWith(unread: center.unread.value));
      center.unread.addListener(unread);
      unread();
      _subscriptions
        ..add(center.openRequests.listen(onOpen))
        ..add(center.banners.listen(onBanner));
    } else {
      // Bez powiadomień (testy): licznik prosto z listy pokoi.
      var rooms = const <RoomEntry>[];
      var preferences = account.preferences.preferences;
      void unread() => _update(
        summary.copyWith(
          unread: UnreadSummary.of(rooms, preferences: preferences),
        ),
      );
      _subscriptions
        ..add(
          account.data.rooms.watchRooms().listen((value) {
            rooms = value;
            unread();
          }, onError: (Object _) {}),
        )
        ..add(
          account.preferences.watchPreferences().listen((value) {
            preferences = value;
            unread();
          }, onError: (Object _) {}),
        );
    }
    _subscriptions
      ..add(
        account.data.watchSettings().listen(
          (settings) => _update(
            summary.copyWith(
              name: serverDisplayName(settings, account.session.baseUrl),
              logo: () => serverLogoPath(settings),
            ),
          ),
          onError: (Object _) {},
        ),
      )
      ..add(
        account.realtime.statusChanges.listen(
          (status) => _update(
            summary.copyWith(offline: status == RealtimeStatus.waiting),
          ),
          onError: (Object _) {},
        ),
      );
    if (activity != null) {
      autoAway = AutoAwayController(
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
  }

  final Account account;
  final void Function(AccountSummary summary) onSummary;
  NotificationCenter? center;
  AutoAwayController? autoAway;
  AccountSummary summary;
  final _subscriptions = <StreamSubscription<Object?>>[];
  bool _disposed = false;

  void _update(AccountSummary next) {
    if (_disposed || next == summary) return;
    summary = next;
    onSummary(next);
  }

  void dispose() {
    _disposed = true;
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    unawaited(autoAway?.dispose());
    unawaited(center?.close(clearNotifications: true));
  }
}
