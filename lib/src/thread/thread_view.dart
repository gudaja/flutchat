import 'dart:async';

import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/commands/command_texts.dart';
import 'package:flutchat/src/commands/commands_cubit.dart';
import 'package:flutchat/src/e2ee/screens/e2ee_room.dart';
import 'package:flutchat/src/message_lists/jump_cubit.dart';
import 'package:flutchat/src/room/composer/commands.dart';
import 'package:flutchat/src/room/composer_bar.dart';
import 'package:flutchat/src/room/composer_cubit.dart';
import 'package:flutchat/src/room/content/message_parts.dart';
import 'package:flutchat/src/room/message_actions.dart';
import 'package:flutchat/src/room/panels/room_panels.dart';
import 'package:flutchat/src/room/room_cubit.dart';
import 'package:flutchat/src/room/room_scope.dart';
import 'package:flutchat/src/room/text/texts.dart';
import 'package:flutchat/src/room/timeline.dart';
import 'package:flutchat/src/room/timeline_tiles.dart';
import 'package:flutchat/src/thread/thread_cubit.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

/// Panel wątku jak `ThreadChat` w oryginale: wiadomość początkowa, odpowiedzi na żywo,
/// własne pole wiadomości (osobny szkic, pliki do wątku) z „Wyślij też na kanał”, obserwowanie
/// i oznaczanie jako przeczytany, gdy lista jest na dole.
///
/// [ThreadCubit] i pole wątku powstają tu i znikają z panelem; pokój i jego `RoomScope`
/// biorą się z ekranu pokoju.
class ThreadView extends StatefulWidget {
  const ThreadView({required this.args, super.key});

  final RoomPanelArgs args;

  @override
  State<ThreadView> createState() => _ThreadViewState();
}

class _ThreadViewState extends State<ThreadView> {
  late final ThreadCubit _thread;
  late final ComposerCubit _composer;

  /// Komendy slash pola wątku (`tmid` wątku); null, gdy konto ich nie obsługuje.
  late final CommandsCubit? _commands;
  final _composerControl = ComposerBarController();
  final _subscriptions = <StreamSubscription<Object?>>[];
  RoomScopeData? _scope;

