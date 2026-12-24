/// Usuwanie położenia (GPS, miasto, kraj) ze zdjęć i filmów przed wysłaniem.
library;

import 'package:flutchat/src/media/location/location_plan.dart'
    show LocationKind;
import 'package:flutchat/src/media/media_source.dart';

export 'package:flutchat/src/media/location/location_plan.dart'
    show LocationKind;
export 'package:flutchat/src/media/location_scrubber_stub.dart'
    if (dart.library.io) 'package:flutchat/src/media/location_scrubber_io.dart'
    show defaultLocationScrubber;

/// Wynik przygotowania pliku do wysłania.
sealed class LocationScrubResult {
  const LocationScrubResult();
}

/// Plik bez położenia (albo nie zdjęcie i nie film): idzie oryginał, bajt w bajt.
final class LocationKept extends LocationScrubResult {
  const LocationKept();
}

/// Położenie usunięte: wysyłamy [source], kopię oryginału.
final class LocationRemoved extends LocationScrubResult {
  const LocationRemoved(this.source, this.kinds, {this.copyPath});

  final MediaSource source;
  final Set<LocationKind> kinds;

  /// Kopia na dysku do usunięcia po wysłaniu, anulowaniu albo wylogowaniu; null dla kopii
  /// w pamięci.
  final String? copyPath;
}

/// Położenie wykryto, ale nie dało się go usunąć (uszkodzona albo nieznana budowa pliku).
/// Plik nie idzie bez świadomej zgody użytkownika.
final class LocationNotRemoved extends LocationScrubResult {
  const LocationNotRemoved(this.reason);

  /// Powód do dziennika (bez treści pliku).
  final String reason;
}

/// Przygotowuje plik do wysłania bez położenia. Oryginału nigdy nie zmienia.
abstract interface class LocationScrubber {
  Future<LocationScrubResult> scrub(MediaSource source);
}
