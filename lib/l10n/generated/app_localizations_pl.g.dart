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
  String get certTitle => 'Niezaufany certyfikat serwera';

  @override
  String get certChangedTitle => 'Certyfikat serwera się zmienił';

  @override
  String certIntro(String host) {
    return 'Nie udało się potwierdzić tożsamości serwera $host. Może to być serwer firmowy z własnym certyfikatem albo ktoś, kto się pod niego podszywa. Zaufaj certyfikatowi tylko wtedy, gdy odcisk zgadza się z tym od administratora.';
  }

  @override
  String certChangedIntro(String host) {
    return 'Serwer $host pokazał inny certyfikat niż ten, któremu zaufano wcześniej. Jeśli administrator nie zapowiadał wymiany certyfikatu, ktoś może przechwytywać połączenie.';
  }

  @override
  String get certExpiredTitle => 'Certyfikat serwera wygasł';

  @override
  String certExpiredIntro(String host, String saved, String expired) {
    return 'Zgodę na ten certyfikat serwera $host zapisano $saved, gdy był jeszcze ważny. Certyfikat wygasł $expired, więc pytamy jeszcze raz. Zwykle administrator powinien go wymienić; zaufaj mu dalej tylko wtedy, gdy wiesz, dlaczego jest wygasły.';
  }

  @override
  String get certAddress => 'Adres';

  @override
  String get certSubject => 'Wystawiony dla';

  @override
  String get certIssuer => 'Wystawca';

  @override
  String get certValidity => 'Ważny';

  @override
  String certValidityRange(String from, String to) {
    return 'od $from do $to';
  }

  @override
  String get certNotValidNow =>
      'Certyfikat wygasł albo nie jest jeszcze ważny.';

  @override
  String get certFingerprint => 'Odcisk SHA-256';

  @override
  String get certPreviousFingerprint => 'Poprzedni odcisk SHA-256';

  @override
  String get certTrust => 'Zaufaj temu certyfikatowi';

  @override
  String get certUntrustedNotice =>
      'Serwer ma certyfikat, któremu aplikacja nie ufa.';

  @override
  String get certSettingsTitle => 'Certyfikaty serwerów';

  @override
  String get certSettingsEmpty =>
      'Brak zapisanych zgód i plików certyfikatów. Okno zgody pojawia się samo, gdy serwer ma certyfikat własny.';

  @override
  String certSettingsPinned(String date) {
    return 'Zaufany certyfikat do $date';
  }

  @override
  String get certSettingsFiles => 'Własny urząd albo certyfikat klienta';

  @override
  String get certSettingsDeclined =>
      'Odrzucony do końca tego uruchomienia: połączenie z tym serwerem nie działa.';

  @override
  String get certReview => 'Pokaż certyfikat';

  @override
  String certReviewLabel(String hostPort) {
    return 'Pokaż certyfikat $hostPort i zmień decyzję';
  }

  @override
  String certRemovePin(String hostPort) {
    return 'Usuń zgodę dla $hostPort';
  }

  @override
  String certEdit(String hostPort) {
    return 'Zmień certyfikaty dla $hostPort';
  }

  @override
  String get certSettingsWeb =>
      'W przeglądarce certyfikatami zarządza przeglądarka. Gdy serwer ma certyfikat własny albo z firmowego urzędu, otwórz jego adres w nowej karcie i zaakceptuj certyfikat albo dodaj urząd w ustawieniach przeglądarki lub systemu. Certyfikat klienta też wybiera przeglądarka.';

  @override
  String get certServerButton => 'Certyfikaty…';

  @override
  String get certServerTitle => 'Certyfikaty serwera';

  @override
  String get certAuthority => 'Urząd certyfikacji (PEM)';

  @override
  String get certAuthorityHelp =>
      'Plik urzędu, który wystawił certyfikat serwera. Obowiązuje tylko dla tego adresu.';

  @override
  String get certClient => 'Certyfikat klienta (PKCS#12)';

  @override
  String get certClientHelp =>
      'Plik .p12 albo .pfx z kluczem, wysyłany tylko do tego serwera. Plik i hasło są w systemowym magazynie haseł.';

  @override
  String get certChooseFile => 'Wybierz plik…';

  @override
  String get certRemoveFile => 'Usuń';

  @override
  String get certNoFile => 'Nie wybrano';

  @override
  String get certClientPassword => 'Hasło do pliku';

  @override
  String get certClientSave => 'Zapisz certyfikat';

  @override
  String get certPickFailed => 'Nie udało się otworzyć albo odczytać pliku.';

  @override
  String get certBadFile => 'To nie jest poprawny plik certyfikatu.';

  @override
  String get certBadPassword => 'Złe hasło do pliku certyfikatu.';

  @override
  String get certNotPersistent =>
      'Systemowy magazyn haseł jest niedostępny: certyfikat klienta zniknie po zamknięciu aplikacji.';

  @override
  String get certAppliesToNew =>
      'Zmiany obowiązują od razu: każda zmiana pliku zrywa otwarte połączenia z tym serwerem.';

  @override
  String get certProxyUnsupported =>
      'Połączenia z tym serwerem idą przez pośrednika sieciowego (zmienna HTTPS_PROXY). Przez pośrednika aplikacja nie używa własnego urzędu ani certyfikatu klienta: serwer z certyfikatem z własnego urzędu pokaże okno zgody na odcisk, a serwer, który wymaga certyfikatu klienta, odrzuci połączenie. Dodaj ten serwer do NO_PROXY albo uruchom aplikację bez pośrednika.';

  @override
  String get certProxyShort =>
      'Przez pośrednika sieciowego (HTTPS_PROXY) te pliki nie są używane.';

  @override
  String get mediaRelayFailed =>
      'Nie udało się uruchomić lokalnego pośrednika odtwarzacza, więc pliku nie otwarto.';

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
  String get loginE2eKeysReset =>
      'Klucze szyfrowania zostały zresetowane, a serwer wylogował wszystkie sesje konta. Zaloguj się ponownie.';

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
  String get loginNotActivated =>
      'Konto czeka na zatwierdzenie przez administratora. Spróbuj później albo skontaktuj się z administratorem.';

  @override
  String get loginEmailNotVerified =>
      'Potwierdź adres e-mail: kliknij link w liście od serwera, potem zaloguj się ponownie.';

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
  String get roomsGroupInvites => 'Zaproszenia';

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
  String get roomsSearchServer => 'Na serwerze';

  @override
  String get roomsSearchServerFailed => 'Nie udało się przeszukać serwera.';

  @override
  String get roomsSearchLoading => 'Szukanie na serwerze…';

  @override
  String roomsSearchCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count wyniku',
      many: '$count wyników',
      few: '$count wyniki',
      one: '$count wynik',
      zero: 'Brak wyników',
    );
    return '$_temp0';
  }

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
  String get roomNotFoundTitle => 'Nie odnaleziono pokoju';

  @override
  String get roomNotFoundSubtitle =>
      'Ten pokój nie istnieje albo możesz nie mieć do niego dostępu.';

  @override
  String get roomNotFoundHome => 'Strona główna';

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
  String get roomListOffline => 'Brak połączenia z serwerem.';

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
  String roomAnnouncementLabel(String text) {
    return 'Ogłoszenie: $text';
  }

  @override
  String roomUserInfoOf(String name) {
    return 'Informacje o $name';
  }

  @override
  String get roomMessageIgnored => 'Wiadomość zignorowana';

  @override
  String roomMessageIgnoredLabel(String name) {
    return '$name: wiadomość zignorowana';
  }

  @override
  String roomMenuOptions(String name) {
    return 'Opcje pokoju $name';
  }

  @override
  String get roomMenuHide => 'Ukryj';

  @override
  String get roomMenuMarkRead => 'Oznacz jako przeczytany';

  @override
  String get roomMenuMarkUnread => 'Oznacz jako nieprzeczytany';

  @override
  String get roomMenuFavorite => 'Dodaj do ulubionych';

  @override
  String get roomMenuUnfavorite => 'Usuń z ulubionych';

  @override
  String get roomMenuLeave => 'Opuść pokój';

  @override
  String get roomMenuConfirmTitle => 'Na pewno?';

  @override
  String roomMenuHideChannel(String name) {
    return 'Czy na pewno chcesz ukryć kanał „$name”?';
  }

  @override
  String roomMenuHideGroup(String name) {
    return 'Czy na pewno chcesz ukryć kanał prywatny „$name”?';
  }

  @override
  String roomMenuHideDirect(String name) {
    return 'Czy na pewno chcesz ukryć rozmowę z „$name”?';
  }

  @override
  String get roomMenuHideConfirm => 'Tak, ukryj';

  @override
  String get roomMenuDontAsk => 'Nie pytaj ponownie';

  @override
  String roomMenuLeaveChannel(String name) {
    return 'Czy na pewno chcesz opuścić kanał „$name”?';
  }

  @override
  String roomMenuLeaveGroup(String name) {
    return 'Czy na pewno chcesz opuścić kanał prywatny „$name”?';
  }

  @override
  String get roomMenuReadAllTitle => 'Wyczyścić wszystkie nieprzeczytane?';

  @override
  String get roomMenuReadAllBody =>
      'Czy na pewno chcesz oznaczyć wszystkie wiadomości we wszystkich pokojach jako przeczytane?';

  @override
  String get roomMenuReadAllConfirm => 'Tak, wyczyść';

  @override
  String get shortcutsTitle => 'Skróty klawiszowe';

  @override
  String get shortcutsShow => 'Pokaż skróty klawiszowe';

  @override
  String get shortcutsSearch => 'Szukaj pokoju lub osoby';

  @override
  String get shortcutsSearchMessages =>
      'Szukaj w wiadomościach we wszystkich pokojach';

  @override
  String get shortcutsPreviousRoom => 'Poprzedni pokój na liście';

  @override
  String get shortcutsNextRoom => 'Następny pokój na liście';

  @override
  String get shortcutsRoomMenu => 'Menu pokoju na liście (na wybranym pokoju)';

  @override
  String get shortcutsReadAll =>
      'Oznacz wszystkie wiadomości (we wszystkich pokojach) jako przeczytane';

  @override
  String get shortcutsEditLast =>
      'Edytuj ostatnią własną wiadomość (w pustym polu)';

  @override
  String get shortcutsNewLine => 'Nowa linia w wiadomości';

  @override
  String get shortcutsOr => 'lub';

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
  String get preferencesMediaDownload => 'Pobieranie multimediów';

  @override
  String get preferencesMediaAutoDownload => 'Pobieraj automatycznie';

  @override
  String get preferencesMediaAutoDownloadHint =>
      'Obrazy i pierwsze klatki filmów w wiadomościach, na tym urządzeniu. Pozostałe wczytasz dotknięciem.';

  @override
  String get preferencesMediaAlways => 'Wi‑Fi i dane komórkowe';

  @override
  String get preferencesMediaUnmetered => 'Tylko Wi‑Fi i sieć przewodowa';

  @override
  String get preferencesMediaNever => 'Nigdy';

  @override
  String get preferencesMediaLimit => 'Największy plik';

  @override
  String get preferencesMediaLimitNone => 'Bez limitu';

  @override
  String get preferencesMediaUpload => 'Wysyłanie zdjęć i filmów';

  @override
  String get preferencesStripLocation => 'Usuwaj położenie ze zdjęć i filmów';

  @override
  String get preferencesStripLocationHint =>
      'Przed wysłaniem aplikacja usuwa z kopii pliku miejsce wykonania (GPS, miasto, kraj). Obraz i pozostałe dane zostają bez zmian. Działa od następnego pliku.';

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
  String get preferencesCloseToTrayHint =>
      'Zamknięte okno chowa się do zasobnika, a wiadomości dalej przychodzą. Aplikację kończy „Zakończ” w menu ikony.';

  @override
  String get preferencesStartupSection => 'Okno i uruchamianie';

  @override
  String get preferencesLaunchAtStartup => 'Uruchamiaj razem z systemem';

  @override
  String get preferencesLaunchAtStartupFailed =>
      'Nie udało się zmienić ustawienia systemu.';

  @override
  String get preferencesLaunchAtStartupApproval =>
      'System czeka na Twoją zgodę: Ustawienia systemowe → Ogólne → Rzeczy otwierane podczas logowania.';

  @override
  String get preferencesStartInTray =>
      'Po uruchomieniu z systemem tylko ikona w zasobniku';

  @override
  String get trayNoticeTitle => 'flutchat działa dalej w zasobniku';

  @override
  String get trayNoticeBody =>
      'Zamknięte okno schowało się do zasobnika. Możesz to wyłączyć w Preferencjach („Zamykaj do zasobnika”).';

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
  String notificationInvite(String inviter) {
    return '$inviter zaprasza do rozmowy';
  }

  @override
  String get notificationInviteHidden => 'Nowe zaproszenie do rozmowy';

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
  String get accountTitle => 'Konto';

  @override
  String get accountProfile => 'Profil';

  @override
  String get accountSecurity => 'Bezpieczeństwo';

  @override
  String get accountLoadFailed => 'Nie udało się wczytać profilu.';

  @override
  String get accountSave => 'Zapisz zmiany';

  @override
  String get accountSaved => 'Zapisano zmiany.';

  @override
  String get accountFieldDisabled => 'Serwer nie pozwala zmieniać tego pola.';

  @override
  String accountTooLong(int count) {
    return 'Najwyżej $count znaków.';
  }

  @override
  String get accountRequired => 'Pole wymagane.';

  @override
  String get accountUnsavedTitle => 'Niezapisane zmiany';

  @override
  String get accountUnsavedBody =>
      'Zmiany na tej stronie nie zostały zapisane i zostaną utracone.';

  @override
  String get accountUnsavedDiscard => 'Odrzuć zmiany';

  @override
  String get accountUnsavedStay => 'Wróć do edycji';

  @override
  String get accountAvatar => 'Zdjęcie profilowe';

  @override
  String get accountAvatarNew => 'Nowe zdjęcie profilowe (podgląd)';

  @override
  String get accountAvatarReset => 'Przywróć domyślny awatar';

  @override
  String get accountAvatarUpload => 'Wgraj zdjęcie';

  @override
  String accountAvatarSuggestion(String service) {
    return 'Awatar z $service';
  }

  @override
  String get accountAvatarUrl => 'Użyj adresu URL jako awatara';

  @override
  String get accountAvatarUrlAdd => 'Dodaj adres';

  @override
  String get accountAvatarInvalidUrl => 'Nieprawidłowy adres obrazu.';

  @override
  String get accountAvatarDiscard => 'Anuluj zmianę awatara';

  @override
  String get accountAvatarDisabled => 'Serwer nie pozwala zmieniać awatara.';

  @override
  String get accountName => 'Imię i nazwisko';

  @override
  String get accountUsername => 'Nazwa użytkownika';

  @override
  String get accountUsernameChecking => 'Sprawdzanie…';

  @override
  String get accountUsernameAvailable => 'Nazwa dostępna.';

  @override
  String get accountUsernameTaken => 'Ta nazwa jest zajęta.';

  @override
  String get accountUsernameInvalid => 'Nazwa zawiera niedozwolone znaki.';

  @override
  String get accountUsernameBlocked => 'Ta nazwa jest zablokowana.';

  @override
  String get accountNickname => 'Pseudonim';

  @override
  String get accountBio => 'O mnie';

  @override
  String get accountEmail => 'E-mail';

  @override
  String get accountEmailVerified => 'Adres potwierdzony';

  @override
  String get accountEmailNotVerified => 'Adres niepotwierdzony';

  @override
  String get accountEmailInvalid => 'Nieprawidłowy adres e-mail.';

  @override
  String get accountEmailResend => 'Wyślij ponownie link potwierdzający';

  @override
  String get accountEmailSent => 'Wysłano link potwierdzający.';

  @override
  String accountCustomTooShort(int count) {
    return 'Co najmniej $count znaków.';
  }

  @override
  String get accountCustomChoose => 'Wybierz jedną z opcji.';

  @override
  String get accountErrorIdentity => 'Nie można użyć tej nazwy.';

  @override
  String get accountErrorEmailUnavailable => 'Ten adres jest już używany.';

  @override
  String get accountErrorSamePassword => 'Nowe hasło musi być inne niż obecne.';

  @override
  String get accountErrorPasswordHistory =>
      'To hasło było już używane. Wybierz inne.';

  @override
  String get accountErrorPasswordPolicy => 'Hasło nie spełnia zasad serwera.';

  @override
  String get accountLogoutOthers => 'Wyloguj z innych miejsc';

  @override
  String get accountLogoutOthersDone => 'Wylogowano z innych miejsc.';

  @override
  String get accountDelete => 'Usuń moje konto';

  @override
  String get accountDeleteTitle => 'Usunąć konto?';

  @override
  String get accountDeletePassword => 'Podaj hasło, aby usunąć konto';

  @override
  String get accountDeleteUsername =>
      'Podaj nazwę użytkownika, aby usunąć konto';

  @override
  String get accountDeleteWarningDelete =>
      'Konto i wszystkie Twoje wiadomości zostaną usunięte. Tej operacji nie można cofnąć.';

  @override
  String get accountDeleteWarningKeep =>
      'Konto zostanie usunięte, ale Twoje wiadomości pozostaną widoczne. Tej operacji nie można cofnąć.';

  @override
  String get accountDeleteWarningUnlink =>
      'Konto zostanie usunięte, a z Twoich wiadomości zniknie nazwa autora. Tej operacji nie można cofnąć.';

  @override
  String get accountDeleteNotStarted =>
      'Trwa wylogowanie, więc konta nie usunięto.';

  @override
  String get accountDeleteConfirm => 'Usuń konto';

  @override
  String get accountDeleteInvalidPassword => 'Nieprawidłowe hasło.';

  @override
  String get accountDeleteInvalidUsername => 'Nieprawidłowa nazwa użytkownika.';

  @override
  String get accountDeleteOwnerTitle => 'Jesteś jedynym właścicielem pokoi';

  @override
  String accountDeleteChangeOwner(String rooms) {
    return 'Nowy właściciel zostanie przydzielony automatycznie w pokojach: $rooms.';
  }

  @override
  String accountDeleteRemoved(String rooms) {
    return 'Puste pokoje zostaną usunięte: $rooms.';
  }

  @override
  String get accountPassword => 'Hasło';

  @override
  String get accountNewPassword => 'Nowe hasło';

  @override
  String get accountConfirmPassword => 'Powtórz hasło';

  @override
  String get accountPasswordsDiffer => 'Hasła się różnią.';

  @override
  String get accountPasswordRules => 'Hasło musi spełniać zasady:';

  @override
  String accountRuleMinLength(int count) {
    return 'co najmniej $count znaków';
  }

  @override
  String accountRuleMaxLength(int count) {
    return 'najwyżej $count znaków';
  }

  @override
  String accountRuleRepeating(int count) {
    return 'najwyżej $count takie same znaki z rzędu';
  }

  @override
  String get accountRuleLowercase => 'mała litera';

  @override
  String get accountRuleUppercase => 'wielka litera';

  @override
  String get accountRuleNumber => 'cyfra';

  @override
  String get accountRuleSpecial => 'znak specjalny';

  @override
  String accountRuleMet(String rule) {
    return '$rule: spełniona';
  }

  @override
  String accountRuleUnmet(String rule) {
    return '$rule: niespełniona';
  }

  @override
  String get accountPasswordChanged => 'Hasło zostało zmienione.';

  @override
  String get accountPasswordDisabled => 'Serwer nie pozwala zmieniać hasła.';

  @override
  String get accountTotp => 'Weryfikacja dwuetapowa przez aplikację (TOTP)';

  @override
  String get accountTotpScan =>
      'Zeskanuj kod QR w aplikacji uwierzytelniającej, np. Google Authenticator albo Authy.';

  @override
  String get accountTotpQr => 'Kod QR do aplikacji uwierzytelniającej';

  @override
  String get accountTotpManual =>
      'Jeśli nie możesz zeskanować kodu, wpisz w aplikacji ten klucz:';

  @override
  String get accountTotpCopyKey => 'Kopiuj klucz';

  @override
  String get accountTotpCopyLink => 'Kopiuj adres otpauth';

  @override
  String get accountTotpCode => 'Kod z aplikacji';

  @override
  String get accountTotpOtherSessions =>
      'Po włączeniu pozostałe urządzenia zostaną wylogowane.';

  @override
  String get accountTotpEnabled => 'Weryfikacja dwuetapowa włączona.';

  @override
  String get accountTotpDisabled => 'Weryfikacja dwuetapowa wyłączona.';

  @override
  String get accountTotpDisableTitle => 'Wyłączyć weryfikację przez aplikację?';

  @override
  String get accountTotpCodeHint => 'Podaj kod z aplikacji albo kod zapasowy.';

  @override
  String get accountBackupCodes => 'Kody zapasowe';

  @override
  String accountBackupCodesRemaining(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Zostało $count kodu.',
      many: 'Zostało $count kodów.',
      few: 'Zostały $count kody.',
      one: 'Został $count kod.',
      zero: 'Nie masz już kodów zapasowych.',
    );
    return '$_temp0';
  }

  @override
  String get accountBackupCodesRegenerate => 'Wygeneruj nowe kody';

  @override
  String get accountBackupCodesRegenerateHint =>
      'Podaj kod z aplikacji. Dotychczasowe kody przestaną działać.';

  @override
  String get accountBackupCodesOnce =>
      'Zapisz te kody w bezpiecznym miejscu. Każdy działa jeden raz, gdy nie masz dostępu do aplikacji. Nie zobaczysz ich ponownie.';

  @override
  String get accountBackupCodesCopy => 'Kopiuj kody';

  @override
  String get accountBackupCodesCopied => 'Skopiowano kody.';

  @override
  String get accountBackupCodesDone => 'Zapisałem kody';

  @override
  String get accountEmailTwoFactor => 'Weryfikacja dwuetapowa przez e-mail';

  @override
  String get accountEmailTwoFactorNeedsVerified =>
      'Najpierw potwierdź adres e-mail w profilu.';

  @override
  String get accountCopied => 'Skopiowano.';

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
  String relativeTimeAgo(String time) {
    return '$time temu';
  }

  @override
  String relativeTimeIn(String time) {
    return 'za $time';
  }

  @override
  String relativeTimeSeconds(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count sekundy',
      many: '$count sekund',
      few: '$count sekundy',
      one: '$count sekundę',
    );
    return '$_temp0';
  }

  @override
  String relativeTimeMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count minuty',
      many: '$count minut',
      few: '$count minuty',
      one: '$count minutę',
    );
    return '$_temp0';
  }

  @override
  String relativeTimeHours(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count godziny',
      many: '$count godzin',
      few: '$count godziny',
      one: '$count godzinę',
    );
    return '$_temp0';
  }

  @override
  String relativeTimeDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count dni',
      one: '$count dzień',
    );
    return '$_temp0';
  }

  @override
  String relativeTimeMonths(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count miesiąca',
      many: '$count miesięcy',
      few: '$count miesiące',
      one: '$count miesiąc',
    );
    return '$_temp0';
  }

  @override
  String relativeTimeYears(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count roku',
      many: '$count lat',
      few: '$count lata',
      one: '$count rok',
    );
    return '$_temp0';
  }

  @override
  String get messageTileAddReaction => 'Dodaj reakcję';

  @override
  String get messageTileQuote => 'Cytuj';

  @override
  String get messageTileReplyInThread => 'Odpowiedz w wątku';

  @override
  String get messageTileThreadOrigin => 'Odpowiedź w wątku';

  @override
  String messageTileThreadOriginOf(String text) {
    return 'Odpowiedź w wątku: $text';
  }

  @override
  String get messageTileReply => 'Odpowiedz';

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
  String get messageTileArchived =>
      'Tylko na tym urządzeniu: serwer usunął ją po terminie przechowywania';

  @override
  String get messageTileKeptFiles =>
      'Plik tylko na tym urządzeniu: serwer usunął go po terminie przechowywania';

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
  String get messageMenuForward => 'Przekaż';

  @override
  String get messageMenuStartDiscussion => 'Rozpocznij dyskusję';

  @override
  String get threadAlsoSendToChannel => 'Wyślij też na kanał';

  @override
  String get threadUnavailable =>
      'Wiadomość, od której zaczął się wątek, została usunięta albo nie masz do niej dostępu.';

  @override
  String get threadParentMissing =>
      'Wiadomości, od której zaczął się wątek, nie ma na tym urządzeniu.';

  @override
  String get threadLoadFailed => 'Nie udało się wczytać wątku.';

  @override
  String get threadFollowFailed => 'Nie udało się zmienić obserwowania wątku.';

  @override
  String get threadArchived =>
      'Wątek jest tylko na tym urządzeniu: serwer usunął go po terminie przechowywania, więc nie można w nim odpowiadać.';

  @override
  String get messageListJumpTo => 'Przejdź do wiadomości';

  @override
  String get messageListNotFound => 'Nie znaleziono wiadomości.';

  @override
  String get messageListJumpFailed => 'Nie udało się przejść do wiadomości.';

  @override
  String get messageListLoadFailed => 'Nie udało się wczytać listy.';

  @override
  String get messageListSearch => 'Szukaj';

  @override
  String get messageListSearchClear => 'Wyczyść wyszukiwanie';

  @override
  String get messageListSearchHint =>
      'Możesz też szukać wyrażeniem regularnym, np. /^tekst\$/i';

  @override
  String messageListFilter(String value) {
    return 'Filtr: $value';
  }

  @override
  String get messageListEmptyPinned => 'Nie ma przypiętych wiadomości.';

  @override
  String get messageListEmptyStarred => 'Nie ma wiadomości z gwiazdką.';

  @override
  String get messageListEmptyMentions => 'Nie ma wzmianek o tobie.';

  @override
  String get messageListEmptySearch => 'Brak wyników.';

  @override
  String get messageListEmptyThreads => 'Nie ma wątków.';

  @override
  String get messageListEmptyDiscussions => 'Nie ma dyskusji.';

  @override
  String get messageListEmptyFiles => 'Nie ma plików.';

  @override
  String get messageListThreadsAll => 'Wszystkie';

  @override
  String get messageListThreadsFollowing => 'Obserwowane';

  @override
  String get messageListThreadsUnread => 'Nieprzeczytane';

  @override
  String get messageListThreadUnread => 'Nieprzeczytane odpowiedzi';

  @override
  String get messageListThreadMention => 'Nieprzeczytana wzmianka';

  @override
  String get messageListFilesAll => 'Wszystkie';

  @override
  String get messageListFilesImages => 'Obrazy';

  @override
  String get messageListFilesVideos => 'Filmy';

  @override
  String get messageListFilesAudios => 'Nagrania';

  @override
  String get messageListFilesTexts => 'Teksty';

  @override
  String get messageListFilesDocuments => 'Dokumenty';

  @override
  String get discussionNew => 'Nowa dyskusja';

  @override
  String get discussionParent => 'Pokój nadrzędny';

  @override
  String discussionParentLink(String name) {
    return 'Pokój nadrzędny: $name';
  }

  @override
  String discussionFromMessage(String text) {
    return 'Z wiadomości: $text';
  }

  @override
  String get discussionCreateFailed => 'Nie udało się utworzyć dyskusji.';

  @override
  String get forwardTitle => 'Przekaż wiadomość';

  @override
  String get forwardTo => 'Osoba albo pokój';

  @override
  String get forwardToHint => 'Wpisz nazwę osoby albo pokoju';

  @override
  String get forwardSend => 'Przekaż';

  @override
  String get forwardSent => 'Wiadomość przekazana.';

  @override
  String forwardFailed(String names) {
    return 'Nie udało się przekazać wiadomości do: $names.';
  }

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
  String get contentDownloadDoneProgram =>
      'Zapisano. To program, uruchamiaj ostrożnie.';

  @override
  String get contentDownloadFailed => 'Nie udało się pobrać pliku.';

  @override
  String get contentFileOpen => 'Otwórz plik';

  @override
  String get contentFileShowInFolder => 'Pokaż w folderze';

  @override
  String get contentFileOpenFailed => 'Nie udało się otworzyć pliku.';

  @override
  String get contentFileNoApp =>
      'Żadna aplikacja na tym urządzeniu nie otwiera tego pliku. Możesz go zapisać przyciskiem „Pobierz”.';

  @override
  String get contentImageFailed => 'Nie udało się wczytać obrazu.';

  @override
  String get contentImageRetry => 'Wczytaj ponownie';

  @override
  String get contentImageUnsupported => 'Podgląd niedostępny';

  @override
  String get contentImageLoad => 'Wczytaj obraz';

  @override
  String contentImageLoadSize(String size) {
    return 'Wczytaj obraz ($size)';
  }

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
  String previewOpen(String name) {
    return 'Podgląd pliku $name';
  }

  @override
  String get previewSave => 'Zapisz';

  @override
  String get previewOpenElsewhere => 'Otwórz w innej aplikacji';

  @override
  String get previewLoading => 'Wczytywanie pliku…';

  @override
  String previewLoadingProgress(int percent) {
    return 'Wczytywanie pliku… $percent%';
  }

  @override
  String get previewCancelled => 'Wczytywanie przerwane.';

  @override
  String get previewRetry => 'Ponów';

  @override
  String get previewFailed => 'Nie udało się wczytać pliku.';

  @override
  String get previewFailedNetwork =>
      'Brak połączenia z serwerem. Sprawdź sieć i ponów.';

  @override
  String get previewFailedForbidden => 'Nie masz dostępu do tego pliku.';

  @override
  String get previewFailedMissing => 'Tego pliku nie ma już na serwerze.';

  @override
  String previewTooLarge(String size, String limit) {
    return 'Plik ma $size, a podgląd pokazuje pliki do $limit. Zapisz go albo otwórz w innej aplikacji.';
  }

  @override
  String previewTooLargeUnknown(String limit) {
    return 'Podgląd pokazuje pliki do $limit, a ten jest większy. Zapisz go albo otwórz w innej aplikacji.';
  }

  @override
  String get previewNotText =>
      'Tego pliku nie da się pokazać: może być uszkodzony albo mieć inny format. Zapisz go albo otwórz w innej aplikacji.';

  @override
  String get previewPreparing => 'Przygotowywanie tekstu…';

  @override
  String get previewEncoding => 'Kodowanie';

  @override
  String previewEncodingValue(String name) {
    return 'Kodowanie: $name';
  }

  @override
  String get previewWrap => 'Zawijaj wiersze';

  @override
  String get previewLineNumbers => 'Numery wierszy';

  @override
  String previewLineCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count wiersza',
      many: '$count wierszy',
      few: '$count wiersze',
      one: '$count wiersz',
    );
    return '$_temp0';
  }

  @override
  String get previewCopyAll => 'Kopiuj cały tekst';

  @override
  String get previewSearch => 'Szukaj w pliku';

  @override
  String get previewSearchNext => 'Następne trafienie';

  @override
  String get previewSearchPrevious => 'Poprzednie trafienie';

  @override
  String get previewSearchClose => 'Zamknij szukanie';

  @override
  String get previewSearchNone => 'Brak trafień';

  @override
  String previewSearchPosition(int index, int count) {
    return '$index z $count';
  }

  @override
  String previewSearchPositionMore(int index, int count) {
    return '$index z ponad $count';
  }

  @override
  String get previewNoHighlight => 'Duży plik: bez kolorowania składni.';

  @override
  String get previewRowsTruncated =>
      'Plik ma za dużo wierszy: widać tylko jego początek.';

  @override
  String get previewFormatted => 'Sformatowany';

  @override
  String get previewSource => 'Źródło';

  @override
  String get previewMarkdownTooLarge =>
      'Plik jest za duży na formatowanie, widać źródło.';

  @override
  String previewImageAddress(String url) {
    return 'obraz z adresu $url';
  }

  @override
  String get previewImageShow => 'Pokaż obraz';

  @override
  String get model3dPreparing => 'Przygotowywanie modelu…';

  @override
  String get model3dCorrupted =>
      'Nie udało się odczytać modelu: plik jest uszkodzony albo ma inny format. Zapisz go albo otwórz w innej aplikacji.';

  @override
  String get model3dEmpty =>
      'Ten plik nie zawiera żadnych trójkątów do pokazania.';

  @override
  String model3dTooMany(String limit) {
    return 'Model ma ponad $limit trójkątów, a podgląd pokazuje najwyżej tyle. Zapisz go albo otwórz w programie do modeli 3D.';
  }

  @override
  String model3dTooLargeUnpacked(String size, String limit) {
    return 'Plik 3MF po rozpakowaniu miałby ponad $size, a podgląd rozpakowuje najwyżej $limit. Zapisz go albo otwórz w innej aplikacji.';
  }

  @override
  String get model3dCycle =>
      'Plik 3MF jest uszkodzony: części modelu odwołują się same do siebie. Zapisz go albo otwórz w innej aplikacji.';

  @override
  String model3dDimensions(String x, String y, String z) {
    return '$x × $y × $z';
  }

  @override
  String model3dDimensionsUnit(String x, String y, String z, String unit) {
    return '$x × $y × $z $unit';
  }

  @override
  String model3dUnit(String unit) {
    String _temp0 = intl.Intl.selectLogic(unit, {
      'micron': 'µm',
      'millimeter': 'mm',
      'centimeter': 'cm',
      'meter': 'm',
      'inch': 'in',
      'foot': 'ft',
      'other': '',
    });
    return '$_temp0';
  }

  @override
  String model3dNoUnit(String format) {
    return 'plik $format nie zapisuje jednostki';
  }

  @override
  String model3dTriangles(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString trójkąta',
      many: '$countString trójkątów',
      few: '$countString trójkąty',
      one: '$countString trójkąt',
    );
    return '$_temp0';
  }

  @override
  String model3dSkipped(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Pominięto $countString uszkodzonego trójkąta',
      many: 'Pominięto $countString uszkodzonych trójkątów',
      few: 'Pominięto $countString uszkodzone trójkąty',
      one: 'Pominięto $countString uszkodzony trójkąt',
    );
    return '$_temp0 (błędne współrzędne albo zerowe pole).';
  }

  @override
  String get model3dTruncated =>
      'Plik jest obcięty: widać tylko to, co dało się odczytać.';

  @override
  String get model3dSimplified => 'Podczas obracania model jest uproszczony.';

  @override
  String get model3dTooComplex =>
      'Model jest za złożony dla podglądu: plik ma za dużo elementów albo części złożenia. Zapisz go albo otwórz w innej aplikacji.';

  @override
  String get model3dNoSolids =>
      'Ten plik STEP nie zawiera brył ani powierzchni do pokazania (może to być sam rysunek 2D albo same krzywe). Zapisz go albo otwórz w programie CAD.';

  @override
  String get model3dUnsupportedGeometry =>
      'Podgląd nie umie pokazać żadnej ściany tego modelu: używa rodzajów powierzchni, których podgląd nie zna. Zapisz go albo otwórz w programie CAD.';

  @override
  String model3dSkippedFaces(int count, String total) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'pominięto $countString ściany',
      many: 'pominięto $countString ścian',
      few: 'pominięto $countString ściany',
      one: 'pominięto $countString ścianę',
    );
    return 'Model jest niepełny: $_temp0 z $total, których podgląd nie umie pokazać. Całość zobaczysz w programie CAD po „Zapisz” albo „Otwórz w innej aplikacji”.';
  }

  @override
  String get model3dInterrupted =>
      'Model jest niepełny: liczenie przerwano po limicie czasu i widać tylko część. Całość zobaczysz w programie CAD po „Zapisz” albo „Otwórz w innej aplikacji”.';

  @override
  String get model3dLimited =>
      'Model jest niepełny: przekracza limit trójkątów podglądu i widać tylko część. Całość zobaczysz w programie CAD po „Zapisz” albo „Otwórz w innej aplikacji”.';

  @override
  String model3dDescription(String name, String dimensions, String triangles) {
    return 'Model 3D $name: $dimensions, $triangles';
  }

  @override
  String get model3dHint =>
      'Przeciągnij, żeby obrócić; dwoma palcami, prawym przyciskiem albo z Shift przesuń; kółkiem albo szczypaniem powiększ. Strzałki obracają, Shift ze strzałkami przesuwa, plus i minus powiększają, 0 dopasowuje, 1 do 4 zmieniają widok, E przełącza krawędzie.';

  @override
  String get model3dView => 'Widok';

  @override
  String get model3dViewFront => 'z przodu';

  @override
  String get model3dViewTop => 'z góry';

  @override
  String get model3dViewSide => 'z boku';

  @override
  String get model3dViewIso => 'ukośny';

  @override
  String get model3dViewCustom => 'własny';

  @override
  String model3dViewValue(String view, int percent) {
    return 'Widok $view, powiększenie $percent%';
  }

  @override
  String get model3dFit => 'Dopasuj do okna';

  @override
  String get model3dZoomIn => 'Powiększ';

  @override
  String get model3dZoomOut => 'Pomniejsz';

  @override
  String get model3dRotateLeft => 'Obróć w lewo';

  @override
  String get model3dRotateRight => 'Obróć w prawo';

  @override
  String get model3dRotateUp => 'Obróć w górę';

  @override
  String get model3dRotateDown => 'Obróć w dół';

  @override
  String get model3dPanLeft => 'Przesuń w lewo';

  @override
  String get model3dPanRight => 'Przesuń w prawo';

  @override
  String get model3dPanUp => 'Przesuń w górę';

  @override
  String get model3dPanDown => 'Przesuń w dół';

  @override
  String get model3dPanMode => 'Przesuwanie zamiast obracania';

  @override
  String get model3dEdges => 'Krawędzie';

  @override
  String get drawingPreparing => 'Przygotowywanie rysunku…';

  @override
  String get drawingFailed =>
      'Nie udało się odczytać rysunku. Zapisz go albo otwórz w innej aplikacji.';

  @override
  String get drawingFit => 'Dopasuj do okna';

  @override
  String get drawingZoomIn => 'Powiększ';

  @override
  String get drawingZoomOut => 'Pomniejsz';

  @override
  String get drawingLayers => 'Warstwy';

  @override
  String get drawingDarkBackground => 'Ciemne tło';

  @override
  String get drawingModel => 'Model';

  @override
  String get drawingPaper => 'Papier';

  @override
  String drawingFormat(String version) {
    return 'DXF, $version';
  }

  @override
  String drawingFormatBinary(String version) {
    return 'binarny DXF, $version';
  }

  @override
  String drawingFormatDwg(String version) {
    return 'DWG, $version';
  }

  @override
  String drawingSizeUnit(String width, String height, String unit) {
    return '$width × $height $unit';
  }

  @override
  String drawingSizeNoUnit(String width, String height) {
    return '$width × $height, jednostka nieokreślona w pliku';
  }

  @override
  String get drawingEmpty => 'rysunek jest pusty';

  @override
  String drawingEntityCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count elementu',
      many: '$count elementów',
      few: '$count elementy',
      one: '$count element',
    );
    return '$_temp0';
  }

  @override
  String drawingLayerCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count warstwy',
      many: '$count warstw',
      few: '$count warstwy',
      one: '$count warstwa',
    );
    return '$_temp0';
  }

  @override
  String drawingDescription(
    String name,
    String size,
    String entities,
    String layers,
  ) {
    return 'Rysunek $name: $size, $entities, $layers';
  }

  @override
  String drawingSkipped(int count, String list) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Pominięto $count elementu: $list.',
      many: 'Pominięto $count elementów: $list.',
      few: 'Pominięto $count elementy: $list.',
      one: 'Pominięto $count element: $list.',
    );
    return '$_temp0';
  }

  @override
  String get drawingSkipInvalid => 'uszkodzone dane';

  @override
  String get drawingSkipSelfInsert => 'blok wstawiający sam siebie';

  @override
  String get drawingSkipDepth => 'zbyt głębokie zagnieżdżenie bloków';

  @override
  String get drawingSkipLimit => 'ponad limit podglądu';

  @override
  String get drawingSkipMissingBlock => 'brak definicji bloku';

  @override
  String get drawingSkipXref => 'odnośnik do innego pliku';

  @override
  String get drawingSkipSplineTooLarge => 'zbyt duży splajn';

  @override
  String get drawingSkipViewport => 'zawartość rzutni bez widoku z góry';

  @override
  String drawingApproxGradient(int count) {
    return 'Gradienty pokazane jako jednolite wypełnienie: $count.';
  }

  @override
  String drawingApproxPattern(int count) {
    return 'Kreskowanie pokazane jako obrys (wzór zbyt gęsty albo bez opisu): $count.';
  }

  @override
  String drawingFarElements(String action) {
    return 'Pojedyncze elementy leżą daleko od reszty rysunku. Przycisk „$action” pokazuje na zmianę główną część i całość.';
  }

  @override
  String get drawingTruncated =>
      'Plik jest urwany albo uszkodzony: widać tylko odczytaną część.';

  @override
  String get drawingLimited =>
      'Rysunek przekracza limit podglądu: widać tylko część. Całość otworzysz w innej aplikacji.';

  @override
  String get drawingEncodingProblem =>
      'Części liter nie dało się odczytać (nieobsługiwane kodowanie tekstów).';

  @override
  String drawingLayersTitle(int count) {
    return 'Warstwy ($count)';
  }

  @override
  String get drawingLayersShowAll => 'Pokaż wszystkie';

  @override
  String get drawingLayersHideAll => 'Ukryj wszystkie';

  @override
  String get drawingLayersClose => 'Zamknij listę warstw';

  @override
  String get drawingLayerOff => 'wyłączona w pliku';

  @override
  String get drawingLayerFrozen => 'zamrożona w pliku';

  @override
  String dwgVersion(String name, String code) {
    return 'Rysunek DWG z $name ($code)';
  }

  @override
  String dwgVersionUnknown(String code) {
    return 'Rysunek DWG, wersja $code';
  }

  @override
  String get dwgThumbnailOnly =>
      'To tylko miniatura zapisana w pliku. Całość zobaczysz w programie CAD po „Zapisz” albo „Otwórz w innej aplikacji”.';

  @override
  String get dwgNoThumbnail =>
      'Ten plik DWG nie ma zapisanej miniatury. Rysunek zobaczysz w programie CAD po „Zapisz” albo „Otwórz w innej aplikacji”.';

  @override
  String get dwgWmfOnly =>
      'Ten plik DWG ma tylko miniaturę w formacie WMF, której podgląd nie pokazuje. Rysunek zobaczysz w programie CAD po „Zapisz” albo „Otwórz w innej aplikacji”.';

  @override
  String get dwgDamaged =>
      'Miniatury w tym pliku nie da się odczytać. Rysunek zobaczysz w programie CAD po „Zapisz” albo „Otwórz w innej aplikacji”.';

  @override
  String get dwgOldVersion =>
      'Pliki DWG sprzed AutoCAD R13 nie mają miniatury. Rysunek zobaczysz w programie CAD po „Zapisz” albo „Otwórz w innej aplikacji”.';

  @override
  String dwgThumbnailLabel(String name) {
    return 'Miniatura rysunku $name';
  }

  @override
  String get dwgReadUnsupportedVersion =>
      'Podgląd czyta rysunki DWG w formatach od AutoCAD 2000 do AutoCAD 2018, a ten plik ma inny format.';

  @override
  String get dwgReadEncrypted =>
      'Rysunek jest chroniony hasłem, więc podgląd go nie odczyta.';

  @override
  String get dwgReadTooLarge =>
      'Rysunek jest za duży, żeby pokazać go na tym urządzeniu.';

  @override
  String get dwgReadDamaged =>
      'Rysunku nie da się odczytać: plik jest uszkodzony albo zapisany w sposób, którego podgląd nie zna.';

  @override
  String get dwgReadFailed => 'Nie udało się odczytać rysunku.';

  @override
  String get downloadsTitle => 'Pobrane pliki';

  @override
  String downloadsRunning(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Pobrane pliki, trwa $count pobierania',
      many: 'Pobrane pliki, trwa $count pobierań',
      few: 'Pobrane pliki, trwają $count pobierania',
      one: 'Pobrane pliki, trwa $count pobieranie',
    );
    return '$_temp0';
  }

  @override
  String get downloadsEmpty => 'Nic jeszcze nie pobrano.';

  @override
  String get downloadsDone => 'Zapisano';

  @override
  String get downloadsFailed => 'Nie udało się pobrać';

  @override
  String get downloadsInterrupted => 'Przerwane przez zamknięcie aplikacji';

  @override
  String get downloadsCancelled => 'Przerwano';

  @override
  String get downloadsMissing =>
      'Pliku nie ma w zapisanym miejscu: przeniesiony albo usunięty';

  @override
  String get downloadsPreview => 'Podgląd';

  @override
  String get downloadsRemoveEntry => 'Usuń z listy';

  @override
  String get downloadsClearFinished => 'Usuń zakończone z listy';

  @override
  String get downloadsDeleteFile => 'Usuń plik z dysku';

  @override
  String get downloadsDeleteFileTitle => 'Usunąć plik?';

  @override
  String downloadsDeleteFileBody(String name) {
    return 'Plik $name zniknie z dysku. Tego nie da się cofnąć.';
  }

  @override
  String get downloadsDeleteFileFailed => 'Nie udało się usunąć pliku.';

  @override
  String downloadsDeleteFileChanged(String name) {
    return 'Plik $name w tym miejscu zmienił się po pobraniu, więc go nie usunięto.';
  }

  @override
  String downloadsActions(String name) {
    return 'Akcje pliku $name';
  }

  @override
  String get commandsTitle => 'Komendy';

  @override
  String get commandEphemeral => 'Widoczne tylko dla Ciebie';

  @override
  String get commandDismiss => 'Zamknij';

  @override
  String get commandPreviewLoading => 'Wczytywanie podglądu…';

  @override
  String get commandNoPreview => 'Brak podglądu';

  @override
  String get commandPreviewFailed => 'Nie udało się pobrać podglądu';

  @override
  String get commandRunning => 'Wykonywanie komendy…';

  @override
  String commandRoomNotFound(String name) {
    return 'Nie znaleziono pokoju $name.';
  }

  @override
  String get uiKitSelect => 'Wybierz';

  @override
  String get uiKitDate => 'Wybierz datę';

  @override
  String get uiKitTime => 'Wybierz godzinę';

  @override
  String get uiKitShowMore => 'Pokaż więcej';

  @override
  String get uiKitVideoConference => 'Rozmowa wideo';

  @override
  String get uiKitUnsupported => 'Ta akcja nie jest jeszcze obsługiwana.';

  @override
  String get uiKitFromApp => 'Od aplikacji';

  @override
  String get uiKitAppPanel => 'Aplikacja';

  @override
  String get uiKitApps => 'Aplikacje';

  @override
  String get uiKitCallStart => 'Rozpocznij rozmowę';

  @override
  String uiKitCallStartIn(String name) {
    return 'Rozpocznij rozmowę: $name';
  }

  @override
  String get uiKitCallStartButton => 'Zadzwoń';

  @override
  String get uiKitCalling => 'Dzwonię';

  @override
  String uiKitCallingTo(String name) {
    return 'Dzwonię: $name';
  }

  @override
  String get uiKitCallIncoming => 'Połączenie przychodzące od';

  @override
  String uiKitCallIncomingFrom(String name) {
    return 'Połączenie przychodzące od $name';
  }

  @override
  String get uiKitCallAccept => 'Odbierz';

  @override
  String get uiKitCallDecline => 'Odrzuć';

  @override
  String get uiKitCallMute => 'Wycisz i schowaj';

  @override
  String get uiKitCallMic => 'Mikrofon';

  @override
  String get uiKitCallCam => 'Kamera';

  @override
  String get uiKitCallEnded => 'Rozmowa zakończona';

  @override
  String get uiKitCallAgain => 'Zadzwoń ponownie';

  @override
  String get uiKitCallBack => 'Oddzwoń';

  @override
  String get uiKitCallNotAnswered => 'Nikt nie odebrał';

  @override
  String get uiKitCallWaiting => 'Czekam na odebranie';

  @override
  String get uiKitCallOngoing => 'Trwa rozmowa';

  @override
  String get uiKitCallJoin => 'Dołącz';

  @override
  String get uiKitCallJoined => 'dołączyli';

  @override
  String uiKitCallJoinedMore(int count) {
    return '+$count dołączyło';
  }

  @override
  String uiKitCallJoinedNames(String names) {
    return 'Dołączyli: $names';
  }

  @override
  String get uiKitCallNoProvider =>
      'Rozmowy wideo nie są skonfigurowane na tym serwerze.';

  @override
  String get uiKitCallFailed => 'Nie udało się połączyć z rozmową.';

  @override
  String get uiKitCallAcceptFailed => 'Nie udało się odebrać rozmowy.';

  @override
  String get uiKitCallCanceled => 'Rozmówca zakończył połączenie.';

  @override
  String mediaPlay(String name) {
    return 'Odtwórz $name';
  }

  @override
  String mediaPause(String name) {
    return 'Wstrzymaj $name';
  }

  @override
  String get mediaPosition => 'Pozycja odtwarzania';

  @override
  String mediaSpeed(String speed) {
    return 'Prędkość odtwarzania: $speed';
  }

  @override
  String get mediaFailed => 'Nie udało się odtworzyć pliku.';

  @override
  String get mediaFullScreen => 'Pełny ekran';

  @override
  String get mediaExitFullScreen => 'Zamknij pełny ekran';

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
  String get writeBlockLeft =>
      'Opuszczono ten pokój. To tylko historia zapisana na tym urządzeniu.';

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
  String get attachTakePhoto => 'Zrób zdjęcie';

  @override
  String get attachRecordVideo => 'Nagraj film';

  @override
  String get attachGallery => 'Zdjęcia i filmy';

  @override
  String get attachFiles => 'Pliki';

  @override
  String get attachCameraDenied =>
      'Aplikacja nie ma dostępu do aparatu. Możesz go włączyć w ustawieniach systemu.';

  @override
  String get attachPhotosDenied =>
      'Aplikacja nie ma dostępu do zdjęć. Możesz go włączyć w ustawieniach systemu.';

  @override
  String get attachNoCamera => 'Na tym urządzeniu nie ma aplikacji aparatu.';

  @override
  String get composerLinkTitle => 'Dodaj link';

  @override
  String get composerLinkText => 'Tekst';

  @override
  String get composerLinkUrl => 'Adres URL';

  @override
  String get composerLinkUrlRequired => 'Podaj adres';

  @override
  String get composerLinkUrlInvalid => 'Nieprawidłowy adres';

  @override
  String get composerLinkAdd => 'Dodaj';

  @override
  String get voiceRecord => 'Wiadomość głosowa';

  @override
  String get voiceRecorder => 'Nagrywanie wiadomości głosowej';

  @override
  String get voiceCancel => 'Anuluj nagrywanie';

  @override
  String get voiceFinish => 'Zakończ nagrywanie i wyślij';

  @override
  String get voiceRecordingDisabled =>
      'Nagrywanie wiadomości głosowych jest wyłączone';

  @override
  String get voiceUploadDisabled => 'Wysyłanie plików jest wyłączone';

  @override
  String get voiceTypeNotAllowed => 'Serwer nie przyjmuje nagrań';

  @override
  String get voicePermissionDenied => 'Potrzebny dostęp do mikrofonu';

  @override
  String get voicePermissionPermanentlyDenied =>
      'Dostęp do mikrofonu jest wyłączony. Włącz go w ustawieniach systemu.';

  @override
  String get voiceUnavailable => 'Nagrywanie niedostępne na tym urządzeniu';

  @override
  String get voiceUnavailableLinux =>
      'Nagrywanie niedostępne: potrzebne są programy parecord i pactl (pakiet pulseaudio-utils) oraz ffmpeg, a także działający serwer dźwięku.';

  @override
  String get voiceTooShort => 'Nagranie jest za krótkie';

  @override
  String get voiceTooLarge => 'Nagranie przekracza limit rozmiaru pliku';

  @override
  String get voiceLimitReached =>
      'Osiągnięto limit nagrania. Wyślij je albo odrzuć.';

  @override
  String get voiceInterrupted =>
      'Nagrywanie przerwane. Wyślij nagranie albo je odrzuć.';

  @override
  String get voiceDiscarded =>
      'Nagrywanie przerwane, nagranie nie zostało wysłane.';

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
  String get uploadPreparing => 'Usuwanie położenia…';

  @override
  String get uploadLocationFailed =>
      'Nie udało się usunąć położenia z tego pliku, więc nie został wysłany.';

  @override
  String get uploadSendWithLocation => 'Wyślij z położeniem';

  @override
  String uploadSendWithLocationNamed(String name) {
    return 'Wyślij $name z położeniem';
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

  @override
  String get roomInfoHide => 'Ukryj';

  @override
  String get roomInfoReopen => 'Pokaż na liście';

  @override
  String get roomInfoEdit => 'Edytuj';

  @override
  String get roomInfoLeave => 'Opuść';

  @override
  String get roomInfoArchive => 'Archiwizuj';

  @override
  String get roomInfoUnarchive => 'Przywróć z archiwum';

  @override
  String get roomInfoDelete => 'Usuń';

  @override
  String get roomInfoMore => 'Więcej akcji pokoju';

  @override
  String get roomInfoHideTitle => 'Ukryć pokój?';

  @override
  String roomInfoHideBody(String name) {
    return 'Pokój $name zniknie z listy. Wróci, gdy ktoś napisze albo otworzysz go z katalogu.';
  }

  @override
  String get roomInfoLeaveTitle => 'Opuścić pokój?';

  @override
  String roomInfoLeaveBody(String name) {
    return 'Czy na pewno chcesz opuścić pokój $name?';
  }

  @override
  String get roomInfoArchiveTitle => 'Zarchiwizować pokój?';

  @override
  String roomInfoArchiveBody(String name) {
    return 'W pokoju $name nie będzie można pisać, dopóki nie wróci z archiwum.';
  }

  @override
  String get roomInfoUnarchiveTitle => 'Przywrócić pokój z archiwum?';

  @override
  String roomInfoUnarchiveBody(String name) {
    return 'W pokoju $name znów będzie można pisać.';
  }

  @override
  String get roomInfoDeleteTitle => 'Usunąć pokój?';

  @override
  String roomInfoDeleteBody(String name) {
    return 'Pokój $name i wszystkie jego wiadomości zostaną usunięte. Tego nie da się cofnąć.';
  }

  @override
  String get roomInfoTeamTitle => 'Informacje o zespole';

  @override
  String get roomInfoLastOwner =>
      'Jesteś ostatnim właścicielem. Przed wyjściem nadaj komuś rolę właściciela.';

  @override
  String get roomInfoArchived => 'Zarchiwizowany';

  @override
  String get roomInfoDescription => 'Opis';

  @override
  String get roomInfoAnnouncement => 'Ogłoszenie';

  @override
  String get roomInfoTopic => 'Temat';

  @override
  String get roomInfoLoadFailed => 'Nie udało się wczytać informacji o pokoju.';

  @override
  String get roomEditAvatarUpload => 'Wgraj awatar';

  @override
  String get roomEditAvatarReset => 'Przywróć domyślny';

  @override
  String get roomEditName => 'Nazwa';

  @override
  String get roomEditNameRequired => 'Podaj nazwę';

  @override
  String get roomEditNameTaken => 'Ta nazwa jest zajęta';

  @override
  String get roomEditNameInvalid => 'Nazwa zawiera niedozwolone znaki';

  @override
  String get roomEditTopic => 'Temat';

  @override
  String get roomEditAnnouncement => 'Ogłoszenie';

  @override
  String get roomEditDescription => 'Opis';

  @override
  String get roomEditPrivate => 'Prywatny';

  @override
  String get roomEditPrivateHint => 'Dołączyć można tylko z zaproszeniem.';

  @override
  String get roomEditReadOnly => 'Tylko do odczytu';

  @override
  String get roomEditReadOnlyHint => 'Pisać mogą tylko osoby z uprawnieniem.';

  @override
  String get roomEditReactWhenReadOnly => 'Reakcje w trybie tylko do odczytu';

  @override
  String get roomEditPassword => 'Hasło do pokoju';

  @override
  String get roomEditPasswordKeep => 'Bez zmian';

  @override
  String get roomEditSave => 'Zapisz';

  @override
  String get roomEditSaved => 'Zapisano ustawienia pokoju';

  @override
  String get membersSearch => 'Szukaj członków';

  @override
  String get membersSearchClear => 'Wyczyść wyszukiwanie';

  @override
  String get membersStatusFilter => 'Pokaż';

  @override
  String get membersOnline => 'Dostępni';

  @override
  String get membersAll => 'Wszyscy';

  @override
  String membersShowing(int count, int total) {
    return 'Widoczni: $count z $total';
  }

  @override
  String get membersGroupOwners => 'Właściciele';

  @override
  String get membersGroupModerators => 'Moderatorzy';

  @override
  String get membersGroupMembers => 'Członkowie';

  @override
  String get membersEmpty => 'Brak członków do pokazania';

  @override
  String get membersLoadFailed => 'Nie udało się wczytać członków.';

  @override
  String membersActions(String name) {
    return 'Akcje: $name';
  }

  @override
  String get membersRoleOwner => 'Właściciel';

  @override
  String get membersRoleModerator => 'Moderator';

  @override
  String get membersRoleLeader => 'Lider';

  @override
  String get membersSetOwner => 'Nadaj rolę właściciela';

  @override
  String get membersRemoveOwner => 'Odbierz rolę właściciela';

  @override
  String get membersSetLeader => 'Nadaj rolę lidera';

  @override
  String get membersRemoveLeader => 'Odbierz rolę lidera';

  @override
  String get membersSetModerator => 'Nadaj rolę moderatora';

  @override
  String get membersRemoveModerator => 'Odbierz rolę moderatora';

  @override
  String get membersIgnore => 'Ignoruj';

  @override
  String get membersUnignore => 'Przestań ignorować';

  @override
  String get membersMute => 'Wycisz';

  @override
  String get membersUnmute => 'Pozwól pisać';

  @override
  String get membersRemove => 'Usuń z pokoju';

  @override
  String get membersBan => 'Zablokuj w pokoju';

  @override
  String get membersMuteTitle => 'Wyciszyć użytkownika?';

  @override
  String membersMuteBody(String name) {
    return '$name nie będzie mógł pisać w tym pokoju.';
  }

  @override
  String get membersRemoveTitle => 'Usunąć z pokoju?';

  @override
  String membersRemoveBody(String name) {
    return '$name zostanie usunięty z pokoju.';
  }

  @override
  String get membersBanTitle => 'Zablokować w pokoju?';

  @override
  String membersBanBody(String name) {
    return '$name zostanie usunięty z pokoju i nie będzie mógł do niego wrócić.';
  }

  @override
  String get membersAdd => 'Dodaj';

  @override
  String get membersChooseUsers => 'Wybierz osoby';

  @override
  String get membersAddSelected => 'Dodaj wybrane';

  @override
  String membersAdded(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Dodano $count osoby',
      many: 'Dodano $count osób',
      few: 'Dodano $count osoby',
      one: 'Dodano $count osobę',
    );
    return '$_temp0';
  }

  @override
  String get membersInviteLink => 'Link zaproszenia';

  @override
  String get membersInviteDays => 'Wygasa po';

  @override
  String membersInviteDaysValue(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count dniach',
      one: '$count dniu',
    );
    return '$_temp0';
  }

  @override
  String get membersInviteUses => 'Najwięcej użyć';

  @override
  String membersInviteUsesValue(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count użycia',
      many: '$count użyć',
      few: '$count użycia',
      one: '$count użycie',
    );
    return '$_temp0';
  }

  @override
  String get membersInviteNoLimit => 'Bez limitu';

  @override
  String get membersInviteGenerate => 'Utwórz nowy link';

  @override
  String get membersInviteCopy => 'Kopiuj link';

  @override
  String get membersInviteCopied => 'Skopiowano link';

  @override
  String get membersInviteForever => 'Link nie wygasa.';

  @override
  String membersInviteExpires(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Link wygaśnie za $count dni.',
      one: 'Link wygaśnie za $count dzień.',
    );
    return '$_temp0';
  }

  @override
  String get userInfoDirect => 'Napisz';

  @override
  String get userInfoMention => 'Wspomnij';

  @override
  String get userInfoMore => 'Więcej akcji użytkownika';

  @override
  String get userInfoBlocked => 'Zablokowany';

  @override
  String get userInfoBio => 'O mnie';

  @override
  String get userInfoNickname => 'Pseudonim';

  @override
  String get userInfoLocalTime => 'Czas lokalny';

  @override
  String get userInfoLoadFailed =>
      'Nie udało się wczytać informacji o użytkowniku.';

  @override
  String get userInfoBlock => 'Zablokuj';

  @override
  String get userInfoUnblock => 'Odblokuj';

  @override
  String get userInfoBlockTitle => 'Zablokować użytkownika?';

  @override
  String userInfoBlockBody(String name) {
    return '$name nie będzie mógł pisać do Ciebie w tej rozmowie.';
  }

  @override
  String get userInfoReport => 'Zgłoś';

  @override
  String userInfoReportTitle(String name) {
    return 'Zgłoś: $name';
  }

  @override
  String get userInfoReportReason => 'Powód zgłoszenia';

  @override
  String get userInfoReported => 'Zgłoszenie wysłane';

  @override
  String get roomNotifyMute => 'Wycisz powiadomienia';

  @override
  String get roomNotifyMuteHint => 'Bez powiadomień z tego pokoju.';

  @override
  String get roomNotifyMuteGroup => 'Wycisz @all i @here';

  @override
  String get roomNotifyHideUnread => 'Ukryj licznik nieprzeczytanych';

  @override
  String get roomNotifyHideMentions => 'Ukryj licznik wzmianek';

  @override
  String get roomNotifyDesktop => 'Komputer';

  @override
  String get roomNotifyMobile => 'Telefon';

  @override
  String get roomNotifyEmail => 'E-mail';

  @override
  String get roomNotifySound => 'Dźwięk';

  @override
  String get roomNotifyPlaySound => 'Odtwórz dźwięk';

  @override
  String get roomNotifyDefault => 'Domyślnie';

  @override
  String get roomNotifyAll => 'Wszystkie wiadomości';

  @override
  String get roomNotifyMentions => 'Wzmianki';

  @override
  String get roomNotifyNothing => 'Nic';

  @override
  String get roomNotifySave => 'Zapisz';

  @override
  String get roomNotifySaved => 'Zapisano powiadomienia';

  @override
  String get roomJoin => 'Dołącz';

  @override
  String get roomJoinHint => 'Nie należysz do tego pokoju.';

  @override
  String get roomJoinPassword => 'Hasło do pokoju';

  @override
  String get roomJoinWrongPassword => 'Nieprawidłowe hasło';

  @override
  String get roomJoinNotAllowed => 'Nie możesz dołączyć do tego pokoju.';

  @override
  String get roomJoinNoPreview =>
      'Podgląd wiadomości jest wyłączony. Dołącz, aby je zobaczyć.';

  @override
  String get roomJoinEmpty => 'W tym pokoju nie ma jeszcze wiadomości.';

  @override
  String get roomJoinLoadOlder => 'Wczytaj starsze';

  @override
  String get roomJoinLoadFailed => 'Nie udało się wczytać podglądu pokoju.';

  @override
  String get createNew => 'Utwórz nowe';

  @override
  String get createDirect => 'Wiadomość bezpośrednia';

  @override
  String get createDiscussion => 'Dyskusja';

  @override
  String get createChannel => 'Kanał';

  @override
  String get createTeam => 'Zespół';

  @override
  String get createChannelTitle => 'Utwórz kanał';

  @override
  String get createTeamTitle => 'Utwórz zespół';

  @override
  String get createName => 'Nazwa';

  @override
  String get createNameHint => 'Bez spacji i znaków specjalnych.';

  @override
  String get createNameChecking => 'Sprawdzanie…';

  @override
  String get createNameAvailable => 'Nazwa dostępna';

  @override
  String get createNameInvalid => 'Nazwa zawiera niedozwolone znaki';

  @override
  String get createNameTaken => 'Ta nazwa jest zajęta';

  @override
  String get createTopic => 'Temat';

  @override
  String get createTopicHint => 'Widoczny w nagłówku pokoju';

  @override
  String get createMembers => 'Członkowie';

  @override
  String get createMembersHint => 'Dodaj osoby';

  @override
  String createMembersAdd(String name) {
    return 'Dodaj $name';
  }

  @override
  String createMembersRemove(String name) {
    return 'Usuń $name';
  }

  @override
  String get createPrivate => 'Prywatny';

  @override
  String get createPrivateHint => 'Dołączyć można tylko z zaproszeniem.';

  @override
  String get createPublicHint => 'Każdy może znaleźć i dołączyć.';

  @override
  String get createAdvanced => 'Ustawienia zaawansowane';

  @override
  String get createReadOnly => 'Tylko do odczytu';

  @override
  String get createReadOnlyHint => 'Pisać mogą tylko osoby z uprawnieniem.';

  @override
  String get createBroadcast => 'Rozgłaszanie';

  @override
  String get createBroadcastHint =>
      'Pisać mogą tylko osoby z uprawnieniem; odpowiedzi idą w wiadomości bezpośredniej.';

  @override
  String get createEncrypted => 'Szyfrowanie end-to-end';

  @override
  String get createNotAllowed => 'Nie masz uprawnień, aby utworzyć taki pokój.';

  @override
  String get createSubmit => 'Utwórz';

  @override
  String get createDiscussionTitle => 'Utwórz dyskusję';

  @override
  String get createDiscussionHint =>
      'Dyskusja to osobny pokój powiązany z kanałem, w którym rozmowa nie miesza się z resztą.';

  @override
  String get createDiscussionParent => 'Pokój nadrzędny';

  @override
  String get createDiscussionParentHint => 'Szukaj pokoju';

  @override
  String get createDiscussionParentChange => 'Zmień pokój nadrzędny';

  @override
  String get createDiscussionName => 'Nazwa';

  @override
  String get createDiscussionMessage => 'Wiadomość';

  @override
  String get createDiscussionMessageHint => 'Pierwsza wiadomość (opcjonalnie)';

  @override
  String get catalogTitle => 'Katalog';

  @override
  String get catalogChannels => 'Kanały';

  @override
  String get catalogUsers => 'Użytkownicy';

  @override
  String get catalogTeams => 'Zespoły';

  @override
  String get catalogSearchHint => 'Szukaj';

  @override
  String get catalogSearchClear => 'Wyczyść wyszukiwanie';

  @override
  String get catalogMyTeams => 'Moje zespoły';

  @override
  String get catalogMyTeamsEmpty => 'Nie należysz do żadnego zespołu.';

  @override
  String get catalogEmpty => 'Brak wyników';

  @override
  String get catalogColName => 'Nazwa';

  @override
  String get catalogColMembers => 'Członkowie';

  @override
  String get catalogColChannels => 'Kanały';

  @override
  String get catalogColCreated => 'Utworzono';

  @override
  String get catalogColLastMessage => 'Ostatnia wiadomość';

  @override
  String get catalogColBelongsTo => 'Należy do';

  @override
  String get catalogColUsername => 'Nazwa użytkownika';

  @override
  String get catalogColEmail => 'E-mail';

  @override
  String get catalogColJoined => 'Dołączył';

  @override
  String catalogSortBy(String column) {
    return 'Sortuj według: $column';
  }

  @override
  String catalogSorted(String column, String direction) {
    return '$column, sortowanie $direction';
  }

  @override
  String get catalogAscending => 'rosnąco';

  @override
  String get catalogDescending => 'malejąco';

  @override
  String get loginForgotPassword => 'Nie pamiętasz hasła?';

  @override
  String get loginNewHere => 'Pierwszy raz tutaj?';

  @override
  String get loginCreateAccount => 'Załóż konto';

  @override
  String get loginOr => 'lub';

  @override
  String externalLoginContinueWith(String service) {
    return 'Kontynuuj przez $service';
  }

  @override
  String get externalLoginSaml => 'logowanie jednokrotne (SAML)';

  @override
  String get externalLoginCas => 'CAS';

  @override
  String get externalLoginOtherMethod => 'Zaloguj w przeglądarce';

  @override
  String get externalLoginWaiting => 'Dokończ logowanie w oknie przeglądarki';

  @override
  String get externalLoginWaitingHint =>
      'Po zalogowaniu wrócisz tutaj automatycznie.';

  @override
  String get externalLoginAbort => 'Przerwij';

  @override
  String get externalLoginUnsupported =>
      'Logowanie przez zewnętrzne usługi nie jest dostępne w przeglądarce.';

  @override
  String get externalLoginServicesUnavailable =>
      'Nie udało się pobrać metod logowania.';

  @override
  String get externalLoginBrowserUnavailable =>
      'Nie można otworzyć okna logowania.';

  @override
  String get externalLoginCancelled => 'Logowanie przerwane.';

  @override
  String get externalLoginInvalidCallback =>
      'Serwer zwrócił nieprawidłową odpowiedź.';

  @override
  String get externalLoginHostMismatch =>
      'Odpowiedź przyszła z innego serwera i została odrzucona.';

  @override
  String get externalLoginRejected => 'Serwer odrzucił logowanie.';

  @override
  String get externalLoginFailed => 'Logowanie nie powiodło się.';

  @override
  String get externalLoginOtherAccount =>
      'Okno logowania zwróciło konto, które nie loguje się przez wybraną usługę. Logowanie przerwano, a sesję tego konta zamknięto.';

  @override
  String get externalLoginCasUnavailable =>
      'Ten serwer ma też logowanie CAS, ale aplikacja nie może go dokończyć: serwer przekazuje sesję CAS tylko swojej stronie w przeglądarce. Zaloguj się hasłem albo inną metodą.';

  @override
  String signedInAs(String name, String username, String host) {
    return 'Zalogowano jako $name (@$username) na $host';
  }

  @override
  String signedInAsUsername(String username, String host) {
    return 'Zalogowano jako @$username na $host';
  }

  @override
  String get usernameTitle => 'Wybierz nazwę użytkownika';

  @override
  String get usernameHint =>
      'Konto nie ma jeszcze nazwy użytkownika. Wybierz ją, aby dokończyć logowanie.';

  @override
  String get usernameLabel => 'Nazwa użytkownika';

  @override
  String get usernameSave => 'Zapisz i zaloguj';

  @override
  String get usernameSaving => 'Zapisywanie…';

  @override
  String get usernameEmpty => 'Podaj nazwę użytkownika.';

  @override
  String get usernameInvalid =>
      'Nazwa zawiera niedozwolone znaki albo jest zablokowana.';

  @override
  String get usernameTaken => 'Ta nazwa jest zajęta.';

  @override
  String get usernameRejected =>
      'Ta nazwa jest zajęta albo niezgodna z zasadami serwera.';

  @override
  String get registerTitle => 'Załóż konto';

  @override
  String get registerName => 'Imię i nazwisko';

  @override
  String get registerEmail => 'E-mail';

  @override
  String get registerConfirmPassword => 'Powtórz hasło';

  @override
  String get registerReason => 'Dlaczego chcesz dołączyć?';

  @override
  String get registerSubmit => 'Załóż konto';

  @override
  String get registerSubmitting => 'Zakładanie konta…';

  @override
  String get registerBackToLogin => 'Wróć do logowania';

  @override
  String get registerHaveAccount => 'Masz już konto?';

  @override
  String get registerDisabled => 'Rejestracja jest wyłączona.';

  @override
  String get registerSecretOnly =>
      'Konto można założyć tylko z linku od administratora albo z zaproszenia.';

  @override
  String get registerLoadFailed => 'Nie udało się pobrać ustawień rejestracji.';

  @override
  String get registerRequired => 'Pole wymagane.';

  @override
  String get registerUsernameInvalid =>
      'Niedozwolone znaki w nazwie użytkownika.';

  @override
  String get registerUsernameTaken => 'Ta nazwa jest zajęta.';

  @override
  String get registerEmailInvalid => 'Nieprawidłowy adres e-mail.';

  @override
  String get registerEmailTaken => 'Ten adres jest już używany.';

  @override
  String get registerEmailDomain => 'Ta domena nie jest dozwolona.';

  @override
  String get registerNameInvalid => 'Imię zawiera niedozwolone znaki.';

  @override
  String get registerPasswordsDontMatch => 'Hasła się różnią.';

  @override
  String get registerPasswordPolicy => 'Hasło nie spełnia zasad serwera.';

  @override
  String get registerSecretInvalid => 'Link rejestracyjny jest nieważny.';

  @override
  String get registerCustomFieldRejected => 'Serwer odrzucił pola dodatkowe.';

  @override
  String registerCustomFieldRejectedField(String field) {
    return 'Serwer odrzucił pole „$field”.';
  }

  @override
  String registerCustomFieldRejectedReason(String reason) {
    return 'Serwer odrzucił pola dodatkowe: $reason';
  }

  @override
  String get registerDisabledNow => 'Rejestracja została właśnie wyłączona.';

  @override
  String get registerChooseOption => 'Wybierz jedną z opcji.';

  @override
  String registerTooShort(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Co najmniej $count znaku.',
      many: 'Co najmniej $count znaków.',
      few: 'Co najmniej $count znaki.',
      one: 'Co najmniej $count znak.',
    );
    return '$_temp0';
  }

  @override
  String registerTooLong(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Najwyżej $count znaku.',
      many: 'Najwyżej $count znaków.',
      few: 'Najwyżej $count znaki.',
      one: 'Najwyżej $count znak.',
    );
    return '$_temp0';
  }

  @override
  String get registerDoneTitle => 'Konto założone';

  @override
  String get registerAwaitingApproval =>
      'Konto czeka na zatwierdzenie przez administratora. Zaloguj się, gdy zostanie zatwierdzone.';

  @override
  String get registerVerifyEmail =>
      'Sprawdź skrzynkę i kliknij link w wiadomości, aby potwierdzić adres e-mail. Potem się zaloguj.';

  @override
  String get registerSignInManually =>
      'Konto zostało założone. Zaloguj się, aby kontynuować.';

  @override
  String get passwordRulesTitle => 'Hasło musi spełniać zasady:';

  @override
  String passwordRuleMinLength(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'co najmniej $count znaku',
      many: 'co najmniej $count znaków',
      few: 'co najmniej $count znaki',
      one: 'co najmniej $count znak',
    );
    return '$_temp0';
  }

  @override
  String passwordRuleMaxLength(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'najwyżej $count znaku',
      many: 'najwyżej $count znaków',
      few: 'najwyżej $count znaki',
      one: 'najwyżej $count znak',
    );
    return '$_temp0';
  }

  @override
  String passwordRuleRepeating(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'najwyżej $count takiego samego znaku z rzędu',
      many: 'najwyżej $count takich samych znaków z rzędu',
      few: 'najwyżej $count takie same znaki z rzędu',
      one: 'bez powtórzeń tego samego znaku z rzędu',
    );
    return '$_temp0';
  }

  @override
  String get passwordRuleLowercase => 'mała litera';

  @override
  String get passwordRuleUppercase => 'wielka litera';

  @override
  String get passwordRuleNumber => 'cyfra';

  @override
  String get passwordRuleSpecial => 'znak specjalny';

  @override
  String passwordRuleMet(String rule) {
    return '$rule: spełnione';
  }

  @override
  String passwordRuleUnmet(String rule) {
    return '$rule: niespełnione';
  }

  @override
  String get resetTitle => 'Nie pamiętasz hasła?';

  @override
  String get resetBody =>
      'Podaj adres e-mail konta. Wyślemy na niego link do ustawienia nowego hasła.';

  @override
  String get resetSend => 'Wyślij link';

  @override
  String get resetSending => 'Wysyłanie…';

  @override
  String get resetSent =>
      'Jeśli konto z tym adresem istnieje, wysłaliśmy na nie link do zmiany hasła.';

  @override
  String get resetSendAgain => 'Wyślij ponownie';

  @override
  String get resetUnavailable => 'Reset hasła jest wyłączony na tym serwerze.';

  @override
  String get inviteTitle => 'Zaproszenie';

  @override
  String inviteForeignServer(String host) {
    return 'Zaproszenie prowadzi do serwera $host, którego nie ma w aplikacji. Sprawdzić zaproszenie na tym serwerze?';
  }

  @override
  String get inviteCheck => 'Sprawdź zaproszenie';

  @override
  String get inviteValidating => 'Sprawdzanie zaproszenia…';

  @override
  String inviteValid(String host) {
    return 'Zaproszenie do pokoju na serwerze $host jest ważne.';
  }

  @override
  String get inviteSignIn => 'Zaloguj się i dołącz';

  @override
  String get inviteRegister => 'Załóż konto i dołącz';

  @override
  String get inviteJoin => 'Dołącz';

  @override
  String get inviteJoining => 'Dołączanie…';

  @override
  String inviteOtherAccount(String host, String current) {
    return 'Zaproszenie dotyczy serwera $host, a bieżące konto jest na $current. Aplikacja obsługuje jedno konto naraz: wyloguj się, aby z niego skorzystać.';
  }

  @override
  String get inviteInvalid =>
      'Zaproszenie jest nieważne, wygasło albo zostało już wykorzystane.';

  @override
  String get inviteBanned =>
      'Masz blokadę w tym pokoju, więc nie możesz do niego dołączyć.';

  @override
  String get inviteFailed => 'Nie udało się sprawdzić zaproszenia.';

  @override
  String get inviteJoinFailed => 'Nie udało się dołączyć do pokoju.';

  @override
  String get linkConfirmServerTitle => 'Otworzyć link z innego serwera?';

  @override
  String get linkConfirmServerLead =>
      'Link prowadzi do serwera, którego nie ma w aplikacji:';

  @override
  String get linkConfirmServerHint =>
      'Otwórz go tylko, jeśli ufasz temu serwerowi.';

  @override
  String get linkConfirmLoginTitle => 'Zalogować się z linku?';

  @override
  String get linkConfirmLoginLead => 'Link zaloguje cię na serwerze:';

  @override
  String get linkConfirmLoginHint =>
      'Kontynuuj tylko wtedy, gdy wiesz, skąd pochodzi.';

  @override
  String get linkServerKnown => 'Ten serwer jest już w aplikacji.';

  @override
  String get linkServerUnknown => 'Tego serwera nie ma w aplikacji.';

  @override
  String get linkOpen => 'Otwórz';

  @override
  String get linkSignIn => 'Zaloguj';

  @override
  String get linkInvalid => 'Nieprawidłowy link.';

  @override
  String linkWaitingForLogin(String host) {
    return 'Zaloguj się na $host, aby otworzyć link.';
  }

  @override
  String get linkRoomNotFound =>
      'Nie należysz do tego pokoju albo on nie istnieje.';

  @override
  String get linkOpenFailed => 'Nie udało się otworzyć linku.';

  @override
  String serverSupportEnding(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: 'Wsparcie tej wersji serwera kończy się za $days dnia.',
      many: 'Wsparcie tej wersji serwera kończy się za $days dni.',
      few: 'Wsparcie tej wersji serwera kończy się za $days dni.',
      one: 'Wsparcie tej wersji serwera kończy się za $days dzień.',
      zero: 'Wsparcie tej wersji serwera kończy się dzisiaj.',
    );
    return '$_temp0';
  }

  @override
  String get serverSupportEndingSoon =>
      'Wsparcie tej wersji serwera wkrótce się skończy.';

  @override
  String get serverSupportUnsupported =>
      'Ta wersja serwera nie jest już wspierana. Poproś administratora o aktualizację.';

  @override
  String get serverSupportLearnMore => 'Więcej informacji';

  @override
  String get serverSupportDismiss => 'Zamknij ostrzeżenie';

  @override
  String get firstSyncFailedTitle => 'Nie udało się pobrać danych konta';

  @override
  String firstSyncFailedBody(String host) {
    return 'Sprawdź połączenie z serwerem $host i spróbuj ponownie albo wyloguj się.';
  }

  @override
  String get roomPanelTeamChannels => 'Kanały zespołu';

  @override
  String get teamChannelsSearch => 'Szukaj kanałów';

  @override
  String get teamChannelsSearchClear => 'Wyczyść szukanie';

  @override
  String get teamChannelsFilter => 'Filtr kanałów';

  @override
  String get teamChannelsAll => 'Wszystkie';

  @override
  String get teamChannelsAutoJoin => 'Automatyczne dołączanie';

  @override
  String get teamChannelsAutoJoinTag => 'Autodołączanie';

  @override
  String teamChannelsShowing(int count, int total) {
    return 'Widoczne: $count z $total';
  }

  @override
  String get teamChannelsEmpty => 'Brak kanałów w tym zespole';

  @override
  String get teamChannelsLoadFailed => 'Nie udało się wczytać kanałów zespołu';

  @override
  String get teamChannelsAddExisting => 'Dodaj istniejące';

  @override
  String get teamChannelsCreate => 'Utwórz nowy';

  @override
  String teamChannelsActions(String name) {
    return 'Akcje kanału $name';
  }

  @override
  String get teamChannelPublic => 'kanał publiczny';

  @override
  String get teamChannelPrivate => 'kanał prywatny';

  @override
  String get teamChannelsRemove => 'Usuń z zespołu';

  @override
  String get teamChannelsRemoveTitle => 'Usunąć kanał z zespołu?';

  @override
  String teamChannelsRemoveBody(String name) {
    return 'Kanał $name wróci do przestrzeni roboczej i nie zostanie usunięty.';
  }

  @override
  String get teamChannelsDelete => 'Usuń kanał';

  @override
  String get teamChannelsDeleteTitle => 'Usunąć kanał?';

  @override
  String teamChannelsDeleteBody(String name) {
    return 'Kanał $name i wszystkie jego wiadomości zostaną usunięte. Tego nie da się cofnąć.';
  }

  @override
  String teamChannelsRemoved(String name) {
    return 'Kanał $name usunięty z zespołu';
  }

  @override
  String teamChannelsDeleted(String name) {
    return 'Kanał $name został usunięty';
  }

  @override
  String teamChannelsAutoJoinOn(String name) {
    return 'Nowi członkowie zespołu dołączą do $name automatycznie';
  }

  @override
  String teamChannelsAutoJoinOff(String name) {
    return 'Automatyczne dołączanie do $name wyłączone';
  }

  @override
  String get teamChannelsAdded => 'Kanały zostały dodane';

  @override
  String get teamChannelsCreated => 'Kanał został utworzony w zespole';

  @override
  String get teamAddExistingTitle => 'Dodaj istniejące kanały';

  @override
  String get teamAddExistingLabel => 'Kanały';

  @override
  String get teamAddExistingHint => 'Nazwa kanału, którego jesteś właścicielem';

  @override
  String get teamAddExistingNone => 'Brak pasujących kanałów';

  @override
  String get teamAddExistingAdd => 'Dodaj';

  @override
  String teamAddExistingUnselect(String name) {
    return 'Usuń $name z wybranych';
  }

  @override
  String get teamErrorLastOwner =>
      'Jesteś ostatnim właścicielem zespołu. Wyznacz innego właściciela, zanim go opuścisz.';

  @override
  String get teamErrorLastOwnerMember =>
      'To ostatni właściciel zespołu. Najpierw wyznacz innego właściciela.';

  @override
  String get teamErrorAlreadyInTeam => 'Ten kanał jest już w zespole';

  @override
  String get teamErrorNoOwnerChannel =>
      'Tylko właściciele mogą dodać ten kanał do zespołu';

  @override
  String get teamErrorNotFound => 'Ten zespół już nie istnieje';

  @override
  String get teamErrorPrivate =>
      'Ten zespół jest prywatny i nie należysz do niego';

  @override
  String teamParentLink(String name) {
    return 'Przejdź do zespołu $name';
  }

  @override
  String get roomInfoConvertToTeam => 'Zamień w zespół';

  @override
  String get roomInfoConvertToTeamBody =>
      'Zamieniasz ten kanał w zespół. Wszyscy członkowie zostaną zachowani.';

  @override
  String get roomInfoConvertedToTeam => 'Kanał zamieniony w zespół';

  @override
  String get roomInfoMoveToTeam => 'Przenieś do zespołu';

  @override
  String get roomInfoConvertToChannel => 'Zamień w kanał';

  @override
  String get teamConfirmTitle => 'Potwierdzenie';

  @override
  String get teamContinue => 'Dalej';

  @override
  String get teamBack => 'Wstecz';

  @override
  String get teamYes => 'Tak';

  @override
  String get teamMoveTitle => 'Wybierz zespół';

  @override
  String get teamMoveDescription1 =>
      'Kanał przeniesiony do zespołu trafia do kontekstu zespołu. Jego członkowie spoza zespołu zachowają dostęp do kanału, ale nie zostaną członkami zespołu.';

  @override
  String get teamMoveDescription2 =>
      'Kanałem nadal zarządzają jego właściciele.';

  @override
  String get teamMoveDescription3 =>
      'Członkowie zespołu, nawet jego właściciele, nie widzą treści kanału, jeśli do niego nie należą.';

  @override
  String get teamMoveDescription4 =>
      'Właściciel zespołu będzie mógł usuwać członków z kanału.';

  @override
  String get teamMoveTeamLabel => 'Zespół';

  @override
  String get teamMoveSearchHint => 'Nazwa zespołu';

  @override
  String get teamMoveNone => 'Brak pasujących zespołów';

  @override
  String teamMoveConfirmBody(String name) {
    return 'Czy po przeczytaniu powyższych informacji przenieść kanał do zespołu $name?';
  }

  @override
  String get teamMoved => 'Kanał przeniesiony do zespołu';

  @override
  String get teamChannelName => 'Nazwa kanału';

  @override
  String get teamJoinedAt => 'Dołączono';

  @override
  String get teamMembersCount => 'Członkowie';

  @override
  String get teamSelectAll => 'Zaznacz wszystkie';

  @override
  String get teamChannelLastOwner =>
      'Jesteś ostatnim właścicielem tego kanału. Po opuszczeniu zespołu kanał zostanie w zespole, a ty zarządzasz nim spoza zespołu.';

  @override
  String get teamMemberLastOwner =>
      'Ta osoba jest ostatnim właścicielem tego kanału.';

  @override
  String get teamLeaveTitle => 'Opuść zespół';

  @override
  String get teamLeaveChooseBody =>
      'Wybierz kanały zespołu, które chcesz opuścić.';

  @override
  String get teamLeaveConfirmBody => 'Opuszczasz ten zespół.';

  @override
  String get teamLeave => 'Opuść';

  @override
  String get teamLeft => 'Opuszczono zespół';

  @override
  String get teamConvertTitle => 'Zamiana zespołu w kanał';

  @override
  String get teamConvertChooseBody =>
      'Zaznacz kanały zespołu, które chcesz usunąć. Niezaznaczone wrócą do przestrzeni roboczej, a publiczne pozostaną widoczne dla wszystkich.';

  @override
  String get teamConvertConfirmBody => 'Zamieniasz ten zespół w kanał.';

  @override
  String get teamConvert => 'Zamień';

  @override
  String get teamConverted => 'Zespół zamieniony w kanał';

  @override
  String get teamDeleteChooseTitle => 'A co z kanałami?';

  @override
  String get teamDeleteChooseWarning => 'Tego nie da się cofnąć.';

  @override
  String get teamDeleteChooseBody =>
      'Po usunięciu zespołu znikną cała jego treść i ustawienia. Zaznacz kanały, które chcesz usunąć; pozostałe wrócą do przestrzeni roboczej, a publiczne pozostaną widoczne dla wszystkich.';

  @override
  String teamDeleteConfirmBody(String name) {
    return 'Zespół $name i wszystkie jego wiadomości zostaną usunięte. Tego nie da się cofnąć.';
  }

  @override
  String get teamDeletedChannels => 'Te kanały zostaną usunięte:';

  @override
  String get teamKeptChannels => 'Te kanały wrócą do przestrzeni roboczej:';

  @override
  String get teamDeleteConfirm => 'Tak, usuń';

  @override
  String get teamDeleted => 'Zespół został usunięty';

  @override
  String get teamChannelsLoading => 'Wczytywanie kanałów zespołu…';

  @override
  String get memberRemoveFromTeam => 'Usuń z zespołu';

  @override
  String get teamRemoveMemberTitle => 'Usuwanie członka';

  @override
  String get teamRemoveMemberChooseBody =>
      'Wybierz kanały, z których użytkownik ma zostać usunięty.';

  @override
  String teamRemoveMemberConfirmBody(String name) {
    return 'Usuwasz $name z tego zespołu.';
  }

  @override
  String get teamRemove => 'Usuń';

  @override
  String get teamMemberRemoved => 'Użytkownik został usunięty z zespołu';

  @override
  String get roomInviteTitle => 'Zaproszenie do rozmowy';

  @override
  String get roomInviteBody => 'Masz zaproszenie do rozmowy od';

  @override
  String get roomInviteAccept => 'Przyjmij';

  @override
  String get roomInviteReject => 'Odrzuć';

  @override
  String get roomInviteRejectTitle => 'Odrzucić zaproszenie?';

  @override
  String roomInviteRejectDmBody(String user) {
    return 'Odrzucasz zaproszenie do rozmowy z $user. Tego nie da się cofnąć.';
  }

  @override
  String roomInviteRejectRoomBody(String user, String room) {
    return 'Odrzucasz zaproszenie od $user do $room. Tego nie da się cofnąć.';
  }

  @override
  String roomInviteFrom(String user) {
    return 'Zaproszenie od $user';
  }

  @override
  String get roomInvited => 'zaproszenie';

  @override
  String get e2eeBannerSaveTitle => 'Zapisz nowe hasło szyfrowania';

  @override
  String get e2eeBannerSaveBody =>
      'Kliknij, żeby zobaczyć i zapisać nowe hasło szyfrowania.';

  @override
  String get e2eeBannerEnterTitle => 'Podaj hasło szyfrowania';

  @override
  String get e2eeBannerEnterBody =>
      'Kliknij, żeby podać hasło i odczytać zaszyfrowane wiadomości.';

  @override
  String get e2eeBannerWrongBody =>
      'Hasło szyfrowania wygląda na złe. Kliknij, żeby spróbować ponownie.';

  @override
  String get e2eeBannerError =>
      'Nie udało się uruchomić szyfrowania end-to-end.';

  @override
  String get e2eeBannerMemoryOnly =>
      'Brak systemowego magazynu haseł: klucze szyfrowania są tylko w pamięci. Po ponownym uruchomieniu trzeba będzie podać hasło szyfrowania.';

  @override
  String get e2eeBannerDismiss => 'Ukryj komunikat';

  @override
  String get e2eeSaveTitle => 'Zapisz hasło szyfrowania';

  @override
  String get e2eeSaveBody =>
      'Twórz bezpieczne pokoje prywatne i rozmowy z szyfrowaniem end-to-end. To hasło nie jest przechowywane na serwerze. Możesz go użyć na wszystkich swoich urządzeniach.';

  @override
  String get e2eeSaveOnce =>
      'Zapisz je teraz w bezpiecznym miejscu: bez niego nie odczytasz zaszyfrowanych wiadomości na innych urządzeniach.';

  @override
  String get e2eeSavePasswordIs => 'Twoje hasło szyfrowania:';

  @override
  String get e2eeSaveMemoryOnly =>
      'To urządzenie nie ma systemowego magazynu haseł. Jeśli zamkniesz program przed zapisaniem hasła, przepadnie ono razem z dostępem do zaszyfrowanych wiadomości.';

  @override
  String get e2eeCopy => 'Kopiuj hasło';

  @override
  String get e2eeCopied => 'Hasło skopiowane do schowka';

  @override
  String get e2eeSaveLater => 'Później';

  @override
  String get e2eeSaveLaterHint => 'Możesz to zrobić później z menu konta.';

  @override
  String get e2eeSaveConfirm => 'Hasło zapisane';

  @override
  String get e2eeEnabledToast => 'Szyfrowanie end-to-end włączone';

  @override
  String get e2eeEnterTitle => 'Podaj hasło szyfrowania';

  @override
  String get e2eeEnterBody =>
      'Żeby czytać zaszyfrowane pokoje prywatne i rozmowy, podaj hasło szyfrowania. Trzeba je podać na każdym urządzeniu, bo klucz nie jest przechowywany na serwerze.';

  @override
  String get e2eePasswordLabel => 'Hasło szyfrowania';

  @override
  String get e2eeUnlock => 'Odblokuj';

  @override
  String get e2eeForgotPassword => 'Nie pamiętasz hasła? Zresetuj je';

  @override
  String get e2eeWrongPassword => 'Złe hasło szyfrowania';

  @override
  String get e2eeInvalidPassword =>
      'Hasło nie może być puste ani zawierać znaków spoza alfabetu łacińskiego (np. „ą”).';

  @override
  String get e2eeNetworkError =>
      'Nie udało się połączyć z serwerem. Spróbuj ponownie.';

  @override
  String get e2eeNotAllowed => 'Tej operacji nie można teraz wykonać.';

  @override
  String get e2eeChangeTitle => 'Zmień hasło szyfrowania';

  @override
  String get e2eeChangeBody =>
      'Hasło do szyfrowania i odszyfrowywania wiadomości nie jest zapisywane na serwerze. Przechowuj je bezpiecznie, bo będzie potrzebne na innych urządzeniach.';

  @override
  String get e2eeNewPassword => 'Nowe hasło szyfrowania';

  @override
  String get e2eeConfirmPassword => 'Powtórz nowe hasło szyfrowania';

  @override
  String get e2eePasswordsDiffer => 'Hasła się różnią';

  @override
  String get e2eePasswordPolicy => 'Hasło szyfrowania nie spełnia wymagań.';

  @override
  String get e2eeComposerNotReady =>
      'Szyfrowanie tego pokoju nie jest jeszcze gotowe. Wiadomości poczekają i wyjdą zaszyfrowane, gdy przyjdzie klucz.';

  @override
  String get e2eeChangeSave => 'Zapisz zmiany';

  @override
  String get e2eeChangeDone => 'Hasło szyfrowania zostało zmienione';

  @override
  String get e2eeResetTitle => 'Resetuj hasło szyfrowania';

  @override
  String get e2eeResetBody =>
      'Reset wyloguje cię na wszystkich urządzeniach, a po ponownym zalogowaniu powstanie nowe hasło szyfrowania. Odzyskasz dostęp do szyfrowanych pokoi, w których ktoś z członków jest online, ale nie do tych, w których nikogo nie ma.';

  @override
  String get e2eeResetWarning =>
      'Wiadomości zaszyfrowane starymi kluczami mogą zostać nieczytelne na zawsze.';

  @override
  String get e2eeResetConfirm => 'Resetuj';

  @override
  String get e2eeResetTwoFactor => 'Potwierdź reset.';

  @override
  String get e2eeResetAccountPassword => 'Hasło do konta';

  @override
  String get e2eeResetInvalidCode => 'Zły kod albo hasło. Spróbuj ponownie.';

  @override
  String get e2eeMenuSection => 'Szyfrowanie end-to-end';

  @override
  String get e2eeMenuRetry => 'Uruchom szyfrowanie ponownie';

  @override
  String get e2eeEncrypted => 'Zaszyfrowany';

  @override
  String e2eeRoomIsEncrypted(String room) {
    return '$room jest szyfrowany';
  }

  @override
  String get e2eeRoomSaveToAccess =>
      'Zapisz hasło szyfrowania end-to-end, żeby uzyskać dostęp';

  @override
  String get e2eeRoomEnterToAccess =>
      'Podaj hasło szyfrowania end-to-end, żeby uzyskać dostęp';

  @override
  String get e2eeRoomCheckBack => 'Sprawdź później';

  @override
  String e2eeRoomWaitingKeys(String room) {
    return 'Klucze szyfrowania pokoju $room muszą zostać zaktualizowane, żeby dać ci dostęp. Musi być wtedy online inny członek pokoju.';
  }

  @override
  String get e2eeRoomRequestKey => 'Poproś ponownie o klucz';

  @override
  String get e2eeRoomKeyRequested => 'Poproszono członków pokoju o klucz';

  @override
  String get e2eeEnable => 'Włącz szyfrowanie E2E';

  @override
  String get e2eeDisable => 'Wyłącz szyfrowanie E2E';

  @override
  String get e2eeEnableTitle => 'Włączyć szyfrowanie?';

  @override
  String get e2eeEnableBody =>
      'Szyfrowanie end-to-end chroni prywatność rozmowy: wiadomości i pliki w tym pokoju odczytają tylko jego członkowie. Wcześniejsze wiadomości zostaną bez szyfrowania.';

  @override
  String get e2eeEnableConfirm => 'Włącz szyfrowanie';

  @override
  String get e2eeDisableTitle => 'Wyłączyć szyfrowanie?';

  @override
  String get e2eeDisableBody =>
      'Wyłączenie szyfrowania osłabi prywatność tego pokoju: nowe wiadomości i pliki będą wysyłane bez szyfrowania i serwer zobaczy ich treść. Szyfrowanie można później włączyć ponownie.';

  @override
  String get e2eeDisableConfirm => 'Wyłącz szyfrowanie';

  @override
  String e2eeEnabledForRoom(String room) {
    return 'Szyfrowanie end-to-end włączone w $room';
  }

  @override
  String e2eeDisabledForRoom(String room) {
    return 'Szyfrowanie end-to-end wyłączone w $room';
  }

  @override
  String get e2eeToggleFailed => 'Nie udało się zmienić szyfrowania pokoju.';

  @override
  String get e2eeEnforced => 'Serwer wymaga szyfrowania pokoi prywatnych.';

  @override
  String get e2eeResetRoomKeyHint =>
      'Jeśli nikt nie ma dostępu do zaszyfrowanych treści, możesz zamiast tego zresetować klucze szyfrowania.';

  @override
  String get e2eeResetRoomKeyTitle => 'Zresetuj klucze szyfrowania';

  @override
  String get e2eeResetRoomKeyDescription =>
      'Reset kluczy zostawia szyfrowanie włączone, ale dostęp do wcześniej zaszyfrowanych treści może przepaść.';

  @override
  String get e2eeResetRoomKeyButton => 'Zresetuj klucze szyfrowania pokoju';

  @override
  String get e2eeResetRoomKeyModalBody =>
      'Reset kluczy zalecamy tylko wtedy, gdy żaden członek pokoju nie ma ważnego klucza, który przywróciłby dostęp do wcześniejszych treści. Wszyscy członkowie mogą stracić dostęp do wcześniej zaszyfrowanych treści. Zachowaj ostrożność.';

  @override
  String get e2eeResetRoomKeyIrreversible => 'Tej operacji nie można cofnąć.';

  @override
  String get e2eeResetRoomKeyDone => 'Klucze szyfrowania zresetowane';

  @override
  String get e2eeResetRoomKeyFailed =>
      'Nie udało się zresetować kluczy szyfrowania.';

  @override
  String get e2eMsgEncrypted => 'Zaszyfrowana end-to-end';

  @override
  String get e2eMsgWaitingForKey => 'Czekam na klucz szyfrowania…';

  @override
  String get e2eMsgNotReady => 'Szyfrowanie end-to-end nie jest gotowe';

  @override
  String get e2eMsgUnknownKey =>
      'Wiadomość zaszyfrowana kluczem, którego nie masz';

  @override
  String get e2eMsgCorrupted => 'Nie udało się odszyfrować wiadomości';

  @override
  String get e2eMsgUnsupported => 'Nieobsługiwany sposób szyfrowania';

  @override
  String get e2eBlockUnknownRoom => 'Wyślę po wczytaniu pokoju, zaszyfrowaną';

  @override
  String get e2eBlockNotReady => 'Wyślę, gdy szyfrowanie będzie gotowe';

  @override
  String get e2eBlockWaitingForKey =>
      'Wyślę po otrzymaniu klucza szyfrowania pokoju';

  @override
  String get e2eBlockFilesDisabled =>
      'Serwer nie pozwala wysyłać plików w pokojach szyfrowanych';

  @override
  String get e2eBlockEncryptionDisabled =>
      'Pokój nie jest już szyfrowany, więc wiadomość nie poszła';

  @override
  String get e2eDiscard => 'Odrzuć';

  @override
  String get e2eSendUnencrypted => 'Wyślij bez szyfrowania';

  @override
  String get e2eSendUnencryptedTitle => 'Wysłać bez szyfrowania?';

  @override
  String get e2eSendUnencryptedBody =>
      'Pokój przestał być szyfrowany. Wiadomości napisane w nim, gdy był szyfrowany, zostaną wysłane jawnie i serwer zobaczy ich treść.';

  @override
  String get e2eSendUnencryptedFailed =>
      'Nie udało się wysłać wiadomości bez szyfrowania.';

  @override
  String e2eEditBlocked(String reason) {
    return 'Nie można edytować tej wiadomości. $reason';
  }

  @override
  String get e2eEditUndecryptable =>
      'Nie można edytować wiadomości, której nie udało się odszyfrować';

  @override
  String get e2eReasonNotReady => 'Szyfrowanie end-to-end nie jest gotowe.';

  @override
  String get e2eReasonNoKey => 'Brak klucza szyfrowania pokoju.';

  @override
  String get e2eReasonFiles =>
      'Serwer nie pozwala wysyłać plików w pokojach szyfrowanych.';

  @override
  String get e2eReasonDisabled =>
      'Pokój nie jest już szyfrowany. Najpierw wyślij jego wiadomości bez szyfrowania.';

  @override
  String get e2eFileCorrupted => 'Plik jest uszkodzony albo został podmieniony';

  @override
  String get e2eFileUnavailable => 'Nie można odszyfrować pliku';

  @override
  String get e2eDiscussionFirstMessageDisabled =>
      'W tej dyskusji można wysyłać wiadomości szyfrowane end-to-end dopiero po jej utworzeniu.';

  @override
  String get e2eCreateEncryptedHint => 'Wiadomości będą szyfrowane end-to-end';

  @override
  String get e2eCreateEnforced =>
      'Wymagane przez zasady bezpieczeństwa serwera';

  @override
  String get logoutE2eeUnsaved =>
      'Hasło szyfrowania nie jest zapisane. Po wylogowaniu przepadnie, a zaszyfrowane wiadomości staną się nieczytelne. Zapisz je teraz:';

  @override
  String logoutUnsent(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count niewysłanej wiadomości zostanie usunięte z tego urządzenia.',
      many:
          '$count niewysłanych wiadomości zostanie usuniętych z tego urządzenia.',
      few: '$count niewysłane wiadomości zostaną usunięte z tego urządzenia.',
      one: 'Jedna niewysłana wiadomość zostanie usunięta z tego urządzenia.',
    );
    return '$_temp0';
  }

  @override
  String logoutUploads(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count pliku jest jeszcze wysyłane i przepadnie.',
      many:
          '$count plików jest jeszcze wysyłanych albo czeka na ponowienie i przepadnie.',
      few:
          '$count pliki są jeszcze wysyłane albo czekają na ponowienie i przepadną.',
      one: 'Jeden plik jest jeszcze wysyłany albo czeka na ponowienie i przepadnie.',
    );
    return '$_temp0';
  }

  @override
  String get logoutDeviceHistory =>
      'Kopia historii na tym urządzeniu też zostanie usunięta. Nie ma jej na serwerze ani na innych urządzeniach. Żeby ją zachować, najpierw zapisz ją do pliku na stronie „Historia na tym urządzeniu”.';

  @override
  String get logoutAnyway => 'Wyloguj mimo to';

  @override
  String get accountsBackToAccounts => 'Wróć do kont';

  @override
  String get accountsAdd => 'Dodaj konto';

  @override
  String accountsMentions(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count wzmianki',
      many: '$count wzmianek',
      few: '$count wzmianki',
      one: '1 wzmianka',
    );
    return '$_temp0';
  }

  @override
  String get accountsUnread => 'nieprzeczytane';

  @override
  String get accountsMuted => 'powiadomienia wyciszone';

  @override
  String get accountsOffline => 'brak połączenia';

  @override
  String get accountsExpired => 'sesja wygasła';

  @override
  String get accountsOpening => 'otwiera się';

  @override
  String accountsSwitch(String server) {
    return 'Przełącz konto, teraz $server';
  }

  @override
  String accountsMenuTitle(String server) {
    return 'Konto $server';
  }

  @override
  String get accountsMute => 'Wycisz powiadomienia';

  @override
  String get accountsUnmute => 'Włącz powiadomienia';

  @override
  String get accountsTheme => 'Motyw tego serwera';

  @override
  String get accountsThemeGlobal => 'Jak globalnie';

  @override
  String get accountsMoveUp => 'Przesuń wyżej';

  @override
  String get accountsMoveDown => 'Przesuń niżej';

  @override
  String get accountsLogout => 'Wyloguj z tego serwera';

  @override
  String accountsExpiredNotice(String server) {
    return 'Sesja na $server wygasła.';
  }

  @override
  String accountsKeysResetNotice(String server) {
    return 'Klucze szyfrowania na $server zostały zresetowane, a serwer wylogował to konto.';
  }

  @override
  String get accountsSignInAgain => 'Zaloguj się';

  @override
  String linkAddAccount(String host) {
    return 'Zaloguj się na $host, aby otworzyć link. Konto dojdzie do listy kont, a obecne zostaną.';
  }

  @override
  String get roomDraft => 'Szkic';

  @override
  String get roomDraftThread => 'Szkic w wątku';

  @override
  String roomDraftPreview(String text) {
    return 'Szkic: $text';
  }

  @override
  String get localSearchTitle => 'Szukaj w wiadomościach';

  @override
  String localSearchRoomListEntry(String text) {
    return 'Szukaj w wiadomościach: „$text”';
  }

  @override
  String get localSearchPlaceholder => 'Szukaj we wszystkich pokojach';

  @override
  String get localSearchClear => 'Wyczyść wyszukiwanie';

  @override
  String get localSearchHint =>
      'Słowa w dowolnej kolejności, także ich fragmenty, a frazy w cudzysłowie. Wielkość liter i ogonki nie mają znaczenia.';

  @override
  String localSearchRange(String date) {
    return 'Na tym urządzeniu są wiadomości od $date. Starszych może brakować.';
  }

  @override
  String get localSearchRangeEmpty =>
      'Na tym urządzeniu nie ma jeszcze wiadomości do przeszukania.';

  @override
  String localSearchIndexing(int count) {
    return 'Przygotowanie wyszukiwania: $count wiadomości. Wyniki mogą być niepełne.';
  }

  @override
  String get localSearchDownload => 'Historia na tym urządzeniu';

  @override
  String get localSearchStart => 'Wpisz tekst albo wybierz filtr.';

  @override
  String get localSearchEmpty => 'Brak wyników na tym urządzeniu.';

  @override
  String get localSearchFailed => 'Nie udało się przeszukać wiadomości.';

  @override
  String get localSearchUnavailable =>
      'Szukanie na tym urządzeniu jest niedostępne.';

  @override
  String localSearchCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count wyniku',
      many: '$count wyników',
      few: '$count wyniki',
      one: '$count wynik',
      zero: 'Brak wyników',
    );
    return '$_temp0';
  }

  @override
  String localSearchFilterPerson(String name) {
    return 'Osoba: $name';
  }

  @override
  String get localSearchFilterPersonAny => 'wszyscy';

  @override
  String localSearchFilterRoom(String name) {
    return 'Pokój: $name';
  }

  @override
  String get localSearchFilterRoomAny => 'wszystkie';

  @override
  String localSearchFilterDate(String range) {
    return 'Data: $range';
  }

  @override
  String get localSearchDateAny => 'dowolna';

  @override
  String get localSearchDateWeek => 'ostatni tydzień';

  @override
  String get localSearchDateMonth => 'ostatni miesiąc';

  @override
  String get localSearchDateYear => 'ostatni rok';

  @override
  String get localSearchDateOlder => 'starsze niż rok';

  @override
  String get localSearchDateCustom => 'własny zakres…';

  @override
  String localSearchDateBetween(String from, String to) {
    return '$from – $to';
  }

  @override
  String get localSearchFilterFiles => 'Tylko z plikami';

  @override
  String get localSearchPickPerson => 'Wybierz osobę';

  @override
  String get localSearchPickRoom => 'Wybierz pokój';

  @override
  String get localSearchPickSearch => 'Szukaj';

  @override
  String get localSearchPickEmpty => 'Nic nie znaleziono.';

  @override
  String localSearchHitLabel(
    String author,
    String room,
    String date,
    String text,
  ) {
    return '$author w $room, $date: $text';
  }

  @override
  String get localSearchFromServer => 'Z serwera';

  @override
  String localSearchRoomRange(String date) {
    return 'Najpierw wyniki z tego urządzenia (od $date), potem z serwera.';
  }

  @override
  String get localSearchRoomEncrypted =>
      'Pokój jest szyfrowany, więc szukanie obejmuje tylko wiadomości na tym urządzeniu.';

  @override
  String get localSearchRoomLeft =>
      'Pokój opuszczono, więc szukanie obejmuje tylko wiadomości na tym urządzeniu.';

  @override
  String get localSearchOffline =>
      'Bez połączenia: wyniki tylko z tego urządzenia.';

  @override
  String get localSearchServerFailed => 'Nie udało się przeszukać serwera.';

  @override
  String get localSearchAllRooms => 'Szukaj we wszystkich pokojach';

  @override
  String get localSearchOpsTitle => 'Operatory (działają też angielskie)';

  @override
  String get localSearchOpAuthorExample => 'od:anna';

  @override
  String get localSearchOpAuthor => 'wiadomości osoby (także from:)';

  @override
  String get localSearchOpRoomExample => 'w:general';

  @override
  String get localSearchOpRoom => 'w pokoju (in:)';

  @override
  String get localSearchOpHasExample => 'ma:plik  ma:link';

  @override
  String get localSearchOpHas =>
      'z plikiem albo odnośnikiem (has:file, has:link)';

  @override
  String get localSearchOpDateExample => 'po:1.12.2026  przed:dziś';

  @override
  String get localSearchOpDate => 'po dniu albo przed dniem (after:, before:)';

  @override
  String get localSearchOpPinnedExample => 'przypięte:';

  @override
  String get localSearchOpPinned => 'tylko przypięte (is:pinned)';

  @override
  String get localSearchOpExcludeExample => '-słowo';

  @override
  String get localSearchOpExclude => 'bez tego słowa albo frazy';

  @override
  String get localSearchOpQuotedExample => 'od:\"Anna Nowak\"';

  @override
  String get localSearchOpQuoted => 'nazwy ze spacją w cudzysłowie';

  @override
  String localSearchMissingPerson(String name) {
    return 'Na tym urządzeniu nie ma wiadomości osoby „$name”. Wybierz osobę z podpowiedzi albo w filtrze.';
  }

  @override
  String localSearchMissingRoom(String name) {
    return 'Nie ma pokoju „$name”. Wybierz pokój z podpowiedzi albo w filtrze.';
  }

  @override
  String get localSearchSuggestions => 'Podpowiedzi';

  @override
  String localSearchDateFrom(String date) {
    return 'od $date';
  }

  @override
  String localSearchDateUntil(String date) {
    return 'do $date';
  }

  @override
  String get deviceHistoryTitle => 'Historia na tym urządzeniu';

  @override
  String get deviceHistoryKeep => 'Zachowuj historię na tym urządzeniu';

  @override
  String get deviceHistoryKeepBody =>
      'Aplikacja sama pobiera wiadomości ze wszystkich pokoi konta, także szyfrowanych, razem z odpowiedziami w wątkach, i obejmuje pokoje dołączone później. Wiadomości, które serwer usunie po terminie, zostają tutaj, a usunięte ręcznie znikają jak dotąd. Pobieranie trwa tylko wtedy, gdy aplikacja działa, więc trzeba ją czasem uruchomić. Kopia jest tylko tutaj, nie ma jej na serwerze ani na innych urządzeniach, a wylogowanie ją usuwa.';

  @override
  String deviceHistoryPolicy(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: 'Serwer usuwa wiadomości starsze niż $days dnia.',
      many: 'Serwer usuwa wiadomości starsze niż $days dni.',
      few: 'Serwer usuwa wiadomości starsze niż $days dni.',
      one: 'Serwer usuwa wiadomości starsze niż $days dzień.',
    );
    return '$_temp0';
  }

  @override
  String get deviceHistoryNoPolicy =>
      'Serwer nie ma teraz włączonego terminu przechowywania.';

  @override
  String get deviceHistoryDownload => 'Pobierz całą historię';

  @override
  String get deviceHistoryDownloadBody =>
      'Pobiera w tle wszystkie wiadomości dostępne na serwerze, także odpowiedzi w wątkach, a potem uzgadnia je z serwerem. Dzięki temu da się je przeszukiwać bez sieci. Niczego nie oznacza jako przeczytane.';

  @override
  String get deviceHistoryStart => 'Pobierz';

  @override
  String get deviceHistoryPause => 'Wstrzymaj';

  @override
  String get deviceHistoryResume => 'Wznów';

  @override
  String get deviceHistoryCancel => 'Przestań pobierać';

  @override
  String deviceHistoryProgress(int done, int total, String messages) {
    return 'Pokoje: $done z $total, pobrane wiadomości: $messages.';
  }

  @override
  String get deviceHistoryPaused => 'Pobieranie wstrzymane.';

  @override
  String get deviceHistoryWaiting => 'Czeka na połączenie z serwerem.';

  @override
  String get deviceHistoryDone =>
      'Historia pobrana. Pobrane pokoje są uzgadniane z serwerem.';

  @override
  String get deviceHistoryEnableTitle =>
      'Zachowywać historię na tym urządzeniu?';

  @override
  String get deviceHistoryEnableBody =>
      'Treść wiadomości, także z pokoi szyfrowanych, będzie zapisana na tym urządzeniu w bazie bez własnego szyfrowania. Może ją odczytać każdy, kto ma dostęp do plików tego użytkownika w systemie.';

  @override
  String get deviceHistoryEnableConfirm => 'Włącz';

  @override
  String get deviceHistoryAuto => 'Pobieranie historii';

  @override
  String get deviceHistoryWorking => 'Trwa pobieranie.';

  @override
  String deviceHistoryUpToDate(String date) {
    return 'Historia aktualna, sprawdzona $date.';
  }

  @override
  String get deviceHistoryNoRooms =>
      'Konto nie ma teraz żadnych pokoi. Historia pokoi, do których dołączysz, będzie pobierana sama.';

  @override
  String get deviceHistoryAllExcluded =>
      'Wszystkie pokoje są wyłączone na liście niżej, więc historia nie jest pobierana. Historia pokoi, które tam włączysz albo do których dołączysz, będzie pobierana sama.';

  @override
  String get deviceHistoryRooms => 'Pokoje';

  @override
  String get deviceHistoryRoomsBody =>
      'Wyłączenie pokoju zatrzymuje pobieranie jego historii. Wiadomości już pobrane zostają na urządzeniu.';

  @override
  String get deviceHistoryRoomsSearch => 'Szukaj pokoju';

  @override
  String get deviceHistoryRoomsEmpty => 'Żaden pokój nie pasuje.';

  @override
  String get deviceHistoryRoomsNone => 'Konto nie ma teraz żadnych pokoi.';

  @override
  String get deviceHistoryRoomsMore => 'Pokaż więcej';

  @override
  String get deviceHistoryRoomDone => 'Pobrany';

  @override
  String get deviceHistoryRoomPending => 'Czeka na pobranie';

  @override
  String get deviceHistoryRoomExcluded =>
      'Wyłączony, pobrane wiadomości zostają';

  @override
  String get roomInfoKeepHistory =>
      'Zachowuj historię tego pokoju na urządzeniu';

  @override
  String get roomInfoKeepHistoryBody =>
      'Wyłączenie zatrzymuje pobieranie. Wiadomości już pobrane zostają na urządzeniu.';

  @override
  String get deviceHistoryStorage => 'Miejsce na urządzeniu';

  @override
  String deviceHistoryUsage(String messages, String archived, String size) {
    return 'Wiadomości: $messages, w tym zachowanych po terminie albo z opuszczonych pokoi: $archived. Dane konta zajmują $size.';
  }

  @override
  String get deviceHistoryClear => 'Usuń zachowane wiadomości';

  @override
  String get deviceHistoryClearTitle => 'Usunąć zachowane wiadomości?';

  @override
  String get deviceHistoryClearBody =>
      'Wiadomości, których serwer już nie ma, i historia opuszczonych pokoi znikną z tego urządzenia na zawsze. Nie da się ich odzyskać.';

  @override
  String get deviceHistoryClearConfirm => 'Usuń';

  @override
  String get deviceHistoryFiles => 'Pliki na tym urządzeniu';

  @override
  String get deviceHistoryFilesBody =>
      'Kopie plików z wiadomości otwierają się także wtedy, gdy serwer już ich nie ma. Aplikacja pobiera je w tle, powoli i nie w sieci komórkowej. Pliki z pokoi szyfrowanych zostają na dysku zaszyfrowane.';

  @override
  String get deviceHistoryFilesMode => 'Kopie plików';

  @override
  String get deviceHistoryFilesOff => 'Wyłączone';

  @override
  String get deviceHistoryFilesImages => 'Tylko obrazy';

  @override
  String get deviceHistoryFilesAll => 'Wszystkie pliki';

  @override
  String get deviceHistoryFilesNeedsKeep =>
      'Kopie powstają, gdy zachowywanie wiadomości jest włączone.';

  @override
  String get deviceHistoryFilesLimit => 'Miejsce na kopie';

  @override
  String get deviceHistoryFilesLimitBody =>
      'Po przekroczeniu znikają kopie z najstarszych wiadomości.';

  @override
  String get deviceHistoryFilesFileLimit => 'Największy plik';

  @override
  String get deviceHistoryFilesNoLimit => 'Bez limitu';

  @override
  String deviceHistoryFilesUsage(int count, String size) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count kopii pliku zajmuje $size.',
      many: '$count kopii plików zajmuje $size.',
      few: '$count kopie plików zajmują $size.',
      one: '$count kopia pliku zajmuje $size.',
      zero: 'Kopii plików jeszcze nie ma.',
    );
    return '$_temp0';
  }

  @override
  String get deviceHistoryFilesCopying => 'Trwa kopiowanie plików.';

  @override
  String get deviceHistoryFilesMetered =>
      'Czeka na sieć bez limitu danych, np. Wi-Fi.';

  @override
  String get deviceHistoryFilesClear => 'Usuń kopie plików';

  @override
  String get deviceHistoryFilesClearTitle => 'Usunąć kopie plików?';

  @override
  String get deviceHistoryFilesClearBody =>
      'Kopie znikną z tego urządzenia, a kopiowanie zostanie wyłączone. Plików, których serwer już nie ma, nie da się potem otworzyć.';

  @override
  String get deviceHistoryFilesWeb =>
      'W przeglądarce aplikacja nie trzyma kopii plików: nie ma trwałego miejsca na pliki. Obrazy, które już się wyświetliły, mogą jeszcze zostać w pamięci przeglądarki, dopóki jej nie wyczyści.';

  @override
  String get deviceHistoryTransfer => 'Przeniesienie na inne urządzenie';

  @override
  String get deviceHistoryTransferBody =>
      'Zapisz historię z tego urządzenia w jednym pliku i przywróć ją na innym urządzeniu po zalogowaniu na to samo konto na tym samym serwerze. Plik jest zawsze zaszyfrowany hasłem, które ustawisz. Nie zawiera haseł konta, tokenów ani kluczy szyfrowania. Przywrócenie nie zmienia nowszych danych i nie przywraca wiadomości usuniętych ręcznie.';

  @override
  String get deviceHistoryTransferExport => 'Zapisz do pliku';

  @override
  String get deviceHistoryTransferRestore => 'Przywróć z pliku';

  @override
  String get deviceHistoryTransferExportTitle => 'Zapis historii do pliku';

  @override
  String get deviceHistoryTransferExportBody =>
      'Hasło chroni plik. Bez niego nie da się go odczytać, a aplikacja go nie zapamięta.';

  @override
  String get deviceHistoryTransferPassword => 'Hasło do pliku';

  @override
  String get deviceHistoryTransferRepeat => 'Powtórz hasło';

  @override
  String get deviceHistoryTransferTooShort =>
      'Hasło musi mieć co najmniej 8 znaków.';

  @override
  String get deviceHistoryTransferMismatch => 'Hasła się różnią.';

  @override
  String get deviceHistoryTransferFiles =>
      'Dołącz kopie plików (z pokoi szyfrowanych otworzą się tylko z kluczem pokoju)';

  @override
  String get deviceHistoryTransferSave => 'Zapisz';

  @override
  String get deviceHistoryTransferRestoreTitle => 'Przywracanie historii';

  @override
  String deviceHistoryTransferRestoreBody(String name) {
    return 'Plik: $name. Wpisz hasło ustawione przy zapisie. Aplikacja najpierw sprawdzi cały plik, a dopiero potem dopisze historię.';
  }

  @override
  String get deviceHistoryTransferRestoreConfirm => 'Przywróć';

  @override
  String deviceHistoryTransferExporting(String count) {
    return 'Zapisywanie: wiadomości $count…';
  }

  @override
  String deviceHistoryTransferChecking(int percent) {
    return 'Sprawdzanie pliku: $percent%.';
  }

  @override
  String deviceHistoryTransferRestoring(int percent) {
    return 'Przywracanie: $percent%.';
  }

  @override
  String deviceHistoryTransferExported(String count) {
    return 'Zapisano plik. Wiadomości w pliku: $count.';
  }

  @override
  String deviceHistoryTransferRestored(String messages, String files) {
    return 'Przywrócono. Nowe wiadomości: $messages, kopie plików: $files.';
  }

  @override
  String deviceHistoryTransferExportedLocked(String count, String locked) {
    return 'Zapisano plik. Wiadomości w pliku: $count. Pominięte kopie plików z opuszczonych pokoi szyfrowanych: $locked. Bez klucza pokoju inne urządzenie by ich nie otworzyło.';
  }

  @override
  String deviceHistoryTransferRestoredSkipped(
    String messages,
    String files,
    String skipped,
  ) {
    return 'Przywrócono. Nowe wiadomości: $messages, kopie plików: $files. Pominięte kopie plików, które nie mieszczą się w limitach miejsca: $skipped.';
  }

  @override
  String deviceHistoryTransferRestoredLocked(String locked) {
    return 'Pominięte kopie plików z opuszczonych pokoi szyfrowanych: $locked. Bez klucza pokoju nie dałoby się ich otworzyć.';
  }

  @override
  String get deviceHistoryTransferLargeTitle => 'Duże pliki w archiwum';

  @override
  String deviceHistoryTransferLargeBody(
    String limit,
    String count,
    String size,
  ) {
    return 'Kopie plików większe niż limit jednego pliku na tym urządzeniu ($limit): $count, razem $size. Przywrócić je mimo limitu? Limit miejsca na wszystkie kopie nadal obowiązuje.';
  }

  @override
  String get deviceHistoryTransferLargeRestore => 'Przywróć mimo limitu';

  @override
  String get deviceHistoryTransferLargeSkip => 'Pomiń duże pliki';

  @override
  String get deviceHistoryTransferNotArchive =>
      'To nie jest plik z historią. Nic nie zmieniono.';

  @override
  String get deviceHistoryTransferUnsupported =>
      'Plik pochodzi z nowszej wersji aplikacji. Zaktualizuj aplikację. Nic nie zmieniono.';

  @override
  String get deviceHistoryTransferWrongPassword =>
      'Złe hasło. Nic nie zmieniono.';

  @override
  String get deviceHistoryTransferCorrupted =>
      'Plik jest uszkodzony albo niepełny. Nic nie zmieniono.';

  @override
  String get deviceHistoryTransferOtherAccount =>
      'To historia innego konta albo serwera. Nic nie zmieniono.';

  @override
  String get deviceHistoryTransferExportFailed =>
      'Nie udało się zapisać pliku.';

  @override
  String get deviceHistoryTransferRestoreFailed =>
      'Przywracanie przerwane. Przywróć ten sam plik jeszcze raz: to, co już jest na urządzeniu, zostanie pominięte.';

  @override
  String get deviceHistoryWeb =>
      'Przeglądarka może sama usunąć te dane, np. przy czyszczeniu danych witryn albo braku miejsca. Trwałą kopię lepiej trzymać w aplikacji na komputer albo telefon.';

  @override
  String get deviceHistoryFailed => 'Nie udało się wykonać zmiany.';

  @override
  String get deviceHistoryLeft => 'Opuszczone pokoje';

  @override
  String get deviceHistoryLeftBody =>
      'Historia pokoju zostaje na tym urządzeniu także po wyjściu z niego, dopóki jej nie usuniesz. Nie jest już uzgadniana z serwerem, a po powrocie do pokoju łączy się z jego historią.';

  @override
  String deviceHistoryLeftRoom(String date, String count) {
    return 'Opuszczono $date. Wiadomości: $count.';
  }

  @override
  String deviceHistoryLeftRoomFromFile(String date, String count) {
    return 'Przywrócono z pliku, stan z $date. Nie należysz teraz do tego pokoju. Wiadomości: $count.';
  }

  @override
  String leftRoomSuffix(String name) {
    return '$name (opuszczony)';
  }

  @override
  String leftRoomBanner(String date) {
    return 'Kopia historii na tym urządzeniu. Pokój opuszczono $date.';
  }

  @override
  String leftRoomBannerFromFile(String date) {
    return 'Kopia historii przywrócona z pliku, stan z $date. Nie należysz teraz do tego pokoju.';
  }

  @override
  String get leftRoomOpen => 'Otwórz';

  @override
  String get leftRoomDelete => 'Usuń historię';

  @override
  String get leftRoomDeleteTitle => 'Usunąć historię pokoju?';

  @override
  String leftRoomDeleteBody(String name) {
    return 'Wiadomości, wątki i kopie plików pokoju „$name” znikną z tego urządzenia na zawsze. Nie da się ich odzyskać.';
  }

  @override
  String get leftRoomDeleteConfirm => 'Usuń';

  @override
  String get leftRoomForget => 'Usuń też historię z tego urządzenia';

  @override
  String get leftRoomKept =>
      'Historia tego pokoju zostanie na tym urządzeniu, w „Historia na tym urządzeniu”.';

  @override
  String get themeCustomNew => 'Nowy motyw';

  @override
  String get themeCustomImport => 'Importuj motyw…';

  @override
  String get themeCustomEdit => 'Edytuj motyw';

  @override
  String themeCustomCopyName(String name) {
    return '$name (kopia)';
  }

  @override
  String get themeEditorTitle => 'Edytor motywu';

  @override
  String get themeEditorBack => 'Wróć do ustawień';

  @override
  String get themeEditorName => 'Nazwa motywu';

  @override
  String themeEditorNameInvalid(int max) {
    return 'Nazwa musi mieć od 1 do $max znaków.';
  }

  @override
  String themeEditorBase(String name) {
    return 'Na podstawie motywu: $name. Kolory bez zmian biorą wartość z niego.';
  }

  @override
  String get themeEditorUndo => 'Cofnij';

  @override
  String get themeEditorRedo => 'Ponów';

  @override
  String themeEditorReset(String token) {
    return 'Przywróć wartość $token';
  }

  @override
  String get themeEditorExport => 'Eksportuj…';

  @override
  String get themeEditorExported => 'Zapisano plik motywu.';

  @override
  String get themeEditorExportFailed => 'Nie udało się zapisać pliku.';

  @override
  String get themeEditorDelete => 'Usuń motyw';

  @override
  String themeEditorDeleteTitle(String name) {
    return 'Usunąć motyw „$name”?';
  }

  @override
  String get themeEditorDeleteBody =>
      'Motyw zniknie z tego urządzenia dla wszystkich kont. Wyeksportowany wcześniej plik zostaje.';

  @override
  String get themeEditorDeleteConfirm => 'Usuń';

  @override
  String get themeEditorPreview => 'Podgląd';

  @override
  String get themeEditorContrastTitle => 'Za mały kontrast po zmianach';

  @override
  String themeEditorContrastPair(String pair, String ratio, String required) {
    return '$pair: $ratio:1, wymagane $required:1';
  }

  @override
  String themeEditorColor(String token, String value) {
    return '$token: $value';
  }

  @override
  String get themeEditorChanged => 'zmieniony';

  @override
  String themeEditorPickTitle(String token) {
    return 'Kolor: $token';
  }

  @override
  String get themeEditorHue => 'Odcień';

  @override
  String get themeEditorSaturation => 'Nasycenie';

  @override
  String get themeEditorBrightness => 'Jasność';

  @override
  String get themeEditorOpacity => 'Krycie';

  @override
  String get themeEditorHex => 'Kod koloru';

  @override
  String get themeEditorHexHint => '#RRGGBB albo #RRGGBBAA';

  @override
  String get themeEditorHexInvalid =>
      'Wpisz kolor jako #RRGGBB albo #RRGGBBAA.';

  @override
  String get themeEditorApply => 'Zastosuj';

  @override
  String get themeGroupSurface => 'Tła';

  @override
  String get themeGroupStroke => 'Ramki';

  @override
  String get themeGroupFont => 'Tekst';

  @override
  String get themeGroupStatus => 'Komunikaty i statusy';

  @override
  String get themeGroupBadge => 'Plakietki';

  @override
  String get themeGroupPresence => 'Obecność';

  @override
  String get themeGroupShadow => 'Cienie i fokus';

  @override
  String get themeGroupButton => 'Przyciski';

  @override
  String get themeGroupNav => 'Nawigacja';

  @override
  String get themeGroupCode => 'Blok kodu';

  @override
  String get themeImportFailedTitle => 'Nie udało się zaimportować motywu';

  @override
  String themeImportTooLarge(int max) {
    return 'Plik jest za duży: motyw ma najwyżej $max KB.';
  }

  @override
  String get themeImportNotJson => 'To nie jest plik JSON.';

  @override
  String get themeImportNotTheme => 'To nie jest plik motywu flutchat.';

  @override
  String get themeImportNewer =>
      'Plik pochodzi z nowszej wersji aplikacji. Zaktualizuj aplikację, żeby go otworzyć.';

  @override
  String themeImportBadName(int max) {
    return 'Motyw nie ma poprawnej nazwy (od 1 do $max znaków).';
  }

  @override
  String themeImportBadBase(String base) {
    return 'Nieznany motyw bazowy „$base”.';
  }

  @override
  String themeImportUnknownToken(String token) {
    return 'Nieznany kolor „$token”. Plik jest uszkodzony albo pochodzi z innej aplikacji.';
  }

  @override
  String themeImportBadColor(String token) {
    return 'Zły zapis koloru „$token”: użyj #RRGGBB albo #RRGGBBAA.';
  }

  @override
  String get themeImportReadFailed => 'Nie udało się odczytać pliku.';

  @override
  String themeImported(String name) {
    return 'Zaimportowano motyw „$name”.';
  }

  @override
  String get themePreviewRoom => 'projekt';

  @override
  String get themePreviewFirst => 'Cześć! Sprawdzasz nowy motyw?';

  @override
  String get themePreviewSecond =>
      'Tak, kod i odnośniki też mają swoje kolory:';

  @override
  String get themePreviewLink => 'dokumentacja';

  @override
  String get themePreviewSend => 'Wyślij';

  @override
  String get themePreviewMention => 'wzmianka';

  @override
  String get appLockTitle => 'Aplikacja zablokowana';

  @override
  String get appLockEnterPin => 'Wpisz kod PIN, żeby odblokować.';

  @override
  String get appLockPin => 'Kod PIN';

  @override
  String get appLockUnlock => 'Odblokuj';

  @override
  String appLockPinLength(int length) {
    return 'Kod PIN ma $length cyfr.';
  }

  @override
  String get appLockPinMismatch => 'Kody się różnią.';

  @override
  String get appLockCurrentPin => 'Obecny kod PIN';

  @override
  String appLockNewPin(int length) {
    return 'Nowy kod PIN ($length cyfr)';
  }

  @override
  String get appLockRepeatPin => 'Powtórz kod PIN';

  @override
  String appLockPinHint(int length) {
    return 'Kod ma $length cyfr. Zapamiętaj go: nie da się go odzyskać, a bez niego trzeba będzie wylogować wszystkie konta.';
  }

  @override
  String get appLockSetPin => 'Ustaw kod';

  @override
  String get appLockSaveFailed =>
      'Nie udało się zapisać kodu w magazynie haseł.';

  @override
  String get appLockBadPin => 'Zły kod PIN.';

  @override
  String appLockWrongPin(int left) {
    String _temp0 = intl.Intl.pluralLogic(
      left,
      locale: localeName,
      other: 'Zły kod PIN. Jeszcze $left prób bez przerwy.',
      few: 'Zły kod PIN. Jeszcze $left próby bez przerwy.',
      one: 'Zły kod PIN. Jeszcze jedna próba bez przerwy.',
    );
    return '$_temp0';
  }

  @override
  String appLockWaitSeconds(int seconds) {
    String _temp0 = intl.Intl.pluralLogic(
      seconds,
      locale: localeName,
      other: 'Za dużo błędnych prób. Kolejna za $seconds sekund.',
      few: 'Za dużo błędnych prób. Kolejna za $seconds sekundy.',
      one: 'Za dużo błędnych prób. Kolejna za sekundę.',
    );
    return '$_temp0';
  }

  @override
  String appLockWaitMinutes(int minutes) {
    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other: 'Za dużo błędnych prób. Kolejna za $minutes minut.',
      few: 'Za dużo błędnych prób. Kolejna za $minutes minuty.',
      one: 'Za dużo błędnych prób. Kolejna za minutę.',
    );
    return '$_temp0';
  }

  @override
  String get appLockCorrupted =>
      'Zapis blokady na tym urządzeniu jest uszkodzony, więc kodu nie da się sprawdzić.';

  @override
  String get appLockUnreadable =>
      'Nie udało się odczytać kodu z systemowego magazynu haseł. Treść zostaje zakryta. Odblokuj magazyn haseł (pęk kluczy) i spróbuj ponownie.';

  @override
  String get appLockStillUnreadable =>
      'Dalej nie da się odczytać magazynu haseł.';

  @override
  String get appLockCounterUnsaved =>
      'Nie udało się zapisać licznika złych prób, więc kolejna próba dopiero po przerwie.';

  @override
  String get appLockForgot => 'Nie pamiętam kodu PIN';

  @override
  String get appLockForgotTitle => 'Nie pamiętasz kodu PIN?';

  @override
  String appLockForgotBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'Kodu nie da się odzyskać. Możesz wylogować wszystkie $count kont z tego urządzenia, a po ponownym zalogowaniu ustawić nowy kod.',
      few:
          'Kodu nie da się odzyskać. Możesz wylogować wszystkie $count konta z tego urządzenia, a po ponownym zalogowaniu ustawić nowy kod.',
      one: 'Kodu nie da się odzyskać. Możesz wylogować konto z tego urządzenia, a po ponownym zalogowaniu ustawić nowy kod.',
      zero: 'Kodu nie da się odzyskać. Możesz usunąć kod i dane aplikacji z tego urządzenia.',
    );
    return '$_temp0';
  }

  @override
  String get appLockForgotHistory =>
      'Z urządzenia zniknie lokalna historia wiadomości, także wiadomości, których serwer już nie ma (zachowane archiwum), oraz kopie plików. Tego nie da się cofnąć.';

  @override
  String get appLockForgotE2ee =>
      'Hasło szyfrowania end-to-end jednego z kont nie zostało zapisane. Bez niego po ponownym zalogowaniu nie odczytasz zaszyfrowanych wiadomości.';

  @override
  String get appLockForgotServer => 'Wiadomości na serwerze zostają.';

  @override
  String appLockForgotConfirm(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Wyloguj wszystkie konta',
      one: 'Wyloguj konto',
      zero: 'Usuń kod',
    );
    return '$_temp0';
  }

  @override
  String get appLockLoggingOut => 'Wylogowywanie…';

  @override
  String get appLockForgotFailedTitle => 'Nie udało się usunąć sesji';

  @override
  String get appLockForgotFailed =>
      'Konta są wylogowane, ale zapisanej sesji nie udało się usunąć z systemowego magazynu haseł. Kod PIN zostaje, żeby po ponownym uruchomieniu konto nie wróciło bez kodu. Odblokuj magazyn haseł (pęk kluczy) i spróbuj ponownie.';

  @override
  String get appLockRequiredTitle => 'Serwer wymaga blokady aplikacji';

  @override
  String get appLockRequiredBody =>
      'Administrator serwera wymaga, żeby aplikacja była chroniona kodem PIN. Ustaw kod, żeby kontynuować.';

  @override
  String get appLockSection => 'Blokada aplikacji';

  @override
  String get appLockToggle => 'Blokada kodem PIN';

  @override
  String get appLockProtects =>
      'Kod PIN chroni przed osobą, która weźmie to urządzenie, gdy jest odblokowane: zakrywa aplikację po starcie i po wybranym czasie, ukrywa treść powiadomień i podgląd w przełączniku aplikacji. Sam kod nie szyfruje danych: kto ma dostęp do plików albo kopii zapasowej, odczyta bez niego pobrane pliki, a historię wiadomości wtedy, gdy baza nie jest zaszyfrowana (niżej).';

  @override
  String get appLockUnavailable =>
      'Blokada wymaga systemowego magazynu haseł (w przeglądarce: połączenia https), który jest tu niedostępny.';

  @override
  String get appLockForcedNote =>
      'Wymagana przez serwer, nie można jej wyłączyć.';

  @override
  String get appLockEnableTitle => 'Ustaw kod PIN';

  @override
  String get appLockChangePin => 'Zmień kod PIN';

  @override
  String get appLockLockNow => 'Zablokuj teraz';

  @override
  String appLockShortcutHint(String shortcut) {
    return 'Skrót blokady: $shortcut';
  }

  @override
  String get appLockDisableTitle => 'Wyłączyć blokadę?';

  @override
  String get appLockDisable => 'Wyłącz';

  @override
  String get appLockTimeout => 'Blokuj';

  @override
  String get appLockTimeoutNow => 'Od razu po wyjściu z aplikacji';

  @override
  String appLockTimeoutMinutes(int minutes) {
    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other: 'Po $minutes minutach w tle lub bez użycia',
      one: 'Po minucie w tle lub bez użycia',
    );
    return '$_temp0';
  }

  @override
  String appLockTimeoutHours(int hours) {
    String _temp0 = intl.Intl.pluralLogic(
      hours,
      locale: localeName,
      other: 'Po $hours godzinach w tle lub bez użycia',
      one: 'Po godzinie w tle lub bez użycia',
    );
    return '$_temp0';
  }

  @override
  String appLockTimeoutSeconds(int seconds) {
    return 'Po $seconds s w tle lub bez użycia';
  }

  @override
  String appLockTimeoutByServer(String label) {
    return '$label (wymóg serwera)';
  }

  @override
  String get appLockBiometricToggle =>
      'Odblokowanie odciskiem palca lub twarzą';

  @override
  String get appLockBiometricHint =>
      'Kod PIN zawsze zostaje drugą drogą. Aplikację odblokuje każdy odcisk palca i każda twarz zapisane w systemie, także dodane później.';

  @override
  String get appLockBiometricUnavailable =>
      'Odblokowanie odciskiem palca lub twarzą wymaga czytnika i odcisku albo twarzy zapisanych w ustawieniach systemu.';

  @override
  String get appLockBiometricEnableTitle =>
      'Odblokowanie odciskiem palca lub twarzą';

  @override
  String get appLockBiometricEnableBody =>
      'Wpisz kod PIN, a potem potwierdź odciskiem palca lub twarzą.';

  @override
  String get appLockBiometricEnable => 'Włącz';

  @override
  String get appLockBiometricReason => 'Odblokuj aplikację';

  @override
  String get appLockBiometricUnlock => 'Odblokuj odciskiem palca lub twarzą';

  @override
  String get appLockBiometricLockedOut =>
      'Za dużo prób odciskiem palca lub twarzą. Wpisz kod PIN.';

  @override
  String get appLockBiometricFailed =>
      'Nie udało się sprawdzić odcisku palca ani twarzy. Wpisz kod PIN.';

  @override
  String get appLockBiometricNotConfirmed =>
      'Odblokowania odciskiem palca lub twarzą nie włączono, bo nie zostało potwierdzone.';

  @override
  String get aboutTitle => 'O programie';

  @override
  String get aboutVersion => 'Wersja';

  @override
  String get aboutServer => 'Serwer';

  @override
  String get aboutServerNone => 'Brak';

  @override
  String aboutServerVersion(String url, String version) {
    return '$url, Rocket.Chat $version';
  }

  @override
  String get aboutUnofficial =>
      'Nieoficjalny klient Rocket.Chat. Projekt nie jest związany z Rocket.Chat Technologies Corp.; nazwa Rocket.Chat służy tylko do wskazania serwera, z którym program współpracuje.';

  @override
  String get aboutPackages => 'Licencje pakietów';

  @override
  String get aboutResources => 'Zasoby dołączone do programu';

  @override
  String get aboutResourcesHint =>
      'Fonty, ikony, dane i kod z licencjami, których nie ma na liście pakietów.';

  @override
  String get aboutTrademarks =>
      'DWG jest znakiem towarowym Autodesk, Inc. Program czyta pliki .dwg niezależną biblioteką cad_drawing_reader i nie jest związany z Autodesk.';

  @override
  String get aboutShowLicense => 'Licencja';

  @override
  String aboutShowLicenseOf(String name) {
    return 'Licencja: $name';
  }

  @override
  String get shareTitle => 'Udostępnij';

  @override
  String get shareAccount => 'Konto';

  @override
  String get shareMessage => 'Wiadomość';

  @override
  String get shareMessageHint => 'Treść wiadomości';

  @override
  String get shareMessageOptionalHint =>
      'Wiadomość przed plikami (opcjonalnie)';

  @override
  String get shareNext => 'Dalej';

  @override
  String get shareSent => 'Udostępniono.';

  @override
  String shareFailed(String names) {
    return 'Nie udało się udostępnić do: $names.';
  }

  @override
  String shareFiles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count pliku',
      many: '$count plików',
      few: '$count pliki',
      one: '1 plik',
      zero: 'Brak plików',
    );
    return '$_temp0';
  }

  @override
  String get shareUnnamedFile => 'plik bez nazwy';

  @override
  String shareSkippedForbidden(String name) {
    return '$name: pominięty, bo aplikacja, która go podała, nie udostępniła go bezpiecznie.';
  }

  @override
  String shareSkippedTooLarge(String name, String size) {
    return '$name: za duży, żeby go przygotować do wysłania ($size).';
  }

  @override
  String shareSkippedUnreadable(String name) {
    return '$name: nie udało się odczytać pliku.';
  }

  @override
  String shareSkippedTooMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Pominięto $count pliku ponad limit 100 plików naraz.',
      many: 'Pominięto $count plików ponad limit 100 plików naraz.',
      few: 'Pominięto $count pliki ponad limit 100 plików naraz.',
      one: 'Pominięto 1 plik ponad limit 100 plików naraz.',
    );
    return '$_temp0';
  }

  @override
  String get shareFilesMissing =>
      'Udostępnionych plików nie ma już na urządzeniu. Udostępnij je jeszcze raz.';

  @override
  String get shareNeedsAccount =>
      'Zaloguj się, żeby wysłać to, co udostępniono z innej aplikacji.';

  @override
  String get dbEncSection => 'Szyfrowanie bazy na urządzeniu';

  @override
  String get dbEncToggle => 'Szyfruj bazę wiadomości';

  @override
  String get dbEncCovers =>
      'Obejmuje wiadomości, szkice, kolejkę wysyłki i indeks szukania wszystkich kont na tym urządzeniu (klucz leży w systemowym magazynie haseł); pobrane pliki, ich kopie i pamięć podręczna obrazów nie są szyfrowane.';

  @override
  String get dbEncNoSecretStore =>
      'Niedostępne: klucz musiałby leżeć w systemowym magazynie haseł (np. GNOME Keyring albo KWallet), a tu go nie ma.';

  @override
  String get dbEncNoCipher =>
      'Niedostępne: nie udało się wczytać biblioteki szyfrującej bazę.';

  @override
  String dbEncEncrypting(String account, int percent) {
    return 'Szyfrowanie bazy konta $account: $percent%';
  }

  @override
  String dbEncDecrypting(String account, int percent) {
    return 'Odszyfrowywanie bazy konta $account: $percent%';
  }

  @override
  String get dbEncWorking =>
      'W tym czasie to konto czeka z odczytem i zapisem, nic nie ginie; przerwana zmiana dokończy się po ponownym uruchomieniu.';

  @override
  String dbEncNotEncrypted(String account, String reason) {
    return 'Baza konta $account nie jest zaszyfrowana: $reason.';
  }

  @override
  String dbEncNotDecrypted(String account, String reason) {
    return 'Baza konta $account jest nadal zaszyfrowana: $reason.';
  }

  @override
  String get dbEncReasonNoSpace => 'za mało miejsca na dysku na kopię bazy';

  @override
  String get dbEncReasonKeyStore =>
      'systemowy magazyn haseł nie zapisał klucza';

  @override
  String get dbEncReasonVerification =>
      'kopia bazy nie przeszła sprawdzenia, więc została stara baza';

  @override
  String get dbEncReasonBusy =>
      'baza jest zajęta, może przez drugą kopię aplikacji';

  @override
  String get dbEncReasonOther => 'nieoczekiwany błąd zapisu';

  @override
  String get dbEncRetry => 'Spróbuj ponownie';

  @override
  String get dbEncDisableTitle => 'Wyłączyć szyfrowanie bazy?';

  @override
  String get dbEncDisableBody =>
      'Bazy wszystkich kont zostaną zapisane na tym urządzeniu bez szyfrowania, a ich klucze usunięte z magazynu haseł.';

  @override
  String get dbEncDisable => 'Wyłącz';

  @override
  String dbEncProblems(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Baz $count konta nie da się teraz otworzyć.',
      many: 'Baz $count kont nie da się teraz otworzyć.',
      few: 'Baz $count kont nie da się teraz otworzyć.',
      one: 'Bazy jednego konta nie da się teraz otworzyć.',
    );
    return '$_temp0';
  }

  @override
  String get dbEncShowProblems => 'Pokaż';

  @override
  String get dbKeyUnavailableTitle => 'Baza konta jest teraz niedostępna';

  @override
  String dbKeyUnavailableBody(String account) {
    return 'Lokalna historia konta $account jest zaszyfrowana, a systemowy magazyn haseł, w którym leży klucz, jest teraz niedostępny (np. zablokowany pęk kluczy). Nic nie zostało usunięte. Odblokuj magazyn haseł i spróbuj ponownie.';
  }

  @override
  String get dbKeyLostTitle => 'Nie da się odczytać lokalnej historii';

  @override
  String dbKeyLostBody(String account) {
    return 'Klucza do zaszyfrowanej historii konta $account nie ma w systemowym magazynie haseł albo nie pasuje (np. po wyczyszczeniu magazynu albo odtworzeniu kopii zapasowej). Lokalnej historii tego konta nie da się odczytać. Wiadomości na serwerze zostały.';
  }

  @override
  String get dbKeyRetry => 'Spróbuj ponownie';

  @override
  String get dbKeyStillFailing => 'Dalej nie da się otworzyć bazy tego konta.';

  @override
  String get dbKeyLater => 'Nie teraz';

  @override
  String get dbKeyStartOver => 'Zacznij od nowa';

  @override
  String dbKeyStartOverConfirm(String account) {
    return 'Z tego urządzenia zniknie nieczytelna lokalna historia konta $account, a z nią wiadomości zachowane w archiwum, których serwer już nie ma, niewysłane wiadomości i szkice. Konto pobierze historię z serwera od nowa. Tego nie da się cofnąć.';
  }

  @override
  String get dbKeyStartOverAction => 'Usuń i zacznij od nowa';

  @override
  String get dbKeyCancel => 'Anuluj';

  @override
  String get previewPdfOpening => 'Otwieranie dokumentu…';

  @override
  String get previewPdfFailed =>
      'Tego dokumentu PDF nie da się otworzyć: może być uszkodzony. Zapisz go albo otwórz w innej aplikacji.';

  @override
  String get previewPdfPasswordTitle => 'Dokument jest chroniony hasłem.';

  @override
  String get previewPdfPassword => 'Hasło do dokumentu';

  @override
  String get previewPdfPasswordWrong =>
      'Nieprawidłowe hasło. Spróbuj jeszcze raz.';

  @override
  String get previewPdfPasswordOpen => 'Otwórz';

  @override
  String get previewPdfLocked => 'Dokument zostaje zamknięty bez hasła.';

  @override
  String get previewPdfEnterPassword => 'Wpisz hasło';

  @override
  String get previewPdfZoomIn => 'Powiększ';

  @override
  String get previewPdfZoomOut => 'Pomniejsz';

  @override
  String get previewPdfFitWidth => 'Dopasuj do szerokości';

  @override
  String previewPdfZoom(int percent) {
    return '$percent%';
  }

  @override
  String previewPdfZoomLabel(int percent) {
    return 'Powiększenie $percent%';
  }

  @override
  String get previewPdfPage => 'Numer strony';

  @override
  String previewPdfPageOf(int count) {
    return 'z $count';
  }

  @override
  String previewPdfPageStatus(int page, int count) {
    return 'Strona $page z $count';
  }

  @override
  String get previewPdfOutline => 'Spis treści';

  @override
  String get previewPdfSearching => 'Szukanie…';

  @override
  String get previewPdfLinkTitle => 'Otworzyć link z dokumentu?';

  @override
  String previewPdfLinkBody(String url) {
    return 'Link prowadzi do: $url';
  }

  @override
  String get previewPdfLinkOpen => 'Otwórz';

  @override
  String get tableView => 'Tabela';

  @override
  String get tablePreparing => 'Przygotowywanie tabeli…';

  @override
  String get tableSeparator => 'Separator';

  @override
  String tableSeparatorValue(String name) {
    return 'Separator: $name';
  }

  @override
  String get tableSeparatorComma => 'przecinek';

  @override
  String get tableSeparatorSemicolon => 'średnik';

  @override
  String get tableSeparatorTab => 'tabulator';

  @override
  String get tableSeparatorPipe => 'kreska pionowa';

  @override
  String tableSize(int rows, int columns) {
    return 'Wiersze: $rows, kolumny: $columns';
  }

  @override
  String get tableSheets => 'Arkusze';

  @override
  String tableSheetHidden(String name) {
    return '$name (ukryty)';
  }

  @override
  String tableGrid(String name) {
    return 'Arkusz $name';
  }

  @override
  String tableCell(String address, String text) {
    return '$address: $text';
  }

  @override
  String tableCellEmpty(String address) {
    return '$address: pusta';
  }

  @override
  String tableRange(String range, String cell) {
    return 'Zaznaczono $range. $cell';
  }

  @override
  String get tableCopy => 'Kopiuj zaznaczone komórki';

  @override
  String get tableCopied => 'Skopiowano zaznaczone komórki.';

  @override
  String get tableCopyTooLarge =>
      'Zaznaczenie jest za duże, żeby je skopiować.';

  @override
  String tableOpenLink(String url) {
    return 'Otwórz link $url';
  }

  @override
  String tableTruncated(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Arkusz jest za duży: widać tylko pierwsze $count wiersza.',
      many: 'Arkusz jest za duży: widać tylko pierwsze $count wierszy.',
      few: 'Arkusz jest za duży: widać tylko pierwsze $count wiersze.',
      one: 'Arkusz jest za duży: widać tylko pierwszy wiersz.',
    );
    return '$_temp0';
  }

  @override
  String get tableLegacyFormat =>
      'To stary format Excela (xls), którego podgląd nie pokazuje. Zapisz plik albo otwórz go w innej aplikacji.';

  @override
  String get tableEncrypted =>
      'Plik jest zabezpieczony hasłem, więc podgląd go nie pokaże. Zapisz go albo otwórz w innej aplikacji.';

  @override
  String get tableCorrupted =>
      'Tego arkusza nie da się odczytać: plik może być uszkodzony. Zapisz go albo otwórz w innej aplikacji.';

  @override
  String get tableTooLarge =>
      'Arkusz po rozpakowaniu jest za duży na podgląd. Zapisz go albo otwórz w innej aplikacji.';

  @override
  String get tableEmpty => 'Arkusz jest pusty.';

  @override
  String get documentPreparing => 'Przygotowywanie dokumentu…';

  @override
  String get documentLayoutNote =>
      'Podgląd pokazuje samą treść, bez układu stron. Wierny wygląd zobaczysz po „Otwórz w innej aplikacji”.';

  @override
  String get documentLayoutNoteWeb =>
      'Podgląd pokazuje samą treść, bez układu stron. Wierny wygląd zobaczysz po zapisaniu pliku i otwarciu go w innej aplikacji.';

  @override
  String get documentCorrupted =>
      'Tego dokumentu nie da się odczytać: plik może być uszkodzony albo mieć inny format. Zapisz go albo otwórz w innej aplikacji.';

  @override
  String get documentEncrypted =>
      'Dokument jest zabezpieczony hasłem, więc podgląd go nie pokaże. Zapisz go albo otwórz w innej aplikacji.';

  @override
  String get documentLegacyFormat =>
      'To stary format Worda (doc), którego podgląd nie pokazuje. Zapisz plik albo otwórz go w innej aplikacji.';

  @override
  String get documentDrm =>
      'Ta książka jest zabezpieczona przed kopiowaniem (DRM), więc podgląd jej nie pokaże. Otwórz ją w czytniku, który ma do niej dostęp.';

  @override
  String get documentTooLarge =>
      'Dokument po rozpakowaniu jest za duży na podgląd. Zapisz go albo otwórz w innej aplikacji.';

  @override
  String get documentEmpty => 'Dokument nie ma treści do pokazania.';

  @override
  String get documentNoticeTrackedDeletions =>
      'Dokument ma śledzone zmiany: wstawiony tekst jest pokazany, usunięty pominięty.';

  @override
  String get documentNoticeUnsupportedImages =>
      'Niektórych obrazów (np. WMF, EMF) podgląd nie pokazuje.';

  @override
  String get documentNoticeExternalImages =>
      'Obrazy z internetu nie są pobierane: widać tylko ich adresy.';

  @override
  String get documentNoticeTruncated =>
      'Dokument jest za duży: widać tylko jego początek.';

  @override
  String get documentNoticeEquations => 'Wzory są pokazane jako zwykły tekst.';

  @override
  String get documentNoticeMacros =>
      'Dokument zawiera makra. Podgląd ich nie uruchamia.';

  @override
  String get documentNoticeImagesOmitted =>
      'Dokument ma za dużo obrazów: część pominięto.';

  @override
  String get documentOutline => 'Spis treści';

  @override
  String get documentZoomIn => 'Powiększ tekst';

  @override
  String get documentZoomOut => 'Pomniejsz tekst';

  @override
  String documentZoom(int percent) {
    return '$percent%';
  }

  @override
  String documentZoomLabel(int percent) {
    return 'Rozmiar tekstu $percent%';
  }

  @override
  String get documentCopied => 'Skopiowano cały tekst.';

  @override
  String get documentCopyTooLarge =>
      'Tekst jest za długi, żeby skopiować go w całości.';

  @override
  String get documentContent => 'Treść dokumentu';

  @override
  String get documentNotes => 'Przypisy';

  @override
  String documentTable(int rows, int columns) {
    return 'Tabela: wiersze $rows, kolumny $columns';
  }

  @override
  String get documentImage => 'Obraz';

  @override
  String documentImageExternal(String url) {
    return 'Obraz z adresu $url (nie jest pobierany)';
  }

  @override
  String documentImageUnsupported(String format) {
    return 'Obraz w formacie $format, którego podgląd nie pokazuje';
  }

  @override
  String get documentImageTooLarge => 'Obraz jest za duży na podgląd';

  @override
  String get documentImageMissing => 'Brak obrazu w pliku';

  @override
  String get presentationPreparing => 'Przygotowywanie prezentacji…';

  @override
  String get presentationLayoutNote =>
      'Podgląd pokazuje treść slajdów po kolei, bez układu, animacji i przejść. Wierny wygląd zobaczysz po „Otwórz w innej aplikacji”.';

  @override
  String get presentationLayoutNoteWeb =>
      'Podgląd pokazuje treść slajdów po kolei, bez układu, animacji i przejść. Wierny wygląd zobaczysz po zapisaniu pliku i otwarciu go w innej aplikacji.';

  @override
  String get presentationCorrupted =>
      'Tej prezentacji nie da się odczytać: plik może być uszkodzony albo mieć inny format. Zapisz go albo otwórz w innej aplikacji.';

  @override
  String get presentationEncrypted =>
      'Prezentacja jest zabezpieczona hasłem, więc podgląd jej nie pokaże. Zapisz ją albo otwórz w innej aplikacji.';

  @override
  String get presentationLegacyFormat =>
      'To stary format PowerPointa (ppt), którego podgląd nie pokazuje. Zapisz plik albo otwórz go w innej aplikacji.';

  @override
  String get presentationTooLarge =>
      'Prezentacja po rozpakowaniu jest za duża na podgląd. Zapisz ją albo otwórz w innej aplikacji.';

  @override
  String get presentationEmpty => 'Prezentacja nie ma slajdów.';

  @override
  String get presentationNoticeTruncated =>
      'Prezentacja jest za duża: widać tylko jej początek.';

  @override
  String get presentationNoticeMacros =>
      'Prezentacja zawiera makra. Podgląd ich nie uruchamia.';

  @override
  String get presentationContent => 'Treść prezentacji';

  @override
  String get presentationOutline => 'Spis slajdów';

  @override
  String presentationOutlineEntry(int number, String title) {
    return '$number. $title';
  }

  @override
  String presentationOutlineUntitled(int number) {
    return 'Slajd $number';
  }

  @override
  String get presentationPreviousSlide => 'Poprzedni slajd';

  @override
  String get presentationNextSlide => 'Następny slajd';

  @override
  String presentationPosition(int number, int total) {
    return '$number / $total';
  }

  @override
  String presentationSlideOf(int number, int total) {
    return 'Slajd $number z $total';
  }

  @override
  String get presentationSlideHidden => 'Ukryty';

  @override
  String presentationSlideHiddenLabel(String label) {
    return '$label, slajd ukryty';
  }

  @override
  String get presentationSpeakerNotes => 'Notatki prelegenta';

  @override
  String get presentationChart => 'Wykres';

  @override
  String presentationChartTitled(String title) {
    return 'Wykres: $title';
  }

  @override
  String presentationChartNoData(String title) {
    return 'Wykres „$title”: danych wykresu nie ma w pliku, więc podgląd go nie pokazuje.';
  }

  @override
  String get presentationChartNoDataUntitled =>
      'Wykres: danych wykresu nie ma w pliku, więc podgląd go nie pokazuje.';

  @override
  String presentationEmbedded(String title) {
    return 'Obiekt osadzony „$title”, którego podgląd nie pokazuje.';
  }

  @override
  String get presentationEmbeddedUntitled =>
      'Obiekt osadzony, którego podgląd nie pokazuje.';

  @override
  String presentationMedia(String title) {
    return 'Film albo dźwięk „$title”: podgląd go nie odtwarza.';
  }

  @override
  String get presentationMediaUntitled =>
      'Film albo dźwięk: podgląd go nie odtwarza.';

  @override
  String get archivePreparing => 'Czytanie spisu archiwum…';

  @override
  String get archiveListOnly =>
      'Podgląd pokazuje tylko spis zawartości i niczego nie wypakowuje. Plik ze środka otworzysz po „Otwórz w innej aplikacji”.';

  @override
  String get archiveListOnlyWeb =>
      'Podgląd pokazuje tylko spis zawartości i niczego nie wypakowuje. Plik ze środka otworzysz po zapisaniu archiwum i otwarciu go w innej aplikacji.';

  @override
  String get archiveCorrupted =>
      'Tego archiwum nie da się odczytać: plik może być uszkodzony albo mieć inny format. Zapisz go albo otwórz w innej aplikacji.';

  @override
  String get archiveMultipart =>
      'To część archiwum podzielonego na kilka plików. Spis pokaże dopiero całe archiwum otwarte w innej aplikacji.';

  @override
  String get archiveEmpty => 'Archiwum jest puste.';

  @override
  String get archiveContent => 'Spis zawartości archiwum';

  @override
  String get archiveExpandAll => 'Rozwiń wszystkie foldery';

  @override
  String get archiveCollapseAll => 'Zwiń wszystkie foldery';

  @override
  String archiveFiles(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString pliku',
      many: '$countString plików',
      few: '$countString pliki',
      one: '1 plik',
    );
    return '$_temp0';
  }

  @override
  String archiveFolders(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString folderu',
      many: '$countString folderów',
      few: '$countString foldery',
      one: '1 folder',
    );
    return '$_temp0';
  }

  @override
  String archiveSummary(String files, String folders, String size) {
    return '$files, $folders, razem $size';
  }

  @override
  String archiveNoticeTooMany(int limit) {
    final intl.NumberFormat limitNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String limitString = limitNumberFormat.format(limit);

    return 'Archiwum ma więcej wpisów, niż podgląd pokazuje: widać pierwsze $limitString.';
  }

  @override
  String archiveNoticeTooManyOf(int total, int limit) {
    final intl.NumberFormat totalNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String totalString = totalNumberFormat.format(total);
    final intl.NumberFormat limitNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String limitString = limitNumberFormat.format(limit);

    return 'Archiwum ma $totalString wpisów: widać pierwsze $limitString.';
  }

  @override
  String get archiveNoticeTruncated =>
      'Archiwum jest ucięte albo uszkodzone: spis kończy się w miejscu uszkodzenia.';

  @override
  String get archiveNoticeUnpackLimit =>
      'Archiwum po rozpakowaniu jest za duże na podgląd: spis pokazuje tylko jego początek.';

  @override
  String get archiveNoticeEncrypted =>
      'Niektóre pliki są zaszyfrowane hasłem (oznaczone kłódką).';

  @override
  String get archiveNoticeUnsafe =>
      'Niektóre nazwy są podejrzane (np. „..”, ścieżka od korzenia dysku, znaki sterujące albo zmieniające kierunek tekstu). Są pokazane dosłownie i oznaczone.';

  @override
  String get archiveNoticeGzSize =>
      'Rozmiar zapisany w pliku gz może być za mały: po rozpakowaniu plik ma pewnie ponad 4 GB.';

  @override
  String get archiveFolderLabel => 'folder';

  @override
  String get archiveEncrypted => 'zaszyfrowany';

  @override
  String get archiveUnsafeName => 'podejrzana nazwa';

  @override
  String get archiveLink => 'dowiązanie';

  @override
  String get archiveSpecial => 'plik specjalny';

  @override
  String get dialogOpenFile => 'Wybierz plik';

  @override
  String get dialogSaveFile => 'Zapisz jako';

  @override
  String archiveLevel(int level) {
    return 'poziom $level';
  }
}
