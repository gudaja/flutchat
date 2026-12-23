import 'dart:async';

import 'package:flutchat/src/room/clock.dart';
import 'package:rc_core/rc_core.dart';

/// Rejestr `triggerId` interakcji UiKit jednego konta (`ActionManager` klienta web).
///
/// Każda interakcja z aplikacją (akcja w bloku wiadomości, komenda aplikacji) dostaje nowy
/// `triggerId`, ważny przez [lifetime]. Odpowiedź aplikacji (z treści odpowiedzi REST albo ze
/// strumienia `<uid>/uiInteraction`) jest obsługiwana tylko raz i tylko dla znanego
/// `triggerId`; trafia wtedy do [interactions], skąd ekrany otwierają okna, banery i paski.
class UiKitTriggers {
  UiKitTriggers({
    Stream<RealtimeEvent>? events,
    this._clock = const SystemRoomClock(),
    this.lifetime = const Duration(seconds: 5),
    String Function()? newId,
  }) : _newId = newId ?? newRcId {
    _events = events?.listen((event) {
      if (event is UiKitInteractionReceived) handle(event.interaction);
    });
  }

  final RoomClock _clock;
  final String Function() _newId;

  /// Jak długo czekamy na odpowiedź (`TRIGGER_TIMEOUT` web: 5 s).
  final Duration lifetime;

  final _appIds = <String, String?>{};
  final _timers = <String, Timer>{};
  final _interactions = StreamController<UiKitServerInteraction>.broadcast();
  StreamSubscription<RealtimeEvent>? _events;

  /// Odpowiedzi aplikacji na nasze interakcje, każda co najwyżej raz.
  Stream<UiKitServerInteraction> get interactions => _interactions.stream;

  /// Nowy `triggerId` dla interakcji z aplikacją [appId] (null: komenda bez aplikacji).
  String create(String? appId) {
    final id = _newId();
    _appIds[id] = appId;
    _timers[id] = _clock.timer(lifetime, () => _forget(id));
    return id;
  }

  /// Czy [triggerId] czeka na odpowiedź.
  bool isPending(String triggerId) => _appIds.containsKey(triggerId);

  /// Odpowiedź aplikacji: przekazana do [interactions], gdy jej `triggerId` jest znany
  /// i należy do aplikacji. Prawda, gdy została przyjęta.
  bool handle(UiKitServerInteraction interaction) {
    if (!consume(interaction)) return false;
    if (!_interactions.isClosed) _interactions.add(interaction);
    return true;
  }

  /// Jak [handle], ale bez przekazania do [interactions]: odpowiedź obsługuje od razu
  /// wywołujący (okna aplikacji z treści odpowiedzi REST, przed sprzątaniem widoku).
  bool consume(UiKitServerInteraction interaction) {
    if (!_appIds.containsKey(interaction.triggerId)) return false;
    return _forget(interaction.triggerId) != null;
  }

  String? _forget(String id) {
    _timers.remove(id)?.cancel();
    return _appIds.remove(id);
  }

  Future<void> close() async {
    await _events?.cancel();
    for (final timer in _timers.values) {
      timer.cancel();
    }
    _timers.clear();
    _appIds.clear();
    await _interactions.close();
  }
}
