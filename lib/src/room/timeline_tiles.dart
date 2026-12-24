import 'dart:async';

import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/e2ee/screens/e2ee_message.dart';
import 'package:flutchat/src/emoji/emoji_names.dart';
import 'package:flutchat/src/media/kept_files.dart';
import 'package:flutchat/src/permissions/room_rules.dart';
import 'package:flutchat/src/room/content/message_parts.dart';
import 'package:flutchat/src/room/message_actions.dart';
import 'package:flutchat/src/room/room_cubit.dart';
import 'package:flutchat/src/room/room_scope.dart';
import 'package:flutchat/src/room/text/texts.dart';
import 'package:flutchat/src/room/timeline.dart';
import 'package:flutchat/src/room/timeline_keyboard.dart';
import 'package:flutchat/src/room_info/member_actions.dart';
import 'package:flutchat/src/room_info/room_roles_cubit.dart';
import 'package:flutchat/src/rooms/room_list_peers.dart';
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
    MessageItem(:final message, :final continuation) => TimelineKeyboardTile(
      id: item.key,
      builder: (context, node) => _MessageEntry(
        message: message,
        continuation: continuation,
        onMenu: onMenu,
        focusNode: node,
      ),
    ),
    SystemMessageItem(:final message) => TimelineKeyboardTile(
      id: item.key,
      builder: (context, node) =>
          _SystemEntry(message: message, focusNode: node),
    ),
    DaySeparator(:final day) => DayEntry(day: day),
    UnreadSeparator() => RcUnreadDivider(label: context.l10n.messageTileUnread),
    EphemeralItem(:final message) => TimelineKeyboardTile(
      id: item.key,
      builder: (context, node) => _EphemeralEntry(
        message: message,
        onDismiss: onDismiss == null ? null : () => onDismiss!(message.id),
        focusNode: node,
      ),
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
    // Awatar zmieniony w czasie pracy ma nowy adres, więc widać go od razu.
    etag: context.select<RoomListPeersCubit?, String?>(
      (cubit) => cubit?.state.avatarEtags[username],
    ),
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

class _MessageEntry extends StatefulWidget {
  const _MessageEntry({
    required this.message,
    required this.continuation,
    required this.onMenu,
    this.focusNode,
  });

  final Message message;
  final bool continuation;
  final OpenMessageMenu onMenu;
  final FocusNode? focusNode;

  @override
  State<_MessageEntry> createState() => _MessageEntryState();
}

// Opis dla czytnika ma nazwy emoji reakcji, wczytywane przy pierwszej potrzebie.
class _MessageEntryState extends State<_MessageEntry> with EmojiNamesListener {
  /// Wiadomość ignorowanej osoby pokazana na żądanie (`IgnoredContent` oryginału).
  bool _shown = false;

  @override
  Widget build(BuildContext context) {
    final message = widget.message;
    final continuation = widget.continuation;
    final onMenu = widget.onMenu;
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
    // Pliki usunięte przez serwer po terminie, z kopiami na urządzeniu (ARC-03).
    final kept = keptAttachments(
      message,
      scope.account.media.kept,
      scope.account.media.urls,
    );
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
      canReact: room.rules.canReact(message) && message.archivedAt == null,
    );
    final hidden =
        !_shown &&
        context.select<RoomCubit, bool>(
          (cubit) =>
              cubit.state.rules.entry?.subscription.ignored.contains(
                message.author.id,
              ) ??
              false,
        );
    final failed = message.delivery == DeliveryStatus.failed;
    final idle = !state.busy;
    // Zatrzymana przez szyfrowanie: powód i akcje zamiast „Czeka na sieć” i „Nie wysłano”.
    final block = message.delivery == DeliveryStatus.sent
        ? null
        : message.sendBlock;
    final e2ee = scope.account.e2ee;
    final roles = continuation
        ? const <String>[]
        : context.select<RoomRolesCubit, List<String>>(
            (cubit) => cubit.state.of(message.author.id),
          );
    final onUser = scope.onUser;
    // Odpowiedź z wątku pokazana też w kanale: nad treścią wiadomość, która zaczęła
    // wątek (w panelu wątku zbędna).
    final origin = scope.host == null && message.showInChannel
        ? message.threadId
        : null;
    return RcMessageTile(
      focusNode: widget.focusNode,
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
      roles: roomRoleTags(l10n, roles),
      onAuthor: onUser == null || username == null || continuation
          ? null
          : () => onUser(username),
      authorLabel: l10n.roomUserInfoOf(name),
      time: time,
      timeTooltip: _timeTooltip(l10n, scope, message.ts, time),
      editedLabel: editedText(
        l10n,
        message,
        now: RoomScope.today(context),
        toLocal: scope.toLocal,
        formats: scope.formats,
        useRealName: useRealName,
      ),
      pinnedLabel: message.pinned ? l10n.messageTilePinned : null,
      starredLabel: message.starred.any((user) => user.id == scope.myId)
          ? l10n.messageTileStarred
          : null,
      encryptedLabel: message.e2e == E2eMessageState.encrypted
          ? l10n.e2eMsgEncrypted
          : null,
      archivedLabel: archivedByServer(message, leftAt: scope.room.rules.leftAt)
          ? l10n.messageTileArchived
          : kept != null
          ? l10n.messageTileKeptFiles
          : null,
      editing: state.editing,
      highlighted: state.highlighted,
      pending:
          message.delivery == DeliveryStatus.pending ||
          message.delivery == DeliveryStatus.waiting,
      waitingLabel: message.delivery == DeliveryStatus.waiting && block == null
          ? l10n.messageTileWaiting
          : null,
      failure: failed && block == null
          ? RcMessageFailure(
              label: l10n.messageTileNotSent,
              retryLabel: l10n.messageTileRetry,
              onRetry: idle ? () => room.retry(message.id) : null,
              deleteLabel: l10n.messageTileDelete,
              onDelete: idle ? () => room.discard(message.id) : null,
            )
          : null,
      body: hidden
          ? _IgnoredBody(onShow: () => setState(() => _shown = true))
          : origin == null
          ? parts.body
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: m.spacing(4),
              children: [
                _ThreadOrigin(
                  threadId: origin,
                  // Serwer nie zna wiadomości z archiwum ani pokoju, z którego wyszliśmy.
                  local: scope.room.rules.isLeft || message.archivedAt != null,
                ),
                parts.body,
              ],
            ),
      attachments: hidden ? null : parts.attachments,
      // Niewysłana wiadomość nie ma podglądu linku z serwera, więc powód stoi w jego miejscu.
      linkPreview: block != null
          ? E2eSendBlockNotice(
              reason: block,
              failed: failed,
              onRetry: idle ? () => room.retry(message.id) : null,
              onDiscard: idle ? () => room.discard(message.id) : null,
              onSendUnencrypted: idle && e2ee != null
                  ? () => confirmSendUnencrypted(
                      context,
                      cubit: e2ee,
                      rid: message.rid,
                    )
                  : null,
            )
          : hidden
          ? null
          : parts.linkPreview,
      reactions: hidden ? null : parts.reactions,
      thread: hidden ? null : _metrics(context, scope, message, parts.thread),
      actions: idle ? messageToolbarActions(context, scope, message) : const [],
      menuLabel: l10n.messageTileMore,
      onMenu: idle
          ? (anchor, kind) => onMenu(context, message, anchor, kind)
          : null,
      menuOpen: state.menuOpen,
      semanticLabel: hidden
          ? l10n.roomMessageIgnoredLabel(name)
          : [
              messageSemanticsLabel(
                l10n,
                kept == null ? message : message.copyWith(attachments: kept),
                useRealName: useRealName,
                leftAt: scope.room.rules.leftAt,
                toLocal: scope.toLocal,
                formats: scope.formats,
              ),
              if (kept != null) l10n.messageTileKeptFiles,
            ].join(' '),
    );
  }
}

