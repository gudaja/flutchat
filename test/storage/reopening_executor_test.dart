import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutchat/src/storage/reopening_executor.dart';
import 'package:flutter_test/flutter_test.dart';

class _User implements QueryExecutorUser {
  int opened = 0;

  @override
  int get schemaVersion => 1;

  @override
  Future<void> beforeOpen(QueryExecutor executor, OpeningDetails details) =>
      Future.sync(() => opened++);
}

/// Połączenie, którego otwarcie zawsze kończy się tym samym błędem (jak w drift po porażce).
class _Broken extends LazyDatabase {
  _Broken(this.error) : super(() => throw error);

  final Exception error;
  bool closed = false;

  @override
  Future<void> close() async => closed = true;
}

void main() {
  final ioError = Exception('SqliteException(10): disk I/O error');
  const noWait = [Duration.zero, Duration.zero];

  test('po błędzie pliku otwiera nowe połączenie i zamyka stare', () async {
    final broken = [_Broken(ioError), _Broken(ioError)];
    final next = [broken[1], NativeDatabase.memory()];
    final user = _User();
    final executor = ReopeningExecutor(
      broken[0],
      reopen: () => next.removeAt(0),
      delays: noWait,
    );
    addTearDown(executor.close);

    // Równoległe zapytania dzielą jedno otwieranie.
    await Future.wait([executor.ensureOpen(user), executor.ensureOpen(user)]);

    expect(await executor.runSelect('SELECT 1 AS x', const []), [
      {'x': 1},
    ]);
    expect(user.opened, 1);
    expect(broken.map((b) => b.closed), everyElement(isTrue));
    expect(next, isEmpty);
  });

  test('po wyczerpaniu prób oddaje błąd, a kolejne wywołanie próbuje od '
      'nowa', () async {
    var reopened = 0;
    var ready = false;
    final executor = ReopeningExecutor(
      _Broken(ioError),
      reopen: () {
        reopened++;
        return ready ? NativeDatabase.memory() : _Broken(ioError);
      },
      delays: noWait,
    );
    addTearDown(executor.close);

    await expectLater(executor.ensureOpen(_User()), throwsA(same(ioError)));
    expect(reopened, 2);

    ready = true;
    await executor.ensureOpen(_User());
    expect(reopened, 3);
  });

  test('nie ponawia innych błędów ani gdy nie wolno', () async {
    final other = Exception('Brak migracji');
    var reopened = 0;
    QueryExecutor reopen() {
      reopened++;
      return NativeDatabase.memory();
    }

    await expectLater(
      ReopeningExecutor(
        _Broken(other),
        reopen: reopen,
        delays: noWait,
      ).ensureOpen(_User()),
      throwsA(same(other)),
    );
    await expectLater(
      ReopeningExecutor(
        _Broken(ioError),
        reopen: reopen,
        canReopen: () => false,
        delays: noWait,
      ).ensureOpen(_User()),
      throwsA(same(ioError)),
    );
    expect(reopened, 0);
  });

  test('zamknięcie w trakcie czekania kończy próby', () async {
    var reopened = 0;
    final executor = ReopeningExecutor(
      _Broken(ioError),
      reopen: () {
        reopened++;
        return NativeDatabase.memory();
      },
      delays: const [Duration(milliseconds: 20)],
    );
    final opening = expectLater(
      executor.ensureOpen(_User()),
      throwsA(same(ioError)),
    );
    await Future<void>.delayed(Duration.zero);
    await executor.close();
    await opening;
    expect(reopened, 0);
  });

  test('rozpoznaje przejściowe kody SQLite', () {
    for (final code in [5, 10, 14, 522, 3850]) {
      expect(
        isTransientOpenError(Exception('SqliteException($code): x')),
        isTrue,
        reason: '$code',
      );
    }
    for (final text in [
      'SqliteException(1): x',
      'SqliteException(11): x',
      'x',
    ]) {
      expect(isTransientOpenError(Exception(text)), isFalse, reason: text);
    }
  });
}
