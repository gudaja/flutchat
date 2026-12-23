// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.g.dart';

// ignore_for_file: type=lint

/// The translations for Polish (`pl`).
class AppLocalizationsPl extends AppLocalizations {
  AppLocalizationsPl([String locale = 'pl']) : super(locale);

  @override
  String get appTitle => 'flutchat';

  @override
  String get loading => 'Wczytywanie…';

  @override
  String get retry => 'Spróbuj ponownie';

  @override
  String get cancel => 'Anuluj';

  @override
  String get close => 'Zamknij';

  @override
  String get back => 'Wróć';

  @override
  String get serverTitle => 'Połącz z serwerem';

  @override
  String get serverAddressLabel => 'Adres serwera';

  @override
  String get serverAddressHint => 'np. chat.firma.pl';

  @override
  String get serverConnect => 'Dalej';

  @override
  String get serverChecking => 'Sprawdzanie serwera…';

  @override
  String get serverInsecure =>
      'Połączenie bez szyfrowania (http). Hasło i wiadomości mogą zostać podejrzane w sieci.';

  @override
  String serverVersionOutdated(String version, String minimum) {
    return 'Serwer ma wersję $version, starszą niż wspierana ($minimum). Część funkcji może nie działać.';
  }

  @override
  String get serverVersionUnknown => 'Nie udało się rozpoznać wersji serwera.';

  @override
  String serverLogoLabel(String name) {
    return 'Logo serwera $name';
  }

  @override
  String get loginTitle => 'Zaloguj się';

  @override
  String get loginChangeServer => 'Zmień serwer';

  @override
  String get loginUserLabel => 'Nazwa użytkownika lub e-mail';

  @override
  String get loginPasswordLabel => 'Hasło';

  @override
  String get loginShowPassword => 'Pokaż hasło';

  @override
  String get loginHidePassword => 'Ukryj hasło';

  @override
  String get loginSubmit => 'Zaloguj';

  @override
  String get loginSigningIn => 'Logowanie…';

  @override
  String get loginSessionExpired => 'Sesja wygasła. Zaloguj się ponownie.';

  @override
  String get twoFactorTitle => 'Weryfikacja dwuetapowa';

  @override
  String get twoFactorTotp => 'Wpisz kod z aplikacji uwierzytelniającej.';

  @override
  String get twoFactorEmail => 'Wpisz kod wysłany e-mailem.';

  @override
  String get twoFactorEmailSent => 'Kod został wysłany na Twój adres e-mail.';

  @override
  String get twoFactorPassword => 'Potwierdź operację hasłem.';

  @override
  String get twoFactorCodeLabel => 'Kod';

  @override
  String get twoFactorVerify => 'Zweryfikuj';

  @override
  String get twoFactorResend => 'Wyślij kod ponownie';

  @override
  String get twoFactorChecking => 'Sprawdzanie kodu…';

  @override
  String get errorEmptyAddress => 'Podaj adres serwera.';

  @override
  String get errorInvalidAddress => 'To nie jest poprawny adres serwera.';

  @override
  String get errorEmptyCredentials => 'Podaj nazwę użytkownika i hasło.';

  @override
  String get errorEmptyCode => 'Wpisz kod.';

  @override
  String get errorNetwork =>
      'Brak połączenia z serwerem. Sprawdź adres i sieć.';

  @override
  String get errorNotAServer =>
      'Pod tym adresem nie działa serwer Rocket.Chat.';

  @override
  String get errorBadCredentials =>
      'Nieprawidłowa nazwa użytkownika lub hasło.';

  @override
  String get errorInvalidCode => 'Nieprawidłowy kod. Spróbuj ponownie.';

  @override
  String get errorRateLimited => 'Zbyt wiele prób. Spróbuj ponownie za chwilę.';

  @override
  String errorRateLimitedSeconds(int seconds) {
    String _temp0 = intl.Intl.pluralLogic(
      seconds,
      locale: localeName,
      other: 'Zbyt wiele prób. Spróbuj ponownie za $seconds sekundy.',
      many: 'Zbyt wiele prób. Spróbuj ponownie za $seconds sekund.',
      few: 'Zbyt wiele prób. Spróbuj ponownie za $seconds sekundy.',
      one: 'Zbyt wiele prób. Spróbuj ponownie za $seconds sekundę.',
    );
    return '$_temp0';
  }

  @override
  String get errorForbidden => 'Brak uprawnień do tej operacji.';

  @override
  String get errorServer => 'Serwer odrzucił żądanie.';

  @override
  String errorServerCode(String code) {
    return 'Serwer odrzucił żądanie ($code).';
  }

  @override
  String get errorSessionOpen =>
      'Nie udało się otworzyć konta na tym urządzeniu.';

  @override
  String get errorStorage =>
      'Nie udało się odczytać zapisanej sesji. Zaloguj się ponownie.';

  @override
  String get sessionNotPersistent =>
      'Systemowy magazyn haseł jest niedostępny. Sesja zostanie zapomniana po zamknięciu programu.';

  @override
  String get roomsSearch => 'Szukaj pokoju';

  @override
  String roomsSearchShortcut(String shortcut) {
    return 'Szukaj pokoju ($shortcut)';
  }

