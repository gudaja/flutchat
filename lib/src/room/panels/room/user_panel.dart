import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/permissions/room_rules.dart';
import 'package:flutchat/src/room/panels/room_panel.dart';
import 'package:flutchat/src/room/room_cubit.dart';
import 'package:flutchat/src/room_info/user_card.dart';
import 'package:flutchat/src/rooms/room_list_peers.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

/// Treść panelu „Informacje o użytkowniku” (`/pokoj/<rid>/uzytkownik[/<login>]`): bez
/// loginu rozmówca rozmowy bezpośredniej, z loginem dowolny użytkownik (np. po
/// dotknięciu awatara, nazwy albo wzmianki).
Widget userPanel(BuildContext context, RoomPanelArgs args) {
  final rules = context.select<RoomCubit, RoomRules>(
    (cubit) => cubit.state.rules,
  );
  final entry = rules.entry;
  final peer = entry == null ? null : directPeerId(entry, rules.me.id);
  final username = args.param;
  final l10n = context.l10n;
  return RcContextualBar(
    title: l10n.roomPanelUser,
    icon: RcIcons.user,
    onClose: args.close,
    closeLabel: l10n.close,
    child: username == null && peer == null
        ? const SizedBox.shrink()
        : UserCard(
            key: ValueKey(username ?? peer),
            rid: args.rid,
            username: username,
            userId: username == null ? peer : null,
          ),
  );
}
