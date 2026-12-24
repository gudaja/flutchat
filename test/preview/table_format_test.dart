import 'package:flutchat/src/preview/table/cell_format.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final pl = CellFormatter(
    TableLocale.of('pl', trueText: 'PRAWDA', falseText: 'FAŁSZ'),
  );
  final en = CellFormatter(
    TableLocale.of('en', trueText: 'TRUE', falseText: 'FALSE'),
  );
  const nbsp = '\u00A0';

  group('liczby', () {
    test('format ogólny', () {
      expect(pl.number(0, generalFormat), '0');
      expect(pl.number(42, generalFormat), '42');
      expect(pl.number(-3.5, generalFormat), '-3,5');
      expect(en.number(-3.5, generalFormat), '-3.5');
      expect(pl.number(0.1 + 0.2, generalFormat), '0,3');
      expect(pl.number(3.14159265358979, generalFormat), '3,141592654');
      expect(pl.number(123456789012, generalFormat), '1,23457E+11');
      expect(pl.number(1e-12, generalFormat), '1E-12');
      expect(pl.number(1234567, generalFormat), '1234567');
    });

    test('miejsca po przecinku, grupy, procenty, skala', () {
      expect(pl.number(1234.5, '0.00'), '1234,50');
      expect(pl.number(1234.5, '#,##0.00'), '1${nbsp}234,50');
      expect(en.number(1234567.891, '#,##0.00'), '1,234,567.89');
      expect(pl.number(-1234.5, '#,##0'), '-1${nbsp}235');
      expect(pl.number(0.125, '0%'), '13%');
      expect(pl.number(0.125, '0.00%'), '12,50%');
      expect(pl.number(0.5, '#.##'), ',5');
      expect(pl.number(2, '#.##'), '2,');
      expect(pl.number(1234567, '#,##0,"k"'), '1${nbsp}235k');
      expect(pl.number(5, '000'), '005');
      expect(pl.number(1.5, '0.0#'), '1,5');
      expect(pl.number(1.567, '0.0#'), '1,57');
    });

    test('sekcje: ujemne, zero, tekst', () {
      const code = '#,##0.00;[Red](#,##0.00);"zero";"tekst: "@';
      expect(pl.number(-5, code), '(5,00)');
      expect(pl.number(5, code), '5,00');
      expect(pl.number(0, code), 'zero');
      expect(pl.text('abc', code), 'tekst: abc');
      expect(pl.number(-1, '0;-0;;@'), '-1');
      expect(pl.number(0, '0;-0;;@'), '');
      expect(pl.number(150, '[>100]"duże";[<=100]0'), 'duże');
      expect(pl.number(50, '[>100]"duże";[<=100]0'), '50');
    });

    test('waluty', () {
      expect(pl.number(1234.5, '#,##0.00\\ "zł"'), '1${nbsp}234,50 zł');
      expect(pl.number(-2, '#,##0.00\\ "zł";\\-#,##0.00\\ "zł"'), '-2,00 zł');
      expect(en.number(1234.5, r'[$€-407] #,##0.00'), '€ 1,234.50');
      expect(en.number(-3, r'"$"#,##0_);\("$"#,##0\)'), r'($3)');
      expect(en.number(3, r'"$"#,##0_);\("$"#,##0\)'), r'$3 ');
    });

    test('notacja naukowa i ułamki', () {
      expect(pl.number(12345, '0.00E+00'), '1,23E+04');
      expect(en.number(0.00012, '0.0E+0'), '1.2E-4');
      expect(en.number(12345, '##0.0E+0'), '12.3E+3');
      expect(en.number(1.25, '# ?/?'), '1 1/4');
      expect(en.number(0.333, '?/??'), '1/3');
      expect(en.number(2.5, '# ?/8'), '2 4/8');
    });
  });

  group('daty i godziny', () {
    test('system 1900 z fikcyjnym 29 lutego', () {
      expect(pl.number(1, 'yyyy-mm-dd'), '1900-01-01');
      expect(pl.number(59, 'yyyy-mm-dd'), '1900-02-28');
      expect(pl.number(60, 'yyyy-mm-dd'), '1900-02-29');
      expect(pl.number(61, 'yyyy-mm-dd'), '1900-03-01');
      expect(pl.number(45296, 'yyyy-mm-dd'), '2024-01-05');
      expect(
        pl.number(45296.5729166667, 'yyyy-mm-dd hh:mm:ss'),
        '2024-01-05 13:45:00',
      );
    });

    test('system 1904', () {
      final mac = CellFormatter(pl.locale, dates: TableDates.excel1904);
      expect(mac.number(0, 'yyyy-mm-dd'), '1904-01-01');
      expect(mac.number(43834, 'yyyy-mm-dd'), '2024-01-05');
    });

    test('nazwy miesięcy i dni w języku interfejsu', () {
      expect(pl.number(45296, 'd mmmm yyyy'), '5 stycznia 2024');
      expect(pl.number(45296, 'mmmm yyyy'), 'styczeń 2024');
      expect(pl.number(45296, 'dddd'), 'piątek');
      expect(en.number(45296, 'ddd, mmm d'), 'Fri, Jan 5');
      expect(pl.number(45296, localeShortDateFormat), '5.01.2024');
      expect(en.number(45296, localeShortDateFormat), '1/5/2024');
      expect(
        en.number(45296.75, localeDateTimeFormat),
        '1/5/2024 6:00\u202FPM',
      );
    });

    test('godziny, AM/PM, czas narastający, ułamki sekund', () {
      expect(pl.number(0.5729166667, 'hh:mm'), '13:45');
      expect(en.number(0.5729166667, 'h:mm AM/PM'), '1:45 PM');
      expect(en.number(0, 'h:mm AM/PM'), '12:00 AM');
      expect(pl.number(1.5, '[h]:mm:ss'), '36:00:00');
      expect(pl.number(0.000011574, 'mm:ss.00'), '00:01,00');
      expect(pl.number(0.99999999, 'hh:mm:ss'), '00:00:00');
      expect(pl.number(45296.99999999, 'yyyy-mm-dd hh:mm'), '2024-01-06 00:00');
    });

    test('daty spoza zakresu jak liczba', () {
      expect(pl.number(-1, 'yyyy-mm-dd'), '-1');
    });

    test('ISO 8601 i czas trwania', () {
      expect(serialFromIso('2024-01-05'), 45296);
      expect(serialFromIso('2024-01-05T12:00:00'), 45296.5);
      expect(serialFromIso('1900-01-01'), 1);
      expect(serialFromIso('1900-03-01'), 61);
      expect(serialFromIso('1900-02-28'), 59);
      expect(serialFromIso('1899-12-31'), isNull);
      expect(serialFromIso('1900-01-01T06:00'), 1.25);
      expect(serialFromIso('1900-03-01', TableDates.ods), 61);
      expect(serialFromIso('1900-02-28', TableDates.ods), 60);
      expect(serialFromIso('1899-12-31T12:00', TableDates.ods), 1.5);
      expect(serialFromIso('1896-08-12T12:00', TableDates.ods), -1234.5);
      expect(serialFromIso('1904-01-02', TableDates.excel1904), 1);
      expect(serialFromIso('nie data'), isNull);
      expect(daysFromIsoDuration('PT36H00M00S'), 1.5);
      expect(daysFromIsoDuration('PT13H45M00S'), closeTo(0.572916, 1e-6));
    });
  });

  group('zgodność z LibreOffice (przegląd f54)', () {
    test('zaokrąglenie od zapisu dziesiętnego, nie od wartości binarnej', () {
      // Binarnie 2,675 to 2,67499…, 0,285 × 100 to 28,4999…: Excel i LibreOffice
      // pokazują 2,68 i 29%.
      expect(pl.number(2.675, '0.00'), '2,68');
      expect(pl.number(1.005, '#,##0.00'), '1,01');
      expect(pl.number(0.285, '0%'), '29%');
      expect(pl.number(4.35, '0.0'), '4,4');
      expect(pl.number(99999.995, '#,##0.00'), '100${nbsp}000,00');
      expect(pl.number(-2.675, '0.00'), '-2,68');
      expect(pl.number(1.115, '0.00E+00'), '1,12E+00');
      expect(pl.number(0.0005, '0.000'), '0,001');
      expect(pl.number(123456789.125, '0.00'), '123456789,13');
      expect(fixedDecimal(0.7, 0), '1');
      expect(fixedDecimal(0.04, 1), '0.0');
      expect(fixedDecimal(9.995, 2), '10.00');
      expect(fixedDecimal(1e-7, 3), '0.000');
    });

    test('ułamek ze stałym mianownikiem wielocyfrowym', () {
      expect(pl.number(4.35, '# ?/100'), '4 35/100');
      expect(pl.number(0.5, '# ?/100'), '50/100');
      expect(pl.number(2.3, '# ?/10'), '2 3/10');
      expect(pl.number(1.75, '?/20'), '35/20');
      expect(pl.number(3.25, '# #/8'), '3 2/8');
    });

    test('zapis inżynierski i wykładnik przy potęgach dziesięciu', () {
      expect(pl.number(1e15, '##0.0E+0'), '1,0E+15');
      expect(pl.number(0.999999, '##0.0E+0'), '1,0E+0');
      expect(pl.number(12.345, '##0.0E+0'), '12,3E+0');
      expect(pl.number(1e15, '0.00E+00'), '1,00E+15');
    });

    test('czas narastający z dwiema cyframi i ujemny', () {
      expect(pl.number(0, '[mm]:ss'), '00:00');
      expect(pl.number(0.001234, '[mm]:ss'), '01:47');
      expect(pl.number(1 / 24, '[hh]:mm'), '01:00');
      expect(pl.number(1.5, '[h]:mm'), '36:00');
      final ods = CellFormatter(pl.locale, dates: TableDates.ods);
      expect(ods.number(-0.01, '[h]:mm:ss'), '-0:14:24');
      expect(ods.number(-1234.5678, '[h]:mm:ss'), '-29629:37:38');
      expect(ods.number(-0.5, '[mm]:ss'), '-720:00');
    });

    test('AM/PM jak w kodzie formatu, także po polsku', () {
      expect(pl.number(0.35, 'h:mm AM/PM'), '8:24 AM');
      expect(pl.number(0.75, 'h:mm am/pm'), '6:00 pm');
      expect(pl.number(0.75, 'h:mm A/P'), '6:00 P');
    });

    test('bardzo długi kod formatu bez zawieszenia', () {
      final code = 'ż' * 200000;
      final sw = Stopwatch()..start();
      expect(pl.number(1, code), '1');
      expect(sw.elapsed, lessThan(const Duration(seconds: 2)));
    });
  });

  test('wzorce ICU na formaty Excela', () {
    expect(icuToExcelFormat('d.MM.y'), 'd.mm.yyyy');
    expect(icuToExcelFormat('h:mm a'), 'h:mm AM/PM');
    expect(icuToExcelFormat("d 'de' MMMM"), 'd "de" mmmm');
  });
}
