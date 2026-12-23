import 'dart:async';

import 'package:flutchat/src/account_access/invite_cubits.dart';
import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/room/panels/room_panels.dart';
import 'package:flutchat/src/room/room_scope.dart';
import 'package:flutchat/src/room_create/user_picker_cubit.dart';
import 'package:flutchat/src/room_create/user_picker_field.dart';
import 'package:flutchat/src/room_info/panel_parts.dart';
import 'package:flutchat/src/session/account.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

/// Parametry panelu dodawania członków.
abstract final class AddMembersPanelParams {
  /// Od razu widok linku zaproszenia (`/pokoj/<rid>/dodaj-czlonkow/zaproszenie`).
  static const invite = 'zaproszenie';
}

/// Treść panelu „Dodaj członków” (`/pokoj/<rid>/dodaj-czlonkow`), z parametrem
/// [AddMembersPanelParams.invite] link zaproszenia. Wstecz wraca do członków.
Widget addMembersPanel(BuildContext context, RoomPanelArgs args) =>
    args.param == AddMembersPanelParams.invite
    ? InviteLinkPanel(key: ValueKey(args.rid), args: args)
    : AddMembersPanel(key: ValueKey(args.rid), args: args);

/// Dodawanie osób do pokoju (`AddUsers` oryginału).
class AddMembersPanel extends StatefulWidget {
  const AddMembersPanel({required this.args, super.key});

  final RoomPanelArgs args;

  @override
  State<AddMembersPanel> createState() => _AddMembersPanelState();
}

class _AddMembersPanelState extends State<AddMembersPanel> {
  late final Account _account = RoomScope.read(context).account;
  late final UserPickerCubit _picker = UserPickerCubit(
    rest: _account.api,
    myId: _account.session.userId,
  );
  bool _saving = false;

  @override
  void dispose() {
    unawaited(_picker.close());
    super.dispose();
  }

  Future<void> _add() async {
    final ids = [for (final user in _picker.state.selected) user.id];
    if (ids.isEmpty) return;
    setState(() => _saving = true);
    try {
      await _account.roomOperations.invite(widget.args.rid, ids);
      if (!mounted) return;
      showNotice(context, context.l10n.membersAdded(ids.length));
      widget.args.open(RoomPanelIds.members);
    } on RcException catch (error) {
      if (mounted) showActionFailure(context, error);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return RcContextualBar(
      title: l10n.roomPanelAddMembers,
      onBack: () => widget.args.open(RoomPanelIds.members),
      backLabel: l10n.roomPanelBack,
      onClose: widget.args.close,
      closeLabel: l10n.close,
      footer: BlocBuilder<UserPickerCubit, UserPickerState>(
        bloc: _picker,
        builder: (context, state) => RcButton(
          size: RcButtonSize.medium,
          onPressed: state.selected.isEmpty || _saving
              ? null
              : () => unawaited(_add()),
          child: Text(l10n.membersAddSelected),
        ),
      ),
      child: PanelScroll(
        children: [
          UserPickerField(
            cubit: _picker,
            media: _account.media,
            label: l10n.membersChooseUsers,
            autofocus: true,
          ),
        ],
      ),
    );
  }
}

/// Link zaproszenia (`InviteUsers` oryginału): ważność i limit użyć, potem adres do
/// skopiowania.
class InviteLinkPanel extends StatefulWidget {
  const InviteLinkPanel({required this.args, super.key});

  final RoomPanelArgs args;

  @override
  State<InviteLinkPanel> createState() => _InviteLinkPanelState();
}

class _InviteLinkPanelState extends State<InviteLinkPanel> {
  late final InviteCreateCubit _cubit = InviteCreateCubit(
    rest: RoomScope.read(context).account.api,
    rid: widget.args.rid,
  );

  @override
  void initState() {
    super.initState();
    unawaited(_cubit.create());
  }

  @override
  void dispose() {
    unawaited(_cubit.close());
    super.dispose();
  }

  Future<void> _copy(String url) async {
    await Clipboard.setData(ClipboardData(text: url));
    if (mounted) showNotice(context, context.l10n.membersInviteCopied);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final t = RcTypography.of(context);
    return RcContextualBar(
      title: l10n.membersInviteLink,
      onBack: () => widget.args.open(RoomPanelIds.members),
      backLabel: l10n.roomPanelBack,
      onClose: widget.args.close,
      closeLabel: l10n.close,
      child: BlocBuilder<InviteCreateCubit, InviteCreateState>(
        bloc: _cubit,
        builder: (context, state) {
          final invite = state.invite;
          return PanelScroll(
            children: [
              SelectField<int>(
                label: l10n.membersInviteDays,
                value: state.days,
                options: [
                  for (final days in inviteDays)
                    (
                      days,
                      days == 0
                          ? l10n.membersInviteNoLimit
                          : l10n.membersInviteDaysValue(days),
                    ),
                ],
                onChanged: state.busy ? null : _cubit.setDays,
              ),
              SelectField<int>(
                label: l10n.membersInviteUses,
                value: state.maxUses,
                options: [
                  for (final uses in inviteMaxUses)
                    (
                      uses,
                      uses == 0
                          ? l10n.membersInviteNoLimit
                          : l10n.membersInviteUsesValue(uses),
                    ),
                ],
                onChanged: state.busy ? null : _cubit.setMaxUses,
              ),
              RcButton(
                variant: RcButtonVariant.secondary,
                size: RcButtonSize.medium,
                onPressed: state.busy ? null : () => unawaited(_cubit.create()),
                child: Text(l10n.membersInviteGenerate),
              ),
              if (state.failure case final failure?)
                Semantics(
                  container: true,
                  liveRegion: true,
                  child: Text(
                    failureMessage(l10n, failure),
                    style: t.p2.copyWith(color: c.fontDanger),
                  ),
                ),
              if (state.busy)
                Center(child: RcLoadingIndicator(label: context.l10n.loading))
              else if (invite != null) ...[
                InfoField(label: l10n.membersInviteLink, text: invite.url),
                RcButton(
                  size: RcButtonSize.medium,
                  onPressed: () => unawaited(_copy(invite.url)),
                  child: Text(l10n.membersInviteCopy),
                ),
                Text(
                  invite.days == 0
                      ? l10n.membersInviteForever
                      : l10n.membersInviteExpires(invite.days),
                  style: t.c1.copyWith(color: c.fontSecondaryInfo),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}
