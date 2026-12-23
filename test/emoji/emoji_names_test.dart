import 'package:flutchat/src/emoji/emoji_catalog.dart';
import 'package:flutchat/src/emoji/emoji_name_table.dart';
import 'package:flutchat/src/emoji/emoji_names.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/emoji.dart';
import 'package:rc_core/rc_core.dart';

import 'emoji_names_fakes.dart';

Uri _url(CustomEmoji emoji) =>
    Uri.parse('https://chat.example.com/emoji-custom/${emoji.name}.png');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final pl = EmojiNameTable.parse(emojiNamesAsset('pl'));
  final en = EmojiNameTable.parse(emojiNamesAsset('en'));

  group('EmojiNameTable', () {
    test('wiersze, warianty skóry po ~ i bez znaczenia U+FE0F', () {
      final table = EmojiNameTable.parse(
        '👋\tmachająca dłoń\n'
        '👋🏻\t~karnacja jasna\n'
        '❤️\tczerwone serce\n'
        'zły wiersz\n',
      );
      expect(table.nameOf('👋'), 'machająca dłoń');
      expect(table.nameOf('👋🏻'), 'machająca dłoń: karnacja jasna');
      expect(table.nameOf('❤'), 'czerwone serce');
      expect(table.nameOf('❤️'), 'czerwone serce');
      expect(table.nameOf('🙂'), isNull);
      expect(table.foldedNameOf('👋🏻'), 'machajaca dlon: karnacja jasna');
    });

    test('zasoby mają nazwę każdego emoji z tabeli, także wariantów skóry', () {
      for (final emoji in [
        for (final e in EmojiTable.all) ...[e, ...e.tones],
      ]) {
        expect(pl.nameOf(emoji.char), isNotNull, reason: emoji.toString());
        expect(en.nameOf(emoji.char), isNotNull, reason: emoji.toString());
      }
      expect(pl.nameOf('👍'), 'kciuk w górę');
      expect(en.nameOf('👍'), 'thumbs up');
      expect(pl.nameOf('👋🏿'), 'machająca dłoń: karnacja ciemna');
      expect(en.nameOf('👋🏿'), 'waving hand: dark skin tone');
    });

    test('porównanie bez wielkości liter i polskich znaków', () {
      expect(foldEmojiQuery('Źdźbło ŻÓŁW ąćęłńóśź'), 'zdzblo zolw acelnosz');
    });
  });

  group('EmojiNames: wczytanie przy pierwszej potrzebie', () {
    test('nic nie czyta zasobu, zanim ktoś zapyta o nazwę', () async {
      final bundle = FakeEmojiNamesBundle.real();
      final names = EmojiNames(bundle: bundle);
      var notified = 0;
      names.addListener(() => notified++);
      // Szukanie bez nazw i tabela emoji nie dotykają zasobu.
      EmojiCatalog().search('usmiech');
      EmojiTable.byCode('thumbsup');
      expect(bundle.requests, isEmpty);

      expect(names.nameOf('👍', 'pl'), isNull);
      expect(names.nameOfCode(':thumbsup:', 'pl'), isNull);
      expect(bundle.requests, ['assets/emoji/names_pl.txt']);
      await pumpEventQueue();

      expect(notified, 1);
      expect(names.nameOf('👍', 'pl'), 'kciuk w górę');
      expect(names.nameOfCode(':thumbsup:', 'pl'), 'kciuk w górę');
      expect(names.nameOfCode('wave_tone1', 'pl'), contains('karnacja jasna'));
      expect(bundle.requests, hasLength(1));
    });

    test('angielskie dla każdego języka poza polskim', () async {
      final bundle = FakeEmojiNamesBundle.real();
      final names = EmojiNames(bundle: bundle);
      expect(emojiNamesLanguage('pl'), 'pl');
      expect(emojiNamesLanguage('pl_PL'), 'pl');
      expect(emojiNamesLanguage('de'), 'en');
      expect(emojiNamesLanguage('en_US'), 'en');
      names.nameOf('👍', 'de');
      await pumpEventQueue();
      expect(bundle.requests, ['assets/emoji/names_en.txt']);
      expect(names.nameOf('👍', 'en_US'), 'thumbs up');
      // Polski interfejs szuka po nazwie polskiej i angielskiej.
      expect(names.searchTables('pl'), hasLength(1));
      await pumpEventQueue();
      expect(names.searchTables('pl'), hasLength(2));
      expect(names.searchTables('en'), hasLength(1));
    });

    test(
      'własne emoji serwera o kodzie znaku Unicode zostaje bez nazwy',
      () async {
        final names = EmojiNames(bundle: FakeEmojiNamesBundle.real());
        await names.load('pl');
        final catalog = EmojiCatalog(
          custom: const [
            CustomEmoji(id: 'E1', name: 'smile', extension: 'png'),
          ],
          imageUrl: _url,
        );
        expect(names.nameOfCode(':smile:', 'pl'), startsWith('uśmiechnięta'));
        expect(names.nameOfCode(':smile:', 'pl', catalog: catalog), isNull);
        expect(
          names.nameOfCode(':grinning:', 'pl', catalog: catalog),
          isNotNull,
        );
      },
    );

    test('bez zasobu zostają kody i nie ma drugiej próby', () async {
      final bundle = FakeEmojiNamesBundle();
      final names = EmojiNames(bundle: bundle);
      expect(names.nameOf('👍', 'pl'), isNull);
      await pumpEventQueue();
      expect(names.nameOf('👍', 'pl'), isNull);
      expect(bundle.requests, hasLength(1));
    });

    test('zasób jest w paczce aplikacji', () async {
      final table = await EmojiNames().load('pl');
      expect(table.nameOf('👍'), 'kciuk w górę');
    });
  });

  group('szukanie po nazwie', () {
    final catalog = EmojiCatalog();
    List<String> chars(List<EmojiGlyph> found) => [
      for (final glyph in found) (glyph as UnicodeEmojiGlyph).char,
    ];

    test('po polskiej nazwie bez polskich znaków i wielkości liter', () {
      expect(catalog.search('usmiech'), isEmpty);
      final found = chars(catalog.search('usmiech', names: [pl]));
      expect(found, containsAll(['😀', '😃', '😄', '🙂']));
      expect(chars(catalog.search('UŚMIECH', names: [pl])), found);
      expect(chars(catalog.search('kciuk w gore', names: [pl])).first, '👍');
      expect(chars(catalog.search('machajaca', names: [pl])), ['👋']);
    });

    test('najpierw dopasowania kodu, jak bez nazw, potem nazwy', () {
      final codes = catalog.search('heart', limit: 500);
      final both = catalog.search('heart', limit: 500, names: [pl, en]);
      expect(both.take(codes.length), codes);
      expect(both.length, greaterThan(codes.length));

      // Nazwa zaczynająca się od zapytania przed tą, w której jest dalsze słowo,
      // choć 💖 stoi w tabeli wcześniej.
      final ranked = chars(catalog.search('serce', limit: 500, names: [pl]));
      expect(ranked.indexOf('❤️‍🔥'), lessThan(ranked.indexOf('💖')));
      expect(ranked, contains('💖'));
    });

    test('po angielskiej nazwie, której nie ma w kodach', () {
      expect(catalog.search('waving hand'), isEmpty);
      expect(chars(catalog.search('waving hand', names: [pl, en])), ['👋']);
    });
  });
}
