import 'dart:async';

import 'package:flutchat/src/session/account_database_files.dart';
import 'package:flutchat/src/storage/account_database.dart';
import 'package:flutchat/src/storage/database_cipher.dart';
import 'package:flutchat/src/storage/database_key_store.dart';
import 'package:flutchat/src/storage/switchable_executor.dart';
import 'package:flutter/foundation.dart';
import 'package:rc_core/rc_core.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Czy szyfrowanie baz da się włączyć na tym urządzeniu.
enum DatabaseEncryptionAvailability {
  /// Sprawdzanie biblioteki i magazynu haseł jeszcze trwa.
  checking,

  available,

  /// Przeglądarka: nie ma bezpiecznego miejsca na klucz, przełącznika nie ma.
  unsupported,

  /// Brak systemowego magazynu haseł (np. Linux bez Secret Service).
  noSecretStore,

  /// Wczytana biblioteka SQLite nie szyfruje (Dart wczytał SQLite systemu).
  noCipher,
}

/// Wybór użytkownika: czy bazy mają być szyfrowane. Jeden dla urządzenia (wszystkie konta).
abstract interface class DatabaseEncryptionPreference {
  bool read();
  Future<void> write(bool enabled);
}

final class SharedDatabaseEncryptionPreference
    implements DatabaseEncryptionPreference {
  SharedDatabaseEncryptionPreference(this._prefs);

  static const key = 'flutchat.szyfrowanie_bazy';

  final SharedPreferences _prefs;

  @override
  bool read() => _prefs.getBool(key) ?? false;

  @override
  Future<void> write(bool enabled) => _prefs.setBool(key, enabled);
}

final class MemoryDatabaseEncryptionPreference
    implements DatabaseEncryptionPreference {
  MemoryDatabaseEncryptionPreference([this.value = false]);

  bool value;

  @override
  bool read() => value;

  @override
  Future<void> write(bool enabled) async => value = enabled;
}

/// Bazy konta nie da się otworzyć z braku klucza ([DatabaseKeyException]).
@immutable
final class DatabaseKeyProblem {
  const DatabaseKeyProblem(this.session, this.kind);

  final Session session;
  final DatabaseKeyProblemKind kind;
}

/// Trwające przełączanie bazy jednego konta.
@immutable
final class DatabaseConversion {
  const DatabaseConversion({
    required this.session,
    required this.encrypting,
    required this.step,
    required this.fraction,
  });

  final Session session;

  /// Prawda: szyfrowanie; fałsz: odszyfrowanie.
  final bool encrypting;
  final DatabaseConversionStep step;

  /// Postęp tej bazy, 0–1.
  final double fraction;
}

final class _Attached {
  _Attached(this.session, this.executor, this.key);

  final Session session;
  final SwitchableExecutor executor;
  final DatabaseKeyHolder key;
}

/// Szyfrowanie baz kont na urządzeniu (F-09), do wyboru przez użytkownika.
///
/// Klucz każdego konta to 32 losowe bajty w systemowym magazynie haseł; baza dostaje go jako
/// surowy klucz SQLite3MultipleCiphers. Wybór dotyczy całego urządzenia. Przy włączeniu
/// i wyłączeniu bazy otwartych kont są przełączane w tle, jedna po drugiej, kopią obok
/// z podmianą po sprawdzeniu (`convertDatabase`); konta działają dalej, zapytania czekają
/// tylko w trakcie podmiany połączenia. Konto otwierane później ([prepare], [attach]) jest
/// doprowadzane do wybranego stanu tak samo, więc przerwana zmiana kończy się przy kolejnym
/// uruchomieniu.
///
/// Brak klucza zaszyfrowanej bazy: chwilowy (magazyn niedostępny) albo trwały (magazyn działa,
/// klucza nie ma albo nie pasuje). W obu przypadkach nic nie jest kasowane samoczynnie;
/// [problems] trzyma konta do decyzji użytkownika ([discard] dopiero po jego potwierdzeniu).
class DatabaseEncryption extends ChangeNotifier {
  DatabaseEncryption({
    required this._keys,
    required this._preference,
    String? Function()? directory,
    Future<bool> Function()? cipherAvailable,
    bool? supported,
    this.checkpoint,
  }) : _directory = directory ?? accountDatabaseDirectory,
       _cipherAvailable = cipherAvailable ?? cipherLibraryAvailable,
       _supported = supported ?? databaseEncryptionSupported,
       _enabled = _preference.read();

