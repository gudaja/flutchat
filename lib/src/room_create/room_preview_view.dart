import 'dart:async';

import 'package:flutchat/src/app/failures.dart';
import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/room/content/message_parts.dart';
import 'package:flutchat/src/room/room_scope.dart';
import 'package:flutchat/src/room/text/texts.dart';
import 'package:flutchat/src/room/timeline.dart';
import 'package:flutchat/src/room/timeline_tiles.dart';
import 'package:flutchat/src/room_create/room_preview_cubit.dart';
import 'package:flutchat/src/session/account.dart';
import 'package:flutchat/src/teams/team_parent_link.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

/// Kanał, do którego nie należę (`RoomNotFound`/podgląd oryginału): nagłówek, historia
/// tylko do odczytu (z `preview-c-room`) i pasek „Dołącz” zamiast pola wiadomości, z hasłem,
/// gdy pokój go wymaga. Po dołączeniu [onJoined] (ekran otwiera zwykły widok pokoju).
class RoomPreview extends StatefulWidget {
  const RoomPreview({required this.rid, required this.onJoined, super.key});

  final String rid;
  final VoidCallback onJoined;

  @override
  State<RoomPreview> createState() => _RoomPreviewState();
}

class _RoomPreviewState extends State<RoomPreview> {
  late final RoomScopeData _scope = RoomScope.read(context);
  Account get _account => _scope.account;
  late final RoomPreviewCubit _cubit = RoomPreviewCubit(
    rid: widget.rid,
    rooms: _account.data.rooms,
    operations: _account.roomOperations,
    me: _account.session.me,
    permissions: _account.permissions,
  );
  final _joinCode = TextEditingController();

  @override
  void dispose() {
    unawaited(_cubit.close());
    _joinCode.dispose();
    super.dispose();
  }

  Future<void> _join() async {
    final state = _cubit.state;
    if (state.needsJoinCode && _joinCode.text.trim().isEmpty) return;
    await _cubit.join(joinCode: state.needsJoinCode ? _joinCode.text : null);
  }

