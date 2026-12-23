import 'dart:async';

import 'package:flutchat/src/first_sync/first_sync_gate.dart';
import 'package:flutchat/src/rooms/room_links.dart';
import 'package:flutchat/src/session/account.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';

import '../helpers/fakes.dart';

/// Lista pokoi, która nie przychodzi, albo rozmowa, której serwer nie otworzy.
class _Rooms extends FakeRoomRepository {
  bool hang = false;
  final opened = <List<String>>[];
  Exception? openError;

  /// Lista, która przyjdzie później (pierwsza synchronizacja).
  Stream<List<RoomEntry>>? later;

  @override
  Stream<List<RoomEntry>> watchRooms({bool includeHidden = false}) =>
      later ?? (hang ? const Stream.empty() : super.watchRooms());

  @override
  Future<String> openDirectMessage(List<String> usernames) async {
    opened.add(usernames);
    if (openError case final Exception error) throw error;
    return 'dm';
  }
}

void main() {
  late FakeAccounts accounts;
  late _Rooms rooms;
  late Account account;

  setUp(() async {
    rooms = _Rooms()
      ..current = [
        testRoom('rC', 'ogolny'),
        testRoom('rP', 'tajny', type: RoomType.privateGroup),
        testRoom('rD', 'ola', type: RoomType.direct),
        testRoom('rL', 'gosc', type: RoomType.omnichannel),
        // Ta sama nazwa co kanał: link `group/` ma pierwszeństwo dla grupy.
        testRoom('rP2', 'wspolna', type: RoomType.privateGroup),
        testRoom('rC2', 'wspolna'),
      ];
    accounts = FakeAccounts()..rooms = rooms;
    account = await accounts.call(testSession(), onTokenRejected: () {});
  });

  tearDown(() async {
    for (final account in accounts.created) {
      await account.close();
    }
  });

  Future<String?> find(RoomLinkKind? kind, String name) =>
      findLinkedRoom(account, kind, name);

  group('findLinkedRoom', () {
    test('kanał i grupa po nazwie albo rid', () async {
      expect(await find(RoomLinkKind.channel, 'ogolny'), 'rC');
      expect(await find(RoomLinkKind.channel, 'rC'), 'rC');
      expect(await find(RoomLinkKind.group, 'tajny'), 'rP');
      expect(await find(RoomLinkKind.group, 'rP'), 'rP');
    });

    test('typ z linku tylko podpowiada wśród kanałów i grup', () async {
      // Kanał zamieniony na grupę prywatną: stary link `channel/` dalej działa.
      expect(await find(RoomLinkKind.channel, 'tajny'), 'rP');
      expect(await find(RoomLinkKind.group, 'wspolna'), 'rP2');
      expect(await find(RoomLinkKind.channel, 'wspolna'), 'rC2');
    });

    test('rozmowa bezpośrednia: rid, login z listy, potem serwer', () async {
      expect(await find(RoomLinkKind.direct, 'rD'), 'rD');
      expect(await find(RoomLinkKind.direct, 'ola'), 'rD');
      expect(rooms.opened, isEmpty);
      expect(await find(RoomLinkKind.direct, 'bob'), 'dm');
      expect(rooms.opened, [
        ['bob'],
      ]);
    });

    test('typy się nie mieszają', () async {
      // Nazwa rozmowy bezpośredniej to login: nie otwiera jej link do kanału.
      expect(await find(RoomLinkKind.channel, 'ola'), isNull);
      expect(await find(RoomLinkKind.channel, 'gosc'), isNull);
      expect(await find(RoomLinkKind.live, 'rL'), 'rL');
      expect(await find(RoomLinkKind.live, 'ogolny'), isNull);
    });

    test('serwer nie otworzy rozmowy: null, bez wyjątku', () async {
      rooms.openError = const RcApiException('error-invalid-user');
      expect(await find(RoomLinkKind.direct, 'nikt'), isNull);
    });

    test('lista nie przychodzi: po czasie null, rozmowę z loginem otwiera '
        'serwer', () async {
      rooms.hang = true;
      expect(
        await findLinkedRoom(
          account,
          RoomLinkKind.channel,
          'ogolny',
          wait: Duration.zero,
        ),
        isNull,
      );
      expect(
        await findLinkedRoom(
          account,
          RoomLinkKind.direct,
          'ola',
          wait: Duration.zero,
        ),
        'dm',
      );
    });

    testWidgets('czeka na pierwszą synchronizację tyle co bramka listy pokoi', (
      tester,
    ) async {
      // Link z zimnego startu wykonuje się zaraz po zalogowaniu, a lista pokoi przychodzi
      // dopiero po pierwszej synchronizacji (duże konto, wolny serwer).
      final late = StreamController<List<RoomEntry>>();
      addTearDown(late.close);
      rooms.later = late.stream;
      String? found;
      var done = false;
      unawaited(
        findLinkedRoom(account, RoomLinkKind.channel, 'ogolny').then((rid) {
          found = rid;
          done = true;
        }),
      );
      await tester.pump(firstSyncTimeout - const Duration(seconds: 5));
      expect(done, isFalse);
      late.add(rooms.current);
      await tester.pump();
      expect(found, 'rC');
    });

    test('pusta nazwa i nieznany pokój', () async {
      expect(await find(RoomLinkKind.channel, ''), isNull);
      expect(await find(RoomLinkKind.channel, 'brak'), isNull);
      expect(rooms.opened, isEmpty);
    });
  });

  group('adresy', () {
    test('roomLinkLocation: pokój, wątek, wiadomość', () {
      expect(roomLinkLocation('r1'), '/pokoj/r1');
      expect(roomLinkLocation('r1', messageId: 'm1'), '/pokoj/r1?msg=m1');
      expect(
        roomLinkLocation('r1', messageId: 'm1', threadId: 't1'),
        '/pokoj/r1/watek/t1?msg=m1',
      );
      expect(roomLinkLocation('r1', messageId: ''), '/pokoj/r1');
    });

    test(
      'resolveRoomLink: nieznany pokój to komunikat o braku pokoju',
      () async {
        expect(
          await resolveRoomLink(
            account,
            RoomLinkKind.channel,
            'ogolny',
            messageId: 'm2',
          ),
          '/pokoj/rC?msg=m2',
        );
        expect(
          await resolveRoomLink(account, RoomLinkKind.group, 'brak'),
          '/pokoj-nieznany',
        );
      },
    );
  });
}
