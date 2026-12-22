import 'package:rc_core/emoji.dart';
import 'package:test/test.dart';

void main() {
  test('zamienia kody oryginalnego klienta na znaki', () {
    const expected = {
      'thumbsup': '👍',
      '+1': '👍',
      'smile': '😄',
      'heart': '❤️',
      'slight_smile': '🙂',
      'tada': '🎉',
      'rocket': '🚀',
      'flag_pl': '🇵🇱',
      'thumbsup_tone3': '👍🏽',
      'man_technologist_tone2': '👨🏼‍💻',
      'om': '🇴🇲',
      'e-mail': '📧',
    };
    expect({
      for (final code in expected.keys) code: EmojiTable.charOf(code),
    }, expected);
  });

  test('nieznany kod daje null', () {
    for (final code in ['', 'parrot_dance', ':smile:', 'Smile']) {
      expect(EmojiTable.charOf(code), isNull, reason: code);
    }
  });

  test('znak wraca na kod, który zna serwer', () {
    expect(EmojiTable.byChar('👍')?.code, 'thumbsup');
    expect(EmojiTable.byChar('🎉')?.code, 'tada');
    // Z selektorem wyglądu i bez niego.
    expect(EmojiTable.byChar('❤️')?.code, 'heart');
    expect(EmojiTable.byChar('❤')?.code, 'heart');
    expect(EmojiTable.byChar('a'), isNull);
  });

  test('tabela jest kompletna i spójna', () {
    expect(EmojiTable.all.length, greaterThan(1900));
    expect(EmojiTable.all.map((e) => e.group).toSet(), {
      ...EmojiGroup.values,
      null,
    });
    for (final emoji in [
      for (final emoji in EmojiTable.all) ...[emoji, ...emoji.tones],
    ]) {
      expect(emoji.codes, isNotEmpty, reason: '$emoji');
      expect(EmojiTable.charOf(emoji.code), emoji.char, reason: '$emoji');
      expect(EmojiTable.byChar(emoji.char)?.char, emoji.char, reason: '$emoji');
    }
  });

  test('warianty koloru skóry są przy swoim emoji', () {
    final wave = EmojiTable.byCode('wave')!;
    expect(wave.group, EmojiGroup.people);
    expect(wave.tones.map((e) => e.code), [
      for (var i = 1; i <= 5; i++) 'wave_tone$i',
    ]);
    expect(EmojiTable.byCode('smile')!.tones, isEmpty);
  });
}
