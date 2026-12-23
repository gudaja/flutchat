import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/e2ee/screens/e2ee_room.dart';
import 'package:flutchat/src/media/account_media.dart';
import 'package:flutchat/src/room/composer/composer_drafts.dart';
import 'package:flutchat/src/room/text/texts.dart';
import 'package:flutchat/src/rooms/room_list_cubit.dart';
import 'package:flutchat/src/rooms/room_list_peers.dart';
import 'package:flutchat/src/rooms/room_list_top_bar.dart';
import 'package:flutchat/src/rooms/room_search_cubit.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

/// Zawartość listy pokoi: stan wczytywania i grupy.
///
/// Lista jest leniwa, a wiersz przebudowuje się tylko po zmianie swojego pokoju: rodzic
/// zna jedynie kolejność identyfikatorów, a wiersze same wybierają swoje dane z cubitów.
///
/// Z [onOpenFound] przy szukaniu pod pokojami z listy stoją wyniki serwera z
/// [RoomSearchCubit] (bez powtórzeń), jak w `NavBarSearch` oryginału.
class RoomListPane extends StatefulWidget {
  const RoomListPane({
    required this.selectedRid,
    required this.me,
    required this.media,
    required this.onOpen,
    this.onMenu,
    this.onOpenFound,
    this.onSearchMessages,
    this.drafts,
    super.key,
  });

  /// „Szukaj w wiadomościach: …” nad wynikami szukania (SRCH-06); null chowa pozycję.
  final VoidCallback? onSearchMessages;

  final String? selectedRid;
  final Me me;
  final AccountMedia media;
  final ValueChanged<String> onOpen;

  /// Menu pokoju z wiersza (prawy przycisk, przytrzymanie, ⋮); kończy się z menu.
  final RoomMenuCallback? onMenu;

  /// Wybór wyniku z serwera.
  final ValueChanged<RoomSearchItem>? onOpenFound;

  /// Szkice pól wiadomości: ołówek przy pokoju i szkic zamiast ostatniej wiadomości.
  final ComposerDrafts? drafts;

  @override
  State<RoomListPane> createState() => _RoomListPaneState();
}

class _RoomListPaneState extends State<RoomListPane> {
  final _collapsed = <RoomSectionKind>{};

  // Te same obiekty wierszy przy każdej budowie listy: element z identycznym widżetem
  // się nie przebudowuje, więc zmiana jednego pokoju nie rusza pozostałych.
  final _rows = <String, _RoomRow>{};

  void _toggle(RoomSectionKind group) => setState(() {
    if (!_collapsed.remove(group)) _collapsed.add(group);
  });

  @override
  Widget build(BuildContext context) {
    final preferences = context.select<RoomListCubit, UserPreferences>(
      (cubit) => cubit.state.preferences,
    );
    return _RowConfig(
      density: roomTileDensity(preferences.viewMode),
      showAvatars: preferences.sidebarDisplayAvatar,
      myId: widget.me.id,
      media: widget.media,
      onOpen: widget.onOpen,
      onMenu: widget.onMenu,
      drafts: widget.drafts,
      child: _Selection(rid: widget.selectedRid, child: _body(context)),
    );
  }

