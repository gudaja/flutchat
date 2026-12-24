import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutchat/src/storage/database_cipher.dart';
import 'package:flutter/foundation.dart';

/// Szyfrowanie baz jest możliwe na tym systemie (poza przeglądarką), jeśli jest biblioteka
/// ([cipherLibraryAvailable]) i magazyn haseł.
const databaseEncryptionSupported = true;

/// Pierwsze 16 bajtów każdej zwykłej bazy SQLite.
const _sqliteHeader = 'SQLite format 3\u0000';

/// Przyrostek kopii tworzonej przy przełączaniu (z jej `-journal`, `-wal`, `-shm`).
const _copySuffix = '.nowa';
const _auxSuffixes = ['-journal', '-wal', '-shm'];

/// Szyfr SQLite3MultipleCiphers: ChaCha20 z Poly1305 dla każdej strony, więc zły klucz
/// wychodzi przy pierwszym odczycie, a zmieniona strona nie przejdzie niezauważona.
const databaseCipher = 'chacha20';

/// Nowy klucz bazy: 32 bajty z kryptograficznego generatora systemu.
String generateDatabaseKey([Random? random]) {
  final source = random ?? Random.secure();
  final out = StringBuffer();
  for (var i = 0; i < 32; i++) {
    out.write(source.nextInt(256).toRadixString(16).padLeft(2, '0'));
  }
  return out.toString();
}

/// Podaje bazie surowy klucz (`raw:hex:`, bez wyprowadzania z hasła) przed pierwszym
/// odczytem. [execute] to `execute` otwartego połączenia sqlite3.
///
/// Polecenie zawiera klucz, a wyjątek SQLite powtarza treść polecenia, dlatego błąd
/// wychodzi stąd bez szczegółów.
void applyDatabaseKey(void Function(String sql) execute, String? hexKey) {
  if (hexKey != null && !hexKeyPattern.hasMatch(hexKey)) {
    throw ArgumentError('Zły format klucza bazy');
  }
  try {
    execute("PRAGMA cipher = '$databaseCipher'");
    if (hexKey != null) execute("PRAGMA key = 'raw:hex:$hexKey'");
  } on Object {
    throw const DatabaseConversionFailed(DatabaseConversionError.other);
  }
}

/// Pliki bazy jednego konta: `<katalog>/<nazwa>.sqlite` i pliki pomocnicze SQLite.
final class DatabaseFiles {
  DatabaseFiles(this.directory, this.name);

  final String directory;
  final String name;

  String get path => '$directory${Platform.pathSeparator}$name.sqlite';

  /// Kopia tworzona przy przełączaniu.
  String get copyPath => '$path$_copySuffix';

  /// Stan pliku bazy po pierwszych 16 bajtach.
  DatabaseFileState state() => databaseFileState(path);

  /// Usuwa kopię po przerwanej próbie przełączenia (z jej plikami pomocniczymi). Kopia
  /// nigdy nie jest jedynym egzemplarzem danych: zastępuje bazę dopiero zmianą nazwy.
  void removeLeftovers() {
    for (final suffix in ['', ..._auxSuffixes]) {
      _deleteIfExists('$copyPath$suffix');
    }
  }

  /// Czy po przerwanej próbie została kopia.
  bool get hasLeftovers =>
      ['', ..._auxSuffixes].any((s) => File('$copyPath$s').existsSync());
}

DatabaseFileState databaseFileState(String path) {
  final file = File(path);
  if (!file.existsSync()) return DatabaseFileState.missing;
  final RandomAccessFile handle;
  try {
    handle = file.openSync();
  } on FileSystemException {
    // Pliku nie da się czytać: nie zgadujemy, otwarcie bazy zgłosi błąd samo.
    return DatabaseFileState.plain;
  }
  try {
    final head = handle.readSync(16);
    if (head.isEmpty) return DatabaseFileState.missing;
    return String.fromCharCodes(head) == _sqliteHeader
        ? DatabaseFileState.plain
        : DatabaseFileState.encrypted;
  } finally {
    handle.closeSync();
  }
}

