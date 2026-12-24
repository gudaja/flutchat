import 'dart:async';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutchat/src/app/failures.dart';
import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/app/layout.dart';
import 'package:flutchat/src/app/routes.dart';
import 'package:flutchat/src/app_lock/app_lock_gate.dart';
import 'package:flutchat/src/commands/command_texts.dart';
import 'package:flutchat/src/commands/commands_cubit.dart';
import 'package:flutchat/src/commands/slash_commands.dart';
import 'package:flutchat/src/e2ee/screens/e2ee_room.dart';
import 'package:flutchat/src/message_lists/jump_cubit.dart';
import 'package:flutchat/src/message_lists/message_links.dart';
import 'package:flutchat/src/room/clock.dart';
import 'package:flutchat/src/room/composer/commands.dart';
import 'package:flutchat/src/room/composer_bar.dart';
import 'package:flutchat/src/room/composer_cubit.dart';
import 'package:flutchat/src/room/content/content_env.dart';
import 'package:flutchat/src/room/content/message_parts.dart';
import 'package:flutchat/src/room/left_room.dart';
import 'package:flutchat/src/room/message_actions.dart';
import 'package:flutchat/src/room/panels/room_panels.dart';
import 'package:flutchat/src/room/room_cubit.dart';
import 'package:flutchat/src/room/room_header.dart';
import 'package:flutchat/src/room/room_scope.dart';
import 'package:flutchat/src/room/room_timeline.dart';
import 'package:flutchat/src/room/text/date_texts.dart';
import 'package:flutchat/src/room/text/room_texts.dart';
import 'package:flutchat/src/room/timeline.dart';
import 'package:flutchat/src/room_create/room_invite_view.dart';
import 'package:flutchat/src/room_create/room_preview_view.dart';
import 'package:flutchat/src/room_info/announcement_bar.dart';
import 'package:flutchat/src/room_info/panel_parts.dart' show showActionFailure;
import 'package:flutchat/src/room_info/room_roles_cubit.dart';
import 'package:flutchat/src/rooms/room_list_cubit.dart';
import 'package:flutchat/src/session/account.dart';
import 'package:flutchat/src/session/session_cubit.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/md.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';
import 'package:url_launcher/url_launcher.dart';

/// Ekran rozmowy: nagłówek, pasek połączenia, oś wiadomości, pole wiadomości i panel boczny.
///
/// Cubity pokoju powstają dla konta z sesji i znikają razem z ekranem (klucz trasy to
/// `rid`). Otwarty panel jest w adresie ([panel], [panelParam]); panel niedostępny
/// w pokoju albo bez treści się nie pokazuje. [clock] i [toLocal] są do testów;
/// [onOpenThread] zastępuje otwieranie wątku w panelu (bez obu nie ma akcji wątku).
/// [jumpTo] (`?msg=` w adresie) przechodzi do wiadomości i znika z adresu.
class RoomPage extends StatelessWidget {
  const RoomPage({
    required this.rid,
    this.panel,
    this.panelParam,
    this.panels,
    this.clock = const SystemRoomClock(),
    this.toLocal = deviceLocalTime,
    this.onOpenThread,
    this.jumpTo,
    super.key,
  });

  final String rid;

  /// Id wiadomości, do której przejść.
  final String? jumpTo;

  /// Id otwartego panelu ([RoomPanel.id]) i jego parametr z adresu.
  final String? panel;
  final String? panelParam;

  /// Panele boczne; domyślnie [roomPanels].
  final List<RoomPanel>? panels;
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
    // Zaproszenie bez odpowiedzi (RL-15): bez cubitów pokoju, więc i bez historii.
    final invite = context.select<RoomListCubit, RoomEntry?>(
      (cubit) => switch (cubit.state.entry(rid)) {
        final entry? when entry.subscription.isInvite => entry,
        _ => null,
      },
    );
    if (invite != null) {
      return RoomInviteView(account: account, entry: invite);
    }
    return _RoomScreen(
      key: ObjectKey(account),
      account: account,
      rid: rid,
      panel: panel,
      panelParam: panelParam,
      panels: panels ?? roomPanels,
      clock: clock,
      toLocal: toLocal,
      onOpenThread: onOpenThread,
      jumpTo: jumpTo,
    );
  }
}

