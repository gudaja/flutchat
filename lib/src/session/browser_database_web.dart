import 'package:drift/wasm.dart';

/// Usuwa bazę [name] z przeglądarki (OPFS albo IndexedDB). Wołać po zamknięciu bazy: otwartej
/// przeglądarka nie usunie.
Future<void> deleteBrowserDatabase(String name) async {
  final probe = await WasmDatabase.probe(
    sqlite3Uri: Uri.parse('sqlite3.wasm'),
    driftWorkerUri: Uri.parse('drift_worker.js'),
    databaseName: name,
  );
  for (final database in probe.existingDatabases) {
    if (database.$2 == name) await probe.deleteDatabase(database);
  }
}
