import 'dart:async';

import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/app/routes.dart';
import 'package:flutchat/src/message_lists/discussion_list_cubit.dart';
import 'package:flutchat/src/message_lists/message_list_cubit.dart';
import 'package:flutchat/src/room/panels/lists/message_list_panel.dart';
import 'package:flutchat/src/room/panels/room_panel.dart';
import 'package:flutchat/src/room/room_cubit.dart';
import 'package:flutchat/src/room/room_scope.dart';
import 'package:flutchat/src/room/text/texts.dart';
import 'package:flutchat/src/room_create/create_dialogs.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

/// Treść panelu „Dyskusje” (`/pokoj/<rid>/dyskusje`).
Widget discussionsPanel(BuildContext context, RoomPanelArgs args) =>
    DiscussionsPanel(args: args);

/// Dyskusje pokoju (`rooms.getDiscussions`) z szukaniem i stronami; „Nowa dyskusja” otwiera
/// okno tworzenia, a wybrana dyskusja otwiera się jak pokój.
class DiscussionsPanel extends StatefulWidget {
  const DiscussionsPanel({required this.args, super.key});

  final RoomPanelArgs args;

  @override
  State<DiscussionsPanel> createState() => _DiscussionsPanelState();
}

class _DiscussionsPanelState extends State<DiscussionsPanel> {
  late final DiscussionListCubit _list = DiscussionListCubit(
    rest: RoomScope.of(context).account.api,
    rid: widget.args.rid,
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

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final m = RcMetrics.of(context);
    final scope = RoomScope.of(context);
    final canCreate = context.select<RoomCubit, bool>(
      (cubit) => cubit.state.rules.canStartDiscussion,
    );
    return RcContextualBar(
      title: l10n.roomPanelDiscussions,
      icon: RcIcons.discussion,
      onClose: widget.args.close,
      closeLabel: l10n.close,
      footer: canCreate
          ? RcButton(
              variant: RcButtonVariant.secondary,
              onPressed: () => unawaited(
                showCreateDiscussion(
                  context,
                  account: scope.account,
                  parentRid: widget.args.rid,
                ),
              ),
              child: Text(l10n.discussionNew),
            )
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.all(m.spacing(16)),
            child: RcSearchField(
              label: l10n.roomPanelDiscussions,
              placeholder: l10n.messageListSearch,
              clearLabel: l10n.messageListSearchClear,
              onChanged: _list.search,
            ),
          ),
          Expanded(
            child: BlocBuilder<DiscussionListCubit, DiscussionListState>(
              bloc: _list,
              builder: (context, state) => switch (state.status) {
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
                MessageListStatus.ready
                    when state.shown.isEmpty && !state.hasMore =>
                  PanelNotice(
                    text: state.discussions.isEmpty
                        ? l10n.messageListEmptyDiscussions
                        : l10n.messageListEmptySearch,
                  ),
                MessageListStatus.ready => PagedList(
                  itemCount: state.shown.length,
                  hasMore: state.hasMore,
                  loadingMore: state.loadingMore,
                  failure: state.failure,
                  onLoadMore: _list.loadMore,
                  itemBuilder: (context, i) {
                    final discussion = state.shown[i];
                    return DiscussionRow(
                      key: ValueKey(discussion.id),
                      discussion: discussion,
                      onOpen: () => context.go(Routes.room(discussion.id)),
                    );
                  },
                ),
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// Dyskusja na liście: awatar autora, nazwa, autor i czas ostatniej wiadomości.
class DiscussionRow extends StatelessWidget {
  const DiscussionRow({
    required this.discussion,
    required this.onOpen,
    super.key,
  });

  final Room discussion;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scope = RoomScope.of(context);
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final creator = discussion.creator;
    final title = (discussion.friendlyName ?? '').isNotEmpty
        ? discussion.friendlyName!
        : discussion.name ?? discussion.id;
    final author = creator?.displayName(useRealName: scope.useRealName) ?? '';
    final last = discussion.lastMessageAt;
    final details = last == null
        ? author
        : l10n.contentWithTime(
            author,
            roomListTimeText(
              l10n,
              last,
              now: scope.clock.now(),
              toLocal: scope.toLocal,
            ),
          );
    return RcTapTarget(
      onTap: onOpen,
      semanticLabel: [
        title,
        details,
      ].where((part) => part.isNotEmpty).join(', '),
      excludeVisualSemantics: true,
      builder: (context, state) => Container(
        color: state.hovered || state.focused || state.pressed
            ? c.surfaceHover
            : null,
        padding: m.messagePadding,
        child: Row(
          spacing: m.messageAvatarGap,
          children: [
            RcAvatar(
              name: creator?.username ?? title,
              size: m.messageAvatar,
              image: creator?.username == null
                  ? null
                  : scope.account.media.userAvatar(
                      creator!.username!,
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
                      Icon(
                        RcIcons.discussion,
                        size: m.iconSizeSmall,
                        color: c.fontSecondaryInfo,
                      ),
                      Expanded(
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: t.p2b.copyWith(color: c.fontTitlesLabels),
                        ),
                      ),
                    ],
                  ),
                  if (details.isNotEmpty)
                    Text(
                      details,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: t.c1.copyWith(color: c.fontSecondaryInfo),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
