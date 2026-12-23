import 'dart:async';

import 'package:flutchat/src/app/failures.dart';
import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/app/layout.dart';
import 'package:flutchat/src/app/routes.dart';
import 'package:flutchat/src/message_lists/message_links.dart';
import 'package:flutchat/src/room/clock.dart';
import 'package:flutchat/src/room/composer_bar.dart';
import 'package:flutchat/src/room/composer_cubit.dart';
import 'package:flutchat/src/room/content/message_parts.dart';
import 'package:flutchat/src/room/message_actions.dart';
import 'package:flutchat/src/room/room_cubit.dart';
import 'package:flutchat/src/room/room_header.dart';
import 'package:flutchat/src/room/room_scope.dart';
import 'package:flutchat/src/room/room_timeline.dart';
import 'package:flutchat/src/room/text/date_texts.dart';
import 'package:flutchat/src/room/text/room_texts.dart';
import 'package:flutchat/src/room/timeline.dart';
import 'package:flutchat/src/rooms/room_list_cubit.dart';
import 'package:flutchat/src/session/account.dart';
import 'package:flutchat/src/session/session_cubit.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';
import 'package:url_launcher/url_launcher.dart';

/// Ekran rozmowy: nagłówek, pasek połączenia, oś wiadomości i pole wiadomości.
///
/// Cubity pokoju powstają dla konta z sesji i znikają razem z ekranem (klucz trasy to
/// `rid`). [clock] i [toLocal] są do testów; [onOpenThread] otwiera wątek (null chowa
/// akcje wątku).
class RoomPage extends StatelessWidget {
  const RoomPage({
    required this.rid,
    this.clock = const SystemRoomClock(),
    this.toLocal = deviceLocalTime,
    this.onOpenThread,
    super.key,
  });

  final String rid;
  final RoomClock clock;
  final LocalTime toLocal;
  final void Function(String messageId)? onOpenThread;

  @override
  Widget build(BuildContext context) {
    final account = context.select<SessionCubit, Account?>(
      (cubit) => cubit.state.account,
    );
    // Bez konta przekierowanie zaraz zabierze z tego ekranu.
    if (account == null) return const SizedBox.shrink();
    return _RoomScreen(
      key: ObjectKey(account),
      account: account,
      rid: rid,
      clock: clock,
      toLocal: toLocal,
      onOpenThread: onOpenThread,
    );
  }
}

class _RoomScreen extends StatefulWidget {
  const _RoomScreen({
    required this.account,
    required this.rid,
    required this.clock,
    required this.toLocal,
    required this.onOpenThread,
    super.key,
  });

  final Account account;
  final String rid;
  final RoomClock clock;
  final LocalTime toLocal;
  final void Function(String messageId)? onOpenThread;

  @override
  State<_RoomScreen> createState() => _RoomScreenState();
}

class _RoomScreenState extends State<_RoomScreen> {
  late RoomCubit _room;
  late ComposerCubit _composer;
  StreamSubscription<RoomActionFailure>? _failures;
  late final StreamSubscription<ServerSettings> _settingsChanges;
  ServerSettings _settings = const ServerSettings({});
  RoomScopeData? _scope;
  final _composerKey = GlobalKey(debugLabel: 'pole wiadomości');
  bool _composerFocused = false;

  /// Miejsce ostatniego naciśnięcia: przy nim staje menu reakcji. Klawisz je zeruje,
  /// bo wtedy menu staje przy przycisku z fokusem.
  Offset? _lastPointer;

  late final _partsActions = MessagePartsActions(
    onReaction: (id, code) => unawaited(toggleReaction(_scopeData(), id, code)),
    onLink: (url) => unawaited(_openLink(url)),
    onUserMention: (username) => unawaited(_openDirect(username)),
    onRoomMention: _openRoom,
    onOpenThread: widget.onOpenThread,
    onAddReaction: _addReaction,
  );

  Account get _account => widget.account;

  @override
  void initState() {
    super.initState();
    _open();
    _settingsChanges = _account.data.watchSettings().listen(
      (settings) => setState(() => _settings = settings),
      // Bez ustawień zostają domyślne.
      onError: (Object _) {},
    );
  }

