import 'dart:async';

import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/session/account.dart';
import 'package:flutchat/src/video_conf/video_conf_cubit.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

/// Okienka rozmów wideo w prawym górnym rogu (`VideoConfPopups` web): rozpoczęcie albo
/// dzwonienie oraz połączenia przychodzące. Okienko rozpoczęcia (otwarte przyciskiem)
/// dostaje fokus; przychodzące go nie zabiera.
class VideoConfPopups extends StatelessWidget {
  const VideoConfPopups({
    required this.account,
    required this.calls,
    super.key,
  });

  final Account account;
  final VideoConfCubit calls;

  @override
  Widget build(BuildContext context) =>
      BlocBuilder<VideoConfCubit, VideoConfState>(
        bloc: calls,
        builder: (context, state) {
          final start = state.startRid;
          final popups = [
            if (start != null && state.calling == null)
              _StartPopup(account: account, calls: calls, rid: start)
            else if (start != null)
              _OutgoingPopup(account: account, calls: calls, rid: start),
            for (final call in state.popups)
              _IncomingPopup(
                key: ValueKey(call.callId),
                account: account,
                calls: calls,
                call: call,
              ),
          ];
          if (popups.isEmpty) return const SizedBox.shrink();
          final m = RcMetrics.of(context);
          return SafeArea(
            child: Padding(
              padding: EdgeInsets.all(
                MediaQuery.sizeOf(context).width < RcBreakpoints.sm
                    ? m.spacing(8)
                    : m.videoConfPopupMargin,
              ),
              child: Align(
                alignment: AlignmentDirectional.topEnd,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    spacing: m.spacing(8),
                    children: popups,
                  ),
                ),
              ),
            ),
          );
        },
      );
}

/// Pokój rozmowy: nazwa i awatar (rozmowa bezpośrednia: rozmówca).
class _Room extends StatelessWidget {
  const _Room({required this.account, required this.rid, required this.popup});

  final Account account;
  final String rid;
  final Widget Function(String name, Widget avatar) popup;

  @override
  Widget build(BuildContext context) {
    final m = RcMetrics.of(context);
    final ratio = MediaQuery.devicePixelRatioOf(context);
    return StreamBuilder<RoomEntry?>(
      stream: account.data.rooms.watchRoom(rid),
      builder: (context, snapshot) {
        final entry = snapshot.data;
        final name = entry?.title(useRealName: false) ?? '';
        final size = m.videoConfPopupAvatar;
        return popup(
          name,
          RcAvatar(
            name: name,
            size: size,
            kind: entry?.type == RoomType.direct
                ? RcAvatarKind.user
                : RcAvatarKind.room,
            image: account.media.roomAvatar(
              rid,
              size: size,
              devicePixelRatio: ratio,
            ),
          ),
        );
      },
    );
  }
}

/// Przełączniki mikrofonu i kamery, gdy dostawca je obsługuje.
List<Widget> _devices(
  BuildContext context,
  VideoConfCubit calls,
  VideoConfState state, {
  bool enabled = true,
}) {
  final l10n = context.l10n;
  final capabilities = state.capabilities;
  return [
    if (capabilities?.mic ?? false)
      RcIconButton(
        icon: state.mic ? RcIcons.mic : RcIcons.micOff,
        semanticLabel: l10n.uiKitCallMic,
        active: state.mic,
        onPressed: enabled ? () => calls.setDevices(mic: !state.mic) : null,
      ),
    if (capabilities?.cam ?? false)
      RcIconButton(
        icon: state.cam ? RcIcons.video : RcIcons.videoOff,
        semanticLabel: l10n.uiKitCallCam,
        active: state.cam,
        onPressed: enabled ? () => calls.setDevices(cam: !state.cam) : null,
      ),
  ];
}

class _StartPopup extends StatelessWidget {
  const _StartPopup({
    required this.account,
    required this.calls,
    required this.rid,
  });

  final Account account;
  final VideoConfCubit calls;
  final String rid;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final state = calls.state;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): calls.dismissStart,
      },
      child: FocusScope(
        child: _Room(
          account: account,
          rid: rid,
          popup: (name, avatar) => RcVideoConfPopup(
            title: l10n.uiKitCallStart,
            semanticLabel: l10n.uiKitCallStartIn(name),
            avatar: avatar,
            name: name,
            controls: _devices(context, calls, state),
            actions: [
              RcButton(
                autofocus: true,
                onPressed: state.starting
                    ? null
                    : () => unawaited(calls.start(rid)),
                child: Text(l10n.uiKitCallStartButton),
              ),
              RcButton(
                variant: RcButtonVariant.secondary,
                onPressed: state.starting ? null : calls.dismissStart,
                child: Text(l10n.cancel),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OutgoingPopup extends StatelessWidget {
  const _OutgoingPopup({
    required this.account,
    required this.calls,
    required this.rid,
  });

  final Account account;
  final VideoConfCubit calls;
  final String rid;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return _Room(
      account: account,
      rid: rid,
      popup: (name, avatar) => RcVideoConfPopup(
        title: l10n.uiKitCalling,
        semanticLabel: l10n.uiKitCallingTo(name),
        avatar: avatar,
        name: name,
        busy: true,
        controls: _devices(context, calls, calls.state, enabled: false),
        actions: [
          RcButton(
            variant: RcButtonVariant.secondary,
            onPressed: () => unawaited(calls.abort()),
            child: Text(l10n.cancel),
          ),
        ],
      ),
    );
  }
}

class _IncomingPopup extends StatelessWidget {
  const _IncomingPopup({
    required this.account,
    required this.calls,
    required this.call,
    super.key,
  });

  final Account account;
  final VideoConfCubit calls;
  final IncomingVideoCall call;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return _Room(
      account: account,
      rid: call.rid,
      popup: (name, avatar) => RcVideoConfPopup(
        title: l10n.uiKitCallIncoming,
        semanticLabel: l10n.uiKitCallIncomingFrom(name),
        avatar: avatar,
        name: name,
        controls: [
          ..._devices(context, calls, calls.state),
          RcIconButton(
            icon: RcIcons.cross,
            semanticLabel: l10n.uiKitCallMute,
            onPressed: () => calls.dismiss(call.callId),
          ),
        ],
        actions: [
          RcButton(
            onPressed: () => calls.accept(call.callId),
            child: Text(l10n.uiKitCallAccept),
          ),
          RcButton(
            variant: RcButtonVariant.secondaryDanger,
            onPressed: () => calls.reject(call.callId),
            child: Text(l10n.uiKitCallDecline),
          ),
        ],
      ),
    );
  }
}
