import 'dart:async';

import 'package:drift/drift.dart' show QueryExecutor;
import 'package:flutchat/src/downloads/download_log.dart';
import 'package:flutchat/src/e2ee/e2ee_cubit.dart';
import 'package:flutchat/src/e2ee/e2ee_files.dart';
import 'package:flutchat/src/e2ee/secure_e2e_key_store.dart';
import 'package:flutchat/src/media/account_media.dart';
import 'package:flutchat/src/media/metered_network.dart';
import 'package:flutchat/src/session/account.dart';
import 'package:flutchat/src/session/account_database_files.dart';
import 'package:flutchat/src/session/database_encryption.dart';
import 'package:flutchat/src/storage/account_database.dart';
import 'package:flutchat/src/storage/database_cipher.dart';
import 'package:flutchat/src/storage/switchable_executor.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleState, WidgetsBinding;
import 'package:rc_core/rc_core.dart';
import 'package:rc_data/rc_data.dart';
import 'package:rc_e2ee/rc_e2ee.dart';
import 'package:rc_realtime/rc_realtime.dart';
import 'package:rc_rest/rc_rest.dart';

/// Najdłuższe czekanie na odczyt zapamiętanych ustawień przy otwarciu konta.
///
/// W przeglądarce baza otwiera się dłużej, a czasem od nowa (`ReopeningExecutor`); ten limit
/// jest zabezpieczeniem na wypadek bazy, która nie odpowiada wcale.
const cacheWaitLimit = Duration(seconds: 10);

/// Aplikacja w tle na telefonie albo tablecie. Komputer i przeglądarka zawsze dają fałsz:
/// schowane okno nadal ma szybko zauważać brak serwera, bo pokazuje powiadomienia.
bool phoneInBackground() =>
    !kIsWeb &&
    switch (defaultTargetPlatform) {
      TargetPlatform.android ||
      TargetPlatform.iOS => switch (WidgetsBinding.instance.lifecycleState) {
        AppLifecycleState.hidden || AppLifecycleState.paused => true,
        _ => false,
      },
      _ => false,
    };

