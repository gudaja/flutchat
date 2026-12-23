/// Archiwum lokalne (ARC-01) na żywym serwerze z polityką przechowywania.
///
/// Tylko na jednorazowym serwerze: ustawienia `RetentionPolicy_*` są globalne, więc test ich
/// nie zmienia, a serwer musi mieć je ustawione przy starcie: czyszczenie kanałów z limitem
/// do 2 minut i zadaniem co minutę (`RetentionPolicy_Advanced_Precision_Cron` = `* * * * *`).
///
/// `RC_RETENTION_URL=… RC_RETENTION_PASSWORD=… dart test -t live test/archive_live_test.dart`,
/// opcjonalnie `RC_RETENTION_ADMIN` (domyślnie `rcadmin`). Test zakłada własne konto
/// i kanały (`f19d-arc-…`) i usuwa je na końcu.
@Tags(['live'])
@Timeout(Duration(minutes: 8))
library;

import 'dart:io';
import 'dart:math';

import 'package:rc_core/rc_core.dart';
import 'package:rc_rest/rc_rest.dart';
import 'package:test/test.dart';

import 'support/live_support.dart';

final _env = Platform.environment;
final _url = _env['RC_RETENTION_URL'];
final _password = _env['RC_RETENTION_PASSWORD'];
final _admin = _env['RC_RETENTION_ADMIN'] ?? 'rcadmin';

