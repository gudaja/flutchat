import 'dart:async';

import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/app/routes.dart';
import 'package:flutchat/src/local_search/local_search_page.dart';
import 'package:flutchat/src/local_search/room_search_cubit.dart';
import 'package:flutchat/src/local_search/search_hit_tile.dart';
import 'package:flutchat/src/room/panels/lists/message_list_panel.dart';
import 'package:flutchat/src/room/panels/room_panels.dart';
import 'package:flutchat/src/room/room_cubit.dart';
import 'package:flutchat/src/room/room_scope.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

/// Panel „Szukaj wiadomości” z szukaniem lokalnym (SRCH-06): najpierw wyniki z urządzenia
/// (także wiadomości, których serwer już nie ma), potem z serwera bez powtórzeń. Pokój
/// szyfrowany i praca bez sieci zostają przy wynikach z urządzenia.
class LocalRoomSearchPanel extends StatefulWidget {
  const LocalRoomSearchPanel({
    required this.args,
    required this.search,
    super.key,
  });

  final RoomPanelArgs args;
  final LocalMessageSearch search;

  @override
  State<LocalRoomSearchPanel> createState() => _LocalRoomSearchPanelState();
}

class _LocalRoomSearchPanelState extends State<LocalRoomSearchPanel> {
  static bool _encrypted(RoomState room) =>
      room.rules.entry?.room?.encrypted ?? false;

  late final RoomMessageSearchCubit _cubit = () {
    final scope = RoomScope.of(context);
    return RoomMessageSearchCubit(
      local: widget.search,
      rest: scope.account.api,
      rid: widget.args.rid,
      // Opuszczony pokój (ARC-09) jest tylko na urządzeniu.
      localOnly: () =>
          _encrypted(scope.room.state) || scope.room.state.rules.isLeft,
    );
  }();

  @override
  void dispose() {
    unawaited(_cubit.close());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final scope = RoomScope.of(context);
    final note = t.c1.copyWith(color: c.fontSecondaryInfo);
    final title = l10n.roomPanelSearch;
    final roomName =
        scope.room.state.rules.entry?.title(useRealName: scope.useRealName) ??
        widget.args.rid;
    return RcContextualBar(
      title: title,
      icon: RcIcons.magnifier,
      onClose: widget.args.close,
      closeLabel: l10n.close,
      child: BlocSelector<RoomCubit, RoomState, (bool, bool)>(
        bloc: scope.room,
        selector: (room) => (_encrypted(room), room.rules.isLeft),
        builder: (context, room) =>
            BlocBuilder<RoomMessageSearchCubit, RoomSearchState>(
              bloc: _cubit,
              builder: (context, state) {
                final oldest = state.oldest;
                final (encrypted, left) = room;
                final scopeNote = left
                    ? l10n.localSearchRoomLeft
                    : encrypted
                    ? l10n.localSearchRoomEncrypted
                    : state.offline
                    ? l10n.localSearchOffline
                    : oldest == null
                    ? null
                    : l10n.localSearchRoomRange(
                        deviceRangeDate(
                          l10n,
                          oldest,
                          formats: scope.formats,
                          toLocal: scope.toLocal,
                        ),
                      );
                return SearchPanelBody(
                  header: [
                    RcSearchField(
                      label: title,
                      placeholder: l10n.messageListSearch,
                      clearLabel: l10n.messageListSearchClear,
                      autofocus: !m.isTouch,
                      onChanged: _cubit.search,
                    ),
                    Text(l10n.localSearchHint, style: note),
                    if (scopeNote != null)
                      Semantics(
                        container: true,
                        liveRegion: state.offline,
                        child: Text(scopeNote, style: note),
                      ),
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: RcButton(
                        variant: RcButtonVariant.secondary,
                        size: RcButtonSize.small,
                        onPressed: () => context.go(
                          Routes.searchMessages(state.text.trim()),
                        ),
                        child: Text(l10n.localSearchAllRooms),
                      ),
                    ),
                  ],
                  results: _results(context, state, roomName),
                );
              },
            ),
      ),
    );
  }

  Widget _results(BuildContext context, RoomSearchState state, String room) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final scope = RoomScope.of(context);
    return switch (state.status) {
      RoomSearchStatus.idle => const SizedBox.shrink(),
      RoomSearchStatus.loading => Center(
        child: RcLoadingIndicator(label: context.l10n.loading),
      ),
      RoomSearchStatus.failed => PanelNotice(
        text: l10n.localSearchFailed,
        onRetry: _cubit.refresh,
      ),
      RoomSearchStatus.ready when state.results.isEmpty && !state.hasMore =>
        PanelNotice(text: l10n.messageListEmptySearch),
      RoomSearchStatus.ready => PagedList(
        itemCount: state.results.length,
        hasMore: state.hasMore,
        loadingMore: state.loadingMore,
        failure: state.serverFailure,
        onLoadMore: _cubit.loadMore,
        itemBuilder: (context, i) {
          final result = state.results[i];
          final message = result.message;
          final tile = SearchHitTile(
            key: ValueKey(message.id),
            message: message,
            highlights: result.highlights,
            media: scope.account.media,
            roomName: room,
            showRoom: false,
            leftAt: scope.room.rules.leftAt,
            useRealName: scope.useRealName,
            formats: scope.formats,
            toLocal: scope.toLocal,
            onOpen: () => goToMessage(
              context,
              widget.args,
              message,
              panelId: RoomPanelIds.search,
            ),
          );
          // Pierwszy wynik z serwera dostaje nagłówek.
          if (!result.server || (i > 0 && state.results[i - 1].server)) {
            return tile;
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(
                  m.spacing(24),
                  m.spacing(12),
                  m.spacing(24),
                  m.spacing(4),
                ),
                child: Semantics(
                  header: true,
                  child: Text(
                    l10n.localSearchFromServer,
                    style: t.c2.copyWith(color: c.fontHint),
                  ),
                ),
              ),
              tile,
            ],
          );
        },
      ),
    };
  }
}