  @override
  Widget build(BuildContext context) =>
      BlocConsumer<RoomPreviewCubit, RoomPreviewState>(
        bloc: _cubit,
        listenWhen: (previous, current) => !previous.joined && current.joined,
        listener: (context, state) => widget.onJoined(),
        builder: (context, state) {
          final room = state.room;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (room != null)
                RcRoomHeader(
                  title: room.friendlyName ?? room.name ?? '',
                  icon: room.teamMain
                      ? (room.type == RoomType.privateGroup
                            ? RcIcons.teamLock
                            : RcIcons.team)
                      : room.type == RoomType.privateGroup
                      ? RcIcons.hashLock
                      : RcIcons.hash,
                  topic: room.topic,
                  // Jak w zwykłym nagłówku: zespół kanału, gdy jest publiczny
                  // albo do niego należę.
                  parent: switch ((room.teamId, _account.teams)) {
                    (final teamId?, final teams?) when !room.teamMain =>
                      TeamParentLink(api: teams, teamId: teamId),
                    _ => null,
                  },
                ),
              Expanded(child: _body(context, state)),
              if (state.status == RoomPreviewStatus.ready && room != null)
                SafeArea(top: false, child: _joinBar(context, state)),
            ],
          );
        },
      );

  Widget _body(BuildContext context, RoomPreviewState state) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    Widget notice(String text, {bool error = false}) => Center(
      child: Padding(
        padding: EdgeInsets.all(m.spacing(24)),
        child: Semantics(
          liveRegion: error,
          child: Text(
            text,
            textAlign: TextAlign.center,
            style: t.p2.copyWith(
              color: error ? c.fontDanger : c.fontSecondaryInfo,
            ),
          ),
        ),
      ),
    );
    switch (state.status) {
      case RoomPreviewStatus.loading:
        return const Center(child: CircularProgressIndicator());
      case RoomPreviewStatus.failed:
        // Pokój usunięty przez kogoś innego to nie błąd wczytania, tylko brak pokoju.
        final missing =
            state.failure?.kind == FailureKind.forbidden ||
            state.failure?.code == RoomErrorCodes.notFound;
        return notice(
          missing ? l10n.roomNotFound : l10n.roomJoinLoadFailed,
          error: !missing,
        );
      case RoomPreviewStatus.ready:
    }
    if (!state.rules.canPreview) {
      return notice(l10n.roomJoinNoPreview);
    }
    if (state.messages.isEmpty) return notice(l10n.roomJoinEmpty);
    final items = buildTimeline(state.messages, toLocal: _scope.toLocal);
    return ListView.builder(
      reverse: true,
      padding: EdgeInsets.symmetric(vertical: m.spacing(8)),
      itemCount: items.length + (state.hasOlder ? 1 : 0),
      itemBuilder: (context, index) {
        if (index == items.length) {
          return Center(
            child: Padding(
              padding: EdgeInsets.all(m.spacing(8)),
              child: RcButton(
                variant: RcButtonVariant.secondary,
                size: RcButtonSize.small,
                onPressed: state.loadingOlder
                    ? null
                    : () => unawaited(_cubit.loadOlder()),
                child: Text(l10n.roomJoinLoadOlder),
              ),
            ),
          );
        }
        return switch (items[index]) {
          DaySeparator(:final day) => DayEntry(day: day),
          MessageItem(:final message) ||
          SystemMessageItem(:final message) ||
          EphemeralItem(
            :final message,
          ) => _PreviewMessage(message: message, scope: _scope),
          UnreadSeparator() => const SizedBox.shrink(),
        };
      },
    );
  }

  Widget _joinBar(BuildContext context, RoomPreviewState state) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final rules = state.rules;
    if (!rules.canJoin) {
      return Padding(
        padding: EdgeInsets.all(m.spacing(16)),
        child: Text(
          l10n.roomJoinNotAllowed,
          textAlign: TextAlign.center,
          style: t.p2.copyWith(color: c.fontSecondaryInfo),
        ),
      );
    }
    final error = switch (state.joinFailure) {
      null => null,
      _ when state.wrongJoinCode => l10n.roomJoinWrongPassword,
      final failure => failureMessage(l10n, failure),
    };
    return DecoratedBox(
      decoration: BoxDecoration(
        color: c.surfaceTint,
        border: Border(
          top: BorderSide(color: c.strokeExtraLight, width: m.borderDefault),
        ),
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: m.composerPaddingH,
          vertical: m.spacing(16),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              l10n.roomJoinHint,
              textAlign: TextAlign.center,
              style: t.p2.copyWith(color: c.fontDefault),
            ),
            SizedBox(height: m.spacing(12)),
            if (state.needsJoinCode) ...[
              RcPasswordField(
                controller: _joinCode,
                showLabel: l10n.loginShowPassword,
                hideLabel: l10n.loginHidePassword,
                label: l10n.roomJoinPassword,
                autofillHints: const [],
                errorText: error,
                onSubmitted: (_) => unawaited(_join()),
              ),
              SizedBox(height: m.spacing(12)),
            ] else if (error != null) ...[
              Semantics(
                liveRegion: true,
                child: Text(
                  error,
                  textAlign: TextAlign.center,
                  style: t.p2.copyWith(color: c.fontDanger),
                ),
              ),
              SizedBox(height: m.spacing(12)),
            ],
            Center(
              child: RcButton(
                size: RcButtonSize.medium,
                onPressed: state.joining ? null : () => unawaited(_join()),
                child: Text(l10n.roomJoin),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Wiadomość podglądu: jak na osi, bez akcji i reakcji.
class _PreviewMessage extends StatelessWidget {
  const _PreviewMessage({required this.message, required this.scope});

  final Message message;
  final RoomScopeData scope;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final m = RcMetrics.of(context);
    if (message.isSystem) {
      return RcSystemMessageTile(
        text: systemMessageText(l10n, message, useRealName: scope.useRealName),
        time: messageTimeText(
          l10n,
          message.ts,
          formats: scope.formats,
          toLocal: scope.toLocal,
        ),
      );
    }
    final name = authorName(message, useRealName: scope.useRealName);
    final username = message.author.username;
    final parts = buildMessageParts(
      context,
      message,
      account: scope.account,
      useRealName: scope.useRealName,
      actions: scope.partsActions,
      canReact: false,
    );
    return RcMessageTile(
      avatar: RcAvatar(
        name: username ?? name,
        size: m.messageAvatar,
        image: username == null
            ? null
            : scope.account.media.userAvatar(
                username,
                size: m.messageAvatar,
                devicePixelRatio: MediaQuery.devicePixelRatioOf(context),
              ),
      ),
      name: name,
      time: messageTimeText(
        l10n,
        message.ts,
        formats: scope.formats,
        toLocal: scope.toLocal,
      ),
      body: parts.body,
      attachments: parts.attachments,
      linkPreview: parts.linkPreview,
      reactions: parts.reactions,
      semanticLabel: messageSemanticsLabel(
        l10n,
        message,
        useRealName: scope.useRealName,
        toLocal: scope.toLocal,
        formats: scope.formats,
      ),
    );
  }
}
