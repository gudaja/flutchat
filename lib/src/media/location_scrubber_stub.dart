import 'dart:async';
import 'dart:typed_data';

import 'package:flutchat/src/media/location/location_strip.dart';
import 'package:flutchat/src/media/location_scrubber.dart';
import 'package:flutchat/src/media/media_source.dart';

LocationScrubber defaultLocationScrubber() => MemoryLocationScrubber();

/// Przeglądarka: plik i tak jest w pamięci ([BytesMediaSource]), a wątków Darta tu nie ma,
/// więc usuwanie idzie na miejscu, po oddaniu kroku pętli zdarzeń (żeby okno wysyłki
/// zdążyło się zamknąć). Zmienia się tylko kilka bloków metadanych.
final class MemoryLocationScrubber implements LocationScrubber {
  @override
  Future<LocationScrubResult> scrub(MediaSource source) async {
    final builder = BytesBuilder(copy: false);
    await for (final chunk in source.openRead()) {
      builder.add(chunk);
    }
    await Future<void>.delayed(Duration.zero);
    final result = stripLocationInMemory(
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
