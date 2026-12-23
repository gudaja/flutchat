import 'dart:async';

import 'package:flutchat/src/app/failures.dart';
import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/app/routes.dart';
import 'package:flutchat/src/directory/new_chat_dialog.dart';
import 'package:flutchat/src/e2ee/screens/e2ee_room.dart';
import 'package:flutchat/src/permissions/room_admin_rules.dart';
import 'package:flutchat/src/room_create/create_room_cubit.dart';
import 'package:flutchat/src/room_create/user_picker_cubit.dart';
import 'package:flutchat/src/room_create/user_picker_field.dart';
import 'package:flutchat/src/room_info/panel_parts.dart';
import 'package:flutchat/src/rooms/room_list_cubit.dart';
import 'package:flutchat/src/rooms/room_list_pane.dart';
import 'package:flutchat/src/session/account.dart';
import 'package:flutchat/src/session/session_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/md.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

/// Co można utworzyć z menu „+”.
enum CreateKind { direct, discussion, channel, team }

/// Rodzaje dozwolone kontu (uprawnienia `start-discussion`, `create-c`/`-p`,
/// `create-team`), w kolejności menu oryginału.
List<CreateKind> createKinds(Account account) {
  final rules = CreateRoomRules(
    me: account.session.me,
    permissions: account.permissions.state,
  );
  return [
    // Rozmowa bezpośrednia zostaje zawsze, jak dawny przycisk „+”: okno nowej rozmowy
    // pozwala też otworzyć istniejącą, a nową serwer i tak sprawdzi (`create-d`).
    CreateKind.direct,
    if (rules.canCreateDiscussion) CreateKind.discussion,
    if (rules.canCreateAny) CreateKind.channel,
    if (rules.canCreateTeam) CreateKind.team,
  ];
}

/// Najdłuższe czekanie na uprawnienia przed pokazaniem menu „Utwórz nowe”.
const permissionsWait = Duration(seconds: 5);

/// Menu „Utwórz nowe” pod przyciskiem [button] (`CreateNewMenu`, wzorzec `menu-utworz`),
/// potem okno wybranego rodzaju i przejście do nowego pokoju.
Future<void> showCreateMenu(BuildContext button) async {
  final account = button.read<SessionCubit>().state.account;
  if (account == null) return;
  final permissions = account.permissions;
  if (!permissions.state.loaded) {
    // Uprawnienia konta powstają przy pierwszym użyciu: bez czekania menu miałoby
    // tylko rozmowę bezpośrednią.
    await permissions.stream
        .firstWhere((value) => value.loaded)
        .timeout(permissionsWait, onTimeout: () => permissions.state);
    if (!button.mounted) return;
  }
  final l10n = button.l10n;
  final box = button.findRenderObject()! as RenderBox;
  final kinds = createKinds(account);
  final choice = await showRcMenu<CreateKind>(
    context: button,
    semanticLabel: l10n.createNew,
    anchorRect: box.localToGlobal(Offset.zero) & box.size,
    sections: [
      RcMenuSection(
        title: l10n.createNew,
        items: [
          for (final kind in kinds)
            RcMenuItem(
              value: kind,
              label: switch (kind) {
                CreateKind.direct => l10n.createDirect,
                CreateKind.discussion => l10n.createDiscussion,
                CreateKind.channel => l10n.createChannel,
                CreateKind.team => l10n.createTeam,
              },
              icon: switch (kind) {
                CreateKind.direct => RcIcons.balloon,
                CreateKind.discussion => RcIcons.discussion,
                CreateKind.channel => RcIcons.hash,
                CreateKind.team => RcIcons.team,
              },
            ),
        ],
      ),
    ],
  );
  if (choice == null || !button.mounted) return;
  await showCreate(button, choice);
}

