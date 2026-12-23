import 'dart:async';

import 'package:flutchat/src/app/failures.dart';
import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/app/routes.dart';
import 'package:flutchat/src/local_search/device_history_room_toggle.dart';
import 'package:flutchat/src/room/panels/room_panels.dart';
import 'package:flutchat/src/room/room_cubit.dart';
import 'package:flutchat/src/room/room_scope.dart';
import 'package:flutchat/src/room_info/panel_parts.dart';
import 'package:flutchat/src/room_info/room_info_cubit.dart';
import 'package:flutchat/src/rooms/leave_dialog.dart';
import 'package:flutchat/src/rooms/room_list_pane.dart';
import 'package:flutchat/src/session/account.dart';
import 'package:flutchat/src/teams/team_actions.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

/// Treść panelu „Informacje o pokoju” (`/pokoj/<rid>/informacje`).
Widget infoPanel(BuildContext context, RoomPanelArgs args) =>
    RoomInfoPanel(key: ValueKey(args.rid), args: args);

/// Cubit informacji o pokoju dla konta z [RoomScope]; panele go tworzą i zamykają.
RoomInfoCubit createRoomInfoCubit(Account account, String rid) => RoomInfoCubit(
  rid: rid,
  rooms: account.data.rooms,
  operations: account.roomOperations,
  me: account.session.me,
  permissions: account.permissions,
  settings: account.data.watchSettings(),
);

/// Informacje o kanale albo grupie (`RoomInfo` oryginału): awatar, akcje, nazwa, opis,
/// ogłoszenie i temat. Akcje według uprawnień; nieodwracalne pytają o potwierdzenie.
class RoomInfoPanel extends StatefulWidget {
  const RoomInfoPanel({required this.args, super.key});

  final RoomPanelArgs args;

  @override
  State<RoomInfoPanel> createState() => _RoomInfoPanelState();
}

enum _Action {
  hide,
  reopen,
  edit,
  moveToTeam,
  convertToTeam,
  convertToChannel,
  leave,
  archive,
  unarchive,
  delete,
}

class _RoomInfoPanelState extends State<RoomInfoPanel> {
  late final Account _account = RoomScope.read(context).account;
  late final RoomInfoCubit _cubit = createRoomInfoCubit(
    _account,
    widget.args.rid,
  );
  bool _busy = false;

  @override
  void dispose() {
    unawaited(_cubit.close());
    super.dispose();
  }

  List<_Action> _actions(RoomInfoState state) {
    final rules = state.rules;
    final room = state.room;
    final moderation = _account.moderation != null;
    final teams = _account.teams != null;
    return [
      if (rules.canHide && state.isHidden)
        _Action.reopen
      else if (rules.canHide)
        _Action.hide,
      if (rules.canEdit) _Action.edit,
      if (teams && rules.canMoveToTeam) _Action.moveToTeam,
      if (teams && rules.canConvertToTeam) _Action.convertToTeam,
      if (teams && rules.canConvertTeamToChannel) _Action.convertToChannel,
      // Główny pokój zespołu opuszcza się razem z zespołem (`teams.leave`).
      if (rules.isTeamMain ? teams && rules.canLeaveTeam : rules.canLeave)
        _Action.leave,
      if (moderation && rules.canArchive && (room?.archived ?? false))
        _Action.unarchive
      else if (moderation && rules.canArchive)
        _Action.archive,
      if (rules.isTeamMain
          ? teams && rules.canDelete
          : moderation && rules.canDelete)
        _Action.delete,
    ];
  }

  (String, IconData) _label(AppLocalizations l10n, _Action action) =>
      switch (action) {
        _Action.hide => (l10n.roomInfoHide, RcIcons.eyeOff),
        _Action.reopen => (l10n.roomInfoReopen, RcIcons.eye),
        _Action.edit => (l10n.roomInfoEdit, RcIcons.pencil),
        _Action.moveToTeam => (l10n.roomInfoMoveToTeam, RcIcons.team),
        _Action.convertToTeam => (l10n.roomInfoConvertToTeam, RcIcons.team),
        _Action.convertToChannel => (
          l10n.roomInfoConvertToChannel,
          RcIcons.hash,
        ),
        _Action.leave => (l10n.roomInfoLeave, RcIcons.signOut),
        _Action.archive => (l10n.roomInfoArchive, RcIcons.archive),
        _Action.unarchive => (l10n.roomInfoUnarchive, RcIcons.archive),
        _Action.delete => (l10n.roomInfoDelete, RcIcons.trash),
      };

