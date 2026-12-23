import 'dart:async';

import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/app/routes.dart';
import 'package:flutchat/src/permissions/room_rules.dart';
import 'package:flutchat/src/room/presence_registry.dart';
import 'package:flutchat/src/room/room_cubit.dart';
import 'package:flutchat/src/room/room_scope.dart';
import 'package:flutchat/src/room_info/member_actions.dart';
import 'package:flutchat/src/room_info/panel_parts.dart';
import 'package:flutchat/src/room_info/room_roles_cubit.dart';
import 'package:flutchat/src/rooms/room_list_pane.dart';
import 'package:flutchat/src/rooms/room_list_peers.dart';
import 'package:flutchat/src/rooms/room_list_top_bar.dart';
import 'package:flutchat/src/session/account.dart';
import 'package:flutchat/src/teams/team_actions.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

/// Karta użytkownika w panelu pokoju (`UserInfo` oryginału): awatar, nazwa, status, role,
/// akcje (napisz, wspomnij, menu z rolami, wyciszeniem, ignorowaniem, usunięciem, banem,
/// blokadą i zgłoszeniem) oraz opis i czas lokalny.
///
/// Użytkownika wskazuje [username] albo [userId]. Akcje zależą od uprawnień w pokoju
/// z [RoomCubit]; role w pokoju są z [RoomRolesCubit], gdy jest w drzewie.
class UserCard extends StatefulWidget {
  const UserCard({
    required this.rid,
    this.username,
    this.userId,
    this.onRemoved,
    super.key,
  }) : assert(username != null || userId != null);

  final String rid;
  final String? username;
  final String? userId;

  /// Użytkownik usunięty albo zbanowany w pokoju (np. powrót do listy członków).
  final VoidCallback? onRemoved;

  @override
  State<UserCard> createState() => _UserCardState();
}

enum _Extra { block, unblock, report }

class _UserCardState extends State<UserCard> {
  late final RoomScopeData _scope = RoomScope.read(context);
  Account get _account => _scope.account;
  UserInfo? _info;
  RcException? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final moderation = _account.moderation;
    if (moderation == null) return;
    setState(() => _error = null);
    try {
      final info = await moderation.userInfo(
        userId: widget.userId,
        username: widget.userId == null ? widget.username : null,
      );
      if (mounted) setState(() => _info = info);
    } on RcException catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  Future<void> _direct(UserInfo info) async {
    final username = info.user.username;
    if (username == null) return;
    try {
      final rid = await _account.data.rooms.openDirectMessage([username]);
      if (mounted) context.go(Routes.room(rid));
    } on RcException catch (error) {
      if (mounted) showActionFailure(context, error);
    }
  }

  void _mention(UserInfo info) {
    final composer = _scope.composer;
    final text = composer.state.text;
    final gap = text.isEmpty || text.endsWith(' ') ? '' : ' ';
    composer.setText('$text$gap@${info.user.username} ');
    _scope.focusComposer();
  }

  /// Wykonuje [action]; zwraca, czy się udało.
  Future<bool> _run(
    Future<void> Function() action, {
    bool removed = false,
  }) async {
    setState(() => _busy = true);
    try {
      await action();
      if (removed && mounted) widget.onRemoved?.call();
      return true;
    } on RcException catch (error) {
      if (mounted) showActionFailure(context, error);
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _member(MemberAction action, RoomMember member) async {
    final name = member.user.displayName(useRealName: _scope.useRealName);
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
        widget.onRemoved?.call();
      }
      return;
    }
    if (!await confirmMemberAction(context, action, name) || !mounted) return;
    final roles = context.read<RoomRolesCubit>();
    await _run(() async {
      await performMemberAction(
        action: action,
        rid: widget.rid,
        member: member,
        operations: _account.roomOperations,
        moderation: _account.moderation!,
      );
      if (action.role != null) await roles.refresh();
    }, removed: action == MemberAction.remove || action == MemberAction.ban);
  }

