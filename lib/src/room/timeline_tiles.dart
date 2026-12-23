import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/permissions/room_rules.dart';
import 'package:flutchat/src/room/content/message_parts.dart';
import 'package:flutchat/src/room/message_actions.dart';
import 'package:flutchat/src/room/room_cubit.dart';
import 'package:flutchat/src/room/room_scope.dart';
import 'package:flutchat/src/room/text/texts.dart';
import 'package:flutchat/src/room/timeline.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

/// Stan kafelków zmieniany poza wiadomością: trwająca operacja, edycja w polu i otwarte
/// menu. Zmiana powiadamia tylko kafelki wiadomości, których dotyczy.
class TileStates extends InheritedModel<String> {
  const TileStates({
    required this.busy,
    required this.editingId,
    required this.menuId,
    required super.child,
    this.highlightedId,
    super.key,
  });

  final Set<String> busy;
  final String? editingId;
  final String? menuId;

  /// Wiadomość wyróżniona po przejściu do niej (z listy, linku albo adresu).
  final String? highlightedId;

  static ({bool busy, bool editing, bool menuOpen, bool highlighted}) of(
    BuildContext context,
    String id,
  ) {
    final states = InheritedModel.inheritFrom<TileStates>(context, aspect: id)!;
    return (
      busy: states.busy.contains(id),
      editing: states.editingId == id,
      menuOpen: states.menuId == id,
      highlighted: states.highlightedId == id,
    );
  }

  @override
  bool updateShouldNotify(TileStates old) =>
      !setEquals(old.busy, busy) ||
      old.editingId != editingId ||
      old.menuId != menuId ||
      old.highlightedId != highlightedId;

  @override
  bool updateShouldNotifyDependent(TileStates old, Set<String> aspects) =>
      aspects.any(
        (id) =>
            old.busy.contains(id) != busy.contains(id) ||
            (old.editingId == id) != (editingId == id) ||
            (old.menuId == id) != (menuId == id) ||
            (old.highlightedId == id) != (highlightedId == id),
      );
}

/// Otwiera menu wiadomości z osi (oś pamięta, która wiadomość ma otwarte menu).
typedef OpenMessageMenu = void Function(
  BuildContext context,
  Message message,
  Rect anchor,
  PointerDeviceKind? pointerKind,
);

/// Element osi rozmowy: wiadomość, wiadomość systemowa albo separator.
class TimelineEntry extends StatelessWidget {
  const TimelineEntry({
    required this.item,
    required this.onMenu,
    this.onDismiss,
    super.key,
  });

  final TimelineItem item;
  final OpenMessageMenu onMenu;

  /// Zamknięcie wiadomości widocznej tylko dla mnie ([EphemeralItem]).
  final void Function(String messageId)? onDismiss;

  @override
  Widget build(BuildContext context) => switch (item) {
    MessageItem(:final message, :final continuation) => _MessageEntry(
      message: message,
      continuation: continuation,
      onMenu: onMenu,
    ),
    SystemMessageItem(:final message) => _SystemEntry(message: message),
    DaySeparator(:final day) => _DayEntry(day: day),
    UnreadSeparator() => RcUnreadDivider(label: context.l10n.messageTileUnread),
    EphemeralItem(:final message) => _EphemeralEntry(
      message: message,
      onDismiss: onDismiss == null ? null : () => onDismiss!(message.id),
    ),
  };
}

/// Z reguł pokoju tylko to, od czego zależy pasek akcji kafelka; zmiana pokoju z każdą
/// nową wiadomością (ostatnia wiadomość, liczniki) nie przebudowuje kafelków.
Object _toolbarRules(RoomRules rules) => (
  rules.writeBlock,
  rules.entry?.room?.reactWhenReadOnly,
  rules.entry?.room?.muted.contains(rules.me.username),
  rules.entry?.room?.broadcast,
  rules.permissions,
  rules.settings,
);

ImageProvider? _userAvatar(
  BuildContext context,
  RoomScopeData scope,
  Message message,
  double size,
) {
  final username = message.author.username;
  if (username == null) return null;
  return scope.account.media.userAvatar(
    username,
    size: size,
    devicePixelRatio: MediaQuery.devicePixelRatioOf(context),
  );
}

String _timeTooltip(
  AppLocalizations l10n,
  RoomScopeData scope,
  DateTime ts,
  String time,
) => [
  messageDateText(
    l10n,
    CalendarDay.of(scope.toLocal(ts)),
    formats: scope.formats,
  ),
  time,
].join(' ');

class _MessageEntry extends StatelessWidget {
  const _MessageEntry({
    required this.message,
    required this.continuation,
    required this.onMenu,
  });