  @override
  void initState() {
    super.initState();
    final scope = RoomScope.read(context);
    final account = scope.account;
    _thread = ThreadCubit(
      account: account.data,
      threads: account.threads,
      realtime: account.realtime,
      session: account.session,
      rid: widget.args.rid,
      threadId: widget.args.param!,
      permissions: account.permissions,
      clock: scope.clock,
      toLocal: scope.toLocal,
      leftRooms: account.archive?.watchLeftRooms(),
    );
    _composer = ComposerCubit(
      room: _thread,
      account: account.data,
      realtime: account.realtime,
      drafts: account.drafts,
    );
    _commands = composerCommands(
      account,
      scope.room,
      threadId: widget.args.param,
      clock: scope.clock,
    );
    var settings = const ServerSettings({});
    void sync() => syncCommands(_commands, settings, scope.room.state.entry);
    sync();
    _subscriptions.addAll([
      scope.room.stream.listen((_) => sync()),
      account.data.watchSettings().listen((value) {
        settings = value;
        sync();
      }, onError: (Object _) {}),
      // Pole wątku z fokusem, gdy pojawi się pierwszy raz, także gdy panel ustawił już
      // fokus na przycisku wstecz. Na dotyku nie, żeby nie wysuwać klawiatury ekranowej
      // (`useMessageBoxAutoFocus(!isTouchDevice)` w `MessageBox` oryginału).
      _thread.stream
          .where((state) => state.status == ThreadStatus.ready)
          .take(1)
          .listen((_) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted && !RcMetrics.of(context).isTouch) {
                _composerControl.focus();
              }
            });
          }),
      _thread.failures.listen((failure) {
        if (mounted) _notify(roomActionFailureText(context.l10n, failure));
      }),
      _thread.followFailures.listen((failure) {
        if (!mounted) return;
        final l10n = context.l10n;
        _notify('${l10n.threadFollowFailed} ${failureMessage(l10n, failure)}');
      }),
    ]);
  }

  @override
  void dispose() {
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    final thread = _thread;
    unawaited(_commands?.close());
    unawaited(_composer.close().whenComplete(thread.close));
    super.dispose();
  }

  void _notify(String text) {
    ScaffoldMessenger.maybeOf(context)
        ?.showSnackBar(SnackBar(content: Text(text)));
  }

  Message? _message(String id) {
    final state = _thread.state;
    if (state.parent?.id == id) return state.parent;
    return state.items
        .whereType<MessageItem>()
        .map((item) => item.message)
        .where((message) => message.id == id)
        .firstOrNull;
  }

  /// Ten sam pokój, ale operacje, reakcje i pole wiadomości wątku.
  RoomScopeData _scopeFor(RoomScopeData room) {
    final current = _scope;
    if (current != null && identical(current.room, room.room)) {
      if (identical(_scopeBase, room)) return current;
    }
    _scopeBase = room;
    late final RoomScopeData scope;
    final base = room.partsActions;
    scope = room.forThread(
      thread: _thread,
      composer: _composer,
      focusComposer: _composerControl.focus,
      quickReactions: (id) {
        final message = _message(id);
        if (message != null) {
          unawaited(showReactionMenu(context, scope, message));
        }
      },
      partsActions: MessagePartsActions(
        onReaction: (id, code) => unawaited(toggleReaction(scope, id, code)),
        onLink: base.onLink,
        onUserMention: base.onUserMention,
        onRoomMention: base.onRoomMention,
        onAddReaction: (id) {
          final message = _message(id);
          if (message != null) {
            unawaited(showReactionPicker(context, scope, message));
          }
        },
      ),
    );
    return _scope = scope;
  }

  RoomScopeData? _scopeBase;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scope = _scopeFor(RoomScope.of(context));
    _commands?.texts = CommandTexts(l10n.localeName);
    return MultiBlocProvider(
      providers: [
        BlocProvider.value(value: _thread),
        BlocProvider.value(value: _composer),
      ],
      child: RoomScope(
        data: scope,
        child: BlocBuilder<ThreadCubit, ThreadState>(
          buildWhen: (previous, current) =>
              previous.parent != current.parent ||
              previous.following != current.following ||
              previous.status != current.status ||
              previous.rules.isLeft != current.rules.isLeft,
          builder: (context, state) {
            final parent = state.parent;
            final archived = parent?.archivedAt != null;
            final title = parent == null
                ? ''
                : messagePlainText(l10n, parent, toLocal: scope.toLocal);
            return RcContextualBar(
              title: title.isEmpty ? l10n.roomPanelThread : title,
              icon: RcIcons.thread,
              onBack: () => widget.args.open(RoomPanelIds.threads),
              backLabel: l10n.roomPanelBack,
              onClose: widget.args.close,
              closeLabel: l10n.close,
              actions: [
                if (state.status == ThreadStatus.ready &&
                    !archived &&
                    !state.rules.isLeft)
                  RcIconButton(
                    icon: state.following ? RcIcons.bell : RcIcons.bellOff,
                    semanticLabel: state.following
                        ? l10n.contentUnfollowThread
                        : l10n.contentFollowThread,
                    active: state.following,
                    onPressed: () => unawaited(
                      _thread.setFollowing(following: !state.following),
                    ),
                  ),
              ],
              child: _body(
                context,
                state.status,
                archived: archived,
                left: state.rules.isLeft,
              ),
            );
          },
        ),
      ),
    );
  }

  /// [archived]: wiadomości początkowej nie ma już na serwerze, który przyjąłby odpowiedź
  /// do niej, choć nikt poza tym urządzeniem by jej nie zobaczył. [left]: wątek
  /// opuszczonego pokoju (ARC-09).
  Widget _body(
    BuildContext context,
    ThreadStatus status, {
    required bool archived,
    required bool left,
  }) {
    final l10n = context.l10n;
    switch (status) {
      case ThreadStatus.loading:
        return Center(child: RcLoadingIndicator(label: context.l10n.loading));
      case ThreadStatus.unavailable:
        return _Notice(text: l10n.threadUnavailable);
      case ThreadStatus.failed:
        return _Notice(text: l10n.threadLoadFailed, error: true);
      case ThreadStatus.ready:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: _ThreadTimeline(thread: _thread, commands: _commands),
            ),
            if (archived || left)
              SafeArea(
                top: false,
                child: _Notice(
                  text: left ? l10n.writeBlockLeft : l10n.threadArchived,
                ),
              )
            else ...[
              const _ShowInChannel(),
              E2eeUnencryptedHint(
                cubit: RoomScope.of(context).account.e2ee,
                rid: widget.args.rid,
              ),
              SafeArea(
                top: false,
                child: ComposerBar(
                  controller: _composerControl,
                  thread: _thread,
                  commands: _commands,
                  onOpenRoom: RoomScope.of(context).onOpenNamedRoom,
                ),
              ),
            ],
          ],
        );
    }
  }
}

