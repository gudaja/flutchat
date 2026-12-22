import 'package:flutchat/src/app/failures.dart';
import 'package:flutchat/src/directory/directory_search_cubit.dart';
import 'package:flutchat/src/directory/directory_texts.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';

import '../helpers/fakes.dart';
import '../room/text/helpers.dart';

void main() {
  final someRoom = testRoom('r1', 'general');

  group('tekst w miejscu wyników', () {
    test('pusty, szukam, brak wyników, błąd', () {
      expect(
        directoryStatusText(pl, const DirectorySearchState()),
        'Wpisz nazwę osoby lub pokoju.',
      );
      expect(
        directoryStatusText(
          pl,
          const DirectorySearchState(
            query: 'x',
            status: DirectorySearchStatus.searching,
          ),
        ),
        'Szukam…',
      );
      expect(
        directoryStatusText(
          pl,
          const DirectorySearchState(
            query: 'xyz',
            status: DirectorySearchStatus.ready,
          ),
        ),
        'Brak wyników dla „xyz”.',
      );
      expect(
        directoryStatusText(
          en,
          const DirectorySearchState(
            query: 'xyz',
            status: DirectorySearchStatus.failed,
            failure: Failure(FailureKind.network),
          ),
        ),
        startsWith('Search failed. '),
      );
    });

    test('są wyniki: brak tekstu, także w trakcie szukania', () {
      for (final status in [
        DirectorySearchStatus.searching,
        DirectorySearchStatus.ready,
      ]) {
        expect(
          directoryStatusText(
            pl,
            DirectorySearchState(
              query: 'g',
              status: status,
              myRooms: [someRoom],
            ),
          ),
          isNull,
        );
      }
    });

    test('błąd przy lokalnych trafieniach też ma tekst', () {
      expect(
        directoryStatusText(
          pl,
          DirectorySearchState(
            query: 'g',
            status: DirectorySearchStatus.failed,
            myRooms: [someRoom],
            failure: const Failure(FailureKind.network),
          ),
        ),
        startsWith('Nie udało się wyszukać. '),
      );
    });
  });

  test('liczba wybranych osób: odmiana po polsku', () {
    String? selected(int count) => directorySelectionText(
      pl,
      DirectorySearchState(
        selected: [
          for (var i = 0; i < count; i++) UserRef(id: '$i', username: 'u$i'),
        ],
        maxSelected: 30,
      ),
    );
    expect(selected(0), isNull);
    expect(selected(1), 'Wybrano 1 osobę');
    expect(selected(2), 'Wybrano 2 osoby');
    expect(selected(5), 'Wybrano 5 osób');
    expect(selected(12), 'Wybrano 12 osób');
    expect(selected(22), 'Wybrano 22 osoby');
    expect(
      directorySelectionText(
        en,
        const DirectorySearchState(selected: [UserRef(id: '1')]),
      ),
      '1 person selected',
    );
  });

  test('limit i błąd otwierania', () {
    expect(
      directoryLimitText(pl, const DirectorySearchState()),
      'Rozmowa grupowa może mieć oprócz Ciebie najwyżej 7 osób.',
    );
    expect(
      directoryLimitText(pl, const DirectorySearchState(maxSelected: 3)),
      endsWith('najwyżej 3 osoby.'),
    );
    expect(
      directoryOpenFailureText(
        pl,
        const Failure(
          FailureKind.server,
          code: 'error-direct-message-max-user-exceeded',
        ),
        maxSelected: 7,
      ),
      'Rozmowa grupowa może mieć oprócz Ciebie najwyżej 7 osób.',
    );
    expect(
      directoryOpenFailureText(
        pl,
        const Failure(FailureKind.forbidden),
        maxSelected: 7,
      ),
      'Nie udało się otworzyć rozmowy. Brak uprawnień do tej operacji.',
    );
  });
}
