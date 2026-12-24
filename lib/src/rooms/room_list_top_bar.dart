import 'dart:async';
import 'dart:math' as math;

import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/app/server_switcher.dart';
import 'package:flutchat/src/app_lock/app_lock_gate.dart';
import 'package:flutchat/src/downloads/downloads_page.dart';
import 'package:flutchat/src/e2ee/e2ee_cubit.dart';
import 'package:flutchat/src/e2ee/screens/e2ee_dialogs.dart';
import 'package:flutchat/src/e2ee/screens/logout_risks.dart';
import 'package:flutchat/src/media/account_media.dart';
import 'package:flutchat/src/preferences/status_cubit.dart';
import 'package:flutchat/src/preferences/status_dialog.dart';
import 'package:flutchat/src/rooms/room_list_cubit.dart';
import 'package:flutchat/src/rooms/room_list_pane.dart';
import 'package:flutchat/src/rooms/room_list_peers.dart';
import 'package:flutchat/src/session/session_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_e2ee/rc_e2ee.dart';
import 'package:rc_ui/rc_ui.dart';

/// Górny pasek nad listą pokoi i treścią (`navbar` oryginału, zrzuty 02 i 03): przycisk
/// listy z kreską (wąskie okno), strona główna, „+”, pole szukania i konto.
class RoomListTopBar extends StatelessWidget {
  const RoomListTopBar({
    required this.me,
    required this.media,
    required this.search,
    required this.onToggleList,
    required this.onNewChat,
    this.onHome,
    this.home = false,
    this.onCreate,
    this.onDirectory,
    this.directory = false,
    this.onPreferences,
    this.onProfile,
    this.onDeviceHistory,
    this.onShortcuts,
    this.onAddAccount,
    this.onPreferenceChange,
    this.status,
    this.e2ee,
    this.userApps,
    this.onUserApp,
    this.downloads,
    super.key,
  });

  final Me me;
  final AccountMedia media;
  final Widget search;

  /// Przełącza szufladę z listą; null na szerokim oknie (bez przycisku).
  final VoidCallback? onToggleList;

  /// Null chowa przycisk „Nowa rozmowa”.
  final VoidCallback? onNewChat;

  /// Strona główna (`/pokoje`); null chowa przycisk.
  final VoidCallback? onHome;

  /// Strona główna jest otwarta: przycisk jest wciśnięty.
  final bool home;

  /// Menu „Utwórz nowe” pod przyciskiem „+” (`CreateNewMenu`); gdy jest, zastępuje
  /// [onNewChat].
  final void Function(BuildContext button)? onCreate;

  /// Katalog; null chowa przycisk.
  final VoidCallback? onDirectory;

  /// Katalog jest otwarty: przycisk jest wciśnięty.
  final bool directory;

  /// Strona preferencji konta; null chowa pozycję menu konta.
  final VoidCallback? onPreferences;

  /// Strona profilu; null chowa pozycję menu konta.
  final VoidCallback? onProfile;

  /// Strona „Historia na tym urządzeniu” (konto z lokalnym archiwum); null chowa pozycję
  /// menu konta.
  final VoidCallback? onDeviceHistory;

  /// Okno skrótów klawiszowych; null chowa pozycję menu konta.
  final VoidCallback? onShortcuts;

  /// Dodanie kolejnego konta (KS-06); null chowa pozycję menu konta.
  final VoidCallback? onAddAccount;

  /// Zapis preferencji listy z menu „Wyświetlanie”; null chowa przycisk.
  final ValueChanged<Map<String, Object?>>? onPreferenceChange;

  /// Własny status w menu konta; null chowa statusy.
  final StatusCubit? status;

  /// Klucze E2EE w menu konta (hasło, zmiana, reset); null chowa te pozycje.
  final E2eeCubit? e2ee;

