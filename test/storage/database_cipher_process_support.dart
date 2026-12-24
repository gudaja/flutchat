import 'dart:convert';
import 'dart:io';

import 'package:flutchat/src/storage/database_key_store.dart';

/// Klucze w plikach zapisywanych jak przez magazyn haseł (zapis, potem zmiana nazwy), dla
/// prób w osobnych procesach (`database_cipher_kill_child.dart`,
/// `database_cipher_fault_child.dart`).
final class FileDatabaseKeys implements DatabaseKeyStore {
  FileDatabaseKeys(this.dir);

  final String dir;

  File _file(String account) =>
      File('$dir/${base64Url.encode(utf8.encode(account))}');

  @override
  Future<bool> get available async => true;

  @override
  Future<void> refresh() async {}

  @override
  Future<String?> read(String accountKey) async {
    final file = _file(accountKey);
    return file.existsSync() ? file.readAsStringSync() : null;
  }

  @override
  Future<void> write(String accountKey, String hexKey) async {
    final file = _file(accountKey);
    final tmp = File('${file.path}.tmp')
      ..writeAsStringSync(hexKey, flush: true);
    tmp.renameSync(file.path);
  }

  @override
  Future<void> delete(String accountKey) async {
    final file = _file(accountKey);
    if (file.existsSync()) file.deleteSync();
  }
}
