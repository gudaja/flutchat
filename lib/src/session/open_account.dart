import 'dart:async';

import 'package:drift/drift.dart' show QueryExecutor;
import 'package:flutchat/src/media/account_media.dart';
import 'package:flutchat/src/session/account.dart';
import 'package:flutchat/src/storage/account_database.dart';
import 'package:flutter/foundation.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_data/rc_data.dart';
import 'package:rc_realtime/rc_realtime.dart';
import 'package:rc_rest/rc_rest.dart';

/// Najdłuższe czekanie na odczyt zapamiętanych ustawień przy otwarciu konta.
///
/// W przeglądarce baza otwiera się dłużej, a czasem od nowa (`ReopeningExecutor`); ten limit
/// jest zabezpieczeniem na wypadek bazy, która nie odpowiada wcale.
const cacheWaitLimit = Duration(seconds: 10);

/// Prawdziwe konto: [DioRestApi], [DdpRealtime] i [SyncedAccount] na bazie w urządzeniu.
///
/// Nie czeka na sieć. Czeka tylko na odczyt ustawień i uprawnień zapamiętanych w bazie konta
/// (najwyżej [cacheWait]), żeby ekrany od pierwszej klatki miały dane z poprzedniej pracy.
/// Błąd odczytu nie przerywa otwarcia: konto startuje wtedy bez nich, a ustawienia, które
/// wczytają się później, przychodzą zwykłą zmianą w `watchSettings`.
///
/// Parametry [rest], [realtime] i [executor] zastępują w testach sieć i plik bazy.
Future<Account> openAccount(
  Session session, {
  required RcServerApi serverApi,
  required void Function() onTokenRejected,
  RcRestApi? rest,
  RcRealtime? realtime,
  QueryExecutor? executor,
  Duration cacheWait = cacheWaitLimit,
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
    // Bez zapamiętanych: domyślne, dopóki ustawienia nie przyjdą po połączeniu.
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

  try {
    await data.cacheRestored.timeout(cacheWait);
  } on TimeoutException {
    debugPrint('Ustawienia z pamięci: baza nie odpowiada, start bez nich');
  }

  return Account(
    api: api,
    realtime: live,
    data: data,
    threads: data.threads,
    operations: data.operations,
    roomOperations: data.roomOperations,
    moderation: switch (api) {
      final RcRoomModerationApi moderation => moderation,
      _ => null,
    },
    emojiStore: data,
    // Ustawienia są już wczytane z bazy, więc adresy plików znają CDN serwera.
    openMedia: () =>
        AccountMedia(session: session, api: api, settings: () => data.settings),
    permissionsCache: data,
    onClose: () async {
      closed = true;
      await status.cancel();
      await data.close();
      ownRest?.close();
    },
  );
}
