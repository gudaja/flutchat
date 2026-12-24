import 'dart:async';

import 'package:drift/backends.dart';
import 'package:drift/drift.dart';

/// Wykonawca zapytań, którego połączenie z bazą da się wymienić w trakcie pracy konta
/// (przełączenie szyfrowania bazy, F-09).
///
/// [replace] wstrzymuje nowe zapytania, czeka na trwające (także transakcje), zamyka
/// połączenie, wykonuje pracę na zamkniętym pliku i otwiera bazę od nowa. Ekrany,
/// synchronizacja i obserwowane zapytania nic nie zauważają poza chwilą czekania.
class SwitchableExecutor extends QueryExecutor {
  SwitchableExecutor(this._current, {required this.open});

  /// Nowe połączenie z bazą dla stanu `state` (np. klucza) ustalonego przez [replace].
  final QueryExecutor Function() open;

  QueryExecutor _current;
  QueryExecutorUser? _user;
  Completer<void>? _paused;
  Completer<void>? _idle;
  int _active = 0;
  bool _closed = false;

  @override
  SqlDialect get dialect => _current.dialect;

  /// Trwa wymiana połączenia.
  bool get replacing => _paused != null;

  /// Wstrzymuje zapytania, zamyka bazę, wykonuje [work] i otwiera bazę od nowa przez [open]
  /// (także gdy [work] się nie udało: wtedy z tym, co [work] zostawiło). Błąd [work] leci
  /// dalej.
  Future<T> replace<T>(Future<T> Function() work) async {
    for (var other = _paused; other != null; other = _paused) {
      await other.future;
    }
    // Także po czekaniu: w tym czasie konto mogło się zamknąć.
    if (_closed) throw StateError('Baza jest zamknięta');
    final paused = _paused = Completer<void>();
    try {
      if (_active > 0) await (_idle = Completer<void>()).future;
      _idle = null;
      try {
        await _current.close();
      } on Object {
        // Połączenie, które się nie otworzyło, może nie dać się zamknąć.
      }
      try {
        return await work();
      } finally {
        _current = open();
        // Otwarcie od razu (z migracjami i `beforeOpen`, jak przy starcie), żeby błąd
        // otwarcia wyszedł tutaj, a nie przy pierwszym zapytaniu ekranu.
        if (_user case final user?) {
          try {
            await _current.ensureOpen(user);
          } on Object {
            // Następne zapytanie spróbuje znowu i zgłosi błąd.
          }
        }
      }
    } finally {
      _paused = null;
      paused.complete();
    }
  }

  // Tu, w [replace] i w [close] pętla bez `await`, gdy nic nie trwa: sprawdzenie i zajęcie
  // dzieją się w tej samej chwili. Każde `await` (nawet na gotowej przyszłości) wpuszczało
  // między nie [replace], które zamykało połączenie pod już wpuszczonym zapytaniem albo
  // ruszało drugi raz naraz.
  Future<void> _enter() async {
    for (var paused = _paused; paused != null; paused = _paused) {
      await paused.future;
    }
    if (_closed) throw StateError('Baza jest zamknięta');
    _active++;
  }

  void _leave() {
    _active--;
    if (_active == 0) _idle?.complete();
  }

  Future<R> _guarded<R>(Future<R> Function(QueryExecutor current) run) async {
    await _enter();
    try {
      return await run(_current);
    } finally {
      _leave();
    }
  }

  @override
  Future<bool> ensureOpen(QueryExecutorUser user) {
    _user = user;
    return _guarded((current) => current.ensureOpen(user));
  }

  @override
  Future<List<Map<String, Object?>>> runSelect(
    String statement,
    List<Object?> args,
  ) => _guarded((current) => current.runSelect(statement, args));

  @override
  Future<int> runInsert(String statement, List<Object?> args) =>
      _guarded((current) => current.runInsert(statement, args));

  @override
  Future<int> runUpdate(String statement, List<Object?> args) =>
      _guarded((current) => current.runUpdate(statement, args));

  @override
  Future<int> runDelete(String statement, List<Object?> args) =>
      _guarded((current) => current.runDelete(statement, args));

  @override
  Future<void> runCustom(String statement, [List<Object?>? args]) =>
      _guarded((current) => current.runCustom(statement, args));

  @override
  Future<void> runBatched(BatchedStatements statements) =>
      _guarded((current) => current.runBatched(statements));

  @override
  TransactionExecutor beginTransaction() => _HeldTransaction(this);

  @override
  QueryExecutor beginExclusive() => _HeldExclusive(this);

