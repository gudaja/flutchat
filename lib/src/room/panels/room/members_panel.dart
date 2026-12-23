import 'dart:async';

import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/permissions/room_admin_rules.dart';
import 'package:flutchat/src/room/panels/room/add_members_panel.dart';
import 'package:flutchat/src/room/panels/room_panels.dart';
import 'package:flutchat/src/room/presence_registry.dart';
import 'package:flutchat/src/room/room_cubit.dart';
import 'package:flutchat/src/room/room_scope.dart';
import 'package:flutchat/src/room_info/member_actions.dart';
import 'package:flutchat/src/room_info/panel_parts.dart';
import 'package:flutchat/src/room_info/room_members_cubit.dart';
import 'package:flutchat/src/room_info/room_roles_cubit.dart';
import 'package:flutchat/src/room_info/user_card.dart';
import 'package:flutchat/src/rooms/room_list_pane.dart';
import 'package:flutchat/src/rooms/room_list_top_bar.dart';
import 'package:flutchat/src/session/account.dart';
import 'package:flutchat/src/teams/team_actions.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

/// Treść panelu „Członkowie” (`/pokoj/<rid>/czlonkowie`).
Widget membersPanel(BuildContext context, RoomPanelArgs args) =>
    MembersPanel(key: ValueKey(args.rid), args: args);

/// Członkowie pokoju (`RoomMembers` oryginału): szukanie, filtr obecności, strony po 50,
/// grupy według roli, menu działań przy członku i karta członka w tym samym panelu.
/// W stopce link zaproszenia i dodawanie członków, gdy wolno.
class MembersPanel extends StatefulWidget {
  const MembersPanel({required this.args, super.key});

  final RoomPanelArgs args;

  @override
  State<MembersPanel> createState() => _MembersPanelState();
}

class _MembersPanelState extends State<MembersPanel> {
  late final Account _account = RoomScope.read(context).account;
  late final RoomMembersCubit _cubit = RoomMembersCubit(
    rid: widget.args.rid,
    operations: _account.roomOperations,
    events: _account.realtime.events,
    status: _account.realtime.statusChanges,
  );
  final _search = TextEditingController();
  final _searchFocus = FocusNode(debugLabel: 'Szukaj członków');
  final _scroll = ScrollController();

  /// Członek pokazany na karcie; null: lista.
  RoomMember? _selected;
  final _rowFocus = <String, FocusNode>{};

  late final StreamSubscription<RoomMembersState> _members;
  Set<String> _watched = const {};
  void Function()? _releasePresence;

  @override
  void initState() {
    super.initState();
    // Jak w oryginale lista startuje od dostępnych.
    unawaited(_cubit.setStatusFilter(MemberStatusFilter.online));
    _scroll.addListener(_onScroll);
    _members = _cubit.stream.listen(_watchPresence);
  }

  /// Obecność wszystkich wczytanych członków śledzi panel, nie tylko widoczne wiersze:
  /// wiersz znika przy przewijaniu i pod kartą osoby, a po powrocie stan z chwili
  /// wczytania listy byłby już nieaktualny.
  void _watchPresence(RoomMembersState state) {
    final ids = {for (final member in state.members) member.id};
    if (setEquals(ids, _watched)) return;
    final previous = _releasePresence;
    _releasePresence = _account.presence.watch(
      ids,
      known: {for (final member in state.members) member.id: member.status},
    );
    previous?.call();
    _watched = ids;
  }

  @override
  void dispose() {
    unawaited(_members.cancel());
    _releasePresence?.call();
    unawaited(_cubit.close());
    _search.dispose();
    _searchFocus.dispose();
    _scroll.dispose();
    for (final node in _rowFocus.values) {
      node.dispose();
    }
    super.dispose();
  }

  void _onScroll() {
    final position = _scroll.position;
    if (position.pixels >=
            position.maxScrollExtent - position.viewportDimension &&
        _cubit.state.hasMore &&
        !_cubit.state.loadingMore) {
      unawaited(_cubit.loadMore());
    }
  }

  FocusNode _focus(String id) =>
      _rowFocus[id] ??= FocusNode(debugLabel: 'Członek $id');

  void _show(RoomMember member) => setState(() => _selected = member);

