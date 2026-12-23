import 'dart:async';

import 'package:flutchat/src/app/failures.dart';
import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/app/routes.dart';
import 'package:flutchat/src/e2ee/e2ee_cubit.dart';
import 'package:flutchat/src/e2ee/screens/e2ee_room.dart';
import 'package:flutchat/src/permissions/live_menu.dart';
import 'package:flutchat/src/permissions/room_rules.dart';
import 'package:flutchat/src/room/panels/room_panels.dart';
import 'package:flutchat/src/room/room_cubit.dart';
import 'package:flutchat/src/rooms/room_list_cubit.dart';
import 'package:flutchat/src/rooms/room_list_pane.dart';
import 'package:flutchat/src/rooms/room_list_top_bar.dart';
import 'package:flutchat/src/session/account.dart';
import 'package:flutchat/src/teams/team_parent_link.dart';
import 'package:flutchat/src/uikit/app_action_menus.dart';
import 'package:flutchat/src/video_conf/video_conf_rules.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_e2ee/rc_e2ee.dart';
import 'package:rc_ui/rc_ui.dart';

/// Ile akcji paneli mieści się w nagłówku szerokiego okna; reszta w menu „więcej”
/// (`useRoomToolboxActions` w oryginale).
const _visibleActions = 6;

/// Treść menu „więcej” dla jednego stanu pokoju.
typedef _MoreMenu = ({
  RoomRules rules,
  List<RoomPanel> hidden,
  List<AppActionButton> apps,
  ({bool encrypted, String name, String rid, bool toggle, bool resetKey})? e2ee,
});

/// Nagłówek pokoju z [RoomCubit] jak w oryginale: gwiazdka ulubionych, ikona typu albo
/// obecność rozmówcy, nazwa, temat i akcje paneli bocznych.
///
/// Od `RcBreakpoints.lg` pierwsze akcje stoją w nagłówku, a reszta jest w menu „więcej”;
/// na węższym oknie wszystkie są w menu. [onPanel] dostaje też węzeł fokusu przycisku,
/// który otworzył panel (po zamknięciu panelu fokus tam wraca).
class RoomHeaderBar extends StatefulWidget {
  const RoomHeaderBar({
    required this.account,
    required this.panels,
    required this.onPanel,
    this.activePanel,
    super.key,
  });

  final Account account;
  final List<RoomPanel> panels;
  final void Function(RoomPanel panel, FocusNode opener) onPanel;

  /// Id otwartego panelu: jego przycisk jest wciśnięty.
  final String? activePanel;

  @override
  State<RoomHeaderBar> createState() => _RoomHeaderBarState();
}

class _RoomHeaderBarState extends State<RoomHeaderBar> {
  final _nodes = <String, FocusNode>{};
  final _moreNode = FocusNode(debugLabel: 'Więcej akcji pokoju');

  FocusNode _node(String id) =>
      _nodes[id] ??= FocusNode(debugLabel: 'Akcja pokoju $id');

  /// Przyciski aplikacji i dostępność rozmów zmieniają się niezależnie od pokoju.
  final _changes = <StreamSubscription<Object?>>[];

  /// Stan kluczy E2EE: od niego zależy akcja szyfrowania pokoju.
  E2eState? _e2eeState;
  StreamSubscription<E2eeStatus>? _e2ee;

  @override
  void initState() {
    super.initState();
    void rebuild(Object? _) {
      if (mounted) setState(() {});
    }

    if (widget.account.appActions case final apps?) {
      _changes.add(apps.stream.listen(rebuild));
    }
    if (widget.account.videoConf case final calls?) {
      _changes.add(calls.stream.listen(rebuild));
    }
    final e2ee = widget.account.e2ee;
    _e2eeState = e2ee?.state.state;
    _e2ee = e2ee?.stream.listen((status) {
      if (status.state != _e2eeState) setState(() => _e2eeState = status.state);
    });
  }

  @override
  void dispose() {
    for (final change in _changes) {
      unawaited(change.cancel());
    }
    unawaited(_e2ee?.cancel());
    for (final node in _nodes.values) {
      node.dispose();
    }
    _moreNode.dispose();
    super.dispose();
  }

  /// Pozycje menu „więcej” dla bieżącego stanu: panele poza nagłówkiem (pierwsze
  /// [shownCount] stoją w nagłówku), przyciski aplikacji i szyfrowanie pokoju.
  _MoreMenu? _moreMenu(BuildContext context, int shownCount) {
    final rules = context.read<RoomCubit>().state.rules;
    final entry = rules.entry;
    if (entry == null) return null;
    final settings = context.read<RoomListCubit>().state.settings;
    final e2ee = widget.account.e2ee;
    final e2eeState = _e2eeState;
    final toggle =
        e2ee != null &&
        canToggleRoomEncryption(
          rules: rules,
          settings: settings,
          e2ee: e2eeState,
        );
    // Reset klucza pokoju (NAP-25) jest w oknie wyłączania, także przy wymuszonym szyfrowaniu.
    final resetKey =
        e2ee != null &&
        canResetRoomKey(
          rules: rules,
          settings: settings,
          e2ee: e2eeState,
          roomState: e2ee.roomState(entry.rid),
        );
    final useRealName = context.read<RoomCubit>().state.useRealName;
    return (
      rules: rules,
      hidden: headerRoomPanels(widget.panels, rules).skip(shownCount).toList(),
      apps: roomAppActions(widget.account, rules, AppActionContext.roomAction),
      e2ee: toggle || resetKey
          ? (
              encrypted: entry.room?.encrypted ?? false,
              name: entry.title(useRealName: useRealName),
              rid: entry.rid,
              toggle: toggle,
              resetKey: resetKey,
            )
          : null,
    );
  }

