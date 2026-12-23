import 'dart:async';

import 'package:flutchat/src/emoji/emoji_catalog.dart';
import 'package:flutchat/src/emoji/emoji_name_table.dart';
import 'package:flutchat/src/room/composer/suggestions.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';

import '../../emoji/emoji_names_fakes.dart';
import '../../helpers/fakes.dart';
import '../fakes.dart';

typedef _Found = ({List<UserRef> users, List<Room> rooms});

TextEditingValue _typed(String text, [int? cursor]) => TextEditingValue(
  text: text,
  selection: TextSelection.collapsed(offset: cursor ?? text.length),
);

void main() {
  late List<String> queries;
  late Map<String, Completer<_Found>> pending;
  late Set<String> allowed;
  late List<UserRef> authors;

  SuggestionsCubit cubit({List<RoomEntry> rooms = const []}) =>
      SuggestionsCubit(
        spotlight: (query) {
          queries.add(query);
          return (pending[query] = Completer<_Found>()).future;
        },
        recentAuthors: () => authors,
        myRooms: () async => rooms,
        emoji: EmojiCatalog.new,
        canMention: allowed.contains,
        me: me.username,
      );

  setUp(() {
    queries = [];
    pending = {};
    allowed = {};
    authors = [bob, me, ewa];
  });

  List<String> texts(SuggestionsCubit c) => [
    for (final item in c.state.items) item.insertText,
  ];

  test(
    '@: autorzy widocznych wiadomości bez siebie, @all/@here z uprawnieniem',
    () {
      final c = cubit()..update(_typed('cześć @'));
      expect(c.state.trigger, '@');
      expect(texts(c), ['@bob', '@ewa']);
      expect(c.state.items.first, const UserSuggestion(bob, recent: true));

      allowed.add('here');
      c
        ..update(_typed('cześć '))
        ..update(_typed('cześć @'));
      expect(texts(c), ['@bob', '@ewa', '@here']);

      c.update(_typed('cześć @E'));
      expect(texts(c), [
        '@ewa',
      ], reason: 'bez wielkości liter, też po nazwisku');
      c.update(_typed('cześć @Lis'));
      expect(texts(c), ['@ewa']);
    },
  );

  test(
    'bez podpowiedzi w środku słowa, po spacji i dla „:” krótszego niż 2',
    () {
      final c = cubit();
      for (final text in ['a@b', 'mail@', '@bob ', ':s', 'godz. 10:30', '']) {
        c.update(_typed(text));
        expect(c.state.trigger, isNull, reason: text);
      }
      c.update(_typed(':sm'));
      expect(c.state.trigger, ':');
      expect(texts(c), contains(':smile:'));
      // Kursor w środku: liczy się tekst przed nim.
      c.update(_typed('@bo reszta', 3));
      expect(c.state.query, 'bo');
      expect(texts(c), ['@bob']);
    },
  );

  testWidgets('serwer po opóźnieniu, jedno zapytanie przy szybkim pisaniu', (
    tester,
  ) async {
    {
      final c = cubit()..update(_typed('@o'));
      await tester.pump(const Duration(milliseconds: 200));
      c.update(_typed('@ol'));
      await tester.pump(const Duration(milliseconds: 200));
      expect(queries, isEmpty);
      await tester.pump(const Duration(milliseconds: 100));
      expect(queries, ['@ol']);
      pending['@ol']!.complete((
        users: [const UserRef(id: 'uOla', username: 'ola', name: 'Ola')],
        rooms: const <Room>[],
      ));
      await tester.pump();
      expect(texts(c), ['@ola']);
      expect(c.state.items.single, isA<UserSuggestion>());
    }
  });

  testWidgets('spóźniona odpowiedź na starsze zapytanie jest odrzucana', (
    tester,
  ) async {
    {
      final c = cubit()..update(_typed('@a'));
      await tester.pump(const Duration(milliseconds: 300));
      c.update(_typed('@an'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(queries, ['@a', '@an']);
      pending['@an']!.complete((
        users: [const UserRef(id: 'u1', username: 'anka')],
        rooms: const <Room>[],
      ));
      await tester.pump();
      pending['@a']!.complete((
        users: [const UserRef(id: 'u2', username: 'adam')],
        rooms: const <Room>[],
      ));
      await tester.pump();
      expect(texts(c), ['@anka']);

      // Po zamknięciu listy też nic nie wraca.
      c.update(_typed('@x'));
      await tester.pump(const Duration(milliseconds: 300));
      c.update(_typed('koniec'));
      pending['@x']!.complete((
        users: [const UserRef(id: 'u3', username: 'xena')],
        rooms: const <Room>[],
      ));
      await tester.pump();
      expect(c.state.trigger, isNull);
      expect(c.state.items, isEmpty);
    }
  });

  testWidgets('błąd serwera zostawia podpowiedzi z urządzenia', (tester) async {
    {
      final c = cubit()..update(_typed('@b'));
      await tester.pump(const Duration(milliseconds: 300));
      pending['@b']!.completeError(const RcNetworkException('offline'));
      await tester.pump();
      expect(texts(c), ['@bob']);
    }
  });

  testWidgets(
    '#: moje kanały i grupy (bez rozmów bezpośrednich) i wyniki serwera',
    (tester) async {
      {
        final c = cubit(
          rooms: [
            testRoom('r1', 'general'),
            testRoom('r2', 'dev-team', type: RoomType.privateGroup),
            testRoom('d1', 'bob', type: RoomType.direct),
          ],
        )..update(_typed('#'));
        await tester.pump();
        expect(texts(c), ['#general', '#dev-team']);
        c.update(_typed('#de'));
        expect(texts(c), ['#dev-team']);
        await tester.pump(const Duration(milliseconds: 300));
        expect(queries, ['#de']);
        pending['#de']!.complete((
          users: const <UserRef>[],
          rooms: const [
            Room(id: 'r3', type: RoomType.channel, name: 'design'),
            Room(id: 'r2', type: RoomType.privateGroup, name: 'dev-team'),
          ],
        ));
        await tester.pump();
        expect(texts(c), ['#dev-team', '#design']);
      }
    },
  );

  test(
    'strzałki krążą, apply wstawia ze spacją, Esc zamyka do zmiany słowa',
    () {
      final c = cubit()..update(_typed('hej @', 5));
      expect(c.state.selected, 0);
      c.move(1);
      expect(c.state.current, const UserSuggestion(ewa, recent: true));
      c.move(1);
      expect(c.state.selected, 0, reason: 'za ostatnią wraca na początek');
      c.move(-1);
      expect(c.state.selected, 1);

      final value = c.apply(_typed('hej @ jutro', 5))!;
      expect(value.text, 'hej @ewa  jutro');
      expect(value.selection, const TextSelection.collapsed(offset: 9));
      expect(c.state.trigger, isNull);

      c.update(_typed('@b'));
      expect(c.state.isOpen, isTrue);
      c.dismiss();
      expect(c.state.isOpen, isFalse);
      c.update(_typed('@bo'));
      expect(c.state.isOpen, isFalse, reason: 'to samo słowo');
      c.update(_typed('@bo @'));
      expect(c.state.isOpen, isTrue, reason: 'nowe słowo');
    },
  );

  test(':nazwa emoji szuka też po nazwie; lista od nowa po wczytaniu nazw', () {
    var names = <EmojiNameTable>[];
    final loaded = ValueNotifier(0);
    addTearDown(loaded.dispose);
    final c = SuggestionsCubit(
      spotlight: (_) async => (users: <UserRef>[], rooms: <Room>[]),
      recentAuthors: () => const [],
      myRooms: () async => const [],
      emoji: EmojiCatalog.new,
      emojiNames: () => names,
      emojiNamesChanged: loaded,
      canMention: (_) => false,
      me: me.username,
    );
    addTearDown(c.close);

    c.update(_typed('hej :usmiech'));
    expect(c.state.trigger, ':');
    expect(c.state.items, isEmpty);

    names = [EmojiNameTable.parse(emojiNamesAsset('pl'))];
    loaded.value++;
    expect(texts(c).take(2), [':smiley:', ':smile:']);
    expect(texts(c), hasLength(SuggestionsCubit.limit));
  });
}
