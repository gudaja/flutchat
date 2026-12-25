import 'dart:async';

import 'package:flutchat/src/app/account_switcher.dart';
import 'package:flutchat/src/app/connection_bar.dart';
import 'package:flutchat/src/app/failures.dart';
import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/app/layout.dart';
import 'package:flutchat/src/app/routes.dart';
import 'package:flutchat/src/app/server_switcher.dart';
import 'package:flutchat/src/app/system_bars.dart';
import 'package:flutchat/src/app/widgets.dart';
import 'package:flutchat/src/downloads/downloads_page.dart';
import 'package:flutchat/src/e2ee/screens/e2ee_banner.dart';
import 'package:flutchat/src/first_sync/first_sync_gate.dart';
import 'package:flutchat/src/local_search/message_search_cubit.dart';
import 'package:flutchat/src/preferences/status_cubit.dart';
import 'package:flutchat/src/profile/account_nav.dart';
import 'package:flutchat/src/rooms/keyboard_shortcuts.dart';
import 'package:flutchat/src/rooms/reconnect_nudge.dart';
import 'package:flutchat/src/rooms/room_list_cubit.dart';
import 'package:flutchat/src/rooms/room_list_pane.dart';
import 'package:flutchat/src/rooms/room_list_peers.dart';
import 'package:flutchat/src/rooms/room_list_top_bar.dart';
import 'package:flutchat/src/rooms/room_menu.dart';
import 'package:flutchat/src/rooms/room_search_cubit.dart';
import 'package:flutchat/src/server_support/server_support_banner.dart';
import 'package:flutchat/src/session/account.dart';
import 'package:flutchat/src/session/session_cubit.dart';
import 'package:flutchat/src/uikit/app_action_menus.dart';
import 'package:flutchat/src/uikit/app_surfaces.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

/// Wspólna część `/pokoje` i `/pokoj/:rid`: górny pasek i lista pokoi żyją tu, więc filtr
/// nie ginie przy przejściu do pokoju. Na szerokim oknie lista stoi obok [child], na
/// wąskim jest szufladą: otwiera ją przycisk listy albo pisanie w polu szukania, a
/// systemowe „wstecz” najpierw ją zamyka.
class RoomsShell extends StatelessWidget {
  const RoomsShell({
    required this.selectedRid,
    required this.child,
    this.onNewChat,
    this.onCreate,
    this.directory = false,
    this.messageSearch = false,
    this.home = false,
    this.accountPage,
    this.accountParam,
    super.key,
  });

  /// Otwarte jest szukanie wiadomości (`/szukaj`).
  final bool messageSearch;

  final String? selectedRid;

  /// Konto z adresu ([Routes.accountParam]); null przy jednym koncie albo bez parametru.
  final String? accountParam;

  /// Otwarta strona główna (`/pokoje`).
  final bool home;
  final Widget child;

  /// Przycisk „Nowa rozmowa” w górnym pasku; null go chowa.
  final VoidCallback? onNewChat;

  /// Menu „Utwórz nowe” pod przyciskiem „+”; ma pierwszeństwo przed [onNewChat].
  final void Function(BuildContext button)? onCreate;

  /// Otwarty jest katalog (`/katalog`).
  final bool directory;

  /// Otwarta strona konta: zamiast listy pokoi nawigacja konta, jak w oryginale.
  final AccountPage? accountPage;

