import 'package:flutchat/src/app/failures.dart';
import 'package:flutchat/src/permissions/room_rules.dart';
import 'package:flutchat/src/room/room_cubit.dart';
import 'package:flutchat/src/room/text/room_texts.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

void main() {
  group('kto pisze', () {
    List<String> names(int count) => [for (var i = 1; i <= count; i++) 'o$i'];

    test('nikt: null', () {
      expect(typingText(pl, const []), isNull);
    });

    test('jedna, dwie i trzy osoby', () {
      expect(typingText(pl, ['anna']), 'anna pisze…');
      expect(typingText(en, ['anna']), 'anna is typing…');
      expect(typingText(pl, ['anna', 'jan']), 'anna i jan piszą…');
      expect(typingText(en, ['anna', 'jan']), 'anna and jan are typing…');
      expect(typingText(pl, ['a', 'b', 'c']), 'a, b i c piszą…');
      expect(typingText(en, ['a', 'b', 'c']), 'a, b and c are typing…');
    });

    test('wiele osób: odmiana liczebnika po polsku', () {
      expect(typingText(pl, names(4)), 'o1, o2 i jeszcze 2 osoby piszą…');
      expect(typingText(pl, names(6)), 'o1, o2 i jeszcze 4 osoby piszą…');
      expect(typingText(pl, names(7)), 'o1, o2 i jeszcze 5 osób piszą…');
      expect(typingText(pl, names(14)), 'o1, o2 i jeszcze 12 osób piszą…');
      expect(typingText(pl, names(16)), 'o1, o2 i jeszcze 14 osób piszą…');
      expect(typingText(pl, names(24)), 'o1, o2 i jeszcze 22 osoby piszą…');
      expect(typingText(pl, names(27)), 'o1, o2 i jeszcze 25 osób piszą…');
      expect(typingText(en, names(4)), 'o1, o2 and 2 others are typing…');
    });
  });

  test('każdy powód blokady pisania ma tekst w obu językach', () {
    for (final block in WriteBlock.values) {
      final texts = {writeBlockText(pl, block), writeBlockText(en, block)};
      expect(texts, hasLength(2), reason: '$block');
      expect(texts.every((t) => t.trim().isNotEmpty), isTrue);
    }
    expect({
      for (final b in WriteBlock.values) writeBlockText(pl, b),
    }, hasLength(WriteBlock.values.length));
    expect(writeBlockText(pl, WriteBlock.muted), 'Wyciszono Cię w tym pokoju.');
  });

  group('błędy operacji na wiadomości', () {
    test('co się nie udało i dlaczego', () {
      expect(
        roomActionFailureText(
          pl,
          const RoomActionFailure(
            MessageAction.delete,
            'm1',
            Failure(FailureKind.forbidden),
          ),
        ),
        'Nie udało się usunąć wiadomości. Brak uprawnień do tej operacji.',
      );
      expect(
        roomActionFailureText(
          en,
          const RoomActionFailure(
            MessageAction.retry,
            'm1',
            Failure(FailureKind.network),
          ),
        ),
        startsWith('Could not send the message. '),
      );
    });

    test('znane kody serwera mają własny powód', () {
      String reason(String code) => roomActionFailureText(
        pl,
        RoomActionFailure(
          MessageAction.edit,
          'm1',
          Failure(FailureKind.server, code: code),
        ),
      );
      expect(
        reason('error-message-editing-blocked'),
        'Nie udało się zapisać zmian. Tej wiadomości nie można już edytować.',
      );
      expect(reason('error-message-size-exceeded'), endsWith('za długa.'));
      expect(reason('error-action-not-allowed'), endsWith('tej operacji.'));
      expect(reason('error-inny'), endsWith('(error-inny).'));
    });

    test('każda operacja ma inny tekst', () {
      final texts = {
        for (final action in MessageAction.values)
          roomActionFailureText(
            pl,
            RoomActionFailure(action, 'm', const Failure(FailureKind.network)),
          ),
      };
      expect(texts, hasLength(MessageAction.values.length));
    });
  });
}
