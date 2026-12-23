import 'dart:io';

/// Ścieżka pliku w nowym katalogu tymczasowym i jego usunięcie (poza web).
Future<({String path, Future<void> Function() delete})> createTempFile(
  String name,
) async {
  final dir = await Directory.systemTemp.createTemp('flutchat-e2e-');
  return (
    path: '${dir.path}${Platform.pathSeparator}$name',
    delete: () async {
      try {
        await dir.delete(recursive: true);
      } on FileSystemException {
        // Odtwarzacz mógł jeszcze trzymać plik (Windows); system sprzątnie katalog.
      }
    },
  );
}