/// Prawdziwe konto: [DioRestApi], [DdpRealtime] i [SyncedAccount] na bazie w urządzeniu.
///
/// Nie czeka na sieć. Czeka tylko na odczyt ustawień i uprawnień zapamiętanych w bazie konta
/// (najwyżej [cacheWait]), żeby ekrany od pierwszej klatki miały dane z poprzedniej pracy.
/// Błąd odczytu nie przerywa otwarcia: konto startuje wtedy bez nich, a ustawienia, które
/// wczytają się później, przychodzą zwykłą zmianą w `watchSettings`.
///
/// Szyfrowanie end-to-end: klient E2EE z kluczami w systemowym magazynie haseł
/// ([SecureE2eKeyStore], osobno dla każdego konta) startuje po odczycie zapamiętanych ustawień
/// i po każdym ich pobraniu, tylko gdy serwer ma `E2E_Enable` (inaczej żadnych zapytań
/// `e2e.*`); w przeglądarce bez secure context jest wyłączony. Odrzucony token (wylogowanie
/// przez serwer) usuwa klucze z urządzenia, tak jak wylogowanie (`Account.wipe`), chyba że
/// trzymają losowe hasło, którego użytkownik jeszcze nie zapisał.
///
/// Szyfrowanie bazy (F-09, [encryption]): przed otwarciem bazy klucz z magazynu haseł; bez
/// klucza do zaszyfrowanej bazy otwarcie rzuca [DatabaseKeyException], zanim powstanie
/// cokolwiek innego. Otwarta baza jest przełączana razem z wyborem użytkownika, a wylogowanie
/// usuwa razem z bazą jej klucz.
///
/// Parametry [rest], [realtime], [executor] i [e2eKeys] zastępują w testach sieć, plik bazy
/// i magazyn kluczy; [databaseDirectory] zastępuje katalog plików baz.
Future<Account> openAccount(
  Session session, {
  required RcServerApi serverApi,
  required void Function() onTokenRejected,
  DatabaseEncryption? encryption,
  RcRestApi? rest,
  RcRealtime? realtime,
  QueryExecutor? executor,
  E2eKeyStore? e2eKeys,
  Duration cacheWait = cacheWaitLimit,
  @visibleForTesting String? databaseDirectory,
}) async {
  final databaseName = accountDatabaseName(session.accountKey);
  DatabaseKeyHolder? databaseKey;
  if (executor == null) {
    // Ponowne logowanie, zanim zniknęła baza z wylogowania: baza zostaje w użyciu.
    cancelAccountDeletion(databaseName, directory: databaseDirectory);
    // Przed wszystkim innym: konto bez klucza do bazy nie otwiera połączeń.
    databaseKey = DatabaseKeyHolder(await encryption?.prepare(session));
  }
  late final SyncedAccount data;
  var closed = false;
  // Po odrzuceniu tokenu E2EE nie startuje ponownie (np. po spóźnionym pobraniu ustawień).
  var e2eStopped = false;
  E2eClient? e2e;
  final keyStore = e2eKeys ?? SecureE2eKeyStore(session.accountKey);

  // Klucze z niezapisanym losowym hasłem zostają do ponownego logowania: serwer ma klucz
  // prywatny zaszyfrowany tym hasłem, a użytkownik go nie zna, więc usunięcie po jednym 401
  // (pośrednik, restart serwera) kasowałoby jedyną kopię. Pozostałe klucze odtworzy hasło E2E.
  Future<void> stopAfterRejection(E2eClient client) async {
    await client.stop(forgetLocalKeys: false);
    final E2eLocalKeys? local;
    try {
      local = await keyStore.read();
    } on Object {
      return;
    }
    if (!closed && local != null && local.randomPassword == null) {
      await keyStore.delete();
    }
  }

  void tokenRejected() {
    // Spóźnione 401 od zamkniętego konta nie może usunąć kluczy nowego logowania (ten sam
    // magazyn konta).
    if (!closed) {
      e2eStopped = true;
      if (e2e case final client?) unawaited(stopAfterRejection(client));
    }
    onTokenRejected();
  }

  final ownRest = rest == null
      ? DioRestApi(session, onUnauthorized: tokenRejected)
      : null;
  final api = rest ?? ownRest!;
  final live =
      realtime ??
      DdpRealtime(
        session,
        useRealName: () => data.settings.useRealName,
        inBackground: phoneInBackground,
        log: kDebugMode ? debugPrint : null,
      );
  // E2EE wymaga klienta REST z punktami `e2e.*` (w testach atrapa może ich nie mieć).
  final e2eApi = api is RcE2eApi ? api as RcE2eApi : null;
  if (e2eApi != null) {
    e2e = E2eClient(
      api: e2eApi,
      store: keyStore,
      // Wyłączone, dopóki ustawienia serwera nie powiedzą inaczej.
      settings: E2eSettings.fromValues(const {}),
      requestRoomKey: switch (live) {
        final RcE2eRealtime realtime => realtime.requestE2eKey,
        _ => null,
      },
      logger: kDebugMode ? (message) => debugPrint('E2EE: $message') : null,
    );
  }
  final client = e2e;
  final connection = executor == null
      ? openAccountDatabase(
          session.accountKey,
          key: databaseKey,
          directory: databaseDirectory,
        )
      : null;
  final switchable = switch (connection?.executor) {
    final SwitchableExecutor switchable => switchable,
    _ => null,
  };
  data = SyncedAccount(
    session: session,
    rest: api,
    realtime: live,
    // Bez zapamiętanych: domyślne, dopóki ustawienia nie przyjdą po połączeniu.
    settings: const ServerSettings({}),
    executor: executor ?? connection!,
    sharedDatabase: kIsWeb,
    onError: (error, stackTrace) =>
        debugPrint('Synchronizacja: ${error.runtimeType}\n$stackTrace'),
    e2ee: client == null
        ? null
        : E2eClientCipher(
            client,
            api: e2eApi!,
            siteUrl: session.baseUrl,
            useRealName: () => data.settings.useRealName,
            quoteChainLimit: () =>
                data.settings.integer('Message_QuoteChainLimit', orElse: 2),
          ),
  );
  // Listy spoza bazy (przypięte, gwiazdki, wzmianki, wyszukiwanie, wątki, pojedyncze
  // wiadomości) są odszyfrowane tak samo jak synchronizacja.
  if (api case final DioRestApi dio when client != null) {
    dio
      ..messageTransform = data.messageTransform
      ..fileTransform = e2eRoomFiles(client, e2eApi!);
  }

  Future<void> startE2e() async {
    if (closed || e2eStopped || client == null) return;
    // `E2E_Enable` jest zawsze w ustawieniach publicznych. Bez niego ustawień jeszcze nie ma
    // (pierwsze logowanie, baza nie odpowiedziała): klient zostaje w `notStarted`, więc
    // wiadomość z pokoju szyfrowanego czeka, zamiast dostać trwałą blokadę „pokój nie jest
    // już szyfrowany” z propozycją wysłania jawnie.
    if (!data.settings.values.containsKey('E2E_Enable')) return;
    await client.start(settings: E2eSettings.fromValues(data.settings.values));
  }

  Future<void> refreshSettings() async {
    try {
      final settings = await serverApi.publicSettings(session.baseUrl);
      if (!closed) {
        data.replaceSettings(settings);
        await startE2e();
      }
    } on RcException catch (error) {
      // Zostają poprzednie; kolejna próba przy następnym połączeniu.
      debugPrint('Ustawienia serwera: ${error.runtimeType}');
    }
  }

  // Zmiany z czasu przerwy nie przychodzą zdarzeniami, dlatego po każdym połączeniu
  // pobieramy ustawienia od nowa.
  final status = live.statusChanges.listen((status) {
    if (status == RealtimeStatus.connected) unawaited(refreshSettings());
    if (status == RealtimeStatus.unauthorized) tokenRejected();
  });

  try {
    await data.cacheRestored.timeout(cacheWait);
  } on TimeoutException {
    debugPrint('Ustawienia z pamięci: baza nie odpowiada, start bez nich');
  }
  // Po restarcie: klucze z magazynu i ustawienia z bazy, bez czekania na sieć.
  unawaited(startE2e());
  // Baza w innym stanie niż wybór użytkownika przełącza się w tle.
  if (switchable != null && databaseKey != null) {
    encryption?.attach(session, switchable, databaseKey);
  }

  // Lista pobrań z bazy konta (SYS-09): przerwane przy ostatnim zamknięciu stają się
  // nieudane z ponowieniem.
  final downloads = DownloadLog(store: _SyncedDownloads(data));
  unawaited(downloads.load());

  return Account(
    downloads: downloads,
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
    teams: api is RcTeamsApi ? api as RcTeamsApi : null,
    invites: api is RcRoomInviteApi ? api as RcRoomInviteApi : null,
    emojiStore: data,
    // Ustawienia są już wczytane z bazy, więc adresy plików znają CDN serwera.
    openMedia: () => AccountMedia(
      downloads: downloads,
      session: session,
      api: api,
      settings: () => data.settings,
      connection: live.statusChanges,
      pendingUploads: data,
      archive: data.archive,
      metered: meteredNetwork(),
      changes: data.search.watchChanges(),
      encryption: client == null
          ? null
          : E2eUploadEncryption(
              client,
              e2eApi!,
              transform: data.messageTransform,
            ),
    ),
    permissionsCache: data,
    openE2ee: client == null
        ? null
        : () => E2eeCubit(
            client,
            allowPlaintext: data.allowPlaintext,
            keysPersistent: () => switch (keyStore) {
              final SecureE2eKeyStore store => store.isPersistent,
              _ => true,
            },
          ),
    commands: api is RcCommandsApi ? api as RcCommandsApi : null,
    uiKit: api is RcUiKitApi ? api as RcUiKitApi : null,
    archive: data.archive,
    localSearch: data.search,
    preferences: data.preferences,
    onClose: () async {
      closed = true;
      if (switchable != null) {
        encryption?.detach(session.accountKey, switchable);
      }
      await status.cancel();
      await data.close();
      await client?.dispose();
      ownRest?.close();
    },
    // Baza z testów ([executor]) nie leży w pliku ani w przeglądarce.
    deleteDatabase: executor != null
        ? null
        : () async {
            try {
              await deleteAccountDatabase(
                databaseName,
                directory: databaseDirectory,
              );
            } finally {
              // Klucz znika także wtedy, gdy plik zostaje do usunięcia przy starcie
              // (Windows): zostanie nieczytelny.
              await encryption?.forget(session.accountKey);
            }
          },
  );
}

/// Lista pobrań w bazie konta.
final class _SyncedDownloads implements DownloadRecordStore {
  const _SyncedDownloads(this._data);

  final SyncedAccount _data;

  @override
  Future<Map<String, Json>> readDownloads() => _data.readDownloads();

  @override
  void saveDownload(String id, Json? record) => _data.saveDownload(id, record);
}
