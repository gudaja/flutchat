import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/media/avatar_image.dart';
import 'package:flutchat/src/media/media_source.dart';
import 'package:flutchat/src/room/composer/media_picker.dart';
import 'package:flutchat/src/room/panels/room/info_panel.dart';
import 'package:flutchat/src/room/panels/room_panels.dart';
import 'package:flutchat/src/room/room_scope.dart';
import 'package:flutchat/src/room_info/panel_parts.dart';
import 'package:flutchat/src/room_info/room_info_cubit.dart';
import 'package:flutchat/src/session/account.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

/// Treść panelu „Edycja pokoju” (`/pokoj/<rid>/edycja`).
Widget editPanel(BuildContext context, RoomPanelArgs args) =>
    RoomEditPanel(key: ValueKey(args.rid), args: args);

/// Wybór obrazu awatara; w testach atrapa.
@visibleForTesting
MediaPicker roomAvatarPicker = const PlatformMediaPicker();

/// Edycja kanału albo grupy (`EditRoomInfo` oryginału): awatar, nazwa, temat, ogłoszenie,
/// opis, typ, tylko do odczytu, reakcje i hasło. Pola bez uprawnienia są wyłączone.
class RoomEditPanel extends StatefulWidget {
  const RoomEditPanel({required this.args, super.key});

  final RoomPanelArgs args;

  @override
  State<RoomEditPanel> createState() => _RoomEditPanelState();
}

class _RoomEditPanelState extends State<RoomEditPanel> {
  late final Account _account = RoomScope.read(context).account;
  late final RoomInfoCubit _cubit = createRoomInfoCubit(
    _account,
    widget.args.rid,
  );
  final _name = TextEditingController();
  final _topic = TextEditingController();
  final _announcement = TextEditingController();
  final _description = TextEditingController();
  final _joinCode = TextEditingController();
  bool _private = false;
  bool _readOnly = false;
  bool _reactWhenReadOnly = false;
  bool _password = false;

  /// Nowy awatar (bajty i adres `data:`), pusty adres: przywrócenie domyślnego.
  Uint8List? _avatarBytes;
  String? _avatar;
  String? _nameError;

  /// Pokój, z którego wypełniono formularz; przed pierwszym odczytem null.
  Room? _filled;

