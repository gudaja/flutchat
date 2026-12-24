import 'dart:io';

import 'package:flutchat/src/media/media_cache_io.dart' show appStoragePaths;
import 'package:flutchat/src/storage/account_database.dart';
import 'package:flutchat/src/storage/database_directory_io.dart';
import 'package:flutter/foundation.dart';

/// Znacznik bazy wylogowanego konta, której nie udało się jeszcze usunąć.
const _pending = '.do-usuniecia';

/// Katalog plików baz kont: jak w `openAccountDatabase` (Linux i Windows: katalog danych
/// aplikacji, pozostałe: katalog dokumentów `path_provider`). Null, gdy nieznany.
String? accountDatabaseDirectory() =>
    databaseDirectoryFor(
      linux: Platform.isLinux,
      windows: Platform.isWindows,
      environment: Platform.environment,
      separator: Platform.pathSeparator,
    ) ??
    appStoragePaths().documents;

String _path(String directory, String file) =>
    '$directory${Platform.pathSeparator}$file';

/// Po wylogowaniu i zamknięciu bazy: usuwa plik bazy konta [name] z `-wal`, `-shm`
/// i `-journal`. Najpierw zostawia znacznik, więc usunięcie, które się nie udało (Windows
/// trzyma otwarte pliki) albo przerwał koniec procesu, kończy [finishAccountDeletions] przy
/// kolejnym starcie.
Future<void> deleteAccountDatabase(String name, {String? directory}) async {
  final dir = directory ?? accountDatabaseDirectory();
  if (dir == null) return;
  final marker = File(_path(dir, '$name$_pending'));
  try {
    marker.createSync(recursive: true);
  } on FileSystemException {
    // Bez znacznika: niżej i tak próba usunięcia.
  }
  if (_deleteFiles(dir, name)) _delete(marker);
}

/// Konto [name] loguje się ponownie, zanim jego stara baza zniknęła. Dane usunęło już
/// wylogowanie, więc najpierw jeszcze jedna próba usunięcia plików: zaszyfrowana baza bez
/// klucza (klucz znika przy wylogowaniu) byłaby nieczytelna. Gdy pliki są zajęte (Windows),
/// baza zostaje w użyciu, a start jej nie usunie.
void cancelAccountDeletion(String name, {String? directory}) {
  final dir = directory ?? accountDatabaseDirectory();
  if (dir == null) return;
  final marker = File(_path(dir, '$name$_pending'));
  if (!marker.existsSync()) return;
  _deleteFiles(dir, name);
  _delete(marker);
}

/// Przy starcie, po odczycie zapamiętanych sesji, przed otwarciem kont: kończy usuwanie baz
/// wylogowanych kont. Dotyczy tylko baz ze znacznikiem, więc nie rusza baz innych kont (także
/// gdy magazyn sesji chwilowo ich nie podał); baza konta z [accountKeys] (zalogowanego
/// ponownie) zostaje, znika tylko znacznik.
Future<void> finishAccountDeletions(
  Set<String> accountKeys, {
  String? directory,
}) async {
  final dir = directory ?? accountDatabaseDirectory();
  if (dir == null || !Directory(dir).existsSync()) return;
  final keep = {for (final key in accountKeys) accountDatabaseName(key)};
  try {
    for (final entity in Directory(dir).listSync()) {
      final file = entity.uri.pathSegments.last;
      if (entity is! File || !file.endsWith(_pending)) continue;
      final name = file.substring(0, file.length - _pending.length);
      if (keep.contains(name) || _deleteFiles(dir, name)) _delete(entity);
    }
  } on FileSystemException catch (error) {
    debugPrint('Usuwanie baz wylogowanych kont: ${error.runtimeType}');
  }
}

/// Najpierw dziennik (`-wal`, `-journal`) i `-shm`, na końcu baza: stary dziennik przy nowej
/// bazie o tej samej nazwie SQLite próbowałby odtworzyć. Fałsz: coś zostało.
bool _deleteFiles(String dir, String name) {
  for (final suffix in const ['-wal', '-journal', '-shm', '']) {
    if (!_delete(File(_path(dir, '$name.sqlite$suffix')))) return false;
  }
  return true;
}

bool _delete(File file) {
  try {
    file.deleteSync();
    return true;
  } on PathNotFoundException {
    return true;
  } on FileSystemException {
    return false;
  }
}
