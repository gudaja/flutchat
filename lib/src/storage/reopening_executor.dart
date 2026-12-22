import 'dart:async';

import 'package:drift/backends.dart';
import 'package:drift/drift.dart';

/// Wykonawca zapytań, który przy przejściowym błędzie pliku otwiera bazę od nowa.
///
/// Potrzebny w przeglądarce: po odświeżeniu strony proces poprzedniej strony przez chwilę trzyma
/// pliki bazy w OPFS i otwarcie kończy się błędem wejścia-wyjścia. Drift zapamiętuje taki błąd,
/// więc samo powtórzenie zapytania nic nie daje; trzeba nowego połączenia.
///
/// Ponawiane jest tylko otwarcie. Błędy zapytań na otwartej bazie przechodzą bez zmian.
class ReopeningExecutor extends QueryExecutor {
  ReopeningExecutor(
    this._current, {
    required this.reopen,
    this.canReopen = _always,
    this.delays = defaultDelays,
  });

  /// Łącznie około 5 sekund czekania, zanim błąd trafi do aplikacji.
  static const defaultDelays = [
    Duration(milliseconds: 100),
    Duration(milliseconds: 200),
    Duration(milliseconds: 400),
    Duration(milliseconds: 800),
    Duration(milliseconds: 1500),
    Duration(milliseconds: 2000),
  ];

  /// Tworzy nowe połączenie z tą samą bazą.
  final QueryExecutor Function() reopen;

  /// Czy bazę wolno otworzyć ponownie; sprawdzane po nieudanym otwarciu.
  final bool Function() canReopen;

  /// Przerwy przed kolejnymi próbami; ich liczba to liczba ponowień.
  final List<Duration> delays;

  QueryExecutor _current;
  Future<bool>? _opening;
  bool _failed = false;
  bool _closed = false;

  static bool _always() => true;

  @override
  SqlDialect get dialect => _current.dialect;

  @override
  Future<bool> ensureOpen(
    QueryExecutorUser user,
  ) => _opening ??= _open(user).onError<Object>((error, stackTrace) {
    // Następne zapytanie (np. „Spróbuj ponownie”) zaczyna próby od początku.
    _opening = null;
    Error.throwWithStackTrace(error, stackTrace);
  });

  Future<bool> _open(QueryExecutorUser user) async {
    if (_failed) await _replace();
    for (var attempt = 0; ; attempt++) {
      try {
        return await _current.ensureOpen(user);
      } on Object catch (error) {
        if (_closed || !isTransientOpenError(error) || !canReopen()) rethrow;
        _failed = true;
        if (attempt == delays.length) rethrow;
        await Future<void>.delayed(delays[attempt]);
        if (_closed) rethrow;
        await _replace();
      }
    }
  }

  Future<void> _replace() async {
    final broken = _current;
    _current = reopen();
    _failed = false;
    try {
      await broken.close();
    } on Object {
      // Połączenie, które się nie otworzyło, może nie dać się też zamknąć.
    }
  }

  @override
  TransactionExecutor beginTransaction() => _current.beginTransaction();

  @override
  QueryExecutor beginExclusive() => _current.beginExclusive();

  @override
  Future<void> runBatched(BatchedStatements statements) =>
      _current.runBatched(statements);

  @override
  Future<void> runCustom(String statement, [List<Object?>? args]) =>
      _current.runCustom(statement, args);

  @override
  Future<int> runDelete(String statement, List<Object?> args) =>
      _current.runDelete(statement, args);

  @override
  Future<int> runInsert(String statement, List<Object?> args) =>
      _current.runInsert(statement, args);

  @override
  Future<List<Map<String, Object?>>> runSelect(
    String statement,
    List<Object?> args,
  ) => _current.runSelect(statement, args);

  @override
  Future<int> runUpdate(String statement, List<Object?> args) =>
      _current.runUpdate(statement, args);

  @override
  Future<void> close() {
    _closed = true;
    return _current.close();
  }
}

final _sqliteCode = RegExp(r'SqliteException\((\d+)\)');

/// Czy błąd otwarcia bazy może minąć sam: zajęty plik (5), błąd wejścia-wyjścia (10)
/// albo plik, którego nie da się otworzyć (14).
///
/// Błąd z procesu roboczego przeglądarki przychodzi opakowany, czasem jako sam tekst, dlatego
/// kod jest czytany z opisu.
bool isTransientOpenError(Object error) {
  final code = _sqliteCode.firstMatch('$error')?.group(1);
  // Kody rozszerzone (np. 522) mają kod podstawowy w dolnych 8 bitach.
  return code != null && const {5, 10, 14}.contains(int.parse(code) & 0xff);
}