  /// Przyciski aplikacji `userDropdownAction` w menu konta (sekcja „Aplikacje”, jak w web),
  /// liczone przy otwarciu menu; wybór trafia do [onUserApp] z wartością pozycji.
  final List<RcMenuItem<Object>> Function()? userApps;
  final ValueChanged<Object>? onUserApp;

  /// Lista pobrań (SYS-09); null, gdy jest pusta (przycisku wtedy nie ma).
  final DownloadsEntry? downloads;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final l10n = context.l10n;
      final m = RcMetrics.of(context);
      final toggle = onToggleList;
      final newChat = onNewChat;
      final goHome = onHome;
      final openDirectory = onDirectory;
      final display = onPreferenceChange;
      final create = onCreate;
      final downloads = this.downloads;
      final actions = [
        goHome,
        openDirectory,
        display,
        create ?? newChat,
        downloads,
      ].nonNulls.length;
      // Miejsce na przyciski obok pola szukania; gdy go brak (wąskie okno, duża czcionka),
      // akcje chowają się w jednym menu, a pole przechodzi pod przyciski.
      final button = math.max(m.iconButtonSize, m.minTapTarget) + m.spacing(8);
      final needed =
          m.topBarPadding.horizontal +
          (actions + 2) * button +
          (toggle != null ? m.spacing(16) : 0) +
          m.spacing(64);
      final compact = actions > 1 && constraints.maxWidth < needed;
      // „+” zostaje na pasku, dopóki mieści się obok przycisku menu (jak w oryginale na
      // telefonie): lista, menu, „+” i konto.
      final createInMenu =
          compact &&
          constraints.maxWidth <
              m.topBarPadding.horizontal + 4 * button + m.spacing(16);
      return RcAppTopBar(
        searchBelow: compact,
        leading: [
          if (toggle != null) ...[
            _ListButton(onPressed: toggle),
            const _Separator(),
          ],
          if (compact)
            _ActionsButton(
              onHome: goHome,
              onDirectory: openDirectory,
              onDownloads: downloads,
              onDisplay: display,
              onNewChat: createInMenu ? newChat : null,
              onCreate: createInMenu ? create : null,
            )
          else ...[
            if (goHome != null)
              RcIconButton(
                icon: RcIcons.home,
                semanticLabel: l10n.roomsHome,
                active: home,
                onPressed: goHome,
              ),
            if (openDirectory != null)
              RcIconButton(
                icon: RcIcons.notebookHashtag,
                semanticLabel: l10n.catalogTitle,
                active: directory,
                onPressed: openDirectory,
              ),
            if (display != null) _DisplayButton(onChange: display),
            if (downloads != null) DownloadsButton(entry: downloads),
          ],
          if (!createInMenu)
            if (create != null)
              Builder(
                builder: (button) => RcIconButton(
                  icon: RcIcons.plus,
                  semanticLabel: l10n.createNew,
                  onPressed: () => create(button),
                ),
              )
            else if (newChat != null)
              RcIconButton(
                icon: RcIcons.plus,
                semanticLabel: l10n.roomsNewChat,
                onPressed: newChat,
              ),
        ],
        search: search,
        trailing: [
          // Okna ustawień i wylogowania z kontekstu paska, spoza RcNavScope: inaczej
          // przejęłyby paletę nawigacji.
          _AccountButton(
            me: me,
            media: media,
            dialogContext: context,
            status: status,
            onPreferences: onPreferences,
            onProfile: onProfile,
            onDeviceHistory: onDeviceHistory,
            onShortcuts: onShortcuts,
            onAddAccount: onAddAccount,
            e2ee: e2ee,
            userApps: userApps,
            onUserApp: onUserApp,
          ),
        ],
      );
    },
  );
}

enum _Action { home, directory, downloads, display, create }

/// Akcje paska zebrane w jednym menu na ciasnym pasku (jak `NavBarPagesStackMenu`
/// oryginału na telefonie).
class _ActionsButton extends StatelessWidget {
  const _ActionsButton({
    required this.onHome,
    required this.onDirectory,
    required this.onDisplay,
    this.onDownloads,
    required this.onNewChat,
    required this.onCreate,
  });

