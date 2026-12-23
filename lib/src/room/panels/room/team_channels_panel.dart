import 'dart:async';

import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/app/routes.dart';
import 'package:flutchat/src/permissions/team_rules.dart';
import 'package:flutchat/src/room/panels/room_panel.dart';
import 'package:flutchat/src/room/room_cubit.dart';
import 'package:flutchat/src/room/room_scope.dart';
import 'package:flutchat/src/room_create/create_dialogs.dart';
import 'package:flutchat/src/room_info/panel_parts.dart';
import 'package:flutchat/src/rooms/room_list_cubit.dart';
import 'package:flutchat/src/session/account.dart';
import 'package:flutchat/src/teams/add_existing_dialog.dart';
import 'package:flutchat/src/teams/team_changes.dart';
import 'package:flutchat/src/teams/team_channels_cubit.dart';
import 'package:flutchat/src/teams/team_texts.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

/// Treść panelu „Kanały zespołu” (`/pokoj/<rid>/kanaly-zespolu`) w głównym pokoju zespołu.
Widget teamChannelsPanel(BuildContext context, RoomPanelArgs args) {
  final teamId = context.read<RoomCubit>().state.entry?.room?.teamId;
  if (teamId == null) return const SizedBox.shrink();
  return TeamChannelsPanel(key: ValueKey(teamId), args: args, teamId: teamId);
}

/// Kanały zespołu (`TeamsChannels` oryginału): szukanie, filtr wszystkie / automatyczne
/// dołączanie, strony po 25, wejście do kanału (albo jego podgląd z dołączeniem), menu
/// przy kanale (autoJoin, wyjęcie z zespołu, usunięcie) i w stopce „Dodaj istniejące”
/// i „Utwórz nowy”. Każda akcja tylko z uprawnieniem w głównym pokoju zespołu. Zmiany
/// innych osób przychodzą zdarzeniami ([teamChannelChanges]).
class TeamChannelsPanel extends StatefulWidget {
  const TeamChannelsPanel({
    required this.args,
    required this.teamId,
    super.key,
  });

  final RoomPanelArgs args;
  final String teamId;

  @override
  State<TeamChannelsPanel> createState() => _TeamChannelsPanelState();
}

enum _ChannelAction { autoJoin, remove, delete }

