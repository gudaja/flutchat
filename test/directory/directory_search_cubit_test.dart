import 'dart:async';

import 'package:flutchat/src/app/failures.dart';
import 'package:flutchat/src/directory/directory_search_cubit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rc_core/rc_core.dart';

import '../helpers/fakes.dart';
import '../room/fakes.dart' show FakeClock;

typedef _Spotlight = ({List<UserRef> users, List<Room> rooms});

const _me = Me(id: 'uMe', username: 'ja', name: 'Jan Ja');
const _meRef = UserRef(id: 'uMe', username: 'ja', name: 'Jan Ja');
const _bob = UserRef(id: 'uBob', username: 'bob', name: 'Bob Kowal');
const _ewa = UserRef(id: 'uEwa', username: 'ewa', name: 'Ewa Lis');
const _ola = UserRef(id: 'uOla', username: 'ola', name: 'Ola Nowak');
const _noLogin = UserRef(id: 'uX', name: 'Bez Loginu');

final _general = testRoom('rGen', 'general');
final _dev = testRoom('rDev', 'dev-team', type: RoomType.privateGroup);
final _dmEwa = testRoom(
  'rEwa',
  'ewa',
  friendlyName: 'Ewa Lis',
  type: RoomType.direct,
);

const _newChannel = Room(id: 'rNew', type: RoomType.channel, name: 'nowy');

_Spotlight _found({
  List<UserRef> users = const [],
  List<Room> rooms = const [],
}) => (users: users, rooms: rooms);

/// Pokoje z kontrolą nad tworzeniem rozmowy.
class _Rooms extends FakeRoomRepository {
  final opened = <List<String>>[];
  Completer<String>? pending;

  @override
  Future<String> openDirectMessage(List<String> usernames) {
    opened.add(usernames);
    return (pending = Completer<String>()).future;
  }
}

