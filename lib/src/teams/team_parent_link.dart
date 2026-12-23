import 'dart:async';

import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/app/routes.dart';
import 'package:flutchat/src/rooms/room_list_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

/// Zespół kanału [teamId] w nagłówku (`ParentTeam` w oryginale): nazwa zespołu, która
/// prowadzi do jego głównego pokoju.
///
/// Jak w oryginale widać go tylko, gdy zespół jest publiczny albo do niego należę
/// (mam subskrypcję głównego pokoju); przy błędzie `teams.info` (np. brak dostępu do
/// zespołu prywatnego) i w trakcie ładowania nie ma nic.
class TeamParentLink extends StatefulWidget {
  const TeamParentLink({required this.api, required this.teamId, super.key});

  final RcTeamsApi api;
  final String teamId;

  @override
  State<TeamParentLink> createState() => _TeamParentLinkState();
}

class _TeamParentLinkState extends State<TeamParentLink> {
  Team? _team;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void didUpdateWidget(TeamParentLink oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.teamId != widget.teamId) {
      _team = null;
      unawaited(_load());
    }
  }

  Future<void> _load() async {
    final teamId = widget.teamId;
    try {
      final team = await widget.api.teamInfo(teamId);
      if (mounted && widget.teamId == teamId) setState(() => _team = team);
    } on RcException {
      // Bez dostępu do zespołu nagłówek go nie pokazuje.
    }
  }

  @override
  Widget build(BuildContext context) {
    final team = _team;
    final member = context.select<RoomListCubit, bool>(
      (cubit) =>
          team != null &&
          cubit.state.rooms.any((room) => room.rid == team.roomId),
    );
    if (team == null || (team.private && !member)) {
      return const SizedBox.shrink();
    }
    return RcTag(
      label: team.name,
      semanticLabel: context.l10n.teamParentLink(team.name),
      onPressed: () => context.go(Routes.room(team.roomId)),
    );
  }
}