  @override
  void dispose() {
    unawaited(_cubit.close());
    for (final controller in [
      _name,
      _topic,
      _announcement,
      _description,
      _joinCode,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  void _fill(Room room) {
    if (_filled != null) return;
    _filled = room;
    _name.text = room.name ?? '';
    _topic.text = room.topic ?? '';
    _announcement.text = room.announcement ?? '';
    _description.text = room.description ?? '';
    _private = room.type == RoomType.privateGroup;
    _readOnly = room.readOnly;
    _reactWhenReadOnly = room.reactWhenReadOnly;
    _password = room.joinCodeRequired;
  }

  String? _changed(String value, String? old) =>
      value.trim() == (old ?? '').trim() ? null : value.trim();

  RoomSettingsChange _change(Room room) => RoomSettingsChange(
    name: _changed(_name.text, room.name),
    topic: _changed(_topic.text, room.topic),
    announcement: _changed(_announcement.text, room.announcement),
    description: _changed(_description.text, room.description),
    private: _private == (room.type == RoomType.privateGroup) ? null : _private,
    readOnly: _readOnly == room.readOnly ? null : _readOnly,
    reactWhenReadOnly: _reactWhenReadOnly == room.reactWhenReadOnly
        ? null
        : _reactWhenReadOnly,
    joinCode: _password
        ? (_joinCode.text.isEmpty ? null : _joinCode.text)
        : (room.joinCodeRequired ? '' : null),
    avatar: _avatar,
  );

  Future<void> _pickAvatar() async {
    final files = await roomAvatarPicker.pick(
      kind: MediaPickKind.images,
      multiple: false,
    );
    if (files.isEmpty || !mounted) return;
    final file = files.single;
    final bytes = BytesBuilder(copy: false);
    await file.openRead().forEach(bytes.add);
    if (!mounted) return;
    final mime = file.mimeType ?? _imageMime(file.name);
    final data = avatarWithoutLocation(
      bytes.takeBytes(),
      name: file.name,
      mimeType: mime,
    );
    if (data == null) {
      showNotice(context, context.l10n.uploadRejectedType(file.name));
      return;
    }
    setState(() {
      _avatarBytes = data;
      _avatar = 'data:$mime;base64,${base64Encode(data)}';
    });
  }

  Future<void> _save(Room room) async {
    final l10n = context.l10n;
    if (_name.text.trim().isEmpty) {
      setState(() => _nameError = l10n.roomEditNameRequired);
      return;
    }
    if (_password && !room.joinCodeRequired && _joinCode.text.isEmpty) {
      return;
    }
    setState(() => _nameError = null);
    final saved = await _cubit.save(_change(room));
    if (!mounted) return;
    if (saved) {
      showNotice(context, l10n.roomEditSaved);
      widget.args.open(RoomPanelIds.info);
      return;
    }
    final failure = _cubit.state.actionFailure;
    _cubit.clearActionFailure();
    switch (failure?.code) {
      case RoomErrorCodes.duplicateName ||
          RoomErrorCodes.archivedDuplicateName ||
          RoomErrorCodes.duplicateHandle:
        setState(() => _nameError = l10n.roomEditNameTaken);
      case RoomErrorCodes.invalidName:
        setState(() => _nameError = l10n.roomEditNameInvalid);
      case _ when failure != null:
        showFailure(context, failure);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return BlocBuilder<RoomInfoCubit, RoomInfoState>(
      bloc: _cubit,
      builder: (context, state) {
        final room = state.room;
        if (room != null && state.status == RoomInfoStatus.ready) _fill(room);
        final saving = state.action == RoomInfoAction.save;
        return RcContextualBar(
          title: l10n.roomPanelEdit,
          onBack: () => widget.args.open(RoomPanelIds.info),
          backLabel: l10n.roomPanelBack,
          onClose: widget.args.close,
          closeLabel: l10n.close,
          footer: room == null
              ? null
              : Row(
                  children: [
                    Expanded(
                      child: RcButton(
                        expand: true,
                        variant: RcButtonVariant.secondary,
                        size: RcButtonSize.medium,
                        onPressed: () => widget.args.open(RoomPanelIds.info),
                        child: Text(l10n.cancel),
                      ),
                    ),
                    SizedBox(width: RcMetrics.of(context).spacing(8)),
                    Expanded(
                      child: RcButton(
                        expand: true,
                        size: RcButtonSize.medium,
                        onPressed: saving ? null : () => unawaited(_save(room)),
                        child: Text(l10n.roomEditSave),
                      ),
                    ),
                  ],
                ),
          child: room == null
              ? Center(child: RcLoadingIndicator(label: context.l10n.loading))
              : _form(context, state, room),
        );
      },
    );
  }

  Widget _form(BuildContext context, RoomInfoState state, Room room) {
    final l10n = context.l10n;
    final m = RcMetrics.of(context);
    final rules = state.rules;
    final edit = rules.canEdit;
    final name = room.friendlyName ?? room.name ?? '';
    final picked = _avatarBytes;
    return PanelScroll(
      children: [
        if (picked != null)
          LayoutBuilder(
            builder: (context, constraints) => RcAvatar(
              name: name,
              size: constraints.maxWidth,
              kind: RcAvatarKind.room,
              image: MemoryImage(picked),
            ),
          )
        else if (_avatar == '')
          LayoutBuilder(
            builder: (context, constraints) => RcAvatar(
              name: name,
              size: constraints.maxWidth,
              kind: RcAvatarKind.room,
            ),
          )
        else
          RoomInfoAvatar(
            account: _account,
            rid: widget.args.rid,
            name: name,
            etag: room.avatarETag,
          ),
        if (edit)
          Wrap(
            spacing: m.spacing(8),
            runSpacing: m.spacing(8),
            children: [
              RcButton(
                variant: RcButtonVariant.secondary,
                size: RcButtonSize.small,
                onPressed: () => unawaited(_pickAvatar()),
                child: Text(l10n.roomEditAvatarUpload),
              ),
              RcButton(
                variant: RcButtonVariant.secondary,
                size: RcButtonSize.small,
                onPressed: () => setState(() {
                  _avatarBytes = null;
                  _avatar = '';
                }),
                child: Text(l10n.roomEditAvatarReset),
              ),
            ],
          ),
        RcTextField(
          controller: _name,
          label: l10n.roomEditName,
          isRequired: true,
          enabled: edit,
          errorText: _nameError,
        ),
        RcTextField(
          controller: _topic,
          label: l10n.roomEditTopic,
          enabled: edit,
        ),
        RcTextField(
          controller: _announcement,
          label: l10n.roomEditAnnouncement,
          enabled: edit,
          maxLines: 4,
          minLines: 1,
        ),
        RcTextField(
          controller: _description,
          label: l10n.roomEditDescription,
          enabled: edit,
          maxLines: 4,
          minLines: 1,
        ),
        ToggleRow(
          label: l10n.roomEditPrivate,
          description: l10n.roomEditPrivateHint,
          value: _private,
          onChanged: rules.canChangeType
              ? (value) => setState(() => _private = value)
              : null,
        ),
        ToggleRow(
          label: l10n.roomEditReadOnly,
          description: l10n.roomEditReadOnlyHint,
          value: _readOnly,
          onChanged: rules.canSetReadOnly
              ? (value) => setState(() => _readOnly = value)
              : null,
        ),
        ToggleRow(
          label: l10n.roomEditReactWhenReadOnly,
          value: _reactWhenReadOnly,
          onChanged: rules.canSetReactWhenReadOnly && _readOnly
              ? (value) => setState(() => _reactWhenReadOnly = value)
              : null,
        ),
        if (rules.canSetJoinCode) ...[
          ToggleRow(
            label: l10n.roomEditPassword,
            value: _password,
            onChanged: (value) => setState(() => _password = value),
          ),
          if (_password)
            RcPasswordField(
              showLabel: l10n.loginShowPassword,
              hideLabel: l10n.loginHidePassword,
              autofillHints: const [],
              controller: _joinCode,
              label: l10n.roomEditPassword,
              placeholder: room.joinCodeRequired
                  ? l10n.roomEditPasswordKeep
                  : null,
            ),
        ],
      ],
    );
  }
}

String _imageMime(String name) {
  final lower = name.toLowerCase();
  if (lower.endsWith('.png')) return 'image/png';
  if (lower.endsWith('.gif')) return 'image/gif';
  if (lower.endsWith('.webp')) return 'image/webp';
  if (lower.endsWith('.svg')) return 'image/svg+xml';
  return 'image/jpeg';
}
