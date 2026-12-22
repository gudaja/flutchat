import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/app/layout.dart';
import 'package:flutchat/src/rooms/room_list_cubit.dart';
import 'package:flutchat/src/rooms/room_list_pane.dart';
import 'package:flutchat/src/session/account.dart';
import 'package:flutchat/src/session/session_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

/// Wspólna część `/pokoje` i `/pokoj/:rid`: lista pokoi żyje tu, więc filtr nie ginie przy
/// przejściu do pokoju. Na szerokim oknie lista jest obok [child], na wąskim tylko [child].
class RoomsShell extends StatelessWidget {
  const RoomsShell({required this.selectedRid, required this.child, super.key});

  final String? selectedRid;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final account = context.select<SessionCubit, Account?>(
      (cubit) => cubit.state.account,
    );
    // Bez konta przekierowanie zaraz zabierze z tego ekranu.
    if (account == null) return const Scaffold();
    return BlocProvider(
      key: ValueKey(account),
      create: (_) => RoomListCubit(account.data),
      child: isWideLayout(context)
          ? Row(
              children: [
                SizedBox(
                  width: roomListPaneWidth,
                  child: RoomListPane(selectedRid: selectedRid),
                ),
                const VerticalDivider(width: 1),
                Expanded(child: child),
              ],
            )
          : child,
    );
  }
}

/// `/pokoje`: na wąskim oknie lista, na szerokim zachęta do wyboru pokoju obok listy.
class RoomsHome extends StatelessWidget {
  const RoomsHome({super.key});

  @override
  Widget build(BuildContext context) => isWideLayout(context)
      ? Scaffold(body: Center(child: Text(context.l10n.roomSelect)))
      : const RoomListPane(selectedRid: null);
}