/// „Wyślij też na kanał” nad polem wątku (nie przy edycji).
class _ShowInChannel extends StatelessWidget {
  const _ShowInChannel();

  @override
  Widget build(BuildContext context) {
    final m = RcMetrics.of(context);
    final (show, editing, blocked) = context
        .select<ComposerCubit, (bool, bool, bool)>(
          (cubit) => (
            cubit.state.showInChannel,
            cubit.state.isEditing,
            cubit.state.block != null,
          ),
        );
    if (editing || blocked) return const SizedBox.shrink();
    return Padding(
      padding: EdgeInsets.fromLTRB(
        m.composerPaddingH,
        m.spacing(8),
        m.composerPaddingH,
        m.spacing(4),
      ),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: RcCheckbox(
          value: show,
          label: Text(context.l10n.threadAlsoSendToChannel),
          onChanged: (value) =>
              context.read<ComposerCubit>().setShowInChannel(value ?? false),
        ),
      ),
    );
  }
}

/// Odpowiedzi od najnowszej na dole, nad nimi wiadomość początkowa. Jak oś pokoju: kotwica
/// (najnowsza albo wiadomość, do której przechodzimy) zostaje na miejscu przy doczytywaniu.
class _ThreadTimeline extends StatefulWidget {
  const _ThreadTimeline({required this.thread, required this.commands});

  final ThreadCubit thread;

  /// Wiadomości komend widoczne tylko dla mnie wplecione w odpowiedzi.
  final CommandsCubit? commands;

  @override
  State<_ThreadTimeline> createState() => _ThreadTimelineState();
}

class _ThreadTimelineState extends State<_ThreadTimeline> {
  static const _centerKey = ValueKey('wątek-kotwica');

  final _scroll = ScrollController();
  late final AppLifecycleListener _lifecycle;
  bool _appActive = true;
  bool _onTop = true;
  bool _atBottom = true;
  String? _anchor;
  String? _menuId;
  int _jumpSerial = 0;

  ThreadCubit get _thread => widget.thread;

  List<Message> _ephemeral = const [];
  StreamSubscription<CommandsState>? _commandChanges;