  final DatabaseKeyStore _keys;
  final DatabaseEncryptionPreference _preference;
  final String? Function() _directory;
  final Future<bool> Function() _cipherAvailable;
  final bool _supported;

  /// Wywoływane przed każdym krokiem przełączania (testy przerywają w nim pracę).
  final FutureOr<void> Function(DatabaseConversionStep step)? checkpoint;

  bool _enabled;
  DatabaseEncryptionAvailability _availability =
      DatabaseEncryptionAvailability.checking;
  Future<void>? _loading;
  final _attached = <String, _Attached>{};
  final _failures = <String, DatabaseConversionError>{};
  final _failedSessions = <String, Session>{};
  final _problems = <String, DatabaseKeyProblem>{};
  final _dismissed = <String>{};
  DatabaseConversion? _conversion;
  Future<void> _queue = Future.value();
  bool _disposed = false;

  /// Wybór użytkownika.
  bool get enabled => _enabled;

  DatabaseEncryptionAvailability get availability => _availability;

  /// Przełącznik ma sens: system nie jest przeglądarką.
  bool get supported => _supported;

  /// Trwające przełączanie albo null.
  DatabaseConversion? get conversion => _conversion;

  /// Konta, których baza nie jest w wybranym stanie z powodu błędu (stara baza działa).
  Map<String, DatabaseConversionError> get failures =>
      Map.unmodifiable(_failures);

  /// Sesja konta z [failures] (do opisu w preferencjach).
  Session? failedSession(String accountKey) => _failedSessions[accountKey];

  /// Konta, których bazy nie da się otworzyć z braku klucza.
  Map<String, DatabaseKeyProblem> get problems => Map.unmodifiable(_problems);

  /// Problemy, których użytkownik nie odłożył („Nie teraz”).
  Iterable<DatabaseKeyProblem> get pendingProblems => [
    for (final MapEntry(:key, :value) in _problems.entries)
      if (!_dismissed.contains(key)) value,
  ];

  /// Sprawdza bibliotekę i magazyn haseł. Wołane przy starcie; kolejne wywołania czekają na
  /// to samo sprawdzenie.
  Future<void> load() => _loading ??= _load();

  Future<void> _load() async {
    final next = !_supported
        ? DatabaseEncryptionAvailability.unsupported
        : !await _cipherAvailable()
        ? DatabaseEncryptionAvailability.noCipher
        : !await _keys.available
        ? DatabaseEncryptionAvailability.noSecretStore
        : DatabaseEncryptionAvailability.available;
    _availability = next;
    _notify();
  }

  DatabaseFiles? _files(String accountKey) {
    final directory = _directory();
    return directory == null
        ? null
        : DatabaseFiles(directory, accountDatabaseName(accountKey));
  }

  /// Przed otwarciem bazy konta: klucz bazy (null: baza jawna). Nową bazę przy włączonym
  /// szyfrowaniu od razu zakłada zaszyfrowaną. Przełączenia istniejącej bazy tu nie ma:
  /// robi je w tle [attach], żeby konto otworzyło się od razu.
  ///
  /// Rzuca [DatabaseKeyException], gdy baza jest zaszyfrowana, a klucza nie da się użyć;
  /// konto trafia wtedy do [problems].
  Future<String?> prepare(Session session) async {
    if (!_supported) return null;
    final accountKey = session.accountKey;
    final files = _files(accountKey);
    if (files == null) return null;
    // Kopia z przerwanej próby (zabicie aplikacji): baza obok jest nietknięta.
    try {
      files.removeLeftovers();
    } on Object catch (error) {
      debugPrint('Pozostałości przełączania bazy: ${error.runtimeType}');
    }
    switch (files.state()) {
      case DatabaseFileState.plain:
        // Zwykła baza otwiera się tak jak dotąd, bez magazynu haseł.
        _resolved(accountKey);
        return null;
      case DatabaseFileState.missing:
        _resolved(accountKey);
        if (!_enabled) return null;
        await load();
        if (_availability != DatabaseEncryptionAvailability.available) {
          _fail(session, DatabaseConversionError.keyStore);
          return null;
        }
        try {
          final key = await _createKey(accountKey, files);
          _failures.remove(accountKey);
          return key;
        } on DatabaseConversionFailed catch (error) {
          _fail(session, error.reason);
          return null;
        }
      case DatabaseFileState.encrypted:
        final key = await _usableKey(session, files);
        _resolved(accountKey);
        return key;
    }
  }