  Future<void> _run(_Action action, RoomInfoState state) async {
    final l10n = context.l10n;
    // Po wyjściu albo usunięciu pokój znika i panel jest zamykany, zanim wróci odpowiedź.
    final router = GoRouter.of(context);
    final name = state.room?.friendlyName ?? state.room?.name ?? '';
    final teamId = state.room?.teamId;
    final myId = _account.session.me.id;
    switch (action) {
      case _Action.edit:
        widget.args.open(RoomPanelIds.edit);
      case _Action.reopen:
        await _cubit.reopen();
      case _Action.hide:
        if (!await confirmAction(
          context,
          title: l10n.roomInfoHideTitle,
          body: l10n.roomInfoHideBody(name),
          confirm: l10n.roomInfoHide,
          danger: false,
        )) {
          return;
        }
        if (await _cubit.hide()) router.go(Routes.rooms);
      case _Action.moveToTeam:
        await moveToTeam(
          context,
          api: _account.teams!,
          media: _account.media,
          rid: widget.args.rid,
        );
        if (mounted) await _cubit.refresh();
      case _Action.convertToTeam:
        final type = state.room?.type ?? RoomType.channel;
        await convertToTeam(
          context,
          api: _account.teams!,
          rid: widget.args.rid,
          type: type,
        );
        if (mounted) await _cubit.refresh();
      case _Action.convertToChannel when teamId != null:
        await convertTeamToChannel(
          context,
          api: _account.teams!,
          teamId: teamId,
          myId: myId,
        );
        if (mounted) await _cubit.refresh();
      case _Action.leave when state.rules.isTeamMain && teamId != null:
        if (await leaveTeam(
          context,
          api: _account.teams!,
          teamId: teamId,
          myId: myId,
        )) {
          router.go(Routes.rooms);
        }
      case _Action.delete when state.rules.isTeamMain && teamId != null:
        if (await deleteTeam(
          context,
          api: _account.teams!,
          teamId: teamId,
          name: name,
        )) {
          router.go(Routes.rooms);
        }
      case _Action.convertToChannel:
        return;
      case _Action.leave:
        final forget = await confirmLeave(
          context,
          archive: _account.archive,
          title: l10n.roomInfoLeaveTitle,
          body: l10n.roomInfoLeaveBody(name),
          confirm: l10n.roomInfoLeave,
        );
        if (forget == null) return;
        if (await _cubit.leave(forgetHistory: forget)) router.go(Routes.rooms);
      case _Action.archive || _Action.unarchive:
        final archive = action == _Action.archive;
        if (!await confirmAction(
          context,
          title: archive
              ? l10n.roomInfoArchiveTitle
              : l10n.roomInfoUnarchiveTitle,
          body: archive
              ? l10n.roomInfoArchiveBody(name)
              : l10n.roomInfoUnarchiveBody(name),
          confirm: archive ? l10n.roomInfoArchive : l10n.roomInfoUnarchive,
          danger: archive,
        )) {
          return;
        }
        await _moderate(
          () => _account.moderation!.setArchived(
            widget.args.rid,
            archived: archive,
          ),
        );
        if (mounted) await _cubit.refresh();
      case _Action.delete:
        if (!await confirmAction(
          context,
          title: l10n.roomInfoDeleteTitle,
          body: l10n.roomInfoDeleteBody(name),
          confirm: l10n.roomInfoDelete,
        )) {
          return;
        }
        final deleted = await _moderate(
          () => _account.moderation!.deleteRoom(widget.args.rid),
        );
        if (deleted) router.go(Routes.rooms);
    }
  }

