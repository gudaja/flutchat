import 'package:flutchat/src/room/timeline.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';

import 'fakes.dart';

/// Strefa UTC+2 bez zmian czasu: dzień liczony w tej strefie, nie w strefie maszyny testowej.
DateTime plus2(DateTime instant) =>
    instant.toUtc().add(const Duration(hours: 2));

DateTime utc(DateTime instant) => instant.toUtc();

/// Zapis osi do porównań: `D` dzień, `U` nieprzeczytane, `S:id` systemowa, `id` pierwsza
/// w grupie, `+id` kolejna w grupie. Od najnowszego.
List<String> describe(List<TimelineItem> items) => [
  for (final item in items)
    switch (item) {
      DaySeparator(:final day) => 'D $day',
      UnreadSeparator() => 'U',
      SystemMessageItem(:final message) => 'S:${message.id}',
      EphemeralItem(:final message) => 'E:${message.id}',
      MessageItem(:final message, :final continuation) =>
        '${continuation ? '+' : ''}${message.id}',
    },
];

List<String> build(
  List<Message> oldestFirst, {
  Duration period = const Duration(minutes: 5),
  String? unreadId,
  Set<String> hidden = const {},
  DateTime Function(DateTime) zone = utc,
}) => describe(
  buildTimeline(
    oldestFirst.reversed.toList(),
    groupingPeriod: period,
    unreadId: unreadId,
    toLocal: zone,
    hiddenSystemTypes: hidden,
  ),
);

