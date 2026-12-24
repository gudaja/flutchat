import 'dart:async';
import 'dart:typed_data';

import 'package:flutchat/src/media/location/location_strip.dart';
import 'package:flutchat/src/media/location_scrubber.dart';
import 'package:flutchat/src/media/media_source.dart';

LocationScrubber defaultLocationScrubber() => MemoryLocationScrubber();

/// Przeglądarka: plik i tak jest w pamięci ([BytesMediaSource]), a wątków Darta tu nie ma,
/// więc usuwanie idzie na miejscu. Zmienia się tylko kilka bloków metadanych, ale ślady
/// położenia trzeba sprawdzić w całym pliku: to idzie kawałkami, z oddawaniem pętli zdarzeń,
/// żeby okno nie stało przy dużym filmie.
final class MemoryLocationScrubber implements LocationScrubber {
  @override
  Future<LocationScrubResult> scrub(MediaSource source) async {
    final builder = BytesBuilder(copy: false);
    await for (final chunk in source.openRead()) {
      builder.add(chunk);
    }
    final result = await stripLocationInMemoryAsync(
      builder.takeBytes(),
      name: source.name,
      mimeType: source.mimeType,
    );
    return switch (result.status) {
      LocationStripStatus.unchanged => const LocationKept(),
      LocationStripStatus.failed => LocationNotRemoved(result.reason ?? ''),
      LocationStripStatus.cleaned => LocationRemoved(
        BytesMediaSource(source.name, result.bytes!, mimeType: source.mimeType),
        result.found,
      ),
    };
  }
}
