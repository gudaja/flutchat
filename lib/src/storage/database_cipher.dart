/// Szyfrowanie baz kont na urządzeniu (F-09): typy wspólne dla wszystkich systemów.
///
/// Pliki i konwersja są w `database_cipher_io.dart`; w przeglądarce szyfrowania nie ma
/// (`database_cipher_stub.dart`), bo nie ma tam bezpiecznego miejsca na klucz.
library;

import 'package:flutter/foundation.dart';

export 'package:flutchat/src/storage/database_cipher_stub.dart'
    if (dart.library.io) 'package:flutchat/src/storage/database_cipher_io.dart';

/// Stan pliku bazy konta na dysku.
enum DatabaseFileState {
  /// Pliku nie ma (nowe konto albo baza usunięta).
  missing,

  /// Zwykła baza SQLite (nagłówek `SQLite format 3`).
  plain,

  /// Plik bez nagłówka SQLite: baza zaszyfrowana.
  encrypted,
}

/// Kroki przełączania istniejącej bazy. Każdy kończy się w stanie, w którym przerwanie
/// (zamknięcie aplikacji, brak prądu) zostawia działającą starą bazę.
enum DatabaseConversionStep {
  /// Usunięcie pozostałości po przerwanej próbie, zapis WAL do pliku bazy, liczby wierszy.
  prepare,

  /// Kopia obok (`VACUUM INTO`): zaszyfrowana tym samym kluczem co źródło albo jawna.
  copy,

  /// Zmiana klucza kopii (`PRAGMA rekey`): zaszyfrowanie albo odszyfrowanie.
  rekey,

  /// Sprawdzenie kopii: integralność, liczby wierszy, wersja schematu, nagłówek.
  verify,

  /// Podmiana: kopia zastępuje bazę jedną zmianą nazwy.
  swap,
}

/// Powód nieudanego przełączenia. Treść błędu SQLite nie wychodzi poza ten plik, bo może
/// zawierać polecenie z kluczem.
enum DatabaseConversionError {
  /// Brak miejsca na dysku na kopię.
  noSpace,

  /// Systemowy magazyn haseł nie zapisał albo nie oddał klucza.
  keyStore,

  /// Kopia różni się od bazy (integralność, liczby wierszy).
  verification,

  /// Baza zajęta przez inne połączenie (np. druga kopia aplikacji).
  busy,

  /// Inny błąd pliku albo bazy.
  other,
}

/// Przełączenie się nie udało; stara baza została i działa.
@immutable
final class DatabaseConversionFailed implements Exception {
  const DatabaseConversionFailed(this.reason);

  final DatabaseConversionError reason;

  @override
  String toString() => 'DatabaseConversionFailed(${reason.name})';
}

/// Rodzaj problemu z kluczem zaszyfrowanej bazy.
enum DatabaseKeyProblemKind {
  /// Magazyn haseł chwilowo niedostępny (zablokowany pęk kluczy, usługa jeszcze nie wstała):
  /// klucz może tam być. Nic nie kasujemy, można spróbować ponownie.
  unavailable,

  /// Magazyn działa, a klucza nie ma albo nie pasuje (wyczyszczony magazyn, baza z kopii
  /// zapasowej innego urządzenia). Lokalnej historii nie da się odczytać.
  lost,
}

/// Bazy konta nie da się otworzyć, bo brakuje jej klucza. Treść bez klucza i bez ścieżki.
@immutable
final class DatabaseKeyException implements Exception {
  const DatabaseKeyException(this.kind);

  final DatabaseKeyProblemKind kind;

  @override
  String toString() => 'DatabaseKeyException(${kind.name})';
}

/// Bieżący klucz otwartej bazy konta; null: baza jawna. Czyta go otwarcie bazy
/// (`openAccountDatabase`), także ponowne po przełączeniu szyfrowania.
final class DatabaseKeyHolder {
  DatabaseKeyHolder(this.key);

  String? key;

  @override
  String toString() => 'DatabaseKeyHolder(${key == null ? 'jawna' : 'klucz'})';
}

/// Klucz bazy: 32 losowe bajty zapisane szesnastkowo (64 znaki `0-9a-f`).
final hexKeyPattern = RegExp(r'^[0-9a-f]{64}$');
