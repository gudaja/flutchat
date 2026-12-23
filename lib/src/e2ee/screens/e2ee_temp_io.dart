import 'dart:io';

/// Początek nazwy katalogu z odszyfrowanym plikiem; dalej numer procesu i `-`.
const e2eTempPrefix = 'flutchat-e2e-';

/// Katalogi utworzone przez ten proces i jeszcze nieusunięte.
final _created = <String>{};

/// Ścieżka pliku w nowym katalogu tymczasowym i jego usunięcie (poza web). Katalog nosi
/// numer procesu, żeby [sweepE2eTemp] po awarii wiedział, czyj jest.
Future<({String path, Future<void> Function() delete})> createTempFile(
  String name, {
  Directory? root,
}) async {
  final dir = await (root ?? Directory.systemTemp).createTemp(
    '$e2eTempPrefix$pid-',
  );
  _created.add(dir.path);
  return (
    path: '${dir.path}${Platform.pathSeparator}$name',
    delete: () => _delete(dir),
  );
}

Future<bool> _delete(Directory dir) async {
  try {
    await dir.delete(recursive: true);
  } on FileSystemException {
    // Odtwarzacz mógł jeszcze trzymać plik (Windows); posprząta następny start.
    if (dir.existsSync()) return false;
  }
  _created.remove(dir.path);
  return true;
}

/// Usuwa wszystkie odszyfrowane pliki tego procesu (wylogowanie). Zwraca liczbę katalogów.
Future<int> deleteE2eTempFiles() async {
  var removed = 0;
  for (final path in [..._created]) {
    if (await _delete(Directory(path))) removed++;
  }
  return removed;
}

/// Przy starcie: usuwa odszyfrowane pliki, które zostały po zamknięciu albo awarii
/// aplikacji. Katalog innego, wciąż działającego procesu zostaje. Bez `/proc` (macOS,
/// Windows) nie wiadomo, czy proces działa: wtedy zostają katalogi młodsze niż [maxAge].
/// Zwraca liczbę usuniętych katalogów.
Future<int> sweepE2eTemp({
  Directory? root,
  bool? Function(int pid)? isRunning,
  Duration maxAge = const Duration(days: 1),
}) async {
  final running = isRunning ?? _runningFromProc;
  final now = DateTime.now();
  var removed = 0;
  try {
    await for (final entity in (root ?? Directory.systemTemp).list()) {
      if (entity is! Directory) continue;
      final name = entity.uri.pathSegments.where((s) => s.isNotEmpty).last;
      if (!name.startsWith(e2eTempPrefix)) continue;
      final rest = name.substring(e2eTempPrefix.length);
      final dash = rest.indexOf('-');
      // Starsze wersje nie zapisywały numeru procesu: taki katalog jest osierocony.
      final owner = dash > 0 ? int.tryParse(rest.substring(0, dash)) : null;
      if (owner == pid) continue;
      if (owner != null) {
        final alive = running(owner);
        if (alive ?? now.difference(entity.statSync().modified) < maxAge) {
          continue;
        }
      }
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

bool? _runningFromProc(int pid) {
  if (!Directory('/proc/self').existsSync()) return null;
  return Directory('/proc/$pid').existsSync();
}
