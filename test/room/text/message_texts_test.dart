import 'package:flutchat/src/room/text/message_texts.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';

import 'helpers.dart';

Map<String, Object?> _text(String value) => {
  'type': 'PLAIN_TEXT',
  'value': value,
};

List<Object?> _paragraph(List<Object?> inlines) => [
  {'type': 'PARAGRAPH', 'value': inlines},
];

/// `**Cześć** wszystkim` jako drzewo z serwera.
final _hello = _paragraph([
  {
    'type': 'BOLD',
    'value': [_text('Cześć')],
  },
  _text(' wszystkim'),
]);

RoomEntry _entry(
  RoomType type, {
  Message? last,
  List<String> uids = const [],
}) => RoomEntry(
  subscription: Subscription(id: 's1', rid: 'r1', type: type, name: 'x'),
  room: Room(id: 'r1', type: type, uids: uids, lastMessage: last),
);

void main() {
  setUpAll(loadDateSymbols);

  group('podgląd ostatniej wiadomości', () {
    String preview(
      RoomEntry entry, {
      bool english = false,
      bool useRealName = false,
    }) => lastMessagePreview(
      english ? en : pl,
      entry,
      myUserId: jan.id,
      useRealName: useRealName,
      toLocal: plus2,
    );

    final fromAnna = message(
      author: anna,
      text: '**Cześć** wszystkim',
      md: _hello,
    );
    final fromMe = message(text: '**Cześć** wszystkim', md: _hello);

    test('brak wiadomości', () {
      expect(preview(_entry(RoomType.channel)), 'Brak wiadomości');
      expect(
        preview(
          const RoomEntry(
            subscription: Subscription(
              id: 's',
              rid: 'r',
              type: RoomType.channel,
            ),
          ),
          english: true,
        ),
        'No messages yet',
      );
    });

    test('kanał: autor i tekst bez składni', () {
      expect(
        preview(_entry(RoomType.channel, last: fromAnna)),
        'anna: Cześć wszystkim',
      );
      expect(
        preview(_entry(RoomType.channel, last: fromAnna), useRealName: true),
        'Anna Nowak: Cześć wszystkim',
      );
    });

    test('własna wiadomość: „Ty:”', () {
      expect(
        preview(_entry(RoomType.channel, last: fromMe)),
        'Ty: Cześć wszystkim',
      );
      expect(
        preview(_entry(RoomType.direct, last: fromMe, uids: [jan.id, anna.id])),
        'Ty: Cześć wszystkim',
      );
      expect(
        preview(_entry(RoomType.channel, last: fromMe), english: true),
        'You: Cześć wszystkim',
      );
    });

    test('rozmowa jeden na jeden bez autora, grupowa z autorem', () {
      expect(
        preview(
          _entry(RoomType.direct, last: fromAnna, uids: [jan.id, anna.id]),
        ),
        'Cześć wszystkim',
      );
      expect(
        preview(
          _entry(
            RoomType.direct,
            last: fromAnna,
            uids: [jan.id, anna.id, 'u3'],
          ),
        ),
        'anna: Cześć wszystkim',
      );
    });

    test('załącznik bez tekstu', () {
      final file = message(
        author: anna,
        attachments: const [Attachment(type: 'file', title: 'raport.pdf')],
      );
      expect(
        preview(_entry(RoomType.channel, last: file)),
        'anna: Wysłano załącznik',
      );
      final mine = message(
        files: const [MessageFile(id: 'f1', name: 'a.png')],
      );
      expect(
        preview(_entry(RoomType.channel, last: mine), english: true),
        'You: Sent an attachment',
      );
    });

    test('wiadomość systemowa, usunięta i zaszyfrowana', () {
      expect(
        preview(
          _entry(
            RoomType.channel,
            last: message(author: anna, type: 'uj'),
          ),
        ),
        'anna dołącza do kanału',
      );
      expect(
        preview(
          _entry(
            RoomType.channel,
            last: message(author: anna, type: 'rm'),
          ),
        ),
        'Wiadomość usunięta',
      );
      expect(
        preview(
          _entry(
            RoomType.channel,
            last: message(author: anna, type: 'e2e'),
          ),
        ),
        'anna: Zaszyfrowana wiadomość',
      );
      // Odszyfrowana wiadomość E2EE (dalej `t: "e2e"`) pokazuje treść.
      expect(
        preview(
          _entry(
            RoomType.channel,
            last: message(
              author: anna,
              type: 'e2e',
              text: 'tajny plan',
            ).copyWith(e2e: E2eMessageState.encrypted),
          ),
        ),
        'anna: tajny plan',
      );
      expect(
        preview(
          _entry(
            RoomType.channel,
            last: message(
              author: anna,
              type: 'e2e',
            ).copyWith(e2e: E2eMessageState.waitingForKey),
          ),
        ),
        'anna: Zaszyfrowana wiadomość',
      );
    });

    test('opis dla czytnika: treść odszyfrowana, stan nieodszyfrowanej i '
        'powód blokady wysyłki', () {
      String label(Message m) => messageSemanticsLabel(pl, m);
      final decrypted = message(
        type: 'e2e',
        text: 'tajny plan',
      ).copyWith(e2e: E2eMessageState.encrypted);
      expect(label(decrypted), contains('tajny plan'));
      expect(label(decrypted), contains('Zaszyfrowana end-to-end'));
      expect(label(decrypted), isNot(contains('Zaszyfrowana wiadomość')));
      expect(
        label(message(type: 'e2e').copyWith(e2e: E2eMessageState.unknownKey)),
        contains('Wiadomość zaszyfrowana kluczem, którego nie masz'),
      );
      expect(
        label(
          message(
            text: 'czeka',
            delivery: DeliveryStatus.waiting,
          ).copyWith(sendBlock: E2eSendBlockReason.waitingForKey),
        ),
        contains('Wyślę po otrzymaniu klucza szyfrowania pokoju'),
      );
    });

    test('bez md: zwykły tekst jednym wierszem', () {
      final m = message(author: anna, text: 'linia 1\n\n  linia 2  ');
      expect(
        preview(_entry(RoomType.channel, last: m)),
        'anna: linia 1 linia 2',
      );
    });

    test('pusta wiadomość bez załącznika (np. UiKit)', () {
      expect(
        preview(_entry(RoomType.channel, last: message(author: anna))),
        'anna: Wiadomość',
      );
    });

    test('spoiler ukryty, znacznik czasu w strefie czytelnika', () {
      final m = message(
        author: anna,
        text: 'x',
        md: _paragraph([
          _text('Wynik: '),
          {
            'type': 'SPOILER',
            'value': [_text('wygrali')],
          },
          _text(' o '),
          {
            'type': 'TIMESTAMP',
            'value': {'timestamp': '1700000000', 'format': 't'},
          },
        ]),
      );
      // 1700000000 = 2023-11-14 22:13:20 UTC.
      expect(
        preview(_entry(RoomType.channel, last: m)),
        'anna: Wynik: ••• o 00:13',
      );
    });

    test('alias zamiast autora', () {
      final bot = message(text: 'Build OK', alias: 'CI');
      expect(preview(_entry(RoomType.channel, last: bot)), 'CI: Build OK');
    });
  });

  group('opis dla czytnika ekranu', () {
    String label(Message m, {bool english = false}) =>
        messageSemanticsLabel(english ? en : pl, m, toLocal: plus2);

    test('autor, godzina i treść', () {
      expect(
        label(message(author: anna, text: 'x', md: _hello)),
        'anna, 15:05. Cześć wszystkim.',
      );
      expect(
        label(message(author: anna, text: 'Jak leci?')),
        'anna, 15:05. Jak leci?',
      );
    });

    test('reakcje z odmianą, edycja i stan wysyłki', () {
      final m = message(
        text: 'Gotowe',
        reactions: const {
          ':thumbsup:': Reaction(usernames: ['anna', 'ola']),
          ':white_check_mark:': Reaction(usernames: ['anna']),
          ':tada:': Reaction(usernames: ['a', 'b', 'c', 'd', 'e']),
          ':pusta:': Reaction(),
        },
        editedAt: DateTime.utc(2026, 12, 22, 13),
        delivery: DeliveryStatus.failed,
      );
      expect(
        label(m),
        'jan, 15:05. Gotowe. Reakcje: thumbsup: 2 osoby, '
        'white check mark: 1 osoba, tada: 5 osób. Edytowano. Nie wysłano.',
      );
      expect(
        label(m, english: true),
        'jan, 3:05\u202fPM. Gotowe. Reactions: thumbsup: 2 people, '
        'white check mark: 1 person, tada: 5 people. Edited. Not sent.',
      );
      expect(
        label(message(text: 'a', delivery: DeliveryStatus.pending)),
        'jan, 15:05. a. Wysyłanie.',
      );
    });

    test('załączniki i odpowiedzi w wątku', () {
      final m = message(
        author: anna,
        threadCount: 5,
        attachments: const [
          Attachment(
            type: 'file',
            title: 'kot.png',
            imageUrl: '/file-upload/1/kot.png',
            imageAlt: 'Zdjęcie kota',
          ),
          Attachment(type: 'file', title: 'raport.pdf', titleLink: '/f/2'),
          Attachment(audioUrl: '/f/3'),
          Attachment(
            text: 'pierwsza\nwiadomość',
            authorName: 'jan',
            messageLink: 'https://chat/x?msg=1',
          ),
          Attachment(title: 'Karta integracji'),
        ],
      );
      expect(
        label(m),
        'anna, 15:05. Obraz: Zdjęcie kota. Plik: raport.pdf. Nagranie dźwiękowe. '
        'Cytat: jan: pierwsza wiadomość. Karta integracji. '
        '5 odpowiedzi w wątku.',
      );
      expect(
        label(message(threadCount: 1, text: 'a'), english: true),
        contains('1 thread reply.'),
      );
      expect(
        label(message(threadCount: 2, text: 'a')),
        contains('2 odpowiedzi w wątku.'),
      );
    });

    test('wiadomość systemowa i usunięta', () {
      expect(label(message(type: 'uj')), 'jan dołącza do kanału, 15:05');
      expect(label(message(type: 'rm')), 'Wiadomość usunięta, 15:05');
    });
  });
}