void main() {
  const minute = Duration(minutes: 1);

  test('pusta oś', () {
    expect(build([]), isEmpty);
  });

  test(
    'ten sam autor w okresie grupowania tworzy grupę; wynik od najnowszego',
    () {
      expect(
        build([
          message('a'),
          message('b', after: minute),
          message('c', after: minute * 2),
        ]),
        ['+c', '+b', 'a', 'D 2026-12-22'],
      );
    },
  );

  test(
    'okres liczy się od poprzedniej wiadomości, a jego granica rozdziela',
    () {
      expect(
        build([
          message('a'),
          message('b', after: minute * 4),
          message('c', after: minute * 8),
          message('d', after: minute * 13),
        ]),
        ['d', '+c', '+b', 'a', 'D 2026-12-22'],
      );
    },
  );

  test('zerowy okres wyłącza grupowanie', () {
    expect(build([message('a'), message('b')], period: Duration.zero), [
      'b',
      'a',
      'D 2026-12-22',
    ]);
  });

  test('inny autor, inny alias albo groupable: false zaczynają nową grupę', () {
    expect(
      build([
        message('a'),
        message('b', author: ewa, after: minute),
        message('c', author: ewa, after: minute * 2, alias: 'bot'),
        message('d', author: ewa, after: minute * 3, alias: 'bot'),
        message('e', author: ewa, after: minute * 4, groupable: false),
        message('f', author: ewa, after: minute * 5, alias: 'bot'),
      ]),
      ['f', 'e', '+d', 'c', 'b', 'a', 'D 2026-12-22'],
    );
  });

  test('wiadomość systemowa ma własny element i przerywa grupę', () {
    expect(
      build([
        message('a'),
        message('j', after: minute, systemType: 'uj'),
        message('b', after: minute * 2),
      ]),
      ['b', 'S:j', 'a', 'D 2026-12-22'],
    );
  });

  test('wiadomość e2e nie jest systemowa', () {
    expect(
      build([message('a'), message('b', after: minute, systemType: 'e2e')]),
      ['+b', 'a', 'D 2026-12-22'],
    );
  });

  test('utworzenie dyskusji to wiadomość z kafelkiem, osobno od grupy', () {
    expect(
      build([
        message('a'),
        message('d', after: minute, systemType: 'discussion-created'),
        message('b', after: minute * 2),
      ]),
      ['b', 'd', 'a', 'D 2026-12-22'],
    );
  });

  test('rozmowa wideo to wiadomość z blokiem jak w web, osobno od grupy', () {
    expect(
      build([
        message('a'),
        message('v', after: minute, systemType: 'videoconf'),
        message('b', after: minute * 2),
      ]),
      ['b', 'v', 'a', 'D 2026-12-22'],
    );
  });

  test('odpowiedź w wątku pokazana na kanale nie łączy się w grupę', () {
    expect(
      build([
        message('a'),
        message('t', after: minute, threadId: 'a'),
        message('b', after: minute * 2),
      ]),
      ['b', 't', 'a', 'D 2026-12-22'],
    );
  });

  test(
    'wiadomość starsza od poprzedniej (np. wysyłana) nie łączy się w grupę',
    () {
      expect(build([message('a', after: minute), message('b')]), [
        'b',
        'a',
        'D 2026-12-22',
      ]);
    },
  );

  group('dzień w strefie wstrzykniętej', () {
    // 21:55 i 22:05 UTC: w UTC ten sam dzień, w UTC+2 23:55 i 00:05 następnego.
    final late = [
      message('a', ts: DateTime.utc(2026, 12, 22, 21, 55)),
      message('b', ts: DateTime.utc(2026, 12, 22, 22, 5)),
    ];

    test('UTC: jeden dzień i jedna grupa', () {
      expect(build(late, period: minute * 15), ['+b', 'a', 'D 2026-12-22']);
    });

    test('UTC+2: separator dnia i nowa grupa mimo krótkiego odstępu', () {
      expect(build(late, period: minute * 15, zone: plus2), [
        'b',
        'D 2026-12-23',
        'a',
        'D 2026-12-22',
      ]);
    });
  });

  group('nieprzeczytane', () {
    final lastSeen = t0.add(minute * 2);
    final messages = [
      message('a'),
      message('b', after: minute * 2),
      message('own', author: me, after: minute * 3),
      message('join', after: minute * 4, systemType: 'uj'),
      message('c', after: minute * 5),
      message('d', after: minute * 6),
    ];

    test('pierwsza cudza zwykła wiadomość nowsza niż lastSeen', () {
      final newestFirst = messages.reversed.toList();
      expect(
        firstUnreadId(newestFirst, ownUserId: meId, lastSeen: lastSeen),
        'c',
      );
      expect(
        firstUnreadId(newestFirst, ownUserId: meId, lastSeen: null),
        isNull,
      );
      expect(
        firstUnreadId(
          newestFirst,
          ownUserId: meId,
          lastSeen: t0.add(minute * 6),
        ),
        isNull,
      );
    });

    test('wysyłana własna i nieudana cudza się nie liczą', () {
      final newestFirst = [
        message(
          'pending',
          author: me,
          after: minute * 9,
          delivery: DeliveryStatus.pending,
        ),
        message('x', after: minute * 8, delivery: DeliveryStatus.failed),
      ];
      expect(firstUnreadId(newestFirst, ownUserId: meId, lastSeen: t0), isNull);
    });

    test('separator stoi nad wiadomością i zaczyna nową grupę', () {
      expect(build(messages, unreadId: 'c'), [
        '+d',
        'c',
        'U',
        'S:join',
        'own',
        '+b',
        'a',
        'D 2026-12-22',
      ]);
    });

    test(
      'przy pierwszej wiadomości dnia: najpierw dzień, pod nim separator',
      () {
        expect(
          build([
            message('a'),
            message('b', ts: DateTime.utc(2026, 12, 23, 9)),
          ], unreadId: 'b'),
          ['b', 'U', 'D 2026-12-23', 'a', 'D 2026-12-22'],
        );
      },
    );
  });

  test('ukryte typy systemowe znikają, a grupa się nie przerywa', () {
    expect(
      build(
        [
          message('a'),
          message('j', after: minute, systemType: 'uj'),
          message('b', after: minute * 2),
        ],
        hidden: {'uj'},
      ),
      ['+b', 'a', 'D 2026-12-22'],
    );
  });

  test('klucze elementów są stałe i niepowtarzalne', () {
    final items = buildTimeline(
      [message('b', after: minute), message('a')],
      unreadId: 'b',
      toLocal: utc,
    );
    expect(items.map((i) => i.key), ['b', 'unread', 'a', 'day:2026-12-22']);
    expect(
      const CalendarDay(2026, 1, 2).compareTo(const CalendarDay(2025, 12, 31)),
      greaterThan(0),
    );
    expect(const CalendarDay(2026, 3, 4).asDateTime, DateTime(2026, 3, 4));
  });

  group('wiadomości efemeryczne', () {
    List<String> merged(List<Message> oldestFirst, List<Message> ephemeral) =>
        describe(
          withEphemeral(
            buildTimeline(oldestFirst.reversed.toList(), toLocal: utc),
            ephemeral,
          ),
        );

    test('według czasu między wiadomościami, nad separatorem swojego dnia', () {
      const day = Duration(days: 1);
      expect(
        merged(
          [message('a'), message('b', after: day)],
          [message('e1', after: minute), message('e2', after: day + minute)],
        ),
        ['E:e2', 'b', 'D 2026-12-23', 'E:e1', 'a', 'D 2026-12-22'],
      );
    });

    test('kolejne efemeryczne po kolei także pod nowszą wiadomością', () {
      // Druga odpowiedź przyszła po pierwszej, a w pokoju jest już nowsza wiadomość.
      expect(
        merged(
          [message('a'), message('b', after: minute * 3)],
          [message('e1', after: minute), message('e2', after: minute * 2)],
        ),
        // Bez nagłówka „b” wyglądałaby na ciąg dalszy wiadomości rocket.cat.
        ['b', 'E:e2', 'E:e1', 'a', 'D 2026-12-22'],
      );
    });

    test('bez efemerycznych ta sama lista; klucz osobny od wiadomości', () {
      final items = buildTimeline([message('a')], toLocal: utc);
      expect(identical(withEphemeral(items, const []), items), isTrue);
      expect(
        EphemeralItem(message('a')).key,
        isNot(MessageItem(message('a')).key),
      );
    });
  });
}