  @override
  Widget build(BuildContext context) {
    final account = context.select<SessionCubit, Account?>(
      (cubit) => cubit.state.account,
    );
    final multiple = context.select<SessionCubit, bool>(
      (cubit) => cubit.state.multiple,
    );
    // Bez konta przekierowanie zaraz zabierze z tego ekranu.
    if (account == null) return const Scaffold();
    // Adres innego konta, zanim przekierowanie przełączy konto: pusta klatka zamiast danych
    // nie tego konta (KS-06).
    final param = accountParam;
    final mismatch =
        multiple && param != null && param != accountRouteId(account.session);
    final switcher = context.read<AccountSwitcher?>();
    final bar =
        multiple && switcher != null && !RcRoomListPane.usesDrawer(context);
    final content = mismatch
        ? const Scaffold()
        : _accountShell(account, header: multiple && switcher != null && !bar);
    final shortcuts = switcher == null
        ? const <ShortcutActivator, VoidCallback>{}
        : accountShortcuts(context.read<SessionCubit>().state, switcher);
    final body = bar
        ? Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const ServerSwitcherBar(),
              Expanded(child: content),
            ],
          )
        : content;
    final nudged = ReconnectNudge(
      targets: () => [
        for (final entry in context.read<SessionCubit>().state.accounts)
          if (entry.account case final account?) account.realtime,
      ],
      child: body,
    );
    return shortcuts.isEmpty
        ? nudged
        : CallbackShortcuts(bindings: shortcuts, child: nudged);
  }

  Widget _accountShell(Account account, {required bool header}) {
    return MultiBlocProvider(
      key: ValueKey(account),
      providers: [
        BlocProvider(
          create: (_) =>
              RoomListCubit(account.data, preferences: account.preferences),
        ),
        BlocProvider(
          create: (_) => RoomListPeersCubit(
            realtime: account.realtime,
            registry: account.presence,
            myId: account.session.userId,
          ),
        ),
        BlocProvider(
          create: (_) => RoomSearchCubit(
            account: account.data,
            rest: account.api,
            me: account.session.me,
          ),
        ),
        // Jedno na konto: po przejściu do wiadomości i powrocie wyniki zostają.
        BlocProvider(create: (_) => MessageSearchCubit(account.localSearch)),
        BlocProvider(
          create: (_) => StatusCubit(
            preferences: account.preferences,
            api: account.statusApi,
          ),
        ),
      ],
      child: _RoomsLayout(
        account: account,
        selectedRid: selectedRid,
        home: home,
        onNewChat: onNewChat,
        onCreate: onCreate,
        directory: directory,
        messageSearch: messageSearch,
        accountPage: accountPage,
        accountHeader: header,
        child: child,
      ),
    );
  }
}

class _RoomsLayout extends StatefulWidget {
  const _RoomsLayout({
    required this.account,
    required this.selectedRid,
    required this.home,
    required this.onNewChat,
    required this.onCreate,
    required this.directory,
    required this.messageSearch,
    required this.accountPage,
    required this.accountHeader,
    required this.child,
  });

  final bool messageSearch;

  final Account account;

  /// Nazwa serwera z listą kont nad górnym paskiem (wąskie okno, kilka kont).
  final bool accountHeader;
  final String? selectedRid;
  final bool home;
  final VoidCallback? onNewChat;
  final void Function(BuildContext button)? onCreate;
  final bool directory;
  final AccountPage? accountPage;
  final Widget child;

  @override
  State<_RoomsLayout> createState() => _RoomsLayoutState();
}

class _RoomsLayoutState extends State<_RoomsLayout> {
  late final _query = TextEditingController(
    text: context.read<RoomListCubit>().state.query,
  );
  final _searchFocus = FocusNode(debugLabel: 'Szukaj pokoju');

  // Na wąskim oknie bez wybranego pokoju (i poza katalogiem) lista jest od razu otwarta.
  late bool _drawerOpen = _listOnly;

  bool get _listOnly =>
      widget.selectedRid == null &&
      !widget.directory &&
      !widget.messageSearch &&
      widget.accountPage == null;

  @override
  void initState() {
    super.initState();
    KeyboardHints.instance.addListener(_keyboardChanged);
    // Słuchacz niżej widzi tylko zmiany, a lista mogła być już wczytana.
    context.read<RoomListPeersCubit>().track(
      context.read<RoomListCubit>().state.rooms,
    );
  }

  @override
  void didUpdateWidget(_RoomsLayout old) {
    super.didUpdateWidget(old);
    if (old.selectedRid != widget.selectedRid ||
        old.directory != widget.directory ||
        old.messageSearch != widget.messageSearch ||
        old.accountPage != widget.accountPage) {
      _drawerOpen = _listOnly;
    }
  }