/// Okno tworzenia [kind]; po utworzeniu przejście do pokoju.
Future<void> showCreate(BuildContext context, CreateKind kind) async {
  if (kind == CreateKind.direct) return showNewChat(context);
  final account = context.read<SessionCubit>().state.account;
  if (account == null) return;
  final RoomListState(:rooms, :settings) = context.read<RoomListCubit>().state;
  final rid = await showRcModal<String>(
    context: context,
    builder: (_) => kind == CreateKind.discussion
        ? CreateDiscussionDialog(
            account: account,
            rooms: rooms,
            settings: settings,
          )
        : CreateRoomDialog(account: account, team: kind == CreateKind.team),
  );
  if (rid != null && context.mounted) context.go(Routes.room(rid));
}

/// Okno „Utwórz kanał” albo „Utwórz zespół” (`CreateChannelModal`, `CreateTeamModal`):
/// nazwa sprawdzana na bieżąco, temat, osoby, prywatność i ustawienia zaawansowane.
///
/// Z [teamId] to „Utwórz nowy” z panelu kanałów zespołu: kanał powstaje w zespole, a typ
/// zależy od uprawnień w głównym pokoju zespołu ([teamRoles]: moje role w nim).
class CreateRoomDialog extends StatefulWidget {
  const CreateRoomDialog({
    required this.account,
    this.team = false,
    this.teamId,
    this.teamRoles = const [],
    super.key,
  });

  final Account account;
  final bool team;
  final String? teamId;
  final List<String> teamRoles;

  @override
  State<CreateRoomDialog> createState() => _CreateRoomDialogState();
}

class _CreateRoomDialogState extends State<CreateRoomDialog> {
  late final CreateRoomCubit _cubit = CreateRoomCubit(
    operations: widget.account.roomOperations,
    me: widget.account.session.me,
    permissions: widget.account.permissions,
    settingsChanges: widget.account.data.watchSettings(),
    team: widget.team,
    teamId: widget.teamId,
    teamRoles: widget.teamRoles,
  );
  late final UserPickerCubit _picker = UserPickerCubit(
    rest: widget.account.api,
    myId: widget.account.session.userId,
  );
  late final StreamSubscription<UserPickerState> _members;
  bool _advanced = false;

  @override
  void initState() {
    super.initState();
    // Wybrane w polu osoby są członkami nowego pokoju.
    _members = _picker.stream.listen((state) {
      final chosen = {for (final user in state.selected) user.id};
      for (final user in _cubit.state.members) {
        if (!chosen.contains(user.id)) _cubit.removeMember(user.id);
      }
      for (final user in state.selectedUsers) {
        _cubit.addMember(user);
      }
    });
  }

  @override
  void dispose() {
    unawaited(_members.cancel());
    unawaited(_picker.close());
    unawaited(_cubit.close());
    super.dispose();
  }

  Future<void> _submit() async {
    final rid = await _cubit.submit();
    if (rid != null && mounted) Navigator.pop(context, rid);
  }

