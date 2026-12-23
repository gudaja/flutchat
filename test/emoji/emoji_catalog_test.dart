import 'dart:async';

import 'package:flutchat/src/emoji/emoji_catalog.dart';
import 'package:flutchat/src/emoji/emoji_catalog_cubit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';

import '../helpers/media_fakes.dart';

Uri _url(CustomEmoji emoji) => Uri.parse(
  'https://chat.example.com/emoji-custom/${emoji.name}.${emoji.extension}',
);

const _parrot = CustomEmoji(
  id: 'E1',
  name: 'parrot',
  aliases: ['papuga'],
  extension: 'gif',
);

/// Własne emoji o kodzie zajętym przez Unicode.
const _smile = CustomEmoji(id: 'E2', name: 'smile', extension: 'png');

void main() {
  final catalog = EmojiCatalog(
    custom: const [_smile, _parrot],
    recent: const ['thumbsup', 'nieznane', 'parrot'],
    imageUrl: _url,
  );

  group('EmojiCatalog', () {
    test('kod → znak Unicode, z dwukropkami i bez', () {
      final glyph = catalog.resolve(':thumbsup:')! as UnicodeEmojiGlyph;
      expect(glyph.char, '👍');
      expect(glyph.shortcode, ':thumbsup:');
      expect(catalog.charOf('heart'), '❤️');
      expect(catalog.resolve('+1'), isA<UnicodeEmojiGlyph>());
      expect(catalog.resolve('nie_ma_takiego'), isNull);
      expect(catalog.resolve('::'), isNull);
    });

    test('kod → obrazek własnego emoji; alias wskazuje to samo emoji', () {
      final glyph = catalog.resolve('papuga')! as CustomEmojiGlyph;
      expect(glyph.emoji, _parrot);
      expect(glyph.code, 'papuga');
      expect(glyph.url.path, '/emoji-custom/parrot.gif');
    });

    test('własne emoji serwera ma pierwszeństwo przy tym samym kodzie', () {
      expect(catalog.resolve(':smile:'), isA<CustomEmojiGlyph>());
      expect(catalog.charOf('smile'), isNull);
      expect(EmojiCatalog.unicodeOnly.charOf('smile'), '😄');
      // Bez adresów obrazków (np. przed złożeniem konta) zostaje Unicode.
      expect(
        EmojiCatalog(custom: const [_smile]).resolve('smile'),
        isA<UnicodeEmojiGlyph>(),
      );
    });

    test('znak → kod, także bez selektora wyglądu', () {
      expect(catalog.codeOf('👍'), 'thumbsup');
      expect(catalog.codeOf('❤'), 'heart');
      expect(catalog.codeOf('a'), isNull);
    });

    test(
      'wyszukiwanie: dokładny, początek, słowo, środek; ostatnio używane wyżej',
      () {
        final results = catalog.search('par', limit: 100);
        expect(results.first, isA<CustomEmojiGlyph>());
        expect(results.first.code, 'parrot');
        final codes = catalog.search('heart').map((g) => g.code).toList();
        expect(codes.first, 'heart');
        final firstContainsOnly = codes.indexWhere(
          (c) => !c.startsWith('heart') && !c.contains('_heart'),
        );
        final lastPrefix = codes.lastIndexWhere((c) => c.startsWith('heart'));
        if (firstContainsOnly >= 0) {
          expect(lastPrefix, lessThan(firstContainsOnly));
        }
        // Każde emoji raz, mimo wielu pasujących kodów.
        final thumbs = catalog.search('thumbsup');
        expect(
          thumbs.whereType<UnicodeEmojiGlyph>().where((g) => g.char == '👍'),
          hasLength(1),
        );
        expect(catalog.search('thumb').first.code, 'thumbsup');
        expect(catalog.search(':SMI:').first, isA<CustomEmojiGlyph>());
        expect(catalog.search(''), isEmpty);
        expect(catalog.search('a', limit: 5), hasLength(5));
      },
    );

    test('znak, którego pierwszy kod zajmuje własne emoji, ma kod kolejny', () {
      // 😆 ma kody `laughing` i `satisfied`; `laughing` należy do własnego emoji.
      const laughing = CustomEmoji(
        id: 'E3',
        name: 'laughing',
        extension: 'png',
      );
      final shadowed = EmojiCatalog(custom: const [laughing], imageUrl: _url);
      final found = shadowed
          .search('satisfied')
          .whereType<UnicodeEmojiGlyph>()
          .singleWhere((g) => g.char == '😆');
      expect(found.code, 'satisfied');
      expect(found.shortcode, ':satisfied:');
      // Niezmiennik: kod glifu prowadzi z powrotem do tego samego glifu.
      expect(shadowed.resolve(found.code), found);
      expect(shadowed.codeOf('😆'), 'satisfied');
      expect(shadowed.resolve('laughing'), isA<CustomEmojiGlyph>());
      expect(shadowed.withUsed(found.code).recent.first, found);

      // Wszystkie kody zajęte: znaku nie da się wskazać kodem.
      const both = CustomEmoji(
        id: 'E4',
        name: 'laughing',
        aliases: ['satisfied'],
        extension: 'png',
      );
      final all = EmojiCatalog(custom: const [both], imageUrl: _url);
      expect(all.codeOf('😆'), isNull);
      expect(
        all.search('laugh').whereType<UnicodeEmojiGlyph>().map((g) => g.char),
        isNot(contains('😆')),
      );
    });

    test('każdy glif wyszukiwania wraca przez resolve do siebie', () {
      const laughing = CustomEmoji(
        id: 'E3',
        name: 'laughing',
        extension: 'png',
      );
      final shadowed = EmojiCatalog(
        custom: const [laughing, _smile, _parrot],
        imageUrl: _url,
      );
      for (final query in ['a', 'e', 'smile', 'laugh', 'heart', 'thumb']) {
        for (final glyph in shadowed.search(query, limit: 500)) {
          expect(shadowed.resolve(glyph.code), glyph, reason: glyph.code);
        }
      }
    });

    test('adresy obrazków tylko dla pasujących emoji i raz na katalog', () {
      var urls = 0;
      final many = EmojiCatalog(
        custom: [
          for (var i = 0; i < 300; i++)
            CustomEmoji(
              id: 'C$i',
              name: 'wlasne_$i',
              aliases: ['alias_$i'],
              extension: 'png',
            ),
        ],
        imageUrl: (emoji) {
          urls++;
          return _url(emoji);
        },
      );
      expect(many.search('zzz_nic_nie_pasuje'), isEmpty);
      expect(urls, 0);
      expect(many.search('wlasne_12'), hasLength(11));
      expect(urls, 11);
      urls = 0;
      expect(many.customGlyphs, hasLength(300));
      expect(many.customGlyphs, hasLength(300));
      expect(urls, 300);
    });

    test('ostatnio używane: tylko istniejące, nowe na początku, bez powtórzeń, z limitem', () {
      expect(catalog.recent.map((g) => g.code), ['thumbsup', 'parrot']);
      final used = catalog.withUsed(':parrot:').withUsed('smile');
      expect(used.recentCodes, ['smile', 'parrot', 'thumbsup', 'nieznane']);
      var many = EmojiCatalog.unicodeOnly;
      for (var i = 0; i < 40; i++) {
        many = many.withUsed('kod$i');
      }
      expect(many.recentCodes, hasLength(EmojiCatalog.maxRecent));
      expect(many.recentCodes.first, 'kod39');
    });
  });

  group('EmojiCatalogCubit', () {
    test('własne emoji na żywo i ostatnio używane z repozytorium', () async {
      final repository = FakeEmojiRepository(recent: ['heart']);
      final cubit = EmojiCatalogCubit(repository, imageUrl: _url);
      await Future<void>.delayed(Duration.zero);
      expect(cubit.state.recentCodes, ['heart']);
      repository.setCustom(const [_parrot]);
      await Future<void>.delayed(Duration.zero);
      expect(cubit.state.resolve('parrot'), isA<CustomEmojiGlyph>());

      cubit.markUsed(':parrot:');
      expect(cubit.state.recentCodes, ['parrot', 'heart']);
      expect(repository.saved.last, ['parrot', 'heart']);

      await cubit.refresh();
      expect(repository.refreshes, 1);
      await cubit.close();
    });

    test('użycie przed wczytaniem nie gubi zapamiętanych', () async {
      final repository = FakeEmojiRepository(recent: ['heart', 'smile'])
        ..recentGate = Completer<void>();
      final cubit = EmojiCatalogCubit(repository, imageUrl: _url);
      cubit.markUsed('thumbsup');
      expect(repository.saved, isEmpty);
      repository.recentGate!.complete();
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      expect(cubit.state.recentCodes, ['thumbsup', 'heart', 'smile']);
      expect(repository.saved.single, ['thumbsup', 'heart', 'smile']);
      await cubit.close();
    });
  });
}
