import 'package:flutter/foundation.dart';
import 'package:rc_core/rc_core.dart';

/// Kiedy pobierać multimedia z wiadomości bez dotknięcia (MED-11). Ustawienie urządzenia,
/// jak `MediaAutoDownloadView` aplikacji mobilnej Rocket.Chat (tam osobno dla obrazów, wideo
/// i dźwięku; tu jedno dla wszystkich).
enum MediaAutoDownloadMode {
  /// Zawsze, także przez sieć komórkową.
  always,

  /// Tylko przez Wi‑Fi albo kabel.
  unmetered,

  /// Nigdy: obraz i film czekają na dotknięcie.
  never,
}

/// Rodzaj sieci, przez którą szłoby pobranie.
enum MediaNetwork {
  /// Wi‑Fi albo kabel (także komputer bez informacji o sieci).
  unmetered,

  /// Sieć komórkowa.
  metered,

  /// Nieznana, jak w przeglądarce: jak Wi‑Fi, ale z zasadą oszczędzania danych klienta web.
  unknown,
}

/// Rodzaj pobieranego pliku.
enum MediaKind {
  /// Obraz w wiadomości (miniatura albo mały oryginał).
  image,

  /// Pierwsza klatka filmu.
  video,
}

const _megabyte = 1024 * 1024;

/// Limity rozmiaru pliku do wyboru, w bajtach; null: bez limitu.
const mediaAutoDownloadLimits = <int?>[
  null,
  _megabyte,
  5 * _megabyte,
  20 * _megabyte,
  100 * _megabyte,
];

/// Ustawienie urządzenia: kiedy pobierać i do jakiego rozmiaru pliku.
@immutable
final class MediaAutoDownloadSettings {
  const MediaAutoDownloadSettings({
    this.mode = MediaAutoDownloadMode.always,
    this.maxBytes,
  });

  final MediaAutoDownloadMode mode;

  /// Największy plik pobierany bez dotknięcia; null: bez limitu.
  final int? maxBytes;

  MediaAutoDownloadSettings copyWith({
    MediaAutoDownloadMode? mode,
    int? Function()? maxBytes,
  }) => MediaAutoDownloadSettings(
    mode: mode ?? this.mode,
    maxBytes: maxBytes == null ? this.maxBytes : maxBytes(),
  );

  @override
  bool operator ==(Object other) =>
      other is MediaAutoDownloadSettings &&
      other.mode == mode &&
      other.maxBytes == maxBytes;

  @override
  int get hashCode => Object.hash(mode, maxBytes);

  @override
  String toString() => 'MediaAutoDownloadSettings(${mode.name}, $maxBytes)';
}

/// Jedyne miejsce decyzji, czy plik z wiadomości pobrać bez dotknięcia. Awatary i emoji
/// nie podlegają tej decyzji.
abstract final class MediaAutoDownload {
  /// Kolejno: „nigdy” na urządzeniu; preferencja konta `autoImageLoad` (tylko obrazy, jak
  /// w oryginale); plik większy od limitu (nieznany rozmiar nie blokuje); na końcu sieć:
  /// komórkowa tylko przy „zawsze”, a nieznana (przeglądarka) jak Wi‑Fi, chyba że
  /// `saveMobileBandwidth` w układzie mobilnym (zasada klienta web).
  static bool decide({
    required MediaKind kind,
    required MediaAutoDownloadSettings device,
    required UserPreferences preferences,
    required MediaNetwork network,
    required bool mobileLayout,
    int? size,
  }) {
    if (device.mode == MediaAutoDownloadMode.never) return false;
    if (kind == MediaKind.image && !preferences.autoImageLoad) return false;
    final limit = device.maxBytes;
    if (limit != null && size != null && size > limit) return false;
    return switch (network) {
      MediaNetwork.unmetered => true,
      MediaNetwork.metered => device.mode == MediaAutoDownloadMode.always,
      MediaNetwork.unknown =>
        !(preferences.saveMobileBandwidth && mobileLayout),
    };
  }
}
