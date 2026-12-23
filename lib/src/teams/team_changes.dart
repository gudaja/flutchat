import 'dart:async';

import 'package:flutchat/src/room/room_cubit.dart';
import 'package:flutchat/src/room/timeline.dart';
import 'package:rc_core/rc_core.dart';

/// Wiadomości systemowe głównego pokoju zespołu, po których lista kanałów jest inna.
const teamChannelSystemTypes = {
  'user-added-room-to-team',
  'user-removed-room-from-team',
  'user-deleted-room-from-team',
};

/// Sygnał „kanały zespołu [teamId] mogły się zmienić”, z dwóch źródeł:
///
/// - nowa wiadomość systemowa o kanale zespołu w głównym pokoju ([room], który go
///   pokazuje); serwer wysyła ją dla kanałów publicznych;
/// - zmiana `teamId` pokoju z mojej listy ([rooms]): serwer ogłasza `rooms-changed` przy
///   dodaniu i wyjęciu kanału, ale tylko jego członkom.
///
/// Stan z chwili subskrypcji nie jest zmianą. Przełącznika autoJoin innej osoby serwer nie
/// ogłasza wcale (`teams.updateRoom` nie wysyła zdarzenia pokoju).
Stream<void> teamChannelChanges({
  required String teamId,
  RoomCubit? room,
  RoomRepository? rooms,
}) {
  late final StreamController<void> controller;
  final subscriptions = <StreamSubscription<Object?>>[];
  controller = StreamController<void>(
    onListen: () {
      Set<String>? seenMessages;
      if (room != null) {
        Set<String> ids(RoomState state) => {
          for (final item in state.items)
            if (item case SystemMessageItem(:final message)
                when teamChannelSystemTypes.contains(message.systemType))
              message.id,
        };
        seenMessages = ids(room.state);
        subscriptions.add(
          room.stream.listen((state) {
            final now = ids(state);
            if (now.difference(seenMessages!).isNotEmpty) controller.add(null);
            seenMessages = seenMessages!.union(now);
          }),
        );
      }
      if (rooms != null) {
        Set<String>? members;
        subscriptions.add(
          rooms.watchRooms().listen((entries) {
            final now = {
              for (final entry in entries)
                if (entry.room case Room(teamMain: false, teamId: final id?)
                    when id == teamId)
                  entry.rid,
            };
            final before = members;
            members = now;
            if (before != null &&
                (before.length != now.length || !before.containsAll(now))) {
              controller.add(null);
            }
          }, onError: (Object _) {}),
        );
      }
    },
    onCancel: () async {
      for (final subscription in subscriptions) {
        await subscription.cancel();
      }
    },
  );
  return controller.stream;
}