  Future<bool> _moderate(Future<void> Function() run) async {
    setState(() => _busy = true);
    try {
      await run();
      return true;
    } on RcException catch (error) {
      if (mounted) showActionFailure(context, error);
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _more(BuildContext button, List<_Action> actions) async {
    final l10n = context.l10n;
    final box = button.findRenderObject()! as RenderBox;
    final choice = await showRcMenu<_Action>(
      context: button,
      semanticLabel: l10n.roomInfoMore,
      anchorRect: box.localToGlobal(Offset.zero) & box.size,
      sections: [
        RcMenuSection(
          items: [
            for (final action in actions)
              RcMenuItem(
                value: action,
                label: _label(l10n, action).$1,
                icon: _label(l10n, action).$2,
                danger:
                    action == _Action.leave ||
                    action == _Action.delete ||
                    action == _Action.archive,
              ),
          ],
        ),
      ],
    );
    if (choice != null && mounted) await _run(choice, _cubit.state);
  }

  void _onState(BuildContext context, RoomInfoState state) {
    final failure = state.actionFailure;
    if (failure == null) return;
    final l10n = context.l10n;
    if (state.isLastOwnerFailure) {
      showNotice(context, l10n.roomInfoLastOwner);
    } else {
      showFailure(context, failure);
    }
    _cubit.clearActionFailure();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final team = context.select<RoomCubit, bool>(
      (cubit) => cubit.state.entry?.room?.teamMain ?? false,
    );
    return RcContextualBar(
      title: team ? l10n.roomInfoTeamTitle : l10n.roomPanelInfo,
      icon: RcIcons.infoCircled,
      onClose: widget.args.close,
      closeLabel: l10n.close,
      child: BlocConsumer<RoomInfoCubit, RoomInfoState>(
        bloc: _cubit,
        listenWhen: (previous, current) =>
            current.actionFailure != null &&
            previous.actionFailure != current.actionFailure,
        listener: _onState,
        builder: (context, state) => switch (state.status) {
          RoomInfoStatus.loading => Center(
            child: RcLoadingIndicator(label: context.l10n.loading),
          ),
          RoomInfoStatus.failed => _Failed(
            failure: state.failure,
            onRetry: _cubit.refresh,
          ),
          RoomInfoStatus.ready => _content(context, state),
        },
      ),
    );
  }

  Widget _content(BuildContext context, RoomInfoState state) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final room = state.room;
    final entry = state.entry;
    final name =
        entry?.title(useRealName: true) ??
        room?.friendlyName ??
        room?.name ??
        '';
    final actions = _actions(state);
    final buttons = actions.take(2).toList();
    final menu = actions.skip(2).toList();
    final idle = state.action == null && !_busy;
    return PanelScroll(
      children: [
        RoomInfoAvatar(
          account: _account,
          rid: widget.args.rid,
          name: name,
          etag: room?.avatarETag,
        ),
        if (actions.isNotEmpty)
          Row(
            children: [
              for (final action in buttons) ...[
                Expanded(
                  child: RcButton(
                    expand: true,
                    variant: RcButtonVariant.secondary,
                    size: RcButtonSize.medium,
                    onPressed: idle
                        ? () => unawaited(_run(action, state))
                        : null,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(_label(l10n, action).$2, size: m.iconSizeSmall),
                        SizedBox(width: m.spacing(4)),
                        Flexible(
                          child: Text(
                            _label(l10n, action).$1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                SizedBox(width: m.spacing(8)),
              ],
              if (menu.isNotEmpty)
                Builder(
                  builder: (button) => RcIconButton(
                    icon: RcIcons.kebab,
                    semanticLabel: l10n.roomInfoMore,
                    onPressed: idle
                        ? () => unawaited(_more(button, menu))
                        : null,
                  ),
                ),
            ],
          ),
        Row(
          children: [
            if (entry != null)
              Padding(
                padding: EdgeInsetsDirectional.only(end: m.spacing(8)),
                child: Icon(
                  roomTypeIcon(entry),
                  size: m.iconSize,
                  color: c.fontTitlesLabels,
                ),
              ),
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
        if (room?.archived ?? false)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: RcTag(
              label: l10n.roomInfoArchived,
              variant: RcTagVariant.warning,
            ),
          ),
        if (_text(room?.description) case final text?)
          InfoField(label: l10n.roomInfoDescription, text: text),
        if (_text(room?.announcement) case final text?)
          InfoField(label: l10n.roomInfoAnnouncement, text: text),
        if (_text(room?.topic) case final text?)
          InfoField(label: l10n.roomInfoTopic, text: text),
        DeviceHistoryRoomToggle(
          archive: _account.archive,
          rid: widget.args.rid,
        ),
      ],
    );
  }
}

String? _text(String? value) =>
    value == null || value.trim().isEmpty ? null : value.trim();

/// Duży kwadratowy awatar pokoju na całą szerokość panelu.
class RoomInfoAvatar extends StatelessWidget {
  const RoomInfoAvatar({
    required this.account,
    required this.rid,
    required this.name,
    this.etag,
    super.key,
  });

  final Account account;
  final String rid;
  final String name;
  final String? etag;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final size = constraints.maxWidth;
      return RcAvatar(
        name: name,
        size: size,
        kind: RcAvatarKind.room,
        image: account.media.roomAvatar(
          rid,
          size: size,
          devicePixelRatio: MediaQuery.devicePixelRatioOf(context),
          etag: etag,
        ),
      );
    },
  );
}

class _Failed extends StatelessWidget {
  const _Failed({required this.failure, required this.onRetry});

  final Failure? failure;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    return Center(
      child: Padding(
        padding: EdgeInsets.all(m.spacing(24)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              failure == null
                  ? l10n.roomInfoLoadFailed
                  : failureMessage(l10n, failure!),
              textAlign: TextAlign.center,
              style: RcTypography.of(context).p2.copyWith(color: c.fontDanger),
            ),
            SizedBox(height: m.spacing(12)),
            RcButton(
              variant: RcButtonVariant.secondary,
              size: RcButtonSize.small,
              onPressed: () => unawaited(onRetry()),
              child: Text(l10n.retry),
            ),
          ],
        ),
      ),
    );
  }
}