class _RoomScreen extends StatefulWidget {
  const _RoomScreen({
    required this.account,
    required this.rid,
    required this.panel,
    required this.panelParam,
    required this.panels,
    required this.clock,
    required this.toLocal,
    required this.onOpenThread,
    required this.jumpTo,
    super.key,
  });

  final Account account;
  final String rid;
  final String? panel;
  final String? panelParam;
  final List<RoomPanel> panels;
  final RoomClock clock;
  final LocalTime toLocal;
  final void Function(String messageId)? onOpenThread;
  final String? jumpTo;

  @override
  State<_RoomScreen> createState() => _RoomScreenState();
}

class _RoomScreenState extends State<_RoomScreen> {
  late RoomCubit _room;
  late ComposerCubit _composer;
  late JumpCubit _jump;
  StreamSubscription<JumpState>? _jumps;

  /// Komendy slash pola pokoju; null, gdy konto ich nie obsługuje.
  CommandsCubit? _commands;
  StreamSubscription<RoomState>? _roomChanges;
  late RoomRolesCubit _roles;
  StreamSubscription<RealtimeStatus>? _connection;
  StreamSubscription<RoomActionFailure>? _failures;
  late final StreamSubscription<ServerSettings> _settingsChanges;
  ServerSettings _settings = const ServerSettings({});
  RoomScopeData? _scope;
  final _composerControl = ComposerBarController();
  bool _composerFocused = false;
  bool _dragging = false;

  final _panelScope = FocusScopeNode(debugLabel: 'Panel boczny pokoju');
  final _pageFocus = FocusNode(debugLabel: 'Ekran pokoju');

  /// Panel na ekranie (id i parametr); jego zmiana przenosi fokus.
  String? _shownPanel;

  /// Panel z adresu, który był dostępny i pokazany (NAP-18).
  String? _availablePanel;

  /// Co otworzyło panel: po zamknięciu wraca tam fokus.
  FocusNode? _panelOpener;

  /// Miejsce ostatniego naciśnięcia: przy nim staje menu reakcji. Klawisz je zeruje,
  /// bo wtedy menu staje przy przycisku z fokusem.
  Offset? _lastPointer;

  late final _partsActions = MessagePartsActions(
    onReaction: (id, code) => unawaited(toggleReaction(_scopeData(), id, code)),
    onLink: (url, label) => unawaited(_openLink(url, label)),
    onUserMention: _openUser,
    onRoomMention: _openRoom,
    onOpenThread: _onOpenThread,
    onAddReaction: _addReaction,
    onFillComposer: (text) {
      _composer.setText(text);
      _composerControl.focus();
    },
    onQuoteMessage: (id) => unawaited(_quoteMessage(id)),
    roomImages: _roomImages,
  );

  /// Strona obrazów pokoju dla galerii podglądu.
  Future<FilePage> _roomImages(int offset, int count) {
    final type = _room.state.entry?.type;
    // Opuszczony pokój (ARC-09): bez żądań do serwera, galeria ma tylko otwarty obraz.
    if (type == null || _room.state.rules.isLeft) {
      return Future.value((files: <RoomFile>[], total: 0));
    }
    return _account.api.roomFiles(
      widget.rid,
      type,
      typeGroup: RoomFileType.image.typeGroup,
      offset: offset,
      count: count,
    );
  }

  /// Wątek w panelu, gdy panel wątku ma treść; inaczej tylko z [RoomPage.onOpenThread].
  late final void Function(String messageId)? _onOpenThread =
      widget.onOpenThread ??
      (widget.panels.any(
            (p) => p.id == RoomPanelIds.thread && p.builder != null,
          )
          ? (id) => _openPanel(RoomPanelIds.thread, param: id)
          : null);

  Account get _account => widget.account;

