/// Pamięć ustawień i uprawnień na żywym serwerze: konto otwarte z siecią zapamiętuje dane,
/// a otwarte ponownie bez sieci ma je od pierwszej wartości.
///
/// `RC_URL=http://127.0.0.1:3000 RC_TEST_PASSWORD=… flutter test -t live test/session/live_test.dart`,
/// opcjonalnie `RC_USER` (domyślnie `alice`). Bez zmiennych test jest pomijany. Niczego na serwerze
/// nie zmienia; na końcu wylogowuje tylko własną sesję.
@Tags(['live'])
@Timeout(Duration(minutes: 2))
library;

import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutchat/src/permissions/permissions.dart';
import 'package:flutchat/src/permissions/permissions_cubit.dart';
import 'package:flutchat/src/session/account.dart';
import 'package:flutchat/src/session/open_account.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_rest/rc_rest.dart';

void main() {
  final env = Platform.environment;
  final url = env['RC_URL'];
  final password = env['RC_TEST_PASSWORD'];
  final user = env['RC_USER'] ?? 'alice';

  test(
    'ustawienia i uprawnienia z serwera są dostępne bez sieci',
    skip: url == null || password == null
        ? 'Brak RC_URL albo RC_TEST_PASSWORD'
        : null,
    () async {
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
      // Bez silnika interfejsu nie ma stanu „w tle”, o który pyta konto na telefonie.
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      final dir = await Directory.systemTemp.createTemp('flutchat_live');
      final file = File('${dir.path}/konto.sqlite');
      final serverApi = DioServerApi();
      final base = (await serverApi.discover(url!)).baseUrl;
      final session = await serverApi.login(
        base,
        user: user,
        password: password!,
      );
      Account? online;
      try {
        final fresh = await serverApi.publicSettings(base);
        online = await openAccount(
          session,
          serverApi: serverApi,
          onTokenRejected: () => fail('Token odrzucony'),
          executor: NativeDatabase(file),
        );
        final permissions = PermissionsCubit(
          rest: online.api,
          realtime: online.realtime,
          cache: online.permissionsCache,
        );
        await online.data.start();
        final settings = await online.data
            .watchSettings()
            .firstWhere((s) => s.values.isNotEmpty)
            .timeout(const Duration(seconds: 30));
        expect(settings.values.keys, containsAll(fresh.values.keys));
        final loaded = permissions.state.loaded
            ? permissions.state
            : await permissions.stream
                  .firstWhere((p) => p.loaded)
                  .timeout(const Duration(seconds: 30));
        expect(loaded.roles[PermissionIds.deleteOwnMessage], contains('user'));
        await permissions.close();
        await online.close();

        // Bez sieci: port, na którym nic nie słucha.
        final offlineSession = Session(
          baseUrl: Uri.parse('http://127.0.0.1:9'),
          userId: session.userId,
          authToken: session.authToken,
          me: session.me,
        );
        final offline = await openAccount(
          offlineSession,
          serverApi: DioServerApi(),
          onTokenRejected: () => fail('Token odrzucony'),
          executor: NativeDatabase(file),
        );
        final cached = await offline.data.watchSettings().first;
        expect(cached.values, settings.values);
        expect(cached.maxMessageLength, fresh.maxMessageLength);
        final startPermissions = PermissionsCubit(
          rest: offline.api,
          realtime: offline.realtime,
          cache: offline.permissionsCache,
        );
        expect(startPermissions.state, loaded);
        await startPermissions.close();
        await offline.data.wipe();
        await offline.close();
      } finally {
        await DioRestApi(session).logout();
        serverApi.close();
        driftRuntimeOptions.dontWarnAboutMultipleDatabases = false;
        debugDefaultTargetPlatformOverride = null;
        await dir.delete(recursive: true);
      }
    },
  );
}
