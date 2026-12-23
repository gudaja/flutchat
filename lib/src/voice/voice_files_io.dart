import 'dart:io';
import 'dart:typed_data';

/// Przedrostek katalogów tymczasowych nagrań (w katalogu tymczasowym systemu; na Androidzie
/// i iOS to katalog tymczasowy aplikacji).
const voiceTempPrefix = 'flutchat-voice-';

/// Nowy plik nagrania we własnym katalogu tymczasowym; usuwany razem z katalogiem.
Future<String> createVoiceTarget(String extension) async {
  final dir = await Directory.systemTemp.createTemp(voiceTempPrefix);
  return '${dir.path}${Platform.pathSeparator}voice.$extension';
}

/// Treść nagrania; plik i jego katalog są usuwane zawsze, także przy błędzie odczytu.
Future<Uint8List?> takeRecording(String? path) async {
  if (path == null || path.isEmpty) return null;
  final file = File(path);
  try {
    if (!file.existsSync()) return null;
    return await file.readAsBytes();
  } finally {
    await discardRecording(path);
  }
}

/// Usuwa plik nagrania i jego katalog tymczasowy (tylko katalog z [voiceTempPrefix]).
Future<void> discardRecording(String? path) async {
  if (path == null || path.isEmpty) return;
  final file = File(path);
  final dir = file.parent;
  try {
    if (dir.uri.pathSegments
        .where((s) => s.isNotEmpty)
        .last
        .startsWith(voiceTempPrefix)) {
      if (dir.existsSync()) await dir.delete(recursive: true);
    } else if (file.existsSync()) {
      await file.delete();
    }
  } on FileSystemException {
    // Plik już usunięty albo zablokowany; sprzątanie przy starcie spróbuje ponownie.
  }
}

/// Rozmiar nagrania do tej pory; null, gdy pliku jeszcze nie ma.
Future<int?> recordingSize(String? path) async {
  if (path == null || path.isEmpty) return null;
  try {
    final file = File(path);
    return file.existsSync() ? await file.length() : null;
  } on FileSystemException {
    return null;
  }
}

/// Usuwa katalogi nagrań starsze niż [olderThan] (pozostałe po awarii aplikacji). Zwraca,
/// ile usunięto. Wywołać przy starcie aplikacji.
Future<int> sweepVoiceTemp({
  Duration olderThan = const Duration(hours: 1),
}) async {
  var removed = 0;
  final now = DateTime.now();
  try {
    await for (final entity in Directory.systemTemp.list()) {
      if (entity is! Directory) continue;
      final name = entity.uri.pathSegments.where((s) => s.isNotEmpty).last;
      if (!name.startsWith(voiceTempPrefix)) continue;
      try {
        final modified = entity.statSync().modified;
        if (now.difference(modified) < olderThan) continue;
        await entity.delete(recursive: true);
        removed++;
      } on FileSystemException {
        continue;
      }
    }
  } on FileSystemException {
    return removed;
  }
  return removed;
}
