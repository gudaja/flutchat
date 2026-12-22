import 'dart:convert';
import 'dart:io';

import 'package:flutchat/l10n/generated/app_localizations.g.dart';
import 'package:flutchat/src/room/text/system_messages.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';

import 'helpers.dart';

/// Typy z tabeli research/03 §4.5, które nie mają własnego tekstu w 9.1.2: tylko alias
/// ustawienia i typy bez rejestracji.
const _unknownTypes = ['mute_unmute', 'command', 'jitsi_call_started', 'x-new'];

final _parameter = RegExp(r'[{}]|\$');

void main() {
  group('tabela wszystkich typów w obu językach', () {
    final locales = {'pl': pl, 'en': en};
    // Różne argumenty, bo część typów zmienia tekst zależnie od `msg`.
    const arguments = ['anna', '', '3', 'public', 'private'];

    for (final MapEntry(key: lang, value: l10n) in locales.entries) {
      for (final type in [...systemMessageTypes, ..._unknownTypes]) {
        test('$lang: $type', () {
          for (final msg in arguments) {
            for (final useRealName in [false, true]) {
              for (final role in [null, '', 'moderator', 'auditor']) {
                final text = systemMessageText(
                  l10n,
                  message(type: type, text: msg),
                  useRealName: useRealName,
                  role: role,
                );
                final where = '"$msg", realName: $useRealName, rola: $role';
                expect(text.trim(), isNotEmpty, reason: where);
                expect(text, isNot(matches(_parameter)), reason: where);
                expect(text, isNot(contains('null')), reason: where);
                // Kod typu nie przecieka do tekstu (krótkie kody jak `r` to zwykłe litery).
                if (type.length > 3) {
                  expect(text, isNot(contains(type)), reason: where);
                }
                if (systemMessageTypes.contains(type)) {
                  expect(text, isNot(l10n.sysUnknown), reason: where);
                } else {
                  expect(text, l10n.sysUnknown, reason: where);
                }
              }
            }
          }
        });
      }
    }

    test('każdy znany typ ma inny tekst niż reszta (bez pomyłek w tabeli)', () {
      // Typy, które celowo dzielą tekst z innym.
      const shared = {
        'message_pinned_e2e': 'message_pinned',
        'livechat_transfer_history_fallback': 'livechat_transfer_history',
      };
      final seen = <String, String>{};
      for (final type in systemMessageTypes) {
        final text = systemMessageText(pl, message(type: type, text: 'anna'));
        final other = seen[text];
        expect(
          other == null || shared[type] == other || shared[other] == type,
          isTrue,
          reason: '$type i $other dają „$text”',
        );
        seen[text] = type;
      }
    });
  });

  group('wiadomości z serwera (fixture sys-*)', () {
    Message fixture(String name) {
      final json = jsonDecode(
        File('test/fixtures/md/sys-$name.json').readAsStringSync(),
      ) as Map<String, Object?>;
      return Message.fromJson(json['message']! as Map<String, Object?>);
    }

    String? fixtureRole(String name) {
      final json = jsonDecode(
        File('test/fixtures/md/sys-$name.json').readAsStringSync(),
      ) as Map<String, Object?>;
      return (json['message']! as Map<String, Object?>)['role'] as String?;
    }

    const expected = {
      'added-user-to-team': 'r-features-u1 dodaje @r-features-u2 do zespołu',
      'au': 'r-features-u1 dodaje r-features-u2',
      'discussion-created':
          'r-features-u1 rozpoczyna dyskusję: r-features-disc',
      'message_pinned': 'r-features-u1 przypina wiadomość',
      'r': 'r-features-u1 zmienia nazwę pokoju na r-features-md',
      'removed-user-from-team': 'r-features-u1 usuwa @r-features-u2 z zespołu',
      'room-allowed-reacting': 'r-features-u1 zezwala na reakcje',
      'room-archived': 'r-features-u1 archiwizuje pokój',
      'room-removed-read-only': 'r-features-u1 wyłącza tryb tylko do odczytu',
      'room-set-read-only': 'r-features-u1 ustawia pokój tylko do odczytu',
      'room-unarchived': 'rcadmin przywraca pokój z archiwum',
      'room_changed_announcement':
          'r-features-u1 zmienia ogłoszenie pokoju na: Ogłoszenie: **ważne**',
      'room_changed_description':
          'r-features-u1 zmienia opis pokoju na: Opis kanału',
      'room_changed_privacy': 'r-features-u1 zmienia typ pokoju na prywatny',
      'room_changed_topic':
          'r-features-u1 zmienia temat pokoju na: Temat *testowy*',
      'ru': 'r-features-u1 usuwa r-features-u2',
      'subscription-role-added':
          'r-features-u1 nadaje r-features-u2 rolę: moderator',
      'subscription-role-removed':
          'r-features-u1 odbiera r-features-u2 rolę: moderator',
      'uj': 'r-features-u2 dołącza do kanału',
      'ul': 'r-features-u2 opuszcza kanał',
      'ult': 'r-features-u2 opuszcza zespół',
      'user-banned': 'r-features-u1 wyklucza r-features-u2 z pokoju',
      'user-muted': 'r-features-u1 wycisza r-features-u2',
      'user-unbanned': 'r-features-u1 cofa wykluczenie r-features-u2',
      'user-unmuted': 'r-features-u1 cofa wyciszenie r-features-u2',
    };

    test('każdy plik fixture jest w tabeli', () {
      final files = Directory('test/fixtures/md')
          .listSync()
          .map((f) => f.uri.pathSegments.last)
          .where((name) => name.startsWith('sys-'))
          .map((name) => name.substring(4, name.length - 5))
          .toSet();
      expect(files, expected.keys.toSet());
    });

    for (final MapEntry(:key, :value) in expected.entries) {
      test(key, () {
        final m = fixture(key);
        expect(m.systemType, key);
        expect(systemMessageText(pl, m, role: fixtureRole(key)), value);
      });
    }

    test('UI_Use_Real_Name: nazwisko autora zamiast loginu', () {
      expect(
        systemMessageText(pl, fixture('ru'), useRealName: true),
        'Features One usuwa r-features-u2',
      );
      expect(
        systemMessageText(en, fixture('uj'), useRealName: true),
        'Features Two joined the channel',
      );
      // Bez nazwiska w danych zostaje login.
      expect(
        systemMessageText(pl, fixture('au'), useRealName: true),
        'r-features-u1 dodaje r-features-u2',
      );
    });
  });

  group('szczegóły', () {
    test('usunięta wiadomość ma własny tekst', () {
      expect(systemMessageText(pl, message(type: 'rm')), 'Wiadomość usunięta');
      expect(systemMessageText(en, message(type: 'rm')), 'Message removed');
    });

    test('nieznany typ: neutralny tekst bez kodu i bez wyjątku', () {
      final m = message(type: 'zupelnie-nowy-typ', text: 'surowe');
      expect(systemMessageText(pl, m), 'Wiadomość systemowa');
      expect(systemMessageText(en, m), 'System message');
    });

    test('rola: znana przetłumaczona, nieznana bez zmian, brak bez roli', () {
      final added = message(type: 'subscription-role-added', text: 'anna');
      expect(
        systemMessageText(pl, added, role: 'owner'),
        'jan nadaje anna rolę: właściciel',
      );
      expect(
        systemMessageText(en, added, role: 'leader'),
        'jan set anna as leader',
      );
      expect(
        systemMessageText(pl, added, role: 'audytor'),
        'jan nadaje anna rolę: audytor',
      );
      expect(systemMessageText(pl, added), 'jan nadaje nową rolę: anna');
      expect(
        systemMessageText(pl, message(type: 'moderator-removed', text: 'anna')),
        'jan odbiera anna rolę: moderator',
      );
    });

    test('pusty temat, opis i ogłoszenie: „(brak)”', () {
      expect(
        systemMessageText(pl, message(type: 'room_changed_topic')),
        'jan zmienia temat pokoju na: (brak)',
      );
      expect(
        systemMessageText(en, message(type: 'room_changed_description')),
        'jan changed the room description to: (none)',
      );
    });

    test('typ pokoju: publiczny, prywatny, nieznany', () {
      String privacy(AppLocalizations l10n, String msg) => systemMessageText(
        l10n,
        message(type: 'room_changed_privacy', text: msg),
      );
      expect(privacy(pl, 'public'), 'jan zmienia typ pokoju na publiczny');
      expect(privacy(en, 'private'), 'jan changed the room to private');
      expect(privacy(pl, 'team'), 'jan zmienia typ pokoju');
    });

    test('ABAC: odmiana liczby usuniętych osób', () {
      String abac(AppLocalizations l10n, String count) => systemMessageText(
        l10n,
        message(type: 'abac-removed-users-from-room', text: count),
      );
      expect(abac(pl, '1'), endsWith('usuwają 1 osobę'));
      expect(abac(pl, '3'), endsWith('usuwają 3 osoby'));
      expect(abac(pl, '5'), endsWith('usuwają 5 osób'));
      expect(abac(pl, '12'), endsWith('usuwają 12 osób'));
      expect(abac(pl, '22'), endsWith('usuwają 22 osoby'));
      expect(abac(pl, 'x'), endsWith('usuwają 0 osób'));
      expect(abac(en, '1'), contains('1 member was removed'));
      expect(abac(en, '2'), contains('2 members were removed'));
    });

    test('dyskusja bez nazwy i zamknięta rozmowa bez komentarza', () {
      expect(
        systemMessageText(pl, message(type: 'discussion-created')),
        'jan rozpoczyna dyskusję',
      );
      expect(
        systemMessageText(pl, message(type: 'livechat-close')),
        'Rozmowa zamknięta',
      );
      expect(
        systemMessageText(pl, message(type: 'livechat-close', text: 'ok')),
        'Rozmowa zamknięta: ok',
      );
    });

    test('alias zamiast autora (boty, integracje)', () {
      expect(
        systemMessageText(pl, message(type: 'uj', alias: 'Bot CI')),
        'Bot CI dołącza do kanału',
      );
      expect(authorName(message(alias: '  ')), 'jan');
    });
  });
}