/// Nad odpowiedzią z wątku pokazaną też w kanale (`tshow`): początek wiadomości, która
/// zaczęła wątek; kliknięcie otwiera wątek (NAP-28, `ThreadMessagePreview` oryginału).
/// Wiadomość spoza wczytanej osi przychodzi z bazy albo z serwera.
class _ThreadOrigin extends StatefulWidget {
  const _ThreadOrigin({required this.threadId, required this.local});

  final String threadId;

  /// Tylko z bazy, bez pytania serwera.
  final bool local;

  @override
  State<_ThreadOrigin> createState() => _ThreadOriginState();
}

class _ThreadOriginState extends State<_ThreadOrigin> {
  Future<Message?>? _fetched;

  Future<Message?> _fetch(RoomScopeData scope) async {
    try {
      return await scope.account.operations.findMessage(
        widget.threadId,
        local: widget.local,
      );
    } on RcException {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scope = RoomScope.of(context);
    final loaded = context.select<RoomCubit, Message?>(
      (cubit) => cubit.state.items
          .whereType<MessageItem>()
          .where((item) => item.message.id == widget.threadId)
          .firstOrNull
          ?.message,
    );
    Widget row(Message? parent) {
      final text = switch (parent) {
        null => '',
        _ => messagePlainText(l10n, parent, toLocal: scope.toLocal),
      };
      final open = scope.onOpenThread;
      return RcThreadOriginRow(
        text: text.isEmpty ? l10n.messageTileThreadOrigin : text,
        semanticLabel: text.isEmpty
            ? l10n.messageTileThreadOrigin
            : l10n.messageTileThreadOriginOf(text),
        onOpen: open == null ? null : () => open(widget.threadId),
      );
    }

    if (loaded != null) return row(loaded);
    return FutureBuilder<Message?>(
      future: _fetched ??= _fetch(scope),
      builder: (context, snapshot) => row(snapshot.data),
    );
  }
}

/// Pod cudzą wiadomością w pokoju rozgłoszeniowym „Odpowiedz” (prywatnie, z cytatem),
/// jak `BroadcastMetrics` oryginału; w panelu wątku go nie ma.
Widget? _metrics(
  BuildContext context,
  RoomScopeData scope,
  Message message,
  Widget? thread,
) {
  final room = context.select<RoomCubit, Room?>(
    (cubit) => cubit.state.rules.entry?.room,
  );
  if (room == null ||
      !room.broadcast ||
      scope.host != null ||
      message.author.id == scope.myId ||
      message.author.username == null ||
      message.delivery != DeliveryStatus.sent ||
      message.archivedAt != null) {
    return thread;
  }
  final reply = Align(
    alignment: AlignmentDirectional.centerStart,
    child: RcButton(
      size: RcButtonSize.small,
      onPressed: () => unawaited(replyPrivately(context, scope, room, message)),
      child: Text(context.l10n.messageTileReply),
    ),
  );
  if (thread == null) return reply;
  return Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: RcMetrics.of(context).spacing(8),
    children: [thread, reply],
  );
}

