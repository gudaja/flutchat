import 'dart:async';

import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/message_lists/message_list_cubit.dart';
import 'package:flutchat/src/room/panels/lists/message_list_panel.dart';
import 'package:flutchat/src/room/panels/room_panels.dart';
import 'package:flutchat/src/room/room_cubit.dart';
import 'package:flutchat/src/room/room_scope.dart';
import 'package:flutchat/src/room/text/texts.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

/// Treść panelu „Wątki” (`/pokoj/<rid>/watki`).
Widget threadsPanel(BuildContext context, RoomPanelArgs args) =>
    ThreadsPanel(args: args);

/// Lista wątków pokoju jak `ThreadList` w oryginale: szukanie, filtr (wszystkie, obserwowane,
/// nieprzeczytane) i strony. Wątek otwiera się w miejscu listy.
class ThreadsPanel extends StatefulWidget {
  const ThreadsPanel({required this.args, super.key});

  final RoomPanelArgs args;

  @override
  State<ThreadsPanel> createState() => _ThreadsPanelState();
}

class _ThreadsPanelState extends State<ThreadsPanel> {
  late final MessageListCubit _list = MessageListCubit(
    rest: RoomScope.of(context).account.api,
    rid: widget.args.rid,
    kind: MessageListKind.threads,
  );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_list.refresh());
    });
  }

  @override
  void dispose() {
    unawaited(_list.close());
    super.dispose();
  }

  String _filterLabel(AppLocalizations l10n, ThreadFilter filter) =>
      switch (filter) {
        ThreadFilter.all => l10n.messageListThreadsAll,
        ThreadFilter.following => l10n.messageListThreadsFollowing,
        ThreadFilter.unread => l10n.messageListThreadsUnread,
      };

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final m = RcMetrics.of(context);
    final entry = context.select<RoomCubit, RoomEntry?>(
      (cubit) => cubit.state.entry,
    );
    return RcContextualBar(
      title: l10n.roomPanelThreads,
      icon: RcIcons.thread,
      onClose: widget.args.close,
      closeLabel: l10n.close,
      child: BlocBuilder<MessageListCubit, MessageListState>(
        bloc: _list,
        builder: (context, state) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.all(m.spacing(16)),
              child: Row(
                spacing: m.spacing(8),
                children: [
                  Expanded(
                    child: RcSearchField(
                      label: l10n.roomPanelThreads,
                      placeholder: l10n.messageListSearch,
                      clearLabel: l10n.messageListSearchClear,
                      onChanged: _list.search,
                    ),
                  ),
                  PanelFilter<ThreadFilter>(
                    value: state.filter,
                    values: ThreadFilter.values,
                    label: (filter) => _filterLabel(l10n, filter),
                    onChanged: (filter) => unawaited(_list.setFilter(filter)),
                  ),
                ],
              ),
            ),
            Expanded(
              child: switch (state.status) {
                MessageListStatus.idle || MessageListStatus.loading => Center(
                  child: RcLoadingIndicator(label: context.l10n.loading),
                ),
                MessageListStatus.failed => PanelNotice(
                  text: [
                    l10n.messageListLoadFailed,
                    if (state.failure case final failure?)
                      failureMessage(l10n, failure),
                  ].join(' '),
                  onRetry: _list.refresh,
                ),
                MessageListStatus.ready when state.messages.isEmpty =>
                  PanelNotice(text: l10n.messageListEmptyThreads),
                MessageListStatus.ready => PagedList(
                  itemCount: state.messages.length,
                  hasMore: state.hasMore,
                  loadingMore: state.loadingMore,
                  failure: state.failure,
                  onLoadMore: _list.loadMore,
                  itemBuilder: (context, i) {
                    final parent = state.messages[i];
                    return ThreadRow(
                      key: ValueKey(parent.id),
                      parent: parent,
                      unread: entry?.isThreadUnread(parent.id) ?? false,
                      mentioned: entry?.isThreadMentioned(parent.id) ?? false,
                      onOpen: () => widget.args.open(
                        RoomPanelIds.thread,
                        param: parent.id,
                      ),
                    );
                  },
                ),
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// Wątek na liście: autor, czas, początek wiadomości, liczba odpowiedzi z czasem ostatniej,
/// obserwowanie i plakietka nieprzeczytanych (wzmianka czerwona, jak w oryginale).
class ThreadRow extends StatelessWidget {
  const ThreadRow({
    required this.parent,
    required this.unread,
    required this.mentioned,
    required this.onOpen,
    super.key,
  });

  final Message parent;
  final bool unread;
  final bool mentioned;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scope = RoomScope.of(context);
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final name = authorName(parent, useRealName: scope.useRealName);
    final username = parent.author.username;
    final text = messagePlainText(l10n, parent, toLocal: scope.toLocal);
    final time = messageTimeText(
      l10n,
      parent.ts,
      formats: scope.formats,
      toLocal: scope.toLocal,
    );
    final replies = l10n.contentThreadReplies(parent.threadCount);
    final last = parent.threadLastReplyAt;
    final repliesText = last == null
        ? replies
        : l10n.contentWithTime(
            replies,
            roomListTimeText(
              l10n,
              last,
              now: scope.clock.now(),
              toLocal: scope.toLocal,
            ),
          );
    final following = parent.threadParticipants.contains(scope.myId);
    final badge = unread
        ? RcBadge.small(
            variant: mentioned ? RcBadgeVariant.danger : RcBadgeVariant.primary,
            semanticLabel: mentioned
                ? l10n.messageListThreadMention
                : l10n.messageListThreadUnread,
          )
        : null;
    return RcTapTarget(
      onTap: onOpen,
      semanticLabel: [
        name,
        time,
        text,
        repliesText,
        if (following) l10n.messageListThreadsFollowing,
        if (unread && mentioned)
          l10n.messageListThreadMention
        else if (unread)
          l10n.messageListThreadUnread,
      ].where((part) => part.isNotEmpty).join(', '),
      excludeVisualSemantics: true,
      builder: (context, state) => Container(
        color: state.hovered || state.focused || state.pressed
            ? c.surfaceHover
            : null,
        padding: m.messagePadding,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: m.messageAvatarGap,
          children: [
            RcAvatar(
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
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: m.spacing(2),
                children: [
                  Row(
                    spacing: m.spacing(4),
                    children: [
                      Flexible(
                        child: Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: t.p2b.copyWith(color: c.fontTitlesLabels),
                        ),
                      ),
                      Text(time, style: t.c1.copyWith(color: c.fontAnnotation)),
                    ],
                  ),
                  if (text.isNotEmpty)
                    Text(
                      text,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: t.p2.copyWith(color: c.fontDefault),
                    ),
                  Row(
                    spacing: m.spacing(4),
                    children: [
                      Icon(
                        RcIcons.thread,
                        size: m.iconSizeSmall,
                        color: c.fontInfo,
                      ),
                      Flexible(
                        child: Text(
                          repliesText,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: t.micro.copyWith(color: c.fontInfo),
                        ),
                      ),
                      if (following)
                        Icon(
                          RcIcons.bell,
                          size: m.iconSizeSmall,
                          color: c.fontSecondaryInfo,
                        ),
                    ],
                  ),
                ],
              ),
            ),
            ?badge,
          ],
        ),
      ),
    );
  }
}
