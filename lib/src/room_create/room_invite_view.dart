import 'dart:async';

import 'package:flutchat/src/app/failures.dart';
import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/app/layout.dart';
import 'package:flutchat/src/app/routes.dart';
import 'package:flutchat/src/room_info/panel_parts.dart';
import 'package:flutchat/src/rooms/room_list_pane.dart';
import 'package:flutchat/src/session/account.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

/// Zaproszenie do pokoju czekające na odpowiedź (`RoomInvite` oryginału, RL-15):
/// nagłówek bez akcji, kto zaprasza, „Odrzuć” (z potwierdzeniem) i „Przyjmij”.
///
/// Historii pokoju nie pobiera nic, dopóki zaproszenie nie zostanie przyjęte
/// (`SyncEngine` pomija takie pokoje); po przyjęciu serwer zdejmuje status
/// subskrypcji, a ekran pokoju buduje się od nowa jako zwykła rozmowa.
class RoomInviteView extends StatefulWidget {
  const RoomInviteView({required this.account, required this.entry, super.key});

  final Account account;
  final RoomEntry entry;

  @override
  State<RoomInviteView> createState() => _RoomInviteViewState();
}

class _RoomInviteViewState extends State<RoomInviteView> {
  bool _busy = false;

  RoomEntry get _entry => widget.entry;

  String _inviterName(UserRef inviter) =>
      inviter.name?.trim().isNotEmpty ?? false
      ? inviter.name!
      : inviter.username ?? inviter.id;

  Future<void> _reply({required bool accept}) async {
    final api = widget.account.invites;
    if (api == null) return;
    final l10n = context.l10n;
    final router = GoRouter.of(context);
    if (!accept) {
      final inviter = _entry.subscription.inviter;
      final who = inviter == null ? '' : _inviterName(inviter);
      final title = _entry.title(useRealName: true);
      if (!await confirmAction(
        context,
        title: l10n.roomInviteRejectTitle,
        body: _entry.subscription.type == RoomType.direct
            ? l10n.roomInviteRejectDmBody(who)
            : l10n.roomInviteRejectRoomBody(who, title),
        confirm: l10n.roomInviteReject,
      )) {
        return;
      }
    }
    if (!mounted) return;
    setState(() => _busy = true);
    try {
      await api.replyToInvite(_entry.rid, accept: accept);
      if (!accept) router.go(Routes.rooms);
    } on RcException catch (error) {
      if (mounted) showFailure(context, Failure.fromRc(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final wide = isWideLayout(context);
    final inviter = _entry.subscription.inviter;
    final idle = !_busy && widget.account.invites != null;
    void back() => context.go(Routes.rooms);
    // Na wąskim oknie, jak ekran pokoju: „wstecz” i Esc wracają do listy.
    return PopScope(
      canPop: wide,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !wide) back();
      },
      child: CallbackShortcuts(
        bindings: {
          if (!wide) const SingleActivator(LogicalKeyboardKey.escape): back,
        },
        child: Focus(
          autofocus: !wide,
          child: ColoredBox(
            color: c.surfaceRoom,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Oryginał chowa w zaproszeniu wszystkie akcje nagłówka.
                RcRoomHeader(
                  title: _entry.title(useRealName: true),
                  icon: roomTypeIcon(_entry),
                ),
                Expanded(
                  child: Center(
                    child: SingleChildScrollView(
                      padding: EdgeInsets.all(m.spacing(24)),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(maxWidth: m.modalWidth),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Semantics(
                              header: true,
                              child: Text(
                                l10n.roomInviteTitle,
                                textAlign: TextAlign.center,
                                style: t.h3.copyWith(color: c.fontTitlesLabels),
                              ),
                            ),
                            SizedBox(height: m.spacing(8)),
                            Text(
                              l10n.roomInviteBody,
                              textAlign: TextAlign.center,
                              style: t.p2.copyWith(color: c.fontDefault),
                            ),
                            if (inviter != null) ...[
                              SizedBox(height: m.spacing(16)),
                              _Inviter(
                                account: widget.account,
                                inviter: inviter,
                                name: _inviterName(inviter),
                              ),
                            ],
                            SizedBox(height: m.spacing(24)),
                            Wrap(
                              alignment: WrapAlignment.center,
                              spacing: m.spacing(8),
                              runSpacing: m.spacing(8),
                              children: [
                                RcButton(
                                  variant: RcButtonVariant.secondaryDanger,
                                  onPressed: idle
                                      ? () => unawaited(_reply(accept: false))
                                      : null,
                                  child: Text(l10n.roomInviteReject),
                                ),
                                RcButton(
                                  onPressed: idle
                                      ? () => unawaited(_reply(accept: true))
                                      : null,
                                  child: Text(l10n.roomInviteAccept),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Zapraszający: awatar, nazwa i login (`InvitationBadge`/`RoomInvite` oryginału).
class _Inviter extends StatelessWidget {
  const _Inviter({
    required this.account,
    required this.inviter,
    required this.name,
  });

  final Account account;
  final UserRef inviter;
  final String name;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final username = inviter.username;
    return Semantics(
      label: context.l10n.roomInviteFrom(
        username == null || username == name ? name : '$name (@$username)',
      ),
      child: ExcludeSemantics(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            RcAvatar(
              name: username ?? name,
              size: m.memberAvatar,
              image: username == null
                  ? null
                  : account.media.userAvatar(
                      username,
                      size: m.memberAvatar,
                      devicePixelRatio: MediaQuery.devicePixelRatioOf(context),
                    ),
            ),
            SizedBox(width: m.spacing(8)),
            Flexible(
              child: Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: t.p2b.copyWith(color: c.fontTitlesLabels),
              ),
            ),
            if (username != null && username != name) ...[
              SizedBox(width: m.spacing(4)),
              Flexible(
                child: Text(
                  '@$username',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: t.p2.copyWith(color: c.fontSecondaryInfo),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