/// Czy wczytana biblioteka SQLite to SQLite3MultipleCiphers. Dart po cichu wczytuje SQLite
/// systemu, gdy własna biblioteka się nie załaduje; wtedy `PRAGMA key` nic by nie zrobiło
/// i baza zostałaby jawna, dlatego sprawdzamy przed pierwszym użyciem.
Future<bool> cipherLibraryAvailable() => _cipherAvailable ??= _checkCipher();

Future<bool>? _cipherAvailable;

Future<bool> _checkCipher() async {
  final db = NativeDatabase.memory();
  try {
    await db.ensureOpen(const _RawUser());
    final rows = await db.runSelect('SELECT sqlite3mc_version() AS v', []);
    return '${rows.single['v']}'.contains('Multiple Ciphers');
  } on Object {
    return false;
  } finally {
    await db.close();
  }
}

/// Sprawdza, czy [hexKey] otwiera zaszyfrowaną bazę. Fałsz: klucz nie pasuje (albo plik nie
/// jest bazą). Inne błędy (np. plik zajęty) lecą dalej.
Future<bool> databaseKeyMatches(String path, String hexKey) async {
  final db = _open(path, hexKey, background: false);
  try {
    await db.ensureOpen(const _RawUser());
    await db.runSelect('SELECT count(*) FROM sqlite_master', []);
    return true;
  } on Object catch (error) {
    if (sqliteCode(error) == 26) return false;
    throw DatabaseConversionFailed(_reasonOf(error));
  } finally {
    await _closeQuietly(db);
  }
}

/// Postęp przełączania: krok i ułamek całej pracy (0–1).
typedef ConversionProgress = void Function(
  DatabaseConversionStep step,
  double fraction,
);

