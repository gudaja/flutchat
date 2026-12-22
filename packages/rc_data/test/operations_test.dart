import 'package:rc_core/rc_core.dart';
import 'package:test/test.dart';

import 'support/harness.dart';

void main() {
  late Harness h;

  setUp(() async {
    h = Harness();
    h.server.addRoom('r1');
    await h.connect();
    await h.messages.openRoom('r1');
    await h.idle();
  });

  tearDown(() async {
    expect(h.errors, isEmpty);
    await h.dispose();
  });

  test(
    'przypięcie i gwiazdka: lokalnie od razu, potem wersja serwera',
    () async {
      final message = h.server.post('r1', 'ważne');
      await h.idle();
      h.realtime.disconnect();

      await h.operations.setPinned(message.id, pinned: true);
      await h.operations.setStarred(message.id, starred: true);
      var local = (await h.local(message.id))!;
      expect(local.pinned, isTrue);
      expect([for (final u in local.starred) u.id], [testMe.id]);

      await h.operations.setStarred(message.id, starred: false);
      await h.operations.setPinned(message.id, pinned: false);
      local = (await h.local(message.id))!;
      expect(local.pinned, isFalse);
      expect(local.starred, isEmpty);
      expect(h.server.calls.where((c) => c.startsWith('pinMessage')), [
        'pinMessage ${message.id} true',
        'pinMessage ${message.id} false',
      ]);

      h.realtime.connect();
      await h.idle();
      expect(await h.local(message.id), h.server.messages[message.id]);
    },
  );

  test('błąd serwera: stan lokalny bez zmian', () async {
    final message = h.server.post('r1', 'ważne');
    await h.idle();
    h.server.fail('pinMessage', const RcForbiddenException('Not allowed'));
    await expectLater(
      h.operations.setPinned(message.id, pinned: true),
      throwsA(isA<RcForbiddenException>()),
    );
    expect((await h.local(message.id))!.pinned, isFalse);
  });

  test(
    'nieprzeczytane od wiadomości: alert i ostatnio przeczytane przed nią',
    () async {
      final first = h.server.post('r1', 'pierwsza');
      final second = h.server.post('r1', 'druga');
      await h.idle();
      await h.rooms.markRead('r1');
      await h.idle();
      h.realtime.disconnect();

      await h.operations.markUnreadFrom(second.id);
      var entry = (await h.rooms.watchRoom('r1').first)!;
      expect(entry.subscription.alert, isTrue);
      expect(
        entry.subscription.lastSeen,
        second.ts.subtract(const Duration(milliseconds: 1)),
      );
      expect(entry.subscription.lastSeen!.isAfter(first.ts), isTrue);

      h.realtime.connect();
      await h.idle();
      entry = (await h.rooms.watchRoom('r1').first)!;
      expect(entry.subscription, h.server.subs['sub-r1']);
      expect(entry.subscription.unread, 1);
    },
  );

  test('nieprzeczytane od własnej wiadomości: odmowa serwera', () async {
    final own = h.server.post('r1', 'moja', author: meRef);
    await h.idle();
    await expectLater(
      h.operations.markUnreadFrom(own.id),
      throwsA(isA<RcForbiddenException>()),
    );
    expect((await h.rooms.watchRoom('r1').first)!.subscription.alert, isFalse);
  });

  test('zgłoszenie wiadomości', () async {
    final message = h.server.post('r1', 'spam');
    await h.operations.report(message.id, 'reklama');
    expect(h.server.reports, ['${message.id} reklama']);
  });

  test('dyskusja: pokój od razu na liście, z rodzicem', () async {
    final message = h.server.post('r1', 'temat');
    await h.idle();
    final rid = await h.operations.createDiscussion(
      parentRid: 'r1',
      name: 'Dyskusja',
      parentMessageId: message.id,
      reply: 'zaczynam',
    );
    final entry = (await h.rooms.watchRoom(rid).first)!;
    expect(entry.room!.parentRoomId, 'r1');
    expect(entry.room!.friendlyName, 'Dyskusja');
    expect(h.server.calls, contains('createDiscussion r1 Dyskusja'));
  });

  test('wiadomość lokalna bez zapytania, nieznana z serwera', () async {
    final known = h.server.post('r1', 'znana');
    await h.idle();
    expect((await h.operations.findMessage(known.id))!.text, 'znana');
    expect(h.server.count('message'), 0);

    h.realtime.disconnect();
    final unknown = h.server.post('r1', 'nieznana');
    final found = await h.operations.findMessage(unknown.id);
    expect(found!.text, 'nieznana');
    expect(h.server.count('message'), 1);
  });
}
