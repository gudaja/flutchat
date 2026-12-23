import 'package:flutchat/src/settings/media_auto_download.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';

void main() {
  const always = MediaAutoDownloadSettings();
  const unmetered = MediaAutoDownloadSettings(
    mode: MediaAutoDownloadMode.unmetered,
  );
  const never = MediaAutoDownloadSettings(mode: MediaAutoDownloadMode.never);

  bool decide({
    MediaKind kind = MediaKind.image,
    MediaAutoDownloadSettings device = always,
    Map<String, Object?> preferences = const {},
    MediaNetwork network = MediaNetwork.unmetered,
    bool mobileLayout = false,
    int? size,
  }) => MediaAutoDownload.decide(
    kind: kind,
    device: device,
    preferences: UserPreferences(preferences),
    network: network,
    mobileLayout: mobileLayout,
    size: size,
  );

  test('domyślnie wszystko pobiera się samo', () {
    for (final network in MediaNetwork.values) {
      for (final kind in MediaKind.values) {
        expect(decide(kind: kind, network: network), isTrue);
      }
    }
  });

  test('ustawienie urządzenia według sieci', () {
    expect(decide(network: MediaNetwork.metered), isTrue);
    expect(decide(device: unmetered), isTrue);
    expect(decide(device: unmetered, network: MediaNetwork.metered), isFalse);
    for (final network in MediaNetwork.values) {
      expect(decide(device: never, network: network), isFalse);
      expect(
        decide(kind: MediaKind.video, device: never, network: network),
        isFalse,
      );
    }
  });

  test('nieznana sieć (przeglądarka) jak Wi‑Fi', () {
    expect(decide(device: unmetered, network: MediaNetwork.unknown), isTrue);
  });

  test('autoImageLoad z konta wyłącza tylko obrazy', () {
    const off = {PreferenceKeys.autoImageLoad: false};
    for (final network in MediaNetwork.values) {
      expect(decide(preferences: off, network: network), isFalse);
      expect(
        decide(kind: MediaKind.video, preferences: off, network: network),
        isTrue,
      );
    }
  });

  test('saveMobileBandwidth jak w web: nieznana sieć i układ mobilny', () {
    expect(
      decide(network: MediaNetwork.unknown, mobileLayout: true),
      isFalse,
      reason: 'preferencja domyślnie włączona',
    );
    expect(
      decide(
        network: MediaNetwork.unknown,
        mobileLayout: true,
        preferences: const {PreferenceKeys.saveMobileBandwidth: false},
      ),
      isTrue,
    );
    expect(decide(network: MediaNetwork.unknown), isTrue);
    // Znana sieć: decyduje ustawienie urządzenia, nie układ okna.
    expect(decide(network: MediaNetwork.metered, mobileLayout: true), isTrue);
    expect(decide(mobileLayout: true), isTrue);
  });

  test('limit rozmiaru; nieznany rozmiar nie blokuje', () {
    const limited = MediaAutoDownloadSettings(maxBytes: 1024);
    expect(decide(device: limited, size: 1024), isTrue);
    expect(decide(device: limited, size: 1025), isFalse);
    expect(decide(device: limited, kind: MediaKind.video, size: 2048), isFalse);
    expect(decide(device: limited), isTrue);
    expect(decide(size: 1 << 40), isTrue);
  });

  test('limity do wyboru: bez limitu i rosnąco', () {
    expect(mediaAutoDownloadLimits.first, isNull);
    final values = mediaAutoDownloadLimits.skip(1).cast<int>().toList();
    expect(values, [...values]..sort());
    expect(values.toSet().length, values.length);
  });
}