/// Treść zastępcza wiadomości ignorowanej osoby; kliknięcie albo Enter ją pokazuje.
class _IgnoredBody extends StatelessWidget {
  const _IgnoredBody({required this.onShow});

  final VoidCallback onShow;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: RcTapTarget(
        onTap: onShow,
        expandHitArea: false,
        builder: (context, state) => DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(m.radiusSmall),
            border: state.focused
                ? Border.all(color: c.strokeHighlight, width: m.borderDefault)
                : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                RcDirectionalIcons.chevronRight,
                size: m.iconSizeSmall,
                color: c.fontHint,
              ),
              Flexible(
                child: Text(
                  context.l10n.roomMessageIgnored,
                  style: t.c2.copyWith(color: c.fontHint),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Wiadomość widoczna tylko dla mnie: oznaczenie jak tag roli i zamknięcie (przycisk pod
/// treścią i akcja paska).
class _EphemeralEntry extends StatelessWidget {
  const _EphemeralEntry({
    required this.message,
    required this.onDismiss,
    this.focusNode,
  });

  final Message message;
  final VoidCallback? onDismiss;
  final FocusNode? focusNode;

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
      focusNode: focusNode,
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
  const _SystemEntry({required this.message, this.focusNode});

  final Message message;
  final FocusNode? focusNode;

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
      focusNode: focusNode,
      text: systemMessageText(
        l10n,
        message,
        useRealName: scope.useRealName,
        direction: Directionality.of(context),
      ),
      avatar: RcAvatar(
        name: message.author.username ?? name,
        size: m.systemMessageAvatar,
        image: _userAvatar(context, scope, message, m.systemMessageAvatar),
      ),
      time: time,
      timeTooltip: _timeTooltip(l10n, scope, message.ts, time),
      archivedLabel: archivedByServer(message, leftAt: scope.room.rules.leftAt)
          ? l10n.messageTileArchived
          : null,
    );
  }
}

/// Separator dnia; „Dzisiaj” i „Wczoraj” zmieniają się same po północy.
class DayEntry extends StatelessWidget {
  const DayEntry({required this.day, super.key});

  final CalendarDay day;

  @override
  Widget build(BuildContext context) {
    final scope = RoomScope.of(context);
    return RcDayDivider(
      label: daySeparatorText(
        context.l10n,
        day,
        now: RoomScope.today(context),
        toLocal: scope.toLocal,
        formats: scope.formats,
      ),
    );
  }
}
