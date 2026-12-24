import 'package:flutchat/src/session/browser_database.dart';

/// Usuwa bazę konta [name] z przeglądarki (OPFS albo IndexedDB), po jej zamknięciu.
Future<void> deleteAccountDatabase(String name, {String? directory}) =>
    deleteBrowserDatabase(name);

/// W przeglądarce usuwanie nie zostawia nic do dokończenia.
void cancelAccountDeletion(String name, {String? directory}) {}

Future<void> finishAccountDeletions(
  Set<String> accountKeys, {
  String? directory,
}) async {}

/// W przeglądarce bazy nie leżą w plikach.
String? accountDatabaseDirectory() => null;
