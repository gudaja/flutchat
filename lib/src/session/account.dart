import 'package:flutchat/src/downloads/download_log.dart';
import 'package:flutchat/src/e2ee/e2ee_cubit.dart';
import 'package:flutchat/src/e2ee/screens/e2ee_media.dart';
import 'package:flutchat/src/emoji/emoji_catalog_cubit.dart';
import 'package:flutchat/src/media/account_media.dart';
import 'package:flutchat/src/media/media_cache.dart' as cache;
import 'package:flutchat/src/permissions/permissions_cubit.dart';
import 'package:flutchat/src/preferences/memory_preferences.dart';
import 'package:flutchat/src/profile/own_user.dart';
import 'package:flutchat/src/room/composer_cubit.dart';
import 'package:flutchat/src/room/content/markdown_cache.dart';
import 'package:flutchat/src/room/presence_registry.dart';
import 'package:flutchat/src/uikit/app_actions.dart';
import 'package:flutchat/src/uikit/uikit_triggers.dart';
import 'package:flutchat/src/uikit/uikit_views.dart';
import 'package:flutchat/src/video_conf/video_conf_cubit.dart';
import 'package:rc_core/rc_core.dart';

/// Zalogowane konto złożone przez aplikację: klient REST, połączenie na żywo, dane
/// z synchronizacją oraz wspólne dla wszystkich ekranów pliki, emoji i uprawnienia.
final class Account {
  Account({
    required this.api,
    required this.realtime,
    required this.data,
    required this.threads,
    required this.operations,
    required this.roomOperations,
    required this._emojiStore,
    required this._openMedia,
    this.moderation,
    this.teams,
    this.invites,
    this.permissionsCache,
    this.commands,
    this.uiKit,
    this.archive,
    this.localSearch,
    this._preferences,
    this._wipeClosedMedia,
    this._onClose,
    this._openE2ee,
    this._deleteDatabase,
    this._downloads,
  });

  final RcRestApi api;

  /// Obecność, pisanie i powiadomienia. Wiadomości i pokoje aplikacja bierze z [data].
  final RcRealtime realtime;
  final AccountRepository data;

  /// Wątki: okno odpowiedzi, przeczytanie i obserwowanie.
  final ThreadRepository threads;

  /// Przypinanie, gwiazdki, zgłoszenia, dyskusje i skok do wiadomości.
  final MessageOperations operations;

  /// Operacje na pokojach: dołączenie, tworzenie, informacje, członkowie, pliki, ustawienia
  /// i powiadomienia pokoju.
  final RoomOperations roomOperations;

  /// Moderacja pokoju i karta użytkownika; null, gdy klient REST jej nie ma (atrapy).
  final RcRoomModerationApi? moderation;

  /// Zespoły (kanały zespołu, zamiana, opuszczenie, usunięcie) i odpowiedź na zaproszenie
  /// do pokoju; null, gdy klient REST ich nie ma (atrapy).
  final RcTeamsApi? teams;
  final RcRoomInviteApi? invites;

  /// Preferencje i własny status. Konto bez nich (np. w testach) trzyma je w pamięci,
  /// zaczynając od preferencji z logowania.
  late final PreferencesRepository preferences =
      _preferences ?? MemoryPreferences(session.me);
  final PreferencesRepository? _preferences;

  /// Własny status z czasem wygaśnięcia i statusy administratora; null, gdy klient REST
  /// ich nie obsługuje.
  RcStatusApi? get statusApi => switch (api) {
    final RcStatusApi status => status,
    _ => null,
  };

  /// Role uprawnień zapamiętane w bazie konta, dla `PermissionsCubit`. Null, gdy konto ich
  /// nie przechowuje (np. w testach).
  final PermissionsCache? permissionsCache;

  /// Komendy slash i akcje UiKit; null, gdy klient REST ich nie obsługuje (np. w testach).
  final RcCommandsApi? commands;
  final RcUiKitApi? uiKit;

