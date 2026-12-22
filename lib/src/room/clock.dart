import 'dart:async';

/// Zegar i liczniki czasu ekranu rozmowy. Testy podają atrapę, którą przesuwają ręcznie.
abstract interface class RoomClock {
  DateTime now();

  Timer timer(Duration duration, void Function() callback);
}

class SystemRoomClock implements RoomClock {
  const SystemRoomClock();

  @override
  DateTime now() => DateTime.now();

  @override
  Timer timer(Duration duration, void Function() callback) =>
      Timer(duration, callback);
}

/// Zamienia chwilę na czas ścienny w strefie, w której liczymy dni. Wynik ma pola `year`,
/// `month` i `day` w tej strefie (sama strefa obiektu nie ma znaczenia).
typedef LocalTime = DateTime Function(DateTime instant);

/// Strefa urządzenia.
DateTime deviceLocalTime(DateTime instant) => instant.toLocal();
