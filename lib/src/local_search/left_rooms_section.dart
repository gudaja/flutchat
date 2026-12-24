import 'dart:async';

import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/app/routes.dart';
import 'package:flutchat/src/room/clock.dart';
import 'package:flutchat/src/room/left_room.dart';
import 'package:flutchat/src/rooms/room_list_cubit.dart';
import 'package:flutchat/src/rooms/room_list_pane.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

/// Opuszczone pokoje z historią na urządzeniu (ARC-09), od ostatnio opuszczonego. Bez
/// archiwum konta lista jest pusta.
class LeftRoomsCubit extends Cubit<List<LeftRoom>> {
  LeftRoomsCubit(this._archive) : super(const []) {
    _changes = _archive?.watchLeftRooms().listen(emit, onError: (Object _) {});
  }

  final MessageArchive? _archive;
  StreamSubscription<List<LeftRoom>>? _changes;

  /// Usuwa historię pokoju z urządzenia; fałsz, gdy się nie udało.
  Future<bool> delete(String rid) async {
    try {
      await _archive?.deleteLeftRoom(rid);
      return true;
    } on RcException catch (error) {
      debugPrint('Usunięcie historii pokoju: ${error.runtimeType}');
      return false;
    }
  }

  @override
  Future<void> close() async {
    await _changes?.cancel();
    return super.close();
  }
}

/// „Opuszczone pokoje” na stronie historii: nazwa, chwila opuszczenia i liczba wiadomości,
/// „Otwórz” (rozmowa tylko do czytania) i „Usuń historię”. Bez opuszczonych pokoi nic.
class LeftRoomsSection extends StatelessWidget {
  const LeftRoomsSection({this.toLocal = deviceLocalTime, super.key});

  final LocalTime toLocal;

  @override
  Widget build(BuildContext context) {
    final rooms = context.watch<LeftRoomsCubit>().state;
    if (rooms.isEmpty) return const SizedBox.shrink();
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            l10n.deviceHistoryLeft,
            style: t.h4.copyWith(color: c.fontTitlesLabels),
          ),
        ),
        SizedBox(height: m.spacing(8)),
        Text(
          l10n.deviceHistoryLeftBody,
          style: t.p2.copyWith(color: c.fontDefault),
        ),
        for (final room in rooms) _LeftRoomRow(room: room, toLocal: toLocal),
      ],
    );
  }
}

class _LeftRoomRow extends StatelessWidget {
  const _LeftRoomRow({required this.room, required this.toLocal});

  final LeftRoom room;
  final LocalTime toLocal;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final useRealName = context.select<RoomListCubit, bool>(
      (cubit) => cubit.state.settings.useRealName,
    );
    final name = room.entry.title(useRealName: useRealName);
    final details =
        (room.fromFile
        ? l10n.deviceHistoryLeftRoomFromFile
        : l10n.deviceHistoryLeftRoom)(
          leftRoomDate(l10n, toLocal(room.leftAt)),
          NumberFormat.decimalPattern(l10n.localeName).format(room.messages),
        );
    return Padding(
      padding: EdgeInsets.only(top: m.spacing(16)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: m.spacing(12),
        children: [
          Icon(
            roomTypeIcon(room.entry),
            size: m.iconSize,
            color: c.fontSecondaryInfo,
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name, style: t.p2m.copyWith(color: c.fontDefault)),
                Text(details, style: t.c1.copyWith(color: c.fontHint)),
                SizedBox(height: m.spacing(8)),
                Wrap(
                  spacing: m.spacing(8),
                  runSpacing: m.spacing(8),
                  children: [
                    RcButton(
                      variant: RcButtonVariant.secondary,
                      size: RcButtonSize.small,
                      onPressed: () => context.go(Routes.room(room.rid)),
                      child: Text(l10n.leftRoomOpen),
                    ),
                    RcButton(
                      variant: RcButtonVariant.secondaryDanger,
                      size: RcButtonSize.small,
                      onPressed: () => unawaited(_delete(context, name)),
                      child: Text(l10n.leftRoomDelete),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _delete(BuildContext context, String name) async {
    final cubit = context.read<LeftRoomsCubit>();
    if (await confirmDeleteLeftRoom(context, name)) {
      await cubit.delete(room.rid);
    }
  }
}
