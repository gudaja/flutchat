import 'dart:async';

import 'package:flutchat/src/app/failures.dart';
import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/app/routes.dart';
import 'package:flutchat/src/message_lists/message_list_cubit.dart';
import 'package:flutchat/src/room/content/message_parts.dart';
import 'package:flutchat/src/room/panels/room_panels.dart';
import 'package:flutchat/src/room/room_cubit.dart';
import 'package:flutchat/src/room/room_scope.dart';
import 'package:flutchat/src/room/text/texts.dart';
import 'package:flutchat/src/room/timeline.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

/// Przejście do [message] z listy w panelu [panelId]: odpowiedź w wątku spoza kanału w
/// panelu wątku, inna na osi pokoju. Panel zostaje, gdy stoi obok rozmowy; inaczej się
/// zamyka, żeby było widać wiadomość.
void goToMessage(
  BuildContext context,
  RoomPanelArgs args,
  Message message, {
  required String panelId,
}) {
  final thread = message.threadId;
  final location = thread != null && !message.showInChannel
      ? Routes.roomPanel(args.rid, RoomPanelIds.thread, thread)
      : RcContextualBarLayout.besideContent(context)
      ? Routes.roomPanel(args.rid, panelId, args.param)
      : Routes.room(args.rid);
  context.go(Routes.withMessage(location, message.id));
}

/// Akcja wiadomości na liście: przycisk na pasku, pozycja menu i akcja czytnika ekranu.
typedef ListMessageAction = ({IconData icon, String label, VoidCallback run});

/// Wiadomość na liście panelu (szukanie, przypięte, gwiazdki, wzmianki): jak na osi, z akcją
/// „Przejdź do wiadomości” (na pasku i w menu, jak w oryginale) i [actions]. [highlight] wyróżnia szukany tekst.
class ListMessageTile extends StatelessWidget {
  const ListMessageTile({
    required this.message,
    required this.onJump,
    this.actions = const [],
    this.highlight,
    super.key,
  });

  final Message message;
  final VoidCallback onJump;
  final List<ListMessageAction> actions;
  final String? highlight;