  /// Lokalne archiwum i pobieranie historii (ARC-01, ARC-02) oraz szukanie w bazie urządzenia
  /// (SRCH-06); null, gdy konto ich nie ma (np. w testach).
  final MessageArchive? archive;
  final LocalMessageSearch? localSearch;
  final EmojiRepository _emojiStore;
  final AccountMedia Function() _openMedia;
  final Future<void> Function()? _wipeClosedMedia;
  final Future<void> Function()? _onClose;
  final E2eeCubit Function()? _openE2ee;
  final Future<void> Function()? _deleteDatabase;

  PermissionsCubit? _permissions;
  E2eeCubit? _e2ee;
  EmojiCatalogCubit? _emoji;
  AccountMedia? _media;
  bool _closed = false;

  T _create<T>(T Function() create) => _closed
      ? throw StateError('Konto ${session.accountKey} jest zamknięte')
      : create();

  /// Uprawnienia konta, jedne dla wszystkich ekranów. Powstają przy pierwszym użyciu:
  /// połączenie podaje nowemu słuchaczowi bieżący stan, więc nic nie umyka.
  PermissionsCubit get permissions =>
      _permissions ??= _create<PermissionsCubit>(
        () => PermissionsCubit(
          rest: api,
          realtime: realtime,
          cache: permissionsCache,
          me: me,
        ),
      );

  /// Pliki i obrazy konta (awatary, załączniki, wysyłki), z pamięcią podręczną konta.
  AccountMedia get media => _media ??= _create<AccountMedia>(_openMedia);

  /// Lista pobrań konta (SYS-09), także zanim ktoś otworzy [media]; konto bez niej (np.
  /// w testach) bierze listę z [media].
  DownloadLog get downloads => _downloads ?? media.downloads;
  final DownloadLog? _downloads;

  /// Emoji Unicode, własne emoji serwera i ostatnio używane.
  EmojiCatalogCubit get emoji => _emoji ??= _create<EmojiCatalogCubit>(
    () => EmojiCatalogCubit(_emojiStore, imageUrl: media.urls.customEmoji),
  );

  /// Klucze E2EE konta (stan, hasło, reset, zgoda na jawną wysyłkę), jedne dla wszystkich
  /// ekranów. Null, gdy konto nie ma klienta E2EE (np. w testach).
  E2eeCubit? get e2ee =>
      _e2ee ??= _openE2ee == null ? null : _create<E2eeCubit>(_openE2ee);

  /// Klucze E2EE zresetowano w tej sesji: serwer wylogował wtedy wszystkie sesje konta.
  bool get e2eKeysWereReset => _e2ee?.keysWereReset ?? false;

  OwnUser? _me;

  /// Imię, nazwa i awatar zalogowanego użytkownika na bieżąco; [session] ma je z logowania.
  OwnUser get me => _me ??= _create<OwnUser>(
    () => OwnUser(
      session.me,
      events: realtime.events,
      status: realtime.statusChanges,
      fetch: api.me,
    ),
  );

  /// Wspólny zbiór śledzonej obecności (lista pokoi i rozmowy).
  PresenceRegistry get presence => _presence ??= _create<PresenceRegistry>(
    () => PresenceRegistry(realtime, rest: api),
  );
  PresenceRegistry? _presence;

  /// Szkice pól wiadomości: w bazie konta i na serwerze.
  ComposerDrafts get drafts => _drafts ??= _create<ComposerDrafts>(
    () => ComposerDrafts(
      store: switch (data) {
        final DraftRepository store => store,
        _ => null,
      },
      api: switch (api) {
        final RcDraftsApi drafts => drafts,
        _ => null,
      },
      rooms: data.rooms.watchRooms(),
    ),
  );
  ComposerDrafts? _drafts;

  UiKitTriggers? _triggers;
  AccountMarkdown? _markdown;

  /// Odpowiedzi aplikacji UiKit na interakcje z tego konta.
  UiKitTriggers get uiKitTriggers => _triggers ??= _create<UiKitTriggers>(
    () => UiKitTriggers(events: realtime.events),
  );

