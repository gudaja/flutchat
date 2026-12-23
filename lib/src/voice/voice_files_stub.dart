import 'dart:typed_data';

/// Platforma bez plików i bez `blob:`: nagrywanie niedostępne.
Future<String> createVoiceTarget(String extension) async =>
    throw UnsupportedError('nagrywanie niedostępne na tej platformie');

Future<Uint8List?> takeRecording(String? path) async => null;

Future<void> discardRecording(String? path) async {}

Future<int?> recordingSize(String? path) async => null;

Future<int> sweepVoiceTemp({Duration olderThan = Duration.zero}) async => 0;
