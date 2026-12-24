import 'dart:async';

import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/session/account.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

/// Blok `video_conf` wiadomości (`VideoConferenceBlock` z fuselage-ui-kit): stan rozmowy
/// z `video-conference.info`, odświeżany, gdy serwer zgłosi zmianę rozmowy w pokoju.
class VideoConfMessageBlock extends StatefulWidget {
  const VideoConfMessageBlock({
    required this.account,
    required this.callId,
    required this.rid,
    this.useRealName = false,
    this.offline = false,
    super.key,
  });

  final Account account;
  final String callId;
  final String rid;
  final bool useRealName;

  /// Wiadomość z archiwum: sama karta, bez pytania serwera o rozmowę.
  final bool offline;

  /// Ilu uczestników pokazać awatarem (`MAX_USERS`).
  static const maxUsers = 3;

  @override
  State<VideoConfMessageBlock> createState() => _VideoConfMessageBlockState();
}

class _VideoConfMessageBlockState extends State<VideoConfMessageBlock> {
  VideoConference? _info;
  StreamSubscription<RealtimeEvent>? _changes;

  @override
  void initState() {
    super.initState();
    if (widget.offline) return;
    unawaited(_load());
    _changes = widget.account.realtime.events.listen((event) {
      if (event case VideoConferenceChanged(:final rid, :final callId)
          when rid == widget.rid && callId == widget.callId) {
        unawaited(_load());
      }
    });
  }

  @override
  void dispose() {
    unawaited(_changes?.cancel());
    super.dispose();
  }

  Future<void> _load() async {
    final api = widget.account.api;
    if (api is! RcVideoConferenceApi) return;
    try {
      final info = await (api as RcVideoConferenceApi).videoConferenceInfo(
        widget.callId,
      );
      if (mounted) setState(() => _info = info);
    } on RcException {
      // Jak web: bez danych zostaje sama karta.
      return;
    }
  }

  /// Jak web: wejście z wiadomości z mikrofonem, bez kamery.
  void _join() {
    final calls = widget.account.videoConf;
    if (calls == null) return;
    calls.setDevices(mic: true, cam: false);
    unawaited(calls.join(widget.callId));
  }

  void _callBack() {
    final calls = widget.account.videoConf;
    if (calls == null) return;
    calls.setDevices(mic: true, cam: false);
    unawaited(calls.requestStart(widget.rid));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final info = _info;
    if (info == null) {
      return RcUiKitVideoConferenceCard(label: l10n.uiKitVideoConference);
    }
    final t = RcTypography.of(context);
    final c = RcColors.of(context);
    Widget note(String text) =>
        Text(text, style: t.c1.copyWith(color: c.fontSecondaryInfo));
    final notAnswered =
        info.status == VideoConferenceStatus.expired ||
        info.status == VideoConferenceStatus.declined;
    final joined = info.joinedUsers;
    final users = joined.isEmpty
        ? null
        : _JoinedUsers(
            account: widget.account,
            users: joined,
            useRealName: widget.useRealName,
          );
    if (info.ended) {
      final mine = info.createdBy.id == widget.account.session.me.id;
      return RcVideoConfMessage(
        status: RcVideoConfStatus.ended,
        text: l10n.uiKitCallEnded,
        footer: [
          if (info.isDirect) ...[
            if (widget.account.videoConf != null)
              RcButton(
                size: RcButtonSize.small,
                variant: RcButtonVariant.secondary,
                onPressed: _callBack,
                child: Text(mine ? l10n.uiKitCallAgain : l10n.uiKitCallBack),
              ),
            if (notAnswered) note(l10n.uiKitCallNotAnswered),
          ] else if (users != null)
            users
          else if (notAnswered)
            note(l10n.uiKitCallNotAnswered),
        ],
      );
    }
    if (info.isDirect && info.status == VideoConferenceStatus.calling) {
      return RcVideoConfMessage(
        status: RcVideoConfStatus.calling,
        text: l10n.uiKitCalling,
        footer: [note(l10n.uiKitCallWaiting)],
      );
    }
    return RcVideoConfMessage(
      status: RcVideoConfStatus.ongoing,
      text: l10n.uiKitCallOngoing,
      footer: [
        RcButton(
          size: RcButtonSize.small,
          onPressed: widget.account.videoConf == null ? null : _join,
          child: Text(l10n.uiKitCallJoin),
        ),
        ?users,
      ],
    );
  }
}

/// Awatary pierwszych [VideoConfMessageBlock.maxUsers] uczestników i „dołączyli” albo
/// „+N dołączyło”; czytnik dostaje ich imiona.
class _JoinedUsers extends StatelessWidget {
  const _JoinedUsers({
    required this.account,
    required this.users,
    required this.useRealName,
  });

  final Account account;
  final List<VideoConferenceUser> users;
  final bool useRealName;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final c = RcColors.of(context);
    final shown = users.take(VideoConfMessageBlock.maxUsers).toList();
    final more = users.length - shown.length;
    final size = m.videoConfIcon;
    final ratio = MediaQuery.devicePixelRatioOf(context);
    final names = shown.map((u) => u.displayName(useRealName: useRealName));
    return Semantics(
      label: l10n.uiKitCallJoinedNames(names.join(', ')),
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: m.spacing(8),
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            spacing: m.spacing(2),
            children: [
              for (final user in shown)
                RcAvatar(
                  name: user.username ?? user.id,
                  size: size,
                  image: account.media.userAvatar(
                    user.username!,
                    size: size,
                    devicePixelRatio: ratio,
                  ),
                ),
            ],
          ),
          Text(
            more > 0 ? l10n.uiKitCallJoinedMore(more) : l10n.uiKitCallJoined,
            style: t.c1.copyWith(color: c.fontSecondaryInfo),
          ),
        ],
      ),
    );
  }
}