  Future<String> _usableKey(Session session, DatabaseFiles files) async {
    Never problem(DatabaseKeyProblemKind kind) {
      _problems[session.accountKey] = DatabaseKeyProblem(session, kind);
      _dismissed.remove(session.accountKey);
      _notify();
      throw DatabaseKeyException(kind);
    }

    // Bez biblioteki szyfrującej SQLite systemu nie odczyta żadnej strony, ale klucz może
    // być dobry: to nie jest utrata.
    if (!await _cipherAvailable()) {
      problem(DatabaseKeyProblemKind.unavailable);
    }
    final String? key;
    try {
      key = await _keys.read(session.accountKey);
    } on DatabaseKeyStoreUnavailable {
      problem(DatabaseKeyProblemKind.unavailable);
    }
    if (key == null) problem(DatabaseKeyProblemKind.lost);
    final bool matches;
    try {
      matches = await databaseKeyMatches(files.path, key);
    } on DatabaseConversionFailed {
      // Plik zajęty albo błąd odczytu: może minąć.
      problem(DatabaseKeyProblemKind.unavailable);
    }
    if (!matches) problem(DatabaseKeyProblemKind.lost);
    return key;
  }

  /// Nowy klucz dla bazy jawnej albo nowej: zapis i odczyt kontrolny. Klucza zaszyfrowanej
  /// bazy nigdy nie nadpisuje (np. druga kopia aplikacji zdążyła ją zaszyfrować).
  Future<String> _createKey(String accountKey, DatabaseFiles files) async {
    if (files.state() == DatabaseFileState.encrypted) {
      throw const DatabaseConversionFailed(DatabaseConversionError.busy);
    }
    final key = generateDatabaseKey();
    try {
      await _keys.write(accountKey, key);
      if (await _keys.read(accountKey) != key) {
        throw const DatabaseKeyStoreUnavailable();
      }
    } on DatabaseKeyStoreUnavailable {
      throw const DatabaseConversionFailed(DatabaseConversionError.keyStore);
    }
    return key;
  }

  void _resolved(String accountKey) {
    if (_problems.remove(accountKey) != null) {
      _dismissed.remove(accountKey);
      _notify();
    }
  }

  void _fail(Session session, DatabaseConversionError reason) {
    _failures[session.accountKey] = reason;
    _failedSessions[session.accountKey] = session;
    _notify();
  }

  /// Otwarta baza konta: przełączana razem z wyborem użytkownika. Gdy jej stan różni się od
  /// wyboru (zmiana przerwana zamknięciem aplikacji, nowa baza bez magazynu), przełącza ją
  /// w tle.
  void attach(
    Session session,
    SwitchableExecutor executor,
    DatabaseKeyHolder key,
  ) {
    if (!_supported) return;
    _attached[session.accountKey] = _Attached(session, executor, key);
    if ((key.key != null) != _enabled) _schedule(session.accountKey);
  }

  /// Baza konta zamyka się; trwające przełączanie kończy się przed zamknięciem.
  void detach(String accountKey, SwitchableExecutor executor) {
    if (identical(_attached[accountKey]?.executor, executor)) {
      _attached.remove(accountKey);
    }
  }

  /// Zmienia wybór i przełącza bazy otwartych kont. Kończy się po przełączeniu wszystkich;
  /// konta z błędem są w [failures].
  Future<void> setEnabled(bool enabled) async {
    if (enabled == _enabled) return;
    if (enabled) {
      await load();
      if (_availability != DatabaseEncryptionAvailability.available) return;
    }
    _enabled = enabled;
    // Najpierw wybór: przerwane przełączanie dokończy następne uruchomienie.
    await _preference.write(enabled);
    // Błędy dotyczyły poprzedniego wyboru.
    _failures.clear();
    _failedSessions.clear();
    _notify();
    await Future.wait([
      for (final accountKey in _attached.keys.toList()) _schedule(accountKey),
    ]);
  }

  /// Ponawia przełączenie baz z [failures], które są otwarte.
  Future<void> retry() async {
    await _keys.refresh();
    _loading = null;
    await load();
    await Future.wait([
      for (final accountKey in _failures.keys.toList())
        if (_attached.containsKey(accountKey)) _schedule(accountKey),
    ]);
  }