/// Zamienia bazę [files] na zaszyfrowaną kluczem [toKey] albo jawną ([toKey] null). Baza
/// musi być zamknięta. [fromKey] to obecny klucz (null: baza jawna).
///
/// Kolejno: kopia obok (`<baza>.nowa`), zmiana klucza kopii, sprawdzenie kopii
/// (integralność, liczby wierszy w każdej tabeli, wersja schematu, nagłówek) i dopiero
/// wtedy podmiana jedną zmianą nazwy. Do podmiany baza jest nietknięta, a pozostałości po
/// przerwaniu usuwa następna próba ([DatabaseFiles.removeLeftovers]).
///
/// [checkpoint] wywołuje się przed każdym krokiem (testy przerywają w nim pracę). Rzuca
/// [DatabaseConversionFailed] bez treści błędu SQLite.
Future<void> convertDatabase(
  DatabaseFiles files, {
  required String? fromKey,
  required String? toKey,
  ConversionProgress? onProgress,
  FutureOr<void> Function(DatabaseConversionStep step)? checkpoint,
}) async {
  if (fromKey == toKey) return;
  final sourceSize = File(files.path).existsSync()
      ? File(files.path).lengthSync()
      : 0;
  void report(DatabaseConversionStep step, double fraction) =>
      onProgress?.call(step, fraction.clamp(0, 1).toDouble());
  Timer? poll;
  void watch(DatabaseConversionStep step, String path, double from, double to) {
    poll?.cancel();
    report(step, from);
    if (sourceSize == 0) return;
    poll = Timer.periodic(const Duration(milliseconds: 200), (_) {
      final file = File(path);
      final size = file.existsSync() ? file.lengthSync() : 0;
      report(step, from + (to - from) * min(1, size / sourceSize));
    });
  }

  QueryExecutor? open;
  try {
    await checkpoint?.call(DatabaseConversionStep.prepare);
    report(DatabaseConversionStep.prepare, 0);
    files.removeLeftovers();
    final source = open = _open(files.path, fromKey);
    await source.ensureOpen(const _RawUser());
    // Kopia czyta przez połączenie, więc zawiera też dziennik WAL, ale stary dziennik obok
    // nowej bazy byłby groźny: musi być pusty, zanim go usuniemy przy podmianie.
    final wal = await source.runSelect('PRAGMA wal_checkpoint(TRUNCATE)', []);
    if (wal.isNotEmpty && wal.first.values.first != 0) {
      throw const DatabaseConversionFailed(DatabaseConversionError.busy);
    }
    final counts = await _tableCounts(source);
    final version = await _userVersion(source);

    await checkpoint?.call(DatabaseConversionStep.copy);
    watch(DatabaseConversionStep.copy, files.copyPath, 0.02, 0.45);
    // Kopia dostaje klucz źródła (jawna z jawnej, zaszyfrowana z zaszyfrowanej).
    await source.runCustom('VACUUM INTO ?', [files.copyPath]);
    poll?.cancel();
    await source.close();
    open = null;

    await checkpoint?.call(DatabaseConversionStep.rekey);
    // Zmiana klucza przepisuje każdą stronę, a dziennik rośnie do rozmiaru bazy.
    watch(
      DatabaseConversionStep.rekey,
      '${files.copyPath}-journal',
      0.45,
      0.85,
    );
    final copy = open = _open(files.copyPath, fromKey);
    await copy.ensureOpen(const _RawUser());
    await copy.runCustom(
      toKey == null ? "PRAGMA rekey = ''" : "PRAGMA rekey = 'raw:hex:$toKey'",
    );
    poll?.cancel();
    await copy.close();
    open = null;

    await checkpoint?.call(DatabaseConversionStep.verify);
    report(DatabaseConversionStep.verify, 0.85);
    final expected = toKey == null
        ? DatabaseFileState.plain
        : DatabaseFileState.encrypted;
    if (databaseFileState(files.copyPath) != expected) {
      throw const DatabaseConversionFailed(
        DatabaseConversionError.verification,
      );
    }
    final check = open = _open(files.copyPath, toKey);
    await check.ensureOpen(const _RawUser());
    final integrity = await check.runSelect('PRAGMA integrity_check', []);
    final ok = integrity.length == 1 && integrity.single.values.single == 'ok';
    if (!ok ||
        !mapEquals(await _tableCounts(check), counts) ||
        await _userVersion(check) != version) {
      throw const DatabaseConversionFailed(
        DatabaseConversionError.verification,
      );
    }
    await check.close();
    open = null;

    await checkpoint?.call(DatabaseConversionStep.swap);
    report(DatabaseConversionStep.swap, 0.97);
    // Dziennik starej bazy jest pusty (wyżej), a obok nowej bazy byłby groźny.
    for (final suffix in _auxSuffixes) {
      _deleteIfExists('${files.path}$suffix');
    }
    // Zmiana nazwy zastępuje plik w jednym kroku: przed nią jest stara baza, po niej nowa.
    File(files.copyPath).renameSync(files.path);
    if (toKey == null) _syncRename(files.path);
  } on Object catch (error) {
    poll?.cancel();
    if (open != null) await _closeQuietly(open);
    // Kopia, której nie podmieniono, nie jest potrzebna. Gdy podmiana się udała, nie ma jej.
    try {
      files.removeLeftovers();
    } on Object {
      // Usunie ją następna próba.
    }
    if (error is DatabaseConversionFailed) rethrow;
    debugPrint(
      'Przełączanie szyfrowania bazy: ${error.runtimeType} '
      '(kod ${sqliteCode(error) ?? '-'})',
    );
    throw DatabaseConversionFailed(_reasonOf(error));
  }
  poll?.cancel();
  // Po podmianie: pozostałości kopii (np. jej `-journal`) już nie są potrzebne.
  try {
    files.removeLeftovers();
  } on Object {
    // Usunie je następna próba.
  }
  report(DatabaseConversionStep.swap, 1);
}