  @override
  void initState() {
    super.initState();
    _ephemeral = widget.commands?.state.ephemeral ?? const [];
    _commandChanges = widget.commands?.stream.listen((state) {
      if (!identical(state.ephemeral, _ephemeral)) {
        setState(() => _ephemeral = state.ephemeral);
      }
    });
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _appActive = lifecycle == null || lifecycle == AppLifecycleState.resumed;
    _lifecycle = AppLifecycleListener(
      onStateChange: (state) {
        _appActive = state == AppLifecycleState.resumed;
        _report();
      },
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _onJump(context.read<JumpCubit>().state);
      _report();
      _check();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final onTop = ModalRoute.of(context)?.isCurrent ?? true;
    if (onTop != _onTop) {
      _onTop = onTop;
      _report();
    }
  }

  @override
  void dispose() {
    unawaited(_commandChanges?.cancel());
    _lifecycle.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _report() => _thread.setVisibility(
    onTop: _onTop,
    appActive: _appActive,
    atBottom: _atBottom && _anchor == null,
  );

  void _check() {
    if (!mounted || !_scroll.hasClients) return;
    final position = _scroll.position;
    if (!position.hasContentDimensions) return;
    final slack = RcMetrics.of(context).messageSequentialMinHeight;
    final atBottom = position.pixels <= position.minScrollExtent + slack;
    if (atBottom && _anchor != null) {
      // Dół widać (np. cały wątek się mieści): kotwica na dół, nowe odpowiedzi dopisują się.
      _toBottom();
      return;
    }
    if (atBottom != _atBottom) {
      setState(() => _atBottom = atBottom);
      _report();
    }
    if (position.maxScrollExtent - position.pixels <=
            position.viewportDimension &&
        _thread.state.history == HistoryStatus.idle) {
      unawaited(_thread.loadOlder());
    }
  }

  /// Przejście do odpowiedzi w tym wątku: kotwica na niej i przewinięcie na środek.
  void _onJump(JumpState jump) {
    if (jump.serial == _jumpSerial ||
        jump.status != JumpStatus.inThread ||
        jump.threadId != _thread.threadId) {
      return;
    }
    final target = jump.target;
    final present = _thread.state.items.any((item) => item.key == target);
    if (!present) {
      // Cel starszy niż pobrane odpowiedzi: kolejne strony, aż się pojawi.
      if (_thread.state.history == HistoryStatus.idle) {
        unawaited(_thread.loadOlder());
      }
      return;
    }
    _jumpSerial = jump.serial;
    setState(() => _anchor = target);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final position = _scroll.position;
      _scroll.jumpTo(
        (-position.viewportDimension / 2).clamp(
          position.minScrollExtent,
          position.maxScrollExtent,
        ),
      );
      WidgetsBinding.instance.addPostFrameCallback((_) => _check());
    });
  }