  @override
  String get roomsSearchClear => 'Wyczyść wyszukiwanie';

  @override
  String get roomsGroupFavorites => 'Ulubione';

  @override
  String get roomsGroupTeams => 'Zespoły';

  @override
  String get roomsGroupDiscussions => 'Dyskusje';

  @override
  String get roomsGroupChannels => 'Kanały';

  @override
  String get roomsGroupDirect => 'Rozmowy bezpośrednie';

  @override
  String get roomsGroupOther => 'Rozmowy';

  @override
  String get roomsShowList => 'Pokaż listę pokoi';

  @override
  String get roomsHideList => 'Zamknij listę pokoi';

  @override
  String get roomsNewChat => 'Nowa rozmowa';

  @override
  String get roomsHome => 'Strona główna';

  @override
  String roomsAccount(String name) {
    return 'Konto: $name';
  }

  @override
  String get roomsGroupMention => 'Wzmianka o grupie';

  @override
  String get roomsPresenceOnline => 'Online';

  @override
  String get roomsPresenceAway => 'Zaraz wracam';

  @override
  String get roomsPresenceBusy => 'Nie przeszkadzać';

  @override
  String get roomsPresenceOffline => 'Offline';

  @override
  String get roomsEmpty => 'Nie należysz jeszcze do żadnego pokoju.';

  @override
  String roomsNoMatches(String query) {
    return 'Brak pokoi pasujących do „$query”.';
  }

  @override
  String get roomsLoadFailed => 'Nie udało się wczytać pokoi.';

  @override
  String get roomsGroupUnread => 'Nieprzeczytane';

  @override
  String get roomsDisplay => 'Wyświetlanie';

  @override
  String get roomsActions => 'Więcej akcji';

  @override
  String get roomsSortBy => 'Sortuj według';

  @override
  String get roomsSortActivity => 'Aktywności';

  @override
  String get roomsSortName => 'Nazwy';

  @override
  String get roomsGroupBy => 'Grupuj';

  @override
  String get roomsGroupByUnread => 'Nieprzeczytane';

  @override
  String get roomsGroupByFavorites => 'Ulubione';

  @override
  String get roomsGroupByType => 'Typy';