class _TeamChannelsPanelState extends State<TeamChannelsPanel> {
  late final Account _account = RoomScope.read(context).account;
  late final TeamChannelsCubit? _cubit = switch (_account.teams) {
    final api? => TeamChannelsCubit(
      teamId: widget.teamId,
      api: api,
      deleteRoom: switch (_account.moderation) {
        final moderation? => moderation.deleteRoom,
        null => null,
      },
      changes: teamChannelChanges(
        teamId: widget.teamId,
        room: context.read<RoomCubit>(),
        rooms: _account.data.rooms,
      ),
    )..load(),
    null => null,
  };
  final _search = TextEditingController();
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
  }

  @override
  void dispose() {
    unawaited(_cubit?.close());
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _onScroll() {
    final cubit = _cubit;
    if (cubit == null) return;
    final position = _scroll.position;
    if (position.pixels >=
            position.maxScrollExtent - position.viewportDimension &&
        cubit.state.hasMore &&
        !cubit.state.loadingMore) {
      unawaited(cubit.loadMore());
    }
  }

  TeamChannelRules _rules(RoomCubit cubit) {
    final rules = cubit.state.rules;
    return TeamChannelRules(
      me: rules.me,
      mainRoles: rules.entry?.subscription.roles ?? const [],
      permissions: rules.permissions,
    );
  }

  /// Moje role w kanale zespołu, gdy do niego należę (do prawa usunięcia kanału).
  List<String> _roomRoles(String rid) =>
      context.read<RoomListCubit>().state.entry(rid)?.subscription.roles ??
      const [];

  Future<void> _menu(BuildContext button, TeamRoom room) async {
    final l10n = context.l10n;
    final rules = _rules(context.read<RoomCubit>());
    final box = button.findRenderObject()! as RenderBox;
    final choice = await showRcMenu<_ChannelAction>(
      context: button,
      semanticLabel: l10n.teamChannelsActions(room.title),
      anchorRect: box.localToGlobal(Offset.zero) & box.size,
      sections: [
        RcMenuSection(
          items: [
            if (rules.canSetAutoJoin)
              RcMenuItem(
                value: _ChannelAction.autoJoin,
                label: l10n.teamChannelsAutoJoin,
                icon: room.private ? RcIcons.hashLock : RcIcons.hash,
                selected: room.autoJoin,
              ),
            if (rules.canRemove)
              RcMenuItem(
                value: _ChannelAction.remove,
                label: l10n.teamChannelsRemove,
                icon: RcIcons.cross,
                danger: true,
              ),
            if (_account.moderation != null &&
                rules.canDelete(room, roomRoles: _roomRoles(room.id)))
              RcMenuItem(
                value: _ChannelAction.delete,
                label: l10n.teamChannelsDelete,
                icon: RcIcons.trash,
                danger: true,
              ),
          ],
        ),
      ],
    );
    if (choice != null && mounted) await _act(choice, room);
  }

  Future<void> _act(_ChannelAction action, TeamRoom room) async {
    final l10n = context.l10n;
    final cubit = _cubit!;
    switch (action) {
      case _ChannelAction.autoJoin:
        await cubit.setAutoJoin(room, autoJoin: !room.autoJoin);
      case _ChannelAction.remove:
        if (await confirmAction(
          context,
          title: l10n.teamChannelsRemoveTitle,
          body: l10n.teamChannelsRemoveBody(room.title),
          confirm: l10n.teamChannelsRemove,
        )) {
          await cubit.remove(room);
        }
      case _ChannelAction.delete:
        if (await confirmAction(
          context,
          title: l10n.teamChannelsDeleteTitle,
          body: l10n.teamChannelsDeleteBody(room.title),
          confirm: l10n.teamChannelsDelete,
        )) {
          await cubit.delete(room);
        }
    }
  }

  Future<void> _addExisting() async {
    final api = _account.teams;
    if (api == null) return;
    final ids = await showAddExistingChannels(
      context,
      account: _account,
      api: api,
    );
    if (ids != null && ids.isNotEmpty) await _cubit?.addRooms(ids);
  }

  Future<void> _create() async {
    final l10n = context.l10n;
    final roles =
        context.read<RoomCubit>().state.entry?.subscription.roles ?? const [];
    final rid = await showRcModal<String>(
      context: context,
      builder: (_) => CreateRoomDialog(
        account: _account,
        teamId: widget.teamId,
        teamRoles: roles,
      ),
    );
    // Jak w oryginale: nowy kanał zostaje w panelu, bez przejścia do niego.
    if (rid == null || !mounted) return;
    showNotice(context, l10n.teamChannelsCreated);
    await _cubit?.refresh();
  }

  void _onState(BuildContext context, TeamChannelsState state) {
    final l10n = context.l10n;
    final cubit = _cubit!;
    if (state.actionFailure case final failure?) {
      showNotice(context, teamFailureMessage(l10n, failure));
      cubit.clearActionFailure();
    }
    if (state.notice case final notice?) {
      final name = state.noticeRoom ?? '';
      showNotice(context, switch (notice) {
        TeamChannelsNotice.added => l10n.teamChannelsAdded,
        TeamChannelsNotice.removed => l10n.teamChannelsRemoved(name),
        TeamChannelsNotice.deleted => l10n.teamChannelsDeleted(name),
        TeamChannelsNotice.autoJoinOn => l10n.teamChannelsAutoJoinOn(name),
        TeamChannelsNotice.autoJoinOff => l10n.teamChannelsAutoJoinOff(name),
      });
      cubit.clearNotice();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final m = RcMetrics.of(context);
    final rules = context.select<RoomCubit, TeamChannelRules>(_rules);
    final cubit = _cubit;
    final canAdd = cubit != null && rules.canAddExisting;
    final canCreate = cubit != null && rules.canCreate;
    return RcContextualBar(
      title: l10n.roomPanelTeamChannels,
      icon: RcIcons.hash,
      onClose: widget.args.close,
      closeLabel: l10n.close,
      footer: canAdd || canCreate
          ? Row(
              children: [
                if (canAdd)
                  Expanded(
                    child: RcButton(
                      expand: true,
                      variant: RcButtonVariant.secondary,
                      size: RcButtonSize.medium,
                      onPressed: () => unawaited(_addExisting()),
                      child: Text(
                        l10n.teamChannelsAddExisting,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                if (canAdd && canCreate) SizedBox(width: m.spacing(8)),
                if (canCreate)
                  Expanded(
                    child: RcButton(
                      expand: true,
                      size: RcButtonSize.medium,
                      onPressed: () => unawaited(_create()),
                      child: Text(
                        l10n.teamChannelsCreate,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
              ],
            )
          : null,
      child: cubit == null
          ? _Message(text: l10n.teamChannelsLoadFailed, danger: true)
          : BlocConsumer<TeamChannelsCubit, TeamChannelsState>(
              bloc: cubit,
              listenWhen: (previous, current) =>
                  (current.actionFailure != null &&
                      previous.actionFailure != current.actionFailure) ||
                  (current.notice != null && previous.notice != current.notice),
              listener: _onState,
              builder: (context, state) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: EdgeInsets.all(m.spacing(16)),
                    child: _Filters(
                      search: RcSearchField(
                        controller: _search,
                        clearLabel: l10n.teamChannelsSearchClear,
                        placeholder: l10n.teamChannelsSearch,
                        label: l10n.teamChannelsSearch,
                        onChanged: cubit.setFilter,
                      ),
                      filter: SelectField<TeamRoomFilter>(
                        label: l10n.teamChannelsFilter,
                        showLabel: false,
                        value: state.type,
                        options: [
                          (TeamRoomFilter.all, l10n.teamChannelsAll),
                          (TeamRoomFilter.autoJoin, l10n.teamChannelsAutoJoin),
                        ],
                        onChanged: (value) => unawaited(cubit.setType(value)),
                      ),
                    ),
                  ),
                  const RcDivider(),
                  Expanded(child: _list(context, state, rules)),
                ],
              ),
            ),
    );
  }

  Widget _list(
    BuildContext context,
    TeamChannelsState state,
    TeamChannelRules rules,
  ) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final cubit = _cubit!;
    switch (state.status) {
      case PagedStatus.idle || PagedStatus.loading:
        return Center(
          child: Semantics(
            label: l10n.teamChannelsLoading,
            child: RcLoadingIndicator(label: context.l10n.loading),
          ),
        );
      case PagedStatus.failed:
        return Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: EdgeInsets.symmetric(horizontal: m.spacing(24)),
                child: Text(
                  state.failure == null
                      ? l10n.teamChannelsLoadFailed
                      : teamFailureMessage(l10n, state.failure!),
                  textAlign: TextAlign.center,
                  style: t.p2.copyWith(color: c.fontDanger),
                ),
              ),
              SizedBox(height: m.spacing(12)),
              RcButton(
                variant: RcButtonVariant.secondary,
                size: RcButtonSize.small,
                onPressed: () => unawaited(cubit.load()),
                child: Text(l10n.retry),
              ),
            ],
          ),
        );
      case PagedStatus.ready:
    }
    if (state.rooms.isEmpty) return _Message(text: l10n.teamChannelsEmpty);
    return ListView.builder(
      controller: _scroll,
      padding: EdgeInsets.symmetric(vertical: m.spacing(16)),
      itemCount: state.rooms.length + 1 + (state.loadingMore ? 1 : 0),
      itemBuilder: (context, index) {
        if (index == 0) {
          return Padding(
            padding: EdgeInsets.fromLTRB(
              m.spacing(24),
              0,
              m.spacing(24),
              m.spacing(8),
            ),
            child: Semantics(
              container: true,
              liveRegion: true,
              child: Text(
                l10n.teamChannelsShowing(state.rooms.length, state.total),
                style: t.p2.copyWith(color: c.fontSecondaryInfo),
              ),
            ),
          );
        }
        if (index > state.rooms.length) {
          return Padding(
            padding: EdgeInsets.all(m.spacing(8)),
            child: Center(
              child: RcLoadingIndicator(label: context.l10n.loading),
            ),
          );
        }
        final room = state.rooms[index - 1];
        return TeamChannelRow(
          room: room,
          account: _account,
          busy: state.busy.contains(room.id),
          hasMenu:
              rules.canSetAutoJoin ||
              rules.canRemove ||
              (_account.moderation != null &&
                  rules.canDelete(room, roomRoles: _roomRoles(room.id))),
          onOpen: () => context.go(Routes.room(room.id)),
          onMenu: (button) => unawaited(_menu(button, room)),
        );
      },
    );
  }
}

