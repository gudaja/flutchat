import 'dart:async';

import 'package:flutchat/src/app/failures.dart';
import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/room/content/message_parts.dart';
import 'package:flutchat/src/room/panels/room_panels.dart';
import 'package:flutchat/src/room/room_scope.dart';
import 'package:flutchat/src/room/text/texts.dart';
import 'package:flutchat/src/room/timeline.dart';
import 'package:flutchat/src/room/timeline_tiles.dart';
import 'package:flutchat/src/room_create/room_preview_cubit.dart';
import 'package:flutchat/src/session/account.dart';
import 'package:flutchat/src/teams/team_parent_link.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

/// Kanał, do którego nie należę (`RoomNotFound`/podgląd oryginału): nagłówek, historia
/// tylko do odczytu (z `preview-c-room`) i pasek „Dołącz” zamiast pola wiadomości, z hasłem,
/// gdy pokój go wymaga. Po dołączeniu [onJoined] (ekran otwiera zwykły widok pokoju).
///
/// W nagłówku akcje „Informacje o pokoju” i „Członkowie” jak w web (NAP-23); członkowie
/// tylko przy prawie do listy (`RoomAdminRules.canViewMembers`). Dostępne panele podgląd
/// zgłasza przez [onPanelsChanged] (także po zmianie uprawnień na żywo), a otwiera przez
/// [onPanel].
class RoomPreview extends StatefulWidget {
  const RoomPreview({
    required this.rid,
    required this.onJoined,
    this.activePanel,
    this.onPanel,
    this.onPanelsChanged,
    super.key,
  });

  final String rid;
  final VoidCallback onJoined;

  /// Otwarty panel: jego przycisk jest wciśnięty.
  final String? activePanel;

  /// Akcja nagłówka; `opener` dostanie fokus po zamknięciu panelu.
  final void Function(String panel, FocusNode opener)? onPanel;
  final ValueChanged<Set<String>>? onPanelsChanged;

  @override
  State<RoomPreview> createState() => _RoomPreviewState();
}

class _RoomPreviewState extends State<RoomPreview> {
  late final RoomScopeData _scope = RoomScope.read(context);
  Account get _account => _scope.account;
  bool _joinedReported = false;
  late final RoomPreviewCubit _cubit = RoomPreviewCubit(
    rid: widget.rid,
    rooms: _account.data.rooms,
    operations: _account.roomOperations,
    me: _account.session.me,
    permissions: _account.permissions,
  );
  final _joinCode = TextEditingController();
  final _nodes = <String, FocusNode>{};
  Set<String> _panels = const {};

  FocusNode _node(String id) =>
      _nodes[id] ??= FocusNode(debugLabel: 'Akcja podglądu $id');

  static Set<String> _panelsOf(RoomPreviewState state) {
    if (state.room == null || state.status != RoomPreviewStatus.ready) {
      return const {};
    }
    return {
      RoomPanelIds.info,
      if (state.rules.canViewMembers) RoomPanelIds.members,
    };
  }

  void _reportPanels(RoomPreviewState state) {
    final panels = _panelsOf(state);
    if (setEquals(panels, _panels)) return;
    _panels = panels;
    widget.onPanelsChanged?.call(panels);
  }

  @override
  void dispose() {
    unawaited(_cubit.close());
    _joinCode.dispose();
    for (final node in _nodes.values) {
      node.dispose();
    }
    // Strona pokoju nie może dalej otwierać paneli podglądu.
    if (_panels.isNotEmpty) widget.onPanelsChanged?.call(const {});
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
        listener: (context, state) {
          _reportPanels(state);
          if (state.joined && !_joinedReported) {
            _joinedReported = true;
            widget.onJoined();
          }
        },
        builder: (context, state) {
          final room = state.room;
          final l10n = context.l10n;
          // Bez [RoomPreview.onPanel] (podgląd poza stroną pokoju) nie ma czego otworzyć.
          final panels = widget.onPanel == null
              ? const <String>{}
              : _panelsOf(state);
          Widget action(String id, IconData icon, String label) => RcIconButton(
            icon: icon,
            semanticLabel: label,
            active: widget.activePanel == id,
            focusNode: _node(id),
            onPressed: () => widget.onPanel?.call(id, _node(id)),
          );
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
                  actions: [
                    if (panels.contains(RoomPanelIds.info))
                      action(
                        RoomPanelIds.info,
                        RcIcons.infoCircled,
                        l10n.roomPanelInfo,
                      ),
                    if (panels.contains(RoomPanelIds.members))
                      action(
                        RoomPanelIds.members,
                        RcIcons.members,
                        l10n.roomPanelMembers,
                      ),
                  ],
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
          container: true,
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
        return Center(child: RcLoadingIndicator(label: context.l10n.loading));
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
                container: true,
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
        text: systemMessageText(
          l10n,
          message,
          useRealName: scope.useRealName,
          direction: Directionality.of(context),
        ),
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