  final VoidCallback? onHome;
  final VoidCallback? onDirectory;
  final DownloadsEntry? onDownloads;
  final ValueChanged<Map<String, Object?>>? onDisplay;
  final VoidCallback? onNewChat;
  final void Function(BuildContext button)? onCreate;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return RcIconButton(
      icon: RcIcons.kebab,
      semanticLabel: l10n.roomsActions,
      onPressed: () async {
        final display = onDisplay;
        final choice = await showRcMenu<_Action>(
          context: context,
          semanticLabel: l10n.roomsActions,
          sections: [
            RcMenuSection(
              items: [
                if (onHome != null)
                  RcMenuItem(
                    value: _Action.home,
                    label: l10n.roomsHome,
                    icon: RcIcons.home,
                  ),
                if (onDirectory != null)
                  RcMenuItem(
                    value: _Action.directory,
                    label: l10n.catalogTitle,
                    icon: RcIcons.notebookHashtag,
                  ),
                if (onDownloads case final downloads?)
                  RcMenuItem(
                    value: _Action.downloads,
                    label: downloads.running > 0
                        ? l10n.downloadsRunning(downloads.running)
                        : l10n.downloadsTitle,
                    icon: RcIcons.download,
                  ),
                if (display != null)
                  RcMenuItem(
                    value: _Action.display,
                    label: l10n.roomsDisplay,
                    icon: RcIcons.sort,
                  ),
                if (onCreate != null || onNewChat != null)
                  RcMenuItem(
                    value: _Action.create,
                    label: onCreate != null
                        ? l10n.createNew
                        : l10n.roomsNewChat,
                    icon: RcIcons.plus,
                  ),
              ],
            ),
          ],
        );
        if (!context.mounted) return;
        switch (choice) {
          case _Action.home:
            onHome?.call();
          case _Action.directory:
            onDirectory?.call();
          case _Action.downloads:
            onDownloads?.open();
          case _Action.display:
            if (display != null) await _openDisplayMenu(context, display);
          case _Action.create:
            // Drugie menu otwiera się pod tym samym przyciskiem.
            final create = onCreate;
            create != null ? create(context) : onNewChat?.call();
          case null:
        }
      },
    );
  }
}

/// Pozycje menu „Wyświetlanie”.
enum _Display {
  extended,
  medium,
  condensed,
  avatars,
  activity,
  name,
  unread,
  favorites,
  types,
}

/// Menu „Wyświetlanie” paska (`NavBarItemSort` oryginału): gęstość listy, awatary,
/// sortowanie i grupowanie. Wybór od razu zmienia preferencję konta.
class _DisplayButton extends StatelessWidget {
  const _DisplayButton({required this.onChange});

  final ValueChanged<Map<String, Object?>> onChange;

  @override
  Widget build(BuildContext context) => RcIconButton(
    icon: RcIcons.sort,
    semanticLabel: context.l10n.roomsDisplay,
    onPressed: () => _openDisplayMenu(context, onChange),
  );
}