void main() {
  final skip = _url == null || _password == null
      ? 'Brak RC_RETENTION_URL albo RC_RETENTION_PASSWORD'
      : null;

  group('archiwum na żywo', skip: skip, () {
    final serverApi = DioServerApi();
    final random = Random.secure();
    final run = List.generate(
      6,
      (_) => random.nextInt(36).toRadixString(36),
    ).join();
    late Uri base;
    late ServerSettings settings;
    late Session admin;
    late Session user;
    late DioRestApi rest;
    String? userId;
    final rooms = <String>{};

    setUpAll(() async {
      base = (await serverApi.discover(_url!)).baseUrl;
      settings = await serverApi.publicSettings(base);
      admin = await serverApi.login(base, user: _admin, password: _password!);
      final username = 'f19d-arc-$run';
      final password =
          'Pw-${List.generate(16, (_) => random.nextInt(36).toRadixString(36)).join()}';
      final created = await rawPost(admin, 'users.create', {
        'username': username,
        'name': 'Archiwum $run',
        'email': '$username@example.com',
        'password': password,
        'verified': true,
      });
      userId = (created['user']! as Json)['_id']! as String;
      user = await serverApi.login(base, user: username, password: password);
      rest = DioRestApi(user);
    });

    tearDownAll(() async {
      for (final rid in rooms) {
        await rawPost(admin, 'channels.delete', {
          'roomId': rid,
        }).catchError((Object _) => const <String, Object?>{});
      }
      if (userId case final id?) {
        await rawPost(admin, 'users.delete', {
          'userId': id,
          'confirmRelinquish': true,
        }).catchError((Object _) => const <String, Object?>{});
      }
      rest.close();
      serverApi.close();
    });

    Future<String> newChannel(String label) async {
      final created = await rawPost(user, 'channels.create', {
        'name': 'f19d-arc-$run-$label',
      });
      final rid = (created['channel']! as Json)['_id']! as String;
      rooms.add(rid);
      return rid;
    }

    Future<Message> send(String rid, String text) =>
        rest.sendMessage(id: newRcId(), rid: rid, text: text);

    test(
      'zwykły użytkownik widzi ustawienia i własną politykę pokoju',
      () async {
        final rid = await newChannel('wlasna');
        final global = RetentionPolicy.of(await rest.room(rid), settings);
        expect(global, isNotNull, reason: 'serwer bez polityki dla kanałów');
        expect(global!.maxAge, lessThanOrEqualTo(const Duration(minutes: 2)));

        await rawPost(admin, 'rooms.saveRoomSettings', {
          'rid': rid,
          'retentionEnabled': true,
          'retentionOverrideGlobal': true,
          'retentionMaxAge': 3,
          'retentionExcludePinned': true,
        });
        final room = await rest.room(rid);
        expect(room.retention?['overrideGlobal'], isTrue);
        final own = RetentionPolicy.of(room, settings)!;
        expect(own.maxAge, const Duration(days: 3));
        expect(own.excludePinned, isTrue);
      },
    );

    test(
      'usunięte po terminie zostają w archiwum, ręcznie usunięte znikają',
      () async {
        final rid = await newChannel('czyszczenie');
        final old = [
          for (final text in ['stara 1', 'stara 2', 'stara 3'])
            await send(rid, text),
        ];
        final manual = await send(rid, 'ręcznie');

        final client = await LiveClient.create(user, rest, settings);
        addTearDown(client.dispose);
        await client.account.archive.setEnabled(enabled: true);
        await client.start();
        await client.account.messages.openRoom(rid);
        await eventually('pobranie', () async {
          for (final m in [...old, manual]) {
            if (await client.local(m.id) == null) return 'brak ${m.text}';
          }
          return null;
        });

        await rest.deleteMessage(rid: rid, id: manual.id);
        await eventually(
          'ręczne usunięcie',
          () async =>
              await client.local(manual.id) == null ? null : 'jeszcze jest',
        );

        // Zadanie serwera usuwa je po limicie (do 2 min) i najbliższym uruchomieniu.
        await eventually('czyszczenie na serwerze', () async {
          final remote = await fullHistory(rest, rid);
          final left = old.where((m) => remote.containsKey(m.id));
          return left.isEmpty ? null : 'na serwerze ${left.length}';
        }, timeout: const Duration(minutes: 5));
        await eventually('archiwum', () async {
          for (final m in old) {
            final local = await client.local(m.id);
            if (local?.archivedAt == null) return '${m.text}: $local';
          }
          return null;
        });

        await send(rid, 'nowa');
        await eventually('oś', () async {
          final texts = [
            for (final m
                in await client.account.messages.watchTimeline(rid).first)
              m.text,
          ];
          return texts.take(4).join('|') == 'nowa|stara 3|stara 2|stara 1'
              ? null
              : '$texts';
        });

        // Przerwa w połączeniu i pełne uzupełnienie: archiwum zostaje.
        await client.cut();
        await client.restore();
        await client.account.whenIdle();
        for (final m in old) {
          expect((await client.local(m.id))?.archivedAt, isNotNull);
        }
        final hits = await client.account.search.search(
          const MessageSearchQuery(text: 'stara'),
        );
        expect(hits.hits, hasLength(3));
        client.expectNoErrors();
      },
    );

    test(
      'czyszczenie historii przez administratora (formularz) zawsze usuwa',
      () async {
        final rid = await newChannel('admin');
        final sent = [
          for (final text in ['pierwsza', 'druga']) await send(rid, text),
        ];
        final client = await LiveClient.create(user, rest, settings);
        addTearDown(client.dispose);
        await client.account.archive.setEnabled(enabled: true);
        await client.start();
        await client.account.messages.openRoom(rid);
        await eventually('pobranie', () async {
          for (final m in sent) {
            if (await client.local(m.id) == null) return 'brak ${m.text}';
          }
          return null;
        });

        // Jak formularz: początek domyślny w strefie przeglądarki, koniec „teraz”, bez
        // „włącznie”. Przy limicie kanałów do 2 min koniec mieści się w zapasie, z jakim
        // klient rozpoznaje granicę zadania polityki.
        await rawPost(admin, 'rooms.cleanHistory', {
          'roomId': rid,
          'oldest': '0001-01-01T00:00:00.000+01:00',
          'latest': DateTime.now().toUtc().toIso8601String(),
          'inclusive': false,
        });
        await eventually('usunięcie', () async {
          for (final m in sent) {
            final local = await client.local(m.id);
            if (local != null) return '${m.text}: ${local.archivedAt}';
          }
          return null;
        });
        client.expectNoErrors();
      },
    );
  });
}