  /// Powrót z karty: fokus na wierszu tego członka.
  void _back() {
    final id = _selected?.id;
    setState(() => _selected = null);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final node = id == null ? null : _rowFocus[id];
      if (node != null && node.context != null) node.requestFocus();
    });
  }

  Future<void> _act(MemberAction action, RoomMember member) async {
    final name = member.user.displayName(
      useRealName: RoomScope.of(context).useRealName,
    );
    if (action == MemberAction.removeFromTeam) {
      final teamId = context.read<RoomCubit>().state.entry?.room?.teamId;
      if (teamId == null) return;
      if (await removeTeamMember(
            context,
            api: _account.teams!,
            teamId: teamId,
            user: member.user,
            name: name,
          ) &&
          mounted) {
        await _cubit.load();
      }
      return;
    }
    if (!await confirmMemberAction(context, action, name) || !mounted) return;
    final roles = context.read<RoomRolesCubit>();
    if (action.role case (final role, final granted)) {
      if (await _cubit.setRole(member, role, granted: granted)) {
        await roles.refresh();
      }
      return;
    }
    if (action == MemberAction.remove) {
      await _cubit.remove(member);
      return;
    }
    try {
      await performMemberAction(
        action: action,
        rid: widget.args.rid,
        member: member,
        operations: _account.roomOperations,
        moderation: _account.moderation!,
      );
      if (action == MemberAction.ban && mounted) await _cubit.load();
    } on RcException catch (error) {
      if (mounted) showActionFailure(context, error);
    }
  }

  Future<void> _menu(BuildContext button, RoomMember member) async {
    final l10n = context.l10n;
    final rules = adminRulesOf(context.read<RoomCubit>().state.rules);
    final actions = memberActions(rules, member, teams: _account.teams != null);
    if (actions.isEmpty) return;
    final box = button.findRenderObject()! as RenderBox;
    final choice = await showRcMenu<MemberAction>(
      context: button,
      semanticLabel: l10n.membersActions(
        member.user.displayName(useRealName: RoomScope.of(context).useRealName),
      ),
      anchorRect: box.localToGlobal(Offset.zero) & box.size,
      sections: [
        RcMenuSection(
          items: [
            for (final action in actions)
              RcMenuItem(
                value: action,
                label: action.label(l10n),
                icon: action.icon,
                danger: action.danger,
              ),
          ],
        ),
      ],
    );
    if (choice != null && mounted) await _act(choice, member);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final selected = _selected;
    if (selected != null) {
      return RcContextualBar(
        title: l10n.roomPanelUser,
        onBack: _back,
        backLabel: l10n.roomPanelBack,
        onClose: widget.args.close,
        closeLabel: l10n.close,
        child: UserCard(
          key: ValueKey(selected.id),
          rid: widget.args.rid,
          userId: selected.id,
          onRemoved: () {
            unawaited(_cubit.load());
            _back();
          },
        ),
      );
    }
    final rules = context.select<RoomCubit, RoomAdminRules>(
      (cubit) => adminRulesOf(cubit.state.rules),
    );
    final m = RcMetrics.of(context);
    final canAdd = rules.canAddMembers;
    final canInvite = rules.canInvite;
    return RcContextualBar(
      title: l10n.roomPanelMembers,
      icon: RcIcons.members,
      onClose: widget.args.close,
      closeLabel: l10n.close,
      footer: canAdd || canInvite
          ? Row(
              children: [
                if (canInvite)
                  Expanded(
                    child: RcButton(
                      expand: true,
                      variant: RcButtonVariant.secondary,
                      size: RcButtonSize.medium,
                      onPressed: () => widget.args.open(
                        RoomPanelIds.addMembers,
                        param: AddMembersPanelParams.invite,
                      ),
                      child: _IconLabel(
                        icon: RcIcons.link,
                        label: l10n.membersInviteLink,
                      ),
                    ),
                  ),
                if (canInvite && canAdd) SizedBox(width: m.spacing(8)),
                if (canAdd)
                  Expanded(
                    child: RcButton(
                      expand: true,
                      size: RcButtonSize.medium,
                      onPressed: () =>
                          widget.args.open(RoomPanelIds.addMembers),
                      child: _IconLabel(
                        icon: RcIcons.userPlus,
                        label: l10n.membersAdd,
                      ),
                    ),
                  ),
              ],
            )
          : null,
      child: BlocConsumer<RoomMembersCubit, RoomMembersState>(
        bloc: _cubit,
        listenWhen: (previous, current) =>
            current.actionFailure != null &&
            previous.actionFailure != current.actionFailure,
        listener: (context, state) {
          showFailure(context, state.actionFailure!);
          _cubit.clearActionFailure();
        },
        builder: (context, state) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.symmetric(
                horizontal: m.spacing(16),
                vertical: m.spacing(16),
              ),
              child: Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: RcSearchField(
                      controller: _search,
                      focusNode: _searchFocus,
                      clearLabel: l10n.membersSearchClear,
                      placeholder: l10n.membersSearch,
                      label: l10n.membersSearch,
                      onChanged: _cubit.setFilter,
                    ),
                  ),
                  SizedBox(width: m.spacing(8)),
                  Expanded(
                    flex: 2,
                    child: SelectField<MemberStatusFilter>(
                      label: l10n.membersStatusFilter,
                      showLabel: false,
                      value: state.statusFilter,
                      options: [
                        (MemberStatusFilter.online, l10n.membersOnline),
                        (MemberStatusFilter.all, l10n.membersAll),
                      ],
                      onChanged: (value) =>
                          unawaited(_cubit.setStatusFilter(value)),
                    ),
                  ),
                ],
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
    RoomMembersState state,
    RoomAdminRules rules,
  ) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    switch (state.status) {
      case PagedStatus.idle || PagedStatus.loading:
        return Center(child: RcLoadingIndicator(label: context.l10n.loading));
      case PagedStatus.failed:
        return Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                state.failure == null
                    ? l10n.membersLoadFailed
                    : failureMessage(l10n, state.failure!),
                style: t.p2.copyWith(color: c.fontDanger),
              ),
              SizedBox(height: m.spacing(12)),
              RcButton(
                variant: RcButtonVariant.secondary,
                size: RcButtonSize.small,
                onPressed: () => unawaited(_cubit.load()),
                child: Text(l10n.retry),
              ),
            ],
          ),
        );
      case PagedStatus.ready:
    }
    if (state.members.isEmpty) {
      return Center(
        child: Text(
          l10n.membersEmpty,
          style: t.p2.copyWith(color: c.fontSecondaryInfo),
        ),
      );
    }
    // Serwer zwraca członków według ról, ale rola nadana z listy zmienia się na miejscu;
    // bez sortowania osoba zostaje między członkami i grupa dzieli się na dwie.
    final members = [
      for (final group in _MemberGroup.values)
        ...state.members.where((m) => _MemberGroup.of(m) == group),
    ];
    final rows = <Object>[];
    _MemberGroup? group;
    for (final member in members) {
      final next = _MemberGroup.of(member);
      if (next != group) {
        group = next;
        rows.add(next);
      }
      rows.add(member);
    }
    final counts = <_MemberGroup, int>{};
    for (final member in state.members) {
      counts.update(_MemberGroup.of(member), (n) => n + 1, ifAbsent: () => 1);
    }
    return ListView.builder(
      controller: _scroll,
      padding: EdgeInsets.symmetric(vertical: m.spacing(16)),
      itemCount: rows.length + 1 + (state.loadingMore ? 1 : 0),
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
                l10n.membersShowing(state.members.length, state.total),
                style: t.p2.copyWith(color: c.fontSecondaryInfo),
              ),
            ),
          );
        }
        if (index > rows.length) {
          return Padding(
            padding: EdgeInsets.all(m.spacing(8)),
            child: Center(
              child: RcLoadingIndicator(label: context.l10n.loading),
            ),
          );
        }
        final row = rows[index - 1];
        if (row is _MemberGroup) {
          return Padding(
            padding: EdgeInsets.fromLTRB(
              m.spacing(24),
              m.spacing(8),
              m.spacing(24),
              m.spacing(4),
            ),
            child: Semantics(
              header: true,
              child: Text(
                '${row.label(l10n)} (${counts[row]})',
                style: t.c2.copyWith(color: c.fontHint),
              ),
            ),
          );
        }
        final member = row as RoomMember;
        return _MemberRow(
          member: member,
          account: _account,
          focusNode: _focus(member.id),
          busy: state.busy.contains(member.id),
          hasActions: memberActions(
            rules,
            member,
            teams: _account.teams != null,
          ).isNotEmpty,
          onOpen: () => _show(member),
          onMenu: (button) => unawaited(_menu(button, member)),
        );
      },
    );
  }
}