/// Menu „Wyświetlanie”; wybór od razu idzie do [onChange].
Future<void> _openDisplayMenu(
  BuildContext context,
  ValueChanged<Map<String, Object?>> onChange,
) async {
  final l10n = context.l10n;
  final p = context.read<RoomListCubit>().state.preferences;
  RcMenuItem<_Display> item(
    _Display value,
    String label,
    bool selected, [
    IconData? icon,
  ]) => RcMenuItem(value: value, label: label, icon: icon, selected: selected);
  final choice = await showRcMenu<_Display>(
    context: context,
    semanticLabel: l10n.roomsDisplay,
    sections: [
      RcMenuSection(
        title: l10n.roomsDisplay,
        items: [
          item(
            _Display.extended,
            l10n.preferencesDensityExtended,
            p.viewMode == SidebarViewMode.extended,
            RcIcons.extendedView,
          ),
          item(
            _Display.medium,
            l10n.preferencesDensityMedium,
            p.viewMode == SidebarViewMode.medium,
            RcIcons.mediumView,
          ),
          item(
            _Display.condensed,
            l10n.preferencesDensityCondensed,
            p.viewMode == SidebarViewMode.condensed,
            RcIcons.condensedView,
          ),
          item(
            _Display.avatars,
            l10n.preferencesSidebarAvatars,
            p.sidebarDisplayAvatar,
            RcIcons.user,
          ),
        ],
      ),
      RcMenuSection(
        title: l10n.roomsSortBy,
        items: [
          item(
            _Display.activity,
            l10n.roomsSortActivity,
            p.sortBy == RoomSortBy.activity,
            RcIcons.clock,
          ),
          item(
            _Display.name,
            l10n.roomsSortName,
            p.sortBy == RoomSortBy.alphabetical,
            RcIcons.sortAz,
          ),
        ],
      ),
      RcMenuSection(
        title: l10n.roomsGroupBy,
        items: [
          item(
            _Display.unread,
            l10n.roomsGroupByUnread,
            p.showUnread,
            RcIcons.flag,
          ),
          item(
            _Display.favorites,
            l10n.roomsGroupByFavorites,
            p.showFavorites,
            RcIcons.star,
          ),
          item(
            _Display.types,
            l10n.roomsGroupByType,
            p.groupByType,
            RcIcons.groupByType,
          ),
        ],
      ),
    ],
  );
  if (choice == null) return;
  onChange(switch (choice) {
    _Display.extended => {PreferenceKeys.sidebarViewMode: 'extended'},
    _Display.medium => {PreferenceKeys.sidebarViewMode: 'medium'},
    _Display.condensed => {PreferenceKeys.sidebarViewMode: 'condensed'},
    _Display.avatars => {
      PreferenceKeys.sidebarDisplayAvatar: !p.sidebarDisplayAvatar,
    },
    _Display.activity => {PreferenceKeys.sidebarSortby: 'activity'},
    _Display.name => {PreferenceKeys.sidebarSortby: 'alphabetical'},
    _Display.unread => {PreferenceKeys.sidebarShowUnread: !p.showUnread},
    _Display.favorites => {
      PreferenceKeys.sidebarShowFavorites: !p.showFavorites,
    },
    _Display.types => {PreferenceKeys.sidebarGroupByType: !p.groupByType},
  });
}

/// Pionowa kreska za przyciskiem listy (`NavBarDivider`).
class _Separator extends StatelessWidget {
  const _Separator();

  @override
  Widget build(BuildContext context) {
    final m = RcMetrics.of(context);
    return ExcludeSemantics(
      child: SizedBox(
        width: m.borderDefault,
        height: m.iconSize,
        child: ColoredBox(color: RcNavTheme.of(context).colors.strokeMedium),
      ),
    );
  }
}

/// Przycisk szuflady z sumą nieprzeczytanych (jak przycisk menu oryginału).
class _ListButton extends StatelessWidget {
  const _ListButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final (count, alert) = context.select<RoomListCubit, (int, bool)>((cubit) {
      var count = 0;
      var alert = false;
      for (final entry in cubit.state.rooms) {
        final unread = unreadCount(entry);
        count += unread ?? 0;
        alert |= entry.hasUnread;
      }
      return (count, alert);
    });
    return RcIconButton(
      icon: RcIcons.burgerMenu,
      semanticLabel: context.l10n.roomsShowList,
      onPressed: onPressed,
      badge: count > 0
          ? RcBadge(label: '$count', variant: RcBadgeVariant.danger)
          : alert
          ? const RcBadge.small(variant: RcBadgeVariant.danger)
          : null,
    );
  }
}

