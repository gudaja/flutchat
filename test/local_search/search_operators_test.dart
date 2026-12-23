import 'package:flutchat/src/local_search/search_operators.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const today = (year: 2026, month: 12, day: 23);
  ParsedSearch parse(String text) => parseSearch(text, today: today);

  group('operatory szukania', () {
    test('zwykły tekst zostaje tekstem, frazy w swoim cudzysłowie', () {
      final p = parse('  raport "Łódź Kaliska"  „dwa słowa” ');
      expect(p.text, 'raport "Łódź Kaliska" „dwa słowa”');
      expect(p.excluded, isEmpty);
      expect(p.author, isNull);
      expect(p.isEmpty, isFalse);
    });

    test('obie wersje językowe i nazwy bez ogonków', () {
      for (final (pl, en) in [
        ('od:anna', 'from:anna'),
        ('w:general', 'in:general'),
        ('ma:plik', 'has:file'),
        ('ma:link', 'has:link'),
        ('przed:2026-12-01', 'before:2026-12-01'),
        ('po:2026-12-01', 'after:2026-12-01'),
        ('przypięte:', 'is:pinned'),
      ]) {
        final a = parse(pl);
        final b = parse(en);
        expect(a.tokens.single.operator, b.tokens.single.operator, reason: pl);
        expect(a.tokens.single.complete, isTrue, reason: pl);
        expect(b.tokens.single.complete, isTrue, reason: en);
        expect(a.text, isEmpty);
      }
      expect(parse('PRZYPIETE:').pinned, isTrue);
      expect(parse('Jest:Przypięte').pinned, isTrue);
      expect(parse('OD:Anna').author, 'Anna');
      expect(parse('has:plik').hasFile, isTrue);
      expect(parse('ma:file').hasFile, isTrue);
    });

    test('osoba i pokój: @, #, nazwy ze spacją w cudzysłowie', () {
      final p = parse('od:@anna w:#general raport');
      expect(p.author, 'anna');
      expect(p.room, 'general');
      expect(p.text, 'raport');

      final q = parse('from:"Anna Nowak" in:„zespół projektowy” x');
      expect(q.author, 'Anna Nowak');
      expect(q.room, 'zespół projektowy');
      expect(q.text, 'x');
    });

    test('ostatnia osoba i pokój wygrywają', () {
      final p = parse('od:anna od:ewa w:a in:b');
      expect(p.author, 'ewa');
      expect(p.room, 'b');
    });

    test(
      'wykluczenia: słowo i fraza; sam minus i myślnik w słowie to tekst',
      () {
        final p = parse('raport -szkic -"stara wersja" e-mail - --x');
        expect(p.text, 'raport e-mail - --x');
        expect(p.excluded, ['szkic', 'stara wersja']);
        // Minus przed operatorem to wykluczenie tekstu, a nie operator.
        expect(parse('-od:anna').excluded, ['od:anna']);
        expect(parse('-od:anna').author, isNull);
        // Same wykluczenia też są zapytaniem.
        expect(parse('-szkic').isEmpty, isFalse);
      },
    );

    test('nieznany operator i zwykłe dwukropki są tekstem', () {
      final p = parse('foo:bar https://example.com 12:30 ma:kota is:open');
      expect(p.tokens.every((t) => t.isText), isTrue);
      expect(p.text, 'foo:bar https://example.com 12:30 ma:kota is:open');
      expect(parse(':x').text, ':x');
      expect(parse('przed:jutro').text, 'przed:jutro');
      expect(parse('przypięte:nie').text, 'przypięte:nie');
    });

    test('niepełny operator nie zmienia wyników i nie jest tekstem', () {
      for (final text in [
        'od:',
        'w:',
        'from:"Anna',
        'ma:',
        'ma:pl',
        'has:li',
        'is:',
        'is:pin',
        'przed:',
        'przed:2026-1',
        'po:12.1',
        'before:2026-13-01',
        'after:31.02.2026',
        'po:wczo',
        'przypięte:t',
      ]) {
        final p = parse(text);
        expect(p.isEmpty, isTrue, reason: text);
        expect(p.text, isEmpty, reason: text);
        expect(p.tokens.single.complete, isFalse, reason: text);
        expect(p.tokens.single.isText, isFalse, reason: text);
      }
      // Niepełny obok tekstu: szuka tylko tekstu.
      final p = parse('raport od:');
      expect(p.text, 'raport');
      expect(p.author, isNull);
      expect(p.isEmpty, isFalse);
    });

    test('daty: ISO, dzień-miesiąc-rok, dziś i wczoraj; najwęższy zakres', () {
      expect(parse('przed:2026-03-05').before, (year: 2026, month: 3, day: 5));
      expect(parse('przed:5.3.2026').before, (year: 2026, month: 3, day: 5));
      expect(parse('before:05-03-2026').before, (year: 2026, month: 3, day: 5));
      expect(parse('after:5/3/2026').after, (year: 2026, month: 3, day: 5));
      expect(parse('po:dziś').after, today);
      expect(parse('po:Dzisiaj').after, today);
      expect(parse('before:yesterday').before, (
        year: 2026,
        month: 12,
        day: 22,
      ));
      expect(parseSearchDay('wczoraj', today: (year: 2026, month: 1, day: 1)), (
        year: 2025,
        month: 12,
        day: 31,
      ));
      expect(parse('przed:2026-02-29').before, isNull);
      expect(parse('przed:2024-02-29').before, (year: 2024, month: 2, day: 29));
      expect(parse('przed:1969-12-31').before, isNull);
      // Rozdzielacze muszą być takie same.
      expect(parse('przed:5.3-2026').before, isNull);

      final p = parse(
        'przed:2026-05-01 przed:2026-04-01 po:2026-01-01 po:2026-02-01',
      );
      expect(p.before, (year: 2026, month: 4, day: 1));
      expect(p.after, (year: 2026, month: 2, day: 1));
    });

    test('położenia fragmentów i fragment pod kursorem', () {
      const text = 'raport od:"Anna N';
      final p = parse(text);
      expect(p.tokens, hasLength(2));
      final op = p.tokens[1];
      expect(op.operator, SearchOperator.author);
      expect(op.complete, isFalse);
      expect(op.value, 'Anna N');
      expect((op.start, op.end), (7, text.length));
      expect(p.tokenAt(text.length), same(op));
      expect(p.tokenAt(3), same(p.tokens.first));
      expect(parse('a  b').tokenAt(2), isNull);
    });

    test('usuwanie operatorów z tekstu (wybór w filtrze)', () {
      final p = parse('raport od:anna  w:general -szkic od:"Ewa K" ma:plik');
      expect(
        p.without({SearchOperator.author}),
        'raport w:general -szkic ma:plik',
      );
      expect(
        p.without({SearchOperator.room, SearchOperator.hasFile}),
        'raport od:anna -szkic od:"Ewa K"',
      );
      expect(p.without({SearchOperator.pinned}), p.source);
    });

    test('tekst operatora do wstawienia: spacje i cudzysłowy', () {
      expect(searchOperatorText('od', 'anna'), 'od:anna');
      expect(searchOperatorText('od', 'Anna Nowak'), 'od:"Anna Nowak"');
      expect(searchOperatorText('w', 'a"b c'), 'w:«a"b c»');
      for (final value in ['anna', 'Anna Nowak', 'a"b c', 'x„y']) {
        final p = parse(searchOperatorText('od', value));
        expect(p.author, value, reason: value);
      }
    });

    test('dziwne wejście nie rzuca', () {
      for (final text in [
        '',
        '   ',
        '"',
        '-',
        '-"',
        'od:"',
        '::::',
        '„”“«»',
        'od:\u0000',
        'w:#',
        'od:@',
        '😀 -😀 od:😀',
        'a' * 5000,
      ]) {
        expect(() => parse(text), returnsNormally, reason: text);
      }
      expect(parse('w:#').room, isNull);
      expect(parse('od:@').author, isNull);
      expect(parse('😀 -😀 od:😀').author, '😀');
    });
  });
}
