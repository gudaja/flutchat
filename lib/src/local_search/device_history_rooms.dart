import 'dart:async';

import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/local_search/device_history_cubit.dart';
import 'package:flutchat/src/preferences/preference_fields.dart';
import 'package:flutchat/src/rooms/room_list_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

/// Lista pokoi konta z przełącznikiem pobierania historii (ARC-07) i szukaniem. Wyłączenie
/// zatrzymuje pobieranie pokoju; pobrane wiadomości zostają.
class DeviceHistoryRooms extends StatefulWidget {
  const DeviceHistoryRooms({super.key});

  /// Wiersze pokazywane naraz; „Pokaż więcej” dokłada tyle samo.
  static const page = 50;

  @override
  State<DeviceHistoryRooms> createState() => _DeviceHistoryRoomsState();
}

class _DeviceHistoryRoomsState extends State<DeviceHistoryRooms> {
  var _query = '';
  var _shown = DeviceHistoryRooms.page;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final cubit = context.read<DeviceHistoryCubit>();
    final state = context.watch<DeviceHistoryCubit>().state;
    final useRealName = context.select<RoomListCubit, bool>(
      (list) => list.state.useRealName,
    );
    // Przed listą pokoi z serwera pusta lista nie znaczy, że konto nie ma pokoi.
    final listed = context.select<RoomListCubit, bool>(
      (list) => list.state.status == RoomListStatus.ready,
    );
    final query = _query.trim().toLowerCase();
    final rooms = [
      for (final entry in state.rooms)
        (entry: entry, title: entry.title(useRealName: useRealName)),
    ]..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
    final matching = [
      for (final room in rooms)
        if (query.isEmpty || room.title.toLowerCase().contains(query)) room,
    ];
    String status(String rid) {
      if (state.excluded.contains(rid)) return l10n.deviceHistoryRoomExcluded;
      return switch (state.progress.rooms[rid]?.phase) {
        ArchiveDownloadPhase.done => l10n.deviceHistoryRoomDone,
        _ => l10n.deviceHistoryRoomPending,
      };
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l10n.deviceHistoryRoomsBody,
          style: t.p2.copyWith(color: c.fontDefault),
        ),
        SizedBox(height: m.spacing(16)),
        RcSearchField(
          label: l10n.deviceHistoryRoomsSearch,
          placeholder: l10n.deviceHistoryRoomsSearch,
          clearLabel: l10n.localSearchClear,
          onChanged: (value) => setState(() {
            _query = value;
            _shown = DeviceHistoryRooms.page;
          }),
        ),
        SizedBox(height: m.spacing(8)),
        if (matching.isEmpty && (listed || rooms.isNotEmpty))
          Padding(
            padding: EdgeInsetsDirectional.symmetric(vertical: m.spacing(8)),
            child: Semantics(
              container: true,
              liveRegion: true,
              child: Text(
                rooms.isEmpty
                    ? l10n.deviceHistoryRoomsNone
                    : l10n.deviceHistoryRoomsEmpty,
                style: t.p2.copyWith(color: c.fontHint),
              ),
            ),
          ),
        for (final room in matching.take(_shown))
          Padding(
            padding: EdgeInsetsDirectional.symmetric(vertical: m.spacing(8)),
            child: PreferenceToggle(
              key: ValueKey(room.entry.rid),
              label: room.title,
              description: status(room.entry.rid),
              value: !state.excluded.contains(room.entry.rid),
              onChanged: (keep) => unawaited(
                cubit.setRoomExcluded(room.entry.rid, excluded: !keep),
              ),
            ),
          ),
        if (matching.length > _shown)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: RcButton(
              variant: RcButtonVariant.secondary,
              size: RcButtonSize.medium,
              onPressed: () =>
                  setState(() => _shown += DeviceHistoryRooms.page),
              child: Text(l10n.deviceHistoryRoomsMore),
            ),
          ),
      ],
    );
  }
}