  void _toBottom() {
    setState(() => _anchor = null);
    if (_scroll.hasClients) _scroll.jumpTo(0);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _check();
      _report();
    });
  }

  Future<void> _openMenu(
    BuildContext tileContext,
    Message message,
    Rect anchor,
    PointerDeviceKind? pointerKind,
  ) async {
    setState(() => _menuId = message.id);
    try {
      await showMessageMenu(
        tileContext,
        RoomScope.of(tileContext),
        message,
        anchor: anchor,
        pointerKind: pointerKind,
      );
    } finally {
      if (mounted) setState(() => _menuId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<ThreadCubit>().state;
    final editingId = context.select<ComposerCubit, String?>(
      (c) => c.state.editing?.id,
    );
    final highlighted = context.select<JumpCubit, String?>(
      (c) => c.state.threadId == _thread.threadId ? c.state.highlighted : null,
    );
    final parent = state.parent;
    final parentDay = parent == null
        ? null
        : DaySeparator(
            CalendarDay.of(RoomScope.of(context).toLocal(parent.ts)),
          );
    // Dzień jest nad wiadomością początkową, jak w oryginale: ten sam nad pierwszą
    // odpowiedzią byłby powtórką.
    final items = withEphemeral(
      state.history == HistoryStatus.complete &&
              parentDay != null &&
              state.items.lastOrNull == parentDay
          ? state.items.sublist(0, state.items.length - 1)
          : state.items,
      _ephemeral,
    );
    final found = _anchor == null
        ? -1
        : items.indexWhere((item) => item.key == _anchor);
    // Bez kotwicy wszystko jest w części od dołu: nowa odpowiedź dopisuje się na dole.
    final anchor = found < 0 ? 0 : found;
    final m = RcMetrics.of(context);
    final list = NotificationListener<ScrollNotification>(
      onNotification: (notification) {
        if (notification.depth == 0) _check();
        return false;
      },
      child: CustomScrollView(
        controller: _scroll,
        reverse: true,
        center: _centerKey,
        slivers: [
          SliverList(
            delegate: SliverChildBuilderDelegate(
              (_, i) => _entry(items[anchor - 1 - i]),
              childCount: anchor,
            ),
          ),
          SliverList(
            key: _centerKey,
            delegate: SliverChildBuilderDelegate(
              (_, i) => _entry(items[anchor + i]),
              childCount: items.length - anchor,
            ),
          ),
          SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Bez podsumowania wątku pod wiadomością początkową: wątek jest otwarty.
                if (parentDay != null) _entry(parentDay, key: 'rodzic-dzień'),
                if (parent != null)
                  _entry(
                    MessageItem(parent.copyWith(threadCount: 0)),
                    key: 'rodzic',
                  )
                else if (state.history == HistoryStatus.complete)
                  _Notice(text: context.l10n.threadParentMissing),
                if (state.history == HistoryStatus.loading)
                  Padding(
                    padding: EdgeInsets.all(m.spacing(12)),
                    child: Center(
                      child: SizedBox.square(
                        dimension: m.iconSize,
                        child: RcLoadingIndicator(label: context.l10n.loading),
                      ),
                    ),
                  )
                else if (state.history == HistoryStatus.failed)
                  _Notice(
                    text: [
                      context.l10n.roomHistoryFailed,
                      if (state.historyFailure case final failure?)
                        failureMessage(context.l10n, failure),
                    ].join(' '),
                    error: true,
                    action: RcButton(
                      variant: RcButtonVariant.secondary,
                      size: RcButtonSize.small,
                      onPressed: _thread.loadOlder,
                      child: Text(context.l10n.retry),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
    return MultiBlocListener(
      listeners: [
        BlocListener<JumpCubit, JumpState>(
          listener: (_, jump) => _onJump(jump),
        ),
        // Cel skoku mógł przyjść przed odpowiedziami wątku.
        BlocListener<ThreadCubit, ThreadState>(
          listenWhen: (previous, current) => previous.items != current.items,
          listener: (context, _) => _onJump(context.read<JumpCubit>().state),
        ),
      ],
      child: TileStates(
        busy: state.busy,
        editingId: editingId,
        menuId: _menuId,
        highlightedId: highlighted,
        child: Stack(
          children: [
            Positioned.fill(child: Overlay.wrap(child: list)),
            if (!_atBottom)
              Positioned(
                left: 0,
                right: 0,
                bottom: m.spacing(8),
                child: Center(
                  child: RcButton(
                    size: RcButtonSize.small,
                    onPressed: _toBottom,
                    child: Text(context.l10n.roomJumpToRecent),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _entry(TimelineItem item, {String? key}) => TimelineEntry(
    key: ValueKey(key ?? item.key),
    item: item,
    onMenu: _openMenu,
    onDismiss: widget.commands?.dismissEphemeral,
  );
}

class _Notice extends StatelessWidget {
  const _Notice({required this.text, this.error = false, this.action});

  final String text;
  final bool error;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    return Padding(
      padding: EdgeInsets.all(m.spacing(16)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: m.spacing(8),
        children: [
          Semantics(
            container: true,
            liveRegion: error,
            child: Text(
              text,
              textAlign: TextAlign.center,
              style: RcTypography.of(context).p2
                  .copyWith(color: error ? c.fontDanger : c.fontSecondaryInfo),
            ),
          ),
          ?action,
        ],
      ),
    );
  }
}
