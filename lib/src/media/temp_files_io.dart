import 'dart:io';

import 'package:flutchat/src/media/file_media_source.dart';
import 'package:flutchat/src/media/media_cache_io.dart' show appStoragePaths;
import 'package:flutchat/src/media/media_source.dart';

/// Początek nazwy katalogu z plikiem z aparatu albo galerii (w katalogu tymczasowym systemu;
/// na Androidzie i iOS to katalog podręczny aplikacji, niedostępny dla innych aplikacji).
const captureTempPrefix = 'flutchat-capture-';

/// Katalog plików do otwarcia w innej aplikacji. Na Androidzie tylko z niego dostawca plików
/// daje adresy `content://` (`res/xml/flutchat_open_paths.xml`), więc nazwa jest stała.
const openDirName = 'flutchat-open';

/// Przenosi plik z aparatu albo galerii (katalog podręczny `image_picker`) do własnego
/// katalogu tymczasowego pod nazwą [name] i zwraca go jako plik do wysłania. Własny katalog
/// to pewność, że [discardCapturedFile] usunie tylko nasz plik, i nazwa bez kolizji.
Future<MediaSource> adoptCapturedFile(
  String path, {
  required String name,
  String? mimeType,
  Directory? root,
}) async {
  final dir = await (root ?? Directory.systemTemp).createTemp(
    captureTempPrefix,
  );
  final target = '${dir.path}${Platform.pathSeparator}$name';
  final source = File(path);
  try {
    await source.rename(target);
  } on FileSystemException {
    // Inny system plików: kopia, potem usunięcie oryginału.
    await source.copy(target);
    try {
      await source.delete();
    } on FileSystemException {
      // Oryginał w katalogu podręcznym usunie system albo kolejne zdjęcie.
    }
  }
  return fileMediaSource(target, mimeType: mimeType);
}

String _lastSegment(String path) =>
    path.split(RegExp(r'[/\\]')).where((s) => s.isNotEmpty).lastOrNull ?? '';

/// Czy [path] to plik z [adoptCapturedFile] (leży we własnym katalogu z przedrostkiem).
bool isCapturedFile(String? path) {
  if (path == null || path.isEmpty) return false;
  return _lastSegment(File(path).parent.path).startsWith(captureTempPrefix);
}

/// Usuwa plik z aparatu albo galerii razem z jego katalogiem: po wysłaniu, po rezygnacji
/// w oknie wysyłki i po usunięciu wysyłki z listy. Innych plików nie rusza.
Future<void> discardCapturedFile(String? path) async {
  if (!isCapturedFile(path)) return;
  final dir = File(path!).parent;
  try {
    if (dir.existsSync()) await dir.delete(recursive: true);
  } on FileSystemException {
    // Plik jeszcze otwarty (Windows) albo już usunięty; sprząta następny start.
  }
}

/// Przy starcie: usuwa pliki z aparatu starsze niż [olderThan]. Młodsze mogą jeszcze czekać
/// w kolejce wysyłek (wysyłka z dysku wraca po restarcie). Zwraca liczbę usuniętych.
Future<int> sweepCapturedFiles({
  Directory? root,
  Duration olderThan = const Duration(days: 7),
  DateTime? now,
}) async {
  final current = now ?? DateTime.now();
  var removed = 0;
  try {
    await for (final entity in (root ?? Directory.systemTemp).list()) {
      if (entity is! Directory) continue;
      if (!_lastSegment(entity.path).startsWith(captureTempPrefix)) continue;
      try {
        if (current.difference(entity.statSync().modified) < olderThan) {
          continue;
        }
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

Directory _openRoot(Directory? root) => Directory(
  root == null
      ? openFilesRoot()
      : '${root.path}${Platform.pathSeparator}$openDirName',
);

/// Katalog plików do otwarcia. Na Androidzie `Directory.systemTemp` to `code_cache`, a dostawca
/// plików daje adresy tylko z `cache` aplikacji (`cache-path` w `flutchat_open_paths.xml`),
/// więc tam idzie `cache`; gdzie indziej katalog tymczasowy.
String openFilesRoot({String? os, String? systemTemp}) {
  final system = os ?? Platform.operatingSystem;
  final temp = systemTemp ?? Directory.systemTemp.path;
  final base = system == 'android'
      ? File(appStoragePaths(os: system, systemTemp: temp).cache)
            .parent
            .parent
            .path
      : temp;
  return '$base${Platform.pathSeparator}$openDirName';
}

/// Katalogi plików do otwarcia utworzone przez ten proces.
final _opened = <String>{};

/// Ścieżka nowego pliku [name] do otwarcia w innej aplikacji, we własnym katalogu
/// z numerem procesu. [name] musi już być bezpieczną nazwą (`safeFileName`).
Future<String> createOpenTarget(String name, {Directory? root}) async {
  if (name.isEmpty ||
      name.contains('/') ||
      name.contains(r'\') ||
      name == '..') {
    throw ArgumentError.value(name, 'name', 'zła nazwa pliku');
  }
  final base = _openRoot(root);
  await base.create(recursive: true);
  final dir = await base.createTemp('$pid-');
  _opened.add(dir.path);
  return '${dir.path}${Platform.pathSeparator}$name';
}

/// Przy wylogowaniu: usuwa pliki do otwarcia z tego uruchomienia (także odszyfrowane).
Future<int> deleteOpenedFiles() async {
  var removed = 0;
  for (final path in [..._opened]) {
    try {
      final dir = Directory(path);
      if (dir.existsSync()) await dir.delete(recursive: true);
      _opened.remove(path);
      removed++;
    } on FileSystemException {
      continue;
    }
  }
  return removed;
}

/// Przy starcie: usuwa pliki do otwarcia z wcześniejszych uruchomień. Katalog innego
/// działającego procesu (druga kopia aplikacji na Linuksie) zostaje.
Future<int> sweepOpenedFiles({
  Directory? root,
  bool Function(int pid)? isRunning,
}) async {
  final running = isRunning ?? _running;
  var removed = 0;
  final base = _openRoot(root);
  if (!base.existsSync()) return 0;
  try {
    await for (final entity in base.list()) {
      final name = _lastSegment(entity.path);
      final owner = int.tryParse(name.split('-').first);
      if (owner == pid || (owner != null && running(owner))) continue;
      try {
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

/// Bez `/proc` (Android ma, iOS i reszta nie) nie wiadomo, czy proces działa: na telefonie
/// działa tylko jedna kopia aplikacji, więc obcy numer to stary katalog.
bool _running(int pid) =>
    Directory('/proc/self').existsSync() &&
    Directory('/proc/$pid').existsSync();