void main() {
  late MockRestApi rest;
  late _Rooms rooms;
  late FakeClock clock;
  late Map<String, Object?> settings;

  /// Zapytania do serwera w kolejności i odpowiedzi, które test kończy ręcznie.
  late List<String> queries;
  late List<Completer<_Spotlight>> answers;

  setUp(() {
    rest = MockRestApi();
    rooms = _Rooms()..current = [_general, _dev, _dmEwa];
    clock = FakeClock();
    settings = {};
    queries = [];
    answers = [];
    when(() => rest.spotlight(any())).thenAnswer((invocation) {
      queries.add(invocation.positionalArguments.single as String);
      final answer = Completer<_Spotlight>();
      answers.add(answer);
      return answer.future;
    });
  });

  Future<DirectorySearchCubit> build({bool peopleOnly = false}) async {
    final cubit = DirectorySearchCubit(
      account: FakeAccountRepository(
        rooms: rooms,
        settings: ServerSettings(settings),
      ),
      rest: rest,
      me: _me,
      clock: clock,
      peopleOnly: peopleOnly,
    );
    addTearDown(cubit.close);
    await pumpEventQueue();
    return cubit;
  }

  /// Wpisuje tekst i czeka, aż minie opóźnienie.
  Future<void> type(DirectorySearchCubit cubit, String text) async {
    cubit.search(text);
    clock.advance(const Duration(milliseconds: 300));
    await pumpEventQueue();
  }

  Future<void> answer(int index, _Spotlight result) async {
    answers[index].complete(result);
    await pumpEventQueue();
  }

  group('zapytanie', () {
    test(
      'na starcie i przy pustym zapytaniu: stan pusty, bez serwera',
      () async {
        final cubit = await build();
        expect(cubit.state.status, DirectorySearchStatus.idle);
        await type(cubit, '   ');
        expect(cubit.state, const DirectorySearchState());
        expect(queries, isEmpty);
      },
    );

    test('lokalne trafienia od razu, serwer po opóźnieniu', () async {
      final cubit = await build();
      cubit.search(' GENERAL ');
      expect(cubit.state.query, 'GENERAL');
      expect(cubit.state.status, DirectorySearchStatus.searching);
      expect(cubit.state.myRooms, [_general]);
      clock.advance(const Duration(milliseconds: 299));
      expect(queries, isEmpty);
      clock.advance(const Duration(milliseconds: 1));
      expect(queries, ['GENERAL']);
      await answer(0, _found());
      expect(cubit.state.status, DirectorySearchStatus.ready);
      expect(cubit.state.myRooms, [_general]);
    });

    test('szybkie pisanie: jedno zapytanie, o ostatni tekst', () async {
      final cubit = await build();
      for (final text in ['e', 'ew', 'ewa']) {
        cubit.search(text);
        clock.advance(const Duration(milliseconds: 200));
      }
      clock.advance(const Duration(milliseconds: 100));
      expect(queries, ['ewa']);
    });

    test('ten sam tekst po przycięciu nie wysyła drugiego zapytania', () async {
      final cubit = await build();
      await type(cubit, 'bob');
      await type(cubit, 'bob ');
      expect(queries, ['bob']);
    });
  });

  group('wyścigi odpowiedzi', () {
    test('spóźniona odpowiedź na starsze zapytanie jest odrzucana', () async {
      final cubit = await build();
      await type(cubit, 'o');
      await type(cubit, 'ola');
      expect(queries, ['o', 'ola']);
      await answer(1, _found(users: [_ola]));
      expect(cubit.state.people, [_ola]);
      await answer(0, _found(users: [_bob, _ola]));
      expect(cubit.state.people, [_ola]);
      expect(cubit.state.status, DirectorySearchStatus.ready);
    });

    test('starsza odpowiedź przed nowszą nie kończy wyszukiwania', () async {
      final cubit = await build();
      await type(cubit, 'o');
      await type(cubit, 'ola');
      await answer(0, _found(users: [_bob]));
      expect(cubit.state.status, DirectorySearchStatus.searching);
      expect(cubit.state.people, isEmpty);
      await answer(1, _found(users: [_ola]));
      expect(cubit.state.people, [_ola]);
    });

    test('odpowiedź po wyczyszczeniu pola jest odrzucana', () async {
      final cubit = await build();
      await type(cubit, 'bob');
      cubit.search('');
      await answer(0, _found(users: [_bob]));
      expect(cubit.state, const DirectorySearchState());
    });

    test('spóźniony błąd starszego zapytania jest odrzucany', () async {
      final cubit = await build();
      await type(cubit, 'b');
      await type(cubit, 'bo');
      answers[0].completeError(const RcNetworkException('x'));
      await pumpEventQueue();
      expect(cubit.state.status, DirectorySearchStatus.searching);
      await answer(1, _found(users: [_bob]));
      expect(cubit.state.status, DirectorySearchStatus.ready);
      expect(cubit.state.failure, isNull);
    });

    test('poprzednie wyniki z serwera widać do nowej odpowiedzi', () async {
      final cubit = await build();
      await type(cubit, 'o');
      await answer(0, _found(users: [_ola, _bob]));
      cubit.search('ol');
      expect(cubit.state.status, DirectorySearchStatus.searching);
      expect(cubit.state.people, [_ola, _bob]);
    });
  });

  group('błąd', () {
    test(
      'błąd z powodem; lokalne trafienia zostają; ponowienie od razu',
      () async {
        final cubit = await build();
        await type(cubit, 'gen');
        answers[0].completeError(const RcNetworkException('brak sieci'));
        await pumpEventQueue();
        expect(cubit.state.status, DirectorySearchStatus.failed);
        expect(cubit.state.failure, const Failure(FailureKind.network));
        expect(cubit.state.myRooms, [_general]);

        final retry = cubit.retry();
        expect(cubit.state.status, DirectorySearchStatus.searching);
        expect(cubit.state.failure, isNull);
        expect(queries, ['gen', 'gen']);
        await answer(1, _found(rooms: [_newChannel]));
        await retry;
        expect(cubit.state.status, DirectorySearchStatus.ready);
        expect(cubit.state.channels, [_newChannel]);
      },
    );

    test('ponowienie bez błędu nic nie robi', () async {
      final cubit = await build();
      await type(cubit, 'gen');
      await cubit.retry();
      expect(queries, ['gen']);
    });

    test('nowe zapytanie czyści błąd', () async {
      final cubit = await build();
      await type(cubit, 'gen');
      answers[0].completeError(const RcApiException('x', code: 'error-x'));
      await pumpEventQueue();
      expect(
        cubit.state.failure,
        const Failure(FailureKind.server, code: 'error-x'),
      );
      cubit.search('dev');
      expect(cubit.state.failure, isNull);
      expect(cubit.state.status, DirectorySearchStatus.searching);
    });
  });

  group('sekcje bez powtórzeń', () {
    test('moje pokoje, osoby i pozostałe kanały', () async {
      final cubit = await build();
      await type(cubit, 'e');
      await answer(
        0,
        _found(
          users: [_meRef, _ewa, _bob, _bob, _noLogin],
          rooms: [
            const Room(id: 'rGen', type: RoomType.channel, name: 'general'),
            _newChannel,
            _newChannel,
            const Room(id: 'rD', type: RoomType.direct, name: 'x'),
          ],
        ),
      );
      final state = cubit.state;
      // Kolejność z repozytorium (od ostatnio aktywnego).
      expect(state.myRooms, [_general, _dev, _dmEwa]);
      // Bez siebie, bez Ewy (rozmowa jest w moich pokojach), bez powtórzeń i bez osób
      // bez loginu.
      expect(state.people, [_bob]);
      // Bez pokoi z mojej listy, bez powtórzeń i bez rozmów bezpośrednich.
      expect(state.channels, [_newChannel]);
      expect(state.hasResults, isTrue);
      expect(state.noResults, isFalse);
    });

    test('osoba, której rozmowy nie ma wśród trafień, zostaje', () async {
      final cubit = await build();
      await type(cubit, 'lis');
      await answer(0, _found(users: [_ewa]));
      // Lokalnie „lis” pasuje do nazwiska w rozmowie z Ewą.
      expect(cubit.state.myRooms, [_dmEwa]);
      expect(cubit.state.people, isEmpty);

      await type(cubit, 'xyz');
      await answer(1, _found(users: [_ewa]));
      expect(cubit.state.myRooms, isEmpty);
      expect(cubit.state.people, [_ewa]);
    });

    test('brak wyników', () async {
      final cubit = await build();
      await type(cubit, 'qqq');
      await answer(0, _found());
      expect(cubit.state.noResults, isTrue);
    });

    test('@ zawęża do rozmów i osób, # do pokoi', () async {
      final cubit = await build();
      cubit.search('@e');
      expect(cubit.state.myRooms, [_dmEwa]);
      cubit.search('#e');
      expect(cubit.state.myRooms, [_general, _dev]);
      clock.advance(const Duration(seconds: 1));
      expect(queries, ['#e']);
    });

    test('bez polskich znaków i wielkości liter', () async {
      rooms.current = [testRoom('rL', 'lodz', friendlyName: 'Łódź – Zespół')];
      final cubit = await build();
      cubit.search('ŁÓDŹ');
      expect(cubit.state.myRooms.single.rid, 'rL');
    });

    test('lista pokoi zmienia się w trakcie: trafienia też', () async {
      final cubit = await build();
      cubit.search('gen');
      expect(cubit.state.myRooms, [_general]);
      rooms.emit([_dev]);
      await pumpEventQueue();
      expect(cubit.state.myRooms, isEmpty);
    });

    test('kanał, do którego dołączyłem, przechodzi do moich pokoi', () async {
      final cubit = await build();
      await type(cubit, 'nowy');
      await answer(0, _found(rooms: [_newChannel]));
      expect(cubit.state.channels, [_newChannel]);
      final joined = testRoom('rNew', 'nowy');
      rooms.emit([...rooms.current, joined]);
      await pumpEventQueue();
      expect(cubit.state.myRooms, [joined]);
      expect(cubit.state.channels, isEmpty);
    });

    test('UI_Use_Real_Name: ustawienie w stanie', () async {
      settings['UI_Use_Real_Name'] = true;
      final cubit = await build();
      expect(cubit.state.useRealName, isTrue);
      expect(cubit.state.nameOf(_bob), 'Bob Kowal');
      expect(cubit.state.titleOf(_dmEwa), 'Ewa Lis');
    });
  });

  group('wybór osób do rozmowy grupowej', () {
    test(
      'tryb osób: zapytanie z @, osoby także z istniejącą rozmową',
      () async {
        final cubit = await build(peopleOnly: true);
        await type(cubit, 'e');
        await type(cubit, '#ew');
        expect(queries, ['@e', '@ew']);
        await answer(1, _found(users: [_ewa, _meRef], rooms: [_newChannel]));
        expect(cubit.state.myRooms, isEmpty);
        expect(cubit.state.people, [_ewa]);
        expect(cubit.state.channels, isEmpty);
      },
    );

    test('limit z DirectMesssage_maxUsers (łącznie ze mną)', () async {
      settings[directMessageMaxUsersSetting] = 3;
      final cubit = await build();
      expect(cubit.state.maxSelected, 2);
      expect(cubit.select(_bob), isTrue);
      expect(cubit.select(_ewa), isTrue);
      expect(cubit.state.canSelectMore, isFalse);
      expect(cubit.select(_ola), isFalse);
      expect(cubit.state.selected, [_bob, _ewa]);
      cubit.deselect(_bob.id);
      expect(cubit.select(_ola), isTrue);
      expect(cubit.state.selected, [_ewa, _ola]);
    });

    test('domyślny limit serwera: 8 osób łącznie ze mną', () async {
      final cubit = await build();
      expect(cubit.state.maxSelected, 7);
    });

    test(
      'siebie ani osoby bez loginu nie da się wybrać; powtórka nic nie zmienia',
      () async {
        final cubit = await build();
        expect(cubit.select(_meRef), isFalse);
        expect(cubit.select(_noLogin), isFalse);
        expect(cubit.select(_bob), isTrue);
        expect(cubit.select(_bob), isTrue);
        expect(cubit.state.selected, [_bob]);
        expect(cubit.state.isSelected(_bob.id), isTrue);
        expect(cubit.toggle(_bob), isTrue);
        expect(cubit.state.selected, isEmpty);
        expect(cubit.toggle(_ewa), isTrue);
        expect(cubit.state.selected, [_ewa]);
      },
    );

    test('wybór zostaje przy zmianie zapytania', () async {
      final cubit = await build();
      cubit
        ..select(_bob)
        ..search('ewa')
        ..search('');
      expect(cubit.state.selected, [_bob]);
    });
  });

  group('otwieranie rozmowy', () {
    test('wybrane osoby: rid do przejścia; podwójne naciśnięcie raz', () async {
      final cubit = await build();
      cubit
        ..select(_bob)
        ..select(_ewa);
      final first = cubit.openSelected();
      final second = cubit.openSelected();
      expect(cubit.state.opening, isTrue);
      expect(await second, const OpenDirectIgnored());
      expect(cubit.openWith(_ola), completion(const OpenDirectIgnored()));
      rooms.pending!.complete('rGroup');
      expect(await first, const OpenDirectDone('rGroup'));
      expect(rooms.opened, [
        ['bob', 'ewa'],
      ]);
      expect(cubit.state.opening, isFalse);
    });

    test('jedna osoba z listy: rozmowa jeden na jeden', () async {
      final cubit = await build();
      final result = cubit.openWith(_bob);
      rooms.pending!.complete('rBob');
      expect(await result, const OpenDirectDone('rBob'));
      expect(rooms.opened, [
        ['bob'],
      ]);
    });

    test('błąd: powód i można spróbować ponownie', () async {
      final cubit = await build();
      cubit.select(_bob);
      final result = cubit.openSelected();
      rooms.pending!.completeError(
        const RcApiException(
          'x',
          code: 'error-direct-message-max-user-exceeded',
        ),
      );
      expect(
        await result,
        const OpenDirectFailed(
          Failure(
            FailureKind.server,
            code: 'error-direct-message-max-user-exceeded',
          ),
        ),
      );
      expect(cubit.state.opening, isFalse);
      final again = cubit.openSelected();
      rooms.pending!.complete('rBob');
      expect(await again, const OpenDirectDone('rBob'));
      expect(rooms.opened, hasLength(2));
    });

    test('nikogo nie wybrano albo osoba bez loginu: nic', () async {
      final cubit = await build();
      expect(await cubit.openSelected(), const OpenDirectIgnored());
      expect(await cubit.openWith(_noLogin), const OpenDirectIgnored());
      expect(rooms.opened, isEmpty);
    });
  });

  test('po zamknięciu opóźnione zapytanie nie idzie do serwera', () async {
    final cubit = await build();
    cubit.search('bob');
    await cubit.close();
    clock.advance(const Duration(seconds: 1));
    expect(queries, isEmpty);
  });

  test('odpowiedź po zamknięciu nie zmienia stanu', () async {
    final cubit = await build();
    await type(cubit, 'bob');
    final before = cubit.state;
    await cubit.close();
    await answer(0, _found(users: [_bob]));
    expect(cubit.state, before);
  });
}
