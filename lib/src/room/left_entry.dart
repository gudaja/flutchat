import 'dart:async';

import 'package:rc_core/rc_core.dart';

/// Pokój z listy konta albo, bez subskrypcji, historia opuszczonego pokoju (ARC-09): wtedy
/// z chwilą opuszczenia, a `fromFile`, gdy historia pochodzi z pliku, w którym pokój był
/// dołączony (wtedy `leftAt` to chwila zapisu pliku).
typedef RoomOrLeft = ({RoomEntry? entry, DateTime? leftAt, bool fromFile});

/// Pozycja pokoju [rid] do ekranu rozmowy i wątku. Pokój bez subskrypcji czeka na listę
/// opuszczonych pokoi: inaczej na chwilę wyglądałby na obcy (podgląd pyta serwer).
Stream<RoomOrLeft> watchRoomOrLeft(
  RoomRepository rooms,
  String rid,
  Stream<List<LeftRoom>>? leftRooms,
) {
  if (leftRooms == null) {
    return rooms
        .watchRoom(rid)
        .map((entry) => (entry: entry, leftAt: null, fromFile: false));
  }
  final subscriptions = <StreamSubscription<Object?>>[];
  late final StreamController<RoomOrLeft> controller;
  RoomEntry? entry;
  LeftRoom? left;
  var entryLoaded = false;
  var leftLoaded = false;
  void update() {
    if (!entryLoaded) return;
    if (entry case final entry?) {
      controller.add((entry: entry, leftAt: null, fromFile: false));
    } else if (leftLoaded) {
      controller.add((
        entry: left?.entry,
        leftAt: left?.leftAt,
        fromFile: left?.fromFile ?? false,
      ));
    }
  }

  void onLeft(List<LeftRoom> rooms) {
    left = rooms.where((room) => room.rid == rid).firstOrNull;
    leftLoaded = true;
    update();
  }

  controller = StreamController<RoomOrLeft>(
    onListen: () => subscriptions.addAll([
      rooms.watchRoom(rid).listen((value) {
        entry = value;
        entryLoaded = true;
        update();
      }, onError: controller.addError),
      // Bez listy opuszczonych pokój jest po prostu obcy.
      leftRooms.listen(onLeft, onError: (Object _) => onLeft(const [])),
    ]),
    onCancel: () => Future.wait([for (final s in subscriptions) s.cancel()]),
  );
  return controller.stream.distinct();
}