  Future<void> _extra(_Extra action, UserInfo info) async {
    final l10n = context.l10n;
    final moderation = _account.moderation!;
    final name = info.user.displayName(useRealName: _scope.useRealName);
    switch (action) {
      case _Extra.block:
        if (!await confirmAction(
          context,
          title: l10n.userInfoBlockTitle,
          body: l10n.userInfoBlockBody(name),
          confirm: l10n.userInfoBlock,
        )) {
          return;
        }
        await _run(() => moderation.setBlocked(widget.rid, blocked: true));
      case _Extra.unblock:
        await _run(() => moderation.setBlocked(widget.rid, blocked: false));
      case _Extra.report:
        final description = await showReportUserDialog(context, name);
        if (description == null || !mounted) return;
        if (await _run(() => moderation.reportUser(info.id, description)) &&
            mounted) {
          showNotice(context, l10n.userInfoReported);
        }
    }
  }

  Future<void> _more(
    BuildContext button,
    List<MemberAction> actions,
    List<_Extra> extras,
    RoomMember member,
    UserInfo info,
  ) async {
    final l10n = context.l10n;
    final box = button.findRenderObject()! as RenderBox;
    final choice = await showRcMenu<Object>(
      context: button,
      semanticLabel: l10n.userInfoMore,
      anchorRect: box.localToGlobal(Offset.zero) & box.size,
      sections: [
        if (actions.isNotEmpty)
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
        if (extras.isNotEmpty)
          RcMenuSection(
            items: [
              for (final extra in extras)
                RcMenuItem(
                  value: extra,
                  label: switch (extra) {
                    _Extra.block => l10n.userInfoBlock,
                    _Extra.unblock => l10n.userInfoUnblock,
                    _Extra.report => l10n.userInfoReport,
                  },
                  icon: extra == _Extra.report ? RcIcons.warning : RcIcons.ban,
                  danger: extra != _Extra.unblock,
                ),
            ],
          ),
      ],
    );
    if (!mounted) return;
    switch (choice) {
      case final MemberAction action:
        await _member(action, member);
      case final _Extra extra:
        await _extra(extra, info);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final info = _info;
    if (info == null) {
      return Center(
        child: _error == null
            ? RcLoadingIndicator(label: context.l10n.loading)
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    l10n.userInfoLoadFailed,
                    style: RcTypography.of(context).p2
                        .copyWith(color: RcColors.of(context).fontDanger),
                  ),
                  SizedBox(height: RcMetrics.of(context).spacing(12)),
                  RcButton(
                    variant: RcButtonVariant.secondary,
                    size: RcButtonSize.small,
                    onPressed: () => unawaited(_load()),
                    child: Text(l10n.retry),
                  ),
                ],
              ),
      );
    }
    final rules = context.select<RoomCubit, RoomRules>(
      (cubit) => cubit.state.rules,
    );
    final roomRoles = context.select<RoomRolesCubit, List<String>>(
      (cubit) => cubit.state.of(info.id),
    );
    return _content(context, info, rules, roomRoles);
  }

  Widget _content(
    BuildContext context,
    UserInfo info,
    RoomRules rules,
    List<String> roomRoles,
  ) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final me = info.id == rules.me.id;
    final entry = rules.entry;
    final dmWithThem =
        entry != null && directPeerId(entry, rules.me.id) == info.id;
    final member = roomMemberOf(info, roomRoles);
    final admin = adminRulesOf(rules);
    final actions = me || dmWithThem
        ? const <MemberAction>[]
        : memberActions(admin, member, teams: _account.teams != null);
    final blocker = entry?.subscription.blocker ?? false;
    final extras = [
      if (dmWithThem)
        if (blocker) _Extra.unblock else _Extra.block,
      if (!me) _Extra.report,
    ];
    final canWrite = !me && !dmWithThem;
    final canMention =
        !me && rules.canPost && entry != null && info.user.username != null;
    final name = info.user.displayName(useRealName: _scope.useRealName);
    final username = info.user.username;
    final presence = info.status;
    final idle = !_busy;
    return PanelScroll(
      children: [
        LayoutBuilder(
          builder: (context, constraints) => RcAvatar(
            name: username ?? name,
            size: constraints.maxWidth,
            image: username == null
                ? null
                : _account.media.userAvatar(
                    username,
                    size: constraints.maxWidth,
                    devicePixelRatio: MediaQuery.devicePixelRatioOf(context),
                  ),
          ),
        ),
        Row(
          children: [
            if (canWrite)
              Expanded(
                child: RcButton(
                  expand: true,
                  variant: RcButtonVariant.secondary,
                  size: RcButtonSize.medium,
                  onPressed: idle ? () => unawaited(_direct(info)) : null,
                  child: Text(l10n.userInfoDirect),
                ),
              ),
            if (canWrite && canMention) SizedBox(width: m.spacing(8)),
            if (canMention)
              Expanded(
                child: RcButton(
                  expand: true,
                  variant: RcButtonVariant.secondary,
                  size: RcButtonSize.medium,
                  onPressed: idle ? () => _mention(info) : null,
                  child: Text(l10n.userInfoMention),
                ),
              ),
            if (actions.isNotEmpty || extras.isNotEmpty) ...[
              SizedBox(width: m.spacing(8)),
              Builder(
                builder: (button) => RcIconButton(
                  icon: RcIcons.kebab,
                  semanticLabel: l10n.userInfoMore,
                  onPressed: idle
                      ? () => unawaited(
                          _more(button, actions, extras, member, info),
                        )
                      : null,
                ),
              ),
            ],
          ],
        ),
        Row(
          children: [
            LivePresence(
              registry: _account.presence,
              userId: info.user.id,
              initial: presence,
              builder: (context, live) => RcStatusBullet(
                status: rcPresence(live!),
                semanticLabel: presenceLabel(l10n, live),
              ),
            ),
            SizedBox(width: m.spacing(8)),
            Expanded(
              child: Semantics(
                header: true,
                child: Text(
                  name,
                  style: t.h4.copyWith(color: c.fontTitlesLabels),
                ),
              ),
            ),
          ],
        ),
        if (username != null && username != name)
          Text('@$username', style: t.p2.copyWith(color: c.fontSecondaryInfo)),
        if (info.statusText case final text?)
          Text(text, style: t.p2.copyWith(color: c.fontDefault)),
        if (roomRoleTags(l10n, roomRoles) case final tags when tags.isNotEmpty)
          Wrap(
            spacing: m.spacing(4),
            runSpacing: m.spacing(4),
            children: [for (final tag in tags) RcTag(label: tag)],
          ),
        if (blocker && dmWithThem)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: RcTag(
              label: l10n.userInfoBlocked,
              variant: RcTagVariant.danger,
            ),
          ),
        if (info.bio case final bio?)
          InfoField(label: l10n.userInfoBio, text: bio),
        if (info.nickname case final nickname?)
          InfoField(label: l10n.userInfoNickname, text: nickname),
        if (info.utcOffset case final offset?)
          InfoField(
            label: l10n.userInfoLocalTime,
            text: _localTime(context, offset),
          ),
      ],
    );
  }

  String _localTime(BuildContext context, double offset) {
    final now = _scope.clock.now().toUtc().add(
      Duration(minutes: (offset * 60).round()),
    );
    final time = MaterialLocalizations.of(context).formatTimeOfDay(
      TimeOfDay.fromDateTime(now),
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
    );
    final sign = offset < 0 ? '-' : '+';
    final hours = offset.abs();
    final zone = hours == hours.roundToDouble()
        ? '${hours.round()}'
        : hours.toStringAsFixed(1);
    return '$time (UTC$sign$zone)';
  }
}