  Widget _body(BuildContext context) {
    final l10n = context.l10n;
    final layout = context.select<RoomListCubit, _Layout>(
      (cubit) => _Layout.of(cubit.state),
    );
    switch (layout.status) {
      case RoomListStatus.loading:
        return Center(child: RcLoadingIndicator(label: context.l10n.loading));
      case RoomListStatus.failed:
        return _Message(
          text: l10n.roomsLoadFailed,
          error: true,
          action: RcButton(
            variant: RcButtonVariant.secondary,
            size: RcButtonSize.small,
            onPressed: context.read<RoomListCubit>().retry,
            child: Text(l10n.retry),
          ),
        );
      case RoomListStatus.ready:
        break;
    }
    if (layout.empty) return _Message(text: l10n.roomsEmpty);
    final onOpenFound = widget.onOpenFound;
    final found = onOpenFound == null || layout.query.isEmpty
        ? const RoomSearchState()
        : context.select<RoomSearchCubit, RoomSearchState>(
            (cubit) => cubit.state,
          );
    final onSearchMessages = widget.onSearchMessages;
    final searchMessages = onSearchMessages == null || layout.query.isEmpty
        ? null
        : RcRoomTile(
            key: const ValueKey('szukaj w wiadomościach'),
            title: l10n.localSearchRoomListEntry(layout.query),
            density: roomTileDensity(
              context.select<RoomListCubit, SidebarViewMode>(
                (cubit) => cubit.state.preferences.viewMode,
              ),
            ),
            icon: RcIcons.magnifier,
            onTap: onSearchMessages,
          );
    if (layout.groups.isEmpty && found.items.isEmpty && !found.loading) {
      final none = _Message(
        text: [
          l10n.roomsNoMatches(layout.query),
          if (found.failed) l10n.roomsSearchServerFailed,
        ].join(' '),
      );
      return searchMessages == null
          ? none
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                searchMessages,
                Expanded(child: none),
              ],
            );
    }
    final local = layout.groups.fold(0, (sum, group) => sum + group.$2.length);
    final items = <Object>[
      ?searchMessages,
      for (final (group, rids) in layout.groups) ...[
        group,
        if (!_collapsed.contains(group)) ...rids,
      ],
      if (found.items.isNotEmpty) const _FoundHeader(),
      ...found.items,
      if (layout.query.isNotEmpty && onOpenFound != null)
        _SearchStatus(found, local + found.items.length),
    ];
    final indexes = {for (final (i, item) in items.indexed) item: i};
    return ListView.builder(
      itemCount: items.length,
      findChildIndexCallback: (key) =>
          key is ValueKey<Object> ? indexes[key.value] : null,
      itemBuilder: (context, index) => switch (items[index]) {
        final RoomSectionKind group => RcRoomGroupHeader(
          key: ValueKey(group),
          title: _groupTitle(l10n, group),
          expanded: !_collapsed.contains(group),
          onToggle: () => _toggle(group),
        ),
        final String rid => _rows[rid] ??= _RoomRow(
          key: ValueKey(rid),
          rid: rid,
        ),
        final RoomSearchItem item => _FoundRow(
          key: ValueKey(item),
          item: item,
          onOpen: () => onOpenFound?.call(item),
        ),
        final Widget widget => widget,
        _ => throw StateError('$index'),
      },
    );
  }

  static String _groupTitle(AppLocalizations l10n, RoomSectionKind group) =>
      switch (group) {
        RoomSectionKind.invites => l10n.roomsGroupInvites,
        RoomSectionKind.unread => l10n.roomsGroupUnread,
        RoomSectionKind.favorites => l10n.roomsGroupFavorites,
        RoomSectionKind.teams => l10n.roomsGroupTeams,
        RoomSectionKind.discussions => l10n.roomsGroupDiscussions,
        RoomSectionKind.channels => l10n.roomsGroupChannels,
        RoomSectionKind.directMessages => l10n.roomsGroupDirect,
        RoomSectionKind.conversations => l10n.roomsGroupOther,
      };
}

/// Kolejność listy: grupy z identyfikatorami pokoi. Porównywana po wartości, więc lista
/// przebudowuje się tylko po zmianie kolejności, grup albo stanu wczytywania.
@immutable
final class _Layout {
  const _Layout({
    required this.status,
    required this.empty,
    required this.query,
    required this.groups,
  });

  factory _Layout.of(RoomListState state) => _Layout(
    status: state.status,
    empty: state.rooms.isEmpty,
    query: state.query.trim(),
    groups: [
      for (final section in state.groups)
        (section.kind, [for (final entry in section.rooms) entry.rid]),
    ],
  );

  final RoomListStatus status;
  final bool empty;
  final String query;
  final List<(RoomSectionKind, List<String>)> groups;

  @override
  bool operator ==(Object other) =>
      other is _Layout &&
      other.status == status &&
      other.empty == empty &&
      other.query == query &&
      _sameGroups(other.groups, groups);

  static bool _sameGroups(
    List<(RoomSectionKind, List<String>)> a,
    List<(RoomSectionKind, List<String>)> b,
  ) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].$1 != b[i].$1 || !listEquals(a[i].$2, b[i].$2)) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(status, empty, query, groups.length);
}

/// Ustawienia wspólne dla wierszy.
class _RowConfig extends InheritedWidget {
  const _RowConfig({
    required this.density,
    required this.showAvatars,
    required this.myId,
    required this.media,
    required this.onOpen,
    required this.onMenu,
    required this.drafts,
    required super.child,
  });

  final RcRoomTileDensity density;
  final bool showAvatars;
  final String myId;
  final AccountMedia media;
  final ValueChanged<String> onOpen;
  final RoomMenuCallback? onMenu;
  final ComposerDrafts? drafts;

  static _RowConfig of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_RowConfig>()!;

  @override
  bool updateShouldNotify(_RowConfig old) =>
      old.density != density ||
      old.showAvatars != showAvatars ||
      old.myId != myId ||
      old.media != media ||
      old.onOpen != onOpen ||
      old.onMenu != onMenu ||
      old.drafts != drafts;
}