  /// Kończy się, gdy zaplanowane przełączenia się skończą (testy).
  @visibleForTesting
  Future<void> get settled => _queue;

  /// Przełączenia idą po kolei: jedna kopia bazy naraz na dysku.
  Future<void> _schedule(String accountKey) {
    final next = _queue.then((_) => _reconcile(accountKey));
    _queue = next.catchError((Object _) {});
    return next;
  }

  Future<void> _reconcile(String accountKey) async {
    final entry = _attached[accountKey];
    if (entry == null || _disposed) return;
    final encrypt = _enabled;
    final current = entry.key.key;
    if ((current != null) == encrypt) {
      _failures.remove(accountKey);
      _notify();
      return;
    }
    final files = _files(accountKey);
    if (files == null) return;
    void progress(DatabaseConversionStep step, double fraction) {
      _conversion = DatabaseConversion(
        session: entry.session,
        encrypting: encrypt,
        step: step,
        fraction: fraction,
      );
      _notify();
    }

    progress(DatabaseConversionStep.prepare, 0);
    try {
      if (encrypt) {
        await load();
        if (_availability != DatabaseEncryptionAvailability.available) {
          throw const DatabaseConversionFailed(
            DatabaseConversionError.keyStore,
          );
        }
        await entry.executor.replace(() async {
          final key = await _createKey(accountKey, files);
          await convertDatabase(
            files,
            fromKey: null,
            toKey: key,
            onProgress: progress,
            checkpoint: checkpoint,
          );
          entry.key.key = key;
        });
      } else {
        await entry.executor.replace(() async {
          await convertDatabase(
            files,
            fromKey: current,
            toKey: null,
            onProgress: progress,
            checkpoint: checkpoint,
          );
          entry.key.key = null;
        });
        try {
          await _keys.delete(accountKey);
        } on DatabaseKeyStoreUnavailable {
          // Klucz bez zaszyfrowanej bazy niczego nie otwiera; zniknie przy wylogowaniu.
        }
      }
      _failures.remove(accountKey);
      _failedSessions.remove(accountKey);
    } on DatabaseConversionFailed catch (error) {
      _failures[accountKey] = error.reason;
      _failedSessions[accountKey] = entry.session;
    } on Object catch (error) {
      // Np. konto zamknięte w trakcie: baza zostaje, jaka była.
      debugPrint('Przełączanie bazy: ${error.runtimeType}');
      if (_attached.containsKey(accountKey)) {
        _failures[accountKey] = DatabaseConversionError.other;
        _failedSessions[accountKey] = entry.session;
      }
    } finally {
      _conversion = null;
      _notify();
    }
  }

  /// „Nie teraz”: problem konta znika z ekranu do następnej próby otwarcia.
  void dismiss(String accountKey) {
    if (_dismissed.add(accountKey)) _notify();
  }

  /// Pokazuje znowu odłożone problemy.
  void showProblems() {
    if (_dismissed.isEmpty) return;
    _dismissed.clear();
    _notify();
  }

  /// Przed „Spróbuj ponownie” po chwilowym braku klucza: magazyn sprawdzany od nowa.
  Future<void> refreshKeys() async {
    await _keys.refresh();
    _loading = null;
    await load();
  }

  /// „Zacznij od nowa” po utracie klucza, tylko po potwierdzeniu użytkownika: usuwa
  /// nieczytelną bazę konta i jej klucz. Konto otwiera się potem z pustą bazą.
  Future<void> discard(String accountKey) async {
    final files = _files(accountKey);
    if (files != null) {
      files.removeLeftovers();
      await deleteAccountDatabase(
        accountDatabaseName(accountKey),
        directory: files.directory,
      );
    }
    await _deleteKey(accountKey);
    _problems.remove(accountKey);
    _dismissed.remove(accountKey);
    _notify();
  }

  /// Po wylogowaniu i usunięciu bazy: usuwa klucz konta z magazynu.
  Future<void> forget(String accountKey) async {
    _failures.remove(accountKey);
    _failedSessions.remove(accountKey);
    _problems.remove(accountKey);
    _dismissed.remove(accountKey);
    await _deleteKey(accountKey);
    _notify();
  }

  Future<void> _deleteKey(String accountKey) async {
    try {
      if (await _keys.available) await _keys.delete(accountKey);
    } on DatabaseKeyStoreUnavailable {
      // Klucz bez bazy niczego nie otwiera.
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
