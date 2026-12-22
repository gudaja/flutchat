import 'dart:convert';

// drift przychodzi razem z drift_flutter i rc_data (ta sama wersja z pubspec.lock); osobny wpis
// w pubspec.yaml wykracza poza zakres tego zadania (patrz docs/raporty/f1-rdzen.md).
// ignore: depend_on_referenced_packages
import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift_flutter/drift_flutter.dart';
import 'package:flutchat/src/storage/database_directory_stub.dart'
    if (dart.library.io) 'package:flutchat/src/storage/database_directory_io.dart';
import 'package:flutter/foundation.dart';

const _prefix = 'konto_';
const _maxLength = 120;

/// Nazwa bazy konta wyliczona z `Session.accountKey`.
///
/// Różne klucze dają różne nazwy także w systemach plików bez rozróżniania wielkości liter
/// (id użytkownika Rocket.Chat różnią się wielkością liter), a nazwa zawiera tylko `[a-z0-9_]`,
/// więc nadaje się na plik i na nazwę bazy w przeglądarce.
String accountDatabaseName(String accountKey) {
  final encoded = _base32(utf8.encode(accountKey));
  final name = '$_prefix$encoded';
  if (name.length <= _maxLength) return name;
  // Bardzo długi adres: skracamy, a jednoznaczność zapewnia skrót całego klucza.
  return '${name.substring(0, _maxLength - 17)}_${_fnv1a64(accountKey)}';
}

/// Otwiera (i w razie potrzeby tworzy) bazę drift konta: plik w katalogu danych aplikacji,
/// a na web OPFS albo IndexedDB przez `sqlite3.wasm` i `drift_worker.js` z katalogu `web/`.
DatabaseConnection openAccountDatabase(String accountKey) => driftDatabase(
  name: accountDatabaseName(accountKey),
  native: DriftNativeOptions(databaseDirectory: databaseDirectory()),
  web: DriftWebOptions(
    sqlite3Wasm: Uri.parse('sqlite3.wasm'),
    driftWorker: Uri.parse('drift_worker.js'),
    onResult: (result) => debugPrint(
      'Baza w przeglądarce: ${result.chosenImplementation.name}'
      '${result.missingFeatures.isEmpty ? '' : ', brak: ${result.missingFeatures.map((f) => f.name).join(', ')}'}',
    ),
  ),
);

const _base32Alphabet = 'abcdefghijklmnopqrstuvwxyz234567';

String _base32(List<int> bytes) {
  final out = StringBuffer();
  var buffer = 0;
  var bits = 0;
  for (final byte in bytes) {
    buffer = (buffer << 8) | byte;
    bits += 8;
    while (bits >= 5) {
      bits -= 5;
      out.write(_base32Alphabet[(buffer >> bits) & 31]);
    }
    buffer &= (1 << bits) - 1;
  }
  if (bits > 0) out.write(_base32Alphabet[(buffer << (5 - bits)) & 31]);
  return out.toString();
}

// Dwa 32-bitowe skróty FNV-1a (od przodu i od tyłu). Mnożenie przez liczbę pierwszą FNV
// (2^24 + 0x193) jest rozbite na przesunięcie i małe mnożenie, bo na web liczby całkowite
// mają tylko 53 bity i zwykłe mnożenie gubiłoby młodsze bity.
String _fnv1a64(String text) {
  final bytes = utf8.encode(text);
  return _fnv1a32(bytes).toRadixString(16).padLeft(8, '0') +
      _fnv1a32(bytes.reversed).toRadixString(16).padLeft(8, '0');
}

int _fnv1a32(Iterable<int> bytes) {
  var hash = 0x811c9dc5;
  for (final byte in bytes) {
    hash ^= byte;
    hash = (((hash << 24) & 0xffffffff) + hash * 0x193) & 0xffffffff;
  }
  return hash;
}
