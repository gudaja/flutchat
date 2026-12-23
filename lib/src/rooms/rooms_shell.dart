import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/app/routes.dart';
import 'package:flutchat/src/app/widgets.dart';
import 'package:flutchat/src/rooms/room_list_avatars.dart';
import 'package:flutchat/src/rooms/room_list_cubit.dart';
import 'package:flutchat/src/rooms/room_list_pane.dart';
import 'package:flutchat/src/rooms/room_list_peers.dart';
import 'package:flutchat/src/rooms/room_list_top_bar.dart';
import 'package:flutchat/src/session/account.dart';
import 'package:flutchat/src/session/session_cubit.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

/// Wspólna część `/pokoje` i `/pokoj/:rid`: górny pasek i lista pokoi żyją tu, więc filtr
/// nie ginie przy przejściu do pokoju. Na szerokim oknie lista stoi obok [child], na
/// wąskim jest szufladą.
class RoomsShell extends StatelessWidget {
  const RoomsShell({
    required this.selectedRid,
    required this.child,
    this.onNewChat,
    super.key,
  });

  final String? selectedRid;
  final Widget child;

  /// Przycisk „Nowa rozmowa” w górnym pasku; null go chowa.
  final VoidCallback? onNewChat;

  @override
  Widget build(BuildContext context) {
    final account = context.select<SessionCubit, Account?>(
      (cubit) => cubit.state.account,
    );
    // Bez konta przekierowanie zaraz zabierze z tego ekranu.
    if (account == null) return const Scaffold();
    return MultiBlocProvider(
      key: ValueKey(account),
      providers: [
        BlocProvider(create: (_) => RoomListCubit(account.data)),
        BlocProvider(
          create: (_) => RoomListPeersCubit(
            rest: account.api,
            realtime: account.realtime,
            registry: account.presence,
            myId: account.session.userId,
          ),
        ),
      ],
      child: _RoomsLayout(
        account: account,
        selectedRid: selectedRid,
        onNewChat: onNewChat,
        child: child,
      ),
    );
  }
}

class _RoomsLayout extends StatefulWidget {
  const _RoomsLayout({
    required this.account,
    required this.selectedRid,
    required this.onNewChat,
    required this.child,
  });

  final Account account;
  final String? selectedRid;
  final VoidCallback? onNewChat;
  final Widget child;

  @override
  State<_RoomsLayout> createState() => _RoomsLayoutState();
}

class _RoomsLayoutState extends State<_RoomsLayout> {
  late final _query = TextEditingController(
    text: context.read<RoomListCubit>().state.query,
  );
  final _searchFocus = FocusNode(debugLabel: 'Szukaj pokoju');
  late final _avatars = RoomListAvatars(widget.account.session);

  // Na wąskim oknie bez wybranego pokoju lista jest od razu otwarta.
  late bool _drawerOpen = widget.selectedRid == null;

  @override
  void initState() {
    super.initState();
    // Słuchacz niżej widzi tylko zmiany, a lista mogła być już wczytana.
    context.read<RoomListPeersCubit>().track(
      context.read<RoomListCubit>().state.rooms,
    );
  }

  @override
  void didUpdateWidget(_RoomsLayout old) {
    super.didUpdateWidget(old);
    if (old.selectedRid != widget.selectedRid) {
      _drawerOpen = widget.selectedRid == null;
    }
  }

  @override
  void dispose() {
    _query.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void _open(String rid) {
    setState(() => _drawerOpen = false);
    context.go(Routes.room(rid));
  }

  void _setDrawer({required bool open}) => setState(() => _drawerOpen = open);

  void _focusSearch() {
    if (RcRoomListPane.usesDrawer(context) && !_drawerOpen) {
      _setDrawer(open: true);
      // Pole w zamkniętej szufladzie jest wyłączone z fokusu do następnej klatki.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _searchFocus.requestFocus();
      });
      return;
    }
    _searchFocus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final drawer = RcRoomListPane.usesDrawer(context);
    final apple = switch (defaultTargetPlatform) {
      TargetPlatform.macOS || TargetPlatform.iOS => true,
      _ => false,
    };
    final search = RcSearchField(
      controller: _query,
      focusNode: _searchFocus,
      size: RcTextFieldSize.small,
      label: l10n.roomsSearch,
      placeholder: l10n.roomsSearchShortcut(apple ? '⌘K' : 'Ctrl+K'),
      clearLabel: l10n.roomsSearchClear,
      onChanged: context.read<RoomListCubit>().search,
    );
    final me = widget.account.session.me;
    return BlocListener<RoomListCubit, RoomListState>(
      listenWhen: (previous, current) => previous.rooms != current.rooms,
      listener: (context, state) =>
          context.read<RoomListPeersCubit>().track(state.rooms),
      child: CallbackShortcuts(
        bindings: {
          for (final key in [LogicalKeyboardKey.keyK, LogicalKeyboardKey.keyF])
            SingleActivator(key, control: !apple, meta: apple): _focusSearch,
        },
        child: Scaffold(
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              RoomListTopBar(
                me: me,
                avatars: _avatars,
                search: drawer ? null : search,
                onToggleList: drawer
                    ? () => _setDrawer(open: !_drawerOpen)
                    : null,
                onNewChat: widget.onNewChat,
              ),
              const SessionNotices(),
              Expanded(
                // Pasek stanu zajmuje już górny pasek.
                child: MediaQuery.removePadding(
                  context: context,
                  removeTop: true,
                  child: RcRoomListPane(
                    drawerOpen: drawer && _drawerOpen,
                    onDismiss: () => _setDrawer(open: false),
                    dismissLabel: l10n.roomsHideList,
                    list: RoomListPane(
                      selectedRid: widget.selectedRid,
                      me: me,
                      avatars: _avatars,
                      onOpen: _open,
                      search: drawer ? search : null,
                    ),
                    content: widget.child,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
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