/// Liczba na plakietce pokoju albo null bez plakietki (`getSubscriptionUnreadData`):
/// wiadomości z wątkami, ukryte ustawieniem pokoju, chyba że jest wzmianka.
int? unreadCount(RoomEntry entry) {
  final s = entry.subscription;
  final total = s.unread + s.unreadThreads.length;
  final mentioned =
      !s.hideMentionStatus && (s.userMentions > 0 || s.groupMentions > 0);
  return total > 0 && (!s.hideUnreadStatus || mentioned) ? total : null;
}

class _AccountButton extends StatelessWidget {
  const _AccountButton({
    required this.me,
    required this.media,
    required this.dialogContext,
    required this.status,
    required this.onPreferences,
    required this.onProfile,
    required this.onDeviceHistory,
    required this.onShortcuts,
    required this.onAddAccount,
    required this.e2ee,
    required this.userApps,
    required this.onUserApp,
  });

  final Me me;
  final AccountMedia media;
  final BuildContext dialogContext;
  final StatusCubit? status;
  final VoidCallback? onPreferences;
  final VoidCallback? onProfile;
  final VoidCallback? onDeviceHistory;
  final VoidCallback? onShortcuts;
  final VoidCallback? onAddAccount;
  final E2eeCubit? e2ee;
  final List<RcMenuItem<Object>> Function()? userApps;
  final ValueChanged<Object>? onUserApp;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final m = RcMetrics.of(context);
    final presence = context.select<RoomListPeersCubit, UserPresence>(
      (cubit) => cubit.state.presence[me.id] ?? me.status,
    );
    final etag = context.select<RoomListPeersCubit, String?>(
      (cubit) => cubit.state.avatarEtags[me.username] ?? me.avatarETag,
    );
    final name = me.name ?? me.username;
    return RcAccountButton(
      // Inicjał i kolor jak w awatarze serwera, który rysuje go z loginu.
      name: me.username,
      semanticLabel: l10n.roomsAccount(name),
      image: media.userAvatar(
        me.username,
        size: m.iconButtonSize,
        devicePixelRatio: MediaQuery.devicePixelRatioOf(context),
        etag: etag,
      ),
      presence: rcPresence(presence),
      onPressed: _openMenu,
    );
  }

  Future<void> _openMenu(BuildContext context) async {
    final l10n = context.l10n;
    final status = this.status;
    unawaited(status?.load());
    final current = status?.state;
    final own = current?.status;
    final text = own?.text ?? '';
    final expiresAt = current?.expiresAt;
    // Pozycje, które serwer i tak by odrzucił, znikają jak w oryginale.
    final settings = context.read<RoomListCubit>().state.settings;
    final statusText = settings.flag(
      'Accounts_AllowUserStatusMessageChange',
      orElse: true,
    );
    final presets = presetPresences(settings);
    final apps = userApps?.call() ?? const <RcMenuItem<Object>>[];
    // Ręczna blokada (PRF-08), gdy kod jest ustawiony.
    final lock = AppLockScope.maybeOf(context);
    final choice = await showRcMenu<Object>(
      context: context,
      semanticLabel: l10n.roomsAccount(me.name ?? me.username),
      sections: [
        RcMenuSection(
          title: me.name ?? me.username,
          items: [
            if (status != null && own != null) ...[
              if (text.isNotEmpty || expiresAt != null)
                RcMenuItem(
                  value: _AccountAction.currentStatus,
                  label: [
                    if (text.isNotEmpty)
                      text
                    else
                      presenceLabel(l10n, own.presence),
                    if (expiresAt != null)
                      statusUntilLabel(l10n, expiresAt, now: DateTime.now()),
                  ].join(' · '),
                  leading: RcStatusBullet(status: rcPresence(own.presence)),
                  selected: true,
                ),
              if (statusText)
                RcMenuItem(
                  value: _AccountAction.customStatus,
                  label: l10n.statusCustom,
                  icon: RcIcons.edit,
                ),
              for (final presence in presets)
                RcMenuItem(
                  value: presence,
                  label: presenceLabel(l10n, presence),
                  leading: RcStatusBullet(status: rcPresence(presence)),
                  selected:
                      text.isEmpty &&
                      expiresAt == null &&
                      own.presence == presence,
                ),
              if (statusText)
                for (final custom in current!.custom)
                  RcMenuItem(
                    value: custom,
                    label: custom.name,
                    leading: RcStatusBullet(
                      status: rcPresence(custom.presence),
                    ),
                    selected: text == custom.name,
                  ),
            ],
          ],
        ),
        ?_e2eeSection(l10n),
        if (apps.isNotEmpty) RcMenuSection(title: l10n.uiKitApps, items: apps),
        RcMenuSection(
          items: [
            // Także bez zmiany profilu, jak w oryginale: na stronie profilu jest wylogowanie
            // z innych miejsc i usunięcie konta.
            if (onProfile != null)
              RcMenuItem(
                value: _AccountAction.profile,
                label: l10n.accountProfile,
                icon: RcIcons.user,
              ),
            if (onPreferences != null)
              RcMenuItem(
                value: _AccountAction.preferences,
                label: l10n.preferencesTitle,
                icon: RcIcons.customize,
              ),
            if (onDeviceHistory != null)
              RcMenuItem(
                value: _AccountAction.deviceHistory,
                label: l10n.deviceHistoryTitle,
                icon: RcIcons.history,
              ),
            if (onShortcuts != null)
              RcMenuItem(
                value: _AccountAction.shortcuts,
                label: l10n.shortcutsTitle,
                icon: RcIcons.keyboard,
              ),
            if (onAddAccount != null)
              RcMenuItem(
                value: _AccountAction.addAccount,
                label: l10n.accountsAdd,
                icon: RcIcons.plus,
              ),
            if (lock != null && lock.enabled)
              RcMenuItem(
                value: _AccountAction.lock,
                label: l10n.appLockLockNow,
                icon: RcIcons.lock,
              ),
            RcMenuItem(
              value: _AccountAction.logout,
              label: l10n.logout,
              icon: RcIcons.signOut,
              danger: true,
            ),
          ],
        ),
      ],
    );
    if (!dialogContext.mounted) return;
    switch (choice) {
      case _AccountAction.profile:
        onProfile?.call();
      case _AccountAction.preferences:
        onPreferences?.call();
      case _AccountAction.deviceHistory:
        onDeviceHistory?.call();
      case _AccountAction.shortcuts:
        onShortcuts?.call();
      case _AccountAction.addAccount:
        onAddAccount?.call();
      case _AccountAction.lock:
        lock?.lockNow();
      case _AccountAction.customStatus:
        if (status != null) {
          await showStatusDialog(dialogContext, status, presences: presets);
        }
      case _AccountAction.logout:
        await _confirmLogout(dialogContext);
      case final _E2eeAction action:
        await _e2eeAction(action);
      case final UserPresence presence:
        await status?.setPresence(presence);
      case final CustomUserStatus custom:
        await status?.setCustom(custom);
      case final Object app when apps.any((item) => item.value == app):
        onUserApp?.call(app);
      case _:
    }
  }

  /// Pozycje E2EE zależne od stanu kluczy (jak strona „Bezpieczeństwo” oryginału); bez
  /// E2EE na serwerze i przed startem nie ma ich wcale.
  RcMenuSection<Object>? _e2eeSection(AppLocalizations l10n) {
    final state = e2ee?.state.state;
    final items = [
      if (state == E2eState.savePassword)
        RcMenuItem(
          value: _E2eeAction.save,
          label: l10n.e2eeSaveTitle,
          icon: RcIcons.key,
        ),
      if (state == E2eState.enterPassword)
        RcMenuItem(
          value: _E2eeAction.enter,
          label: l10n.e2eeEnterTitle,
          icon: RcIcons.key,
        ),
      if (state == E2eState.error)
        RcMenuItem(
          value: _E2eeAction.retry,
          label: l10n.e2eeMenuRetry,
          icon: RcIcons.refresh,
        ),
      if (state == E2eState.ready || state == E2eState.savePassword)
        RcMenuItem(
          value: _E2eeAction.change,
          label: l10n.e2eeChangeTitle,
          icon: RcIcons.lock,
        ),
      if (state == E2eState.ready ||
          state == E2eState.savePassword ||
          state == E2eState.enterPassword)
        RcMenuItem(
          value: _E2eeAction.reset,
          label: l10n.e2eeResetTitle,
          icon: RcIcons.refresh,
          danger: true,
        ),
    ];
    return items.isEmpty
        ? null
        : RcMenuSection<Object>(title: l10n.e2eeMenuSection, items: items);
  }

  Future<void> _e2eeAction(_E2eeAction action) async {
    final cubit = e2ee;
    if (cubit == null) return;
    switch (action) {
      case _E2eeAction.save:
        await showSaveE2eePasswordDialog(dialogContext, cubit);
      case _E2eeAction.enter:
        await showEnterE2eePasswordDialog(dialogContext, cubit);
      case _E2eeAction.retry:
        await cubit.retry();
      case _E2eeAction.change:
        await showChangeE2eePasswordDialog(dialogContext, cubit);
      case _E2eeAction.reset:
        await showResetE2eeKeysDialog(dialogContext, cubit);
    }
  }

  Future<void> _confirmLogout(BuildContext context) async {
    final l10n = context.l10n;
    final session = context.read<SessionCubit>();
    // Przy kilku kontach okno mówi, które konto się wyloguje (NAP-41).
    if (session.state case SessionState(
      multiple: true,
      activeKey: final key?,
    )) {
      return confirmAccountLogout(context, key);
    }
    final account = session.state.account;
    // Niezapisane hasło E2E i niewysłane wiadomości przepadają razem z danymi konta.
    final risks = account == null
        ? const LogoutRisks()
        : await logoutRisks(account);
    if (!context.mounted) return;
    final confirmed = await showRcModal<bool>(
      context: context,
      builder: (context) => RcModal(
        title: l10n.logoutConfirmTitle,
        closeLabel: l10n.close,
        actions: [
          RcButton(
            variant: RcButtonVariant.secondary,
            autofocus: true,
            size: RcButtonSize.medium,
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.cancel),
          ),
          RcButton(
            variant: RcButtonVariant.danger,
            size: RcButtonSize.medium,
            onPressed: () => Navigator.pop(context, true),
            child: Text(risks.any ? l10n.logoutAnyway : l10n.logout),
          ),
        ],
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: RcMetrics.of(context).spacing(16),
          children: [
            Text(l10n.logoutConfirmBody),
            if (risks.any) LogoutRisksView(risks: risks),
          ],
        ),
      ),
    );
    if (confirmed ?? false) await session.logOut();
  }
}

enum _AccountAction {
  currentStatus,
  customStatus,
  profile,
  shortcuts,
  preferences,
  deviceHistory,
  addAccount,
  lock,
  logout,
}

enum _E2eeAction { save, enter, retry, change, reset }

/// Gotowe statusy w kolejności oryginału; niewidoczny tylko przy
/// `Accounts_AllowInvisibleStatusOption`.
List<UserPresence> presetPresences(ServerSettings settings) => [
  UserPresence.online,
  UserPresence.away,
  UserPresence.busy,
  if (settings.flag('Accounts_AllowInvisibleStatusOption', orElse: true))
    UserPresence.offline,
];

/// Obecność w postaci kropki statusu.
RcPresence rcPresence(UserPresence presence) => switch (presence) {
  UserPresence.online => RcPresence.online,
  UserPresence.away => RcPresence.away,
  UserPresence.busy => RcPresence.busy,
  UserPresence.offline => RcPresence.offline,
};