/// Szukanie i filtr w jednym rzędzie, przy powiększonym tekście jedno pod drugim. Filtr ma
/// szerokość swojego tekstu (najwyżej połowę rzędu), szukanie bierze resztę: przy 320 px
/// stały podział ucinał „Wszystkie”.
class _Filters extends StatelessWidget {
  const _Filters({required this.search, required this.filter});

  final Widget search;
  final Widget filter;

  @override
  Widget build(BuildContext context) {
    final m = RcMetrics.of(context);
    if (MediaQuery.textScalerOf(context).scale(1) > 1.5) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          search,
          SizedBox(height: m.spacing(8)),
          filter,
        ],
      );
    }
    return LayoutBuilder(
      builder: (context, box) => Row(
        children: [
          Expanded(child: search),
          SizedBox(width: m.spacing(8)),
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: box.maxWidth / 2),
            child: IntrinsicWidth(child: filter),
          ),
        ],
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.text, this.danger = false});

  final String text;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    return Center(
      child: Padding(
        padding: EdgeInsets.all(m.spacing(24)),
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: RcTypography.of(context).p2
              .copyWith(color: danger ? c.fontDanger : c.fontSecondaryInfo),
        ),
      ),
    );
  }
}

/// Wiersz kanału zespołu (`TeamsChannelItem`): awatar, ikona typu, nazwa, znacznik
/// automatycznego dołączania i menu akcji.
class TeamChannelRow extends StatelessWidget {
  const TeamChannelRow({
    required this.room,
    required this.account,
    required this.busy,
    required this.hasMenu,
    required this.onOpen,
    required this.onMenu,
    super.key,
  });