  final Message message;
  final bool continuation;
  final OpenMessageMenu onMenu;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scope = RoomScope.of(context);
    final m = RcMetrics.of(context);
    final state = TileStates.of(context, message.id);
    context.select<RoomCubit, Object>(
      (cubit) => _toolbarRules(cubit.state.rules),
    );
    final room = scope.target;
    final useRealName = scope.useRealName;
    final name = authorName(message, useRealName: useRealName);
    final username = message.author.username;
    final time = messageTimeText(
      l10n,
      message.ts,
      formats: scope.formats,
      toLocal: scope.toLocal,
    );
    final parts = buildMessageParts(
      context,
      message,
      account: scope.account,
      useRealName: useRealName,
      actions: scope.partsActions,
      canReact: room.rules.canReact(message),
    );
    final failed = message.delivery == DeliveryStatus.failed;
    final idle = !state.busy;
    return RcMessageTile(
      sequential: continuation,
      avatar: continuation
          ? null
          : RcAvatar(
              name: username ?? name,
              size: m.messageAvatar,
              image: _userAvatar(context, scope, message, m.messageAvatar),
            ),
      name: name,
      // Przy nazwiskach oryginał pokazuje obok login.
      username:
          useRealName &&
              (message.alias ?? '').isEmpty &&
              username != null &&
              username != name
          ? '@$username'
          : null,
      time: time,
      timeTooltip: _timeTooltip(l10n, scope, message.ts, time),
      editedLabel: editedText(
        l10n,
        message,
        now: scope.clock.now(),
        toLocal: scope.toLocal,
        formats: scope.formats,
        useRealName: useRealName,
      ),
      pinnedLabel: message.pinned ? l10n.messageTilePinned : null,
      starredLabel: message.starred.any((user) => user.id == scope.myId)
          ? l10n.messageTileStarred
          : null,
      editing: state.editing,
      highlighted: state.highlighted,
      pending:
          message.delivery == DeliveryStatus.pending ||
          message.delivery == DeliveryStatus.waiting,
      waitingLabel: message.delivery == DeliveryStatus.waiting
          ? l10n.messageTileWaiting
          : null,
      failure: failed
          ? RcMessageFailure(
              label: l10n.messageTileNotSent,
              retryLabel: l10n.messageTileRetry,
              onRetry: idle ? () => room.retry(message.id) : null,
              deleteLabel: l10n.messageTileDelete,
              onDelete: idle ? () => room.discard(message.id) : null,
            )
          : null,
      body: parts.body,
      attachments: parts.attachments,
      linkPreview: parts.linkPreview,
      reactions: parts.reactions,
      thread: parts.thread,
      actions: idle ? messageToolbarActions(context, scope, message) : const [],
      menuLabel: l10n.messageTileMore,
      onMenu: idle
          ? (anchor, kind) => onMenu(context, message, anchor, kind)
          : null,
      menuOpen: state.menuOpen,
      semanticLabel: messageSemanticsLabel(
        l10n,
        message,
        useRealName: useRealName,
        toLocal: scope.toLocal,
        formats: scope.formats,
      ),
    );
  }
}

/// Wiadomość widoczna tylko dla mnie: oznaczenie jak tag roli i zamknięcie (przycisk pod
/// treścią i akcja paska).
class _EphemeralEntry extends StatelessWidget {
  const _EphemeralEntry({required this.message, required this.onDismiss});

  final Message message;
  final VoidCallback? onDismiss;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scope = RoomScope.of(context);
    final m = RcMetrics.of(context);
    final name = authorName(message, useRealName: scope.useRealName);
    final time = messageTimeText(
      l10n,
      message.ts,
      formats: scope.formats,
      toLocal: scope.toLocal,
    );
    final parts = buildMessageParts(
      context,
      message,
      account: scope.account,
      useRealName: scope.useRealName,
      actions: scope.partsActions,
      canReact: false,
    );
    final dismiss = onDismiss;
    return RcMessageTile(
      avatar: RcAvatar(
        name: message.author.username ?? name,
        size: m.messageAvatar,
        image: _userAvatar(context, scope, message, m.messageAvatar),
      ),
      name: name,
      roles: [l10n.commandEphemeral],
      time: time,
      timeTooltip: _timeTooltip(l10n, scope, message.ts, time),
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: m.spacing(4),
        children: [
          parts.body,
          if (dismiss != null)
            RcButton(
              variant: RcButtonVariant.secondary,
              size: RcButtonSize.small,
              onPressed: dismiss,
              child: Text(l10n.commandDismiss),
            ),
        ],
      ),
      attachments: parts.attachments,
      actions: [
        if (dismiss != null)
          RcMessageAction(
            icon: RcIcons.cross,
            label: l10n.commandDismiss,
            onPressed: dismiss,
          ),
      ],
      semanticLabel: [
        l10n.commandEphemeral,
        messageSemanticsLabel(
          l10n,
          message,
          useRealName: scope.useRealName,
          toLocal: scope.toLocal,
          formats: scope.formats,
        ),
      ].join(', '),
    );
  }
}

class _SystemEntry extends StatelessWidget {
  const _SystemEntry({required this.message});

  final Message message;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scope = RoomScope.of(context);
    final m = RcMetrics.of(context);
    final time = messageTimeText(
      l10n,
      message.ts,
      formats: scope.formats,
      toLocal: scope.toLocal,
    );
    final name = authorName(message, useRealName: scope.useRealName);
    return RcSystemMessageTile(
      text: systemMessageText(l10n, message, useRealName: scope.useRealName),
      avatar: RcAvatar(
        name: message.author.username ?? name,
        size: m.systemMessageAvatar,
        image: _userAvatar(context, scope, message, m.systemMessageAvatar),
      ),
      time: time,
      timeTooltip: _timeTooltip(l10n, scope, message.ts, time),
    );
  }
}

class _DayEntry extends StatelessWidget {
  const _DayEntry({required this.day});

  final CalendarDay day;

  @override
  Widget build(BuildContext context) {
    final scope = RoomScope.of(context);
    return RcDayDivider(
      label: daySeparatorText(
        context.l10n,
        day,
        now: scope.clock.now(),
        toLocal: scope.toLocal,
        formats: scope.formats,
      ),
    );
  }
}
