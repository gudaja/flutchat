import 'dart:async';

import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/preferences/preference_fields.dart';
import 'package:flutchat/src/room/room_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

/// Wiersz panelu informacji o pokoju: czy zachowywać historię tego pokoju na urządzeniu
/// (ARC-07). Widoczny tylko przy włączonym zachowywaniu historii i poza zaproszeniami.
class DeviceHistoryRoomToggle extends StatefulWidget {
  const DeviceHistoryRoomToggle({
    required this.archive,
    required this.rid,
    super.key,
  });

  final MessageArchive? archive;
  final String rid;

  @override
  State<DeviceHistoryRoomToggle> createState() =>
      _DeviceHistoryRoomToggleState();
}

class _DeviceHistoryRoomToggleState extends State<DeviceHistoryRoomToggle> {
  StreamSubscription<bool>? _enabledChanges;
  StreamSubscription<Set<String>>? _excludedChanges;
  bool _enabled = false;
  bool? _excluded;

  @override
  void initState() {
    super.initState();
    final archive = widget.archive;
    if (archive == null) return;
    _enabledChanges = archive.watchEnabled().listen(
      (enabled) => setState(() => _enabled = enabled),
      onError: (Object _) {},
    );
    _excludedChanges = archive.watchExcluded().listen(
      (excluded) => setState(() => _excluded = excluded.contains(widget.rid)),
      onError: (Object _) {},
    );
  }

  @override
  void dispose() {
    unawaited(_enabledChanges?.cancel());
    unawaited(_excludedChanges?.cancel());
    super.dispose();
  }

  Future<void> _set({required bool keep}) async {
    try {
      await widget.archive?.setRoomExcluded(widget.rid, excluded: !keep);
    } on RcException catch (error) {
      // Przełącznik pokazuje stan z bazy, więc po błędzie wraca sam.
      debugPrint('Historia pokoju: ${error.runtimeType}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final invite = context.select<RoomCubit, bool>(
      (cubit) => cubit.state.entry?.subscription.isInvite ?? false,
    );
    final excluded = _excluded;
    if (!_enabled || excluded == null || invite) return const SizedBox.shrink();
    final l10n = context.l10n;
    return PreferenceToggle(
      label: l10n.roomInfoKeepHistory,
      description: l10n.roomInfoKeepHistoryBody,
      value: !excluded,
      onChanged: (keep) => unawaited(_set(keep: keep)),
    );
  }
}