/// Grupa listy członków według najważniejszej roli, jak w oryginale.
enum _MemberGroup {
  owners,
  moderators,
  members;

  static _MemberGroup of(RoomMember member) => member.hasRole(RoomRole.owner)
      ? owners
      : member.hasRole(RoomRole.moderator)
      ? moderators
      : members;

  String label(AppLocalizations l10n) => switch (this) {
    owners => l10n.membersGroupOwners,
    moderators => l10n.membersGroupModerators,
    members => l10n.membersGroupMembers,
  };
}

class _IconLabel extends StatelessWidget {
  const _IconLabel({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final m = RcMetrics.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: m.iconSizeSmall),
        SizedBox(width: m.spacing(4)),
        Flexible(child: Text(label, overflow: TextOverflow.ellipsis)),
      ],
    );
  }
}

/// Wiersz członka (`element-czlonka`): awatar 28, status, nazwa i login, menu działań.
class _MemberRow extends StatelessWidget {
  const _MemberRow({
    required this.member,
    required this.account,
    required this.focusNode,
    required this.busy,
    required this.hasActions,
    required this.onOpen,
    required this.onMenu,
  });

  final RoomMember member;
  final Account account;
  final FocusNode focusNode;
  final bool busy;
  final bool hasActions;
  final VoidCallback onOpen;
  final void Function(BuildContext button) onMenu;

