import 'dart:async';

import 'package:flutchat/src/storage/database_cipher.dart';

/// W przeglądarce nie ma bezpiecznego miejsca na klucz, więc bazy nie są szyfrowane.
const databaseEncryptionSupported = false;

Future<bool> cipherLibraryAvailable() async => false;

String generateDatabaseKey() =>
    throw UnsupportedError('Szyfrowanie bazy poza przeglądarką');

void applyDatabaseKey(void Function(String sql) execute, String? hexKey) {
  if (hexKey != null) {
    throw UnsupportedError('Szyfrowanie bazy poza przeglądarką');
  }
}

final class DatabaseFiles {
  DatabaseFiles(this.directory, this.name);

  final String directory;
  final String name;

  String get path => '$directory/$name.sqlite';
  String get copyPath => '$path.nowa';
  DatabaseFileState state() => DatabaseFileState.missing;
  void removeLeftovers() {}
  bool get hasLeftovers => false;
}

DatabaseFileState databaseFileState(String path) => DatabaseFileState.missing;

Future<bool> databaseKeyMatches(String path, String hexKey) async => false;

typedef ConversionProgress = void Function(
  DatabaseConversionStep step,
  double fraction,
);

Future<void> convertDatabase(
  DatabaseFiles files, {
  required String? fromKey,
  required String? toKey,
  ConversionProgress? onProgress,
  FutureOr<void> Function(DatabaseConversionStep step)? checkpoint,
}) async => throw UnsupportedError('Szyfrowanie bazy poza przeglądarką');

int? sqliteCode(Object error) => null;