  List<RcMenuSection<Object>> _moreSections(_MoreMenu? menu) {
    if (menu == null) return const [];
    final l10n = context.l10n;
    final sections = <RoomPanelSection, List<RoomPanel>>{};
    for (final panel in menu.hidden) {
      (sections[panel.section] ??= []).add(panel);
    }
    final e2ee = menu.e2ee;
    return [
      for (final group in sections.values)
        RcMenuSection(
          items: [
            for (final panel in group)
              RcMenuItem(
                value: panel,
                label: panel.label(l10n),
                icon: panel.icon,
              ),
          ],
        ),
      // Jak w oryginale przyciski aplikacji są w menu „więcej”, w osobnej grupie.
      if (menu.apps.isNotEmpty)
        appActionsSection(l10n, widget.account, menu.apps),
      // Szyfrowanie pokoju (`useE2EERoomAction`): akcja, nie panel.
      if (e2ee != null)
        RcMenuSection(
          items: [
            RcMenuItem(
              value: e2ee,
              label: e2ee.encrypted ? l10n.e2eeDisable : l10n.e2eeEnable,
              icon: RcIcons.key,
            ),
          ],
        ),
    ];
  }

  /// Menu „więcej”; pozycje liczone od nowa przy zmianie pokoju, uprawnień, aplikacji
  /// i stanu szyfrowania, także w otwartym menu.
  Future<void> _showMore(BuildContext button, int shownCount) async {
    final l10n = context.l10n;
    final rid = context.read<RoomCubit>().state.rules.entry?.rid;
    if (rid == null) return;
    final live = LiveMenuSections<Object>(
      () => mounted ? _moreSections(_moreMenu(context, shownCount)) : const [],
      [
        context.read<RoomCubit>().stream,
        widget.account.permissions.stream,
        if (widget.account.appActions case final apps?) apps.stream,
        if (widget.account.e2ee case final e2ee?) e2ee.stream,
      ],
    );
    final Object? choice;
    try {
      choice = await showRcMenu<Object>(
        context: button,
        semanticLabel: l10n.roomPanelMore,
        sections: live.value,
        live: live,
      );
    } finally {
      live.dispose();
    }
    if (!mounted) return;
    switch (choice) {
      case final RoomPanel panel:
        widget.onPanel(panel, _moreNode);
      case final AppActionButton app:
        unawaited(widget.account.uiKitViews?.actionButton(app, rid: rid));
      case (
            encrypted: final bool encrypted,
            name: final String name,
            rid: final String rid,
            toggle: final bool toggle,
            resetKey: final bool resetKey,
          )
          when widget.account.e2ee != null:
        await toggleRoomEncryption(
          context,
          cubit: widget.account.e2ee!,
          rid: rid,
          roomName: name,
          encrypted: encrypted,
          canDisable: toggle,
          canResetKey: resetKey,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final (rules, presence, useRealName) = context
        .select<RoomCubit, (RoomRules, UserPresence?, bool)>(
          (cubit) => (
            cubit.state.rules,
            cubit.state.peerPresence,
            cubit.state.useRealName,
          ),
        );
    final entry = rules.entry;
    // Podgląd pokoju spoza listy ma własny nagłówek.
    final unavailable = context.select<RoomCubit, bool>(
      (cubit) => cubit.state.status == RoomStatus.unavailable,
    );
    if (unavailable) return const SizedBox.shrink();
    if (entry == null) return const RcRoomHeader(title: '');
    // Opuszczony pokój (ARC-09): tylko panele działające na danych z urządzenia, bez
    // ulubionych, rozmów, aplikacji i pokoju nadrzędnego (wszystko to pyta serwer).
    if (rules.isLeft) {
      return RcRoomHeader(
        title: entry.title(useRealName: useRealName),
        icon: roomTypeIcon(entry),
        actions: [
          for (final panel in headerRoomPanels(widget.panels, rules))
            RcIconButton(
              icon: panel.icon,
              semanticLabel: panel.label(l10n),
              active: panel.id == widget.activePanel,
              focusNode: _node(panel.id),
              onPressed: () => widget.onPanel(panel, _node(panel.id)),
            ),
        ],
      );
    }
    final favorite = entry.subscription.favorite;
    final actions = headerRoomPanels(widget.panels, rules);
    final shown = RcContextualBarLayout.besideContent(context)
        ? actions.take(_visibleActions).toList()
        : const <RoomPanel>[];
    final more = _moreMenu(context, shown.length)!;
    final hidden = more.hidden;
    final calls = widget.account.videoConf;
    final call = calls == null ? null : videoCallAction(calls.state, rules);
    final parentRid = entry.room?.parentRoomId;
    final teamId = entry.room?.teamMain ?? true ? null : entry.room?.teamId;
    final teams = widget.account.teams;
    final settings = context.select<RoomListCubit, ServerSettings>(
      (cubit) => cubit.state.settings,
    );
    final encrypted = isEncryptedRoom(entry, settings);
    final parent = parentRid != null
        ? _ParentLink(rid: parentRid, useRealName: useRealName)
        : teamId != null && teams != null
        ? TeamParentLink(api: teams, teamId: teamId)
        : null;
    return RcRoomHeader(
      title: entry.title(useRealName: useRealName),
      // Klucz zaraz za nazwą (i pokojem nadrzędnym), jak `Encrypted` w oryginale.
      parent: encrypted
          ? Row(
              mainAxisSize: MainAxisSize.min,
              spacing: RcMetrics.of(context).spacing(8),
              // Długa nazwa zespołu albo pokoju nadrzędnego skraca się, klucz zostaje.
              children: [
                if (parent != null) Flexible(child: parent),
                const E2eeRoomIndicator(),
              ],
            )
          : parent,
      leading: [
        // Jak `Favorite` oryginału: żółta pełna gwiazdka, bez `Favorite_Rooms` nie ma jej.
        if (settings.flag('Favorite_Rooms', orElse: true))
          RcIconButton(
            icon: favorite ? RcIcons.starFilled : RcIcons.star,
            semanticLabel: favorite
                ? l10n.roomFavoriteRemove
                : l10n.roomFavoriteAdd,
            iconColor: favorite
                ? RcColors.of(context).statusFontOnWarning
                : null,
            onPressed: () => unawaited(
              _setFavorite(context, entry.rid, favorite: !favorite),
            ),
          ),
      ],
      icon: roomTypeIcon(entry),
      presence: presence == null ? null : rcPresence(presence),
      presenceLabel: presence == null ? null : presenceLabel(l10n, presence),
      topic: entry.room?.topic,
      actions: [
        // Jak `featured` w oryginale: rozmowa zawsze w nagłówku, przed panelami.
        if (call != null && calls != null)
          RcIconButton(
            icon: RcIcons.video,
            semanticLabel: l10n.uiKitVideoConference,
            onPressed: call == VideoCallAction.allowed
                ? () => unawaited(calls.requestStart(entry.rid))
                : null,
          ),
        for (final panel in shown)
          RcIconButton(
            icon: panel.icon,
            semanticLabel: panel.label(l10n),
            active: panel.id == widget.activePanel,
            focusNode: _node(panel.id),
            badge: panel.badge?.call(context, rules),
            onPressed: () => widget.onPanel(panel, _node(panel.id)),
          ),
        if (hidden.isNotEmpty || more.apps.isNotEmpty || more.e2ee != null)
          Builder(
            builder: (button) => RcIconButton(
              icon: RcIcons.kebab,
              semanticLabel: l10n.roomPanelMore,
              focusNode: _moreNode,
              // Plakietka schowanej akcji (np. nieprzeczytane wątki) przechodzi na menu.
              badge: hidden
                  .map((panel) => panel.badge?.call(context, rules))
                  .nonNulls
                  .firstOrNull,
              onPressed: () => unawaited(_showMore(button, shown.length)),
            ),
          ),
      ],
    );
  }

  Future<void> _setFavorite(
    BuildContext context,
    String rid, {
    required bool favorite,
  }) async {
    try {
      await widget.account.data.rooms.setFavorite(rid, favorite: favorite);
    } on RcException catch (error) {
      if (!context.mounted) return;
      final text = failureMessage(context.l10n, Failure.fromRc(error));
      ScaffoldMessenger.maybeOf(context)
          ?.showSnackBar(SnackBar(content: Text(text)));
    }
  }
}

/// Pokój nadrzędny dyskusji; nazwa z listy pokoi, a gdy go tam nie ma, sam opis.
class _ParentLink extends StatelessWidget {
  const _ParentLink({required this.rid, required this.useRealName});

  final String rid;
  final bool useRealName;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final name = context.select<RoomListCubit, String?>(
      (cubit) => cubit.state.rooms
          .where((room) => room.rid == rid)
          .firstOrNull
          ?.title(useRealName: useRealName),
    );
    return RcTag(
      label: name ?? l10n.discussionParent,
      semanticLabel: name == null ? null : l10n.discussionParentLink(name),
      onPressed: () => context.go(Routes.room(rid)),
    );
  }
}