  UiKitViewsCubit? _views;
  AppActionsCubit? _appActions;
  VideoConfCubit? _videoConf;

  /// Okna, panele i banery aplikacji; null bez klienta UiKit (np. w testach).
  UiKitViewsCubit? get uiKitViews => _views ??= switch (uiKit) {
    final RcUiKitApi api => _create<UiKitViewsCubit>(
      () => UiKitViewsCubit(api: api, triggers: uiKitTriggers),
    ),
    null => null,
  };

  /// Przyciski akcji aplikacji; null, gdy klient REST ich nie obsługuje.
  AppActionsCubit? get appActions => _appActions ??= switch (api) {
    final RcAppsApi apps => _create<AppActionsCubit>(
      () => AppActionsCubit(
        api: apps,
        events: realtime.events,
        status: realtime.statusChanges,
        crossOrigin: isCrossOrigin(session.baseUrl),
      ),
    ),
    _ => null,
  };

  /// Rozmowy wideo przez aplikację-dostawcę; null, gdy klient REST ich nie obsługuje.
  VideoConfCubit? get videoConf => _videoConf ??= switch (api) {
    final RcVideoConferenceApi calls => _create<VideoConfCubit>(
      () => VideoConfCubit(
        api: calls,
        signals: switch (realtime) {
          final RcVideoConferenceSignals signals => signals,
          _ => null,
        },
        myId: session.me.id,
        events: realtime.events,
        settings: data.watchSettings(),
      ),
    ),
    _ => null,
  };

  /// Opcje markdown z ustawień serwera i rozłożona treść wiadomości.
  AccountMarkdown get markdown => _markdown ??= _create<AccountMarkdown>(
    () => AccountMarkdown(data.watchSettings()),
  );

  Session get session => api.session;

  /// Po wylogowaniu: usuwa z urządzenia dane konta i jego pliki. Pamięć plików znika także
  /// wtedy, gdy w tej sesji nikt ich nie otworzył. Rzuca [RcException] z [data].
  Future<void> wipe() async {
    try {
      await data.wipe();
    } finally {
      final media = _media;
      if (media != null) {
        await media.wipe();
      } else {
        await (_wipeClosedMedia?.call() ??
            cache.wipeMediaCache(session.accountKey));
      }
      await deleteDecryptedMedia();
    }
  }

  /// Po wylogowaniu i [close]: usuwa samą bazę konta ([wipe] zostawia pustą bazę: plik
  /// z `-wal` i `-shm` albo bazę w OPFS lub IndexedDB).
  Future<void> deleteDatabase() async => _deleteDatabase?.call();

  /// Zamyka najpierw to, co korzysta z danych (emoji, uprawnienia, wysyłki), potem
  /// synchronizację, bazę i połączenia. Konto nie tworzy potem nowych obiektów.
  Future<void> close() async {
    // „Zakończ” z zasobnika zamyka sesję przed końcem procesu, a potem może ją zamknąć
    // jeszcze aplikacja.
    if (_closed) return;
    _closed = true;
    await _drafts?.close();
    _me?.dispose();
    _presence?.dispose();
    await _e2ee?.close();
    await _videoConf?.close();
    await _appActions?.close();
    await _views?.close();
    await _triggers?.close();
    await _markdown?.close();
    await _emoji?.close();
    await _permissions?.close();
    await _media?.close();
    await (_onClose?.call() ?? data.stop());
  }
}

/// Składa konto dla sesji: otwiera bazę, klienta REST i połączenie na żywo.
///
/// [onTokenRejected] wywołuje się, gdy serwer odrzuci token (REST 401 albo DDP `unauthorized`).
/// Fabryka jest wstrzykiwana, żeby testy mogły podać atrapy. Rzuca [RcException] albo błąd
/// otwarcia bazy.
typedef AccountFactory = Future<Account> Function(
  Session session, {
  required void Function() onTokenRejected,
});