  @override
  void dispose() {
    unawaited(_settingsChanges.cancel());
    _close();
    super.dispose();
  }

  void _open() {
    final account = _account;
    _room = RoomCubit(
      account: account.data,
      realtime: account.realtime,
      session: account.session,
      rid: widget.rid,
      permissions: account.permissions,
      rest: account.api,
      presence: account.presence,
      clock: widget.clock,
      toLocal: widget.toLocal,
    );
    _composer = ComposerCubit(
      room: _room,
      account: account.data,
      realtime: account.realtime,
      drafts: account.drafts,
    );
    _failures = _room.failures.listen(_onFailure);
  }

  /// Najpierw pole (kończy „pisze…”), potem pokój, który zamyka pokój w repozytorium.
  void _close() {
    final room = _room;
    final composer = _composer;
    unawaited(_failures?.cancel());
    unawaited(composer.close().whenComplete(room.close));
  }

  /// Ponowne otwarcie pokoju po błędzie odczytu.
  void _reopen() => setState(() {
    _close();
    _open();
  });

  RoomScopeData _scopeData() {
    final current = _scope;
    if (current != null &&
        identical(current.room, _room) &&
        identical(_scopeSettings, _settings)) {
      return current;
    }
    _scopeSettings = _settings;
    return _scope = RoomScopeData(
      account: _account,
      room: _room,
      composer: _composer,
      links: MessageLinks.fromSettings(_settings, _account.session.baseUrl),
      formats: MessageDateFormats.fromSettings(_settings),
      useRealName: _settings.useRealName,
      clock: widget.clock,
      toLocal: widget.toLocal,
      partsActions: _partsActions,
      focusComposer: _focusComposer,
      onOpenThread: widget.onOpenThread,
    );
  }

  ServerSettings? _scopeSettings;

  void _notify(String text) =>
      ScaffoldMessenger.maybeOf(context)
          ?.showSnackBar(SnackBar(content: Text(text)));

  void _onFailure(RoomActionFailure failure) {
    if (mounted) _notify(roomActionFailureText(context.l10n, failure));
  }

  /// Fokus w polu wiadomości. Pole jest w cudzym widżecie bez dostępu do węzła fokusu,
  /// więc szukamy w nim pola tekstowego.
  void _focusComposer() {
    var found = false;
    void visit(Element element) {
      if (found) return;
      final widget = element.widget;
      if (widget is EditableText) {
        found = true;
        widget.focusNode.requestFocus();
        return;
      }
      element.visitChildren(visit);
    }

    _composerKey.currentContext?.visitChildElements(visit);
  }