  Future<void> _menu(
    BuildContext context,
    List<ListMessageAction> all,
    Rect anchor,
    PointerDeviceKind? kind,
  ) async {
    final choice = await showRcMenu<ListMessageAction>(
      context: context,
      anchorRect: anchor,
      pointerKind: kind,
      semanticLabel: context.l10n.messageMenuLabel,
      sections: [
        RcMenuSection(
          items: [
            for (final action in all)
              RcMenuItem(value: action, label: action.label, icon: action.icon),
          ],
        ),
      ],
    );
    choice?.run();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scope = RoomScope.of(context);
    final m = RcMetrics.of(context);
    final base = scope.partsActions;
    final account = scope.account;
    final parts = buildMessageParts(
      context,
      message,
      account: account,
      useRealName: scope.useRealName,
      // Wiadomości z listy nie muszą być na osi: reakcja idzie prosto do repozytorium.
      actions: MessagePartsActions(
        onReaction: (id, code) => unawaited(
          account.data.messages
              .toggleReaction(id, code)
              .catchError((Object _) {}),
        ),
        onLink: base.onLink,
        onUserMention: base.onUserMention,
        onRoomMention: base.onRoomMention,
        onOpenThread: base.onOpenThread,
      ),
      canReact: false,
      highlight: highlight,
    );
    final name = authorName(message, useRealName: scope.useRealName);
    final username = message.author.username;
    final time = messageTimeText(
      l10n,
      message.ts,
      formats: scope.formats,
      toLocal: scope.toLocal,
    );
    final all = <ListMessageAction>[
      (
        icon: RcDirectionalIcons.jumpToMessage,
        label: l10n.messageListJumpTo,
        run: onJump,
      ),
      ...actions,
    ];
    return RcMessageTile(
      avatar: RcAvatar(
        name: username ?? name,
        size: m.messageAvatar,
        image: username == null
            ? null
            : account.media.userAvatar(
                username,
                size: m.messageAvatar,
                devicePixelRatio: MediaQuery.devicePixelRatioOf(context),
              ),
      ),
      name: name,
      time: time,
      pinnedLabel: message.pinned ? l10n.messageTilePinned : null,
      starredLabel: message.starred.any((user) => user.id == scope.myId)
          ? l10n.messageTileStarred
          : null,
      body: parts.body,
      attachments: parts.attachments,
      linkPreview: parts.linkPreview,
      reactions: parts.reactions,
      thread: parts.thread,
      actions: [
        for (final action in all)
          RcMessageAction(
            icon: action.icon,
            label: action.label,
            onPressed: action.run,
          ),
      ],
      menuLabel: l10n.messageTileMore,
      onMenu: (anchor, kind) => unawaited(_menu(context, all, anchor, kind)),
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

/// Separator dnia nad wiadomością listy, gdy dzień różni się od poprzedniej.
Widget? listDayDivider(BuildContext context, Message message, Message? before) {
  final scope = RoomScope.of(context);
  final day = CalendarDay.of(scope.toLocal(message.ts));
  if (before != null && CalendarDay.of(scope.toLocal(before.ts)) == day) {
    return null;
  }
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

/// Tekst na środku panelu: pusta lista, błąd z ponowieniem.
class PanelNotice extends StatelessWidget {
  const PanelNotice({required this.text, this.onRetry, super.key});

  final String text;

  /// Ponowienie po błędzie; wtedy tekst jest w kolorze błędu.
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final retry = onRetry;
    return Center(
      child: Padding(
        padding: EdgeInsets.all(m.spacing(24)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: m.spacing(12),
          children: [
            Semantics(
              container: true,
              liveRegion: retry != null,
              child: Text(
                text,
                textAlign: TextAlign.center,
                style: RcTypography.of(context).p2.copyWith(
                  color: retry != null ? c.fontDanger : c.fontSecondaryInfo,
                ),
              ),
            ),
            if (retry != null)
              RcButton(
                variant: RcButtonVariant.secondary,
                size: RcButtonSize.small,
                onPressed: retry,
                child: Text(context.l10n.retry),
              ),
          ],
        ),
      ),
    );
  }
}

/// Wybór jednej z wartości (filtr listy) przyciskiem z menu, jak `Select` w oryginale.
class PanelFilter<T extends Object> extends StatelessWidget {
  const PanelFilter({
    required this.value,
    required this.values,
    required this.label,
    required this.onChanged,
    super.key,
  });

  final T value;
  final List<T> values;
  final String Function(T value) label;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final m = RcMetrics.of(context);
    return Builder(
      builder: (button) => Semantics(
        label: l10n.messageListFilter(label(value)),
        excludeSemantics: true,
        button: true,
        child: RcButton(
          variant: RcButtonVariant.secondary,
          size: RcButtonSize.medium,
          onPressed: () async {
            final choice = await showRcMenu<T>(
              context: button,
              sections: [
                RcMenuSection(
                  items: [
                    for (final v in values)
                      RcMenuItem(
                        value: v,
                        label: label(v),
                        icon: v == value ? RcIcons.check : null,
                      ),
                  ],
                ),
              ],
            );
            if (choice != null) onChanged(choice);
          },
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: m.spacing(4),
            children: [
              Text(label(value)),
              Icon(RcIcons.chevronDown, size: m.iconSizeSmall),
            ],
          ),
        ),
      ),
    );
  }
}

/// Lista stron: doczytuje następną, gdy do końca zostało mniej niż ekran, a także gdy
/// pierwsza strona nie wypełnia widoku.
class PagedList extends StatefulWidget {
  const PagedList({
    required this.itemCount,
    required this.itemBuilder,
    required this.hasMore,
    required this.loadingMore,
    required this.onLoadMore,
    this.failure,
    super.key,
  });

  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final bool hasMore;
  final bool loadingMore;
  final VoidCallback onLoadMore;

  /// Błąd ostatniej strony: komunikat z ponowieniem na końcu listy.
  final Failure? failure;

  @override
  State<PagedList> createState() => _PagedListState();
}

class _PagedListState extends State<PagedList> {
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _check() {
    if (!mounted ||
        !_scroll.hasClients ||
        !widget.hasMore ||
        widget.loadingMore ||
        widget.failure != null) {
      return;
    }
    final position = _scroll.position;
    if (position.extentAfter <= position.viewportDimension) {
      widget.onLoadMore();
    }
  }

  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) => _check());
    final m = RcMetrics.of(context);
    final l10n = context.l10n;
    final failure = widget.failure;
    final tail = failure != null
        ? PanelNotice(
            text: [
              l10n.messageListLoadFailed,
              failureMessage(l10n, failure),
            ].join(' '),
            onRetry: widget.onLoadMore,
          )
        : widget.loadingMore
        ? Padding(
            padding: EdgeInsets.all(m.spacing(16)),
            child: Center(
              child: SizedBox.square(
                dimension: m.iconSize,
                child: RcLoadingIndicator(label: context.l10n.loading),
              ),
            ),
          )
        : null;
    return NotificationListener<ScrollNotification>(
      onNotification: (_) {
        _check();
        return false;
      },
      // Pasek akcji wiadomości nie wychodzi poza panel.
      child: Overlay.wrap(
        child: ListView.builder(
          controller: _scroll,
          padding: EdgeInsets.symmetric(vertical: m.spacing(8)),
          itemCount: widget.itemCount + (tail == null ? 0 : 1),
          itemBuilder: (context, i) =>
              i < widget.itemCount ? widget.itemBuilder(context, i) : tail!,
        ),
      ),
    );
  }
}