  @override
  Widget build(BuildContext context) {
    final scope = RoomScope.of(context);
    final user = member.user;
    final name = user.displayName(useRealName: scope.useRealName);
    final username = user.username;
    // Kropka zmienia się na żywo; lista od serwera daje tylko stan z chwili wczytania.
    return LivePresence(
      registry: account.presence,
      userId: member.id,
      initial: member.status,
      builder: (context, live) => _row(context, name, username, live!),
    );
  }

  Widget _row(
    BuildContext context,
    String name,
    String? username,
    UserPresence status,
  ) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final presence = presenceLabel(l10n, status);
    return Row(
      children: [
        Expanded(
          child: RcTapTarget(
            onTap: onOpen,
            focusNode: focusNode,
            semanticLabel: '$name, $presence',
            builder: (context, state) => Container(
              constraints: BoxConstraints(minHeight: m.memberRowHeight),
              color: state.hovered || state.focused ? c.surfaceHover : null,
              padding: EdgeInsets.symmetric(horizontal: m.spacing(24)),
              child: Row(
                children: [
                  RcAvatar(
                    name: username ?? name,
                    size: m.memberAvatar,
                    image: username == null
                        ? null
                        : account.media.userAvatar(
                            username,
                            size: m.memberAvatar,
                            devicePixelRatio: MediaQuery.devicePixelRatioOf(
                              context,
                            ),
                          ),
                  ),
                  SizedBox(width: m.spacing(8)),
                  RcStatusBullet(status: rcPresence(status)),
                  SizedBox(width: m.spacing(8)),
                  Flexible(
                    child: Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: t.p2m.copyWith(color: c.fontDefault),
                    ),
                  ),
                  if (username != null && username != name) ...[
                    SizedBox(width: m.spacing(4)),
                    Flexible(
                      child: Text(
                        '($username)',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: t.p2.copyWith(color: c.fontHint),
                      ),
                    ),
                  ],
                ],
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
        else if (hasActions)
          Padding(
            padding: EdgeInsetsDirectional.only(end: m.spacing(16)),
            child: Builder(
              builder: (button) => RcIconButton(
                icon: RcIcons.kebab,
                size: RcIconButtonSize.small,
                semanticLabel: l10n.membersActions(name),
                onPressed: () => onMenu(button),
              ),
            ),
          ),
      ],
    );
  }
}
