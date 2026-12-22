import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/app/layout.dart';
import 'package:flutchat/src/app/routes.dart';
import 'package:flutchat/src/rooms/room_list_cubit.dart';
import 'package:flutchat/src/session/account.dart';
import 'package:flutchat/src/session/session_cubit.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

/// Pokój. Na razie tylko nagłówek; widok rozmowy powstaje w kolejnym zadaniu.
class RoomPage extends StatefulWidget {
  const RoomPage({required this.rid, super.key});

  final String rid;

  @override
  State<RoomPage> createState() => _RoomPageState();
}

class _RoomPageState extends State<RoomPage> {
  Stream<RoomEntry?>? _room;
  Account? _account;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final account = context.read<SessionCubit>().state.account;
    if (!identical(account, _account)) {
      _account = account;
      _room = account?.data.rooms.watchRoom(widget.rid);
    }
  }

  void _back() => context.go(Routes.rooms);

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final wide = isWideLayout(context);
    final useRealName = context.select<RoomListCubit, bool>(
      (cubit) => cubit.state.useRealName,
    );
    return StreamBuilder<RoomEntry?>(
      stream: _room,
      builder: (context, snapshot) {
        final entry = snapshot.data;
        final loading = snapshot.connectionState == ConnectionState.waiting;
        final page = Scaffold(
          appBar: AppBar(
            automaticallyImplyLeading: false,
            leading: wide ? null : BackButton(onPressed: _back),
            title: Text(entry?.title(useRealName: useRealName) ?? ''),
          ),
          body: Center(
            child: loading
                ? const CircularProgressIndicator()
                : Text(
                    entry == null ? l10n.roomNotFound : l10n.roomComingSoon,
                    textAlign: TextAlign.center,
                  ),
          ),
        );
        if (wide) return page;
        // Na wąskim oknie pokój zastępuje listę: systemowe „wstecz” i Esc wracają do niej.
        return PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) _back();
          },
          child: CallbackShortcuts(
            bindings: {const SingleActivator(LogicalKeyboardKey.escape): _back},
            child: Focus(autofocus: true, child: page),
          ),
        );
      },
    );
  }
}
