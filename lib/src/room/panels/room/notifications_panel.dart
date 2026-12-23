import 'dart:async';
import 'dart:math' as math;

import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/notifications/app_activity.dart';
import 'package:flutchat/src/notifications/notification_decision.dart';
import 'package:flutchat/src/notifications/sound_player.dart';
import 'package:flutchat/src/preferences/preferences_page.dart';
import 'package:flutchat/src/room/panels/room/info_panel.dart';
import 'package:flutchat/src/room/panels/room_panel.dart';
import 'package:flutchat/src/room/room_scope.dart';
import 'package:flutchat/src/room_info/panel_parts.dart';
import 'package:flutchat/src/room_info/room_info_cubit.dart';
import 'package:flutchat/src/session/account.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

/// Treść panelu „Ustawienia powiadomień” (`/pokoj/<rid>/powiadomienia-pokoju`).
Widget notificationsPanel(BuildContext context, RoomPanelArgs args) =>
    RoomNotificationsPanel(key: ValueKey(args.rid), args: args);

/// Powiadomienia pokoju (`NotificationPreferences` oryginału): wyciszenie, wzmianki
/// grupowe, liczniki na liście, pulpit z dźwiękiem (NOT-05), telefon i e-mail. Zapis przyciskiem, jak w oryginale.
class RoomNotificationsPanel extends StatefulWidget {
  const RoomNotificationsPanel({required this.args, super.key});

  final RoomPanelArgs args;

  @override
  State<RoomNotificationsPanel> createState() => _RoomNotificationsPanelState();
}

class _RoomNotificationsPanelState extends State<RoomNotificationsPanel> {
  late final RoomInfoCubit _cubit = createRoomInfoCubit(
    RoomScope.read(context).account,
    widget.args.rid,
  );

  /// Zmiany w formularzu; null: jak zapisane.
  RoomNotificationSettings? _draft;

  @override
  void dispose() {
    unawaited(_cubit.close());
    super.dispose();
  }

  void _set(RoomNotificationSettings value) => setState(() => _draft = value);

  Future<void> _save(RoomNotificationSettings value) async {
    if (await _cubit.saveNotifications(value) && mounted) {
      showNotice(context, context.l10n.roomNotifySaved);
      widget.args.close();
    } else if (mounted) {
      final failure = _cubit.state.actionFailure;
      if (failure != null) showFailure(context, failure);
      _cubit.clearActionFailure();
    }
  }

  List<(NotificationLevel, String)> _levels(
    AppLocalizations l10n, {
    bool all = true,
  }) => [
    (NotificationLevel.byDefault, l10n.roomNotifyDefault),
    if (all) (NotificationLevel.all, l10n.roomNotifyAll),
    (NotificationLevel.mentions, l10n.roomNotifyMentions),
    (NotificationLevel.nothing, l10n.roomNotifyNothing),
  ];

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return BlocBuilder<RoomInfoCubit, RoomInfoState>(
      bloc: _cubit,
      builder: (context, state) {
        final saved = state.notifications;
        final value = _draft ?? saved;
        final saving = state.action == RoomInfoAction.notifications;
        final m = RcMetrics.of(context);
        return RcContextualBar(
          title: l10n.roomPanelNotifications,
          icon: RcIcons.bell,
          onClose: widget.args.close,
          closeLabel: l10n.close,
          footer: Row(
            children: [
              Expanded(
                child: RcButton(
                  expand: true,
                  variant: RcButtonVariant.secondary,
                  size: RcButtonSize.medium,
                  onPressed: widget.args.close,
                  child: Text(l10n.cancel),
                ),
              ),
              SizedBox(width: m.spacing(8)),
              Expanded(
                child: RcButton(
                  expand: true,
                  size: RcButtonSize.medium,
                  onPressed: saving || value == saved
                      ? null
                      : () => unawaited(_save(value)),
                  child: Text(l10n.roomNotifySave),
                ),
              ),
            ],
          ),
          child: PanelScroll(
            children: [
              ToggleRow(
                label: l10n.roomNotifyMute,
                description: l10n.roomNotifyMuteHint,
                value: value.disableNotifications,
                onChanged: (v) => _set(value.copyWith(disableNotifications: v)),
              ),
              ToggleRow(
                label: l10n.roomNotifyMuteGroup,
                value: value.muteGroupMentions,
                onChanged: (v) => _set(value.copyWith(muteGroupMentions: v)),
              ),
              ToggleRow(
                label: l10n.roomNotifyHideUnread,
                value: value.hideUnreadStatus,
                onChanged: (v) => _set(value.copyWith(hideUnreadStatus: v)),
              ),
              ToggleRow(
                label: l10n.roomNotifyHideMentions,
                value: value.hideMentionStatus,
                onChanged: (v) => _set(value.copyWith(hideMentionStatus: v)),
              ),
              SelectField<NotificationLevel>(
                label: l10n.roomNotifyDesktop,
                value: value.desktop,
                options: _levels(l10n),
                onChanged: (v) => _set(value.copyWith(desktop: v)),
              ),
              _SoundField(
                value: value.sound,
                onChanged: (v) => _set(value.copyWith(sound: () => v)),
              ),
              SelectField<NotificationLevel>(
                label: l10n.roomNotifyMobile,
                value: value.mobile,
                options: _levels(l10n),
                onChanged: (v) => _set(value.copyWith(mobile: v)),
              ),
              // Serwer nie ma „wszystkich” dla e-maili.
              SelectField<NotificationLevel>(
                label: l10n.roomNotifyEmail,
                value: value.email,
                options: _levels(l10n, all: false),
                onChanged: (v) => _set(value.copyWith(email: v)),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Dźwięk powiadomień pokoju (`audioNotificationValue`) z przyciskiem „Odtwórz”, jak
/// `DesktopSound` oryginału. Null: według preferencji konta.
class _SoundField extends StatefulWidget {
  const _SoundField({required this.value, required this.onChanged});

  final String? value;
  final ValueChanged<String?> onChanged;

  @override
  State<_SoundField> createState() => _SoundFieldState();
}

class _SoundFieldState extends State<_SoundField> {
  static const _default = 'default';

  late final Account _account = RoomScope.read(context).account;
  late final NotificationSoundPlayer _player = createSoundPlayer(
    _account.session.baseUrl,
  );

  void _play() {
    final preferences = _account.preferences.preferences;
    // „Domyślny” gra dźwięk z preferencji konta, jak `handlePlaySound` oryginału.
    final (sound, volume) = notificationSound(
      null,
      preferences,
      serverRoomSound: widget.value,
    );
    if (sound != null) _player.play(sound, volume);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final m = RcMetrics.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: SelectField<String>(
            label: l10n.roomNotifySound,
            value: widget.value ?? _default,
            options: [
              ('none', l10n.preferencesSoundNone),
              (_default, l10n.roomNotifyDefault),
              for (final sound in notificationSounds) (sound, sound),
            ],
            onChanged: (v) => widget.onChanged(v == _default ? null : v),
          ),
        ),
        SizedBox(width: m.spacing(8)),
        // Przycisk na wysokości pola, nie etykiety; na dotyku cały cel 48.
        SizedBox(
          height: math.max(m.inputHeight, m.minTapTarget),
          child: Center(
            child: RcIconButton(
              icon: RcIcons.play,
              semanticLabel: l10n.roomNotifyPlaySound,
              onPressed: widget.value == 'none' ? null : _play,
            ),
          ),
        ),
      ],
    );
  }
}