/// Liczba wierszy każdej zwykłej tabeli (z tabelami pomocniczymi indeksu szukania).
Future<Map<String, int>> _tableCounts(QueryExecutor db) async {
  final tables = await db.runSelect(
    "SELECT name FROM sqlite_master WHERE type = 'table' "
    "AND sql NOT LIKE 'CREATE VIRTUAL TABLE%' ORDER BY name",
    [],
  );
  return {
    for (final row in tables)
      '${row['name']}':
          ((await db.runSelect(
                'SELECT count(*) AS n FROM "${'${row['name']}'.replaceAll('"', '""')}"',
                [],
              )).single['n']
              as int?) ??
          0,
  };
}

Future<int?> _userVersion(QueryExecutor db) async =>
    (await db.runSelect('PRAGMA user_version', [])).single.values.single
        as int?;

QueryExecutor _open(String path, String? hexKey, {bool background = true}) {
  void setup(void Function(String) execute) =>
      applyDatabaseKey(execute, hexKey);
  return background
      ? NativeDatabase.createInBackground(
          File(path),
          enableMigrations: false,
          setup: (db) => setup(db.execute),
        )
      : NativeDatabase(
          File(path),
          enableMigrations: false,
          setup: (db) => setup(db.execute),
        );
}

Future<void> _closeQuietly(QueryExecutor db) async {
  try {
    await db.close();
  } on Object {
    // Połączenie, które się nie otworzyło, może nie dać się zamknąć.
  }
}

final _sqliteCode = RegExp(r'SqliteException\((\d+)\)');

/// Podstawowy kod błędu SQLite (dolne 8 bitów) albo null. Czyta tylko liczbę, treści błędu
/// (może zawierać polecenie z kluczem) nigdzie nie zapisuje.
int? sqliteCode(Object error) {
  if (error is SqliteException) return error.resultCode & 0xff;
  final code = _sqliteCode.firstMatch('$error')?.group(1);
  return code == null ? null : int.parse(code) & 0xff;
}

DatabaseConversionError _reasonOf(Object error) {
  if (error is DatabaseConversionFailed) return error.reason;
  if (error is FileSystemException && error.osError?.errorCode == 28) {
    return DatabaseConversionError.noSpace;
  }
  return switch (sqliteCode(error)) {
    13 => DatabaseConversionError.noSpace, // SQLITE_FULL
    5 || 6 => DatabaseConversionError.busy, // SQLITE_BUSY, SQLITE_LOCKED
    _ => DatabaseConversionError.other,
  };
}

/// Po odszyfrowaniu: utrwala zmianę nazwy, zanim klucz zniknie z magazynu. Magazyn utrwala
/// usunięcie od razu (np. Android: fsync pliku ustawień), a system plików zmianę nazwy nawet
/// po kilkudziesięciu sekundach (f2fs, btrfs), więc po utracie zasilania mogła wrócić
/// zaszyfrowana baza bez klucza. Katalogu Dart nie otworzy, a fsync pliku po zmianie nazwy
/// utrwala ją w ext4, btrfs, XFS i f2fs.
///
/// Przy szyfrowaniu nie: klucz zapisany wcześniej mógłby być jeszcze nietrwały (btrfs utrwala
/// zmiany nazw po kolei, a fsync jednego pliku przeskakuje kolejkę), a zaszyfrowana baza bez
/// klucza to utrata. Błąd niczego nie psuje: podmiana już się stała.
void _syncRename(String path) {
  try {
    final handle = File(path).openSync(mode: FileMode.append);
    try {
      handle.flushSync();
    } finally {
      handle.closeSync();
    }
  } on FileSystemException catch (error) {
    debugPrint('Utrwalenie podmiany bazy: ${error.osError?.errorCode}');
  }
}

void _deleteIfExists(String path) {
  try {
    File(path).deleteSync();
  } on PathNotFoundException {
    // Nie było.
  }
}

/// Otwarcie bez migracji drift: przełączanie nie może zmieniać wersji schematu.
final class _RawUser implements QueryExecutorUser {
  const _RawUser();

  @override
  int get schemaVersion => 0;

  @override
  Future<void> beforeOpen(
    QueryExecutor executor,
    OpeningDetails details,
  ) async {}
}