/// Panel listy wiadomości z [MessageListCubit] ([kind]): przypięte, gwiazdki, wzmianki
/// i szukanie w pokoju (z polem szukania i wyróżnieniem trafień).
class MessageListPanel extends StatefulWidget {
  // Klucz z rodzaju: przejście na panel tej samej klasy (np. przypięte → wzmianki)
  // tworzy nową listę zamiast zostawić starą.
  MessageListPanel({
    required this.args,
    required this.panel,
    required this.kind,
    required this.title,
    required this.icon,
    required this.empty,
    Key? key,
  }) : super(key: key ?? ValueKey(kind));

  final RoomPanelArgs args;

  /// Id panelu (do adresu przy przejściu do wiadomości).
  final String panel;
  final MessageListKind kind;
  final String title;
  final IconData icon;
  final String empty;

  @override
  State<MessageListPanel> createState() => _MessageListPanelState();
}

class _MessageListPanelState extends State<MessageListPanel> {
  late final MessageListCubit _list = MessageListCubit(
    rest: RoomScope.of(context).account.api,
    rid: widget.args.rid,
    kind: widget.kind,
  );

  StreamSubscription<RoomState>? _roomChanges;

  bool get _search => widget.kind == MessageListKind.search;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final scope = RoomScope.of(context);
      void sync(RoomState room) => _list.sync([
        for (final item in room.items)
          if (item case MessageItem(:final message)) message,
      ], myId: scope.myId);
      sync(scope.room.state);
      _roomChanges = scope.room.stream.listen(sync);
      if (!_search) unawaited(_list.refresh());
    });
  }

  @override
  void dispose() {
    unawaited(_roomChanges?.cancel());
    unawaited(_list.close());
    super.dispose();
  }

  /// Odpięcie i zdjęcie gwiazdki z listy: wiadomość od razu z niej znika.
  List<ListMessageAction> _actions(BuildContext context, Message message) {
    final l10n = context.l10n;
    final scope = RoomScope.of(context);
    final rules = scope.room.state.rules;
    final operations = scope.account.operations;
    Future<void> remove(Future<void> Function() run, String failed) async {
      try {
        await run();
        _list.replace(message, remove: true);
      } on RcException catch (error) {
        if (!context.mounted) return;
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(
            content: Text(
              '$failed ${failureMessage(l10n, Failure.fromRc(error))}',
            ),
          ),
        );
      }
    }

    return switch (widget.kind) {
      MessageListKind.pinned when rules.canPin(message) => [
        (
          icon: RcIcons.pinFilled,
          label: l10n.messageMenuUnpin,
          run: () => unawaited(
            remove(
              () => operations.setPinned(message.id, pinned: false),
              l10n.messageMenuPinFailed,
            ),
          ),
        ),
      ],
      MessageListKind.starred => [
        (
          icon: RcIcons.starFilled,
          label: l10n.messageMenuUnstar,
          run: () => unawaited(
            remove(
              () => operations.setStarred(message.id, starred: false),
              l10n.messageMenuStarFailed,
            ),
          ),
        ),
      ],
      _ => const [],
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final m = RcMetrics.of(context);
    final c = RcColors.of(context);
    final t = RcTypography.of(context);
    return RcContextualBar(
      title: widget.title,
      icon: widget.icon,
      onClose: widget.args.close,
      closeLabel: l10n.close,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_search)
            Padding(
              padding: EdgeInsets.fromLTRB(
                m.spacing(16),
                m.spacing(16),
                m.spacing(16),
                0,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: m.spacing(4),
                children: [
                  RcSearchField(
                    label: widget.title,
                    placeholder: l10n.messageListSearch,
                    clearLabel: l10n.messageListSearchClear,
                    autofocus: !RcMetrics.of(context).isTouch,
                    onChanged: _list.search,
                  ),
                  Text(
                    l10n.messageListSearchHint,
                    style: t.c1.copyWith(color: c.fontSecondaryInfo),
                  ),
                ],
              ),
            ),
          Expanded(
            child: BlocBuilder<MessageListCubit, MessageListState>(
              bloc: _list,
              builder: (context, state) => switch (state.status) {
                MessageListStatus.idle => const SizedBox.shrink(),
                MessageListStatus.loading => Center(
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
                  PanelNotice(text: widget.empty),
                MessageListStatus.ready => PagedList(
                  itemCount: state.messages.length,
                  hasMore: state.hasMore,
                  loadingMore: state.loadingMore,
                  failure: state.failure,
                  onLoadMore: _list.loadMore,
                  itemBuilder: (context, i) {
                    final message = state.messages[i];
                    final divider = listDayDivider(
                      context,
                      message,
                      i == 0 ? null : state.messages[i - 1],
                    );
                    final tile = ListMessageTile(
                      key: ValueKey(message.id),
                      message: message,
                      highlight: _search ? state.text : null,
                      actions: _actions(context, message),
                      onJump: () => goToMessage(
                        context,
                        widget.args,
                        message,
                        panelId: widget.panel,
                      ),
                    );
                    return divider == null
                        ? tile
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [divider, tile],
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