  @override
  void initState() {
    super.initState();
    _open();
    _settingsChanges = _account.data.watchSettings().listen(
      (settings) {
        setState(() => _settings = settings);
        _jump.rebuild();
        _syncCommands();
      },
      // Bez ustawień zostają domyślne.
      onError: (Object _) {},
    );
    FocusManager.instance.addListener(_onFocusChange);
    _startJump();
  }

  @override
  void didUpdateWidget(_RoomScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.jumpTo != oldWidget.jumpTo) _startJump();
  }

  /// Przejście do wiadomości z adresu; potem adres bez niej, więc kolejne przejście do tej
  /// samej wiadomości znów zadziała.
  void _startJump() {
    final id = widget.jumpTo;
    if (id == null) return;
    _jumpInAddress = id;
    unawaited(_jump.jump(id));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _jumpInAddress == id) context.go(_location);
    });
  }

  /// Przejście z adresu, którego `?msg=` jeszcze nie zdjęto; null, gdy skok sam zmienił
  /// adres (wątek w panelu), bo zdjęcie wróciłoby do poprzedniego.
  String? _jumpInAddress;

  /// Bieżący adres ekranu bez przejścia do wiadomości.
  String get _location => switch (widget.panel) {
    final panel? => Routes.roomPanel(widget.rid, panel, widget.panelParam),
    null => Routes.room(widget.rid),
  };

  void _onJump(JumpState jump) {
    if (!mounted) return;
    final l10n = context.l10n;
    switch (jump.status) {
      case JumpStatus.inThread:
        final thread = jump.threadId!;
        if (widget.panel != RoomPanelIds.thread ||
            widget.panelParam != thread) {
          _jumpInAddress = null;
          _openPanel(RoomPanelIds.thread, param: thread);
        }
      case JumpStatus.notFound:
        _notify(l10n.messageListNotFound);
      case JumpStatus.failed:
        _notify(l10n.messageListJumpFailed);
      default:
        break;
    }
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_onFocusChange);
    unawaited(_settingsChanges.cancel());
    _pageFocus.dispose();
    _panelScope.dispose();
    unawaited(_close());
    super.dispose();
  }

  void _open() {
    _opened = true;
    final account = _account;
    _room = RoomCubit(
      account: account.data,
      realtime: account.realtime,
      session: account.session,
      rid: widget.rid,
      permissions: account.permissions,
      rest: account.api,
      presence: account.presence,
      operations: account.roomOperations,
      clock: widget.clock,
      toLocal: widget.toLocal,
      leftRooms: account.archive?.watchLeftRooms(),
    );
    _composer = ComposerCubit(
      room: _room,
      account: account.data,
      realtime: account.realtime,
      drafts: account.drafts,
    );
    _failures = _room.failures.listen(_onFailure);
    _jump = JumpCubit(
      operations: account.operations,
      rid: widget.rid,
      clock: widget.clock,
      build: (messages) => buildTimeline(
        messages,
        groupingPeriod: _settings.messageGroupingPeriod,
        toLocal: widget.toLocal,
        hiddenSystemTypes: hiddenSystemTypes(_settings),
      ),
      onWindow: _room.showWindow,
    );
    _jumps = _jump.stream.listen(_onJump);
    _commands = composerCommands(account, _room, clock: widget.clock);
    _roles = RoomRolesCubit(
      rid: widget.rid,
      api: account.moderation,
      systemMessages: _room.stream
          .where((state) => state.status == RoomStatus.ready)
          .map(
            (state) => state.items.whereType<SystemMessageItem>().map(
              (item) => item.message,
            ),
          ),
      // Pierwsze pobranie dopiero, gdy wiadomo, że pokój nie jest opuszczony (ARC-09).
      fetchNow: false,
    );
    _rolesFetched = false;
    // Role pobrane bez sieci (start bez połączenia) przychodzą po jego powrocie; inaczej
    // plakietki ról przy wiadomościach nie wróciłyby do zamknięcia pokoju (NAP-40).
    // Pierwsze zdarzenie `statusChanges` to stan bieżący; odświeżamy dopiero na przejściu.
    bool? connected;
    _connection = account.realtime.statusChanges.listen((status) {
      final now = status == RealtimeStatus.connected;
      if (now && connected == false && !_room.state.rules.isLeft) {
        unawaited(_roles.refresh());
      }
      connected = now;
    });
    // Przed polem pisania: dostępność komend zależy od szyfrowania pokoju.
    _roomChanges = _room.stream.listen((state) {
      _syncCommands();
      _fetchRoles(state);
    });
    _syncCommands();
  }

  void _syncCommands() => syncCommands(_commands, _settings, _room.state.entry);

  bool _rolesFetched = false;

  /// Opuszczony pokój nie pyta serwera o role: historia jest tylko na urządzeniu.
  void _fetchRoles(RoomState state) {
    if (_rolesFetched ||
        state.status == RoomStatus.loading ||
        state.rules.isLeft) {
      return;
    }
    _rolesFetched = true;
    unawaited(_roles.refresh());
  }

  /// Najpierw pole (kończy „pisze…”), potem pokój, który zamyka pokój w repozytorium.
  /// Czy cubity pokoju są otwarte; zamknięcie w trakcie `_reopen` nie może się
  /// powtórzyć w `dispose` (repozytorium policzyłoby zamknięcie dwa razy).
  bool _opened = false;

  Future<void> _close() async {
    if (!_opened) return;
    _opened = false;
    final room = _room;
    final composer = _composer;
    unawaited(_failures?.cancel());
    unawaited(_jumps?.cancel());
    unawaited(_jump.close());
    unawaited(_roomChanges?.cancel());
    unawaited(_commands?.close());
    unawaited(_connection?.cancel());
    unawaited(_roles.close());
    await composer.close().whenComplete(room.close);
  }

  /// Ponowne otwarcie pokoju po błędzie odczytu albo po dołączeniu z podglądu. Dopiero
  /// po zamknięciu: repozytorium liczy otwarcia i przy wciąż otwartym pokoju nie
  /// uzupełniłoby go od nowa (po dołączeniu oś zostałaby bez historii).
  Future<void> _reopen() async {
    await _close();
    if (mounted) setState(_open);
  }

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
      focusComposer: _composerControl.focus,
      quickReactions: _quickReactions,
      onOpenThread: _onOpenThread,
      onUser: _onUser,
      onOpenNamedRoom: (room) => unawaited(_openNamedRoom(room)),
    );
  }

  /// Karta użytkownika w panelu, gdy panel ma treść; inaczej rozmowa z nim (jak dotąd).
  late final void Function(String username)? _onUser =
      widget.panels.any((p) => p.id == RoomPanelIds.user && p.builder != null)
      ? (username) => _openPanel(RoomPanelIds.user, param: username)
      : null;

  void _openUser(String username) {
    if (_onUser case final open?) {
      open(username);
    } else {
      unawaited(_openDirect(username));
    }
  }

  ServerSettings? _scopeSettings;

  /// Ekran pokazuje historię opuszczonego pokoju.
  bool _left = false;

  /// Do opuszczonego kanału publicznego bez hasła można wrócić z jego kopii; po dołączeniu
  /// ekran otwiera zwykły pokój ([_onStatus]).
  bool get _canJoinLeft {
    final entry = _room.state.entry;
    return entry?.type == RoomType.channel &&
        !(entry?.room?.joinCodeRequired ?? false);
  }

  Future<void> _joinLeft() async {
    try {
      await _account.roomOperations.join(widget.rid);
    } on RcException catch (error) {
      if (mounted) showActionFailure(context, error);
    }
  }

  void _notify(String text) =>
      ScaffoldMessenger.maybeOf(context)
          ?.showSnackBar(SnackBar(content: Text(text)));

  void _onFailure(RoomActionFailure failure) {
    if (mounted) _notify(roomActionFailureText(context.l10n, failure));
  }

  /// Na desktopie po wejściu do pokoju można od razu pisać, jak w oryginale (chyba że
  /// fokus ma już otwarty panel).
  void _onStatus(BuildContext context, RoomState state) {
    // Powrót do opuszczonego pokoju na tym ekranie: zwykły pokój otwiera się od nowa, bo
    // opuszczonego repozytorium nie otwierało (bez synchronizacji).
    final left = state.rules.isLeft;
    final rejoined = _left && !left && state.status == RoomStatus.ready;
    _left = left;
    if (rejoined) {
      unawaited(_reopen());
      return;
    }
    if (_composerFocused || state.status != RoomStatus.ready) return;
    _composerFocused = true;
    if (RcMetrics.of(context).isTouch) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_panelScope.hasFocus) _composerControl.focus();
    });
  }

  /// Klik myszą poza polem zdejmuje z niego fokus, a przycisk, który otworzył menu albo
  /// okno, często już znika. Fokus bez miejsca na ekranie pokoju wraca więc do pola, żeby
  /// pisanie po zamknięciu okna nie przepadało (na dotyku bez klawiatury ekranowej).
  void _onFocusChange() {
    if (!_isFocusLost()) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _isFocusLost() && !RcMetrics.of(context).isTouch) {
        _composerControl.focus();
      }
    });
  }

  bool _isFocusLost() {
    final focus = FocusManager.instance.primaryFocus;
    return focus is FocusScopeNode && _pageFocus.ancestors.contains(focus);
  }

  void _back() => context.go(Routes.rooms);

  /// Otwiera panel; [opener] dostanie fokus po zamknięciu (domyślnie bieżący fokus).
  void _openPanel(String id, {String? param, FocusNode? opener}) {
    _panelOpener = opener ?? FocusManager.instance.primaryFocus;
    context.go(Routes.roomPanel(widget.rid, id, param));
  }

  /// Akcja nagłówka: otwiera panel, a otwarty zamyka (jak w oryginale).
  void _togglePanel(RoomPanel panel, FocusNode opener) {
    if (panel.id == widget.panel) {
      _closePanel();
    } else {
      _openPanel(panel.id, opener: opener);
    }
  }

  void _closePanel() => context.go(Routes.room(widget.rid));

  /// Panel z adresu, który przestał być dostępny (np. edycja po utracie roli), zamykamy:
  /// bez tego adres zostaje i panel wraca sam, gdy rola wróci (NAP-18). Panel jeszcze
  /// niedostępny przy wczytywaniu pokoju nie jest zamykany.
  void _closeLostPanel(RoomPanel? panel) {
    final requested = widget.panel;
    if (panel != null) {
      _availablePanel = requested;
      return;
    }
    if (requested == null || _availablePanel != requested) return;
    _availablePanel = null;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && widget.panel == requested) _closePanel();
    });
  }

  /// Fokus przy zmianie panelu: do otwartego panelu, a po zamknięciu tam, skąd go otwarto
  /// (bez tego do pola wiadomości). Przy klawiaturze na pierwszy element panelu, przy
  /// dotyku na sam panel, żeby nie otwierać klawiatury ekranowej.
  void _onPanelShown(String? shown, {bool focus = true}) {
    if (shown == _shownPanel) return;
    final opened = shown != null;
    final previous = _shownPanel;
    _shownPanel = shown;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (opened) {
        if (!focus) return;
        // Po zmianach fokusu z budowy panelu: pole z autofocus (np. szukanie) zostaje.
        // Pole prosi o fokus dopiero w wywołaniu po klatce (za tym), a fokus zmienia
        // mikrozadanie zaplanowane wtedy: sprawdzenie w mikrozadaniu po nim.
        scheduleMicrotask(() => scheduleMicrotask(_focusOpenedPanel));
        return;
      }
      if (previous == null) return;
      final opener = _panelOpener;
      _panelOpener = null;
      if (opener != null && opener.context != null && opener.canRequestFocus) {
        opener.requestFocus();
      } else if (!RcMetrics.of(context).isTouch) {
        _composerControl.focus();
      }
    });
  }

  void _focusOpenedPanel() {
    if (!mounted) return;
    final focused = FocusManager.instance.primaryFocus;
    if (focused != null && focused.ancestors.contains(_panelScope)) return;
    final keyboard =
        FocusManager.instance.highlightMode == FocusHighlightMode.traditional;
    final first = keyboard
        ? FocusTraversalGroup.of(context).findFirstFocus(_panelScope)
        : null;
    (first ?? _panelScope).requestFocus();
  }

  void _onDragEntered() {
    if (_composerControl.canAttach) setState(() => _dragging = true);
  }

  void _onDragExited() {
    if (_dragging) setState(() => _dragging = false);
  }

  Future<void> _onDrop(DropDoneDetails details) async {
    _onDragExited();
    await _composerControl.drop(details);
  }

  /// Otwiera tylko adresy z dozwolonym schematem; gdy tekst linku udaje inny adres, najpierw
  /// pyta i pokazuje prawdziwy host.
  Future<void> _openLink(String url, String? label) async {
    final uri = Uri.tryParse(url);
    if (uri == null || !isClickableUrl(url)) return;
    if (_scopeData().links.parse(url) case final link?) {
      if (await _openMessageLink(link) || !mounted) return;
    }
    if (misleadingLinkHost(url, label) case final host?) {
      final l10n = context.l10n;
      final open = await showRcModal<bool>(
        context: context,
        builder: (context) => RcModal(
          title: l10n.contentLinkCheckTitle,
          actions: [
            RcButton(
              variant: RcButtonVariant.secondary,
              autofocus: true,
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(l10n.cancel),
            ),
            RcButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(l10n.contentLinkCheckOpen),
            ),
          ],
          child: Text(l10n.contentLinkCheckBody(host)),
        ),
      );
      if (open != true || !mounted) return;
    }
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  /// Link do wiadomości (permalink, cytat): przejście do niej w pokoju z mojej listy, a gdy
  /// pokoju po nazwie nie ma na liście, w pokoju wiadomości z serwera. Fałsz: nieznana.
  Future<bool> _openMessageLink(MessageLink link) async {
    final rooms = context.read<RoomListCubit>().state.rooms;
    var rid = rooms
        .where(
          (e) => e.rid == link.roomName || e.subscription.name == link.roomName,
        )
        .firstOrNull
        ?.rid;
    if (rid == null) {
      try {
        rid = (await _account.operations.findMessage(link.messageId))?.rid;
      } on RcException catch (error) {
        debugPrint('Wiadomość z linku: ${error.runtimeType}');
      }
    }
    if (rid == null || !mounted) return false;
    context.go(
      Routes.withMessage(
        rid == widget.rid ? _location : Routes.room(rid),
        link.messageId,
      ),
    );
    return true;
  }

  Future<void> _openDirect(String username) async {
    if (username == _account.me.value.username) return;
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

  Message? _message(String id) => [..._room.state.items, ..._jump.state.items]
      .whereType<MessageItem>()
      .map((item) => item.message)
      .where((message) => message.id == id)
      .firstOrNull;

  /// Przy ostatnim naciśnięciu albo przy przycisku z fokusem.
  Rect? get _menuAnchor => switch (_lastPointer) {
    final pointer? => pointer & Size.zero,
    null => FocusManager.instance.primaryFocus?.rect,
  };

  /// Stary przycisk załącznika: cytat wiadomości w polu pisania.
  Future<void> _quoteMessage(String id) async {
    final room = _room.state.entry?.room;
    final message = _message(id) ?? await _account.operations.findMessage(id);
    if (room == null || message == null || !mounted) return;
    _composer.addQuote(_scopeData().links.permalink(room, message));
    _composerControl.focus();
  }

  /// `/open`: pokój z mojej listy po nazwie, rozmowa bezpośrednia (zakładana, gdy jej nie
  /// ma) albo kanał z wyszukiwarki serwera.
  Future<void> _openNamedRoom(ClientCommandOpenRoom target) async {
    final name = target.name;
    final types = target.types;
    bool fits(RoomType type) => types.isEmpty || types.contains(type);
    final mine = context
        .read<RoomListCubit>()
        .state
        .rooms
        .where((e) => e.subscription.name == name && fits(e.type))
        .firstOrNull;
    if (mine != null) {
      context.go(Routes.room(mine.rid));
      return;
    }
    try {
      if (types.length == 1 && types.single == RoomType.direct) {
        await _openDirect(name);
        return;
      }
      final found = await _account.api.spotlight(name);
      final room = found.rooms
          .where((r) => r.name == name && fits(r.type))
          .firstOrNull;
      if (!mounted) return;
      if (room != null) {
        context.go(Routes.room(room.id));
      } else {
        _notify(context.l10n.commandRoomNotFound(name));
      }
    } on RcException {
      if (mounted) _notify(context.l10n.commandRoomNotFound(name));
    }
  }

  /// Szybkie reakcje z paska akcji.
  void _quickReactions(String messageId) {
    final message = _message(messageId);
    if (message == null) return;
    unawaited(
      showReactionMenu(context, _scopeData(), message, anchor: _menuAnchor),
    );
  }

  /// Dymek „+” przy reakcjach: od razu pełny wybór emoji, jak w oryginale.
  void _addReaction(String messageId) {
    final message = _message(messageId);
    if (message == null) return;
    unawaited(
      showReactionPicker(context, _scopeData(), message, anchor: _menuAnchor),
    );
  }

  /// Panele, które może otworzyć podgląd pokoju spoza listy (NAP-23).
  Set<String> _previewPanels = const {};

  RoomPanel? _panelIn(RoomState state) => state.status == RoomStatus.unavailable
      ? widget.panels
            .where(
              (panel) =>
                  panel.id == widget.panel && _previewPanels.contains(panel.id),
            )
            .firstOrNull
      : availableRoomPanel(widget.panels, widget.panel, state.rules);

  @override
  Widget build(BuildContext context) => BlocBuilder<RoomCubit, RoomState>(
    bloc: _room,
    buildWhen: (previous, current) => _panelIn(previous) != _panelIn(current),
    // Bieżący stan, nie ostatni przepuszczony przez `buildWhen`: panel z adresu mógł się
    // zmienić od tamtej pory.
    builder: (context, _) => _screen(context, _panelIn(_room.state)),
  );

  Widget _screen(BuildContext context, RoomPanel? panel) {
    _commands?.texts = CommandTexts(context.l10n.localeName);
    _closeLostPanel(panel);
    final wide = isWideLayout(context);
    final open = panel != null;
    final covered = open && !RcContextualBarLayout.besideContent(context);
    _onPanelShown(
      open ? '${panel.id}/${widget.panelParam}' : null,
      focus: panel?.takesFocus != false || covered,
    );
    final page = MultiBlocProvider(
      providers: [
        BlocProvider.value(value: _room),
        BlocProvider.value(value: _composer),
        BlocProvider.value(value: _jump),
        BlocProvider.value(value: _roles),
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
                // Klawiatura w niskim oknie: nagłówek chowa się, żeby pole zostało nad nią.
                Visibility(
                  visible: !keyboardCrowded(context),
                  maintainState: true,
                  child: RoomHeaderBar(
                    account: _account,
                    panels: widget.panels,
                    activePanel: panel?.id,
                    onPanel: _togglePanel,
                  ),
                ),
                const _ConnectionBar(),
                Expanded(
                  child: RcContextualBarLayout(
                    // Pliki upuszczone na rozmowę idą do pola wiadomości, jak
                    // w oryginale; panel nad rozmową przyjmuje je sam.
                    content: DropTarget(
                      enable: !covered && !AppLockScope.covers(context),
                      onDragEntered: (_) => _onDragEntered(),
                      onDragExited: (_) => _onDragExited(),
                      onDragDone: (details) => unawaited(_onDrop(details)),
                      child: Stack(
                        children: [
                          Positioned.fill(
                            // Ogłoszenie nad rozmową, obok panelu (`RoomBody`).
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                const RoomAnnouncementBar(),
                                Expanded(
                                  child: BlocConsumer<RoomCubit, RoomState>(
                                    listenWhen: (previous, current) =>
                                        previous.status != current.status ||
                                        previous.rules.leftAt !=
                                            current.rules.leftAt,
                                    listener: _onStatus,
                                    buildWhen: (previous, current) =>
                                        previous.status != current.status ||
                                        previous.rules.leftAt !=
                                            current.rules.leftAt ||
                                        previous.rules.leftFromFile !=
                                            current.rules.leftFromFile,
                                    builder: (context, state) => _body(
                                      context,
                                      state.status,
                                      state.rules.leftAt,
                                      fromFile: state.rules.leftFromFile,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (_dragging)
                            const Positioned.fill(child: ComposerDropHint()),
                        ],
                      ),
                    ),
                    bar: panel == null
                        ? null
                        : FocusScope(
                            node: _panelScope,
                            child: Builder(
                              builder: (context) => panel.builder!(
                                context,
                                RoomPanelArgs(
                                  rid: widget.rid,
                                  param: widget.panelParam,
                                  close: _closePanel,
                                  open: (id, {param}) => _openPanel(
                                    id,
                                    param: param,
                                    opener: _panelOpener,
                                  ),
                                ),
                              ),
                            ),
                          ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    // Na wąskim oknie pokój zastępuje listę: systemowe „wstecz” i Esc wracają do niej,
    // a przy otwartym panelu najpierw go zamykają. Drzewo jest to samo przy obu
    // szerokościach, więc zmiana okna nie gubi stanu osi.
    return PopScope(
      canPop: wide && !open,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (open) {
          _closePanel();
        } else if (!wide) {
          _back();
        }
      },
      child: CallbackShortcuts(
        bindings: {
          if (open)
            const SingleActivator(LogicalKeyboardKey.escape): _closePanel
          else if (!wide)
            const SingleActivator(LogicalKeyboardKey.escape): _back,
        },
        child: Focus(
          focusNode: _pageFocus,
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

  Widget _body(
    BuildContext context,
    RoomStatus status,
    DateTime? leftAt, {
    bool fromFile = false,
  }) {
    final l10n = context.l10n;
    switch (status) {
      case RoomStatus.loading:
        return Center(child: RcLoadingIndicator(label: context.l10n.loading));
      case RoomStatus.unavailable:
        // Pokój spoza mojej listy: podgląd z „Dołącz”, potem zwykły widok od nowa.
        return RoomPreview(
          rid: widget.rid,
          onJoined: () => unawaited(_reopen()),
          activePanel: widget.panel,
          onPanel: (id, opener) {
            final panel = widget.panels.where((p) => p.id == id).firstOrNull;
            if (panel != null) _togglePanel(panel, opener);
          },
          onPanelsChanged: (panels) {
            if (mounted) setState(() => _previewPanels = panels);
          },
        );
      case RoomStatus.failed:
        return _Notice(
          text: l10n.roomLoadFailed,
          error: true,
          action: RcButton(
            variant: RcButtonVariant.secondary,
            size: RcButtonSize.small,
            onPressed: () => unawaited(_reopen()),
            child: Text(l10n.retry),
          ),
        );
      case RoomStatus.ready when leftAt != null:
        // Opuszczony pokój (ARC-09): odszyfrowana kopia z urządzenia, bez pola wiadomości.
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: RoomTimeline(commands: _commands)),
            SafeArea(
              top: false,
              child: LeftRoomBar(
                leftAt: widget.toLocal(leftAt),
                fromFile: fromFile,
                onJoin: _canJoinLeft ? () => unawaited(_joinLeft()) : null,
              ),
            ),
          ],
        );
      case RoomStatus.ready:
        // Pokój szyfrowany bez hasła albo klucza: ekran zamiast rozmowy, jak w oryginale.
        return E2eeRoomGate(
          cubit: _account.e2ee,
          rid: widget.rid,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: RoomTimeline(commands: _commands)),
              E2eeUnencryptedHint(cubit: _account.e2ee, rid: widget.rid),
              SafeArea(
                top: false,
                child: ComposerBar(
                  controller: _composerControl,
                  acceptsDrops: false,
                  commands: _commands,
                  onOpenRoom: (room) => unawaited(_openNamedRoom(room)),
                ),
              ),
            ],
          ),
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
    final (status, left) = context.select<RoomCubit, (RealtimeStatus, bool)>(
      (cubit) => (cubit.state.connection, cubit.state.rules.isLeft),
    );
    // Opuszczony pokój (ARC-09) nie zależy od połączenia.
    if (left) return const SizedBox.shrink();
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
      container: true,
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
              container: true,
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