  @override
  void dispose() {
    KeyboardHints.instance.removeListener(_keyboardChanged);
    _query.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void _keyboardChanged() => setState(() {});

  void _open(String rid) {
    setState(() => _drawerOpen = false);
    context.go(Routes.room(rid));
  }

  Future<void> _savePreferences(Map<String, Object?> changes) async {
    try {
      await widget.account.preferences.updatePreferences(changes);
    } on RcException catch (error) {
      // Zmiana już wróciła do poprzedniej wartości.
      debugPrint('Preferencje listy: ${error.runtimeType}');
    }
  }

  void _setDrawer({required bool open}) => setState(() => _drawerOpen = open);

  /// Na wąskim oknie wyniki szukania są w szufladzie, jak w oryginale.
  void _search(String text) {
    context.read<RoomListCubit>().search(text);
    context.read<RoomSearchCubit>().search(text);
    if (RcRoomListPane.usesDrawer(context) && !_drawerOpen) {
      _setDrawer(open: true);
    }
  }

  /// Enter w polu szukania otwiera pierwszy wynik i czyści szukanie, jak wybór
  /// w `NavBarSearchListbox` oryginału (Ctrl+K, nazwa, Enter: lista wraca do pełnej).
  /// Kliknięty pokój zostawia filtr: tu wyniki są samą listą pokoi, nie oknem nad nią,
  /// więc można przejść po kilku znalezionych.
  void _openFirstResult() {
    final state = context.read<RoomListCubit>().state;
    if (state.query.trim().isEmpty) return;
    final first = state.groups.firstOrNull?.rooms.firstOrNull;
    final found = context.read<RoomSearchCubit>().state.items.firstOrNull;
    if (first == null && found == null) return;
    _clearSearch();
    if (first != null) return _open(first.rid);
    unawaited(_openFound(found!));
  }

  void _clearSearch() {
    if (_query.text.isEmpty &&
        context.read<RoomListCubit>().state.query.isEmpty) {
      return;
    }
    _query.clear();
    context.read<RoomListCubit>().search('');
    context.read<RoomSearchCubit>().search('');
  }

  /// Pokój z serwera otwiera się jak z katalogu, osoba otwiera rozmowę z nią.
  Future<void> _openFound(RoomSearchItem item) async {
    switch (item) {
      case ServerRoomResult(:final room):
        _open(room.id);
      // Otwarty pokój sam wraca na listę.
      case HiddenRoomResult(:final entry):
        _open(entry.rid);
      case ServerUserResult(:final user):
        final messenger = ScaffoldMessenger.maybeOf(context);
        final l10n = context.l10n;
        try {
          final rid = await widget.account.data.rooms.openDirectMessage([
            user.username!,
          ]);
          if (mounted) _open(rid);
        } on RcException catch (error) {
          messenger?.showSnackBar(
            SnackBar(
              content: Text(failureMessage(l10n, Failure.fromRc(error))),
            ),
          );
        }
    }
  }

  Future<void> _menu(
    RoomEntry entry,
    String title,
    Rect anchor,
    PointerDeviceKind? kind,
  ) => showRoomMenu(
    context,
    account: widget.account,
    entry: entry,
    title: title,
    anchor: anchor,
    kind: kind,
    open: entry.rid == widget.selectedRid,
    closeRoom: () => context.go(Routes.rooms),
    settings: context.read<RoomListCubit>().state.settings,
  );

  void _readAll() => unawaited(
    confirmReadAll(
      context,
      rooms: widget.account.data.rooms,
      entries: context.read<RoomListCubit>().state.rooms,
    ),
  );

  void _shortcuts() => unawaited(showKeyboardShortcuts(context));

  /// Szukanie wiadomości we wszystkich pokojach z tekstem pola szukania pokoi (pusty: z
  /// poprzednim tekstem). Pole szukania pokoi się czyści, bo wyniki są już na ekranie.
  void _searchMessages() {
    final text = _query.text.trim();
    if (text.isNotEmpty) _clearSearch();
    _setDrawer(open: false);
    context.go(Routes.searchMessages(text));
    context.read<MessageSearchCubit>().requestFocus();
  }

  /// Alt+↑ i Alt+↓: poprzedni i następny pokój w kolejności listy.
  void _openNext(int step) {
    final rooms = [
      for (final section in context.read<RoomListCubit>().state.groups)
        ...section.rooms,
    ];
    final index = rooms.indexWhere((e) => e.rid == widget.selectedRid);
    final next = index < 0 ? (step > 0 ? 0 : rooms.length - 1) : index + step;
    if (next >= 0 && next < rooms.length) _open(rooms[next].rid);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final drawer = RcRoomListPane.usesDrawer(context);
    final drawerOpen = drawer && _drawerOpen;
    // Pole szukania jest w górnym pasku: z fokusem w nim pasek zostaje.
    final crowded = keyboardCrowded(context) && !_searchFocus.hasFocus;
    final apple = appleShortcuts;
    final hints = KeyboardHints.instance.value;
    final search = RcSearchField(
      controller: _query,
      focusNode: _searchFocus,
      size: RcTextFieldSize.small,
      label: l10n.roomsSearch,
      placeholder: hints
          ? l10n.roomsSearchShortcut(apple ? '⌘K' : 'Ctrl+K')
          : l10n.roomsSearch,
      clearLabel: l10n.roomsSearchClear,
      onChanged: _search,
      onSubmitted: (_) => _openFirstResult(),
    );
    final me = widget.account.me.value;
    final page = widget.accountPage;
    // Wyniki szukania mają pierwszeństwo przed nawigacją konta.
    final searching = context.select<RoomListCubit, bool>(
      (cubit) => cubit.state.query.trim().isNotEmpty,
    );
    final accountNav = page == null || searching
        ? null
        : AccountNav(
            current: page,
            theme: Theme.of(context),
            settings: context.select<RoomListCubit, ServerSettings>(
              (cubit) => cubit.state.settings,
            ),
            history: widget.account.archive != null,
            onOpen: (page) {
              _setDrawer(open: false);
              context.go(page.path);
            },
            onClose: () => context.go(Routes.rooms),
          );
    return BlocListener<RoomListCubit, RoomListState>(
      listenWhen: (previous, current) => previous.rooms != current.rooms,
      listener: (context, state) =>
          context.read<RoomListPeersCubit>().track(state.rooms),
      child: CallbackShortcuts(
        bindings: {
          for (final key in [
            LogicalKeyboardKey.keyK,
            LogicalKeyboardKey.keyP,
            LogicalKeyboardKey.keyF,
          ])
            SingleActivator(key, control: !apple, meta: apple):
                _searchFocus.requestFocus,
          if (widget.account.localSearch != null)
            SingleActivator(
              LogicalKeyboardKey.keyF,
              control: !apple,
              meta: apple,
              shift: true,
            ): _searchMessages,
          // Jak `useEscapeKeyStroke` oryginału: Shift albo Ctrl na każdym systemie.
          const SingleActivator(LogicalKeyboardKey.escape, control: true):
              _readAll,
          const SingleActivator(LogicalKeyboardKey.escape, shift: true):
              _readAll,
          const SingleActivator(LogicalKeyboardKey.arrowUp, alt: true): () =>
              _openNext(-1),
          const SingleActivator(LogicalKeyboardKey.arrowDown, alt: true): () =>
              _openNext(1),
        },
        // Shift+? poza polem tekstowym, gdzie znak zapytania ma się wpisać.
        child: Shortcuts(
          shortcuts: const {CharacterActivator('?'): _ShortcutsIntent()},
          child: Actions(
            actions: {_ShortcutsIntent: _OutsideTextAction(_shortcuts)},
            // Przed trasami (także przed „wstecz” pokoju, które wraca do listy).
            child: BackButtonListener(
              onBackButtonPressed: () async {
                // Okno albo menu nad ekranem zamyka się pierwsze.
                if (!(ModalRoute.isCurrentOf(context) ?? true)) return false;
                if (drawerOpen) {
                  _setDrawer(open: false);
                  return true;
                }
                // Strony konta, katalog i szukanie otwiera `go`, więc stos tras jest pusty:
                // bez tego Android zamknąłby aplikację zamiast wrócić do listy pokoi.
                // Pokój obsługuje „wstecz” sam (panel, powrót do listy).
                if (widget.home || widget.selectedRid != null) return false;
                context.go(Routes.rooms);
                return true;
              },
              child: Scaffold(
                // Esc w pustym polu szukania (poza szufladą) zamyka szufladę z wynikami.
                // Pod Scaffold: jego nieaktywna akcja szuflady zatrzymałaby zamiar.
                body: Actions(
                  actions: {
                    if (drawerOpen)
                      DismissIntent: CallbackAction<DismissIntent>(
                        onInvoke: (_) => _setDrawer(open: false),
                      ),
                  },
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Przy klawiaturze w niskim oknie paski się chowają (bez wyjmowania
                      // z drzewa); odstęp na pasek stanu bierze wtedy pusty SafeArea.
                      Visibility(
                        visible: !crowded,
                        maintainState: true,
                        // Pasek stanu leży na nagłówku nawigacji (ciemnym także w jasnym
                        // motywie), więc ikony biorą jego jasność, nie jasność motywu.
                        child: AnnotatedRegion<SystemUiOverlayStyle>(
                          value: statusBarOver(
                            RcNavTheme.of(context).brightness,
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (widget.accountHeader)
                                const ServerSwitcherHeader(),
                              // Imię i awatar mogą się zmienić w trakcie pracy (NAP-15).
                              // Odstęp na pasek stanu bierze wtedy nagłówek kont nad paskiem.
                              MediaQuery.removePadding(
                                context: context,
                                removeTop: widget.accountHeader,
                                child: ValueListenableBuilder<Me>(
                                  valueListenable: widget.account.me,
                                  builder: (context, own, _) =>
                                      DownloadsEntryBuilder(
                                        builder: (context, downloads) =>
                                            RoomListTopBar(
                                              downloads: downloads,
                                              me: own,
                                              media: widget.account.media,
                                              userApps: () =>
                                                  userAppActionItems(
                                                    context.l10n,
                                                    widget.account,
                                                  ),
                                              onUserApp: (choice) =>
                                                  chooseUserAppAction(
                                                    widget.account,
                                                    choice,
                                                  ),
                                              search: search,
                                              onToggleList: drawer
                                                  ? () => _setDrawer(
                                                      open: !_drawerOpen,
                                                    )
                                                  : null,
                                              onHome: () =>
                                                  context.go(Routes.rooms),
                                              home: widget.home,
                                              onNewChat: widget.onNewChat,
                                              onCreate: widget.onCreate,
                                              onDirectory: () {
                                                _setDrawer(open: false);
                                                context.go(Routes.directory);
                                              },
                                              directory: widget.directory,
                                              onPreferences: () {
                                                _setDrawer(open: false);
                                                context.go(Routes.preferences);
                                              },
                                              onProfile: () {
                                                _setDrawer(open: false);
                                                context.go(Routes.profile);
                                              },
                                              onDeviceHistory:
                                                  widget.account.archive == null
                                                  ? null
                                                  : () {
                                                      _setDrawer(open: false);
                                                      context.go(
                                                        Routes.deviceHistory,
                                                      );
                                                    },
                                              onAddAccount: () {
                                                _setDrawer(open: false);
                                                context
                                                    .read<AccountSwitcher>()
                                                    .startAdding();
                                              },
                                              status: context
                                                  .read<StatusCubit>(),
                                              onShortcuts: hints
                                                  ? _shortcuts
                                                  : null,
                                              onPreferenceChange:
                                                  _savePreferences,
                                              e2ee: widget.account.e2ee,
                                            ),
                                      ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (crowded)
                        const SafeArea(bottom: false, child: SizedBox()),
                      const SessionNotices(),
                      ServerSupportBanner(account: widget.account),
                      E2eeBanner(cubit: widget.account.e2ee),
                      AppSurfaces(
                        account: widget.account,
                        selectedRid: widget.selectedRid,
                      ),
                      Expanded(
                        // Pasek stanu zajmuje już górny pasek.
                        child: MediaQuery.removePadding(
                          context: context,
                          removeTop: true,
                          child: FirstSyncGate(
                            account: widget.account,
                            child: RcRoomListPane(
                              drawerOpen: drawerOpen,
                              // Pisanie w polu otwiera szufladę: fokus zostaje w polu.
                              focusOnOpen: !_searchFocus.hasFocus,
                              onDismiss: () => _setDrawer(open: false),
                              dismissLabel: l10n.roomsHideList,
                              list: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  RoomListConnectionBar(
                                    realtime: widget.account.realtime,
                                  ),
                                  Expanded(
                                    child:
                                        accountNav ??
                                        RoomListPane(
                                          selectedRid: widget.selectedRid,
                                          me: me,
                                          media: widget.account.media,
                                          onOpen: _open,
                                          drafts: widget.account.drafts,
                                          onMenu: _menu,
                                          onOpenFound: (item) =>
                                              unawaited(_openFound(item)),
                                          onSearchMessages:
                                              widget.account.localSearch == null
                                              ? null
                                              : _searchMessages,
                                        ),
                                  ),
                                ],
                              ),
                              content: widget.child,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ShortcutsIntent extends Intent {
  const _ShortcutsIntent();
}

/// Akcja wyłączona, gdy fokus jest w polu tekstowym: klawisz trafia wtedy do pola.
class _OutsideTextAction extends Action<_ShortcutsIntent> {
  _OutsideTextAction(this._onInvoke);

  final VoidCallback _onInvoke;

  @override
  bool isEnabled(_ShortcutsIntent intent) =>
      FocusManager.instance.primaryFocus?.context
          ?.findAncestorWidgetOfExactType<EditableText>() ==
      null;

  @override
  void invoke(_ShortcutsIntent intent) => _onInvoke();
}

/// `/pokoje`: zachęta do wyboru pokoju obok listy (na wąskim oknie pod szufladą).
class RoomsHome extends StatelessWidget {
  const RoomsHome({super.key});

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    return ColoredBox(
      color: c.surfaceRoom,
      child: Center(
        child: Text(
          context.l10n.roomSelect,
          style: RcTypography.of(context).p2
              .copyWith(color: c.fontSecondaryInfo),
        ),
      ),
    );
  }
}