  final TeamRoom room;
  final Account account;
  final bool busy;
  final bool hasMenu;
  final VoidCallback onOpen;
  final void Function(BuildContext button) onMenu;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final kind = room.private
        ? l10n.teamChannelPrivate
        : l10n.teamChannelPublic;
    return Row(
      children: [
        Expanded(
          child: RcTapTarget(
            onTap: onOpen,
            semanticLabel: [
              room.title,
              kind,
              if (room.autoJoin) l10n.teamChannelsAutoJoin,
            ].join(', '),
            // Etykieta wiersza mówi wszystko; tekst w środku by ją powtarzał.
            builder: (context, state) => ExcludeSemantics(
              child: Container(
                constraints: BoxConstraints(minHeight: m.memberRowHeight),
                color: state.hovered || state.focused ? c.surfaceHover : null,
                padding: EdgeInsets.symmetric(
                  horizontal: m.spacing(24),
                  vertical: m.spacing(4),
                ),
                child: LayoutBuilder(
                  builder: (context, box) => Row(
                    children: [
                      RcAvatar(
                        name: room.name,
                        size: m.memberAvatar,
                        image: room.avatarETag == null
                            ? null
                            : account.media.roomAvatar(
                                room.id,
                                size: m.memberAvatar,
                                devicePixelRatio: MediaQuery.devicePixelRatioOf(
                                  context,
                                ),
                                etag: room.avatarETag,
                              ),
                      ),
                      SizedBox(width: m.spacing(8)),
                      Icon(
                        room.private ? RcIcons.hashLock : RcIcons.hash,
                        size: m.iconSizeSmall,
                        color: c.fontSecondaryInfo,
                      ),
                      SizedBox(width: m.spacing(4)),
                      Flexible(
                        child: Text(
                          room.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: t.p2m.copyWith(color: c.fontDefault),
                        ),
                      ),
                      if (room.autoJoin) ...[
                        SizedBox(width: m.spacing(8)),
                        // Nazwa bierze resztę; znacznik skraca się dopiero powyżej połowy
                        // wiersza, a nie zawsze do połowy wolnego miejsca.
                        ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: box.maxWidth / 2,
                          ),
                          child: RcTag(label: l10n.teamChannelsAutoJoinTag),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        if (busy)
          Padding(
            padding: EdgeInsetsDirectional.only(end: m.spacing(16)),
            child: SizedBox.square(
              dimension: m.iconSize,
              child: RcLoadingIndicator(label: context.l10n.loading),
            ),
          )
        else if (hasMenu)
          Padding(
            padding: EdgeInsetsDirectional.only(end: m.spacing(16)),
            child: Builder(
              builder: (button) => RcIconButton(
                icon: RcIcons.kebab,
                size: RcIconButtonSize.small,
                semanticLabel: l10n.teamChannelsActions(room.title),
                onPressed: () => onMenu(button),
              ),
            ),
          ),
      ],
    );
  }
}