/// Otwiera menu pokoju [entry] o nazwie [title] przy [anchor].
typedef RoomMenuCallback = Future<void> Function(
  RoomEntry entry,
  String title,
  Rect anchor,
  PointerDeviceKind? kind,
);

/// Zaznaczony pokój; zmiana powiadamia tylko poprzedni i nowy wiersz.
class _Selection extends InheritedModel<String> {
  const _Selection({required this.rid, required super.child});

  final String? rid;

  static bool isSelected(BuildContext context, String rid) =>
      InheritedModel.inheritFrom<_Selection>(context, aspect: rid)?.rid == rid;

  @override
  bool updateShouldNotify(_Selection old) => old.rid != rid;

  @override
  bool updateShouldNotifyDependent(_Selection old, Set<String> aspects) =>
      aspects.contains(old.rid) || aspects.contains(rid);
}

class _RoomRow extends StatelessWidget {
  const _RoomRow({required this.rid, super.key});

  final String rid;

  @override
  Widget build(BuildContext context) {
    final config = _RowConfig.of(context);
    final (entry, useRealName) = context
        .select<RoomListCubit, (RoomEntry?, bool)>(
          (cubit) => (cubit.state.entry(rid), cubit.state.useRealName),
        );
    final selected = _Selection.isSelected(context, rid);
    if (entry == null) return const SizedBox.shrink();
    final l10n = context.l10n;
    final peer = directPeerId(entry, config.myId);
    final avatarKey = peer != null ? entry.subscription.name : rid;
    // Dyskusja bez własnego obrazu ma od serwera awatar pokoju nadrzędnego
    // (`getRoomAndAvatarFile`): jego obraz albo inicjał z jego nazwy.
    final prid = entry.room?.parentRoomId;
    final parent = prid == null
        ? null
        : context.select<RoomListCubit, (String, String?)?>((cubit) {
            final parent = cubit.state.entry(prid);
            return parent == null
                ? null
                : (parent.subscription.name, parent.room?.avatarETag);
          });
    final (presence, peerEtag, parentEtag) = context
        .select<RoomListPeersCubit, (UserPresence?, String?, String?)>(
          (cubit) => (
            peer == null ? null : cubit.state.presence[peer],
            cubit.state.avatarEtags[avatarKey],
            prid == null ? null : cubit.state.avatarEtags[prid],
          ),
        );
    final title = entry.title(useRealName: useRealName);
    final encrypted = context.select<RoomListCubit, bool>(
      (cubit) => isEncryptedRoom(entry, cubit.state.settings),
    );
    final extended = config.density == RcRoomTileDensity.extended;
    final subscription = entry.subscription;
    final count = unreadCount(entry);
    final status = presence == null ? null : rcPresence(presence);
    final semantics = [
      title,
      if (subscription.isInvite) l10n.roomInvited,
      if (encrypted) l10n.e2eeEncrypted,
      if (presence != null) presenceLabel(l10n, presence),
      if (!subscription.hideMentionStatus && subscription.userMentions > 0)
        l10n.roomMention
      else if (!subscription.hideMentionStatus &&
          subscription.groupMentions > 0)
        l10n.roomsGroupMention,
      if (count != null) l10n.roomUnread(count),
      if (count == null && entry.hasUnread) l10n.roomNewMessages,
    ].join(', ');
    // Szkic jak `getSubscriptionDraft` w oryginale: pokoju albo któregoś z wątków.
    final drafts = config.drafts?.listDraft(rid);
    Widget tile(ListDraft? draft) => RcRoomTile(
      title: title,
      density: config.density,
      // Zaproszenie (RL-15): koperta zamiast ikony typu, jak `InvitationBadge`.
      icon: subscription.isInvite ? RcIcons.mail : roomTypeIcon(entry),
      titleIcon: draft != null
          ? RcIcons.pencil
          : encrypted
          ? RcIcons.key
          : null,
      presence: status,
      avatarName: config.showAvatars ? _avatarName(entry, parent) : null,
      avatarImage: config.showAvatars
          ? _avatar(
              context,
              config,
              entry,
              peer,
              peerEtag,
              parent == null ? null : (prid!, parentEtag ?? parent.$2),
            )
          : null,
      avatarKind: peer != null
          ? RcAvatarKind.user
          : (entry.room?.teamMain ?? false)
          ? RcAvatarKind.group
          : RcAvatarKind.room,
      preview: extended
          ? draft != null
                ? l10n.roomDraftPreview(draft.text.replaceAll('\n', ' '))
                : lastMessagePreview(
                    l10n,
                    entry,
                    myUserId: config.myId,
                    useRealName: useRealName,
                  )
          : null,
      time: extended
          ? roomListTimeText(l10n, entry.activityAt, now: DateTime.now())
          : null,
      unread: entry.hasUnread || entry.hasMention,
      badge: count == null ? null : '$count',
      badgeVariant: _badgeVariant(subscription),
      selected: selected,
      semanticLabel: draft == null
          ? semantics
          : '$semantics, ${draft.thread ? l10n.roomDraftThread : l10n.roomDraft}',
      onTap: () => config.onOpen(rid),
      onMenu: switch (config.onMenu) {
        final menu? => (anchor, kind) => menu(entry, title, anchor, kind),
        null => null,
      },
      menuLabel: l10n.roomMenuOptions(title),
    );
    return drafts == null
        ? tile(null)
        : ValueListenableBuilder(
            valueListenable: drafts,
            builder: (context, draft, _) => tile(draft),
          );
  }