  @override
  String roomUnread(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count nieprzeczytanej wiadomości',
      many: '$count nieprzeczytanych wiadomości',
      few: '$count nieprzeczytane wiadomości',
      one: '$count nieprzeczytana wiadomość',
    );
    return '$_temp0';
  }

  @override
  String get roomNewMessages => 'Nowe wiadomości';

  @override
  String get roomMention => 'Wzmianka o Tobie';

  @override
  String get roomSelect => 'Wybierz pokój z listy.';

  @override
  String get roomNotFound =>
      'Nie znaleziono pokoju albo nie należysz do niego.';

  @override
  String get roomFavoriteAdd => 'Dodaj do ulubionych';

  @override
  String get roomFavoriteRemove => 'Usuń z ulubionych';

  @override
  String get roomLoadFailed => 'Nie udało się wczytać rozmowy.';

  @override
  String get roomEmpty => 'Nie ma tu jeszcze wiadomości. Napisz pierwszą.';

  @override
  String get roomHistoryStart => 'Początek rozmowy';

  @override
  String get roomHistoryFailed => 'Nie udało się wczytać starszych wiadomości.';

  @override
  String get roomConnecting => 'Łączenie…';

  @override
  String get roomOffline => 'Brak połączenia. Wiadomości wyślemy, gdy wróci.';

  @override
  String get roomJumpToRecent => 'Przejdź do najnowszych';

  @override
  String roomNewMessagesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count nowej wiadomości',
      many: '$count nowych wiadomości',
      few: '$count nowe wiadomości',
      one: '$count nowa wiadomość',
    );
    return '$_temp0';
  }

  @override
  String get roomPanelInfo => 'Informacje o pokoju';

  @override
  String get roomPanelUser => 'Informacje o użytkowniku';

  @override
  String get roomPanelThreads => 'Wątki';

  @override
  String roomPanelThreadsUnread(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count nieprzeczytanego wątku',
      many: '$count nieprzeczytanych wątków',
      few: '$count nieprzeczytane wątki',
      one: '$count nieprzeczytany wątek',
    );
    return '$_temp0';
  }

  @override
  String get roomPanelThread => 'Wątek';

  @override
  String get roomPanelDiscussions => 'Dyskusje';

  @override
  String get roomPanelSearch => 'Szukaj wiadomości';

  @override
  String get roomPanelMentions => 'Wzmianki';

  @override
  String get roomPanelMembers => 'Członkowie';

  @override
  String get roomPanelAddMembers => 'Dodaj członków';

  @override
  String get roomPanelFiles => 'Pliki';

  @override
  String get roomPanelPinned => 'Przypięte wiadomości';

  @override
  String get roomPanelStarred => 'Wiadomości z gwiazdką';

  @override
  String get roomPanelNotifications => 'Ustawienia powiadomień';

  @override
  String get roomPanelEdit => 'Edytuj pokój';

  @override
  String get roomPanelMore => 'Opcje';

  @override
  String get roomPanelBack => 'Wstecz';

  @override
  String get settingsTitle => 'Ustawienia';

  @override
  String get settingsTheme => 'Motyw';

  @override
  String get themeSystem => 'Systemowy';

  @override
  String get themeLight => 'Jasny';

  @override
  String get themeDark => 'Ciemny';

  @override
  String get themeHighContrast => 'Wysoki kontrast';

  @override
  String get themeBlack => 'Czarny';

  @override
  String get settingsLanguage => 'Język';

  @override
  String get languageSystem => 'Systemowy';

  @override
  String get languagePolish => 'Polski';

  @override
  String get languageEnglish => 'English';

  @override
  String get preferencesTitle => 'Preferencje';

  @override
  String get preferencesSaveFailed =>
      'Nie udało się zapisać zmiany. Przywrócono poprzednią wartość.';

  @override
  String get preferencesAppearance => 'Wygląd i dostępność';

  @override
  String get preferencesFontSize => 'Rozmiar czcionki';

  @override
  String get preferencesDensity => 'Gęstość listy pokoi';

  @override
  String get preferencesDensityExtended => 'Rozszerzona';

  @override
  String get preferencesDensityMedium => 'Średnia';

  @override
  String get preferencesDensityCondensed => 'Zwarta';

  @override
  String get preferencesSidebarAvatars => 'Awatary na liście pokoi';

  @override
  String get preferencesPresence => 'Status';

  @override
  String get preferencesAutoAway => 'Automatycznie „Zaraz wracam”';

  @override
  String get preferencesIdleTime => 'Czas bezczynności';

  @override
  String preferencesMinutes(int minutes) {
    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other: '$minutes minut',
      few: '$minutes minuty',
      one: '$minutes minuta',
    );
    return '$_temp0';
  }

  @override
  String get preferencesMessages => 'Wiadomości';

  @override
  String get preferencesClock => 'Format godziny';

  @override
  String get preferencesByServer => 'Domyślnie';

  @override
  String get preferencesClock12 => '12-godzinny';

  @override
  String get preferencesClock24 => '24-godzinny';

  @override
  String get preferencesEnter => 'Enter';

  @override
  String get preferencesEnterNormal =>
      'Enter wysyła, Shift+Enter dodaje wiersz';

  @override
  String get preferencesEnterAlternative =>
      'Ctrl+Enter wysyła, Enter dodaje wiersz';

  @override
  String get preferencesEnterDesktop => 'Enter wysyła tylko na komputerze';

  @override
  String get preferencesThreadToChannel => 'Odpowiedź w wątku także na kanale';

  @override
  String get preferencesThreadToChannelDefault => 'Tylko pierwsza odpowiedź';

  @override
  String get preferencesThreadToChannelAlways => 'Zawsze';

  @override
  String get preferencesThreadToChannelNever => 'Nigdy';

  @override
  String get preferencesDisplayAvatars => 'Awatary przy wiadomościach';

  @override
  String get preferencesHideUsernames => 'Ukryj nazwy użytkowników';

  @override
  String get preferencesHideRoles => 'Ukryj role';

  @override
  String get preferencesUseEmojis => 'Emoji';

  @override
  String get preferencesAsciiEmoji => 'Zamieniaj :) na emoji';

  @override
  String get preferencesAutoImageLoad => 'Wczytuj obrazy automatycznie';

  @override
  String get preferencesCollapseMedia => 'Zwijaj multimedia';

  @override
  String get preferencesNotifications => 'Powiadomienia';

  @override
  String get preferencesDesktopLevel => 'Powiadomienia na komputerze';

  @override
  String get preferencesPushLevel => 'Powiadomienia na telefonie';

  @override
  String get preferencesEmailLevel => 'Powiadomienia e-mailem';

  @override
  String get preferencesLevelAll => 'Wszystkie wiadomości';

  @override
  String get preferencesLevelMentions => 'Wzmianki';

  @override
  String get preferencesLevelNothing => 'Nic';

  @override
  String get preferencesUnreadAlert => 'Kropka przy nieprzeczytanych';

  @override
  String get preferencesMuteFocused => 'Bez dźwięku w otwartej rozmowie';

  @override
  String get preferencesThisDevice => 'Na tym urządzeniu';

  @override
  String get preferencesEnableNotifications => 'Włącz powiadomienia';

  @override
  String get preferencesNotificationsDenied =>
      'Powiadomienia systemowe są zablokowane w ustawieniach systemu albo przeglądarki.';

  @override
  String get preferencesNotificationsUnavailable =>
      'Powiadomienia systemowe są niedostępne.';

  @override
  String get preferencesSystemNotifications => 'Powiadomienia systemowe';

  @override
  String get preferencesHideContent => 'Ukrywaj treść powiadomień';

  @override
  String get preferencesDeviceSound => 'Dźwięk powiadomień';

  @override
  String get preferencesCloseToTray => 'Zamykaj do zasobnika';

  @override
  String get preferencesSound => 'Dźwięk';

  @override
  String get preferencesNewMessageSound => 'Nowa wiadomość';

  @override
  String get preferencesNewRoomSound => 'Nowy pokój';

  @override
  String get preferencesSoundNone => 'Bez dźwięku';

  @override
  String get preferencesVolume => 'Głośność powiadomień';

  @override
  String get preferencesSidebar => 'Lista pokoi';

  @override
  String get statusCustom => 'Własny status…';

  @override
  String get statusDialogTitle => 'Ustaw status';

  @override
  String get statusPresence => 'Status';

  @override
  String get statusText => 'Opis statusu';

  @override
  String get statusTextHint => 'Możesz używać emoji.';

  @override
  String get statusClearAfter => 'Wyczyść po';

  @override
  String get statusClearAfterHint => 'Potem wraca status domyślny.';

  @override
  String get statusDurationForever => 'Nie czyść';

  @override
  String get statusDuration30Minutes => '30 minutach';

  @override
  String get statusDuration1Hour => '1 godzinie';

  @override
  String get statusDurationCustom => 'Wybierz datę i godzinę';

  @override
  String statusUntil(String time) {
    return 'do $time';
  }

  @override
  String get statusSave => 'Zapisz';

  @override
  String get statusSaveFailed => 'Nie udało się zmienić statusu.';

  @override
  String get notificationHiddenContent => 'Nowa wiadomość';

  @override
  String get notificationReply => 'Odpowiedz';

  @override
  String get notificationReplyPlaceholder => 'Napisz odpowiedź…';

  @override
  String get notificationOpen => 'Otwórz';

  @override
  String get notificationChannelName => 'Wiadomości';

  @override
  String get notificationChannelDescription => 'Nowe wiadomości i wzmianki';

  @override
  String get notificationTrayShow => 'Pokaż';

  @override
  String get notificationTrayHide => 'Ukryj';

  @override
  String get notificationTrayQuit => 'Zakończ';

  @override
  String get notificationTrayStatus => 'Status';

  @override
  String notificationTrayUnread(String label) {
    return 'Nieprzeczytane: $label';
  }

  @override
  String get logout => 'Wyloguj';

  @override
  String get logoutConfirmTitle => 'Wylogować się?';

  @override
  String get logoutConfirmBody =>
      'Dane konta zostaną usunięte z tego urządzenia.';

  @override
  String sysUserJoined(String user) {
    return '$user dołącza do kanału';
  }

  @override
  String sysUserLeft(String user) {
    return '$user opuszcza kanał';
  }

  @override
  String sysUserJoinedConversation(String user) {
    return '$user dołącza do rozmowy';
  }

  @override
  String sysUserJoinedTeam(String user) {
    return '$user dołącza do zespołu';
  }

  @override
  String sysUserLeftTeam(String user) {
    return '$user opuszcza zespół';
  }

  @override
  String sysUserAdded(String user, String target) {
    return '$user dodaje $target';
  }

  @override
  String sysUserInvited(String user, String target) {
    return '$user zaprasza $target do pokoju';
  }

  @override
  String sysUserRejectedInvitation(String user) {
    return '$user odrzuca zaproszenie do pokoju';
  }

  @override
  String sysUserRemoved(String user, String target) {
    return '$user usuwa $target';
  }

  @override
  String sysRoomRenamed(String user, String name) {
    return '$user zmienia nazwę pokoju na $name';
  }

  @override
  String sysWelcome(String user) {
    return 'Witamy, $user.';
  }

  @override
  String get sysMessageRemoved => 'Wiadomość usunięta';

  @override
  String sysUserAddedToTeam(String user, String target) {
    return '$user dodaje @$target do zespołu';
  }

  @override
  String sysUserRemovedFromTeam(String user, String target) {
    return '$user usuwa @$target z zespołu';
  }

  @override
  String sysRoomConvertedToTeam(String user, String room) {
    return '$user zmienia #$room w zespół';
  }

  @override
  String sysRoomConvertedToChannel(String user, String room) {
    return '$user zmienia #$room w kanał';
  }

  @override
  String sysRoomRemovedFromTeam(String user, String room) {
    return '$user usuwa #$room z zespołu';
  }

  @override
  String sysRoomDeletedFromTeam(String user, String room) {
    return '$user usuwa pokój #$room';
  }

  @override
  String sysRoomAddedToTeam(String user, String room) {
    return '$user dodaje #$room do zespołu';
  }

  @override
  String sysUserMuted(String user, String target) {
    return '$user wycisza $target';
  }

  @override
  String sysUserUnmuted(String user, String target) {
    return '$user cofa wyciszenie $target';
  }

  @override
  String sysUserBanned(String user, String target) {
    return '$user wyklucza $target z pokoju';
  }

  @override
  String sysUserUnbanned(String user, String target) {
    return '$user cofa wykluczenie $target';
  }

  @override
  String sysRoleAdded(String user, String target, String role) {
    return '$user nadaje $target rolę: $role';
  }

  @override
  String sysRoleRemoved(String user, String target, String role) {
    return '$user odbiera $target rolę: $role';
  }

  @override
  String sysRoleAddedUnknown(String user, String target) {
    return '$user nadaje nową rolę: $target';
  }

  @override
  String sysRoleRemovedUnknown(String user, String target) {
    return '$user odbiera rolę: $target';
  }

  @override
  String get roleOwner => 'właściciel';

  @override
  String get roleModerator => 'moderator';

  @override
  String get roleLeader => 'lider';

  @override
  String sysRoomArchived(String user) {
    return '$user archiwizuje pokój';
  }

  @override
  String sysRoomUnarchived(String user) {
    return '$user przywraca pokój z archiwum';
  }

  @override
  String sysRoomSetReadOnly(String user) {
    return '$user ustawia pokój tylko do odczytu';
  }

  @override
  String sysRoomRemovedReadOnly(String user) {
    return '$user wyłącza tryb tylko do odczytu';
  }

  @override
  String sysRoomAllowedReacting(String user) {
    return '$user zezwala na reakcje';
  }

  @override
  String sysRoomDisallowedReacting(String user) {
    return '$user wyłącza reakcje';
  }

  @override
  String sysRoomTypeChanged(String user, String type) {
    return '$user zmienia typ pokoju na $type';
  }

  @override
  String sysRoomTypeChangedUnknown(String user) {
    return '$user zmienia typ pokoju';
  }

  @override
  String get sysRoomTypePublic => 'publiczny';

  @override
  String get sysRoomTypePrivate => 'prywatny';

  @override
  String sysRoomTopicChanged(String user, String topic) {
    return '$user zmienia temat pokoju na: $topic';
  }

  @override
  String sysRoomDescriptionChanged(String user, String description) {
    return '$user zmienia opis pokoju na: $description';
  }

  @override
  String sysRoomAnnouncementChanged(String user, String announcement) {
    return '$user zmienia ogłoszenie pokoju na: $announcement';
  }

  @override
  String get sysNone => '(brak)';

  @override
  String sysRoomAvatarChanged(String user) {
    return '$user zmienia awatar pokoju';
  }

  @override
  String sysE2eEnabled(String user) {
    return '$user włącza szyfrowanie E2E w tym pokoju';
  }

  @override
  String sysE2eDisabled(String user) {
    return '$user wyłącza szyfrowanie E2E w tym pokoju';
  }

  @override
  String sysMessagePinned(String user) {
    return '$user przypina wiadomość';
  }

  @override
  String sysDiscussionCreated(String user, String name) {
    return '$user rozpoczyna dyskusję: $name';
  }

  @override
  String sysDiscussionCreatedUnnamed(String user) {
    return '$user rozpoczyna dyskusję';
  }

  @override
  String sysVideoConference(String user) {
    return '$user rozpoczyna konferencję wideo';
  }

  @override
  String get sysEncrypted => 'Zaszyfrowana wiadomość';

  @override
  String sysAbacRemovedUser(String user) {
    return 'Reguły ABAC usuwają $user z pokoju';
  }

  @override
  String sysAbacRemovedUsers(String user, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count osoby',
      many: '$count osób',
      few: '$count osoby',
      one: '$count osobę',
    );
    return '$user zmienia atrybuty pokoju; reguły ABAC usuwają $_temp0';
  }

  @override
  String get sysLivechatStarted => 'Czat rozpoczęty';

  @override
  String get sysLivechatClosed => 'Rozmowa zamknięta';

  @override
  String sysLivechatClosedComment(String comment) {
    return 'Rozmowa zamknięta: $comment';
  }

  @override
  String get sysLivechatVideoCall => 'Nowe żądanie połączenia wideo';

  @override
  String get sysLivechatNavigation => 'Nowa nawigacja odwiedzającego';

  @override
  String get sysLivechatTransfer => 'Rozmowa przekazana';

  @override
  String get sysLivechatTranscript => 'Wysłano transkrypcję czatu';

  @override
  String get sysOmnichannelOnHold => 'Czat zawieszony';

  @override
  String get sysOmnichannelResumed => 'Czat wznowiony';

  @override
  String get sysOmnichannelPriority => 'Zmieniono priorytet';

  @override
  String get sysOmnichannelSla => 'Zmieniono zasady SLA';

  @override
  String get sysUnknown => 'Wiadomość systemowa';

  @override
  String get dateToday => 'Dzisiaj';

  @override
  String get dateYesterday => 'Wczoraj';

  @override
  String get messageEdited => 'edytowano';

  @override
  String messageEditedToday(String time) {
    return 'Edytowano dzisiaj o $time';
  }

  @override
  String messageEditedYesterday(String time) {
    return 'Edytowano wczoraj o $time';
  }

  @override
  String messageEditedOn(String date, String time) {
    return 'Edytowano $date o $time';
  }

  @override
  String messageEditedBy(String edited, String user) {
    return '$edited przez $user';
  }

  @override
  String get messageTileAddReaction => 'Dodaj reakcję';

  @override
  String get messageTileQuote => 'Cytuj';

  @override
  String get messageTileReplyInThread => 'Odpowiedz w wątku';

  @override
  String get messageTileForward => 'Przekaż';

  @override
  String get messageTileMore => 'Więcej';

  @override
  String get messageTileNotSent => 'Nie wysłano';

  @override
  String get messageTileWaiting => 'Czeka na sieć';

  @override
  String get messageTileRetry => 'Ponów';

  @override
  String get messageTileDelete => 'Usuń';

  @override
  String get messageTilePinned => 'Przypięta';

  @override
  String get messageTileStarred => 'Oznaczona gwiazdką';

  @override
  String get messageTileUnread => 'Nieprzeczytane wiadomości';

  @override
  String get messageMenuLabel => 'Akcje wiadomości';

  @override
  String get messageMenuQuickReactions => 'Szybkie reakcje';

  @override
  String get messageMenuOtherReaction => 'Inna reakcja…';

  @override
  String get messageMenuEdit => 'Edytuj';

  @override
  String get messageMenuCopyText => 'Kopiuj tekst';

  @override
  String get messageMenuCopyLink => 'Kopiuj link';

  @override
  String get messageMenuCopied => 'Skopiowano do schowka.';

  @override
  String get messageMenuPin => 'Przypnij';

  @override
  String get messageMenuUnpin => 'Odepnij';

  @override
  String get messageMenuStar => 'Dodaj gwiazdkę';

  @override
  String get messageMenuUnstar => 'Usuń gwiazdkę';

  @override
  String get messageMenuMarkUnread => 'Oznacz jako nieprzeczytane';

  @override
  String get messageMenuReplyPrivately => 'Odpowiedz prywatnie';

  @override
  String get messageMenuReport => 'Zgłoś';

  @override
  String get messageMenuDeleteTitle => 'Usunąć wiadomość?';

  @override
  String get messageMenuDeleteBody =>
      'Wiadomość zniknie dla wszystkich. Tego nie można cofnąć.';

  @override
  String get messageMenuReportTitle => 'Zgłoś wiadomość';

  @override
  String get messageMenuReportReason => 'Powód zgłoszenia';

  @override
  String get messageMenuReported => 'Zgłoszenie wysłane.';

  @override
  String get messageMenuPinFailed => 'Nie udało się zmienić przypięcia.';

  @override
  String get messageMenuStarFailed => 'Nie udało się zmienić gwiazdki.';

  @override
  String get messageMenuUnreadFailed =>
      'Nie udało się oznaczyć jako nieprzeczytane.';

  @override
  String get messageMenuReportFailed => 'Nie udało się wysłać zgłoszenia.';

  @override
  String get messageMenuOpenFailed => 'Nie udało się otworzyć rozmowy.';

  @override
  String get messageBodyCopyCode => 'Kopiuj kod';

  @override
  String get messageBodySpoiler => 'Spoiler, naciśnij, aby odsłonić';

  @override
  String get contentDownload => 'Pobierz';

  @override
  String get contentDownloadCancel => 'Przerwij pobieranie';

  @override
  String get contentDownloading => 'Pobieranie…';

  @override
  String contentDownloadProgress(int percent) {
    return 'Pobieranie… $percent%';
  }

  @override
  String get contentDownloadDone => 'Zapisano';

  @override
  String get contentDownloadFailed => 'Nie udało się pobrać pliku.';

  @override
  String get contentImageFailed => 'Nie udało się wczytać obrazu.';

  @override
  String get contentImageRetry => 'Wczytaj ponownie';

  @override
  String get contentCollapse => 'Zwiń';

  @override
  String get contentExpand => 'Rozwiń';

  @override
  String get contentLinkPreview => 'Podgląd linku';

  @override
  String get contentGoToMessage => 'Przejdź do wiadomości';

  @override
  String contentViewerPosition(int index, int count) {
    return '$index z $count';
  }

  @override
  String get contentViewerPrevious => 'Poprzedni obraz';

  @override
  String get contentViewerNext => 'Następny obraz';

  @override
  String contentReactedBy(String emoji, String names) {
    return 'Reakcja $emoji: $names';
  }

  @override
  String get contentReactionYou => 'Ty';

  @override
  String contentReactionNames(String first, String last) {
    return '$first i $last';
  }

  @override
  String contentReactionMore(String names, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'jeszcze $count osoby',
      many: 'jeszcze $count osób',
      few: 'jeszcze $count osoby',
      one: 'jeszcze $count osoba',
    );
    return '$names i $_temp0';
  }

  @override
  String get contentViewThread => 'Zobacz wątek';

  @override
  String contentThreadReplies(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count odpowiedzi',
      many: '$count odpowiedzi',
      few: '$count odpowiedzi',
      one: '$count odpowiedź',
    );
    return '$_temp0';
  }

  @override
  String get contentFollowThread => 'Obserwuj wątek';

  @override
  String get contentUnfollowThread => 'Przestań obserwować wątek';

  @override
  String get contentViewDiscussion => 'Zobacz dyskusję';

  @override
  String contentDiscussionMessages(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count wiadomości',
      many: '$count wiadomości',
      few: '$count wiadomości',
      one: '$count wiadomość',
      zero: 'Brak wiadomości',
    );
    return '$_temp0';
  }

  @override
  String contentWithTime(String text, String time) {
    return '$text, $time';
  }

  @override
  String get contentLinkCheckTitle => 'Otworzyć link?';

  @override
  String contentLinkCheckBody(String host) {
    return 'Tekst linku wygląda jak inny adres. Link prowadzi do: $host';
  }

  @override
  String get contentLinkCheckOpen => 'Otwórz';

  @override
  String typingOne(String name) {
    return '$name pisze…';
  }

  @override
  String typingTwo(String first, String second) {
    return '$first i $second piszą…';
  }

  @override
  String typingThree(String first, String second, String third) {
    return '$first, $second i $third piszą…';
  }

  @override
  String typingMany(String first, String second, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'jeszcze $count osoby',
      many: 'jeszcze $count osób',
      few: 'jeszcze $count osoby',
      one: 'jeszcze $count osoba',
    );
    return '$first, $second i $_temp0 piszą…';
  }

  @override
  String get writeBlockArchived => 'Ten pokój jest zarchiwizowany.';

  @override
  String get writeBlockBlockedByMe =>
      'Ta osoba jest przez Ciebie zablokowana. Odblokuj ją, aby pisać.';

  @override
  String get writeBlockBlockedByOther => 'Nie możesz pisać do tej osoby.';

  @override
  String get writeBlockReadOnly => 'Ten pokój jest tylko do odczytu.';

  @override
  String get writeBlockMuted => 'Wyciszono Cię w tym pokoju.';

  @override
  String get actionRetryFailed => 'Nie udało się wysłać wiadomości.';

  @override
  String get actionDiscardFailed =>
      'Nie udało się usunąć niewysłanej wiadomości.';

  @override
  String get actionEditFailed => 'Nie udało się zapisać zmian.';

  @override
  String get actionDeleteFailed => 'Nie udało się usunąć wiadomości.';

  @override
  String get actionReactFailed => 'Nie udało się zmienić reakcji.';

  @override
  String get errorMessageTooLong => 'Wiadomość jest za długa.';

  @override
  String get errorEditingBlocked => 'Tej wiadomości nie można już edytować.';

  @override
  String get errorDeletingBlocked => 'Tej wiadomości nie można już usunąć.';

  @override
  String get previewNoMessages => 'Brak wiadomości';

  @override
  String previewYou(String text) {
    return 'Ty: $text';
  }

  @override
  String previewAuthor(String author, String text) {
    return '$author: $text';
  }

  @override
  String get previewAttachment => 'Wysłano załącznik';

  @override
  String get previewMessage => 'Wiadomość';

  @override
  String a11yAuthorTime(String author, String time) {
    return '$author, $time';
  }

  @override
  String a11yReactions(String list) {
    return 'Reakcje: $list';
  }

  @override
  String a11yReaction(String emoji, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count osoby',
      many: '$count osób',
      few: '$count osoby',
      one: '$count osoba',
    );
    return '$emoji: $_temp0';
  }

  @override
  String a11yThreadReplies(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count odpowiedzi w wątku',
      many: '$count odpowiedzi w wątku',
      few: '$count odpowiedzi w wątku',
      one: '$count odpowiedź w wątku',
    );
    return '$_temp0';
  }

  @override
  String get a11yEdited => 'Edytowano';

  @override
  String get a11ySending => 'Wysyłanie';

  @override
  String get a11yNotSent => 'Nie wysłano';

  @override
  String get a11yWaiting => 'Czeka na sieć';

  @override
  String get a11yImage => 'Obraz';

  @override
  String get a11yAudio => 'Nagranie dźwiękowe';

  @override
  String get a11yVideo => 'Wideo';

  @override
  String get a11yFile => 'Plik';

  @override
  String get a11yQuote => 'Cytat';

  @override
  String a11yAttachmentNamed(String kind, String name) {
    return '$kind: $name';
  }

  @override
  String get directorySearchHint => 'Szukaj osób i pokoi';

  @override
  String get directorySectionMyRooms => 'Moje pokoje';

  @override
  String get directorySectionPeople => 'Osoby';

  @override
  String get directorySectionChannels => 'Pozostałe kanały';

  @override
  String get directoryEmptyQuery => 'Wpisz nazwę osoby lub pokoju.';

  @override
  String get directorySearching => 'Szukam…';

  @override
  String directoryNoResults(String query) {
    return 'Brak wyników dla „$query”.';
  }

  @override
  String get directorySearchFailed => 'Nie udało się wyszukać.';

  @override
  String directorySelected(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Wybrano $count osoby',
      many: 'Wybrano $count osób',
      few: 'Wybrano $count osoby',
      one: 'Wybrano $count osobę',
    );
    return '$_temp0';
  }

  @override
  String directoryLimit(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count osoby',
      many: '$count osób',
      few: '$count osoby',
      one: '$count osobę',
    );
    return 'Rozmowa grupowa może mieć oprócz Ciebie najwyżej $_temp0.';
  }

  @override
  String get directoryStartConversation => 'Rozpocznij rozmowę';

  @override
  String get directoryOpenFailed => 'Nie udało się otworzyć rozmowy.';

  @override
  String get directoryTitle => 'Nowa rozmowa';

  @override
  String get directoryClearSearch => 'Wyczyść';

  @override
  String get directoryHelp =>
      'Zaznacz jedną osobę, aby napisać do niej bezpośrednio, albo kilka, aby założyć rozmowę grupową.';

  @override
  String composerPlaceholder(String room) {
    return 'Wiadomość do $room';
  }

  @override
  String get composerSend => 'Wyślij';

  @override
  String get composerSendFailed => 'Nie udało się wysłać wiadomości.';

  @override
  String get composerEditing => 'Edytowanie wiadomości';

  @override
  String get composerEditingHint => 'Esc anuluje · Enter zapisuje';

  @override
  String get composerToolbar => 'Formatowanie';

  @override
  String get composerMoreFormatting => 'Więcej formatowania';

  @override
  String get composerBold => 'Pogrubienie';

  @override
  String get composerItalic => 'Kursywa';

  @override
  String get composerStrike => 'Przekreślenie';

  @override
  String get composerInlineCode => 'Kod w tekście';

  @override
  String get composerCodeBlock => 'Blok kodu';

  @override
  String get composerBulletedList => 'Lista punktowana';

  @override
  String get composerNumberedList => 'Lista numerowana';

  @override
  String get composerLink => 'Link';

  @override
  String composerCounter(int length, int max) {
    return '$length / $max';
  }

  @override
  String get composerEmoji => 'Emoji';

  @override
  String get composerAttach => 'Dołącz pliki';

  @override
  String get composerSuggestionsPeople => 'Osoby';

  @override
  String get composerSuggestionsRooms => 'Kanały';

  @override
  String get composerSuggestionsEmoji => 'Emoji';

  @override
  String get composerSuggestionRecent => 'Z ostatnich wiadomości';

  @override
  String get composerMentionAll => 'Powiadom wszystkich w tym pokoju';

  @override
  String get composerMentionHere => 'Powiadom aktywnych w tym pokoju';

  @override
  String get composerRemoveQuote => 'Usuń cytat';

  @override
  String get composerQuoteUnavailable => 'Wiadomość niedostępna';

  @override
  String get composerDropFiles => 'Upuść pliki, aby je wysłać';

  @override
  String get composerPickFailed => 'Nie udało się odczytać plików.';

  @override
  String get emojiPicker => 'Wybór emoji';

  @override
  String get emojiSearch => 'Szukaj';

  @override
  String get emojiRecent => 'Ostatnio używane';

  @override
  String get emojiRecentEmpty => 'Brak emoji';

  @override
  String get emojiCustom => 'Własne serwera';

  @override
  String get emojiSearchEmpty => 'Brak pasujących emoji';

  @override
  String get emojiGroupSmileys => 'Buźki i ludzie';

  @override
  String get emojiGroupNature => 'Zwierzęta i natura';

  @override
  String get emojiGroupFood => 'Jedzenie i napoje';

  @override
  String get emojiGroupActivities => 'Aktywności';

  @override
  String get emojiGroupTravel => 'Podróże i miejsca';

  @override
  String get emojiGroupObjects => 'Przedmioty';

  @override
  String get emojiGroupSymbols => 'Symbole';

  @override
  String get emojiGroupFlags => 'Flagi';

  @override
  String get emojiSkinTone => 'Odcień skóry';

  @override
  String get emojiSkinToneDefault => 'Bez odcienia';

  @override
  String emojiSkinToneValue(int tone) {
    return 'Odcień $tone';
  }

  @override
  String get uploadRejectedDisabled =>
      'Wysyłanie plików jest wyłączone na serwerze.';

  @override
  String get uploadRejectedDirect =>
      'W rozmowach bezpośrednich nie można wysyłać plików.';

  @override
  String uploadRejectedEmpty(String name) {
    return 'Plik $name jest pusty.';
  }

  @override
  String uploadRejectedTooLarge(String name, String max) {
    return 'Plik $name jest większy niż $max.';
  }

  @override
  String uploadRejectedType(String name) {
    return 'Serwer nie przyjmuje plików tego typu ($name).';
  }

  @override
  String get uploadQueued => 'Czeka…';

  @override
  String uploadProgress(int percent) {
    return 'Wysyłanie… $percent%';
  }

  @override
  String get uploadConfirming => 'Tworzenie wiadomości…';

  @override
  String get uploadUncertain =>
      'Nie wiadomo, czy plik został wysłany. Ponów, aby sprawdzić.';

  @override
  String get uploadFailed => 'Nie udało się wysłać pliku.';

  @override
  String get uploadCancelled => 'Wysyłanie przerwane';

  @override
  String uploadRetryNamed(String name) {
    return 'Ponów wysyłanie $name';
  }

  @override
  String uploadCancelNamed(String name) {
    return 'Przerwij wysyłanie $name';
  }

  @override
  String uploadDismissNamed(String name) {
    return 'Usuń $name z listy';
  }

  @override
  String get uploadsLabel => 'Wysyłane pliki';

  @override
  String uploadDialogTitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Wyślij $count pliku',
      many: 'Wyślij $count plików',
      few: 'Wyślij $count pliki',
      one: 'Wyślij plik',
    );
    return '$_temp0';
  }

  @override
  String uploadRemove(String name) {
    return 'Usuń $name';
  }

  @override
  String get uploadDescription => 'Opis';

  @override
  String get uploadDescriptionHint => 'Opis pliku (opcjonalnie)';
}
