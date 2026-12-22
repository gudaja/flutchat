import 'dart:async';

import 'package:drift/drift.dart' show QueryExecutor;
import 'package:flutchat/src/session/account.dart';
import 'package:flutchat/src/storage/account_database.dart';
import 'package:flutter/foundation.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_data/rc_data.dart';
import 'package:rc_realtime/rc_realtime.dart';
import 'package:rc_rest/rc_rest.dart';

/// Prawdziwe konto: [DioRestApi], [DdpRealtime] i [SyncedAccount] na bazie w urządzeniu.
///
/// Parametry [rest], [realtime] i [executor] zastępują w testach sieć i plik bazy.
Future<Account> openAccount(
  Session session, {
  required RcServerApi serverApi,
  required void Function() onTokenRejected,
  RcRestApi? rest,
  RcRealtime? realtime,
  QueryExecutor? executor,
}) async {
  late final SyncedAccount data;
  final ownRest = rest == null
      ? DioRestApi(session, onUnauthorized: onTokenRejected)
      : null;
  final api = rest ?? ownRest!;
  final live =
      realtime ??
      DdpRealtime(
        session,
        useRealName: () => data.settings.useRealName,
        log: kDebugMode ? debugPrint : null,
      );
  data = SyncedAccount(
    session: session,
    rest: api,
    realtime: live,
    // Konto otwiera się także bez sieci; ustawienia przychodzą po połączeniu.
    settings: const ServerSettings({}),
    executor: executor ?? openAccountDatabase(session.accountKey),
    onError: (error, stackTrace) =>
        debugPrint('Synchronizacja: ${error.runtimeType}\n$stackTrace'),
  );

  var closed = false;
  Future<void> refreshSettings() async {
    try {
      final settings = await serverApi.publicSettings(session.baseUrl);
      if (!closed) data.replaceSettings(settings);
    } on RcException catch (error) {
      // Zostają poprzednie; kolejna próba przy następnym połączeniu.
      debugPrint('Ustawienia serwera: ${error.runtimeType}');
    }
  }

  // Zmiany z czasu przerwy nie przychodzą zdarzeniami, dlatego po każdym połączeniu
  // pobieramy ustawienia od nowa.
  final status = live.statusChanges.listen((status) {
    if (status == RealtimeStatus.connected) unawaited(refreshSettings());
    if (status == RealtimeStatus.unauthorized) onTokenRejected();
  });

  return Account(
    api: api,
    realtime: live,
    data: data,
    onClose: () async {
      closed = true;
      await status.cancel();
      await data.close();
      ownRest?.close();
    },
  );
}