/// Okno zgłoszenia użytkownika: zwraca opis albo null po anulowaniu.
Future<String?> showReportUserDialog(BuildContext context, String name) =>
    showRcModal<String>(
      context: context,
      builder: (context) => _ReportDialog(name: name),
    );

class _ReportDialog extends StatefulWidget {
  const _ReportDialog({required this.name});

  final String name;

  @override
  State<_ReportDialog> createState() => _ReportDialogState();
}

class _ReportDialogState extends State<_ReportDialog> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _submit() {
    final text = _text.text.trim();
    if (text.isNotEmpty) Navigator.pop(context, text);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return RcModal(
      title: l10n.userInfoReportTitle(widget.name),
      closeLabel: l10n.close,
      actions: [
        RcButton(
          variant: RcButtonVariant.secondary,
          size: RcButtonSize.medium,
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        ListenableBuilder(
          listenable: _text,
          builder: (context, _) => RcButton(
            variant: RcButtonVariant.danger,
            size: RcButtonSize.medium,
            onPressed: _text.text.trim().isEmpty ? null : _submit,
            child: Text(l10n.userInfoReport),
          ),
        ),
      ],
      child: RcTextField(
        controller: _text,
        label: l10n.userInfoReportReason,
        autofocus: true,
        maxLines: 4,
        minLines: 3,
      ),
    );
  }
}
