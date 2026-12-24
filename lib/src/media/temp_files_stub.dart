import 'package:flutchat/src/media/media_source.dart';

/// Na web aparat i galeria dają treść w pamięci, a nie pliki na dysku.
Future<MediaSource> adoptCapturedFile(
  String path, {
  required String name,
  String? mimeType,
}) => throw UnsupportedError('Brak plików tymczasowych w przeglądarce');

bool isCapturedFile(String? path) => false;

Future<void> discardCapturedFile(String? path) async {}

Future<int> sweepCapturedFiles() async => 0;

/// Na web pliki otwiera przeglądarka.
Future<String> createOpenTarget(String name) =>
    throw UnsupportedError('Brak plików tymczasowych w przeglądarce');

Future<int> deleteOpenedFiles() async => 0;

Future<int> sweepOpenedFiles() async => 0;