  static ImageProvider? _avatar(
    BuildContext context,
    _RowConfig config,
    RoomEntry entry,
    String? peer,
    String? changedEtag,
    (String rid, String? etag)? parent,
  ) {
    final size = RcRoomTile.avatarSizeOf(context, config.density);
    final ratio = MediaQuery.devicePixelRatioOf(context);
    if (peer != null) {
      return config.media.userAvatar(
        entry.subscription.name,
        size: size,
        devicePixelRatio: ratio,
        etag: changedEtag,
      );
    }
    // Bez etagu pokój nie ma własnego obrazu (serwer odda SVG z inicjałem).
    final own = changedEtag ?? entry.room?.avatarETag;
    final (rid, etag) = own == null && parent != null
        ? parent
        : (entry.rid, own);
    return etag == null
        ? null
        : config.media.roomAvatar(
            rid,
            size: size,
            devicePixelRatio: ratio,
            etag: etag,
          );
  }

  /// Nazwa, z której serwer rysuje awatar bez zdjęcia (`roomCoordinator.roomName`): login
  /// rozmówcy, nazwa pokoju, a dla dyskusji nazwa pokoju nadrzędnego. Gdy tego nie ma na
  /// liście, nazwa wyświetlana dyskusji.
  static String _avatarName(RoomEntry entry, (String, String?)? parent) {
    final s = entry.subscription;
    if (entry.room?.parentRoomId == null) return s.name;
    return parent?.$1 ?? s.friendlyName ?? s.name;
  }

  /// Kolor plakietki jak w oryginale: wzmianka o mnie, wątki, wzmianka o grupie.
  static RcBadgeVariant _badgeVariant(Subscription s) {
    final mentions = !s.hideMentionStatus;
    if (mentions && s.userMentions > 0) return RcBadgeVariant.danger;
    if (s.unreadThreads.isNotEmpty) return RcBadgeVariant.primary;
    if (mentions && s.groupMentions > 0) return RcBadgeVariant.warning;
    return RcBadgeVariant.secondary;
  }
}

/// Gęstość wierszy listy z preferencji `sidebarViewMode`.
RcRoomTileDensity roomTileDensity(SidebarViewMode mode) => switch (mode) {
  SidebarViewMode.extended => RcRoomTileDensity.extended,
  SidebarViewMode.medium => RcRoomTileDensity.medium,
  SidebarViewMode.condensed => RcRoomTileDensity.condensed,
};

/// Ikona typu pokoju: kanał, grupa prywatna, zespół, dyskusja, rozmowa bezpośrednia.
IconData roomTypeIcon(RoomEntry entry) {
  final room = entry.room;
  final private = entry.type == RoomType.privateGroup;
  if (room?.teamMain ?? false) {
    return private ? RcIcons.teamLock : RcIcons.team;
  }
  if (room?.parentRoomId != null) return RcIcons.discussion;
  return switch (entry.type) {
    RoomType.channel => RcIcons.hash,
    RoomType.privateGroup => RcIcons.hashLock,
    RoomType.direct => (room?.uids.length ?? 0) > 2 ? RcIcons.team : RcIcons.at,
    RoomType.omnichannel => RcIcons.omnichannel,
    RoomType.unknown => RcIcons.balloon,
  };
}

/// Nazwa statusu obecności, np. dla czytnika ekranu.
String presenceLabel(AppLocalizations l10n, UserPresence presence) =>
    switch (presence) {
      UserPresence.online => l10n.roomsPresenceOnline,
      UserPresence.away => l10n.roomsPresenceAway,
      UserPresence.busy => l10n.roomsPresenceBusy,
      UserPresence.offline => l10n.roomsPresenceOffline,
    };

