import 'package:rc_core/rc_core.dart';

/// Wynik sprawdzenia nazwy pokoju bez serwera.
enum RoomNameProblem {
  /// Pusta (po przycięciu).
  empty,

  /// Niezgodna z `UTF8_Channel_Names_Validation` (np. spacje, polskie znaki).
  invalid,
}

/// Domyślny wzorzec nazw serwera.
const defaultRoomNamePattern = '[0-9a-zA-Z-_.]+';

/// Sprawdza nazwę jak serwer (`getValidRoomName`): przy
/// `UI_Allow_room_names_with_special_chars` każda niepusta nazwa jest dobra, inaczej cała
/// nazwa musi pasować do `UTF8_Channel_Names_Validation` (zły wzorzec: domyślny). Zwraca
/// null, gdy nazwa jest dobra. Zajętość sprawdza dopiero serwer (`rooms.nameExists`).
RoomNameProblem? checkRoomName(String name, ServerSettings settings) {
  final trimmed = name.trim();
  if (trimmed.isEmpty) return RoomNameProblem.empty;
  if (settings.flag('UI_Allow_room_names_with_special_chars')) return null;
  return roomNamePattern(settings).hasMatch(trimmed)
      ? null
      : RoomNameProblem.invalid;
}

/// Wzorzec całej nazwy z ustawień serwera, złożony jak na serwerze: `^wzorzec$`.
RegExp roomNamePattern(ServerSettings settings) {
  final source = settings.text(
    'UTF8_Channel_Names_Validation',
    orElse: defaultRoomNamePattern,
  );
  try {
    return RegExp('^$source\$');
  } on FormatException {
    return RegExp('^$defaultRoomNamePattern\$');
  }
}
