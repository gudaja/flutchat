import 'dart:math';

import 'package:rc_core/rc_core.dart';

/// Wiadomości podobne do prawdziwych: 20 pokoi, 50 autorów, 3-30 słów, co 10 s.
List<Message> perfMessages(int count) {
  final random = Random(7);
  const common = [
    'projekt',
    'spotkanie',
    'jutro',
    'dzisiaj',
    'faktura',
    'klient',
    'serwer',
    'wdrożenie',
    'poprawka',
    'błąd',
    'raport',
    'zespół',
    'termin',
    'ok',
    'tak',
    'nie',
    'dzięki',
    'proszę',
    'sprawdzę',
    'później',
    'zgoda',
    'zadanie',
    'umowa',
    'Łódź',
    'Gdańsk',
    'Kraków',
    'pytanie',
    'odpowiedź',
    'wersja',
  ];
  const syllables = [
    'ka',
    'ro',
    'wie',
    'sza',
    'mi',
    'to',
    'ła',
    'ść',
    'nę',
    'po',
    'grz',
    'dó',
    'le',
    'cz',
    'ry',
    'bą',
    'źd',
    'wy',
    'ko',
    'na',
    'si',
    'ta',
    'żu',
    'el',
  ];
  String word() {
    if (random.nextInt(3) == 0) return common[random.nextInt(common.length)];
    return [
      for (var i = 0; i < 2 + random.nextInt(3); i++)
        syllables[random.nextInt(syllables.length)],
    ].join();
  }

  final start = DateTime.utc(2026);
  return [
    for (var i = 0; i < count; i++)
      () {
        final ts = start.add(Duration(seconds: 10 * i));
        final words = [for (var w = 0; w < 3 + random.nextInt(28); w++) word()];
        if (random.nextInt(5000) == 0) words.add('zażółć');
        if (random.nextInt(50) == 0) words.add('https://example.com/$i');
        final file = random.nextInt(100) == 0;
        final author = random.nextInt(50);
        return Message(
          id: 'm${i.toString().padLeft(7, '0')}',
          rid: 'r${random.nextInt(20)}',
          text: words.join(' '),
          ts: ts,
          updatedAt: ts,
          author: UserRef(id: 'u$author', username: 'osoba$author'),
          pinned: random.nextInt(200) == 0,
          files: file
              ? [MessageFile(id: 'f$i', name: 'dokument-$i.pdf')]
              : const [],
        );
      }(),
  ];
}