/// Komunikat zamiast listy (pusta, brak wyników, błąd).
class _Message extends StatelessWidget {
  const _Message({required this.text, this.error = false, this.action});

  final String text;
  final bool error;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final m = RcMetrics.of(context);
    final c = RcColors.of(context);
    final button = action;
    return Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.all(m.spacing(16)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Semantics(
              container: true,
              liveRegion: error,
              child: Text(
                text,
                textAlign: TextAlign.center,
                style: RcTypography.of(context).p2.copyWith(
                  color: error ? c.fontDanger : c.fontSecondaryInfo,
                ),
              ),
            ),
            if (button != null) ...[SizedBox(height: m.spacing(8)), button],
          ],
        ),
      ),
    );
  }
}

/// Nagłówek wyników z serwera pod pokojami z listy.
class _FoundHeader extends StatelessWidget {
  const _FoundHeader();

  @override
  Widget build(BuildContext context) =>
      RcRoomGroupHeader(title: context.l10n.roomsSearchServer);
}

/// Wynik spoza listy: osoba, pokój, do którego nie należę, albo ukryty pokój.
class _FoundRow extends StatelessWidget {
  const _FoundRow({required this.item, required this.onOpen, super.key});

  final RoomSearchItem item;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final config = _RowConfig.of(context);
    final useRealName = context.select<RoomListCubit, bool>(
      (cubit) => cubit.state.useRealName,
    );
    final size = RcRoomTile.avatarSizeOf(context, config.density);
    final ratio = MediaQuery.devicePixelRatioOf(context);
    final (title, icon, avatarName, avatar, kind) = switch (item) {
      ServerUserResult(:final user) => (
        user.displayName(useRealName: useRealName),
        RcIcons.at,
        user.username ?? user.id,
        config.media.userAvatar(
          user.username ?? user.id,
          size: size,
          devicePixelRatio: ratio,
        ),
        RcAvatarKind.user,
      ),
      ServerRoomResult(:final room) => (
        (useRealName ? room.friendlyName : null) ?? room.name ?? room.id,
        switch ((room.teamMain, room.type)) {
          (true, RoomType.privateGroup) => RcIcons.teamLock,
          (true, _) => RcIcons.team,
          (_, RoomType.privateGroup) => RcIcons.hashLock,
          _ => RcIcons.hash,
        },
        room.name ?? room.id,
        switch (room.avatarETag) {
          final etag? => config.media.roomAvatar(
            room.id,
            size: size,
            devicePixelRatio: ratio,
            etag: etag,
          ),
          null => null,
        },
        room.teamMain ? RcAvatarKind.group : RcAvatarKind.room,
      ),
      HiddenRoomResult(:final entry) => (
        entry.title(useRealName: useRealName),
        roomTypeIcon(entry),
        entry.subscription.name,
        entry.type == RoomType.direct
            ? config.media.userAvatar(
                entry.subscription.name,
                size: size,
                devicePixelRatio: ratio,
              )
            : switch (entry.room?.avatarETag) {
                final etag? => config.media.roomAvatar(
                  entry.rid,
                  size: size,
                  devicePixelRatio: ratio,
                  etag: etag,
                ),
                null => null,
              },
        entry.type == RoomType.direct
            ? RcAvatarKind.user
            : (entry.room?.teamMain ?? false)
            ? RcAvatarKind.group
            : RcAvatarKind.room,
      ),
    };
    return RcRoomTile(
      title: title,
      density: config.density,
      icon: icon,
      avatarName: config.showAvatars ? avatarName : null,
      avatarImage: config.showAvatars ? avatar : null,
      avatarKind: kind,
      onTap: onOpen,
    );
  }
}

/// Stan szukania na serwerze pod wynikami; liczbę wyników ogłasza czytnik ekranu.
class _SearchStatus extends StatelessWidget {
  const _SearchStatus(this.found, this.count);

  final RoomSearchState found;
  final int count;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = found.loading
        ? l10n.roomsSearchLoading
        : found.failed
        ? l10n.roomsSearchServerFailed
        : null;
    return Semantics(
      container: true,
      liveRegion: true,
      label: found.loading ? text : l10n.roomsSearchCount(count),
      child: ExcludeSemantics(
        child: text == null
            ? const SizedBox.shrink()
            : RcNavScope(
                child: Builder(
                  builder: (context) => Padding(
                    padding: RcMetrics.of(context).groupHeaderPadding,
                    child: Text(
                      text,
                      style: RcTypography.of(context).c1.copyWith(
                        color: RcNavTheme.of(context).colors.fontHint,
                      ),
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}
