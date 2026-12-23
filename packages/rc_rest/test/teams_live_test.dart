@Tags(['live'])
@Timeout(Duration(minutes: 3))
library;

import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_rest/rc_rest.dart';
import 'package:test/test.dart';

/// Zespoły na żywym serwerze (`RcTeamsApi`). Zmienne jak w `live_test.dart`: `RC_URL`,
/// `RC_TEST_PASSWORD`, opcjonalnie `RC_USER` i `RC_USER2`.
///
/// Alice zakłada zespół `f11-zespoly-…` z bobem i kanały w nim. Testy idą po kolei na tym
/// samym zespole. Wszystko, co powstało, jest usuwane na końcu, także po błędzie.
void main() {
  final env = Platform.environment;
  final url = env['RC_URL'];
  final password = env['RC_TEST_PASSWORD'];
  final user1 = env['RC_USER'] ?? 'alice';
  final user2 = env['RC_USER2'] ?? 'bob';
  final skip = url == null || password == null
      ? 'Brak RC_URL albo RC_TEST_PASSWORD'
      : null;

  group('live zespoły', skip: skip, () {
    final server = DioServerApi();
    late DioRestApi alice;
    late DioRestApi bob;
    final rooms = <String>[];
    final teams = <String>[];
    final suffix = newRcId().substring(0, 6).toLowerCase();
    late String prefix;
    late Team team;
    late String channel;
    late String group;
    late String loose;

    Future<String> create(
      String name, {
      String? teamId,
      bool private = false,
    }) async {
      final room = await alice.createRoom(
        CreateRoomRequest(
          name: name,
          private: private,
          members: [user2],
          // Kanał od razu w zespole; grupa przez dodanie istniejącej.
          teamId: private ? null : teamId,
        ),
      );
      rooms.add(room.id);
      if (teamId != null && private) {
        await alice.addTeamRooms(teamId, [room.id]);
      } else if (teamId != null) {
        expect(room.teamId, teamId);
      }
      return room.id;
    }

    setUpAll(() async {
      final baseUrl = (await server.discover(url!)).baseUrl;
      alice = DioRestApi(
        await server.login(baseUrl, user: user1, password: password!),
      );
      bob = DioRestApi(
        await server.login(baseUrl, user: user2, password: password),
      );
      prefix = 'f11-zespoly-$suffix';
      final main = await alice.createRoom(
        CreateRoomRequest(name: prefix, team: true, members: [user2]),
      );
      rooms.add(main.id);
      team = await alice.teamInfo(main.teamId!);
      teams.add(team.id);
      channel = await create('$prefix-k', teamId: team.id);
      group = await create('$prefix-g', teamId: team.id, private: true);
      loose = await create('$prefix-luzem');
    });

    tearDownAll(() async {
      for (final id in teams) {
        await _raw(alice.session, 'teams.delete', {
          'teamId': id,
        }).catchError((Object _) => const <String, Object?>{});
      }
      for (final id in rooms) {
        await _raw(alice.session, 'rooms.delete', {
          'roomId': id,
        }).catchError((Object _) => const <String, Object?>{});
      }
      await alice.logout().catchError((Object _) {});
      await bob.logout().catchError((Object _) {});
      alice.close();
      bob.close();
      server.close();
    });

    Future<String?> codeOf(Future<void> Function() action) async {
      try {
        await action();
        return null;
      } on RcApiException catch (e) {
        return e.code ?? 'bez-kodu';
      } on RcForbiddenException catch (e) {
        return e.code ?? 'forbidden';
      }
    }

    test('informacje, lista kanałów, filtr nazwy i strony', () async {
      expect(team.name, prefix);
      expect(team.private, isFalse);
      final all = await alice.teamRooms(team.id);
      expect(all.total, 2);
      expect({for (final r in all.rooms) r.id}, {channel, group});
      expect(all.rooms.every((r) => r.teamId == team.id), isTrue);
      final filtered = await alice.teamRooms(team.id, filter: '$prefix-g');
      expect(filtered.rooms.single.id, group);
      expect(filtered.rooms.single.private, isTrue);
      final page = await alice.teamRooms(team.id, count: 1, offset: 1);
      expect(page.rooms, hasLength(1));
      expect(page.total, 2);
    });

    test(
      'moje zespoły (teams.list): zespół z liczbą kanałów i członków',
      () async {
        final all = <TeamSummary>[];
        while (true) {
          final page = await bob.myTeams(offset: all.length);
          all.addAll(page.teams);
          if (page.teams.isEmpty || all.length >= page.total) break;
        }
        final mine = all.singleWhere((t) => t.id == team.id);
        expect(mine.name, prefix);
        expect(mine.roomId, team.roomId);
        expect(mine.private, isFalse);
        expect(mine.channels, 2, reason: 'bez głównego pokoju');
        expect(mine.members, 2);
        expect(mine.createdAt, isNotNull);
      },
    );

    test('autoJoin: włączenie, filtr i wyłączenie', () async {
      final on = await alice.setTeamRoomAutoJoin(channel, autoJoin: true);
      expect(on.autoJoin, isTrue);
      final auto = await alice.teamRooms(
        team.id,
        type: TeamRoomFilter.autoJoin,
      );
      expect(auto.rooms.single.id, channel);
      expect(auto.rooms.single.autoJoin, isTrue);
      final off = await alice.setTeamRoomAutoJoin(channel, autoJoin: false);
      expect(off.autoJoin, isFalse);
      expect(
        (await alice.teamRooms(team.id, type: TeamRoomFilter.autoJoin)).total,
        0,
      );
    });

    test('członek bez uprawnień nie zmienia kanałów zespołu', () async {
      expect(
        await codeOf(() => bob.setTeamRoomAutoJoin(channel, autoJoin: true)),
        isNotNull,
      );
      expect(
        await codeOf(() => bob.removeTeamRoom(team.id, channel)),
        isNotNull,
      );
      expect(await codeOf(() => bob.addTeamRooms(team.id, [loose])), isNotNull);
    });

    test('dodanie istniejącego kanału i wyjęcie z zespołu', () async {
      final available = await alice.roomsAvailableForTeams('$prefix-luz');
      expect(available.map((r) => r.id), contains(loose));
      final added = await alice.addTeamRooms(team.id, [loose]);
      expect(added.single.id, loose);
      expect(
        await codeOf(() => alice.addTeamRooms(team.id, [loose])),
        TeamErrorCodes.roomAlreadyInTeam,
      );
      expect((await alice.teamRooms(team.id)).total, 3);
      await alice.removeTeamRoom(team.id, loose);
      expect((await alice.teamRooms(team.id)).total, 2);
      expect((await alice.room(loose)).teamId, isNull);
    });

    test('kanały użytkownika z ostatnim właścicielem', () async {
      final mine = await alice.teamRoomsOfUser(
        team.id,
        alice.session.userId,
        canUserDelete: true,
      );
      expect({for (final r in mine.rooms) r.id}, {channel, group});
      expect(mine.rooms.every((r) => r.isLastOwner), isTrue);
      final bobs = await alice.teamRoomsOfUser(team.id, bob.session.userId);
      expect(bobs.rooms.every((r) => !r.isLastOwner), isTrue);
    });

    test(
      'podpowiedź zespołów i zamiana kanału w zespół i z powrotem',
      () async {
        final found = await alice.teamsAutocomplete(prefix);
        expect(found.map((t) => t.id), contains(team.roomId));
        expect(found.map((t) => t.teamId), contains(team.id));
        await alice.convertToTeam(loose, RoomType.channel);
        final converted = await alice.room(loose);
        expect(converted.teamMain, isTrue);
        teams.add(converted.teamId!);
        final privateRoom = await create('$prefix-gp', private: true);
        await alice.convertToTeam(privateRoom, RoomType.privateGroup);
        final convertedGroup = await alice.room(privateRoom);
        expect(convertedGroup.teamMain, isTrue);
        teams.add(convertedGroup.teamId!);
        await alice.convertTeamToChannel(convertedGroup.teamId!);
        expect((await alice.room(privateRoom)).teamMain, isFalse);
        teams.remove(convertedGroup.teamId);
      },
    );

    test('usunięcie członka z zespołu razem z wybranym kanałem', () async {
      await alice.removeTeamMember(
        team.id,
        bob.session.userId,
        rooms: [channel],
      );
      final members = await alice.roomMembers(channel, RoomType.channel);
      expect(
        members.members.map((m) => m.user.id),
        isNot(contains(bob.session.userId)),
      );
      final groupMembers = await alice.roomMembers(
        group,
        RoomType.privateGroup,
      );
      expect(
        groupMembers.members.map((m) => m.user.id),
        contains(bob.session.userId),
      );
      expect(await codeOf(() => bob.teamInfo(team.id)), isNull);
    });

    test('ostatni właściciel nie opuści zespołu', () async {
      expect(
        await codeOf(() => alice.leaveTeam(team.id)),
        TeamErrorCodes.lastOwner,
      );
    });

    test('usunięcie zespołu z wybranymi kanałami', () async {
      await alice.deleteTeam(team.id, roomsToRemove: [group]);
      teams.remove(team.id);
      expect(await codeOf(() => alice.room(team.roomId)), isNotNull);
      expect(await codeOf(() => alice.room(group)), isNotNull);
      final kept = await alice.room(channel);
      expect(kept.teamId, isNull);
    });

    test('odpowiedź na zaproszenie bez zaproszenia to błąd serwera', () async {
      // Status `INVITED` powstaje tylko przy federacji; bez niej serwer odmawia.
      expect(
        await codeOf(() => alice.replyToInvite(channel, accept: true)),
        isNotNull,
      );
    });
  });
}

Future<Json> _raw(Session session, String endpoint, Json body) async {
  final response = await Dio().postUri<String>(
    apiUri(session.baseUrl, endpoint),
    data: jsonEncode(body),
    options: Options(
      responseType: ResponseType.plain,
      validateStatus: (_) => true,
      headers: {
        'content-type': 'application/json',
        'X-User-Id': session.userId,
        'X-Auth-Token': session.authToken,
      },
    ),
  );
  return jsonDecode(response.data!) as Json;
}
