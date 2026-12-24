import 'dart:io';

import 'package:flutchat/src/share_in/share_inbox.dart';

/// Kopie w katalogu aplikacji (Android: `noBackupFilesDir/share_in`).
ShareFiles createShareFiles() => const _DiskShareFiles();

final class _DiskShareFiles implements ShareFiles {
  const _DiskShareFiles();

  @override
  Future<String?> rename(String path, String name) async {
    final file = File(path);
    final target = '${file.parent.path}/$name';
    try {
      return (await file.rename(target)).path;
    } on FileSystemException {
      return null;
    }
  }

  @override
  Future<void> delete(String dir) async {
    try {
      await Directory(dir).delete(recursive: true);
    } on FileSystemException {
      // Już nie ma albo nie da się usunąć: następne sprzątanie spróbuje znowu.
    }
  }

  @override
  Future<List<String>> list(String root) async {
    final directory = Directory(root);
    try {
      if (!directory.existsSync()) return const [];
      return [
        await for (final entry in directory.list(followLinks: false))
          if (entry is Directory)
            entry.uri.pathSegments.lastWhere((s) => s.isNotEmpty),
      ];
    } on FileSystemException {
      return const [];
    }
  }
}