  @override
  Future<void> close() async {
    for (var paused = _paused; paused != null; paused = _paused) {
      await paused.future;
    }
    _closed = true;
    // Trwające zapytania i transakcje kończą się przed zamknięciem, jak w samym drift.
    if (_active > 0) await (_idle ??= Completer<void>()).future;
    await _current.close();
  }
}

/// Transakcja trzyma połączenie od otwarcia do zatwierdzenia albo wycofania, więc
/// [SwitchableExecutor.replace] czeka na jej koniec.
final class _HeldTransaction extends TransactionExecutor {
  _HeldTransaction(this._owner);

  final SwitchableExecutor _owner;
  TransactionExecutor? _inner;
  Future<bool>? _opening;
  bool _done = false;

  @override
  SqlDialect get dialect => _owner.dialect;

  @override
  bool get supportsNestedTransactions =>
      _inner?.supportsNestedTransactions ?? false;

  @override
  Future<bool> ensureOpen(QueryExecutorUser user) => _opening ??= () async {
    await _owner._enter();
    try {
      return await (_inner = _owner._current.beginTransaction()).ensureOpen(
        user,
      );
    } on Object {
      _release();
      rethrow;
    }
  }();

  void _release() {
    if (_done) return;
    _done = true;
    _owner._leave();
  }

  TransactionExecutor get _open =>
      _inner ?? (throw StateError('Transakcja nie jest otwarta'));

  @override
  Future<void> send() async {
    final inner = _inner;
    if (inner == null) return;
    try {
      await inner.send();
    } finally {
      _release();
    }
  }

  @override
  Future<void> rollback() async {
    final inner = _inner;
    if (inner == null) return;
    try {
      await inner.rollback();
    } finally {
      _release();
    }
  }

  @override
  TransactionExecutor beginTransaction() => _open.beginTransaction();

  @override
  QueryExecutor beginExclusive() => _open.beginExclusive();

  @override
  Future<void> runBatched(BatchedStatements statements) =>
      _open.runBatched(statements);

  @override
  Future<void> runCustom(String statement, [List<Object?>? args]) =>
      _open.runCustom(statement, args);

  @override
  Future<int> runDelete(String statement, List<Object?> args) =>
      _open.runDelete(statement, args);

  @override
  Future<int> runInsert(String statement, List<Object?> args) =>
      _open.runInsert(statement, args);

  @override
  Future<List<Map<String, Object?>>> runSelect(
    String statement,
    List<Object?> args,
  ) => _open.runSelect(statement, args);

  @override
  Future<int> runUpdate(String statement, List<Object?> args) =>
      _open.runUpdate(statement, args);
}

/// Wyłączny dostęp (np. migracje drift) trzyma połączenie do [close].
final class _HeldExclusive extends QueryExecutor {
  _HeldExclusive(this._owner);

  final SwitchableExecutor _owner;
  QueryExecutor? _inner;
  Future<bool>? _opening;
  bool _done = false;

  @override
  SqlDialect get dialect => _owner.dialect;

  @override
  Future<bool> ensureOpen(QueryExecutorUser user) => _opening ??= () async {
    await _owner._enter();
    try {
      return await (_inner = _owner._current.beginExclusive()).ensureOpen(user);
    } on Object {
      _release();
      rethrow;
    }
  }();

  void _release() {
    if (_done) return;
    _done = true;
    _owner._leave();
  }

  QueryExecutor get _open =>
      _inner ?? (throw StateError('Dostęp wyłączny nie jest otwarty'));

  @override
  Future<void> close() async {
    final inner = _inner;
    if (inner == null) return;
    try {
      await inner.close();
    } finally {
      _release();
    }
  }

  @override
  TransactionExecutor beginTransaction() => _open.beginTransaction();

  @override
  QueryExecutor beginExclusive() => _open.beginExclusive();

  @override
  Future<void> runBatched(BatchedStatements statements) =>
      _open.runBatched(statements);

  @override
  Future<void> runCustom(String statement, [List<Object?>? args]) =>
      _open.runCustom(statement, args);

  @override
  Future<int> runDelete(String statement, List<Object?> args) =>
      _open.runDelete(statement, args);

  @override
  Future<int> runInsert(String statement, List<Object?> args) =>
      _open.runInsert(statement, args);

  @override
  Future<List<Map<String, Object?>>> runSelect(
    String statement,
    List<Object?> args,
  ) => _open.runSelect(statement, args);

  @override
  Future<int> runUpdate(String statement, List<Object?> args) =>
      _open.runUpdate(statement, args);
}