  String? _nameText(AppLocalizations l10n, RoomNameStatus status) =>
      switch (status) {
        RoomNameStatus.invalid => l10n.createNameInvalid,
        RoomNameStatus.taken => l10n.createNameTaken,
        _ => null,
      };

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final c = RcColors.of(context);
    return BlocBuilder<CreateRoomCubit, CreateRoomState>(
      bloc: _cubit,
      builder: (context, state) {
        final rules = state.rules;
        final canToggleType =
            widget.team || (rules.canCreateChannel && rules.canCreateGroup);
        return RcModal(
          title: widget.team ? l10n.createTeamTitle : l10n.createChannelTitle,
          closeLabel: l10n.close,
          actions: [
            RcButton(
              variant: RcButtonVariant.secondary,
              size: RcButtonSize.medium,
              onPressed: () => Navigator.pop(context),
              child: Text(l10n.cancel),
            ),
            RcButton(
              size: RcButtonSize.medium,
              onPressed: state.canSubmit ? () => unawaited(_submit()) : null,
              child: Text(l10n.createSubmit),
            ),
          ],
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              RcTextField(
                label: l10n.createName,
                isRequired: true,
                autofocus: true,
                description: switch (state.nameStatus) {
                  RoomNameStatus.checking => l10n.createNameChecking,
                  RoomNameStatus.available => l10n.createNameAvailable,
                  _ => l10n.createNameHint,
                },
                errorText: _nameText(l10n, state.nameStatus),
                trailing: Icon(
                  widget.team
                      ? (state.private ? RcIcons.teamLock : RcIcons.team)
                      : (state.private ? RcIcons.hashLock : RcIcons.hash),
                  size: m.iconSize,
                  color: c.fontSecondaryInfo,
                ),
                onChanged: _cubit.setName,
                onSubmitted: (_) {
                  if (state.canSubmit) unawaited(_submit());
                },
              ),
              SizedBox(height: m.spacing(16)),
              RcTextField(
                label: l10n.createTopic,
                description: l10n.createTopicHint,
                onChanged: _cubit.setTopic,
              ),
              SizedBox(height: m.spacing(16)),
              UserPickerField(
                cubit: _picker,
                media: widget.account.media,
                label: l10n.createMembers,
              ),
              SizedBox(height: m.spacing(16)),
              ToggleRow(
                label: l10n.createPrivate,
                description: state.private
                    ? l10n.createPrivateHint
                    : l10n.createPublicHint,
                value: state.private,
                onChanged: canToggleType
                    ? (value) => _cubit.setPrivate(private: value)
                    : null,
              ),
              SizedBox(height: m.spacing(8)),
              const RcDivider(),
              RcTapTarget(
                onTap: () => setState(() => _advanced = !_advanced),
                semanticLabel: l10n.createAdvanced,
                excludeVisualSemantics: true,
                selected: _advanced,
                builder: (context, interaction) => Padding(
                  padding: EdgeInsets.symmetric(vertical: m.spacing(12)),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          l10n.createAdvanced,
                          style: t.h5.copyWith(color: c.fontTitlesLabels),
                        ),
                      ),
                      Icon(
                        _advanced ? RcIcons.chevronUp : RcIcons.chevronDown,
                        size: m.iconSize,
                        color: c.fontDefault,
                      ),
                    ],
                  ),
                ),
              ),
              if (_advanced) ...[
                ToggleRow(
                  label: l10n.createReadOnly,
                  description: l10n.createReadOnlyHint,
                  value: state.effectiveReadOnly,
                  onChanged: state.broadcast
                      ? null
                      : (value) => _cubit.setReadOnly(readOnly: value),
                ),
                SizedBox(height: m.spacing(16)),
                ToggleRow(
                  label: l10n.createBroadcast,
                  description: l10n.createBroadcastHint,
                  value: state.broadcast,
                  onChanged: (value) => _cubit.setBroadcast(broadcast: value),
                ),
                if (rules.canEncrypt(private: state.private)) ...[
                  SizedBox(height: m.spacing(16)),
                  ToggleRow(
                    label: l10n.createEncrypted,
                    description: _cubit.encryptionForced
                        ? l10n.e2eCreateEnforced
                        : l10n.e2eCreateEncryptedHint,
                    value: state.encrypted,
                    onChanged: _cubit.encryptionForced
                        ? null
                        : (value) => _cubit.setEncrypted(encrypted: value),
                  ),
                ],
              ],
              const RcDivider(),
              if (!state.allowed)
                Padding(
                  padding: EdgeInsets.only(top: m.spacing(8)),
                  child: Text(
                    l10n.createNotAllowed,
                    style: t.p2.copyWith(color: c.fontDanger),
                  ),
                ),
              if (state.failure case final failure?)
                Padding(
                  padding: EdgeInsets.only(top: m.spacing(8)),
                  child: Semantics(
                    container: true,
                    liveRegion: true,
                    child: Text(
                      failureMessage(l10n, failure),
                      style: t.p2.copyWith(color: c.fontDanger),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

/// Okno „Utwórz dyskusję” w pokoju [parentRid], opcjonalnie z wiadomości [message]. Po
/// utworzeniu otwiera dyskusję.
Future<void> showCreateDiscussion(
  BuildContext context, {
  required Account account,
  required String parentRid,
  Message? message,
}) async {
  final entry = await account.data.rooms.watchRoom(parentRid).first;
  final settings = await account.data.watchSettings().first;
  if (!context.mounted) return;
  final rid = await showRcModal<String>(
    context: context,
    builder: (_) => CreateDiscussionDialog(
      account: account,
      rooms: [?entry],
      settings: settings,
      parentRid: parentRid,
      parentTitle: entry?.title(useRealName: settings.useRealName) ?? parentRid,
      message: message,
    ),
  );
  if (rid != null && context.mounted) context.go(Routes.room(rid));
}

/// Okno „Utwórz dyskusję” (`CreateDiscussion` oryginału): pokój nadrzędny (stały z
/// [parentRid] albo do wyboru z mojej listy), wiadomość, z której powstaje, nazwa, osoby
/// i pierwsza wiadomość. Zamyka się z `rid` nowej dyskusji.
class CreateDiscussionDialog extends StatefulWidget {
  const CreateDiscussionDialog({
    required this.account,
    required this.rooms,
    this.settings = const ServerSettings({}),
    this.parentRid,
    this.parentTitle,
    this.message,
    super.key,
  });

  final Account account;

  /// Moje pokoje do wyboru pokoju nadrzędnego.
  final List<RoomEntry> rooms;

  /// Ustawienia serwera: od nich zależy, czy pokój nadrzędny jest szyfrowany.
  final ServerSettings settings;

  /// Stały pokój nadrzędny; null: do wyboru z [rooms].
  final String? parentRid;

  /// Nazwa stałego pokoju nadrzędnego; bez niej z [rooms].
  final String? parentTitle;

  /// Wiadomość, z której powstaje dyskusja.
  final Message? message;

  @override
  State<CreateDiscussionDialog> createState() => _CreateDiscussionDialogState();
}

class _CreateDiscussionDialogState extends State<CreateDiscussionDialog> {
  late final UserPickerCubit _picker = UserPickerCubit(
    rest: widget.account.api,
    myId: widget.account.session.userId,
  );
  final _parentQuery = TextEditingController();
  final _parentName = TextEditingController();
  final _name = TextEditingController();
  final _message = TextEditingController();

  /// Wybrany pokój nadrzędny: id i nazwa.
  late (String, String)? _parent = switch (widget.parentRid) {
    final rid? => (
      rid,
      widget.parentTitle ??
          widget.rooms
              .where((e) => e.rid == rid)
              .firstOrNull
              ?.title(useRealName: true) ??
          rid,
    ),
    null => null,
  };
  bool _submitting = false;
  Failure? _failure;

  @override
  void dispose() {
    unawaited(_picker.close());
    _parentQuery.dispose();
    _parentName.dispose();
    _name.dispose();
    _message.dispose();
    super.dispose();
  }

  /// Pokoje, w których wolno zacząć dyskusję: bez innych dyskusji.
  List<RoomEntry> get _candidates {
    final query = _parentQuery.text.trim().toLowerCase();
    if (query.isEmpty) return const [];
    return [
      for (final entry in widget.rooms)
        if (entry.room?.parentRoomId == null &&
            entry.type != RoomType.omnichannel &&
            entry.title(useRealName: true).toLowerCase().contains(query))
          entry,
    ].take(6).toList();
  }

  /// Pokój nadrzędny jest szyfrowany: serwer odrzuca pierwszą wiadomość (`reply`), więc
  /// pole jest wyłączone, jak w oryginale.
  bool get _encrypted => isEncryptedRoom(
    widget.rooms.where((e) => e.rid == _parent?.$1).firstOrNull,
    widget.settings,
  );

  bool get _canSubmit =>
      !_submitting && _parent != null && _name.text.trim().isNotEmpty;

  Future<void> _submit() async {
    final parent = _parent;
    if (!_canSubmit || parent == null) return;
    setState(() {
      _submitting = true;
      _failure = null;
    });
    try {
      final rid = await widget.account.operations.createDiscussion(
        parentRid: parent.$1,
        name: _name.text.trim(),
        parentMessageId: widget.message?.id,
        reply: _encrypted || _message.text.trim().isEmpty
            ? null
            : _message.text.trim(),
        users: [for (final user in _picker.state.selectedUsers) ?user.username],
      );
      if (mounted) Navigator.pop(context, rid);
    } on RcException catch (error) {
      if (mounted) {
        setState(() {
          _submitting = false;
          _failure = Failure.fromRc(error);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final c = RcColors.of(context);
    final parent = _parent;
    final source = widget.message;
    return RcModal(
      title: l10n.createDiscussionTitle,
      closeLabel: l10n.close,
      actions: [
        RcButton(
          variant: RcButtonVariant.secondary,
          size: RcButtonSize.medium,
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        ListenableBuilder(
          listenable: _name,
          builder: (context, _) => RcButton(
            size: RcButtonSize.medium,
            onPressed: _canSubmit ? () => unawaited(_submit()) : null,
            child: Text(l10n.createSubmit),
          ),
        ),
      ],
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l10n.createDiscussionHint,
            style: t.p2.copyWith(color: c.fontSecondaryInfo),
          ),
          SizedBox(height: m.spacing(16)),
          if (parent == null) ...[
            RcTextField(
              controller: _parentQuery,
              label: l10n.createDiscussionParent,
              isRequired: true,
              autofocus: true,
              placeholder: l10n.createDiscussionParentHint,
              onChanged: (_) => setState(() {}),
            ),
            for (final entry in _candidates)
              RcTapTarget(
                onTap: () => setState(
                  () => _parent = (entry.rid, entry.title(useRealName: true)),
                ),
                semanticLabel: entry.title(useRealName: true),
                builder: (context, interaction) => Container(
                  constraints: BoxConstraints(minHeight: m.memberRowHeight),
                  color: interaction.hovered || interaction.focused
                      ? c.surfaceHover
                      : null,
                  padding: EdgeInsets.symmetric(horizontal: m.spacing(8)),
                  child: Row(
                    children: [
                      Icon(
                        roomTypeIcon(entry),
                        size: m.iconSize,
                        color: c.fontSecondaryInfo,
                      ),
                      SizedBox(width: m.spacing(8)),
                      Expanded(
                        child: Text(
                          entry.title(useRealName: true),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: t.p2.copyWith(color: c.fontDefault),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ] else
            RcTextField(
              controller: _parentName..text = parent.$2,
              label: l10n.createDiscussionParent,
              readOnly: true,
              leading: Icon(
                switch (widget.rooms
                    .where((e) => e.rid == parent.$1)
                    .firstOrNull) {
                  final entry? => roomTypeIcon(entry),
                  null => RcIcons.hash,
                },
                size: m.iconSizeSmall,
                color: c.fontSecondaryInfo,
              ),
              trailing: widget.parentRid == null
                  ? RcIconButton(
                      icon: RcIcons.cross,
                      size: RcIconButtonSize.small,
                      semanticLabel: l10n.createDiscussionParentChange,
                      onPressed: () => setState(() => _parent = null),
                    )
                  : null,
            ),
          if (source != null) ...[
            SizedBox(height: m.spacing(16)),
            Text(
              l10n.discussionFromMessage(
                plainText(messageBlocks(source)).trim(),
              ),
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: t.p2.copyWith(color: c.fontSecondaryInfo),
            ),
          ],
          SizedBox(height: m.spacing(16)),
          RcTextField(
            controller: _name,
            label: l10n.createDiscussionName,
            isRequired: true,
            autofocus: widget.parentRid != null,
            textInputAction: TextInputAction.next,
          ),
          SizedBox(height: m.spacing(16)),
          UserPickerField(
            cubit: _picker,
            media: widget.account.media,
            label: l10n.createMembers,
          ),
          SizedBox(height: m.spacing(16)),
          RcTextField(
            controller: _message,
            label: l10n.createDiscussionMessage,
            enabled: !_encrypted,
            description: _encrypted
                ? l10n.e2eDiscussionFirstMessageDisabled
                : l10n.createDiscussionMessageHint,
            maxLines: 4,
            minLines: 2,
          ),
          if (_failure case final failure?)
            Padding(
              padding: EdgeInsets.only(top: m.spacing(8)),
              child: Semantics(
                container: true,
                liveRegion: true,
                child: Text(
                  '${l10n.discussionCreateFailed} '
                  '${failureMessage(l10n, failure)}',
                  style: t.p2.copyWith(color: c.fontDanger),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
