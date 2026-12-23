import 'dart:io';
import 'dart:typed_data';

/// Przedrostek katalogów tymczasowych nagrań (w katalogu tymczasowym systemu; na Androidzie
/// i iOS to katalog tymczasowy aplikacji).
const voiceTempPrefix = 'flutchat-voice-';

/// Plik blokady w katalogu nagrania: trzyma go proces, który nagrywa, więc sprzątanie
/// w drugiej kopii aplikacji katalogu nie ruszy.
const _lockName = '.lock';

/// Katalogi nagrań tego procesu z otwartą blokadą (blokada pliku nie chroni przed
/// własnym procesem, więc sprzątanie sprawdza też ten zbiór).
final _held = <String, RandomAccessFile>{};

/// Nowy plik nagrania we własnym katalogu tymczasowym; usuwany razem z katalogiem.
Future<String> createVoiceTarget(String extension) async {
  final dir = await Directory.systemTemp.createTemp(voiceTempPrefix);
  _held[dir.path] = await File('${dir.path}${Platform.pathSeparator}$_lockName')
      .open(mode: FileMode.write);
  try {
    await _held[dir.path]!.lock();
  } on FileSystemException {
    // System bez blokad plików: zostaje zbiór [_held] i wiek katalogu.
  }
  return '${dir.path}${Platform.pathSeparator}voice.$extension';
}

Future<void> _release(String dir) async {
  final lock = _held.remove(dir);
  try {
    await lock?.close();
  } on FileSystemException {
    // Zamknięcie zwalnia blokadę także przy błędzie.
  }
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
  await _release(dir.path);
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

/// Usuwa katalogi nagrań pozostałe po awarii albo zamknięciu w trakcie nagrywania. Pomija
/// nagranie trwające w tym procesie, katalog z blokadą innej kopii aplikacji i katalog
/// zmieniony w ciągu [olderThan] (blokada powstaje chwilę po katalogu). Zwraca, ile
/// usunięto. Wołane przy starcie aplikacji i po wylogowaniu.
Future<int> sweepVoiceTemp({
  Duration olderThan = const Duration(minutes: 5),
}) async {
  var removed = 0;
  final now = DateTime.now();
  try {
    await for (final entity in Directory.systemTemp.list()) {
      if (entity is! Directory) continue;
      final name = entity.uri.pathSegments.where((s) => s.isNotEmpty).last;
      if (!name.startsWith(voiceTempPrefix)) continue;
      if (_held.containsKey(entity.path)) continue;
      try {
        if (now.difference(_lastChange(entity)) < olderThan) continue;
        if (!await _unlocked(entity)) continue;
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

/// Najpóźniejsza zmiana katalogu i plików w nim (dopisywany plik nie zmienia czasu katalogu).
DateTime _lastChange(Directory dir) {
  var last = dir.statSync().modified;
  for (final entity in dir.listSync()) {
    final modified = entity.statSync().modified;
    if (modified.isAfter(last)) last = modified;
  }
  return last;
}

/// Blokady katalogu nikt nie trzyma (albo katalog jej nie ma).
Future<bool> _unlocked(Directory dir) async {
  final file = File('${dir.path}${Platform.pathSeparator}$_lockName');
  if (!file.existsSync()) return true;
  final RandomAccessFile handle;
  try {
    handle = await file.open(mode: FileMode.append);
  } on FileSystemException {
    return false;
  }
  try {
    await handle.lock();
    return true;
  } on FileSystemException {
    return false;
  } finally {
    await handle.close();
  }
}