  /// Na desktopie po wejściu do pokoju można od razu pisać, jak w oryginale.
  void _onStatus(BuildContext context, RoomState state) {
    if (_composerFocused || state.status != RoomStatus.ready) return;
    _composerFocused = true;
    if (RcMetrics.of(context).isTouch) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focusComposer();
    });
  }

  void _back() => context.go(Routes.rooms);

  Future<void> _openLink(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Future<void> _openDirect(String username) async {
    if (username == _account.session.me.username) return;
    try {
      final rid = await _account.data.rooms.openDirectMessage([username]);
      if (mounted) context.go(Routes.room(rid));
    } on RcException catch (error) {
      if (!mounted) return;
      final l10n = context.l10n;
      _notify(
        '${l10n.messageMenuOpenFailed} '
        '${failureMessage(l10n, Failure.fromRc(error))}',
      );
    }
  }

  /// Wzmianka o pokoju z mojej listy (po id albo nazwie); innych pokoi nie otwieramy.
  void _openRoom(String ridOrName) {
    final rooms = context.read<RoomListCubit>().state.rooms;
    final entry = rooms
        .where((e) => e.rid == ridOrName || e.subscription.name == ridOrName)
        .firstOrNull;
    if (entry != null) context.go(Routes.room(entry.rid));
  }

  void _addReaction(String messageId) {
    final message = _room.state.items
        .whereType<MessageItem>()
        .map((item) => item.message)
        .where((message) => message.id == messageId)
        .firstOrNull;
    if (message == null) return;
    unawaited(
      showReactionMenu(
        context,
        _scopeData(),
        message,
        anchor: switch (_lastPointer) {
          final pointer? => pointer & Size.zero,
          null => FocusManager.instance.primaryFocus?.rect,
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final wide = isWideLayout(context);
    final page = MultiBlocProvider(
      providers: [
        BlocProvider.value(value: _room),
        BlocProvider.value(value: _composer),
      ],
      child: RoomScope(
        data: _scopeData(),
        child: Listener(
          onPointerDown: (event) => _lastPointer = event.position,
          child: ColoredBox(
            color: RcColors.of(context).surfaceRoom,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                RoomHeaderBar(account: _account, onBack: wide ? null : _back),
                const _ConnectionBar(),
                Expanded(
                  child: BlocConsumer<RoomCubit, RoomState>(
                    listenWhen: (previous, current) =>
                        previous.status != current.status,
                    listener: _onStatus,
                    buildWhen: (previous, current) =>
                        previous.status != current.status,
                    builder: (context, state) => _body(context, state.status),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    // Na wąskim oknie pokój zastępuje listę: systemowe „wstecz” i Esc wracają do niej.
    // Drzewo jest to samo przy obu szerokościach, więc zmiana okna nie gubi stanu osi.
    return PopScope(
      canPop: wide,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !wide) _back();
      },
      child: CallbackShortcuts(
        bindings: {
          if (!wide) const SingleActivator(LogicalKeyboardKey.escape): _back,
        },
        child: Focus(
          autofocus: !wide,
          onKeyEvent: (_, _) {
            _lastPointer = null;
            return KeyEventResult.ignored;
          },
          child: page,
        ),
      ),
    );
  }

  Widget _body(BuildContext context, RoomStatus status) {
    final l10n = context.l10n;
    switch (status) {
      case RoomStatus.loading:
        return const Center(child: CircularProgressIndicator());
      case RoomStatus.unavailable:
        return _Notice(text: l10n.roomNotFound);
      case RoomStatus.failed:
        return _Notice(
          text: l10n.roomLoadFailed,
          error: true,
          action: RcButton(
            variant: RcButtonVariant.secondary,
            size: RcButtonSize.small,
            onPressed: _reopen,
            child: Text(l10n.retry),
          ),
        );
      case RoomStatus.ready:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Expanded(child: RoomTimeline()),
            SafeArea(top: false, child: ComposerBar(key: _composerKey)),
          ],
        );
    }
  }
}

/// Pasek „łączenie…” i „brak połączenia” pod nagłówkiem.
class _ConnectionBar extends StatelessWidget {
  const _ConnectionBar();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final status = context.select<RoomCubit, RealtimeStatus>(
      (cubit) => cubit.state.connection,
    );
    final text = switch (status) {
      RealtimeStatus.connecting => l10n.roomConnecting,
      RealtimeStatus.waiting => l10n.roomOffline,
      _ => null,
    };
    if (text == null) return const SizedBox.shrink();
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final color = c.statusFontOnWarning2;
    return Semantics(
      liveRegion: true,
      child: ColoredBox(
        color: c.statusBackgroundWarning2,
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: m.roomHeaderPaddingH,
            vertical: m.spacing(4),
          ),
          child: Row(
            children: [
              Icon(
                status == RealtimeStatus.waiting
                    ? RcIcons.signal
                    : RcIcons.loading,
                size: m.iconSizeSmall,
                color: color,
              ),
              SizedBox(width: m.spacing(8)),
              Expanded(
                child: Text(
                  text,
                  style: RcTypography.of(context).c1.copyWith(color: color),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Komunikat zamiast osi (brak pokoju, błąd).
class _Notice extends StatelessWidget {
  const _Notice({required this.text, this.error = false, this.action});

  final String text;
  final bool error;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    return Center(
      child: Padding(
        padding: EdgeInsets.all(m.spacing(24)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Semantics(
              liveRegion: error,
              child: Text(
                text,
                textAlign: TextAlign.center,
                style: RcTypography.of(context).p2.copyWith(
                  color: error ? c.fontDanger : c.fontSecondaryInfo,
                ),
              ),
            ),
            if (action case final action?) ...[
              SizedBox(height: m.spacing(12)),
              action,
            ],
          ],
        ),
      ),
    );
  }
}
