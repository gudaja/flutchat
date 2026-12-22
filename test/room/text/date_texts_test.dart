import 'package:flutchat/src/room/clock.dart';
import 'package:flutchat/src/room/text/date_texts.dart';
import 'package:flutchat/src/room/text/moment_format.dart';
import 'package:flutchat/src/room/timeline.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';

import 'helpers.dart';

/// Odstęp między godziną a AM/PM w danych CLDR dla angielskiego.
const _nnbsp = ' ';

void main() {
  setUpAll(loadDateSymbols);

  group('MomentFormat (Message_TimeFormat / Message_DateFormat)', () {
    final t = DateTime(2026, 12, 22, 14, 5, 9);

    String fmt(
      String pattern, {
      String locale = 'pl',
      String fallback = 'LT',
    }) => MomentFormat(pattern, locale: locale, fallback: fallback).format(t);

    test('formaty lokalne w obu językach', () {
      expect(fmt('LT'), '14:05');
      expect(fmt('LT', locale: 'en'), '2:05${_nnbsp}PM');
      expect(fmt('LTS'), '14:05:09');
      expect(fmt('L'), '22.12.2026');
      expect(fmt('L', locale: 'en'), '12/22/2026');
      expect(fmt('LL'), '22 grudnia 2026');
      expect(fmt('LL', locale: 'en'), 'December 22, 2026');
      expect(fmt('LLL'), '22 grudnia 2026 14:05');
      expect(fmt('LLLL'), 'wtorek, 22 grudnia 2026 14:05');
      expect(fmt('ll'), '22 gru 2026');
      expect(fmt('llll', locale: 'en'), 'Tue, Dec 22, 2026 2:05${_nnbsp}PM');
    });

    test('znaczniki i tekst w nawiasach', () {
      expect(fmt('HH:mm'), '14:05');
      expect(fmt('H:m:s'), '14:5:9');
      expect(fmt('h:mm A'), '2:05 PM');
      expect(fmt('hh:mm a'), '02:05 pm');
      expect(fmt('YY-MM-DD'), '26-12-22');
      expect(fmt('YYYY/M/D'), '2026/12/22');
      expect(fmt('[godz.] HH:mm'), 'godz. 14:05');
      expect(fmt('[DD] D'), 'DD 22');
      expect(fmt('d'), '2');
      expect(fmt('dddd, ddd'), 'wtorek, wt.');
      expect(fmt('dddd, Do MMMM', locale: 'en'), 'Tuesday, 22nd December');
      expect(fmt('Do MMMM'), '22. grudnia');
    });

    test(
      'miesiąc odmieniony przy dniu, mianownik bez dnia (jak moment.js)',
      () {
        expect(fmt('D MMMM YYYY'), '22 grudnia 2026');
        expect(fmt('MMMM YYYY'), 'grudzień 2026');
        expect(fmt('[D] MMMM'), 'D grudzień');
      },
    );

    test('północ i południe w zapisie 12-godzinnym', () {
      String at(int hour) => MomentFormat(
        'h A',
        locale: 'en',
        fallback: 'LT',
      ).format(DateTime(2026, 1, 1, hour));
      expect(at(0), '12 AM');
      expect(at(11), '11 AM');
      expect(at(12), '12 PM');
      expect(at(23), '11 PM');
    });

    test('nieznany albo pusty format: format języka', () {
      for (final pattern in ['', '  ', 'Q HH:mm', 'HH:mm [x', '---', 'YYYYY']) {
        final format = MomentFormat(pattern, locale: 'pl', fallback: 'LT');
        expect(format.isFallback, isTrue, reason: pattern);
        expect(format.format(t), '14:05', reason: pattern);
      }
      expect(fmt('Q', fallback: 'LL'), '22 grudnia 2026');
      expect(
        MomentFormat('HH:mm', locale: 'pl', fallback: 'LT').isFallback,
        isFalse,
      );
    });

    test('błędny format zastępczy to błąd programisty', () {
      expect(
        () => MomentFormat('Q', locale: 'pl', fallback: 'Q'),
        throwsArgumentError,
      );
    });
  });

  group('godzina wiadomości', () {
    final ts = DateTime.utc(2026, 12, 22, 12, 5);

    test('w strefie UTC+2 i UTC−5', () {
      expect(messageTimeText(pl, ts, toLocal: plus2), '14:05');
      expect(messageTimeText(pl, ts, toLocal: minus5), '07:05');
    });

    test('według ustawień serwera', () {
      final formats = MessageDateFormats.fromSettings(
        const ServerSettings({
          'Message_TimeFormat': 'H:mm [h]',
          'Message_DateFormat': 'DD.MM.YYYY',
        }),
      );
      expect(
        formats,
        const MessageDateFormats(time: 'H:mm [h]', date: 'DD.MM.YYYY'),
      );
      expect(
        messageTimeText(en, ts, formats: formats, toLocal: utc),
        '12:05 h',
      );
      expect(
        messageDateText(en, const CalendarDay(2026, 3, 4), formats: formats),
        '04.03.2026',
      );
    });

    test('bez ustawień: LT i LL', () {
      expect(
        MessageDateFormats.fromSettings(const ServerSettings({})),
        const MessageDateFormats(),
      );
      expect(messageTimeText(en, ts, toLocal: utc), '12:05${_nnbsp}PM');
    });

    test('nieznany format serwera: format języka', () {
      const formats = MessageDateFormats(time: 'Qq', date: 'Qq');
      expect(messageTimeText(pl, ts, formats: formats, toLocal: utc), '12:05');
      expect(
        messageDateText(pl, const CalendarDay(2026, 12, 22), formats: formats),
        '22 grudnia 2026',
      );
    });
  });

  group('separator dnia: granice dni w dwóch strefach', () {
    String label(DateTime ts, DateTime now, LocalTime zone) =>
        daySeparatorText(pl, CalendarDay.of(zone(ts)), now: now, toLocal: zone);

    final now = DateTime.utc(2026, 12, 22, 22, 30);

    test('ta sama chwila: w UTC dziś, w UTC+2 i UTC−5 wczoraj', () {
      final ts = DateTime.utc(2026, 12, 22, 1);
      expect(label(ts, now, utc), 'Dzisiaj');
      expect(label(ts, now, plus2), 'Wczoraj');
      // UTC−5: wiadomość 21.12 20:00, teraz 22.12 17:30.
      expect(label(ts, now, minus5), 'Wczoraj');
    });

    test('tuż przed północą UTC', () {
      final ts = DateTime.utc(2026, 12, 21, 23, 30);
      expect(label(ts, now, utc), 'Wczoraj');
      // UTC+2: wiadomość 22.12 01:30, teraz 23.12 00:30.
      expect(label(ts, now, plus2), 'Wczoraj');
      // UTC−5: wiadomość 21.12 18:30, teraz 22.12 17:30.
      expect(label(ts, now, minus5), 'Wczoraj');
    });

    test('dalej pełna data dnia w tej strefie', () {
      final ts = DateTime.utc(2026, 12, 20, 23, 30);
      expect(label(ts, now, utc), '20 grudnia 2026');
      expect(label(ts, now, plus2), '21 grudnia 2026');
    });

    test('przełom roku', () {
      final newYear = DateTime.utc(2027, 1, 1, 0, 30);
      final ts = DateTime.utc(2026, 12, 31, 23, 50);
      expect(label(ts, newYear, utc), 'Wczoraj');
      expect(label(ts, newYear, plus2), 'Dzisiaj');
      expect(label(ts, newYear, minus5), 'Dzisiaj');
      expect(
        label(DateTime.utc(2026, 12, 30, 12), newYear, utc),
        '30 grudnia 2026',
      );
    });

    test('po angielsku i z formatem serwera', () {
      final ts = DateTime.utc(2026, 12, 20, 12);
      expect(
        daySeparatorText(
          en,
          const CalendarDay(2026, 12, 22),
          now: now,
          toLocal: utc,
        ),
        'Today',
      );
      expect(
        daySeparatorText(
          en,
          const CalendarDay(2026, 12, 21),
          now: now,
          toLocal: utc,
        ),
        'Yesterday',
      );
      expect(
        daySeparatorText(en, CalendarDay.of(ts), now: now, toLocal: utc),
        'December 20, 2026',
      );
      expect(
        daySeparatorText(
          pl,
          CalendarDay.of(ts),
          now: now,
          toLocal: utc,
          formats: const MessageDateFormats(date: 'dddd, D MMMM'),
        ),
        'niedziela, 20 grudnia',
      );
    });
  });

  group('czas na liście pokoi (jak w oryginale)', () {
    // Wtorek 22.12.2026, południe UTC.
    final now = DateTime.utc(2026, 12, 22, 12);

    String at(DateTime ts, {LocalTime zone = utc, bool english = false}) =>
        roomListTimeText(english ? en : pl, ts, now: now, toLocal: zone);

    test('dziś godzina, wczoraj słowo, w tygodniu dzień, dalej data', () {
      expect(at(DateTime.utc(2026, 12, 22, 8, 15)), '08:15');
      expect(
        at(DateTime.utc(2026, 12, 22, 8, 15), english: true),
        '8:15${_nnbsp}AM',
      );
      expect(at(DateTime.utc(2026, 12, 21, 23)), 'Wczoraj');
      expect(at(DateTime.utc(2026, 12, 20, 9)), 'Niedziela');
      expect(at(DateTime.utc(2026, 12, 16, 9)), 'Środa');
      expect(at(DateTime.utc(2026, 12, 16, 9), english: true), 'Wednesday');
      expect(at(DateTime.utc(2026, 12, 15, 9)), '15.12.2026');
      expect(at(DateTime.utc(2026, 12, 15, 9), english: true), '12/15/2026');
    });

    test('granica dnia zależy od strefy', () {
      final lateNow = DateTime.utc(2026, 12, 22, 0, 30);
      final ts = DateTime.utc(2026, 12, 21, 23, 30);
      expect(roomListTimeText(pl, ts, now: lateNow, toLocal: utc), 'Wczoraj');
      expect(roomListTimeText(pl, ts, now: lateNow, toLocal: plus2), '01:30');
    });

    test('czas z przyszłości (rozjechany zegar): data', () {
      expect(at(DateTime.utc(2026, 12, 23, 9)), '23.12.2026');
    });
  });

  group('edytowano z datą', () {
    final now = DateTime.utc(2026, 12, 22, 20);

    String? edited(
      DateTime? at, {
      UserRef? by,
      bool english = false,
      bool useRealName = false,
    }) => editedText(
      english ? en : pl,
      message(editedAt: at, editedBy: by),
      now: now,
      toLocal: plus2,
      useRealName: useRealName,
    );

    test('niezmieniona wiadomość: null', () {
      expect(edited(null), isNull);
    });

    test('dziś, wczoraj, wcześniej', () {
      expect(
        edited(DateTime.utc(2026, 12, 22, 12, 5)),
        'Edytowano dzisiaj o 14:05',
      );
      expect(
        edited(DateTime.utc(2026, 12, 21, 12, 5)),
        'Edytowano wczoraj o 14:05',
      );
      expect(
        edited(DateTime.utc(2026, 12, 19, 12, 5)),
        'Edytowano 19 grudnia 2026 o 14:05',
      );
      expect(
        edited(DateTime.utc(2026, 12, 22, 12, 5), english: true),
        'Edited today at 2:05${_nnbsp}PM',
      );
    });

    test('edycja przez kogoś innego niż autor', () {
      final at = DateTime.utc(2026, 12, 22, 12, 5);
      expect(edited(at, by: jan), 'Edytowano dzisiaj o 14:05');
      expect(edited(at, by: anna), 'Edytowano dzisiaj o 14:05 przez anna');
      expect(
        edited(at, by: anna, useRealName: true, english: true),
        'Edited today at 2:05${_nnbsp}PM by Anna Nowak',
      );
    });

    test('krótki znacznik', () {
      expect(pl.messageEdited, 'edytowano');
    });
  });
}
