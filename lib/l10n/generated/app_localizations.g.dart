import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.g.dart';
import 'app_localizations_pl.g.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'generated/app_localizations.g.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegates.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        ...GlobalMaterialLocalizations.delegates,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('pl'),
  ];

  /// No description provided for @appTitle.
  ///
  /// In pl, this message translates to:
  /// **'flutchat'**
  String get appTitle;

  /// No description provided for @loading.
  ///
  /// In pl, this message translates to:
  /// **'Wczytywanie…'**
  String get loading;

  /// No description provided for @retry.
  ///
  /// In pl, this message translates to:
  /// **'Spróbuj ponownie'**
  String get retry;

  /// No description provided for @cancel.
  ///
  /// In pl, this message translates to:
  /// **'Anuluj'**
  String get cancel;

  /// No description provided for @close.
  ///
  /// In pl, this message translates to:
  /// **'Zamknij'**
  String get close;

  /// No description provided for @back.
  ///
  /// In pl, this message translates to:
  /// **'Wróć'**
  String get back;

  /// No description provided for @serverTitle.
  ///
  /// In pl, this message translates to:
  /// **'Połącz z serwerem'**
  String get serverTitle;

  /// No description provided for @serverAddressLabel.
  ///
  /// In pl, this message translates to:
  /// **'Adres serwera'**
  String get serverAddressLabel;

  /// No description provided for @serverAddressHint.
  ///
  /// In pl, this message translates to:
  /// **'np. chat.firma.pl'**
  String get serverAddressHint;

  /// No description provided for @serverConnect.
  ///
  /// In pl, this message translates to:
  /// **'Dalej'**
  String get serverConnect;

  /// No description provided for @serverChecking.
  ///
  /// In pl, this message translates to:
  /// **'Sprawdzanie serwera…'**
  String get serverChecking;

  /// No description provided for @serverInsecure.
  ///
  /// In pl, this message translates to:
  /// **'Połączenie bez szyfrowania (http). Hasło i wiadomości mogą zostać podejrzane w sieci.'**
  String get serverInsecure;

  /// No description provided for @serverVersionOutdated.
  ///
  /// In pl, this message translates to:
  /// **'Serwer ma wersję {version}, starszą niż wspierana ({minimum}). Część funkcji może nie działać.'**
  String serverVersionOutdated(String version, String minimum);

  /// No description provided for @serverVersionUnknown.
  ///
  /// In pl, this message translates to:
  /// **'Nie udało się rozpoznać wersji serwera.'**
  String get serverVersionUnknown;

  /// No description provided for @certTitle.
  ///
  /// In pl, this message translates to:
  /// **'Niezaufany certyfikat serwera'**
  String get certTitle;

  /// No description provided for @certChangedTitle.
  ///
  /// In pl, this message translates to:
  /// **'Certyfikat serwera się zmienił'**
  String get certChangedTitle;

  /// No description provided for @certIntro.
  ///
  /// In pl, this message translates to:
  /// **'Nie udało się potwierdzić tożsamości serwera {host}. Może to być serwer firmowy z własnym certyfikatem albo ktoś, kto się pod niego podszywa. Zaufaj certyfikatowi tylko wtedy, gdy odcisk zgadza się z tym od administratora.'**
  String certIntro(String host);

  /// No description provided for @certChangedIntro.
  ///
  /// In pl, this message translates to:
  /// **'Serwer {host} pokazał inny certyfikat niż ten, któremu zaufano wcześniej. Jeśli administrator nie zapowiadał wymiany certyfikatu, ktoś może przechwytywać połączenie.'**
  String certChangedIntro(String host);

  /// No description provided for @certExpiredTitle.
  ///
  /// In pl, this message translates to:
  /// **'Certyfikat serwera wygasł'**
  String get certExpiredTitle;

  /// No description provided for @certExpiredIntro.
  ///
  /// In pl, this message translates to:
  /// **'Zgodę na ten certyfikat serwera {host} zapisano {saved}, gdy był jeszcze ważny. Certyfikat wygasł {expired}, więc pytamy jeszcze raz. Zwykle administrator powinien go wymienić; zaufaj mu dalej tylko wtedy, gdy wiesz, dlaczego jest wygasły.'**
  String certExpiredIntro(String host, String saved, String expired);

  /// No description provided for @certAddress.
  ///
  /// In pl, this message translates to:
  /// **'Adres'**
  String get certAddress;

  /// No description provided for @certSubject.
  ///
  /// In pl, this message translates to:
  /// **'Wystawiony dla'**
  String get certSubject;

  /// No description provided for @certIssuer.
  ///
  /// In pl, this message translates to:
  /// **'Wystawca'**
  String get certIssuer;

  /// No description provided for @certValidity.
  ///
  /// In pl, this message translates to:
  /// **'Ważny'**
  String get certValidity;

  /// No description provided for @certValidityRange.
  ///
  /// In pl, this message translates to:
  /// **'od {from} do {to}'**
  String certValidityRange(String from, String to);

  /// No description provided for @certNotValidNow.
  ///
  /// In pl, this message translates to:
  /// **'Certyfikat wygasł albo nie jest jeszcze ważny.'**
  String get certNotValidNow;

  /// No description provided for @certFingerprint.
  ///
  /// In pl, this message translates to:
  /// **'Odcisk SHA-256'**
  String get certFingerprint;

  /// No description provided for @certPreviousFingerprint.
  ///
  /// In pl, this message translates to:
  /// **'Poprzedni odcisk SHA-256'**
  String get certPreviousFingerprint;

  /// No description provided for @certTrust.
  ///
  /// In pl, this message translates to:
  /// **'Zaufaj temu certyfikatowi'**
  String get certTrust;

  /// No description provided for @certUntrustedNotice.
  ///
  /// In pl, this message translates to:
  /// **'Serwer ma certyfikat, któremu aplikacja nie ufa.'**
  String get certUntrustedNotice;

  /// No description provided for @certSettingsTitle.
  ///
  /// In pl, this message translates to:
  /// **'Certyfikaty serwerów'**
  String get certSettingsTitle;

  /// No description provided for @certSettingsEmpty.
  ///
  /// In pl, this message translates to:
  /// **'Brak zapisanych zgód i plików certyfikatów. Okno zgody pojawia się samo, gdy serwer ma certyfikat własny.'**
  String get certSettingsEmpty;

  /// No description provided for @certSettingsPinned.
  ///
  /// In pl, this message translates to:
  /// **'Zaufany certyfikat do {date}'**
  String certSettingsPinned(String date);

  /// No description provided for @certSettingsFiles.
  ///
  /// In pl, this message translates to:
  /// **'Własny urząd albo certyfikat klienta'**
  String get certSettingsFiles;

  /// No description provided for @certSettingsDeclined.
  ///
  /// In pl, this message translates to:
  /// **'Odrzucony do końca tego uruchomienia: połączenie z tym serwerem nie działa.'**
  String get certSettingsDeclined;

  /// No description provided for @certReview.
  ///
  /// In pl, this message translates to:
  /// **'Pokaż certyfikat'**
  String get certReview;

  /// No description provided for @certReviewLabel.
  ///
  /// In pl, this message translates to:
  /// **'Pokaż certyfikat {hostPort} i zmień decyzję'**
  String certReviewLabel(String hostPort);

  /// No description provided for @certRemovePin.
  ///
  /// In pl, this message translates to:
  /// **'Usuń zgodę dla {hostPort}'**
  String certRemovePin(String hostPort);

  /// No description provided for @certEdit.
  ///
  /// In pl, this message translates to:
  /// **'Zmień certyfikaty dla {hostPort}'**
  String certEdit(String hostPort);

  /// No description provided for @certSettingsWeb.
  ///
  /// In pl, this message translates to:
  /// **'W przeglądarce certyfikatami zarządza przeglądarka. Gdy serwer ma certyfikat własny albo z firmowego urzędu, otwórz jego adres w nowej karcie i zaakceptuj certyfikat albo dodaj urząd w ustawieniach przeglądarki lub systemu. Certyfikat klienta też wybiera przeglądarka.'**
  String get certSettingsWeb;

  /// No description provided for @certServerButton.
  ///
  /// In pl, this message translates to:
  /// **'Certyfikaty…'**
  String get certServerButton;

  /// No description provided for @certServerTitle.
  ///
  /// In pl, this message translates to:
  /// **'Certyfikaty serwera'**
  String get certServerTitle;

  /// No description provided for @certAuthority.
  ///
  /// In pl, this message translates to:
  /// **'Urząd certyfikacji (PEM)'**
  String get certAuthority;

  /// No description provided for @certAuthorityHelp.
  ///
  /// In pl, this message translates to:
  /// **'Plik urzędu, który wystawił certyfikat serwera. Obowiązuje tylko dla tego adresu.'**
  String get certAuthorityHelp;

  /// No description provided for @certClient.
  ///
  /// In pl, this message translates to:
  /// **'Certyfikat klienta (PKCS#12)'**
  String get certClient;

  /// No description provided for @certClientHelp.
  ///
  /// In pl, this message translates to:
  /// **'Plik .p12 albo .pfx z kluczem, wysyłany tylko do tego serwera. Plik i hasło są w systemowym magazynie haseł.'**
  String get certClientHelp;

  /// No description provided for @certChooseFile.
  ///
  /// In pl, this message translates to:
  /// **'Wybierz plik…'**
  String get certChooseFile;

  /// No description provided for @certRemoveFile.
  ///
  /// In pl, this message translates to:
  /// **'Usuń'**
  String get certRemoveFile;

  /// No description provided for @certNoFile.
  ///
  /// In pl, this message translates to:
  /// **'Nie wybrano'**
  String get certNoFile;

  /// No description provided for @certClientPassword.
  ///
  /// In pl, this message translates to:
  /// **'Hasło do pliku'**
  String get certClientPassword;

  /// No description provided for @certClientSave.
  ///
  /// In pl, this message translates to:
  /// **'Zapisz certyfikat'**
  String get certClientSave;

  /// No description provided for @certPickFailed.
  ///
  /// In pl, this message translates to:
  /// **'Nie udało się otworzyć albo odczytać pliku.'**
  String get certPickFailed;

  /// No description provided for @certBadFile.
  ///
  /// In pl, this message translates to:
  /// **'To nie jest poprawny plik certyfikatu.'**
  String get certBadFile;

  /// No description provided for @certBadPassword.
  ///
  /// In pl, this message translates to:
  /// **'Złe hasło do pliku certyfikatu.'**
  String get certBadPassword;

  /// No description provided for @certNotPersistent.
  ///
  /// In pl, this message translates to:
  /// **'Systemowy magazyn haseł jest niedostępny: certyfikat klienta zniknie po zamknięciu aplikacji.'**
  String get certNotPersistent;

  /// No description provided for @certAppliesToNew.
  ///
  /// In pl, this message translates to:
  /// **'Zmiany obowiązują od razu: każda zmiana pliku zrywa otwarte połączenia z tym serwerem.'**
  String get certAppliesToNew;

  /// No description provided for @certProxyUnsupported.
  ///
  /// In pl, this message translates to:
  /// **'Połączenia z tym serwerem idą przez pośrednika sieciowego (zmienna HTTPS_PROXY). Przez pośrednika aplikacja nie używa własnego urzędu ani certyfikatu klienta: serwer z certyfikatem z własnego urzędu pokaże okno zgody na odcisk, a serwer, który wymaga certyfikatu klienta, odrzuci połączenie. Dodaj ten serwer do NO_PROXY albo uruchom aplikację bez pośrednika.'**
  String get certProxyUnsupported;

  /// No description provided for @certProxyShort.
  ///
  /// In pl, this message translates to:
  /// **'Przez pośrednika sieciowego (HTTPS_PROXY) te pliki nie są używane.'**
  String get certProxyShort;

  /// No description provided for @mediaRelayFailed.
  ///
  /// In pl, this message translates to:
  /// **'Nie udało się uruchomić lokalnego pośrednika odtwarzacza, więc pliku nie otwarto.'**
  String get mediaRelayFailed;

  /// No description provided for @serverLogoLabel.
  ///
  /// In pl, this message translates to:
  /// **'Logo serwera {name}'**
  String serverLogoLabel(String name);

  /// No description provided for @loginTitle.
  ///
  /// In pl, this message translates to:
  /// **'Zaloguj się'**
  String get loginTitle;

  /// No description provided for @loginChangeServer.
  ///
  /// In pl, this message translates to:
  /// **'Zmień serwer'**
  String get loginChangeServer;

  /// No description provided for @loginUserLabel.
  ///
  /// In pl, this message translates to:
  /// **'Nazwa użytkownika lub e-mail'**
  String get loginUserLabel;

  /// No description provided for @loginPasswordLabel.
  ///
  /// In pl, this message translates to:
  /// **'Hasło'**
  String get loginPasswordLabel;

  /// No description provided for @loginShowPassword.
  ///
  /// In pl, this message translates to:
  /// **'Pokaż hasło'**
  String get loginShowPassword;

  /// No description provided for @loginHidePassword.
  ///
  /// In pl, this message translates to:
  /// **'Ukryj hasło'**
  String get loginHidePassword;

  /// No description provided for @loginSubmit.
  ///
  /// In pl, this message translates to:
  /// **'Zaloguj'**
  String get loginSubmit;

  /// No description provided for @loginSigningIn.
  ///
  /// In pl, this message translates to:
  /// **'Logowanie…'**
  String get loginSigningIn;

  /// No description provided for @loginSessionExpired.
  ///
  /// In pl, this message translates to:
  /// **'Sesja wygasła. Zaloguj się ponownie.'**
  String get loginSessionExpired;

  /// No description provided for @loginE2eKeysReset.
  ///
  /// In pl, this message translates to:
  /// **'Klucze szyfrowania zostały zresetowane, a serwer wylogował wszystkie sesje konta. Zaloguj się ponownie.'**
  String get loginE2eKeysReset;

  /// No description provided for @twoFactorTitle.
  ///
  /// In pl, this message translates to:
  /// **'Weryfikacja dwuetapowa'**
  String get twoFactorTitle;

  /// No description provided for @twoFactorTotp.
  ///
  /// In pl, this message translates to:
  /// **'Wpisz kod z aplikacji uwierzytelniającej.'**
  String get twoFactorTotp;

  /// No description provided for @twoFactorEmail.
  ///
  /// In pl, this message translates to:
  /// **'Wpisz kod wysłany e-mailem.'**
  String get twoFactorEmail;

  /// No description provided for @twoFactorEmailSent.
  ///
  /// In pl, this message translates to:
  /// **'Kod został wysłany na Twój adres e-mail.'**
  String get twoFactorEmailSent;

  /// No description provided for @twoFactorPassword.
  ///
  /// In pl, this message translates to:
  /// **'Potwierdź operację hasłem.'**
  String get twoFactorPassword;

  /// No description provided for @twoFactorCodeLabel.
  ///
  /// In pl, this message translates to:
  /// **'Kod'**
  String get twoFactorCodeLabel;

  /// No description provided for @twoFactorVerify.
  ///
  /// In pl, this message translates to:
  /// **'Zweryfikuj'**
  String get twoFactorVerify;

  /// No description provided for @twoFactorResend.
  ///
  /// In pl, this message translates to:
  /// **'Wyślij kod ponownie'**
  String get twoFactorResend;

  /// No description provided for @twoFactorChecking.
  ///
  /// In pl, this message translates to:
  /// **'Sprawdzanie kodu…'**
  String get twoFactorChecking;

  /// No description provided for @errorEmptyAddress.
  ///
  /// In pl, this message translates to:
  /// **'Podaj adres serwera.'**
  String get errorEmptyAddress;

  /// No description provided for @errorInvalidAddress.
  ///
  /// In pl, this message translates to:
  /// **'To nie jest poprawny adres serwera.'**
  String get errorInvalidAddress;

  /// No description provided for @errorEmptyCredentials.
  ///
  /// In pl, this message translates to:
  /// **'Podaj nazwę użytkownika i hasło.'**
  String get errorEmptyCredentials;

  /// No description provided for @errorEmptyCode.
  ///
  /// In pl, this message translates to:
  /// **'Wpisz kod.'**
  String get errorEmptyCode;

  /// No description provided for @errorNetwork.
  ///
  /// In pl, this message translates to:
  /// **'Brak połączenia z serwerem. Sprawdź adres i sieć.'**
  String get errorNetwork;

  /// No description provided for @errorNotAServer.
  ///
  /// In pl, this message translates to:
  /// **'Pod tym adresem nie działa serwer Rocket.Chat.'**
  String get errorNotAServer;

  /// No description provided for @errorBadCredentials.
  ///
  /// In pl, this message translates to:
  /// **'Nieprawidłowa nazwa użytkownika lub hasło.'**
  String get errorBadCredentials;

  /// No description provided for @loginNotActivated.
  ///
  /// In pl, this message translates to:
  /// **'Konto czeka na zatwierdzenie przez administratora. Spróbuj później albo skontaktuj się z administratorem.'**
  String get loginNotActivated;

  /// No description provided for @loginEmailNotVerified.
  ///
  /// In pl, this message translates to:
  /// **'Potwierdź adres e-mail: kliknij link w liście od serwera, potem zaloguj się ponownie.'**
  String get loginEmailNotVerified;

  /// No description provided for @errorInvalidCode.
  ///
  /// In pl, this message translates to:
  /// **'Nieprawidłowy kod. Spróbuj ponownie.'**
  String get errorInvalidCode;

  /// No description provided for @errorRateLimited.
  ///
  /// In pl, this message translates to:
  /// **'Zbyt wiele prób. Spróbuj ponownie za chwilę.'**
  String get errorRateLimited;

  /// No description provided for @errorRateLimitedSeconds.
  ///
  /// In pl, this message translates to:
  /// **'{seconds, plural, one{Zbyt wiele prób. Spróbuj ponownie za {seconds} sekundę.} few{Zbyt wiele prób. Spróbuj ponownie za {seconds} sekundy.} many{Zbyt wiele prób. Spróbuj ponownie za {seconds} sekund.} other{Zbyt wiele prób. Spróbuj ponownie za {seconds} sekundy.}}'**
  String errorRateLimitedSeconds(int seconds);

  /// No description provided for @errorForbidden.
  ///
  /// In pl, this message translates to:
  /// **'Brak uprawnień do tej operacji.'**
  String get errorForbidden;

  /// No description provided for @errorServer.
  ///
  /// In pl, this message translates to:
  /// **'Serwer odrzucił żądanie.'**
  String get errorServer;

  /// No description provided for @errorServerCode.
  ///
  /// In pl, this message translates to:
  /// **'Serwer odrzucił żądanie ({code}).'**
  String errorServerCode(String code);

  /// No description provided for @errorSessionOpen.
  ///
  /// In pl, this message translates to:
  /// **'Nie udało się otworzyć konta na tym urządzeniu.'**
  String get errorSessionOpen;

  /// No description provided for @errorStorage.
  ///
  /// In pl, this message translates to:
  /// **'Nie udało się odczytać zapisanej sesji. Zaloguj się ponownie.'**
  String get errorStorage;

  /// No description provided for @sessionNotPersistent.
  ///
  /// In pl, this message translates to:
  /// **'Systemowy magazyn haseł jest niedostępny. Sesja zostanie zapomniana po zamknięciu programu.'**
  String get sessionNotPersistent;

  /// No description provided for @roomsSearch.
  ///
  /// In pl, this message translates to:
  /// **'Szukaj pokoju'**
  String get roomsSearch;

  /// No description provided for @roomsSearchShortcut.
  ///
  /// In pl, this message translates to:
  /// **'Szukaj pokoju ({shortcut})'**
  String roomsSearchShortcut(String shortcut);

  /// No description provided for @roomsSearchClear.
  ///
  /// In pl, this message translates to:
  /// **'Wyczyść wyszukiwanie'**
  String get roomsSearchClear;

  /// No description provided for @roomsGroupFavorites.
  ///
  /// In pl, this message translates to:
  /// **'Ulubione'**
  String get roomsGroupFavorites;

  /// No description provided for @roomsGroupTeams.
  ///
  /// In pl, this message translates to:
  /// **'Zespoły'**
  String get roomsGroupTeams;

  /// No description provided for @roomsGroupDiscussions.
  ///
  /// In pl, this message translates to:
  /// **'Dyskusje'**
  String get roomsGroupDiscussions;

  /// No description provided for @roomsGroupChannels.
  ///
  /// In pl, this message translates to:
  /// **'Kanały'**
  String get roomsGroupChannels;

  /// No description provided for @roomsGroupDirect.
  ///
  /// In pl, this message translates to:
  /// **'Rozmowy bezpośrednie'**
  String get roomsGroupDirect;

  /// No description provided for @roomsGroupOther.
  ///
  /// In pl, this message translates to:
  /// **'Rozmowy'**
  String get roomsGroupOther;

  /// No description provided for @roomsShowList.
  ///
  /// In pl, this message translates to:
  /// **'Pokaż listę pokoi'**
  String get roomsShowList;

  /// No description provided for @roomsHideList.
  ///
  /// In pl, this message translates to:
  /// **'Zamknij listę pokoi'**
  String get roomsHideList;

  /// No description provided for @roomsNewChat.
  ///
  /// In pl, this message translates to:
  /// **'Nowa rozmowa'**
  String get roomsNewChat;

  /// No description provided for @roomsHome.
  ///
  /// In pl, this message translates to:
  /// **'Strona główna'**
  String get roomsHome;

  /// No description provided for @roomsAccount.
  ///
  /// In pl, this message translates to:
  /// **'Konto: {name}'**
  String roomsAccount(String name);

  /// No description provided for @roomsGroupMention.
  ///
  /// In pl, this message translates to:
  /// **'Wzmianka o grupie'**
  String get roomsGroupMention;

  /// No description provided for @roomsPresenceOnline.
  ///
  /// In pl, this message translates to:
  /// **'Online'**
  String get roomsPresenceOnline;

  /// No description provided for @roomsPresenceAway.
  ///
  /// In pl, this message translates to:
  /// **'Zaraz wracam'**
  String get roomsPresenceAway;

  /// No description provided for @roomsPresenceBusy.
  ///
  /// In pl, this message translates to:
  /// **'Nie przeszkadzać'**
  String get roomsPresenceBusy;

  /// No description provided for @roomsPresenceOffline.
  ///
  /// In pl, this message translates to:
  /// **'Offline'**
  String get roomsPresenceOffline;

  /// No description provided for @roomsEmpty.
  ///
  /// In pl, this message translates to:
  /// **'Nie należysz jeszcze do żadnego pokoju.'**
  String get roomsEmpty;

  /// No description provided for @roomsNoMatches.
  ///
  /// In pl, this message translates to:
  /// **'Brak pokoi pasujących do „{query}”.'**
  String roomsNoMatches(String query);

  /// No description provided for @roomsLoadFailed.
  ///
  /// In pl, this message translates to:
  /// **'Nie udało się wczytać pokoi.'**
  String get roomsLoadFailed;

  /// No description provided for @roomsGroupInvites.
  ///
  /// In pl, this message translates to:
  /// **'Zaproszenia'**
  String get roomsGroupInvites;

  /// No description provided for @roomsGroupUnread.
  ///
  /// In pl, this message translates to:
  /// **'Nieprzeczytane'**
  String get roomsGroupUnread;

  /// No description provided for @roomsDisplay.
  ///
  /// In pl, this message translates to:
  /// **'Wyświetlanie'**
  String get roomsDisplay;

  /// No description provided for @roomsActions.
  ///
  /// In pl, this message translates to:
  /// **'Więcej akcji'**
  String get roomsActions;

  /// No description provided for @roomsSortBy.
  ///
  /// In pl, this message translates to:
  /// **'Sortuj według'**
  String get roomsSortBy;

  /// No description provided for @roomsSortActivity.
  ///
  /// In pl, this message translates to:
  /// **'Aktywności'**
  String get roomsSortActivity;

  /// No description provided for @roomsSortName.
  ///
  /// In pl, this message translates to:
  /// **'Nazwy'**
  String get roomsSortName;

  /// No description provided for @roomsGroupBy.
  ///
  /// In pl, this message translates to:
  /// **'Grupuj'**
  String get roomsGroupBy;

  /// No description provided for @roomsGroupByUnread.
  ///
  /// In pl, this message translates to:
  /// **'Nieprzeczytane'**
  String get roomsGroupByUnread;

  /// No description provided for @roomsGroupByFavorites.
  ///
  /// In pl, this message translates to:
  /// **'Ulubione'**
  String get roomsGroupByFavorites;

  /// No description provided for @roomsGroupByType.
  ///
  /// In pl, this message translates to:
  /// **'Typy'**
  String get roomsGroupByType;

  /// No description provided for @roomsSearchServer.
  ///
  /// In pl, this message translates to:
  /// **'Na serwerze'**
  String get roomsSearchServer;

  /// No description provided for @roomsSearchServerFailed.
  ///
  /// In pl, this message translates to:
  /// **'Nie udało się przeszukać serwera.'**
  String get roomsSearchServerFailed;

  /// No description provided for @roomsSearchLoading.
  ///
  /// In pl, this message translates to:
  /// **'Szukanie na serwerze…'**
  String get roomsSearchLoading;

  /// No description provided for @roomsSearchCount.
  ///
  /// In pl, this message translates to:
  /// **'{count, plural, =0{Brak wyników} one{{count} wynik} few{{count} wyniki} many{{count} wyników} other{{count} wyniku}}'**
  String roomsSearchCount(int count);

  /// No description provided for @roomUnread.
  ///
  /// In pl, this message translates to:
  /// **'{count, plural, one{{count} nieprzeczytana wiadomość} few{{count} nieprzeczytane wiadomości} many{{count} nieprzeczytanych wiadomości} other{{count} nieprzeczytanej wiadomości}}'**
  String roomUnread(int count);

  /// No description provided for @roomNewMessages.
  ///
  /// In pl, this message translates to:
  /// **'Nowe wiadomości'**
  String get roomNewMessages;

  /// No description provided for @roomMention.
  ///
  /// In pl, this message translates to:
  /// **'Wzmianka o Tobie'**
  String get roomMention;

  /// No description provided for @roomSelect.
  ///
  /// In pl, this message translates to:
  /// **'Wybierz pokój z listy.'**
  String get roomSelect;

  /// No description provided for @roomNotFound.
  ///
  /// In pl, this message translates to:
  /// **'Nie znaleziono pokoju albo nie należysz do niego.'**
  String get roomNotFound;

  /// No description provided for @roomNotFoundTitle.
  ///
  /// In pl, this message translates to:
  /// **'Nie odnaleziono pokoju'**
  String get roomNotFoundTitle;

  /// No description provided for @roomNotFoundSubtitle.
  ///
  /// In pl, this message translates to:
  /// **'Ten pokój nie istnieje albo możesz nie mieć do niego dostępu.'**
  String get roomNotFoundSubtitle;

  /// No description provided for @roomNotFoundHome.
  ///
  /// In pl, this message translates to:
  /// **'Strona główna'**
  String get roomNotFoundHome;

  /// No description provided for @roomFavoriteAdd.
  ///
  /// In pl, this message translates to:
  /// **'Dodaj do ulubionych'**
  String get roomFavoriteAdd;

  /// No description provided for @roomFavoriteRemove.
  ///
  /// In pl, this message translates to:
  /// **'Usuń z ulubionych'**
  String get roomFavoriteRemove;

  /// No description provided for @roomLoadFailed.
  ///
  /// In pl, this message translates to:
  /// **'Nie udało się wczytać rozmowy.'**
  String get roomLoadFailed;

  /// No description provided for @roomEmpty.
  ///
  /// In pl, this message translates to:
  /// **'Nie ma tu jeszcze wiadomości. Napisz pierwszą.'**
  String get roomEmpty;

  /// No description provided for @roomHistoryStart.
  ///
  /// In pl, this message translates to:
  /// **'Początek rozmowy'**
  String get roomHistoryStart;

  /// No description provided for @roomHistoryFailed.
  ///
  /// In pl, this message translates to:
  /// **'Nie udało się wczytać starszych wiadomości.'**
  String get roomHistoryFailed;

  /// No description provided for @roomConnecting.
  ///
  /// In pl, this message translates to:
  /// **'Łączenie…'**
  String get roomConnecting;

  /// No description provided for @roomListOffline.
  ///
  /// In pl, this message translates to:
  /// **'Brak połączenia z serwerem.'**
  String get roomListOffline;

  /// No description provided for @roomOffline.
  ///
  /// In pl, this message translates to:
  /// **'Brak połączenia. Wiadomości wyślemy, gdy wróci.'**
  String get roomOffline;

  /// No description provided for @roomJumpToRecent.
  ///
  /// In pl, this message translates to:
  /// **'Przejdź do najnowszych'**
  String get roomJumpToRecent;

  /// No description provided for @roomNewMessagesCount.
  ///
  /// In pl, this message translates to:
  /// **'{count, plural, one{{count} nowa wiadomość} few{{count} nowe wiadomości} many{{count} nowych wiadomości} other{{count} nowej wiadomości}}'**
  String roomNewMessagesCount(int count);

  /// No description provided for @roomAnnouncementLabel.
  ///
  /// In pl, this message translates to:
  /// **'Ogłoszenie: {text}'**
  String roomAnnouncementLabel(String text);

  /// No description provided for @roomUserInfoOf.
  ///
  /// In pl, this message translates to:
  /// **'Informacje o {name}'**
  String roomUserInfoOf(String name);

  /// No description provided for @roomMessageIgnored.
  ///
  /// In pl, this message translates to:
  /// **'Wiadomość zignorowana'**
  String get roomMessageIgnored;

  /// No description provided for @roomMessageIgnoredLabel.
  ///
  /// In pl, this message translates to:
  /// **'{name}: wiadomość zignorowana'**
  String roomMessageIgnoredLabel(String name);

  /// No description provided for @roomMenuOptions.
  ///
  /// In pl, this message translates to:
  /// **'Opcje pokoju {name}'**
  String roomMenuOptions(String name);

  /// No description provided for @roomMenuHide.
  ///
  /// In pl, this message translates to:
  /// **'Ukryj'**
  String get roomMenuHide;

  /// No description provided for @roomMenuMarkRead.
  ///
  /// In pl, this message translates to:
  /// **'Oznacz jako przeczytany'**
  String get roomMenuMarkRead;

  /// No description provided for @roomMenuMarkUnread.
  ///
  /// In pl, this message translates to:
  /// **'Oznacz jako nieprzeczytany'**
  String get roomMenuMarkUnread;

  /// No description provided for @roomMenuFavorite.
  ///
  /// In pl, this message translates to:
  /// **'Dodaj do ulubionych'**
  String get roomMenuFavorite;

  /// No description provided for @roomMenuUnfavorite.
  ///
  /// In pl, this message translates to:
  /// **'Usuń z ulubionych'**
  String get roomMenuUnfavorite;

  /// No description provided for @roomMenuLeave.
  ///
  /// In pl, this message translates to:
  /// **'Opuść pokój'**
  String get roomMenuLeave;

  /// No description provided for @roomMenuConfirmTitle.
  ///
  /// In pl, this message translates to:
  /// **'Na pewno?'**
  String get roomMenuConfirmTitle;

  /// No description provided for @roomMenuHideChannel.
  ///
  /// In pl, this message translates to:
  /// **'Czy na pewno chcesz ukryć kanał „{name}”?'**
  String roomMenuHideChannel(String name);

  /// No description provided for @roomMenuHideGroup.
  ///
  /// In pl, this message translates to:
  /// **'Czy na pewno chcesz ukryć kanał prywatny „{name}”?'**
  String roomMenuHideGroup(String name);

  /// No description provided for @roomMenuHideDirect.
  ///
  /// In pl, this message translates to:
  /// **'Czy na pewno chcesz ukryć rozmowę z „{name}”?'**
  String roomMenuHideDirect(String name);

  /// No description provided for @roomMenuHideConfirm.
  ///
  /// In pl, this message translates to:
  /// **'Tak, ukryj'**
  String get roomMenuHideConfirm;

  /// No description provided for @roomMenuDontAsk.
  ///
  /// In pl, this message translates to:
  /// **'Nie pytaj ponownie'**
  String get roomMenuDontAsk;

  /// No description provided for @roomMenuLeaveChannel.
  ///
  /// In pl, this message translates to:
  /// **'Czy na pewno chcesz opuścić kanał „{name}”?'**
  String roomMenuLeaveChannel(String name);

  /// No description provided for @roomMenuLeaveGroup.
  ///
  /// In pl, this message translates to:
  /// **'Czy na pewno chcesz opuścić kanał prywatny „{name}”?'**
  String roomMenuLeaveGroup(String name);

  /// No description provided for @roomMenuReadAllTitle.
  ///
  /// In pl, this message translates to:
  /// **'Wyczyścić wszystkie nieprzeczytane?'**
  String get roomMenuReadAllTitle;

  /// No description provided for @roomMenuReadAllBody.
  ///
  /// In pl, this message translates to:
  /// **'Czy na pewno chcesz oznaczyć wszystkie wiadomości we wszystkich pokojach jako przeczytane?'**
  String get roomMenuReadAllBody;

  /// No description provided for @roomMenuReadAllConfirm.
  ///
  /// In pl, this message translates to:
  /// **'Tak, wyczyść'**
  String get roomMenuReadAllConfirm;

  /// No description provided for @shortcutsTitle.
  ///
  /// In pl, this message translates to:
  /// **'Skróty klawiszowe'**
  String get shortcutsTitle;

  /// No description provided for @shortcutsShow.
  ///
  /// In pl, this message translates to:
  /// **'Pokaż skróty klawiszowe'**
  String get shortcutsShow;

  /// No description provided for @shortcutsSearch.
  ///
  /// In pl, this message translates to:
  /// **'Szukaj pokoju lub osoby'**
  String get shortcutsSearch;

  /// No description provided for @shortcutsSearchMessages.
  ///
  /// In pl, this message translates to:
  /// **'Szukaj w wiadomościach we wszystkich pokojach'**
  String get shortcutsSearchMessages;

  /// No description provided for @shortcutsPreviousRoom.
  ///
  /// In pl, this message translates to:
  /// **'Poprzedni pokój na liście'**
  String get shortcutsPreviousRoom;

  /// No description provided for @shortcutsNextRoom.
  ///
  /// In pl, this message translates to:
  /// **'Następny pokój na liście'**
  String get shortcutsNextRoom;

  /// No description provided for @shortcutsRoomMenu.
  ///
  /// In pl, this message translates to:
  /// **'Menu pokoju na liście (na wybranym pokoju)'**
  String get shortcutsRoomMenu;

  /// No description provided for @shortcutsReadAll.
  ///
  /// In pl, this message translates to:
  /// **'Oznacz wszystkie wiadomości (we wszystkich pokojach) jako przeczytane'**
  String get shortcutsReadAll;

  /// No description provided for @shortcutsEditLast.
  ///
  /// In pl, this message translates to:
  /// **'Edytuj ostatnią własną wiadomość (w pustym polu)'**
  String get shortcutsEditLast;

  /// No description provided for @shortcutsNewLine.
  ///
  /// In pl, this message translates to:
  /// **'Nowa linia w wiadomości'**
  String get shortcutsNewLine;

  /// No description provided for @shortcutsOr.
  ///
  /// In pl, this message translates to:
  /// **'lub'**
  String get shortcutsOr;

  /// No description provided for @roomPanelInfo.
  ///
  /// In pl, this message translates to:
  /// **'Informacje o pokoju'**
  String get roomPanelInfo;

  /// No description provided for @roomPanelUser.
  ///
  /// In pl, this message translates to:
  /// **'Informacje o użytkowniku'**
  String get roomPanelUser;

  /// No description provided for @roomPanelThreads.
  ///
  /// In pl, this message translates to:
  /// **'Wątki'**
  String get roomPanelThreads;

  /// No description provided for @roomPanelThreadsUnread.
  ///
  /// In pl, this message translates to:
  /// **'{count, plural, one{{count} nieprzeczytany wątek} few{{count} nieprzeczytane wątki} many{{count} nieprzeczytanych wątków} other{{count} nieprzeczytanego wątku}}'**
  String roomPanelThreadsUnread(int count);

  /// No description provided for @roomPanelThread.
  ///
  /// In pl, this message translates to:
  /// **'Wątek'**
  String get roomPanelThread;

  /// No description provided for @roomPanelDiscussions.
  ///
  /// In pl, this message translates to:
  /// **'Dyskusje'**
  String get roomPanelDiscussions;

  /// No description provided for @roomPanelSearch.
  ///
  /// In pl, this message translates to:
  /// **'Szukaj wiadomości'**
  String get roomPanelSearch;

  /// No description provided for @roomPanelMentions.
  ///
  /// In pl, this message translates to:
  /// **'Wzmianki'**
  String get roomPanelMentions;

  /// No description provided for @roomPanelMembers.
  ///
  /// In pl, this message translates to:
  /// **'Członkowie'**
  String get roomPanelMembers;

  /// No description provided for @roomPanelAddMembers.
  ///
  /// In pl, this message translates to:
  /// **'Dodaj członków'**
  String get roomPanelAddMembers;

  /// No description provided for @roomPanelFiles.
  ///
  /// In pl, this message translates to:
  /// **'Pliki'**
  String get roomPanelFiles;

  /// No description provided for @roomPanelPinned.
  ///
  /// In pl, this message translates to:
  /// **'Przypięte wiadomości'**
  String get roomPanelPinned;

  /// No description provided for @roomPanelStarred.
  ///
  /// In pl, this message translates to:
  /// **'Wiadomości z gwiazdką'**
  String get roomPanelStarred;

  /// No description provided for @roomPanelNotifications.
  ///
  /// In pl, this message translates to:
  /// **'Ustawienia powiadomień'**
  String get roomPanelNotifications;

  /// No description provided for @roomPanelEdit.
  ///
  /// In pl, this message translates to:
  /// **'Edytuj pokój'**
  String get roomPanelEdit;

  /// No description provided for @roomPanelMore.
  ///
  /// In pl, this message translates to:
  /// **'Opcje'**
  String get roomPanelMore;

  /// No description provided for @roomPanelBack.
  ///
  /// In pl, this message translates to:
  /// **'Wstecz'**
  String get roomPanelBack;

  /// No description provided for @settingsTitle.
  ///
  /// In pl, this message translates to:
  /// **'Ustawienia'**
  String get settingsTitle;

  /// No description provided for @settingsTheme.
  ///
  /// In pl, this message translates to:
  /// **'Motyw'**
  String get settingsTheme;

  /// No description provided for @themeSystem.
  ///
  /// In pl, this message translates to:
  /// **'Systemowy'**
  String get themeSystem;

  /// No description provided for @themeLight.
  ///
  /// In pl, this message translates to:
  /// **'Jasny'**
  String get themeLight;

  /// No description provided for @themeDark.
  ///
  /// In pl, this message translates to:
  /// **'Ciemny'**
  String get themeDark;

  /// No description provided for @themeHighContrast.
  ///
  /// In pl, this message translates to:
  /// **'Wysoki kontrast'**
  String get themeHighContrast;

  /// No description provided for @themeBlack.
  ///
  /// In pl, this message translates to:
  /// **'Czarny'**
  String get themeBlack;

  /// No description provided for @settingsLanguage.
  ///
  /// In pl, this message translates to:
  /// **'Język'**
  String get settingsLanguage;

  /// No description provided for @languageSystem.
  ///
  /// In pl, this message translates to:
  /// **'Systemowy'**
  String get languageSystem;

  /// No description provided for @languagePolish.
  ///
  /// In pl, this message translates to:
  /// **'Polski'**
  String get languagePolish;

  /// No description provided for @languageEnglish.
  ///
  /// In pl, this message translates to:
  /// **'English'**
  String get languageEnglish;

  /// No description provided for @preferencesTitle.
  ///
  /// In pl, this message translates to:
  /// **'Preferencje'**
  String get preferencesTitle;

  /// No description provided for @preferencesSaveFailed.
  ///
  /// In pl, this message translates to:
  /// **'Nie udało się zapisać zmiany. Przywrócono poprzednią wartość.'**
  String get preferencesSaveFailed;

  /// No description provided for @preferencesAppearance.
  ///
  /// In pl, this message translates to:
  /// **'Wygląd i dostępność'**
  String get preferencesAppearance;

  /// No description provided for @preferencesFontSize.
  ///
  /// In pl, this message translates to:
  /// **'Rozmiar czcionki'**
  String get preferencesFontSize;

  /// No description provided for @preferencesDensity.
  ///
  /// In pl, this message translates to:
  /// **'Gęstość listy pokoi'**
  String get preferencesDensity;

  /// No description provided for @preferencesDensityExtended.
  ///
  /// In pl, this message translates to:
  /// **'Rozszerzona'**
  String get preferencesDensityExtended;

  /// No description provided for @preferencesDensityMedium.
  ///
  /// In pl, this message translates to:
  /// **'Średnia'**
  String get preferencesDensityMedium;

  /// No description provided for @preferencesDensityCondensed.
  ///
  /// In pl, this message translates to:
  /// **'Zwarta'**
  String get preferencesDensityCondensed;

  /// No description provided for @preferencesSidebarAvatars.
  ///
  /// In pl, this message translates to:
  /// **'Awatary na liście pokoi'**
  String get preferencesSidebarAvatars;

  /// No description provided for @preferencesPresence.
  ///
  /// In pl, this message translates to:
  /// **'Status'**
  String get preferencesPresence;

  /// No description provided for @preferencesAutoAway.
  ///
  /// In pl, this message translates to:
  /// **'Automatycznie „Zaraz wracam”'**
  String get preferencesAutoAway;

  /// No description provided for @preferencesIdleTime.
  ///
  /// In pl, this message translates to:
  /// **'Czas bezczynności'**
  String get preferencesIdleTime;

  /// No description provided for @preferencesMinutes.
  ///
  /// In pl, this message translates to:
  /// **'{minutes, plural, one{{minutes} minuta} few{{minutes} minuty} other{{minutes} minut}}'**
  String preferencesMinutes(int minutes);

  /// No description provided for @preferencesMessages.
  ///
  /// In pl, this message translates to:
  /// **'Wiadomości'**
  String get preferencesMessages;

  /// No description provided for @preferencesClock.
  ///
  /// In pl, this message translates to:
  /// **'Format godziny'**
  String get preferencesClock;

  /// No description provided for @preferencesByServer.
  ///
  /// In pl, this message translates to:
  /// **'Domyślnie'**
  String get preferencesByServer;

  /// No description provided for @preferencesClock12.
  ///
  /// In pl, this message translates to:
  /// **'12-godzinny'**
  String get preferencesClock12;

  /// No description provided for @preferencesClock24.
  ///
  /// In pl, this message translates to:
  /// **'24-godzinny'**
  String get preferencesClock24;

  /// No description provided for @preferencesEnter.
  ///
  /// In pl, this message translates to:
  /// **'Enter'**
  String get preferencesEnter;

  /// No description provided for @preferencesEnterNormal.
  ///
  /// In pl, this message translates to:
  /// **'Enter wysyła, Shift+Enter dodaje wiersz'**
  String get preferencesEnterNormal;

  /// No description provided for @preferencesEnterAlternative.
  ///
  /// In pl, this message translates to:
  /// **'Ctrl+Enter wysyła, Enter dodaje wiersz'**
  String get preferencesEnterAlternative;

  /// No description provided for @preferencesEnterDesktop.
  ///
  /// In pl, this message translates to:
  /// **'Enter wysyła tylko na komputerze'**
  String get preferencesEnterDesktop;

  /// No description provided for @preferencesThreadToChannel.
  ///
  /// In pl, this message translates to:
  /// **'Odpowiedź w wątku także na kanale'**
  String get preferencesThreadToChannel;

  /// No description provided for @preferencesThreadToChannelDefault.
  ///
  /// In pl, this message translates to:
  /// **'Tylko pierwsza odpowiedź'**
  String get preferencesThreadToChannelDefault;

  /// No description provided for @preferencesThreadToChannelAlways.
  ///
  /// In pl, this message translates to:
  /// **'Zawsze'**
  String get preferencesThreadToChannelAlways;

  /// No description provided for @preferencesThreadToChannelNever.
  ///
  /// In pl, this message translates to:
  /// **'Nigdy'**
  String get preferencesThreadToChannelNever;

  /// No description provided for @preferencesDisplayAvatars.
  ///
  /// In pl, this message translates to:
  /// **'Awatary przy wiadomościach'**
  String get preferencesDisplayAvatars;

  /// No description provided for @preferencesHideUsernames.
  ///
  /// In pl, this message translates to:
  /// **'Ukryj nazwy użytkowników'**
  String get preferencesHideUsernames;

  /// No description provided for @preferencesHideRoles.
  ///
  /// In pl, this message translates to:
  /// **'Ukryj role'**
  String get preferencesHideRoles;

  /// No description provided for @preferencesUseEmojis.
  ///
  /// In pl, this message translates to:
  /// **'Emoji'**
  String get preferencesUseEmojis;

  /// No description provided for @preferencesAsciiEmoji.
  ///
  /// In pl, this message translates to:
  /// **'Zamieniaj :) na emoji'**
  String get preferencesAsciiEmoji;

  /// No description provided for @preferencesAutoImageLoad.
  ///
  /// In pl, this message translates to:
  /// **'Wczytuj obrazy automatycznie'**
  String get preferencesAutoImageLoad;

  /// No description provided for @preferencesCollapseMedia.
  ///
  /// In pl, this message translates to:
  /// **'Zwijaj multimedia'**
  String get preferencesCollapseMedia;

  /// No description provided for @preferencesMediaDownload.
  ///
  /// In pl, this message translates to:
  /// **'Pobieranie multimediów'**
  String get preferencesMediaDownload;

  /// No description provided for @preferencesMediaAutoDownload.
  ///
  /// In pl, this message translates to:
  /// **'Pobieraj automatycznie'**
  String get preferencesMediaAutoDownload;

  /// No description provided for @preferencesMediaAutoDownloadHint.
  ///
  /// In pl, this message translates to:
  /// **'Obrazy i pierwsze klatki filmów w wiadomościach, na tym urządzeniu. Pozostałe wczytasz dotknięciem.'**
  String get preferencesMediaAutoDownloadHint;

  /// No description provided for @preferencesMediaAlways.
  ///
  /// In pl, this message translates to:
  /// **'Wi‑Fi i dane komórkowe'**
  String get preferencesMediaAlways;

  /// No description provided for @preferencesMediaUnmetered.
  ///
  /// In pl, this message translates to:
  /// **'Tylko Wi‑Fi i sieć przewodowa'**
  String get preferencesMediaUnmetered;

  /// No description provided for @preferencesMediaNever.
  ///
  /// In pl, this message translates to:
  /// **'Nigdy'**
  String get preferencesMediaNever;

  /// No description provided for @preferencesMediaLimit.
  ///
  /// In pl, this message translates to:
  /// **'Największy plik'**
  String get preferencesMediaLimit;

  /// No description provided for @preferencesMediaLimitNone.
  ///
  /// In pl, this message translates to:
  /// **'Bez limitu'**
  String get preferencesMediaLimitNone;

  /// No description provided for @preferencesMediaUpload.
  ///
  /// In pl, this message translates to:
  /// **'Wysyłanie zdjęć i filmów'**
  String get preferencesMediaUpload;

  /// No description provided for @preferencesStripLocation.
  ///
  /// In pl, this message translates to:
  /// **'Usuwaj położenie ze zdjęć i filmów'**
  String get preferencesStripLocation;

  /// No description provided for @preferencesStripLocationHint.
  ///
  /// In pl, this message translates to:
  /// **'Przed wysłaniem aplikacja usuwa z kopii pliku miejsce wykonania (GPS, miasto, kraj). Obraz i pozostałe dane zostają bez zmian. Działa od następnego pliku.'**
  String get preferencesStripLocationHint;

  /// No description provided for @preferencesNotifications.
  ///
  /// In pl, this message translates to:
  /// **'Powiadomienia'**
  String get preferencesNotifications;

  /// No description provided for @preferencesDesktopLevel.
  ///
  /// In pl, this message translates to:
  /// **'Powiadomienia na komputerze'**
  String get preferencesDesktopLevel;

  /// No description provided for @preferencesPushLevel.
  ///
  /// In pl, this message translates to:
  /// **'Powiadomienia na telefonie'**
  String get preferencesPushLevel;

  /// No description provided for @preferencesEmailLevel.
  ///
  /// In pl, this message translates to:
  /// **'Powiadomienia e-mailem'**
  String get preferencesEmailLevel;

  /// No description provided for @preferencesLevelAll.
  ///
  /// In pl, this message translates to:
  /// **'Wszystkie wiadomości'**
  String get preferencesLevelAll;

  /// No description provided for @preferencesLevelMentions.
  ///
  /// In pl, this message translates to:
  /// **'Wzmianki'**
  String get preferencesLevelMentions;

  /// No description provided for @preferencesLevelNothing.
  ///
  /// In pl, this message translates to:
  /// **'Nic'**
  String get preferencesLevelNothing;

  /// No description provided for @preferencesUnreadAlert.
  ///
  /// In pl, this message translates to:
  /// **'Kropka przy nieprzeczytanych'**
  String get preferencesUnreadAlert;

  /// No description provided for @preferencesMuteFocused.
  ///
  /// In pl, this message translates to:
  /// **'Bez dźwięku w otwartej rozmowie'**
  String get preferencesMuteFocused;

  /// No description provided for @preferencesThisDevice.
  ///
  /// In pl, this message translates to:
  /// **'Na tym urządzeniu'**
  String get preferencesThisDevice;

  /// No description provided for @preferencesEnableNotifications.
  ///
  /// In pl, this message translates to:
  /// **'Włącz powiadomienia'**
  String get preferencesEnableNotifications;

  /// No description provided for @preferencesNotificationsDenied.
  ///
  /// In pl, this message translates to:
  /// **'Powiadomienia systemowe są zablokowane w ustawieniach systemu albo przeglądarki.'**
  String get preferencesNotificationsDenied;

  /// No description provided for @preferencesNotificationsUnavailable.
  ///
  /// In pl, this message translates to:
  /// **'Powiadomienia systemowe są niedostępne.'**
  String get preferencesNotificationsUnavailable;

  /// No description provided for @preferencesSystemNotifications.
  ///
  /// In pl, this message translates to:
  /// **'Powiadomienia systemowe'**
  String get preferencesSystemNotifications;

  /// No description provided for @preferencesHideContent.
  ///
  /// In pl, this message translates to:
  /// **'Ukrywaj treść powiadomień'**
  String get preferencesHideContent;

  /// No description provided for @preferencesDeviceSound.
  ///
  /// In pl, this message translates to:
  /// **'Dźwięk powiadomień'**
  String get preferencesDeviceSound;

  /// No description provided for @preferencesCloseToTray.
  ///
  /// In pl, this message translates to:
  /// **'Zamykaj do zasobnika'**
  String get preferencesCloseToTray;

  /// No description provided for @preferencesCloseToTrayHint.
  ///
  /// In pl, this message translates to:
  /// **'Zamknięte okno chowa się do zasobnika, a wiadomości dalej przychodzą. Aplikację kończy „Zakończ” w menu ikony.'**
  String get preferencesCloseToTrayHint;

  /// No description provided for @preferencesStartupSection.
  ///
  /// In pl, this message translates to:
  /// **'Okno i uruchamianie'**
  String get preferencesStartupSection;

  /// No description provided for @preferencesLaunchAtStartup.
  ///
  /// In pl, this message translates to:
  /// **'Uruchamiaj razem z systemem'**
  String get preferencesLaunchAtStartup;

  /// No description provided for @preferencesLaunchAtStartupFailed.
  ///
  /// In pl, this message translates to:
  /// **'Nie udało się zmienić ustawienia systemu.'**
  String get preferencesLaunchAtStartupFailed;

  /// No description provided for @preferencesLaunchAtStartupApproval.
  ///
  /// In pl, this message translates to:
  /// **'System czeka na Twoją zgodę: Ustawienia systemowe → Ogólne → Rzeczy otwierane podczas logowania.'**
  String get preferencesLaunchAtStartupApproval;

  /// No description provided for @preferencesStartInTray.
  ///
  /// In pl, this message translates to:
  /// **'Po uruchomieniu z systemem tylko ikona w zasobniku'**
  String get preferencesStartInTray;

  /// No description provided for @trayNoticeTitle.
  ///
  /// In pl, this message translates to:
  /// **'flutchat działa dalej w zasobniku'**
  String get trayNoticeTitle;

  /// No description provided for @trayNoticeBody.
  ///
  /// In pl, this message translates to:
  /// **'Zamknięte okno schowało się do zasobnika. Możesz to wyłączyć w Preferencjach („Zamykaj do zasobnika”).'**
  String get trayNoticeBody;

  /// No description provided for @preferencesSound.
  ///
  /// In pl, this message translates to:
  /// **'Dźwięk'**
  String get preferencesSound;

  /// No description provided for @preferencesNewMessageSound.
  ///
  /// In pl, this message translates to:
  /// **'Nowa wiadomość'**
  String get preferencesNewMessageSound;

  /// No description provided for @preferencesNewRoomSound.
  ///
  /// In pl, this message translates to:
  /// **'Nowy pokój'**
  String get preferencesNewRoomSound;

  /// No description provided for @preferencesSoundNone.
  ///
  /// In pl, this message translates to:
  /// **'Bez dźwięku'**
  String get preferencesSoundNone;

  /// No description provided for @preferencesVolume.
  ///
  /// In pl, this message translates to:
  /// **'Głośność powiadomień'**
  String get preferencesVolume;

  /// No description provided for @preferencesSidebar.
  ///
  /// In pl, this message translates to:
  /// **'Lista pokoi'**
  String get preferencesSidebar;

  /// No description provided for @statusCustom.
  ///
  /// In pl, this message translates to:
  /// **'Własny status…'**
  String get statusCustom;

  /// No description provided for @statusDialogTitle.
  ///
  /// In pl, this message translates to:
  /// **'Ustaw status'**
  String get statusDialogTitle;

  /// No description provided for @statusPresence.
  ///
  /// In pl, this message translates to:
  /// **'Status'**
  String get statusPresence;

  /// No description provided for @statusText.
  ///
  /// In pl, this message translates to:
  /// **'Opis statusu'**
  String get statusText;

  /// No description provided for @statusTextHint.
  ///
  /// In pl, this message translates to:
  /// **'Możesz używać emoji.'**
  String get statusTextHint;

  /// No description provided for @statusClearAfter.
  ///
  /// In pl, this message translates to:
  /// **'Wyczyść po'**
  String get statusClearAfter;

  /// No description provided for @statusClearAfterHint.
  ///
  /// In pl, this message translates to:
  /// **'Potem wraca status domyślny.'**
  String get statusClearAfterHint;

  /// No description provided for @statusDurationForever.
  ///
  /// In pl, this message translates to:
  /// **'Nie czyść'**
  String get statusDurationForever;

  /// No description provided for @statusDuration30Minutes.
  ///
  /// In pl, this message translates to:
  /// **'30 minutach'**
  String get statusDuration30Minutes;

  /// No description provided for @statusDuration1Hour.
  ///
  /// In pl, this message translates to:
  /// **'1 godzinie'**
  String get statusDuration1Hour;

  /// No description provided for @statusDurationCustom.
  ///
  /// In pl, this message translates to:
  /// **'Wybierz datę i godzinę'**
  String get statusDurationCustom;

  /// No description provided for @statusUntil.
  ///
  /// In pl, this message translates to:
  /// **'do {time}'**
  String statusUntil(String time);

  /// No description provided for @statusSave.
  ///
  /// In pl, this message translates to:
  /// **'Zapisz'**
  String get statusSave;

  /// No description provided for @statusSaveFailed.
  ///
  /// In pl, this message translates to:
  /// **'Nie udało się zmienić statusu.'**
  String get statusSaveFailed;

  /// No description provided for @notificationHiddenContent.
  ///
  /// In pl, this message translates to:
  /// **'Nowa wiadomość'**
  String get notificationHiddenContent;

  /// No description provided for @notificationInvite.
  ///
  /// In pl, this message translates to:
  /// **'{inviter} zaprasza do rozmowy'**
  String notificationInvite(String inviter);

  /// No description provided for @notificationInviteHidden.
  ///
  /// In pl, this message translates to:
  /// **'Nowe zaproszenie do rozmowy'**
  String get notificationInviteHidden;

  /// No description provided for @notificationReply.
  ///
  /// In pl, this message translates to:
  /// **'Odpowiedz'**
  String get notificationReply;

  /// No description provided for @notificationReplyPlaceholder.
  ///
  /// In pl, this message translates to:
  /// **'Napisz odpowiedź…'**
  String get notificationReplyPlaceholder;

  /// No description provided for @notificationOpen.
  ///
  /// In pl, this message translates to:
  /// **'Otwórz'**
  String get notificationOpen;

  /// No description provided for @notificationChannelName.
  ///
  /// In pl, this message translates to:
  /// **'Wiadomości'**
  String get notificationChannelName;

  /// No description provided for @notificationChannelDescription.
  ///
  /// In pl, this message translates to:
  /// **'Nowe wiadomości i wzmianki'**
  String get notificationChannelDescription;

  /// No description provided for @notificationTrayShow.
  ///
  /// In pl, this message translates to:
  /// **'Pokaż'**
  String get notificationTrayShow;

  /// No description provided for @notificationTrayHide.
  ///
  /// In pl, this message translates to:
  /// **'Ukryj'**
  String get notificationTrayHide;

  /// No description provided for @notificationTrayQuit.
  ///
  /// In pl, this message translates to:
  /// **'Zakończ'**
  String get notificationTrayQuit;

  /// No description provided for @notificationTrayStatus.
  ///
  /// In pl, this message translates to:
  /// **'Status'**
  String get notificationTrayStatus;

  /// No description provided for @notificationTrayUnread.
  ///
  /// In pl, this message translates to:
  /// **'Nieprzeczytane: {label}'**
  String notificationTrayUnread(String label);

  /// No description provided for @logout.
  ///
  /// In pl, this message translates to:
  /// **'Wyloguj'**
  String get logout;

  /// No description provided for @logoutConfirmTitle.
  ///
  /// In pl, this message translates to:
  /// **'Wylogować się?'**
  String get logoutConfirmTitle;

  /// No description provided for @logoutConfirmBody.
  ///
  /// In pl, this message translates to:
  /// **'Dane konta zostaną usunięte z tego urządzenia.'**
  String get logoutConfirmBody;

  /// No description provided for @accountTitle.
  ///
  /// In pl, this message translates to:
  /// **'Konto'**
  String get accountTitle;

  /// No description provided for @accountProfile.
  ///
  /// In pl, this message translates to:
  /// **'Profil'**
  String get accountProfile;

  /// No description provided for @accountSecurity.
  ///
  /// In pl, this message translates to:
  /// **'Bezpieczeństwo'**
  String get accountSecurity;

  /// No description provided for @accountLoadFailed.
  ///
  /// In pl, this message translates to:
  /// **'Nie udało się wczytać profilu.'**
  String get accountLoadFailed;

  /// No description provided for @accountSave.
  ///
  /// In pl, this message translates to:
  /// **'Zapisz zmiany'**
  String get accountSave;

  /// No description provided for @accountSaved.
  ///
  /// In pl, this message translates to:
  /// **'Zapisano zmiany.'**
  String get accountSaved;

  /// No description provided for @accountFieldDisabled.
  ///
  /// In pl, this message translates to:
  /// **'Serwer nie pozwala zmieniać tego pola.'**
  String get accountFieldDisabled;

  /// No description provided for @accountTooLong.
  ///
  /// In pl, this message translates to:
  /// **'Najwyżej {count} znaków.'**
  String accountTooLong(int count);

  /// No description provided for @accountRequired.
  ///
  /// In pl, this message translates to:
  /// **'Pole wymagane.'**
  String get accountRequired;

  /// No description provided for @accountUnsavedTitle.
  ///
  /// In pl, this message translates to:
  /// **'Niezapisane zmiany'**
  String get accountUnsavedTitle;

  /// No description provided for @accountUnsavedBody.
  ///
  /// In pl, this message translates to:
  /// **'Zmiany na tej stronie nie zostały zapisane i zostaną utracone.'**
  String get accountUnsavedBody;

  /// No description provided for @accountUnsavedDiscard.
  ///
  /// In pl, this message translates to:
  /// **'Odrzuć zmiany'**
  String get accountUnsavedDiscard;

  /// No description provided for @accountUnsavedStay.
  ///
  /// In pl, this message translates to:
  /// **'Wróć do edycji'**
  String get accountUnsavedStay;

  /// No description provided for @accountAvatar.
  ///
  /// In pl, this message translates to:
  /// **'Zdjęcie profilowe'**
  String get accountAvatar;

  /// No description provided for @accountAvatarNew.
  ///
  /// In pl, this message translates to:
  /// **'Nowe zdjęcie profilowe (podgląd)'**
  String get accountAvatarNew;

  /// No description provided for @accountAvatarReset.
  ///
  /// In pl, this message translates to:
  /// **'Przywróć domyślny awatar'**
  String get accountAvatarReset;

  /// No description provided for @accountAvatarUpload.
  ///
  /// In pl, this message translates to:
  /// **'Wgraj zdjęcie'**
  String get accountAvatarUpload;

  /// No description provided for @accountAvatarSuggestion.
  ///
  /// In pl, this message translates to:
  /// **'Awatar z {service}'**
  String accountAvatarSuggestion(String service);

  /// No description provided for @accountAvatarUrl.
  ///
  /// In pl, this message translates to:
  /// **'Użyj adresu URL jako awatara'**
  String get accountAvatarUrl;

  /// No description provided for @accountAvatarUrlAdd.
  ///
  /// In pl, this message translates to:
  /// **'Dodaj adres'**
  String get accountAvatarUrlAdd;

  /// No description provided for @accountAvatarInvalidUrl.
  ///
  /// In pl, this message translates to:
  /// **'Nieprawidłowy adres obrazu.'**
  String get accountAvatarInvalidUrl;

  /// No description provided for @accountAvatarDiscard.
  ///
  /// In pl, this message translates to:
  /// **'Anuluj zmianę awatara'**
  String get accountAvatarDiscard;

  /// No description provided for @accountAvatarDisabled.
  ///
  /// In pl, this message translates to:
  /// **'Serwer nie pozwala zmieniać awatara.'**
  String get accountAvatarDisabled;

  /// No description provided for @accountName.
  ///
  /// In pl, this message translates to:
  /// **'Imię i nazwisko'**
  String get accountName;

  /// No description provided for @accountUsername.
  ///
  /// In pl, this message translates to:
  /// **'Nazwa użytkownika'**
  String get accountUsername;

  /// No description provided for @accountUsernameChecking.
  ///
  /// In pl, this message translates to:
  /// **'Sprawdzanie…'**
  String get accountUsernameChecking;

  /// No description provided for @accountUsernameAvailable.
  ///
  /// In pl, this message translates to:
  /// **'Nazwa dostępna.'**
  String get accountUsernameAvailable;

  /// No description provided for @accountUsernameTaken.
  ///
  /// In pl, this message translates to:
  /// **'Ta nazwa jest zajęta.'**
  String get accountUsernameTaken;

  /// No description provided for @accountUsernameInvalid.
  ///
  /// In pl, this message translates to:
  /// **'Nazwa zawiera niedozwolone znaki.'**
  String get accountUsernameInvalid;

  /// No description provided for @accountUsernameBlocked.
  ///
  /// In pl, this message translates to:
  /// **'Ta nazwa jest zablokowana.'**
  String get accountUsernameBlocked;

  /// No description provided for @accountNickname.
  ///
  /// In pl, this message translates to:
  /// **'Pseudonim'**
  String get accountNickname;

  /// No description provided for @accountBio.
  ///
  /// In pl, this message translates to:
  /// **'O mnie'**
  String get accountBio;

  /// No description provided for @accountEmail.
  ///
  /// In pl, this message translates to:
  /// **'E-mail'**
  String get accountEmail;

  /// No description provided for @accountEmailVerified.
  ///
  /// In pl, this message translates to:
  /// **'Adres potwierdzony'**
  String get accountEmailVerified;

  /// No description provided for @accountEmailNotVerified.
  ///
  /// In pl, this message translates to:
  /// **'Adres niepotwierdzony'**
  String get accountEmailNotVerified;

  /// No description provided for @accountEmailInvalid.
  ///
  /// In pl, this message translates to:
  /// **'Nieprawidłowy adres e-mail.'**
  String get accountEmailInvalid;

  /// No description provided for @accountEmailResend.
  ///
  /// In pl, this message translates to:
  /// **'Wyślij ponownie link potwierdzający'**
  String get accountEmailResend;

  /// No description provided for @accountEmailSent.
  ///
  /// In pl, this message translates to:
  /// **'Wysłano link potwierdzający.'**
  String get accountEmailSent;

  /// No description provided for @accountCustomTooShort.
  ///
  /// In pl, this message translates to:
  /// **'Co najmniej {count} znaków.'**
  String accountCustomTooShort(int count);

  /// No description provided for @accountCustomChoose.
  ///
  /// In pl, this message translates to:
  /// **'Wybierz jedną z opcji.'**
  String get accountCustomChoose;

  /// No description provided for @accountErrorIdentity.
  ///
  /// In pl, this message translates to:
  /// **'Nie można użyć tej nazwy.'**
  String get accountErrorIdentity;

  /// No description provided for @accountErrorEmailUnavailable.
  ///
  /// In pl, this message translates to:
  /// **'Ten adres jest już używany.'**
  String get accountErrorEmailUnavailable;

  /// No description provided for @accountErrorSamePassword.
  ///
  /// In pl, this message translates to:
  /// **'Nowe hasło musi być inne niż obecne.'**
  String get accountErrorSamePassword;

  /// No description provided for @accountErrorPasswordHistory.
  ///
  /// In pl, this message translates to:
  /// **'To hasło było już używane. Wybierz inne.'**
  String get accountErrorPasswordHistory;

  /// No description provided for @accountErrorPasswordPolicy.
  ///
  /// In pl, this message translates to:
  /// **'Hasło nie spełnia zasad serwera.'**
  String get accountErrorPasswordPolicy;

  /// No description provided for @accountLogoutOthers.
  ///
  /// In pl, this message translates to:
  /// **'Wyloguj z innych miejsc'**
  String get accountLogoutOthers;

  /// No description provided for @accountLogoutOthersDone.
  ///
  /// In pl, this message translates to:
  /// **'Wylogowano z innych miejsc.'**
  String get accountLogoutOthersDone;

  /// No description provided for @accountDelete.
  ///
  /// In pl, this message translates to:
  /// **'Usuń moje konto'**
  String get accountDelete;

  /// No description provided for @accountDeleteTitle.
  ///
  /// In pl, this message translates to:
  /// **'Usunąć konto?'**
  String get accountDeleteTitle;

  /// No description provided for @accountDeletePassword.
  ///
  /// In pl, this message translates to:
  /// **'Podaj hasło, aby usunąć konto'**
  String get accountDeletePassword;

  /// No description provided for @accountDeleteUsername.
  ///
  /// In pl, this message translates to:
  /// **'Podaj nazwę użytkownika, aby usunąć konto'**
  String get accountDeleteUsername;

  /// No description provided for @accountDeleteWarningDelete.
  ///
  /// In pl, this message translates to:
  /// **'Konto i wszystkie Twoje wiadomości zostaną usunięte. Tej operacji nie można cofnąć.'**
  String get accountDeleteWarningDelete;

  /// No description provided for @accountDeleteWarningKeep.
  ///
  /// In pl, this message translates to:
  /// **'Konto zostanie usunięte, ale Twoje wiadomości pozostaną widoczne. Tej operacji nie można cofnąć.'**
  String get accountDeleteWarningKeep;

  /// No description provided for @accountDeleteWarningUnlink.
  ///
  /// In pl, this message translates to:
  /// **'Konto zostanie usunięte, a z Twoich wiadomości zniknie nazwa autora. Tej operacji nie można cofnąć.'**
  String get accountDeleteWarningUnlink;

  /// No description provided for @accountDeleteNotStarted.
  ///
  /// In pl, this message translates to:
  /// **'Trwa wylogowanie, więc konta nie usunięto.'**
  String get accountDeleteNotStarted;

  /// No description provided for @accountDeleteConfirm.
  ///
  /// In pl, this message translates to:
  /// **'Usuń konto'**
  String get accountDeleteConfirm;

  /// No description provided for @accountDeleteInvalidPassword.
  ///
  /// In pl, this message translates to:
  /// **'Nieprawidłowe hasło.'**
  String get accountDeleteInvalidPassword;

  /// No description provided for @accountDeleteInvalidUsername.
  ///
  /// In pl, this message translates to:
  /// **'Nieprawidłowa nazwa użytkownika.'**
  String get accountDeleteInvalidUsername;

  /// No description provided for @accountDeleteOwnerTitle.
  ///
  /// In pl, this message translates to:
  /// **'Jesteś jedynym właścicielem pokoi'**
  String get accountDeleteOwnerTitle;

  /// No description provided for @accountDeleteChangeOwner.
  ///
  /// In pl, this message translates to:
  /// **'Nowy właściciel zostanie przydzielony automatycznie w pokojach: {rooms}.'**
  String accountDeleteChangeOwner(String rooms);

  /// No description provided for @accountDeleteRemoved.
  ///
  /// In pl, this message translates to:
  /// **'Puste pokoje zostaną usunięte: {rooms}.'**
  String accountDeleteRemoved(String rooms);

  /// No description provided for @accountPassword.
  ///
  /// In pl, this message translates to:
  /// **'Hasło'**
  String get accountPassword;

  /// No description provided for @accountNewPassword.
  ///
  /// In pl, this message translates to:
  /// **'Nowe hasło'**
  String get accountNewPassword;

  /// No description provided for @accountConfirmPassword.
  ///
  /// In pl, this message translates to:
  /// **'Powtórz hasło'**
  String get accountConfirmPassword;

  /// No description provided for @accountPasswordsDiffer.
  ///
  /// In pl, this message translates to:
  /// **'Hasła się różnią.'**
  String get accountPasswordsDiffer;

  /// No description provided for @accountPasswordRules.
  ///
  /// In pl, this message translates to:
  /// **'Hasło musi spełniać zasady:'**
  String get accountPasswordRules;

  /// No description provided for @accountRuleMinLength.
  ///
  /// In pl, this message translates to:
  /// **'co najmniej {count} znaków'**
  String accountRuleMinLength(int count);

  /// No description provided for @accountRuleMaxLength.
  ///
  /// In pl, this message translates to:
  /// **'najwyżej {count} znaków'**
  String accountRuleMaxLength(int count);

  /// No description provided for @accountRuleRepeating.
  ///
  /// In pl, this message translates to:
  /// **'najwyżej {count} takie same znaki z rzędu'**
  String accountRuleRepeating(int count);

  /// No description provided for @accountRuleLowercase.
  ///
  /// In pl, this message translates to:
  /// **'mała litera'**
  String get accountRuleLowercase;

  /// No description provided for @accountRuleUppercase.
  ///
  /// In pl, this message translates to:
  /// **'wielka litera'**
  String get accountRuleUppercase;

  /// No description provided for @accountRuleNumber.
  ///
  /// In pl, this message translates to:
  /// **'cyfra'**
  String get accountRuleNumber;

  /// No description provided for @accountRuleSpecial.
  ///
  /// In pl, this message translates to:
  /// **'znak specjalny'**
  String get accountRuleSpecial;

  /// No description provided for @accountRuleMet.
  ///
  /// In pl, this message translates to:
  /// **'{rule}: spełniona'**
  String accountRuleMet(String rule);

  /// No description provided for @accountRuleUnmet.
  ///
  /// In pl, this message translates to:
  /// **'{rule}: niespełniona'**
  String accountRuleUnmet(String rule);

  /// No description provided for @accountPasswordChanged.
  ///
  /// In pl, this message translates to:
  /// **'Hasło zostało zmienione.'**
  String get accountPasswordChanged;

  /// No description provided for @accountPasswordDisabled.
  ///
  /// In pl, this message translates to:
  /// **'Serwer nie pozwala zmieniać hasła.'**
  String get accountPasswordDisabled;

  /// No description provided for @accountTotp.
  ///
  /// In pl, this message translates to:
  /// **'Weryfikacja dwuetapowa przez aplikację (TOTP)'**
  String get accountTotp;

  /// No description provided for @accountTotpScan.
  ///
  /// In pl, this message translates to:
  /// **'Zeskanuj kod QR w aplikacji uwierzytelniającej, np. Google Authenticator albo Authy.'**
  String get accountTotpScan;

  /// No description provided for @accountTotpQr.
  ///
  /// In pl, this message translates to:
  /// **'Kod QR do aplikacji uwierzytelniającej'**
  String get accountTotpQr;

  /// No description provided for @accountTotpManual.
  ///
  /// In pl, this message translates to:
  /// **'Jeśli nie możesz zeskanować kodu, wpisz w aplikacji ten klucz:'**
  String get accountTotpManual;

  /// No description provided for @accountTotpCopyKey.
  ///
  /// In pl, this message translates to:
  /// **'Kopiuj klucz'**
  String get accountTotpCopyKey;

  /// No description provided for @accountTotpCopyLink.
  ///
  /// In pl, this message translates to:
  /// **'Kopiuj adres otpauth'**
  String get accountTotpCopyLink;

  /// No description provided for @accountTotpCode.
  ///
  /// In pl, this message translates to:
  /// **'Kod z aplikacji'**
  String get accountTotpCode;

  /// No description provided for @accountTotpOtherSessions.
  ///
  /// In pl, this message translates to:
  /// **'Po włączeniu pozostałe urządzenia zostaną wylogowane.'**
  String get accountTotpOtherSessions;

  /// No description provided for @accountTotpEnabled.
  ///
  /// In pl, this message translates to:
  /// **'Weryfikacja dwuetapowa włączona.'**
  String get accountTotpEnabled;

  /// No description provided for @accountTotpDisabled.
  ///
  /// In pl, this message translates to:
  /// **'Weryfikacja dwuetapowa wyłączona.'**
  String get accountTotpDisabled;

  /// No description provided for @accountTotpDisableTitle.
  ///
  /// In pl, this message translates to:
  /// **'Wyłączyć weryfikację przez aplikację?'**
  String get accountTotpDisableTitle;

  /// No description provided for @accountTotpCodeHint.
  ///
  /// In pl, this message translates to:
  /// **'Podaj kod z aplikacji albo kod zapasowy.'**
  String get accountTotpCodeHint;

  /// No description provided for @accountBackupCodes.
  ///
  /// In pl, this message translates to:
  /// **'Kody zapasowe'**
  String get accountBackupCodes;

  /// No description provided for @accountBackupCodesRemaining.
  ///
  /// In pl, this message translates to:
  /// **'{count, plural, =0{Nie masz już kodów zapasowych.} one{Został {count} kod.} few{Zostały {count} kody.} many{Zostało {count} kodów.} other{Zostało {count} kodu.}}'**
  String accountBackupCodesRemaining(int count);

  /// No description provided for @accountBackupCodesRegenerate.
  ///
  /// In pl, this message translates to:
  /// **'Wygeneruj nowe kody'**
  String get accountBackupCodesRegenerate;

  /// No description provided for @accountBackupCodesRegenerateHint.
  ///
  /// In pl, this message translates to:
  /// **'Podaj kod z aplikacji. Dotychczasowe kody przestaną działać.'**
  String get accountBackupCodesRegenerateHint;

  /// No description provided for @accountBackupCodesOnce.
  ///
  /// In pl, this message translates to:
  /// **'Zapisz te kody w bezpiecznym miejscu. Każdy działa jeden raz, gdy nie masz dostępu do aplikacji. Nie zobaczysz ich ponownie.'**
  String get accountBackupCodesOnce;

  /// No description provided for @accountBackupCodesCopy.
  ///
  /// In pl, this message translates to:
  /// **'Kopiuj kody'**
  String get accountBackupCodesCopy;

  /// No description provided for @accountBackupCodesCopied.
  ///
  /// In pl, this message translates to:
  /// **'Skopiowano kody.'**
  String get accountBackupCodesCopied;

  /// No description provided for @accountBackupCodesDone.
  ///
  /// In pl, this message translates to:
  /// **'Zapisałem kody'**
  String get accountBackupCodesDone;

  /// No description provided for @accountEmailTwoFactor.
  ///
  /// In pl, this message translates to:
  /// **'Weryfikacja dwuetapowa przez e-mail'**
  String get accountEmailTwoFactor;

  /// No description provided for @accountEmailTwoFactorNeedsVerified.
  ///
  /// In pl, this message translates to:
  /// **'Najpierw potwierdź adres e-mail w profilu.'**
  String get accountEmailTwoFactorNeedsVerified;

  /// No description provided for @accountCopied.
  ///
  /// In pl, this message translates to:
  /// **'Skopiowano.'**
  String get accountCopied;

  /// No description provided for @sysUserJoined.
  ///
  /// In pl, this message translates to:
  /// **'{user} dołącza do kanału'**
  String sysUserJoined(String user);

  /// No description provided for @sysUserLeft.
  ///
  /// In pl, this message translates to:
  /// **'{user} opuszcza kanał'**
  String sysUserLeft(String user);

  /// No description provided for @sysUserJoinedConversation.
  ///
  /// In pl, this message translates to:
  /// **'{user} dołącza do rozmowy'**
  String sysUserJoinedConversation(String user);

  /// No description provided for @sysUserJoinedTeam.
  ///
  /// In pl, this message translates to:
  /// **'{user} dołącza do zespołu'**
  String sysUserJoinedTeam(String user);

  /// No description provided for @sysUserLeftTeam.
  ///
  /// In pl, this message translates to:
  /// **'{user} opuszcza zespół'**
  String sysUserLeftTeam(String user);

  /// No description provided for @sysUserAdded.
  ///
  /// In pl, this message translates to:
  /// **'{user} dodaje {target}'**
  String sysUserAdded(String user, String target);

  /// No description provided for @sysUserInvited.
  ///
  /// In pl, this message translates to:
  /// **'{user} zaprasza {target} do pokoju'**
  String sysUserInvited(String user, String target);

  /// No description provided for @sysUserRejectedInvitation.
  ///
  /// In pl, this message translates to:
  /// **'{user} odrzuca zaproszenie do pokoju'**
  String sysUserRejectedInvitation(String user);

  /// No description provided for @sysUserRemoved.
  ///
  /// In pl, this message translates to:
  /// **'{user} usuwa {target}'**
  String sysUserRemoved(String user, String target);

  /// No description provided for @sysRoomRenamed.
  ///
  /// In pl, this message translates to:
  /// **'{user} zmienia nazwę pokoju na {name}'**
  String sysRoomRenamed(String user, String name);

  /// No description provided for @sysWelcome.
  ///
  /// In pl, this message translates to:
  /// **'Witamy, {user}.'**
  String sysWelcome(String user);

  /// No description provided for @sysMessageRemoved.
  ///
  /// In pl, this message translates to:
  /// **'Wiadomość usunięta'**
  String get sysMessageRemoved;

  /// No description provided for @sysUserAddedToTeam.
  ///
  /// In pl, this message translates to:
  /// **'{user} dodaje @{target} do zespołu'**
  String sysUserAddedToTeam(String user, String target);

  /// No description provided for @sysUserRemovedFromTeam.
  ///
  /// In pl, this message translates to:
  /// **'{user} usuwa @{target} z zespołu'**
  String sysUserRemovedFromTeam(String user, String target);

  /// No description provided for @sysRoomConvertedToTeam.
  ///
  /// In pl, this message translates to:
  /// **'{user} zmienia #{room} w zespół'**
  String sysRoomConvertedToTeam(String user, String room);

  /// No description provided for @sysRoomConvertedToChannel.
  ///
  /// In pl, this message translates to:
  /// **'{user} zmienia #{room} w kanał'**
  String sysRoomConvertedToChannel(String user, String room);

  /// No description provided for @sysRoomRemovedFromTeam.
  ///
  /// In pl, this message translates to:
  /// **'{user} usuwa #{room} z zespołu'**
  String sysRoomRemovedFromTeam(String user, String room);

  /// No description provided for @sysRoomDeletedFromTeam.
  ///
  /// In pl, this message translates to:
  /// **'{user} usuwa pokój #{room}'**
  String sysRoomDeletedFromTeam(String user, String room);

  /// No description provided for @sysRoomAddedToTeam.
  ///
  /// In pl, this message translates to:
  /// **'{user} dodaje #{room} do zespołu'**
  String sysRoomAddedToTeam(String user, String room);

  /// No description provided for @sysUserMuted.
  ///
  /// In pl, this message translates to:
  /// **'{user} wycisza {target}'**
  String sysUserMuted(String user, String target);

  /// No description provided for @sysUserUnmuted.
  ///
  /// In pl, this message translates to:
  /// **'{user} cofa wyciszenie {target}'**
  String sysUserUnmuted(String user, String target);

  /// No description provided for @sysUserBanned.
  ///
  /// In pl, this message translates to:
  /// **'{user} wyklucza {target} z pokoju'**
  String sysUserBanned(String user, String target);

  /// No description provided for @sysUserUnbanned.
  ///
  /// In pl, this message translates to:
  /// **'{user} cofa wykluczenie {target}'**
  String sysUserUnbanned(String user, String target);

  /// No description provided for @sysRoleAdded.
  ///
  /// In pl, this message translates to:
  /// **'{user} nadaje {target} rolę: {role}'**
  String sysRoleAdded(String user, String target, String role);

  /// No description provided for @sysRoleRemoved.
  ///
  /// In pl, this message translates to:
  /// **'{user} odbiera {target} rolę: {role}'**
  String sysRoleRemoved(String user, String target, String role);

  /// No description provided for @sysRoleAddedUnknown.
  ///
  /// In pl, this message translates to:
  /// **'{user} nadaje nową rolę: {target}'**
  String sysRoleAddedUnknown(String user, String target);

  /// No description provided for @sysRoleRemovedUnknown.
  ///
  /// In pl, this message translates to:
  /// **'{user} odbiera rolę: {target}'**
  String sysRoleRemovedUnknown(String user, String target);

  /// No description provided for @roleOwner.
  ///
  /// In pl, this message translates to:
  /// **'właściciel'**
  String get roleOwner;

  /// No description provided for @roleModerator.
  ///
  /// In pl, this message translates to:
  /// **'moderator'**
  String get roleModerator;

  /// No description provided for @roleLeader.
  ///
  /// In pl, this message translates to:
  /// **'lider'**
  String get roleLeader;

  /// No description provided for @sysRoomArchived.
  ///
  /// In pl, this message translates to:
  /// **'{user} archiwizuje pokój'**
  String sysRoomArchived(String user);

  /// No description provided for @sysRoomUnarchived.
  ///
  /// In pl, this message translates to:
  /// **'{user} przywraca pokój z archiwum'**
  String sysRoomUnarchived(String user);

  /// No description provided for @sysRoomSetReadOnly.
  ///
  /// In pl, this message translates to:
  /// **'{user} ustawia pokój tylko do odczytu'**
  String sysRoomSetReadOnly(String user);

  /// No description provided for @sysRoomRemovedReadOnly.
  ///
  /// In pl, this message translates to:
  /// **'{user} wyłącza tryb tylko do odczytu'**
  String sysRoomRemovedReadOnly(String user);

  /// No description provided for @sysRoomAllowedReacting.
  ///
  /// In pl, this message translates to:
  /// **'{user} zezwala na reakcje'**
  String sysRoomAllowedReacting(String user);

  /// No description provided for @sysRoomDisallowedReacting.
  ///
  /// In pl, this message translates to:
  /// **'{user} wyłącza reakcje'**
  String sysRoomDisallowedReacting(String user);

  /// No description provided for @sysRoomTypeChanged.
  ///
  /// In pl, this message translates to:
  /// **'{user} zmienia typ pokoju na {type}'**
  String sysRoomTypeChanged(String user, String type);

  /// No description provided for @sysRoomTypeChangedUnknown.
  ///
  /// In pl, this message translates to:
  /// **'{user} zmienia typ pokoju'**
  String sysRoomTypeChangedUnknown(String user);

  /// No description provided for @sysRoomTypePublic.
  ///
  /// In pl, this message translates to:
  /// **'publiczny'**
  String get sysRoomTypePublic;

  /// No description provided for @sysRoomTypePrivate.
  ///
  /// In pl, this message translates to:
  /// **'prywatny'**
  String get sysRoomTypePrivate;

  /// No description provided for @sysRoomTopicChanged.
  ///
  /// In pl, this message translates to:
  /// **'{user} zmienia temat pokoju na: {topic}'**
  String sysRoomTopicChanged(String user, String topic);

  /// No description provided for @sysRoomDescriptionChanged.
  ///
  /// In pl, this message translates to:
  /// **'{user} zmienia opis pokoju na: {description}'**
  String sysRoomDescriptionChanged(String user, String description);

  /// No description provided for @sysRoomAnnouncementChanged.
  ///
  /// In pl, this message translates to:
  /// **'{user} zmienia ogłoszenie pokoju na: {announcement}'**
  String sysRoomAnnouncementChanged(String user, String announcement);

  /// No description provided for @sysNone.
  ///
  /// In pl, this message translates to:
  /// **'(brak)'**
  String get sysNone;

  /// No description provided for @sysRoomAvatarChanged.
  ///
  /// In pl, this message translates to:
  /// **'{user} zmienia awatar pokoju'**
  String sysRoomAvatarChanged(String user);

  /// No description provided for @sysE2eEnabled.
  ///
  /// In pl, this message translates to:
  /// **'{user} włącza szyfrowanie E2E w tym pokoju'**
  String sysE2eEnabled(String user);

  /// No description provided for @sysE2eDisabled.
  ///
  /// In pl, this message translates to:
  /// **'{user} wyłącza szyfrowanie E2E w tym pokoju'**
  String sysE2eDisabled(String user);

  /// No description provided for @sysMessagePinned.
  ///
  /// In pl, this message translates to:
  /// **'{user} przypina wiadomość'**
  String sysMessagePinned(String user);

  /// No description provided for @sysDiscussionCreated.
  ///
  /// In pl, this message translates to:
  /// **'{user} rozpoczyna dyskusję: {name}'**
  String sysDiscussionCreated(String user, String name);

  /// No description provided for @sysDiscussionCreatedUnnamed.
  ///
  /// In pl, this message translates to:
  /// **'{user} rozpoczyna dyskusję'**
  String sysDiscussionCreatedUnnamed(String user);

  /// No description provided for @sysVideoConference.
  ///
  /// In pl, this message translates to:
  /// **'{user} rozpoczyna konferencję wideo'**
  String sysVideoConference(String user);

  /// No description provided for @sysEncrypted.
  ///
  /// In pl, this message translates to:
  /// **'Zaszyfrowana wiadomość'**
  String get sysEncrypted;

  /// No description provided for @sysAbacRemovedUser.
  ///
  /// In pl, this message translates to:
  /// **'Reguły ABAC usuwają {user} z pokoju'**
  String sysAbacRemovedUser(String user);

  /// No description provided for @sysAbacRemovedUsers.
  ///
  /// In pl, this message translates to:
  /// **'{user} zmienia atrybuty pokoju; reguły ABAC usuwają {count, plural, one{{count} osobę} few{{count} osoby} many{{count} osób} other{{count} osoby}}'**
  String sysAbacRemovedUsers(String user, int count);

  /// No description provided for @sysLivechatStarted.
  ///
  /// In pl, this message translates to:
  /// **'Czat rozpoczęty'**
  String get sysLivechatStarted;

  /// No description provided for @sysLivechatClosed.
  ///
  /// In pl, this message translates to:
  /// **'Rozmowa zamknięta'**
  String get sysLivechatClosed;

  /// No description provided for @sysLivechatClosedComment.
  ///
  /// In pl, this message translates to:
  /// **'Rozmowa zamknięta: {comment}'**
  String sysLivechatClosedComment(String comment);

  /// No description provided for @sysLivechatVideoCall.
  ///
  /// In pl, this message translates to:
  /// **'Nowe żądanie połączenia wideo'**
  String get sysLivechatVideoCall;

  /// No description provided for @sysLivechatNavigation.
  ///
  /// In pl, this message translates to:
  /// **'Nowa nawigacja odwiedzającego'**
  String get sysLivechatNavigation;

  /// No description provided for @sysLivechatTransfer.
  ///
  /// In pl, this message translates to:
  /// **'Rozmowa przekazana'**
  String get sysLivechatTransfer;

  /// No description provided for @sysLivechatTranscript.
  ///
  /// In pl, this message translates to:
  /// **'Wysłano transkrypcję czatu'**
  String get sysLivechatTranscript;

  /// No description provided for @sysOmnichannelOnHold.
  ///
  /// In pl, this message translates to:
  /// **'Czat zawieszony'**
  String get sysOmnichannelOnHold;

  /// No description provided for @sysOmnichannelResumed.
  ///
  /// In pl, this message translates to:
  /// **'Czat wznowiony'**
  String get sysOmnichannelResumed;

  /// No description provided for @sysOmnichannelPriority.
  ///
  /// In pl, this message translates to:
  /// **'Zmieniono priorytet'**
  String get sysOmnichannelPriority;

  /// No description provided for @sysOmnichannelSla.
  ///
  /// In pl, this message translates to:
  /// **'Zmieniono zasady SLA'**
  String get sysOmnichannelSla;

  /// No description provided for @sysUnknown.
  ///
  /// In pl, this message translates to:
  /// **'Wiadomość systemowa'**
  String get sysUnknown;

  /// No description provided for @dateToday.
  ///
  /// In pl, this message translates to:
  /// **'Dzisiaj'**
  String get dateToday;

  /// No description provided for @dateYesterday.
  ///
  /// In pl, this message translates to:
  /// **'Wczoraj'**
  String get dateYesterday;

  /// No description provided for @messageEdited.
  ///
  /// In pl, this message translates to:
  /// **'edytowano'**
  String get messageEdited;

  /// No description provided for @messageEditedToday.
  ///
  /// In pl, this message translates to:
  /// **'Edytowano dzisiaj o {time}'**
  String messageEditedToday(String time);

  /// No description provided for @messageEditedYesterday.
  ///
  /// In pl, this message translates to:
  /// **'Edytowano wczoraj o {time}'**
  String messageEditedYesterday(String time);

  /// No description provided for @messageEditedOn.
  ///
  /// In pl, this message translates to:
  /// **'Edytowano {date} o {time}'**
  String messageEditedOn(String date, String time);

  /// No description provided for @messageEditedBy.
  ///
  /// In pl, this message translates to:
  /// **'{edited} przez {user}'**
  String messageEditedBy(String edited, String user);

  /// No description provided for @relativeTimeAgo.
  ///
  /// In pl, this message translates to:
  /// **'{time} temu'**
  String relativeTimeAgo(String time);

  /// No description provided for @relativeTimeIn.
  ///
  /// In pl, this message translates to:
  /// **'za {time}'**
  String relativeTimeIn(String time);

  /// No description provided for @relativeTimeSeconds.
  ///
  /// In pl, this message translates to:
  /// **'{count, plural, one{{count} sekundę} few{{count} sekundy} many{{count} sekund} other{{count} sekundy}}'**
  String relativeTimeSeconds(int count);

  /// No description provided for @relativeTimeMinutes.
  ///
  /// In pl, this message translates to:
  /// **'{count, plural, one{{count} minutę} few{{count} minuty} many{{count} minut} other{{count} minuty}}'**
  String relativeTimeMinutes(int count);

  /// No description provided for @relativeTimeHours.
  ///
  /// In pl, this message translates to:
  /// **'{count, plural, one{{count} godzinę} few{{count} godziny} many{{count} godzin} other{{count} godziny}}'**
  String relativeTimeHours(int count);

  /// No description provided for @relativeTimeDays.
  ///
  /// In pl, this message translates to:
  /// **'{count, plural, one{{count} dzień} other{{count} dni}}'**
  String relativeTimeDays(int count);

  /// No description provided for @relativeTimeMonths.
  ///
  /// In pl, this message translates to:
  /// **'{count, plural, one{{count} miesiąc} few{{count} miesiące} many{{count} miesięcy} other{{count} miesiąca}}'**
  String relativeTimeMonths(int count);

  /// No description provided for @relativeTimeYears.
  ///
  /// In pl, this message translates to:
  /// **'{count, plural, one{{count} rok} few{{count} lata} many{{count} lat} other{{count} roku}}'**
  String relativeTimeYears(int count);

  /// No description provided for @messageTileAddReaction.
  ///
  /// In pl, this message translates to:
  /// **'Dodaj reakcję'**
  String get messageTileAddReaction;

  /// No description provided for @messageTileQuote.
  ///
  /// In pl, this message translates to:
  /// **'Cytuj'**
  String get messageTileQuote;

  /// No description provided for @messageTileReplyInThread.
  ///
  /// In pl, this message translates to:
  /// **'Odpowiedz w wątku'**
  String get messageTileReplyInThread;

  /// No description provided for @messageTileThreadOrigin.
  ///
  /// In pl, this message translates to:
  /// **'Odpowiedź w wątku'**
  String get messageTileThreadOrigin;

  /// No description provided for @messageTileThreadOriginOf.
  ///
  /// In pl, this message translates to:
  /// **'Odpowiedź w wątku: {text}'**
  String messageTileThreadOriginOf(String text);

  /// No description provided for @messageTileReply.
  ///
  /// In pl, this message translates to:
  /// **'Odpowiedz'**
  String get messageTileReply;

  /// No description provided for @messageTileForward.
  ///
  /// In pl, this message translates to:
  /// **'Przekaż'**
  String get messageTileForward;

  /// No description provided for @messageTileMore.
  ///
  /// In pl, this message translates to:
  /// **'Więcej'**
  String get messageTileMore;

  /// No description provided for @messageTileNotSent.
  ///
  /// In pl, this message translates to:
  /// **'Nie wysłano'**
  String get messageTileNotSent;

  /// No description provided for @messageTileWaiting.
  ///
  /// In pl, this message translates to:
  /// **'Czeka na sieć'**
  String get messageTileWaiting;

  /// No description provided for @messageTileRetry.
  ///
  /// In pl, this message translates to:
  /// **'Ponów'**
  String get messageTileRetry;

  /// No description provided for @messageTileDelete.
  ///
  /// In pl, this message translates to:
  /// **'Usuń'**
  String get messageTileDelete;

  /// No description provided for @messageTilePinned.
  ///
  /// In pl, this message translates to:
  /// **'Przypięta'**
  String get messageTilePinned;

  /// No description provided for @messageTileStarred.
  ///
  /// In pl, this message translates to:
  /// **'Oznaczona gwiazdką'**
  String get messageTileStarred;

  /// No description provided for @messageTileArchived.
  ///
  /// In pl, this message translates to:
  /// **'Tylko na tym urządzeniu: serwer usunął ją po terminie przechowywania'**
  String get messageTileArchived;

  /// No description provided for @messageTileKeptFiles.
  ///
  /// In pl, this message translates to:
  /// **'Plik tylko na tym urządzeniu: serwer usunął go po terminie przechowywania'**
  String get messageTileKeptFiles;

  /// No description provided for @messageTileUnread.
  ///
  /// In pl, this message translates to:
  /// **'Nieprzeczytane wiadomości'**
  String get messageTileUnread;

  /// No description provided for @messageMenuLabel.
  ///
  /// In pl, this message translates to:
  /// **'Akcje wiadomości'**
  String get messageMenuLabel;

  /// No description provided for @messageMenuQuickReactions.
  ///
  /// In pl, this message translates to:
  /// **'Szybkie reakcje'**
  String get messageMenuQuickReactions;

  /// No description provided for @messageMenuOtherReaction.
  ///
  /// In pl, this message translates to:
  /// **'Inna reakcja…'**
  String get messageMenuOtherReaction;

  /// No description provided for @messageMenuEdit.
  ///
  /// In pl, this message translates to:
  /// **'Edytuj'**
  String get messageMenuEdit;

  /// No description provided for @messageMenuCopyText.
  ///
  /// In pl, this message translates to:
  /// **'Kopiuj tekst'**
  String get messageMenuCopyText;

  /// No description provided for @messageMenuCopyLink.
  ///
  /// In pl, this message translates to:
  /// **'Kopiuj link'**
  String get messageMenuCopyLink;

  /// No description provided for @messageMenuCopied.
  ///
  /// In pl, this message translates to:
  /// **'Skopiowano do schowka.'**
  String get messageMenuCopied;

  /// No description provided for @messageMenuPin.
  ///
  /// In pl, this message translates to:
  /// **'Przypnij'**
  String get messageMenuPin;

  /// No description provided for @messageMenuUnpin.
  ///
  /// In pl, this message translates to:
  /// **'Odepnij'**
  String get messageMenuUnpin;

  /// No description provided for @messageMenuStar.
  ///
  /// In pl, this message translates to:
  /// **'Dodaj gwiazdkę'**
  String get messageMenuStar;

  /// No description provided for @messageMenuUnstar.
  ///
  /// In pl, this message translates to:
  /// **'Usuń gwiazdkę'**
  String get messageMenuUnstar;

  /// No description provided for @messageMenuMarkUnread.
  ///
  /// In pl, this message translates to:
  /// **'Oznacz jako nieprzeczytane'**
  String get messageMenuMarkUnread;

  /// No description provided for @messageMenuReplyPrivately.
  ///
  /// In pl, this message translates to:
  /// **'Odpowiedz prywatnie'**
  String get messageMenuReplyPrivately;

  /// No description provided for @messageMenuReport.
  ///
  /// In pl, this message translates to:
  /// **'Zgłoś'**
  String get messageMenuReport;

  /// No description provided for @messageMenuDeleteTitle.
  ///
  /// In pl, this message translates to:
  /// **'Usunąć wiadomość?'**
  String get messageMenuDeleteTitle;

  /// No description provided for @messageMenuDeleteBody.
  ///
  /// In pl, this message translates to:
  /// **'Wiadomość zniknie dla wszystkich. Tego nie można cofnąć.'**
  String get messageMenuDeleteBody;

  /// No description provided for @messageMenuReportTitle.
  ///
  /// In pl, this message translates to:
  /// **'Zgłoś wiadomość'**
  String get messageMenuReportTitle;

  /// No description provided for @messageMenuReportReason.
  ///
  /// In pl, this message translates to:
  /// **'Powód zgłoszenia'**
  String get messageMenuReportReason;

  /// No description provided for @messageMenuReported.
  ///
  /// In pl, this message translates to:
  /// **'Zgłoszenie wysłane.'**
  String get messageMenuReported;

  /// No description provided for @messageMenuPinFailed.
  ///
  /// In pl, this message translates to:
  /// **'Nie udało się zmienić przypięcia.'**
  String get messageMenuPinFailed;

  /// No description provided for @messageMenuStarFailed.
  ///
  /// In pl, this message translates to:
  /// **'Nie udało się zmienić gwiazdki.'**
  String get messageMenuStarFailed;

  /// No description provided for @messageMenuUnreadFailed.
  ///
  /// In pl, this message translates to:
  /// **'Nie udało się oznaczyć jako nieprzeczytane.'**
  String get messageMenuUnreadFailed;

  /// No description provided for @messageMenuReportFailed.
  ///
  /// In pl, this message translates to:
  /// **'Nie udało się wysłać zgłoszenia.'**
  String get messageMenuReportFailed;

  /// No description provided for @messageMenuOpenFailed.
  ///
  /// In pl, this message translates to:
  /// **'Nie udało się otworzyć rozmowy.'**
  String get messageMenuOpenFailed;

  /// No description provided for @messageMenuForward.
  ///
  /// In pl, this message translates to:
  /// **'Przekaż'**
  String get messageMenuForward;

  /// No description provided for @messageMenuStartDiscussion.
  ///
  /// In pl, this message translates to:
  /// **'Rozpocznij dyskusję'**
  String get messageMenuStartDiscussion;

  /// No description provided for @threadAlsoSendToChannel.
  ///
  /// In pl, this message translates to:
  /// **'Wyślij też na kanał'**
  String get threadAlsoSendToChannel;

  /// No description provided for @threadUnavailable.
  ///
  /// In pl, this message translates to:
  /// **'Wiadomość, od której zaczął się wątek, została usunięta albo nie masz do niej dostępu.'**
  String get threadUnavailable;

  /// No description provided for @threadParentMissing.
  ///
  /// In pl, this message translates to:
  /// **'Wiadomości, od której zaczął się wątek, nie ma na tym urządzeniu.'**
  String get threadParentMissing;

  /// No description provided for @threadLoadFailed.
  ///
  /// In pl, this message translates to:
  /// **'Nie udało się wczytać wątku.'**
  String get threadLoadFailed;

  /// No description provided for @threadFollowFailed.
  ///
  /// In pl, this message translates to:
  /// **'Nie udało się zmienić obserwowania wątku.'**
  String get threadFollowFailed;

  /// No description provided for @threadArchived.
  ///
  /// In pl, this message translates to:
  /// **'Wątek jest tylko na tym urządzeniu: serwer usunął go po terminie przechowywania, więc nie można w nim odpowiadać.'**
  String get threadArchived;

  /// No description provided for @messageListJumpTo.
  ///
  /// In pl, this message translates to:
  /// **'Przejdź do wiadomości'**
  String get messageListJumpTo;

  /// No description provided for @messageListNotFound.
  ///
  /// In pl, this message translates to:
  /// **'Nie znaleziono wiadomości.'**
  String get messageListNotFound;

  /// No description provided for @messageListJumpFailed.
  ///
  /// In pl, this message translates to:
  /// **'Nie udało się przejść do wiadomości.'**
  String get messageListJumpFailed;

  /// No description provided for @messageListLoadFailed.
  ///
  /// In pl, this message translates to:
  /// **'Nie udało się wczytać listy.'**
  String get messageListLoadFailed;

  /// No description provided for @messageListSearch.
  ///
  /// In pl, this message translates to:
  /// **'Szukaj'**
  String get messageListSearch;

  /// No description provided for @messageListSearchClear.
  ///
  /// In pl, this message translates to:
  /// **'Wyczyść wyszukiwanie'**
  String get messageListSearchClear;

  /// No description provided for @messageListSearchHint.
  ///
  /// In pl, this message translates to:
  /// **'Możesz też szukać wyrażeniem regularnym, np. /^tekst\$/i'**
  String get messageListSearchHint;

  /// No description provided for @messageListFilter.
  ///
  /// In pl, this message translates to:
  /// **'Filtr: {value}'**
  String messageListFilter(String value);

  /// No description provided for @messageListEmptyPinned.
  ///
  /// In pl, this message translates to:
  /// **'Nie ma przypiętych wiadomości.'**
  String get messageListEmptyPinned;

  /// No description provided for @messageListEmptyStarred.
  ///
  /// In pl, this message translates to:
  /// **'Nie ma wiadomości z gwiazdką.'**
  String get messageListEmptyStarred;

  /// No description provided for @messageListEmptyMentions.
  ///
  /// In pl, this message translates to:
  /// **'Nie ma wzmianek o tobie.'**
  String get messageListEmptyMentions;

  /// No description provided for @messageListEmptySearch.
  ///
  /// In pl, this message translates to:
  /// **'Brak wyników.'**
  String get messageListEmptySearch;

  /// No description provided for @messageListEmptyThreads.
  ///
  /// In pl, this message translates to:
  /// **'Nie ma wątków.'**
  String get messageListEmptyThreads;

  /// No description provided for @messageListEmptyDiscussions.
  ///
  /// In pl, this message translates to:
  /// **'Nie ma dyskusji.'**
  String get messageListEmptyDiscussions;

  /// No description provided for @messageListEmptyFiles.
  ///
  /// In pl, this message translates to:
  /// **'Nie ma plików.'**
  String get messageListEmptyFiles;

  /// No description provided for @messageListThreadsAll.
  ///
  /// In pl, this message translates to:
  /// **'Wszystkie'**
  String get messageListThreadsAll;

  /// No description provided for @messageListThreadsFollowing.
  ///
  /// In pl, this message translates to:
  /// **'Obserwowane'**
  String get messageListThreadsFollowing;

  /// No description provided for @messageListThreadsUnread.
  ///
  /// In pl, this message translates to:
  /// **'Nieprzeczytane'**
  String get messageListThreadsUnread;

  /// No description provided for @messageListThreadUnread.
  ///
  /// In pl, this message translates to:
  /// **'Nieprzeczytane odpowiedzi'**
  String get messageListThreadUnread;

  /// No description provided for @messageListThreadMention.
  ///
  /// In pl, this message translates to:
  /// **'Nieprzeczytana wzmianka'**
  String get messageListThreadMention;

  /// No description provided for @messageListFilesAll.
  ///
  /// In pl, this message translates to:
  /// **'Wszystkie'**
  String get messageListFilesAll;

  /// No description provided for @messageListFilesImages.
  ///
  /// In pl, this message translates to:
  /// **'Obrazy'**
  String get messageListFilesImages;

  /// No description provided for @messageListFilesVideos.
  ///
  /// In pl, this message translates to:
  /// **'Filmy'**
  String get messageListFilesVideos;

  /// No description provided for @messageListFilesAudios.
  ///
  /// In pl, this message translates to:
  /// **'Nagrania'**
  String get messageListFilesAudios;

  /// No description provided for @messageListFilesTexts.
  ///
  /// In pl, this message translates to:
  /// **'Teksty'**
  String get messageListFilesTexts;

  /// No description provided for @messageListFilesDocuments.
  ///
  /// In pl, this message translates to:
  /// **'Dokumenty'**
  String get messageListFilesDocuments;

  /// No description provided for @discussionNew.
  ///
  /// In pl, this message translates to:
  /// **'Nowa dyskusja'**
  String get discussionNew;

  /// No description provided for @discussionParent.
  ///
  /// In pl, this message translates to:
  /// **'Pokój nadrzędny'**
  String get discussionParent;

  /// No description provided for @discussionParentLink.
  ///
  /// In pl, this message translates to:
  /// **'Pokój nadrzędny: {name}'**
  String discussionParentLink(String name);

  /// No description provided for @discussionFromMessage.
  ///
  /// In pl, this message translates to:
  /// **'Z wiadomości: {text}'**
  String discussionFromMessage(String text);

  /// No description provided for @discussionCreateFailed.
  ///
  /// In pl, this message translates to:
  /// **'Nie udało się utworzyć dyskusji.'**
  String get discussionCreateFailed;

  /// No description provided for @forwardTitle.
  ///
  /// In pl, this message translates to:
  /// **'Przekaż wiadomość'**
  String get forwardTitle;

  /// No description provided for @forwardTo.
  ///
  /// In pl, this message translates to:
  /// **'Osoba albo pokój'**
  String get forwardTo;

  /// No description provided for @forwardToHint.
  ///
  /// In pl, this message translates to:
  /// **'Wpisz nazwę osoby albo pokoju'**
  String get forwardToHint;

  /// No description provided for @forwardSend.
  ///
  /// In pl, this message translates to:
  /// **'Przekaż'**
  String get forwardSend;

  /// No description provided for @forwardSent.
  ///
  /// In pl, this message translates to:
  /// **'Wiadomość przekazana.'**
  String get forwardSent;

  /// No description provided for @forwardFailed.
  ///
  /// In pl, this message translates to:
  /// **'Nie udało się przekazać wiadomości do: {names}.'**
  String forwardFailed(String names);

  /// No description provided for @messageBodyCopyCode.
  ///
  /// In pl, this message translates to:
  /// **'Kopiuj kod'**
  String get messageBodyCopyCode;

  /// No description provided for @messageBodySpoiler.
  ///
  /// In pl, this message translates to:
  /// **'Spoiler, naciśnij, aby odsłonić'**
  String get messageBodySpoiler;

  /// No description provided for @contentDownload.
  ///
  /// In pl, this message translates to:
  /// **'Pobierz'**
  String get contentDownload;

  /// No description provided for @contentDownloadCancel.
  ///
  /// In pl, this message translates to:
  /// **'Przerwij pobieranie'**
  String get contentDownloadCancel;

  /// No description provided for @contentDownloading.
  ///
  /// In pl, this message translates to:
  /// **'Pobieranie…'**
  String get contentDownloading;

  /// No description provided for @contentDownloadProgress.
  ///
  /// In pl, this message translates to:
  /// **'Pobieranie… {percent}%'**
  String contentDownloadProgress(int percent);

  /// No description provided for @contentDownloadDone.
  ///
  /// In pl, this message translates to:
  /// **'Zapisano'**
  String get contentDownloadDone;

  /// No description provided for @contentDownloadDoneProgram.
  ///
  /// In pl, this message translates to:
  /// **'Zapisano. To program, uruchamiaj ostrożnie.'**
  String get contentDownloadDoneProgram;

  /// No description provided for @contentDownloadFailed.
  ///
  /// In pl, this message translates to:
  /// **'Nie udało się pobrać pliku.'**
  String get contentDownloadFailed;

  /// No description provided for @contentFileOpen.
  ///
  /// In pl, this message translates to:
  /// **'Otwórz plik'**
  String get contentFileOpen;

  /// No description provided for @contentFileShowInFolder.
  ///
  /// In pl, this message translates to:
  /// **'Pokaż w folderze'**
  String get contentFileShowInFolder;

  /// No description provided for @contentFileOpenFailed.
  ///
  /// In pl, this message translates to:
  /// **'Nie udało się otworzyć pliku.'**
  String get contentFileOpenFailed;

  /// No description provided for @contentFileNoApp.
  ///
  /// In pl, this message translates to:
  /// **'Żadna aplikacja na tym urządzeniu nie otwiera tego pliku. Możesz go zapisać przyciskiem „Pobierz”.'**
  String get contentFileNoApp;

  /// No description provided for @contentImageFailed.
  ///
  /// In pl, this message translates to:
  /// **'Nie udało się wczytać obrazu.'**
  String get contentImageFailed;

  /// No description provided for @contentImageRetry.
  ///
  /// In pl, this message translates to:
  /// **'Wczytaj ponownie'**
  String get contentImageRetry;

  /// No description provided for @contentImageUnsupported.
  ///
  /// In pl, this message translates to:
  /// **'Podgląd niedostępny'**
  String get contentImageUnsupported;

  /// No description provided for @contentImageLoad.
  ///
  /// In pl, this message translates to:
  /// **'Wczytaj obraz'**
  String get contentImageLoad;

  /// No description provided for @contentImageLoadSize.
  ///
  /// In pl, this message translates to:
  /// **'Wczytaj obraz ({size})'**
  String contentImageLoadSize(String size);

  /// No description provided for @contentCollapse.
  ///
  /// In pl, this message translates to:
  /// **'Zwiń'**
  String get contentCollapse;

  /// No description provided for @contentExpand.
  ///
  /// In pl, this message translates to:
  /// **'Rozwiń'**
  String get contentExpand;

  /// No description provided for @contentLinkPreview.
  ///
  /// In pl, this message translates to:
  /// **'Podgląd linku'**
  String get contentLinkPreview;

  /// No description provided for @contentGoToMessage.
  ///
  /// In pl, this message translates to:
  /// **'Przejdź do wiadomości'**
  String get contentGoToMessage;

  /// No description provided for @contentViewerPosition.
  ///
  /// In pl, this message translates to:
  /// **'{index} z {count}'**
  String contentViewerPosition(int index, int count);

  /// No description provided for @contentViewerPrevious.
  ///
  /// In pl, this message translates to:
  /// **'Poprzedni obraz'**
  String get contentViewerPrevious;

  /// No description provided for @contentViewerNext.
  ///
  /// In pl, this message translates to:
  /// **'Następny obraz'**
  String get contentViewerNext;

  /// No description provided for @contentReactedBy.
  ///
  /// In pl, this message translates to:
  /// **'Reakcja {emoji}: {names}'**
  String contentReactedBy(String emoji, String names);

  /// No description provided for @contentReactionYou.
  ///
  /// In pl, this message translates to:
  /// **'Ty'**
  String get contentReactionYou;

  /// No description provided for @contentReactionNames.
  ///
  /// In pl, this message translates to:
  /// **'{first} i {last}'**
  String contentReactionNames(String first, String last);

  /// No description provided for @contentReactionMore.
  ///
  /// In pl, this message translates to:
  /// **'{names} i {count, plural, one{jeszcze {count} osoba} few{jeszcze {count} osoby} many{jeszcze {count} osób} other{jeszcze {count} osoby}}'**
  String contentReactionMore(String names, int count);

  /// No description provided for @contentViewThread.
  ///
  /// In pl, this message translates to:
  /// **'Zobacz wątek'**
  String get contentViewThread;

  /// No description provided for @contentThreadReplies.
  ///
  /// In pl, this message translates to:
  /// **'{count, plural, one{{count} odpowiedź} few{{count} odpowiedzi} many{{count} odpowiedzi} other{{count} odpowiedzi}}'**
  String contentThreadReplies(int count);

  /// No description provided for @contentFollowThread.
  ///
  /// In pl, this message translates to:
  /// **'Obserwuj wątek'**
  String get contentFollowThread;

  /// No description provided for @contentUnfollowThread.
  ///
  /// In pl, this message translates to:
  /// **'Przestań obserwować wątek'**
  String get contentUnfollowThread;

  /// No description provided for @contentViewDiscussion.
  ///
  /// In pl, this message translates to:
  /// **'Zobacz dyskusję'**
  String get contentViewDiscussion;

  /// No description provided for @contentDiscussionMessages.
  ///
  /// In pl, this message translates to:
  /// **'{count, plural, =0{Brak wiadomości} one{{count} wiadomość} few{{count} wiadomości} many{{count} wiadomości} other{{count} wiadomości}}'**
  String contentDiscussionMessages(int count);

  /// No description provided for @contentWithTime.
  ///
  /// In pl, this message translates to:
  /// **'{text}, {time}'**
  String contentWithTime(String text, String time);

  /// No description provided for @contentLinkCheckTitle.
  ///
  /// In pl, this message translates to:
  /// **'Otworzyć link?'**
  String get contentLinkCheckTitle;

  /// No description provided for @contentLinkCheckBody.
  ///
  /// In pl, this message translates to:
  /// **'Tekst linku wygląda jak inny adres. Link prowadzi do: {host}'**
  String contentLinkCheckBody(String host);

  /// No description provided for @contentLinkCheckOpen.
  ///
  /// In pl, this message translates to:
  /// **'Otwórz'**
  String get contentLinkCheckOpen;

  /// No description provided for @previewOpen.
  ///
  /// In pl, this message translates to:
  /// **'Podgląd pliku {name}'**
  String previewOpen(String name);

  /// No description provided for @previewSave.
  ///
  /// In pl, this message translates to:
  /// **'Zapisz'**
  String get previewSave;

  /// No description provided for @previewOpenElsewhere.
  ///
  /// In pl, this message translates to:
  /// **'Otwórz w innej aplikacji'**
  String get previewOpenElsewhere;

  /// No description provided for @previewLoading.
  ///
  /// In pl, this message translates to:
  /// **'Wczytywanie pliku…'**
  String get previewLoading;

  /// No description provided for @previewLoadingProgress.
  ///
  /// In pl, this message translates to:
  /// **'Wczytywanie pliku… {percent}%'**
  String previewLoadingProgress(int percent);

  /// No description provided for @previewCancelled.
  ///
  /// In pl, this message translates to:
  /// **'Wczytywanie przerwane.'**
  String get previewCancelled;

  /// No description provided for @previewRetry.
  ///
  /// In pl, this message translates to:
  /// **'Ponów'**
  String get previewRetry;

  /// No description provided for @previewFailed.
  ///
  /// In pl, this message translates to:
  /// **'Nie udało się wczytać pliku.'**
  String get previewFailed;

  /// No description provided for @previewFailedNetwork.
  ///
  /// In pl, this message translates to:
  /// **'Brak połączenia z serwerem. Sprawdź sieć i ponów.'**
  String get previewFailedNetwork;

  /// No description provided for @previewFailedForbidden.
  ///
  /// In pl, this message translates to:
  /// **'Nie masz dostępu do tego pliku.'**
  String get previewFailedForbidden;

  /// No description provided for @previewFailedMissing.
  ///
  /// In pl, this message translates to:
  /// **'Tego pliku nie ma już na serwerze.'**
  String get previewFailedMissing;

  /// No description provided for @previewTooLarge.
  ///
  /// In pl, this message translates to:
  /// **'Plik ma {size}, a podgląd pokazuje pliki do {limit}. Zapisz go albo otwórz w innej aplikacji.'**
  String previewTooLarge(String size, String limit);

  /// No description provided for @previewTooLargeUnknown.
  ///
  /// In pl, this message translates to:
  /// **'Podgląd pokazuje pliki do {limit}, a ten jest większy. Zapisz go albo otwórz w innej aplikacji.'**
  String previewTooLargeUnknown(String limit);

  /// No description provided for @previewNotText.
  ///
  /// In pl, this message translates to:
  /// **'Tego pliku nie da się pokazać: może być uszkodzony albo mieć inny format. Zapisz go albo otwórz w innej aplikacji.'**
  String get previewNotText;

  /// No description provided for @previewPreparing.
  ///
  /// In pl, this message translates to:
  /// **'Przygotowywanie tekstu…'**
  String get previewPreparing;

  /// No description provided for @previewEncoding.
  ///
  /// In pl, this message translates to:
  /// **'Kodowanie'**
  String get previewEncoding;

  /// No description provided for @previewEncodingValue.
  ///
  /// In pl, this message translates to:
  /// **'Kodowanie: {name}'**
  String previewEncodingValue(String name);

  /// No description provided for @previewWrap.
  ///
  /// In pl, this message translates to:
  /// **'Zawijaj wiersze'**
  String get previewWrap;

  /// No description provided for @previewLineNumbers.
  ///
  /// In pl, this message translates to:
  /// **'Numery wierszy'**
  String get previewLineNumbers;

  /// No description provided for @previewLineCount.
  ///
  /// In pl, this message translates to:
  /// **'{count, plural, one{{count} wiersz} few{{count} wiersze} many{{count} wierszy} other{{count} wiersza}}'**
  String previewLineCount(int count);

  /// No description provided for @previewCopyAll.
  ///
  /// In pl, this message translates to:
  /// **'Kopiuj cały tekst'**
  String get previewCopyAll;

  /// No description provided for @previewSearch.
  ///
  /// In pl, this message translates to:
  /// **'Szukaj w pliku'**
  String get previewSearch;

  /// No description provided for @previewSearchNext.
  ///
  /// In pl, this message translates to:
  /// **'Następne trafienie'**
  String get previewSearchNext;

  /// No description provided for @previewSearchPrevious.
  ///
  /// In pl, this message translates to:
  /// **'Poprzednie trafienie'**
  String get previewSearchPrevious;

  /// No description provided for @previewSearchClose.
  ///
  /// In pl, this message translates to:
  /// **'Zamknij szukanie'**
  String get previewSearchClose;

  /// No description provided for @previewSearchNone.
  ///
  /// In pl, this message translates to:
  /// **'Brak trafień'**
  String get previewSearchNone;

  /// No description provided for @previewSearchPosition.
  ///
  /// In pl, this message translates to:
  /// **'{index} z {count}'**
  String previewSearchPosition(int index, int count);

  /// No description provided for @previewSearchPositionMore.
  ///
  /// In pl, this message translates to:
  /// **'{index} z ponad {count}'**
  String previewSearchPositionMore(int index, int count);

  /// No description provided for @previewNoHighlight.
  ///
  /// In pl, this message translates to:
  /// **'Duży plik: bez kolorowania składni.'**
  String get previewNoHighlight;

  /// No description provided for @previewRowsTruncated.
  ///
  /// In pl, this message translates to:
  /// **'Plik ma za dużo wierszy: widać tylko jego początek.'**
  String get previewRowsTruncated;

  /// No description provided for @previewFormatted.
  ///
  /// In pl, this message translates to:
  /// **'Sformatowany'**
  String get previewFormatted;

  /// No description provided for @previewSource.
  ///
  /// In pl, this message translates to:
  /// **'Źródło'**
  String get previewSource;

  /// No description provided for @previewMarkdownTooLarge.
  ///
  /// In pl, this message translates to:
  /// **'Plik jest za duży na formatowanie, widać źródło.'**
  String get previewMarkdownTooLarge;

  /// No description provided for @previewImageAddress.
  ///
  /// In pl, this message translates to:
  /// **'obraz z adresu {url}'**
  String previewImageAddress(String url);

  /// No description provided for @previewImageShow.
  ///
  /// In pl, this message translates to:
  /// **'Pokaż obraz'**
  String get previewImageShow;

  /// No description provided for @model3dPreparing.
  ///
  /// In pl, this message translates to:
  /// **'Przygotowywanie modelu…'**
  String get model3dPreparing;

  /// No description provided for @model3dCorrupted.
  ///
  /// In pl, this message translates to:
  /// **'Nie udało się odczytać modelu: plik jest uszkodzony albo ma inny format. Zapisz go albo otwórz w innej aplikacji.'**
  String get model3dCorrupted;

  /// No description provided for @model3dEmpty.
  ///
  /// In pl, this message translates to:
  /// **'Ten plik nie zawiera żadnych trójkątów do pokazania.'**
  String get model3dEmpty;

  /// No description provided for @model3dTooMany.
  ///
  /// In pl, this message translates to:
  /// **'Model ma ponad {limit} trójkątów, a podgląd pokazuje najwyżej tyle. Zapisz go albo otwórz w programie do modeli 3D.'**
  String model3dTooMany(String limit);

  /// No description provided for @model3dTooLargeUnpacked.
  ///
  /// In pl, this message translates to:
  /// **'Plik 3MF po rozpakowaniu miałby ponad {size}, a podgląd rozpakowuje najwyżej {limit}. Zapisz go albo otwórz w innej aplikacji.'**
  String model3dTooLargeUnpacked(String size, String limit);

  /// No description provided for @model3dCycle.
  ///
  /// In pl, this message translates to:
  /// **'Plik 3MF jest uszkodzony: części modelu odwołują się same do siebie. Zapisz go albo otwórz w innej aplikacji.'**
  String get model3dCycle;

  /// No description provided for @model3dDimensions.
  ///
  /// In pl, this message translates to:
  /// **'{x} × {y} × {z}'**
  String model3dDimensions(String x, String y, String z);

  /// No description provided for @model3dDimensionsUnit.
  ///
  /// In pl, this message translates to:
  /// **'{x} × {y} × {z} {unit}'**
  String model3dDimensionsUnit(String x, String y, String z, String unit);

  /// No description provided for @model3dUnit.
  ///
  /// In pl, this message translates to:
  /// **'{unit, select, micron{µm} millimeter{mm} centimeter{cm} meter{m} inch{in} foot{ft} other{}}'**
  String model3dUnit(String unit);

  /// No description provided for @model3dNoUnit.
  ///
  /// In pl, this message translates to:
  /// **'plik {format} nie zapisuje jednostki'**
  String model3dNoUnit(String format);

  /// No description provided for @model3dTriangles.
  ///
  /// In pl, this message translates to:
  /// **'{count, plural, one{{count} trójkąt} few{{count} trójkąty} many{{count} trójkątów} other{{count} trójkąta}}'**
  String model3dTriangles(int count);

  /// No description provided for @model3dSkipped.
  ///
  /// In pl, this message translates to:
  /// **'{count, plural, one{Pominięto {count} uszkodzony trójkąt} few{Pominięto {count} uszkodzone trójkąty} many{Pominięto {count} uszkodzonych trójkątów} other{Pominięto {count} uszkodzonego trójkąta}} (błędne współrzędne albo zerowe pole).'**
  String model3dSkipped(int count);

  /// No description provided for @model3dTruncated.
  ///
  /// In pl, this message translates to:
  /// **'Plik jest obcięty: widać tylko to, co dało się odczytać.'**
  String get model3dTruncated;

  /// No description provided for @model3dSimplified.
  ///
  /// In pl, this message translates to:
  /// **'Podczas obracania model jest uproszczony.'**
  String get model3dSimplified;

  /// No description provided for @model3dTooComplex.
  ///
  /// In pl, this message translates to:
  /// **'Model jest za złożony dla podglądu: plik ma za dużo elementów albo części złożenia. Zapisz go albo otwórz w innej aplikacji.'**
  String get model3dTooComplex;

  /// No description provided for @model3dNoSolids.
  ///
  /// In pl, this message translates to:
  /// **'Ten plik STEP nie zawiera brył ani powierzchni do pokazania (może to być sam rysunek 2D albo same krzywe). Zapisz go albo otwórz w programie CAD.'**
  String get model3dNoSolids;

  /// No description provided for @model3dUnsupportedGeometry.
  ///
  /// In pl, this message translates to:
  /// **'Podgląd nie umie pokazać żadnej ściany tego modelu: używa rodzajów powierzchni, których podgląd nie zna. Zapisz go albo otwórz w programie CAD.'**
  String get model3dUnsupportedGeometry;

  /// No description provided for @model3dSkippedFaces.
  ///
  /// In pl, this message translates to:
  /// **'Model jest niepełny: {count, plural, one{pominięto {count} ścianę} few{pominięto {count} ściany} many{pominięto {count} ścian} other{pominięto {count} ściany}} z {total}, których podgląd nie umie pokazać. Całość zobaczysz w programie CAD po „Zapisz” albo „Otwórz w innej aplikacji”.'**
  String model3dSkippedFaces(int count, String total);

  /// No description provided for @model3dInterrupted.
  ///
  /// In pl, this message translates to:
  /// **'Model jest niepełny: liczenie przerwano po limicie czasu i widać tylko część. Całość zobaczysz w programie CAD po „Zapisz” albo „Otwórz w innej aplikacji”.'**
  String get model3dInterrupted;

  /// No description provided for @model3dLimited.
  ///
  /// In pl, this message translates to:
  /// **'Model jest niepełny: przekracza limit trójkątów podglądu i widać tylko część. Całość zobaczysz w programie CAD po „Zapisz” albo „Otwórz w innej aplikacji”.'**
  String get model3dLimited;

  /// No description provided for @model3dDescription.
  ///
  /// In pl, this message translates to:
  /// **'Model 3D {name}: {dimensions}, {triangles}'**
  String model3dDescription(String name, String dimensions, String triangles);

  /// No description provided for @model3dHint.
  ///
  /// In pl, this message translates to:
  /// **'Przeciągnij, żeby obrócić; dwoma palcami, prawym przyciskiem albo z Shift przesuń; kółkiem albo szczypaniem powiększ. Strzałki obracają, Shift ze strzałkami przesuwa, plus i minus powiększają, 0 dopasowuje, 1 do 4 zmieniają widok, E przełącza krawędzie.'**
  String get model3dHint;

  /// No description provided for @model3dView.
  ///
  /// In pl, this message translates to:
  /// **'Widok'**
  String get model3dView;

  /// No description provided for @model3dViewFront.
  ///
  /// In pl, this message translates to:
  /// **'z przodu'**
  String get model3dViewFront;

  /// No description provided for @model3dViewTop.
  ///
  /// In pl, this message translates to:
  /// **'z góry'**
  String get model3dViewTop;

  /// No description provided for @model3dViewSide.
  ///
  /// In pl, this message translates to:
  /// **'z boku'**
  String get model3dViewSide;

  /// No description provided for @model3dViewIso.
  ///
  /// In pl, this message translates to:
  /// **'ukośny'**
  String get model3dViewIso;

  /// No description provided for @model3dViewCustom.
  ///
  /// In pl, this message translates to:
  /// **'własny'**
  String get model3dViewCustom;

  /// No description provided for @model3dViewValue.
  ///
  /// In pl, this message translates to:
  /// **'Widok {view}, powiększenie {percent}%'**
  String model3dViewValue(String view, int percent);

  /// No description provided for @model3dFit.
  ///
  /// In pl, this message translates to:
  /// **'Dopasuj do okna'**
  String get model3dFit;

  /// No description provided for @model3dZoomIn.
  ///
  /// In pl, this message translates to:
  /// **'Powiększ'**
  String get model3dZoomIn;

  /// No description provided for @model3dZoomOut.
  ///
  /// In pl, this message translates to:
  /// **'Pomniejsz'**
  String get model3dZoomOut;

  /// No description provided for @model3dRotateLeft.
  ///
  /// In pl, this message translates to:
  /// **'Obróć w lewo'**
  String get model3dRotateLeft;

  /// No description provided for @model3dRotateRight.
  ///
  /// In pl, this message translates to:
  /// **'Obróć w prawo'**
  String get model3dRotateRight;

  /// No description provided for @model3dRotateUp.
  ///
  /// In pl, this message translates to:
  /// **'Obróć w górę'**
  String get model3dRotateUp;

  /// No description provided for @model3dRotateDown.
  ///
  /// In pl, this message translates to:
  /// **'Obróć w dół'**
  String get model3dRotateDown;

  /// No description provided for @model3dPanLeft.
  ///
  /// In pl, this message translates to:
  /// **'Przesuń w lewo'**
  String get model3dPanLeft;

  /// No description provided for @model3dPanRight.
  ///
  /// In pl, this message translates to:
  /// **'Przesuń w prawo'**
  String get model3dPanRight;

  /// No description provided for @model3dPanUp.
  ///
  /// In pl, this message translates to:
  /// **'Przesuń w górę'**
  String get model3dPanUp;

  /// No description provided for @model3dPanDown.
  ///
  /// In pl, this message translates to:
  /// **'Przesuń w dół'**
  String get model3dPanDown;

  /// No description provided for @model3dPanMode.
  ///
  /// In pl, this message translates to:
  /// **'Przesuwanie zamiast obracania'**
  String get model3dPanMode;

  /// No description provided for @model3dEdges.
  ///
  /// In pl, this message translates to:
  /// **'Krawędzie'**
  String get model3dEdges;

  /// No description provided for @drawingPreparing.
  ///
  /// In pl, this message translates to:
  /// **'Przygotowywanie rysunku…'**
  String get drawingPreparing;

  /// No description provided for @drawingFailed.
  ///
  /// In pl, this message translates to:
  /// **'Nie udało się odczytać rysunku. Zapisz go albo otwórz w innej aplikacji.'**
  String get drawingFailed;

  /// No description provided for @drawingFit.
  ///
  /// In pl, this message translates to:
  /// **'Dopasuj do okna'**
  String get drawingFit;

  /// No description provided for @drawingZoomIn.
  ///
  /// In pl, this message translates to:
  /// **'Powiększ'**
  String get drawingZoomIn;

  /// No description provided for @drawingZoomOut.
  ///
  /// In pl, this message translates to:
  /// **'Pomniejsz'**
  String get drawingZoomOut;

  /// No description provided for @drawingLayers.
  ///
  /// In pl, this message translates to:
  /// **'Warstwy'**
  String get drawingLayers;

  /// No description provided for @drawingDarkBackground.
  ///
  /// In pl, this message translates to:
  /// **'Ciemne tło'**
  String get drawingDarkBackground;

  /// No description provided for @drawingModel.
  ///
  /// In pl, this message translates to:
  /// **'Model'**
  String get drawingModel;

  /// No description provided for @drawingPaper.
  ///
  /// In pl, this message translates to:
  /// **'Papier'**
  String get drawingPaper;

  /// No description provided for @drawingFormat.
  ///
  /// In pl, this message translates to:
  /// **'DXF, {version}'**
  String drawingFormat(String version);

  /// No description provided for @drawingFormatBinary.
  ///
  /// In pl, this message translates to:
  /// **'binarny DXF, {version}'**
  String drawingFormatBinary(String version);

  /// No description provided for @drawingFormatDwg.
  ///
  /// In pl, this message translates to:
  /// **'DWG, {version}'**
  String drawingFormatDwg(String version);

  /// No description provided for @drawingSizeUnit.
  ///
  /// In pl, this message translates to:
  /// **'{width} × {height} {unit}'**
  String drawingSizeUnit(String width, String height, String unit);

  /// No description provided for @drawingSizeNoUnit.
  ///
  /// In pl, this message translates to:
  /// **'{width} × {height}, jednostka nieokreślona w pliku'**
  String drawingSizeNoUnit(String width, String height);

  /// No description provided for @drawingEmpty.
  ///
  /// In pl, this message translates to:
  /// **'rysunek jest pusty'**
  String get drawingEmpty;

  /// No description provided for @drawingEntityCount.
  ///
  /// In pl, this message translates to:
  /// **'{count, plural, one{{count} element} few{{count} elementy} many{{count} elementów} other{{count} elementu}}'**
  String drawingEntityCount(int count);

  /// No description provided for @drawingLayerCount.
  ///
  /// In pl, this message translates to:
  /// **'{count, plural, one{{count} warstwa} few{{count} warstwy} many{{count} warstw} other{{count} warstwy}}'**
  String drawingLayerCount(int count);

  /// No description provided for @drawingDescription.
  ///
  /// In pl, this message translates to:
  /// **'Rysunek {name}: {size}, {entities}, {layers}'**
  String drawingDescription(
    String name,
    String size,
    String entities,
    String layers,
  );

  /// No description provided for @drawingSkipped.
  ///
  /// In pl, this message translates to:
  /// **'{count, plural, one{Pominięto {count} element: {list}.} few{Pominięto {count} elementy: {list}.} many{Pominięto {count} elementów: {list}.} other{Pominięto {count} elementu: {list}.}}'**
  String drawingSkipped(int count, String list);

  /// No description provided for @drawingSkipInvalid.
  ///
  /// In pl, this message translates to:
  /// **'uszkodzone dane'**
  String get drawingSkipInvalid;

  /// No description provided for @drawingSkipSelfInsert.
  ///
  /// In pl, this message translates to:
  /// **'blok wstawiający sam siebie'**
  String get drawingSkipSelfInsert;

  /// No description provided for @drawingSkipDepth.
  ///
  /// In pl, this message translates to:
  /// **'zbyt głębokie zagnieżdżenie bloków'**
  String get drawingSkipDepth;

  /// No description provided for @drawingSkipLimit.
  ///
  /// In pl, this message translates to:
  /// **'ponad limit podglądu'**
  String get drawingSkipLimit;

  /// No description provided for @drawingSkipMissingBlock.
  ///
  /// In pl, this message translates to:
  /// **'brak definicji bloku'**
  String get drawingSkipMissingBlock;

  /// No description provided for @drawingSkipXref.
  ///
  /// In pl, this message translates to:
  /// **'odnośnik do innego pliku'**
  String get drawingSkipXref;

  /// No description provided for @drawingSkipSplineTooLarge.
  ///
  /// In pl, this message translates to:
  /// **'zbyt duży splajn'**
  String get drawingSkipSplineTooLarge;

  /// No description provided for @drawingSkipViewport.
  ///
  /// In pl, this message translates to:
  /// **'zawartość rzutni bez widoku z góry'**
  String get drawingSkipViewport;

  /// No description provided for @drawingApproxGradient.
  ///
  /// In pl, this message translates to:
  /// **'Gradienty pokazane jako jednolite wypełnienie: {count}.'**
  String drawingApproxGradient(int count);

  /// No description provided for @drawingApproxPattern.
  ///
  /// In pl, this message translates to:
  /// **'Kreskowanie pokazane jako obrys (wzór zbyt gęsty albo bez opisu): {count}.'**
  String drawingApproxPattern(int count);

  /// No description provided for @drawingFarElements.
  ///
  /// In pl, this message translates to:
  /// **'Pojedyncze elementy leżą daleko od reszty rysunku. Przycisk „{action}” pokazuje na zmianę główną część i całość.'**
  String drawingFarElements(String action);

  /// No description provided for @drawingTruncated.
  ///
  /// In pl, this message translates to:
  /// **'Plik jest urwany albo uszkodzony: widać tylko odczytaną część.'**
  String get drawingTruncated;

  /// No description provided for @drawingLimited.
  ///
  /// In pl, this message translates to:
  /// **'Rysunek przekracza limit podglądu: widać tylko część. Całość otworzysz w innej aplikacji.'**
  String get drawingLimited;

  /// No description provided for @drawingEncodingProblem.
  ///
  /// In pl, this message translates to:
  /// **'Części liter nie dało się odczytać (nieobsługiwane kodowanie tekstów).'**
  String get drawingEncodingProblem;

  /// No description provided for @drawingLayersTitle.
  ///
  /// In pl, this message translates to:
  /// **'Warstwy ({count})'**
  String drawingLayersTitle(int count);

  /// No description provided for @drawingLayersShowAll.
  ///
  /// In pl, this message translates to:
  /// **'Pokaż wszystkie'**
  String get drawingLayersShowAll;

  /// No description provided for @drawingLayersHideAll.
  ///
  /// In pl, this message translates to:
  /// **'Ukryj wszystkie'**
  String get drawingLayersHideAll;

  /// No description provided for @drawingLayersClose.
  ///
  /// In pl, this message translates to:
  /// **'Zamknij listę warstw'**
  String get drawingLayersClose;

  /// No description provided for @drawingLayerOff.
  ///
  /// In pl, this message translates to:
  /// **'wyłączona w pliku'**
  String get drawingLayerOff;

  /// No description provided for @drawingLayerFrozen.
  ///
  /// In pl, this message translates to:
  /// **'zamrożona w pliku'**
  String get drawingLayerFrozen;

  /// No description provided for @dwgVersion.
  ///
  /// In pl, this message translates to:
  /// **'Rysunek DWG z {name} ({code})'**
  String dwgVersion(String name, String code);

  /// No description provided for @dwgVersionUnknown.
  ///
  /// In pl, this message translates to:
  /// **'Rysunek DWG, wersja {code}'**
  String dwgVersionUnknown(String code);

  /// No description provided for @dwgThumbnailOnly.
  ///
  /// In pl, this message translates to:
  /// **'To tylko miniatura zapisana w pliku. Całość zobaczysz w programie CAD po „Zapisz” albo „Otwórz w innej aplikacji”.'**
  String get dwgThumbnailOnly;

  /// No description provided for @dwgNoThumbnail.
  ///
  /// In pl, this message translates to:
  /// **'Ten plik DWG nie ma zapisanej miniatury. Rysunek zobaczysz w programie CAD po „Zapisz” albo „Otwórz w innej aplikacji”.'**
  String get dwgNoThumbnail;

  /// No description provided for @dwgWmfOnly.
  ///
  /// In pl, this message translates to:
  /// **'Ten plik DWG ma tylko miniaturę w formacie WMF, której podgląd nie pokazuje. Rysunek zobaczysz w programie CAD po „Zapisz” albo „Otwórz w innej aplikacji”.'**
  String get dwgWmfOnly;

  /// No description provided for @dwgDamaged.
  ///
  /// In pl, this message translates to:
  /// **'Miniatury w tym pliku nie da się odczytać. Rysunek zobaczysz w programie CAD po „Zapisz” albo „Otwórz w innej aplikacji”.'**
  String get dwgDamaged;

  /// No description provided for @dwgOldVersion.
  ///
  /// In pl, this message translates to:
  /// **'Pliki DWG sprzed AutoCAD R13 nie mają miniatury. Rysunek zobaczysz w programie CAD po „Zapisz” albo „Otwórz w innej aplikacji”.'**
  String get dwgOldVersion;

  /// No description provided for @dwgThumbnailLabel.
  ///
  /// In pl, this message translates to:
  /// **'Miniatura rysunku {name}'**
  String dwgThumbnailLabel(String name);

  /// No description provided for @dwgReadUnsupportedVersion.
  ///
  /// In pl, this message translates to:
  /// **'Podgląd czyta rysunki DWG w formatach od AutoCAD 2000 do AutoCAD 2018, a ten plik ma inny format.'**
  String get dwgReadUnsupportedVersion;

  /// No description provided for @dwgReadEncrypted.
  ///
  /// In pl, this message translates to:
  /// **'Rysunek jest chroniony hasłem, więc podgląd go nie odczyta.'**
  String get dwgReadEncrypted;

  /// No description provided for @dwgReadTooLarge.
  ///
  /// In pl, this message translates to:
  /// **'Rysunek jest za duży, żeby pokazać go na tym urządzeniu.'**
  String get dwgReadTooLarge;

  /// No description provided for @dwgReadDamaged.
  ///
  /// In pl, this message translates to:
  /// **'Rysunku nie da się odczytać: plik jest uszkodzony albo zapisany w sposób, którego podgląd nie zna.'**
  String get dwgReadDamaged;

  /// No description provided for @dwgReadFailed.
  ///
  /// In pl, this message translates to:
  /// **'Nie udało się odczytać rysunku.'**
  String get dwgReadFailed;

  /// No description provided for @downloadsTitle.
  ///
  /// In pl, this message translates to:
  /// **'Pobrane pliki'**
  String get downloadsTitle;

  /// No description provided for @downloadsRunning.
  ///
  /// In pl, this message translates to:
  /// **'{count, plural, one{Pobrane pliki, trwa {count} pobieranie} few{Pobrane pliki, trwają {count} pobierania} many{Pobrane pliki, trwa {count} pobierań} other{Pobrane pliki, trwa {count} pobierania}}'**
  String downloadsRunning(int count);

  /// No description provided for @downloadsEmpty.
  ///
  /// In pl, this message translates to:
  /// **'Nic jeszcze nie pobrano.'**
  String get downloadsEmpty;

  /// No description provided for @downloadsDone.
  ///
  /// In pl, this message translates to:
  /// **'Zapisano'**
  String get downloadsDone;

  /// No description provided for @downloadsFailed.
  ///
  /// In pl, this message translates to:
  /// **'Nie udało się pobrać'**
  String get downloadsFailed;

  /// No description provided for @downloadsInterrupted.
  ///
  /// In pl, this message translates to:
  /// **'Przerwane przez zamknięcie aplikacji'**
  String get downloadsInterrupted;

  /// No description provided for @downloadsCancelled.
  ///
  /// In pl, this message translates to:
  /// **'Przerwano'**
  String get downloadsCancelled;

  /// No description provided for @downloadsMissing.
  ///
  /// In pl, this message translates to:
  /// **'Pliku nie ma w zapisanym miejscu: przeniesiony albo usunięty'**
  String get downloadsMissing;

  /// No description provided for @downloadsPreview.
  ///
  /// In pl, this message translates to:
  /// **'Podgląd'**
  String get downloadsPreview;

  /// No description provided for @downloadsRemoveEntry.
  ///
  /// In pl, this message translates to:
  /// **'Usuń z listy'**
  String get downloadsRemoveEntry;

  /// No description provided for @downloadsClearFinished.
  ///
  /// In pl, this message translates to:
  /// **'Usuń zakończone z listy'**
  String get downloadsClearFinished;

  /// No description provided for @downloadsDeleteFile.
  ///
  /// In pl, this message translates to:
  /// **'Usuń plik z dysku'**
  String get downloadsDeleteFile;

  /// No description provided for @downloadsDeleteFileTitle.
  ///
  /// In pl, this message translates to:
  /// **'Usunąć plik?'**
  String get downloadsDeleteFileTitle;

  /// No description provided for @downloadsDeleteFileBody.
  ///
  /// In pl, this message translates to:
  /// **'Plik {name} zniknie z dysku. Tego nie da się cofnąć.'**
  String downloadsDeleteFileBody(String name);

  /// No description provided for @downloadsDeleteFileFailed.
  ///
  /// In pl, this message translates to:
  /// **'Nie udało się usunąć pliku.'**
  String get downloadsDeleteFileFailed;

  /// No description provided for @downloadsDeleteFileChanged.
  ///
  /// In pl, this message translates to:
  /// **'Plik {name} w tym miejscu zmienił się po pobraniu, więc go nie usunięto.'**
  String downloadsDeleteFileChanged(String name);

  /// No description provided for @downloadsActions.
  ///
  /// In pl, this message translates to:
  /// **'Akcje pliku {name}'**
  String downloadsActions(String name);

  /// No description provided for @commandsTitle.
  ///
  /// In pl, this message translates to:
  /// **'Komendy'**
  String get commandsTitle;

  /// No description provided for @commandEphemeral.
  ///
  /// In pl, this message translates to:
  /// **'Widoczne tylko dla Ciebie'**
  String get commandEphemeral;

  /// No description provided for @commandDismiss.
  ///
  /// In pl, this message translates to:
  /// **'Zamknij'**
  String get commandDismiss;

  /// No description provided for @commandPreviewLoading.
  ///
  /// In pl, this message translates to:
  /// **'Wczytywanie podglądu…'**
  String get commandPreviewLoading;

  /// No description provided for @commandNoPreview.
  ///
  /// In pl, this message translates to:
  /// **'Brak podglądu'**
  String get commandNoPreview;

  /// No description provided for @commandPreviewFailed.
  ///
  /// In pl, this message translates to:
  /// **'Nie udało się pobrać podglądu'**
  String get commandPreviewFailed;

  /// No description provided for @commandRunning.
  ///
  /// In pl, this message translates to:
  /// **'Wykonywanie komendy…'**
  String get commandRunning;

  /// No description provided for @commandRoomNotFound.
  ///
  /// In pl, this message translates to:
  /// **'Nie znaleziono pokoju {name}.'**
  String commandRoomNotFound(String name);

  /// No description provided for @uiKitSelect.
  ///
  /// In pl, this message translates to:
  /// **'Wybierz'**
  String get uiKitSelect;

  /// No description provided for @uiKitDate.
  ///
  /// In pl, this message translates to:
  /// **'Wybierz datę'**
  String get uiKitDate;

  /// No description provided for @uiKitTime.
  ///
  /// In pl, this message translates to:
  /// **'Wybierz godzinę'**
  String get uiKitTime;

  /// No description provided for @uiKitShowMore.
  ///
  /// In pl, this message translates to:
  /// **'Pokaż więcej'**
  String get uiKitShowMore;

  /// No description provided for @uiKitVideoConference.
  ///
  /// In pl, this message translates to:
  /// **'Rozmowa wideo'**
  String get uiKitVideoConference;

  /// No description provided for @uiKitUnsupported.
  ///
  /// In pl, this message translates to:
  /// **'Ta akcja nie jest jeszcze obsługiwana.'**
  String get uiKitUnsupported;

  /// No description provided for @uiKitFromApp.
  ///
  /// In pl, this message translates to:
  /// **'Od aplikacji'**
  String get uiKitFromApp;

  /// No description provided for @uiKitAppPanel.
  ///
  /// In pl, this message translates to:
  /// **'Aplikacja'**
  String get uiKitAppPanel;

  /// No description provided for @uiKitApps.
  ///
  /// In pl, this message translates to:
  /// **'Aplikacje'**
  String get uiKitApps;

  /// No description provided for @uiKitCallStart.
  ///
  /// In pl, this message translates to:
  /// **'Rozpocznij rozmowę'**
  String get uiKitCallStart;

  /// No description provided for @uiKitCallStartIn.
  ///
  /// In pl, this message translates to:
  /// **'Rozpocznij rozmowę: {name}'**
  String uiKitCallStartIn(String name);

  /// No description provided for @uiKitCallStartButton.
  ///
  /// In pl, this message translates to:
  /// **'Zadzwoń'**
  String get uiKitCallStartButton;

  /// No description provided for @uiKitCalling.
  ///
  /// In pl, this message translates to:
  /// **'Dzwonię'**
  String get uiKitCalling;

  /// No description provided for @uiKitCallingTo.
  ///
  /// In pl, this message translates to:
  /// **'Dzwonię: {name}'**
  String uiKitCallingTo(String name);

  /// No description provided for @uiKitCallIncoming.
  ///
  /// In pl, this message translates to:
  /// **'Połączenie przychodzące od'**
  String get uiKitCallIncoming;

  /// No description provided for @uiKitCallIncomingFrom.
  ///
  /// In pl, this message translates to:
  /// **'Połączenie przychodzące od {name}'**
  String uiKitCallIncomingFrom(String name);

  /// No description provided for @uiKitCallAccept.
  ///
  /// In pl, this message translates to:
  /// **'Odbierz'**
  String get uiKitCallAccept;

  /// No description provided for @uiKitCallDecline.
  ///
  /// In pl, this message translates to:
  /// **'Odrzuć'**
  String get uiKitCallDecline;

  /// No description provided for @uiKitCallMute.
  ///
  /// In pl, this message translates to:
  /// **'Wycisz i schowaj'**
  String get uiKitCallMute;

  /// No description provided for @uiKitCallMic.
  ///
  /// In pl, this message translates to:
  /// **'Mikrofon'**
  String get uiKitCallMic;

  /// No description provided for @uiKitCallCam.
  ///
  /// In pl, this message translates to:
  /// **'Kamera'**
  String get uiKitCallCam;

  /// No description provided for @uiKitCallEnded.
  ///
  /// In pl, this message translates to:
  /// **'Rozmowa zakończona'**
  String get uiKitCallEnded;

  /// No description provided for @uiKitCallAgain.
  ///
  /// In pl, this message translates to:
  /// **'Zadzwoń ponownie'**
  String get uiKitCallAgain;

  /// No description provided for @uiKitCallBack.
  ///
  /// In pl, this message translates to:
  /// **'Oddzwoń'**
  String get uiKitCallBack;

  /// No description provided for @uiKitCallNotAnswered.
  ///
  /// In pl, this message translates to:
  /// **'Nikt nie odebrał'**
  String get uiKitCallNotAnswered;

  /// No description provided for @uiKitCallWaiting.
  ///
  /// In pl, this message translates to:
  /// **'Czekam na odebranie'**
  String get uiKitCallWaiting;

  /// No description provided for @uiKitCallOngoing.
  ///
  /// In pl, this message translates to:
  /// **'Trwa rozmowa'**
  String get uiKitCallOngoing;

  /// No description provided for @uiKitCallJoin.
  ///
  /// In pl, this message translates to:
  /// **'Dołącz'**
  String get uiKitCallJoin;

  /// No description provided for @uiKitCallJoined.
  ///
  /// In pl, this message translates to:
  /// **'dołączyli'**
  String get uiKitCallJoined;

  /// No description provided for @uiKitCallJoinedMore.
  ///
  /// In pl, this message translates to:
  /// **'+{count} dołączyło'**
  String uiKitCallJoinedMore(int count);

  /// No description provided for @uiKitCallJoinedNames.
  ///
  /// In pl, this message translates to:
  /// **'Dołączyli: {names}'**
  String uiKitCallJoinedNames(String names);

  /// No description provided for @uiKitCallNoProvider.
  ///
  /// In pl, this message translates to:
  /// **'Rozmowy wideo nie są skonfigurowane na tym serwerze.'**
  String get uiKitCallNoProvider;

  /// No description provided for @uiKitCallFailed.
  ///
  /// In pl, this message translates to:
  /// **'Nie udało się połączyć z rozmową.'**
  String get uiKitCallFailed;

  /// No description provided for @uiKitCallAcceptFailed.
  ///
  /// In pl, this message translates to:
  /// **'Nie udało się odebrać rozmowy.'**
  String get uiKitCallAcceptFailed;

  /// No description provided for @uiKitCallCanceled.
  ///
  /// In pl, this message translates to:
  /// **'Rozmówca zakończył połączenie.'**
  String get uiKitCallCanceled;

  /// No description provided for @mediaPlay.
  ///
  /// In pl, this message translates to:
  /// **'Odtwórz {name}'**
  String mediaPlay(String name);

  /// No description provided for @mediaPause.
  ///
  /// In pl, this message translates to:
  /// **'Wstrzymaj {name}'**
  String mediaPause(String name);

  /// No description provided for @mediaPosition.
  ///
  /// In pl, this message translates to:
  /// **'Pozycja odtwarzania'**
  String get mediaPosition;

  /// No description provided for @mediaSpeed.
  ///
  /// In pl, this message translates to:
  /// **'Prędkość odtwarzania: {speed}'**
  String mediaSpeed(String speed);

  /// No description provided for @mediaFailed.
  ///
  /// In pl, this message translates to:
  /// **'Nie udało się odtworzyć pliku.'**
  String get mediaFailed;

  /// No description provided for @mediaFullScreen.
  ///
  /// In pl, this message translates to:
  /// **'Pełny ekran'**
  String get mediaFullScreen;

  /// No description provided for @mediaExitFullScreen.
  ///
  /// In pl, this message translates to:
  /// **'Zamknij pełny ekran'**
  String get mediaExitFullScreen;

  /// No description provided for @typingOne.
  ///
  /// In pl, this message translates to:
  /// **'{name} pisze…'**
  String typingOne(String name);

  /// No description provided for @typingTwo.
  ///
  /// In pl, this message translates to:
  /// **'{first} i {second} piszą…'**
  String typingTwo(String first, String second);

  /// No description provided for @typingThree.
  ///
  /// In pl, this message translates to:
  /// **'{first}, {second} i {third} piszą…'**
  String typingThree(String first, String second, String third);

  /// No description provided for @typingMany.
  ///
  /// In pl, this message translates to:
  /// **'{first}, {second} i {count, plural, one{jeszcze {count} osoba} few{jeszcze {count} osoby} many{jeszcze {count} osób} other{jeszcze {count} osoby}} piszą…'**
  String typingMany(String first, String second, int count);

  /// No description provided for @writeBlockLeft.
  ///
  /// In pl, this message translates to:
  /// **'Opuszczono ten pokój. To tylko historia zapisana na tym urządzeniu.'**
  String get writeBlockLeft;

  /// No description provided for @writeBlockArchived.
  ///
  /// In pl, this message translates to:
  /// **'Ten pokój jest zarchiwizowany.'**
  String get writeBlockArchived;

  /// No description provided for @writeBlockBlockedByMe.
  ///
  /// In pl, this message translates to:
  /// **'Ta osoba jest przez Ciebie zablokowana. Odblokuj ją, aby pisać.'**
  String get writeBlockBlockedByMe;

  /// No description provided for @writeBlockBlockedByOther.
  ///
  /// In pl, this message translates to:
  /// **'Nie możesz pisać do tej osoby.'**
  String get writeBlockBlockedByOther;

  /// No description provided for @writeBlockReadOnly.
  ///
  /// In pl, this message translates to:
  /// **'Ten pokój jest tylko do odczytu.'**
  String get writeBlockReadOnly;

  /// No description provided for @writeBlockMuted.
  ///
  /// In pl, this message translates to:
  /// **'Wyciszono Cię w tym pokoju.'**
  String get writeBlockMuted;

  /// No description provided for @actionRetryFailed.
  ///
  /// In pl, this message translates to:
  /// **'Nie udało się wysłać wiadomości.'**
  String get actionRetryFailed;

  /// No description provided for @actionDiscardFailed.
  ///
  /// In pl, this message translates to:
  /// **'Nie udało się usunąć niewysłanej wiadomości.'**
  String get actionDiscardFailed;

  /// No description provided for @actionEditFailed.
  ///
  /// In pl, this message translates to:
  /// **'Nie udało się zapisać zmian.'**
  String get actionEditFailed;

  /// No description provided for @actionDeleteFailed.
  ///
  /// In pl, this message translates to:
  /// **'Nie udało się usunąć wiadomości.'**
  String get actionDeleteFailed;

  /// No description provided for @actionReactFailed.
  ///
  /// In pl, this message translates to:
  /// **'Nie udało się zmienić reakcji.'**
  String get actionReactFailed;

  /// No description provided for @errorMessageTooLong.
  ///
  /// In pl, this message translates to:
  /// **'Wiadomość jest za długa.'**
  String get errorMessageTooLong;

  /// No description provided for @errorEditingBlocked.
  ///
  /// In pl, this message translates to:
  /// **'Tej wiadomości nie można już edytować.'**
  String get errorEditingBlocked;

  /// No description provided for @errorDeletingBlocked.
  ///
  /// In pl, this message translates to:
  /// **'Tej wiadomości nie można już usunąć.'**
  String get errorDeletingBlocked;

  /// No description provided for @previewNoMessages.
  ///
  /// In pl, this message translates to:
  /// **'Brak wiadomości'**
  String get previewNoMessages;

  /// No description provided for @previewYou.
  ///
  /// In pl, this message translates to:
  /// **'Ty: {text}'**
  String previewYou(String text);

  /// No description provided for @previewAuthor.
  ///
  /// In pl, this message translates to:
  /// **'{author}: {text}'**
  String previewAuthor(String author, String text);

  /// No description provided for @previewAttachment.
  ///
  /// In pl, this message translates to:
  /// **'Wysłano załącznik'**
  String get previewAttachment;

  /// No description provided for @previewMessage.
  ///
  /// In pl, this message translates to:
  /// **'Wiadomość'**
  String get previewMessage;

  /// No description provided for @a11yAuthorTime.
  ///
  /// In pl, this message translates to:
  /// **'{author}, {time}'**
  String a11yAuthorTime(String author, String time);

  /// No description provided for @a11yReactions.
  ///
  /// In pl, this message translates to:
  /// **'Reakcje: {list}'**
  String a11yReactions(String list);

  /// No description provided for @a11yReaction.
  ///
  /// In pl, this message translates to:
  /// **'{emoji}: {count, plural, one{{count} osoba} few{{count} osoby} many{{count} osób} other{{count} osoby}}'**
  String a11yReaction(String emoji, int count);

  /// No description provided for @a11yThreadReplies.
  ///
  /// In pl, this message translates to:
  /// **'{count, plural, one{{count} odpowiedź w wątku} few{{count} odpowiedzi w wątku} many{{count} odpowiedzi w wątku} other{{count} odpowiedzi w wątku}}'**
  String a11yThreadReplies(int count);

  /// No description provided for @a11yEdited.
  ///
  /// In pl, this message translates to:
  /// **'Edytowano'**
  String get a11yEdited;

  /// No description provided for @a11ySending.
  ///
  /// In pl, this message translates to:
  /// **'Wysyłanie'**
  String get a11ySending;

  /// No description provided for @a11yNotSent.
  ///
  /// In pl, this message translates to:
  /// **'Nie wysłano'**
  String get a11yNotSent;

  /// No description provided for @a11yWaiting.
  ///
  /// In pl, this message translates to:
  /// **'Czeka na sieć'**
  String get a11yWaiting;

  /// No description provided for @a11yImage.
  ///
  /// In pl, this message translates to:
  /// **'Obraz'**
  String get a11yImage;

  /// No description provided for @a11yAudio.
  ///
  /// In pl, this message translates to:
  /// **'Nagranie dźwiękowe'**
  String get a11yAudio;

  /// No description provided for @a11yVideo.
  ///
  /// In pl, this message translates to:
  /// **'Wideo'**
  String get a11yVideo;

  /// No description provided for @a11yFile.
  ///
  /// In pl, this message translates to:
  /// **'Plik'**
  String get a11yFile;

  /// No description provided for @a11yQuote.
  ///
  /// In pl, this message translates to:
  /// **'Cytat'**
  String get a11yQuote;

  /// No description provided for @a11yAttachmentNamed.
  ///
  /// In pl, this message translates to:
  /// **'{kind}: {name}'**
  String a11yAttachmentNamed(String kind, String name);

  /// No description provided for @directorySearchHint.
  ///
  /// In pl, this message translates to:
  /// **'Szukaj osób i pokoi'**
  String get directorySearchHint;

  /// No description provided for @directorySectionMyRooms.
  ///
  /// In pl, this message translates to:
  /// **'Moje pokoje'**
  String get directorySectionMyRooms;

  /// No description provided for @directorySectionPeople.
  ///
  /// In pl, this message translates to:
  /// **'Osoby'**
  String get directorySectionPeople;

  /// No description provided for @directorySectionChannels.
  ///
  /// In pl, this message translates to:
  /// **'Pozostałe kanały'**
  String get directorySectionChannels;

  /// No description provided for @directoryEmptyQuery.
  ///
  /// In pl, this message translates to:
  /// **'Wpisz nazwę osoby lub pokoju.'**
  String get directoryEmptyQuery;

  /// No description provided for @directorySearching.
  ///
  /// In pl, this message translates to:
  /// **'Szukam…'**
  String get directorySearching;

  /// No description provided for @directoryNoResults.
  ///
  /// In pl, this message translates to:
  /// **'Brak wyników dla „{query}”.'**
  String directoryNoResults(String query);

  /// No description provided for @directorySearchFailed.
  ///
  /// In pl, this message translates to:
  /// **'Nie udało się wyszukać.'**
  String get directorySearchFailed;

  /// No description provided for @directorySelected.
  ///
  /// In pl, this message translates to:
  /// **'{count, plural, one{Wybrano {count} osobę} few{Wybrano {count} osoby} many{Wybrano {count} osób} other{Wybrano {count} osoby}}'**
  String directorySelected(int count);

  /// No description provided for @directoryLimit.
  ///
  /// In pl, this message translates to:
  /// **'Rozmowa grupowa może mieć oprócz Ciebie najwyżej {count, plural, one{{count} osobę} few{{count} osoby} many{{count} osób} other{{count} osoby}}.'**
  String directoryLimit(int count);

  /// No description provided for @directoryStartConversation.
  ///
  /// In pl, this message translates to:
  /// **'Rozpocznij rozmowę'**
  String get directoryStartConversation;

  /// No description provided for @directoryOpenFailed.
  ///
  /// In pl, this message translates to:
  /// **'Nie udało się otworzyć rozmowy.'**
  String get directoryOpenFailed;

  /// No description provided for @directoryTitle.
  ///
  /// In pl, this message translates to:
  /// **'Nowa rozmowa'**
  String get directoryTitle;

  /// No description provided for @directoryClearSearch.
  ///
  /// In pl, this message translates to:
  /// **'Wyczyść'**
  String get directoryClearSearch;

  /// No description provided for @directoryHelp.
  ///
  /// In pl, this message translates to:
  /// **'Zaznacz jedną osobę, aby napisać do niej bezpośrednio, albo kilka, aby założyć rozmowę grupową.'**
  String get directoryHelp;

  /// No description provided for @composerPlaceholder.
  ///
  /// In pl, this message translates to:
  /// **'Wiadomość do {room}'**
  String composerPlaceholder(String room);

  /// No description provided for @composerSend.
  ///
  /// In pl, this message translates to:
  /// **'Wyślij'**
  String get composerSend;

  /// No description provided for @composerSendFailed.
  ///
  /// In pl, this message translates to:
  /// **'Nie udało się wysłać wiadomości.'**
  String get composerSendFailed;

  /// No description provided for @composerEditing.
  ///
  /// In pl, this message translates to:
  /// **'Edytowanie wiadomości'**
  String get composerEditing;

  /// No description provided for @composerEditingHint.
  ///
  /// In pl, this message translates to:
  /// **'Esc anuluje · Enter zapisuje'**
  String get composerEditingHint;

  /// No description provided for @composerToolbar.
  ///
  /// In pl, this message translates to:
  /// **'Formatowanie'**
  String get composerToolbar;

  /// No description provided for @composerMoreFormatting.
  ///
  /// In pl, this message translates to:
  /// **'Więcej formatowania'**
  String get composerMoreFormatting;

  /// No description provided for @composerBold.
  ///
  /// In pl, this message translates to:
  /// **'Pogrubienie'**
  String get composerBold;

  /// No description provided for @composerItalic.
  ///
  /// In pl, this message translates to:
  /// **'Kursywa'**
  String get composerItalic;

  /// No description provided for @composerStrike.
  ///
  /// In pl, this message translates to:
  /// **'Przekreślenie'**
  String get composerStrike;

  /// No description provided for @composerInlineCode.
  ///
  /// In pl, this message translates to:
  /// **'Kod w tekście'**
  String get composerInlineCode;

  /// No description provided for @composerCodeBlock.
  ///
  /// In pl, this message translates to:
  /// **'Blok kodu'**
  String get composerCodeBlock;

  /// No description provided for @composerBulletedList.
  ///
  /// In pl, this message translates to:
  /// **'Lista punktowana'**
  String get composerBulletedList;

  /// No description provided for @composerNumberedList.
  ///
  /// In pl, this message translates to:
  /// **'Lista numerowana'**
  String get composerNumberedList;

  /// No description provided for @composerLink.
  ///
  /// In pl, this message translates to:
  /// **'Link'**
  String get composerLink;

  /// No description provided for @composerCounter.
  ///
  /// In pl, this message translates to:
  /// **'{length} / {max}'**
  String composerCounter(int length, int max);

  /// No description provided for @composerEmoji.
  ///
  /// In pl, this message translates to:
  /// **'Emoji'**
  String get composerEmoji;

  /// No description provided for @composerAttach.
  ///
  /// In pl, this message translates to:
  /// **'Dołącz pliki'**
  String get composerAttach;

  /// No description provided for @composerSuggestionsPeople.
  ///
  /// In pl, this message translates to:
  /// **'Osoby'**
  String get composerSuggestionsPeople;

  /// No description provided for @composerSuggestionsRooms.
  ///
  /// In pl, this message translates to:
  /// **'Kanały'**
  String get composerSuggestionsRooms;

  /// No description provided for @composerSuggestionsEmoji.
  ///
  /// In pl, this message translates to:
  /// **'Emoji'**
  String get composerSuggestionsEmoji;

  /// No description provided for @composerSuggestionRecent.
  ///
  /// In pl, this message translates to:
  /// **'Z ostatnich wiadomości'**
  String get composerSuggestionRecent;

  /// No description provided for @composerMentionAll.
  ///
  /// In pl, this message translates to:
  /// **'Powiadom wszystkich w tym pokoju'**
  String get composerMentionAll;

  /// No description provided for @composerMentionHere.
  ///
  /// In pl, this message translates to:
  /// **'Powiadom aktywnych w tym pokoju'**
  String get composerMentionHere;

  /// No description provided for @composerRemoveQuote.
  ///
  /// In pl, this message translates to:
  /// **'Usuń cytat'**
  String get composerRemoveQuote;

  /// No description provided for @composerQuoteUnavailable.
  ///
  /// In pl, this message translates to:
  /// **'Wiadomość niedostępna'**
  String get composerQuoteUnavailable;

  /// No description provided for @composerDropFiles.
  ///
  /// In pl, this message translates to:
  /// **'Upuść pliki, aby je wysłać'**
  String get composerDropFiles;

  /// No description provided for @composerPickFailed.
  ///
  /// In pl, this message translates to:
  /// **'Nie udało się odczytać plików.'**
  String get composerPickFailed;

  /// No description provided for @attachTakePhoto.
  ///
  /// In pl, this message translates to:
  /// **'Zrób zdjęcie'**
  String get attachTakePhoto;

  /// No description provided for @attachRecordVideo.
  ///
  /// In pl, this message translates to:
  /// **'Nagraj film'**
  String get attachRecordVideo;

  /// No description provided for @attachGallery.
  ///
  /// In pl, this message translates to:
  /// **'Zdjęcia i filmy'**
  String get attachGallery;

  /// No description provided for @attachFiles.
  ///
  /// In pl, this message translates to:
  /// **'Pliki'**
  String get attachFiles;

  /// No description provided for @attachCameraDenied.
  ///
  /// In pl, this message translates to:
  /// **'Aplikacja nie ma dostępu do aparatu. Możesz go włączyć w ustawieniach systemu.'**
  String get attachCameraDenied;

  /// No description provided for @attachPhotosDenied.
  ///
  /// In pl, this message translates to:
  /// **'Aplikacja nie ma dostępu do zdjęć. Możesz go włączyć w ustawieniach systemu.'**
  String get attachPhotosDenied;

  /// No description provided for @attachNoCamera.
  ///
  /// In pl, this message translates to:
  /// **'Na tym urządzeniu nie ma aplikacji aparatu.'**
  String get attachNoCamera;

  /// No description provided for @composerLinkTitle.
  ///
  /// In pl, this message translates to:
  /// **'Dodaj link'**
  String get composerLinkTitle;

  /// No description provided for @composerLinkText.
  ///
  /// In pl, this message translates to:
  /// **'Tekst'**
  String get composerLinkText;

  /// No description provided for @composerLinkUrl.
  ///
  /// In pl, this message translates to:
  /// **'Adres URL'**
  String get composerLinkUrl;

  /// No description provided for @composerLinkUrlRequired.
  ///
  /// In pl, this message translates to:
  /// **'Podaj adres'**
  String get composerLinkUrlRequired;

  /// No description provided for @composerLinkUrlInvalid.
  ///
  /// In pl, this message translates to:
  /// **'Nieprawidłowy adres'**
  String get composerLinkUrlInvalid;

  /// No description provided for @composerLinkAdd.
  ///
  /// In pl, this message translates to:
  /// **'Dodaj'**
  String get composerLinkAdd;

  /// No description provided for @voiceRecord.
  ///
  /// In pl, this message translates to:
  /// **'Wiadomość głosowa'**
  String get voiceRecord;

  /// No description provided for @voiceRecorder.
  ///
  /// In pl, this message translates to:
  /// **'Nagrywanie wiadomości głosowej'**
  String get voiceRecorder;

  /// No description provided for @voiceCancel.
  ///
  /// In pl, this message translates to:
  /// **'Anuluj nagrywanie'**
  String get voiceCancel;

  /// No description provided for @voiceFinish.
  ///
  /// In pl, this message translates to:
  /// **'Zakończ nagrywanie i wyślij'**
  String get voiceFinish;

  /// No description provided for @voiceRecordingDisabled.
  ///
  /// In pl, this message translates to:
  /// **'Nagrywanie wiadomości głosowych jest wyłączone'**
  String get voiceRecordingDisabled;

  /// No description provided for @voiceUploadDisabled.
  ///
  /// In pl, this message translates to:
  /// **'Wysyłanie plików jest wyłączone'**
  String get voiceUploadDisabled;

  /// No description provided for @voiceTypeNotAllowed.
  ///
  /// In pl, this message translates to:
  /// **'Serwer nie przyjmuje nagrań'**
  String get voiceTypeNotAllowed;

  /// No description provided for @voicePermissionDenied.
  ///
  /// In pl, this message translates to:
  /// **'Potrzebny dostęp do mikrofonu'**
  String get voicePermissionDenied;

  /// No description provided for @voicePermissionPermanentlyDenied.
  ///
  /// In pl, this message translates to:
  /// **'Dostęp do mikrofonu jest wyłączony. Włącz go w ustawieniach systemu.'**
  String get voicePermissionPermanentlyDenied;

  /// No description provided for @voiceUnavailable.
  ///
  /// In pl, this message translates to:
  /// **'Nagrywanie niedostępne na tym urządzeniu'**
  String get voiceUnavailable;

  /// No description provided for @voiceUnavailableLinux.
  ///
  /// In pl, this message translates to:
  /// **'Nagrywanie niedostępne: potrzebne są programy parecord i pactl (pakiet pulseaudio-utils) oraz ffmpeg, a także działający serwer dźwięku.'**
  String get voiceUnavailableLinux;

  /// No description provided for @voiceTooShort.
  ///
  /// In pl, this message translates to:
  /// **'Nagranie jest za krótkie'**
  String get voiceTooShort;

  /// No description provided for @voiceTooLarge.
  ///
  /// In pl, this message translates to:
  /// **'Nagranie przekracza limit rozmiaru pliku'**
  String get voiceTooLarge;

  /// No description provided for @voiceLimitReached.
  ///
  /// In pl, this message translates to:
  /// **'Osiągnięto limit nagrania. Wyślij je albo odrzuć.'**
  String get voiceLimitReached;

  /// No description provided for @voiceInterrupted.
  ///
  /// In pl, this message translates to:
  /// **'Nagrywanie przerwane. Wyślij nagranie albo je odrzuć.'**
  String get voiceInterrupted;

  /// No description provided for @voiceDiscarded.
  ///
  /// In pl, this message translates to:
  /// **'Nagrywanie przerwane, nagranie nie zostało wysłane.'**
  String get voiceDiscarded;

  /// No description provided for @emojiPicker.
  ///
  /// In pl, this message translates to:
  /// **'Wybór emoji'**
  String get emojiPicker;

  /// No description provided for @emojiSearch.
  ///
  /// In pl, this message translates to:
  /// **'Szukaj'**
  String get emojiSearch;

  /// No description provided for @emojiRecent.
  ///
  /// In pl, this message translates to:
  /// **'Ostatnio używane'**
  String get emojiRecent;

  /// No description provided for @emojiRecentEmpty.
  ///
  /// In pl, this message translates to:
  /// **'Brak emoji'**
  String get emojiRecentEmpty;

  /// No description provided for @emojiCustom.
  ///
  /// In pl, this message translates to:
  /// **'Własne serwera'**
  String get emojiCustom;

  /// No description provided for @emojiSearchEmpty.
  ///
  /// In pl, this message translates to:
  /// **'Brak pasujących emoji'**
  String get emojiSearchEmpty;

  /// No description provided for @emojiGroupSmileys.
  ///
  /// In pl, this message translates to:
  /// **'Buźki i ludzie'**
  String get emojiGroupSmileys;

  /// No description provided for @emojiGroupNature.
  ///
  /// In pl, this message translates to:
  /// **'Zwierzęta i natura'**
  String get emojiGroupNature;

  /// No description provided for @emojiGroupFood.
  ///
  /// In pl, this message translates to:
  /// **'Jedzenie i napoje'**
  String get emojiGroupFood;

  /// No description provided for @emojiGroupActivities.
  ///
  /// In pl, this message translates to:
  /// **'Aktywności'**
  String get emojiGroupActivities;

  /// No description provided for @emojiGroupTravel.
  ///
  /// In pl, this message translates to:
  /// **'Podróże i miejsca'**
  String get emojiGroupTravel;

  /// No description provided for @emojiGroupObjects.
  ///
  /// In pl, this message translates to:
  /// **'Przedmioty'**
  String get emojiGroupObjects;

  /// No description provided for @emojiGroupSymbols.
  ///
  /// In pl, this message translates to:
  /// **'Symbole'**
  String get emojiGroupSymbols;

  /// No description provided for @emojiGroupFlags.
  ///
  /// In pl, this message translates to:
  /// **'Flagi'**
  String get emojiGroupFlags;

  /// No description provided for @emojiSkinTone.
  ///
  /// In pl, this message translates to:
  /// **'Odcień skóry'**
  String get emojiSkinTone;

  /// No description provided for @emojiSkinToneDefault.
  ///
  /// In pl, this message translates to:
  /// **'Bez odcienia'**
  String get emojiSkinToneDefault;

  /// No description provided for @emojiSkinToneValue.
  ///
  /// In pl, this message translates to:
  /// **'Odcień {tone}'**
  String emojiSkinToneValue(int tone);

  /// No description provided for @uploadRejectedDisabled.
  ///
  /// In pl, this message translates to:
  /// **'Wysyłanie plików jest wyłączone na serwerze.'**
  String get uploadRejectedDisabled;

  /// No description provided for @uploadRejectedDirect.
  ///
  /// In pl, this message translates to:
  /// **'W rozmowach bezpośrednich nie można wysyłać plików.'**
  String get uploadRejectedDirect;

  /// No description provided for @uploadRejectedEmpty.
  ///
  /// In pl, this message translates to:
  /// **'Plik {name} jest pusty.'**
  String uploadRejectedEmpty(String name);

  /// No description provided for @uploadRejectedTooLarge.
  ///
  /// In pl, this message translates to:
  /// **'Plik {name} jest większy niż {max}.'**
  String uploadRejectedTooLarge(String name, String max);

  /// No description provided for @uploadRejectedType.
  ///
  /// In pl, this message translates to:
  /// **'Serwer nie przyjmuje plików tego typu ({name}).'**
  String uploadRejectedType(String name);

  /// No description provided for @uploadQueued.
  ///
  /// In pl, this message translates to:
  /// **'Czeka…'**
  String get uploadQueued;

  /// No description provided for @uploadProgress.
  ///
  /// In pl, this message translates to:
  /// **'Wysyłanie… {percent}%'**
  String uploadProgress(int percent);

  /// No description provided for @uploadConfirming.
  ///
  /// In pl, this message translates to:
  /// **'Tworzenie wiadomości…'**
  String get uploadConfirming;

  /// No description provided for @uploadUncertain.
  ///
  /// In pl, this message translates to:
  /// **'Nie wiadomo, czy plik został wysłany. Ponów, aby sprawdzić.'**
  String get uploadUncertain;

  /// No description provided for @uploadFailed.
  ///
  /// In pl, this message translates to:
  /// **'Nie udało się wysłać pliku.'**
  String get uploadFailed;

  /// No description provided for @uploadCancelled.
  ///
  /// In pl, this message translates to:
  /// **'Wysyłanie przerwane'**
  String get uploadCancelled;

  /// No description provided for @uploadRetryNamed.
  ///
  /// In pl, this message translates to:
  /// **'Ponów wysyłanie {name}'**
  String uploadRetryNamed(String name);

  /// No description provided for @uploadCancelNamed.
  ///
  /// In pl, this message translates to:
  /// **'Przerwij wysyłanie {name}'**
  String uploadCancelNamed(String name);

  /// No description provided for @uploadDismissNamed.
  ///
  /// In pl, this message translates to:
  /// **'Usuń {name} z listy'**
  String uploadDismissNamed(String name);

  /// No description provided for @uploadPreparing.
  ///
  /// In pl, this message translates to:
  /// **'Usuwanie położenia…'**
  String get uploadPreparing;

  /// No description provided for @uploadLocationFailed.
  ///
  /// In pl, this message translates to:
  /// **'Nie udało się usunąć położenia z tego pliku, więc nie został wysłany.'**
  String get uploadLocationFailed;

  /// No description provided for @uploadSendWithLocation.
  ///
  /// In pl, this message translates to:
  /// **'Wyślij z położeniem'**
  String get uploadSendWithLocation;

  /// No description provided for @uploadSendWithLocationNamed.
  ///
  /// In pl, this message translates to:
  /// **'Wyślij {name} z położeniem'**
  String uploadSendWithLocationNamed(String name);

  /// No description provided for @uploadsLabel.
  ///
  /// In pl, this message translates to:
  /// **'Wysyłane pliki'**
  String get uploadsLabel;

  /// No description provided for @uploadDialogTitle.
  ///
  /// In pl, this message translates to:
  /// **'{count, plural, one{Wyślij plik} few{Wyślij {count} pliki} many{Wyślij {count} plików} other{Wyślij {count} pliku}}'**
  String uploadDialogTitle(int count);

  /// No description provided for @uploadRemove.
  ///
  /// In pl, this message translates to:
  /// **'Usuń {name}'**
  String uploadRemove(String name);

  /// No description provided for @uploadDescription.
  ///
  /// In pl, this message translates to:
  /// **'Opis'**
  String get uploadDescription;

  /// No description provided for @uploadDescriptionHint.
  ///
  /// In pl, this message translates to:
  /// **'Opis pliku (opcjonalnie)'**
  String get uploadDescriptionHint;

  /// No description provided for @roomInfoHide.
  ///
  /// In pl, this message translates to:
  /// **'Ukryj'**
  String get roomInfoHide;

  /// No description provided for @roomInfoReopen.
  ///
  /// In pl, this message translates to:
  /// **'Pokaż na liście'**
  String get roomInfoReopen;

  /// No description provided for @roomInfoEdit.
  ///
  /// In pl, this message translates to:
  /// **'Edytuj'**
  String get roomInfoEdit;

  /// No description provided for @roomInfoLeave.
  ///
  /// In pl, this message translates to:
  /// **'Opuść'**
  String get roomInfoLeave;

  /// No description provided for @roomInfoArchive.
  ///
  /// In pl, this message translates to:
  /// **'Archiwizuj'**
  String get roomInfoArchive;

  /// No description provided for @roomInfoUnarchive.
  ///
  /// In pl, this message translates to:
  /// **'Przywróć z archiwum'**
  String get roomInfoUnarchive;

  /// No description provided for @roomInfoDelete.
  ///
  /// In pl, this message translates to:
  /// **'Usuń'**
  String get roomInfoDelete;

  /// No description provided for @roomInfoMore.
  ///
  /// In pl, this message translates to:
  /// **'Więcej akcji pokoju'**
  String get roomInfoMore;

  /// No description provided for @roomInfoHideTitle.
  ///
  /// In pl, this message translates to:
  /// **'Ukryć pokój?'**
  String get roomInfoHideTitle;

  /// No description provided for @roomInfoHideBody.
  ///
  /// In pl, this message translates to:
  /// **'Pokój {name} zniknie z listy. Wróci, gdy ktoś napisze albo otworzysz go z katalogu.'**
  String roomInfoHideBody(String name);

  /// No description provided for @roomInfoLeaveTitle.
  ///
  /// In pl, this message translates to:
  /// **'Opuścić pokój?'**
  String get roomInfoLeaveTitle;

  /// No description provided for @roomInfoLeaveBody.
  ///
  /// In pl, this message translates to:
  /// **'Czy na pewno chcesz opuścić pokój {name}?'**
  String roomInfoLeaveBody(String name);

  /// No description provided for @roomInfoArchiveTitle.
  ///
  /// In pl, this message translates to:
  /// **'Zarchiwizować pokój?'**
  String get roomInfoArchiveTitle;

  /// No description provided for @roomInfoArchiveBody.
  ///
  /// In pl, this message translates to:
  /// **'W pokoju {name} nie będzie można pisać, dopóki nie wróci z archiwum.'**
  String roomInfoArchiveBody(String name);

  /// No description provided for @roomInfoUnarchiveTitle.
  ///
  /// In pl, this message translates to:
  /// **'Przywrócić pokój z archiwum?'**
  String get roomInfoUnarchiveTitle;

  /// No description provided for @roomInfoUnarchiveBody.
  ///
  /// In pl, this message translates to:
  /// **'W pokoju {name} znów będzie można pisać.'**
  String roomInfoUnarchiveBody(String name);

  /// No description provided for @roomInfoDeleteTitle.
  ///
  /// In pl, this message translates to:
  /// **'Usunąć pokój?'**
  String get roomInfoDeleteTitle;

  /// No description provided for @roomInfoDeleteBody.
  ///
  /// In pl, this message translates to:
  /// **'Pokój {name} i wszystkie jego wiadomości zostaną usunięte. Tego nie da się cofnąć.'**
  String roomInfoDeleteBody(String name);

  /// No description provided for @roomInfoTeamTitle.
  ///
  /// In pl, this message translates to:
  /// **'Informacje o zespole'**
  String get roomInfoTeamTitle;

  /// No description provided for @roomInfoLastOwner.
  ///
  /// In pl, this message translates to:
  /// **'Jesteś ostatnim właścicielem. Przed wyjściem nadaj komuś rolę właściciela.'**
  String get roomInfoLastOwner;

  /// No description provided for @roomInfoArchived.
  ///
  /// In pl, this message translates to:
  /// **'Zarchiwizowany'**
  String get roomInfoArchived;

  /// No description provided for @roomInfoDescription.
  ///
  /// In pl, this message translates to:
  /// **'Opis'**
  String get roomInfoDescription;

  /// No description provided for @roomInfoAnnouncement.
  ///
  /// In pl, this message translates to:
  /// **'Ogłoszenie'**
  String get roomInfoAnnouncement;

  /// No description provided for @roomInfoTopic.
  ///
  /// In pl, this message translates to:
  /// **'Temat'**
  String get roomInfoTopic;

  /// No description provided for @roomInfoLoadFailed.
  ///
  /// In pl, this message translates to:
  /// **'Nie udało się wczytać informacji o pokoju.'**
  String get roomInfoLoadFailed;

  /// No description provided for @roomEditAvatarUpload.
  ///
  /// In pl, this message translates to:
  /// **'Wgraj awatar'**
  String get roomEditAvatarUpload;

  /// No description provided for @roomEditAvatarReset.
  ///
  /// In pl, this message translates to:
  /// **'Przywróć domyślny'**
  String get roomEditAvatarReset;

  /// No description provided for @roomEditName.
  ///
  /// In pl, this message translates to:
  /// **'Nazwa'**
  String get roomEditName;

  /// No description provided for @roomEditNameRequired.
  ///
  /// In pl, this message translates to:
  /// **'Podaj nazwę'**
  String get roomEditNameRequired;

  /// No description provided for @roomEditNameTaken.
  ///
  /// In pl, this message translates to:
  /// **'Ta nazwa jest zajęta'**
  String get roomEditNameTaken;

  /// No description provided for @roomEditNameInvalid.
  ///
  /// In pl, this message translates to:
  /// **'Nazwa zawiera niedozwolone znaki'**
  String get roomEditNameInvalid;

  /// No description provided for @roomEditTopic.
  ///
  /// In pl, this message translates to:
  /// **'Temat'**
  String get roomEditTopic;

  /// No description provided for @roomEditAnnouncement.
  ///
  /// In pl, this message translates to:
  /// **'Ogłoszenie'**
  String get roomEditAnnouncement;

  /// No description provided for @roomEditDescription.
  ///
  /// In pl, this message translates to:
  /// **'Opis'**
  String get roomEditDescription;

  /// No description provided for @roomEditPrivate.
  ///
  /// In pl, this message translates to:
  /// **'Prywatny'**
  String get roomEditPrivate;

  /// No description provided for @roomEditPrivateHint.
  ///
  /// In pl, this message translates to:
  /// **'Dołączyć można tylko z zaproszeniem.'**
  String get roomEditPrivateHint;

  /// No description provided for @roomEditReadOnly.
  ///
  /// In pl, this message translates to:
  /// **'Tylko do odczytu'**
  String get roomEditReadOnly;

  /// No description provided for @roomEditReadOnlyHint.
  ///
  /// In pl, this message translates to:
  /// **'Pisać mogą tylko osoby z uprawnieniem.'**
  String get roomEditReadOnlyHint;

  /// No description provided for @roomEditReactWhenReadOnly.
  ///
  /// In pl, this message translates to:
  /// **'Reakcje w trybie tylko do odczytu'**
  String get roomEditReactWhenReadOnly;

  /// No description provided for @roomEditPassword.
  ///
  /// In pl, this message translates to:
  /// **'Hasło do pokoju'**
  String get roomEditPassword;

  /// No description provided for @roomEditPasswordKeep.
  ///
  /// In pl, this message translates to:
  /// **'Bez zmian'**
  String get roomEditPasswordKeep;

  /// No description provided for @roomEditSave.
  ///
  /// In pl, this message translates to:
  /// **'Zapisz'**
  String get roomEditSave;

  /// No description provided for @roomEditSaved.
  ///
  /// In pl, this message translates to:
  /// **'Zapisano ustawienia pokoju'**
  String get roomEditSaved;

  /// No description provided for @membersSearch.
  ///
  /// In pl, this message translates to:
  /// **'Szukaj członków'**
  String get membersSearch;

  /// No description provided for @membersSearchClear.
  ///
  /// In pl, this message translates to:
  /// **'Wyczyść wyszukiwanie'**
  String get membersSearchClear;

  /// No description provided for @membersStatusFilter.
  ///
  /// In pl, this message translates to:
  /// **'Pokaż'**
  String get membersStatusFilter;

  /// No description provided for @membersOnline.
  ///
  /// In pl, this message translates to:
  /// **'Dostępni'**
  String get membersOnline;

  /// No description provided for @membersAll.
  ///
  /// In pl, this message translates to:
  /// **'Wszyscy'**
  String get membersAll;

  /// No description provided for @membersShowing.
  ///
  /// In pl, this message translates to:
  /// **'Widoczni: {count} z {total}'**
  String membersShowing(int count, int total);

  /// No description provided for @membersGroupOwners.
  ///
  /// In pl, this message translates to:
  /// **'Właściciele'**
  String get membersGroupOwners;

  /// No description provided for @membersGroupModerators.
  ///
  /// In pl, this message translates to:
  /// **'Moderatorzy'**
  String get membersGroupModerators;

  /// No description provided for @membersGroupMembers.
  ///
  /// In pl, this message translates to:
  /// **'Członkowie'**
  String get membersGroupMembers;

  /// No description provided for @membersEmpty.
  ///
  /// In pl, this message translates to:
  /// **'Brak członków do pokazania'**
  String get membersEmpty;

  /// No description provided for @membersLoadFailed.
  ///
  /// In pl, this message translates to:
  /// **'Nie udało się wczytać członków.'**
  String get membersLoadFailed;

  /// No description provided for @membersActions.
  ///
  /// In pl, this message translates to:
  /// **'Akcje: {name}'**
  String membersActions(String name);

  /// No description provided for @membersRoleOwner.
  ///
  /// In pl, this message translates to:
  /// **'Właściciel'**
  String get membersRoleOwner;

  /// No description provided for @membersRoleModerator.
  ///
  /// In pl, this message translates to:
  /// **'Moderator'**
  String get membersRoleModerator;

  /// No description provided for @membersRoleLeader.
  ///
  /// In pl, this message translates to:
  /// **'Lider'**
  String get membersRoleLeader;

  /// No description provided for @membersSetOwner.
  ///
  /// In pl, this message translates to:
  /// **'Nadaj rolę właściciela'**
  String get membersSetOwner;

  /// No description provided for @membersRemoveOwner.
  ///
  /// In pl, this message translates to:
  /// **'Odbierz rolę właściciela'**
  String get membersRemoveOwner;

  /// No description provided for @membersSetLeader.
  ///
  /// In pl, this message translates to:
  /// **'Nadaj rolę lidera'**
  String get membersSetLeader;

  /// No description provided for @membersRemoveLeader.
  ///
  /// In pl, this message translates to:
  /// **'Odbierz rolę lidera'**
  String get membersRemoveLeader;

  /// No description provided for @membersSetModerator.
  ///
  /// In pl, this message translates to:
  /// **'Nadaj rolę moderatora'**
  String get membersSetModerator;

  /// No description provided for @membersRemoveModerator.
  ///
  /// In pl, this message translates to:
  /// **'Odbierz rolę moderatora'**
  String get membersRemoveModerator;

  /// No description provided for @membersIgnore.
  ///
  /// In pl, this message translates to:
  /// **'Ignoruj'**
  String get membersIgnore;

  /// No description provided for @membersUnignore.
  ///
  /// In pl, this message translates to:
  /// **'Przestań ignorować'**
  String get membersUnignore;

  /// No description provided for @membersMute.
  ///
  /// In pl, this message translates to:
  /// **'Wycisz'**
  String get membersMute;

  /// No description provided for @membersUnmute.
  ///
  /// In pl, this message translates to:
  /// **'Pozwól pisać'**
  String get membersUnmute;

  /// No description provided for @membersRemove.
  ///
  /// In pl, this message translates to:
  /// **'Usuń z pokoju'**
  String get membersRemove;

  /// No description provided for @membersBan.
  ///
  /// In pl, this message translates to:
  /// **'Zablokuj w pokoju'**
  String get membersBan;

  /// No description provided for @membersMuteTitle.
  ///
  /// In pl, this message translates to:
  /// **'Wyciszyć użytkownika?'**
  String get membersMuteTitle;

  /// No description provided for @membersMuteBody.
  ///
  /// In pl, this message translates to:
  /// **'{name} nie będzie mógł pisać w tym pokoju.'**
  String membersMuteBody(String name);

  /// No description provided for @membersRemoveTitle.
  ///
  /// In pl, this message translates to:
  /// **'Usunąć z pokoju?'**
  String get membersRemoveTitle;

  /// No description provided for @membersRemoveBody.
  ///
  /// In pl, this message translates to:
  /// **'{name} zostanie usunięty z pokoju.'**
  String membersRemoveBody(String name);

  /// No description provided for @membersBanTitle.
  ///
  /// In pl, this message translates to:
  /// **'Zablokować w pokoju?'**
  String get membersBanTitle;

  /// No description provided for @membersBanBody.
  ///
  /// In pl, this message translates to:
  /// **'{name} zostanie usunięty z pokoju i nie będzie mógł do niego wrócić.'**
  String membersBanBody(String name);

  /// No description provided for @membersAdd.
  ///
  /// In pl, this message translates to:
  /// **'Dodaj'**
  String get membersAdd;

  /// No description provided for @membersChooseUsers.
  ///
  /// In pl, this message translates to:
  /// **'Wybierz osoby'**
  String get membersChooseUsers;

  /// No description provided for @membersAddSelected.
  ///
  /// In pl, this message translates to:
  /// **'Dodaj wybrane'**
  String get membersAddSelected;

  /// No description provided for @membersAdded.
  ///
  /// In pl, this message translates to:
  /// **'{count, plural, one{Dodano {count} osobę} few{Dodano {count} osoby} many{Dodano {count} osób} other{Dodano {count} osoby}}'**
  String membersAdded(int count);

  /// No description provided for @membersInviteLink.
  ///
  /// In pl, this message translates to:
  /// **'Link zaproszenia'**
  String get membersInviteLink;

  /// No description provided for @membersInviteDays.
  ///
  /// In pl, this message translates to:
  /// **'Wygasa po'**
  String get membersInviteDays;

  /// No description provided for @membersInviteDaysValue.
  ///
  /// In pl, this message translates to:
  /// **'{count, plural, one{{count} dniu} other{{count} dniach}}'**
  String membersInviteDaysValue(int count);

  /// No description provided for @membersInviteUses.
  ///
  /// In pl, this message translates to:
  /// **'Najwięcej użyć'**
  String get membersInviteUses;

  /// No description provided for @membersInviteUsesValue.
  ///
  /// In pl, this message translates to:
  /// **'{count, plural, one{{count} użycie} few{{count} użycia} many{{count} użyć} other{{count} użycia}}'**
  String membersInviteUsesValue(int count);

  /// No description provided for @membersInviteNoLimit.
  ///
  /// In pl, this message translates to:
  /// **'Bez limitu'**
  String get membersInviteNoLimit;

  /// No description provided for @membersInviteGenerate.
  ///
  /// In pl, this message translates to:
  /// **'Utwórz nowy link'**
  String get membersInviteGenerate;

  /// No description provided for @membersInviteCopy.
  ///
  /// In pl, this message translates to:
  /// **'Kopiuj link'**
  String get membersInviteCopy;

  /// No description provided for @membersInviteCopied.
  ///
  /// In pl, this message translates to:
  /// **'Skopiowano link'**
  String get membersInviteCopied;

  /// No description provided for @membersInviteForever.
  ///
  /// In pl, this message translates to:
  /// **'Link nie wygasa.'**
  String get membersInviteForever;

  /// No description provided for @membersInviteExpires.
  ///
  /// In pl, this message translates to:
  /// **'{count, plural, one{Link wygaśnie za {count} dzień.} other{Link wygaśnie za {count} dni.}}'**
  String membersInviteExpires(int count);

  /// No description provided for @userInfoDirect.
  ///
  /// In pl, this message translates to:
  /// **'Napisz'**
  String get userInfoDirect;

  /// No description provided for @userInfoMention.
  ///
  /// In pl, this message translates to:
  /// **'Wspomnij'**
  String get userInfoMention;

  /// No description provided for @userInfoMore.
  ///
  /// In pl, this message translates to:
  /// **'Więcej akcji użytkownika'**
  String get userInfoMore;

  /// No description provided for @userInfoBlocked.
  ///
  /// In pl, this message translates to:
  /// **'Zablokowany'**
  String get userInfoBlocked;

  /// No description provided for @userInfoBio.
  ///
  /// In pl, this message translates to:
  /// **'O mnie'**
  String get userInfoBio;

  /// No description provided for @userInfoNickname.
  ///
  /// In pl, this message translates to:
  /// **'Pseudonim'**
  String get userInfoNickname;

  /// No description provided for @userInfoLocalTime.
  ///
  /// In pl, this message translates to:
  /// **'Czas lokalny'**
  String get userInfoLocalTime;

  /// No description provided for @userInfoLoadFailed.
  ///
  /// In pl, this message translates to:
  /// **'Nie udało się wczytać informacji o użytkowniku.'**
  String get userInfoLoadFailed;

  /// No description provided for @userInfoBlock.
  ///
  /// In pl, this message translates to:
  /// **'Zablokuj'**
  String get userInfoBlock;

  /// No description provided for @userInfoUnblock.
  ///
  /// In pl, this message translates to:
  /// **'Odblokuj'**
  String get userInfoUnblock;

  /// No description provided for @userInfoBlockTitle.
  ///
  /// In pl, this message translates to:
  /// **'Zablokować użytkownika?'**
  String get userInfoBlockTitle;

  /// No description provided for @userInfoBlockBody.
  ///
  /// In pl, this message translates to:
  /// **'{name} nie będzie mógł pisać do Ciebie w tej rozmowie.'**
  String userInfoBlockBody(String name);

  /// No description provided for @userInfoReport.
  ///
  /// In pl, this message translates to:
  /// **'Zgłoś'**
  String get userInfoReport;

  /// No description provided for @userInfoReportTitle.
  ///
  /// In pl, this message translates to:
  /// **'Zgłoś: {name}'**
  String userInfoReportTitle(String name);

  /// No description provided for @userInfoReportReason.
  ///
  /// In pl, this message translates to:
  /// **'Powód zgłoszenia'**
  String get userInfoReportReason;

  /// No description provided for @userInfoReported.
  ///
  /// In pl, this message translates to:
  /// **'Zgłoszenie wysłane'**
  String get userInfoReported;

  /// No description provided for @roomNotifyMute.
  ///
  /// In pl, this message translates to:
  /// **'Wycisz powiadomienia'**
  String get roomNotifyMute;

  /// No description provided for @roomNotifyMuteHint.
  ///
  /// In pl, this message translates to:
  /// **'Bez powiadomień z tego pokoju.'**
  String get roomNotifyMuteHint;

  /// No description provided for @roomNotifyMuteGroup.
  ///
  /// In pl, this message translates to:
  /// **'Wycisz @all i @here'**
  String get roomNotifyMuteGroup;

  /// No description provided for @roomNotifyHideUnread.
  ///
  /// In pl, this message translates to:
  /// **'Ukryj licznik nieprzeczytanych'**
  String get roomNotifyHideUnread;

  /// No description provided for @roomNotifyHideMentions.
  ///
  /// In pl, this message translates to:
  /// **'Ukryj licznik wzmianek'**
  String get roomNotifyHideMentions;

  /// No description provided for @roomNotifyDesktop.
  ///
  /// In pl, this message translates to:
  /// **'Komputer'**
  String get roomNotifyDesktop;

  /// No description provided for @roomNotifyMobile.
  ///
  /// In pl, this message translates to:
  /// **'Telefon'**
  String get roomNotifyMobile;

  /// No description provided for @roomNotifyEmail.
  ///
  /// In pl, this message translates to:
  /// **'E-mail'**
  String get roomNotifyEmail;

  /// No description provided for @roomNotifySound.
  ///
  /// In pl, this message translates to:
  /// **'Dźwięk'**
  String get roomNotifySound;

  /// No description provided for @roomNotifyPlaySound.
  ///
  /// In pl, this message translates to:
  /// **'Odtwórz dźwięk'**
  String get roomNotifyPlaySound;

  /// No description provided for @roomNotifyDefault.
  ///
  /// In pl, this message translates to:
  /// **'Domyślnie'**
  String get roomNotifyDefault;

  /// No description provided for @roomNotifyAll.
  ///
  /// In pl, this message translates to:
  /// **'Wszystkie wiadomości'**
  String get roomNotifyAll;

  /// No description provided for @roomNotifyMentions.
  ///
  /// In pl, this message translates to:
  /// **'Wzmianki'**
  String get roomNotifyMentions;

  /// No description provided for @roomNotifyNothing.
  ///
  /// In pl, this message translates to:
  /// **'Nic'**
  String get roomNotifyNothing;

  /// No description provided for @roomNotifySave.
  ///
  /// In pl, this message translates to:
  /// **'Zapisz'**
  String get roomNotifySave;

  /// No description provided for @roomNotifySaved.
  ///
  /// In pl, this message translates to:
  /// **'Zapisano powiadomienia'**
  String get roomNotifySaved;

  /// No description provided for @roomJoin.
  ///
  /// In pl, this message translates to:
  /// **'Dołącz'**
  String get roomJoin;

  /// No description provided for @roomJoinHint.
  ///
  /// In pl, this message translates to:
  /// **'Nie należysz do tego pokoju.'**
  String get roomJoinHint;

  /// No description provided for @roomJoinPassword.
  ///
  /// In pl, this message translates to:
  /// **'Hasło do pokoju'**
  String get roomJoinPassword;

  /// No description provided for @roomJoinWrongPassword.
  ///
  /// In pl, this message translates to:
  /// **'Nieprawidłowe hasło'**
  String get roomJoinWrongPassword;

  /// No description provided for @roomJoinNotAllowed.
  ///
  /// In pl, this message translates to:
  /// **'Nie możesz dołączyć do tego pokoju.'**
  String get roomJoinNotAllowed;

  /// No description provided for @roomJoinNoPreview.
  ///
  /// In pl, this message translates to:
  /// **'Podgląd wiadomości jest wyłączony. Dołącz, aby je zobaczyć.'**
  String get roomJoinNoPreview;

  /// No description provided for @roomJoinEmpty.
  ///
  /// In pl, this message translates to:
  /// **'W tym pokoju nie ma jeszcze wiadomości.'**
  String get roomJoinEmpty;

  /// No description provided for @roomJoinLoadOlder.
  ///
  /// In pl, this message translates to:
  /// **'Wczytaj starsze'**
  String get roomJoinLoadOlder;

  /// No description provided for @roomJoinLoadFailed.
  ///
  /// In pl, this message translates to:
  /// **'Nie udało się wczytać podglądu pokoju.'**
  String get roomJoinLoadFailed;

  /// No description provided for @createNew.
  ///
  /// In pl, this message translates to:
  /// **'Utwórz nowe'**
  String get createNew;

  /// No description provided for @createDirect.
  ///
  /// In pl, this message translates to:
  /// **'Wiadomość bezpośrednia'**
  String get createDirect;

  /// No description provided for @createDiscussion.
  ///
  /// In pl, this message translates to:
  /// **'Dyskusja'**
  String get createDiscussion;

  /// No description provided for @createChannel.
  ///
  /// In pl, this message translates to:
  /// **'Kanał'**
  String get createChannel;

  /// No description provided for @createTeam.
  ///
  /// In pl, this message translates to:
  /// **'Zespół'**
  String get createTeam;

  /// No description provided for @createChannelTitle.
  ///
  /// In pl, this message translates to:
  /// **'Utwórz kanał'**
  String get createChannelTitle;

  /// No description provided for @createTeamTitle.
  ///
  /// In pl, this message translates to:
  /// **'Utwórz zespół'**
  String get createTeamTitle;

  /// No description provided for @createName.
  ///
  /// In pl, this message translates to:
  /// **'Nazwa'**
  String get createName;

  /// No description provided for @createNameHint.
  ///
  /// In pl, this message translates to:
  /// **'Bez spacji i znaków specjalnych.'**
  String get createNameHint;

  /// No description provided for @createNameChecking.
  ///
  /// In pl, this message translates to:
  /// **'Sprawdzanie…'**
  String get createNameChecking;

  /// No description provided for @createNameAvailable.
  ///
  /// In pl, this message translates to:
  /// **'Nazwa dostępna'**
  String get createNameAvailable;

  /// No description provided for @createNameInvalid.
  ///
  /// In pl, this message translates to:
  /// **'Nazwa zawiera niedozwolone znaki'**
  String get createNameInvalid;

  /// No description provided for @createNameTaken.
  ///
  /// In pl, this message translates to:
  /// **'Ta nazwa jest zajęta'**
  String get createNameTaken;

  /// No description provided for @createTopic.
  ///
  /// In pl, this message translates to:
  /// **'Temat'**
  String get createTopic;

  /// No description provided for @createTopicHint.
  ///
  /// In pl, this message translates to:
  /// **'Widoczny w nagłówku pokoju'**
  String get createTopicHint;

  /// No description provided for @createMembers.
  ///
  /// In pl, this message translates to:
  /// **'Członkowie'**
  String get createMembers;

  /// No description provided for @createMembersHint.
  ///
  /// In pl, this message translates to:
  /// **'Dodaj osoby'**
  String get createMembersHint;

  /// No description provided for @createMembersAdd.
  ///
  /// In pl, this message translates to:
  /// **'Dodaj {name}'**
  String createMembersAdd(String name);

  /// No description provided for @createMembersRemove.
  ///
  /// In pl, this message translates to:
  /// **'Usuń {name}'**
  String createMembersRemove(String name);

  /// No description provided for @createPrivate.
  ///
  /// In pl, this message translates to:
  /// **'Prywatny'**
  String get createPrivate;

  /// No description provided for @createPrivateHint.
  ///
  /// In pl, this message translates to:
  /// **'Dołączyć można tylko z zaproszeniem.'**
  String get createPrivateHint;

  /// No description provided for @createPublicHint.
  ///
  /// In pl, this message translates to:
  /// **'Każdy może znaleźć i dołączyć.'**
  String get createPublicHint;

  /// No description provided for @createAdvanced.
  ///
  /// In pl, this message translates to:
  /// **'Ustawienia zaawansowane'**
  String get createAdvanced;

  /// No description provided for @createReadOnly.
  ///
  /// In pl, this message translates to:
  /// **'Tylko do odczytu'**
  String get createReadOnly;

  /// No description provided for @createReadOnlyHint.
  ///
  /// In pl, this message translates to:
  /// **'Pisać mogą tylko osoby z uprawnieniem.'**
  String get createReadOnlyHint;

  /// No description provided for @createBroadcast.
  ///
  /// In pl, this message translates to:
  /// **'Rozgłaszanie'**
  String get createBroadcast;

  /// No description provided for @createBroadcastHint.
  ///
  /// In pl, this message translates to:
  /// **'Pisać mogą tylko osoby z uprawnieniem; odpowiedzi idą w wiadomości bezpośredniej.'**
  String get createBroadcastHint;

  /// No description provided for @createEncrypted.
  ///
  /// In pl, this message translates to:
  /// **'Szyfrowanie end-to-end'**
  String get createEncrypted;

  /// No description provided for @createNotAllowed.
  ///
  /// In pl, this message translates to:
  /// **'Nie masz uprawnień, aby utworzyć taki pokój.'**
  String get createNotAllowed;

  /// No description provided for @createSubmit.
  ///
  /// In pl, this message translates to:
  /// **'Utwórz'**
  String get createSubmit;

  /// No description provided for @createDiscussionTitle.
  ///
  /// In pl, this message translates to:
  /// **'Utwórz dyskusję'**
  String get createDiscussionTitle;

  /// No description provided for @createDiscussionHint.
  ///
  /// In pl, this message translates to:
  /// **'Dyskusja to osobny pokój powiązany z kanałem, w którym rozmowa nie miesza się z resztą.'**
  String get createDiscussionHint;

  /// No description provided for @createDiscussionParent.
  ///
  /// In pl, this message translates to:
  /// **'Pokój nadrzędny'**
  String get createDiscussionParent;

  /// No description provided for @createDiscussionParentHint.
  ///
  /// In pl, this message translates to:
  /// **'Szukaj pokoju'**
  String get createDiscussionParentHint;

  /// No description provided for @createDiscussionParentChange.
  ///
  /// In pl, this message translates to:
  /// **'Zmień pokój nadrzędny'**
  String get createDiscussionParentChange;

  /// No description provided for @createDiscussionName.
  ///
  /// In pl, this message translates to:
  /// **'Nazwa'**
  String get createDiscussionName;

  /// No description provided for @createDiscussionMessage.
  ///
  /// In pl, this message translates to:
  /// **'Wiadomość'**
  String get createDiscussionMessage;

  /// No description provided for @createDiscussionMessageHint.
  ///
  /// In pl, this message translates to:
  /// **'Pierwsza wiadomość (opcjonalnie)'**
  String get createDiscussionMessageHint;

  /// No description provided for @catalogTitle.
  ///
  /// In pl, this message translates to:
  /// **'Katalog'**
  String get catalogTitle;

  /// No description provided for @catalogChannels.
  ///
  /// In pl, this message translates to:
  /// **'Kanały'**
  String get catalogChannels;

  /// No description provided for @catalogUsers.
  ///
  /// In pl, this message translates to:
  /// **'Użytkownicy'**
  String get catalogUsers;

  /// No description provided for @catalogTeams.
  ///
  /// In pl, this message translates to:
  /// **'Zespoły'**
  String get catalogTeams;

  /// No description provided for @catalogSearchHint.
  ///
  /// In pl, this message translates to:
  /// **'Szukaj'**
  String get catalogSearchHint;

  /// No description provided for @catalogSearchClear.
  ///
  /// In pl, this message translates to:
  /// **'Wyczyść wyszukiwanie'**
  String get catalogSearchClear;

  /// No description provided for @catalogMyTeams.
  ///
  /// In pl, this message translates to:
  /// **'Moje zespoły'**
  String get catalogMyTeams;

  /// No description provided for @catalogMyTeamsEmpty.
  ///
  /// In pl, this message translates to:
  /// **'Nie należysz do żadnego zespołu.'**
  String get catalogMyTeamsEmpty;

  /// No description provided for @catalogEmpty.
  ///
  /// In pl, this message translates to:
  /// **'Brak wyników'**
  String get catalogEmpty;

  /// No description provided for @catalogColName.
  ///
  /// In pl, this message translates to:
  /// **'Nazwa'**
  String get catalogColName;

  /// No description provided for @catalogColMembers.
  ///
  /// In pl, this message translates to:
  /// **'Członkowie'**
  String get catalogColMembers;

  /// No description provided for @catalogColChannels.
  ///
  /// In pl, this message translates to:
  /// **'Kanały'**
  String get catalogColChannels;

  /// No description provided for @catalogColCreated.
  ///
  /// In pl, this message translates to:
  /// **'Utworzono'**
  String get catalogColCreated;

  /// No description provided for @catalogColLastMessage.
  ///
  /// In pl, this message translates to:
  /// **'Ostatnia wiadomość'**
  String get catalogColLastMessage;

  /// No description provided for @catalogColBelongsTo.
  ///
  /// In pl, this message translates to:
  /// **'Należy do'**
  String get catalogColBelongsTo;

  /// No description provided for @catalogColUsername.
  ///
  /// In pl, this message translates to:
  /// **'Nazwa użytkownika'**
  String get catalogColUsername;

  /// No description provided for @catalogColEmail.
  ///
  /// In pl, this message translates to:
  /// **'E-mail'**
  String get catalogColEmail;

  /// No description provided for @catalogColJoined.
  ///
  /// In pl, this message translates to:
  /// **'Dołączył'**
  String get catalogColJoined;

  /// No description provided for @catalogSortBy.
  ///
  /// In pl, this message translates to:
  /// **'Sortuj według: {column}'**
  String catalogSortBy(String column);

  /// No description provided for @catalogSorted.
  ///
  /// In pl, this message translates to:
  /// **'{column}, sortowanie {direction}'**
  String catalogSorted(String column, String direction);

  /// No description provided for @catalogAscending.
  ///
  /// In pl, this message translates to:
  /// **'rosnąco'**
  String get catalogAscending;

  /// No description provided for @catalogDescending.
  ///
  /// In pl, this message translates to:
  /// **'malejąco'**
  String get catalogDescending;

  /// No description provided for @loginForgotPassword.
  ///
  /// In pl, this message translates to:
  /// **'Nie pamiętasz hasła?'**
  String get loginForgotPassword;

  /// No description provided for @loginNewHere.
  ///
  /// In pl, this message translates to:
  /// **'Pierwszy raz tutaj?'**
  String get loginNewHere;

  /// No description provided for @loginCreateAccount.
  ///
  /// In pl, this message translates to:
  /// **'Załóż konto'**
  String get loginCreateAccount;

  /// No description provided for @loginOr.
  ///
  /// In pl, this message translates to:
  /// **'lub'**
  String get loginOr;

  /// No description provided for @externalLoginContinueWith.
  ///
  /// In pl, this message translates to:
  /// **'Kontynuuj przez {service}'**
  String externalLoginContinueWith(String service);

  /// No description provided for @externalLoginSaml.
  ///
  /// In pl, this message translates to:
  /// **'logowanie jednokrotne (SAML)'**
  String get externalLoginSaml;

  /// No description provided for @externalLoginCas.
  ///
  /// In pl, this message translates to:
  /// **'CAS'**
  String get externalLoginCas;

  /// No description provided for @externalLoginOtherMethod.
  ///
  /// In pl, this message translates to:
  /// **'Zaloguj w przeglądarce'**
  String get externalLoginOtherMethod;

  /// No description provided for @externalLoginWaiting.
  ///
  /// In pl, this message translates to:
  /// **'Dokończ logowanie w oknie przeglądarki'**
  String get externalLoginWaiting;

  /// No description provided for @externalLoginWaitingHint.
  ///
  /// In pl, this message translates to:
  /// **'Po zalogowaniu wrócisz tutaj automatycznie.'**
  String get externalLoginWaitingHint;

  /// No description provided for @externalLoginAbort.
  ///
  /// In pl, this message translates to:
  /// **'Przerwij'**
  String get externalLoginAbort;

  /// No description provided for @externalLoginUnsupported.
  ///
  /// In pl, this message translates to:
  /// **'Logowanie przez zewnętrzne usługi nie jest dostępne w przeglądarce.'**
  String get externalLoginUnsupported;

  /// No description provided for @externalLoginServicesUnavailable.
  ///
  /// In pl, this message translates to:
  /// **'Nie udało się pobrać metod logowania.'**
  String get externalLoginServicesUnavailable;

  /// No description provided for @externalLoginBrowserUnavailable.
  ///
  /// In pl, this message translates to:
  /// **'Nie można otworzyć okna logowania.'**
  String get externalLoginBrowserUnavailable;

  /// No description provided for @externalLoginCancelled.
  ///
  /// In pl, this message translates to:
  /// **'Logowanie przerwane.'**
  String get externalLoginCancelled;

  /// No description provided for @externalLoginInvalidCallback.
  ///
  /// In pl, this message translates to:
  /// **'Serwer zwrócił nieprawidłową odpowiedź.'**
  String get externalLoginInvalidCallback;

  /// No description provided for @externalLoginHostMismatch.
  ///
  /// In pl, this message translates to:
  /// **'Odpowiedź przyszła z innego serwera i została odrzucona.'**
  String get externalLoginHostMismatch;

  /// No description provided for @externalLoginRejected.
  ///
  /// In pl, this message translates to:
  /// **'Serwer odrzucił logowanie.'**
  String get externalLoginRejected;

  /// No description provided for @externalLoginFailed.
  ///
  /// In pl, this message translates to:
  /// **'Logowanie nie powiodło się.'**
  String get externalLoginFailed;

  /// No description provided for @externalLoginOtherAccount.
  ///
  /// In pl, this message translates to:
  /// **'Okno logowania zwróciło konto, które nie loguje się przez wybraną usługę. Logowanie przerwano, a sesję tego konta zamknięto.'**
  String get externalLoginOtherAccount;

  /// No description provided for @externalLoginCasUnavailable.
  ///
  /// In pl, this message translates to:
  /// **'Ten serwer ma też logowanie CAS, ale aplikacja nie może go dokończyć: serwer przekazuje sesję CAS tylko swojej stronie w przeglądarce. Zaloguj się hasłem albo inną metodą.'**
  String get externalLoginCasUnavailable;

  /// No description provided for @signedInAs.
  ///
  /// In pl, this message translates to:
  /// **'Zalogowano jako {name} (@{username}) na {host}'**
  String signedInAs(String name, String username, String host);

  /// No description provided for @signedInAsUsername.
  ///
  /// In pl, this message translates to:
  /// **'Zalogowano jako @{username} na {host}'**
  String signedInAsUsername(String username, String host);

  /// No description provided for @usernameTitle.
  ///
  /// In pl, this message translates to:
  /// **'Wybierz nazwę użytkownika'**
  String get usernameTitle;

  /// No description provided for @usernameHint.
  ///
  /// In pl, this message translates to:
  /// **'Konto nie ma jeszcze nazwy użytkownika. Wybierz ją, aby dokończyć logowanie.'**
  String get usernameHint;

  /// No description provided for @usernameLabel.
  ///
  /// In pl, this message translates to:
  /// **'Nazwa użytkownika'**
  String get usernameLabel;

  /// No description provided for @usernameSave.
  ///
  /// In pl, this message translates to:
  /// **'Zapisz i zaloguj'**
  String get usernameSave;

  /// No description provided for @usernameSaving.
  ///
  /// In pl, this message translates to:
  /// **'Zapisywanie…'**
  String get usernameSaving;

  /// No description provided for @usernameEmpty.
  ///
  /// In pl, this message translates to:
  /// **'Podaj nazwę użytkownika.'**
  String get usernameEmpty;

  /// No description provided for @usernameInvalid.
  ///
  /// In pl, this message translates to:
  /// **'Nazwa zawiera niedozwolone znaki albo jest zablokowana.'**
  String get usernameInvalid;

  /// No description provided for @usernameTaken.
  ///
  /// In pl, this message translates to:
  /// **'Ta nazwa jest zajęta.'**
  String get usernameTaken;

  /// No description provided for @usernameRejected.
  ///
  /// In pl, this message translates to:
  /// **'Ta nazwa jest zajęta albo niezgodna z zasadami serwera.'**
  String get usernameRejected;

  /// No description provided for @registerTitle.
  ///
  /// In pl, this message translates to:
  /// **'Załóż konto'**
  String get registerTitle;

  /// No description provided for @registerName.
  ///
  /// In pl, this message translates to:
  /// **'Imię i nazwisko'**
  String get registerName;

  /// No description provided for @registerEmail.
  ///
  /// In pl, this message translates to:
  /// **'E-mail'**
  String get registerEmail;

  /// No description provided for @registerConfirmPassword.
  ///
  /// In pl, this message translates to:
  /// **'Powtórz hasło'**
  String get registerConfirmPassword;

  /// No description provided for @registerReason.
  ///
  /// In pl, this message translates to:
  /// **'Dlaczego chcesz dołączyć?'**
  String get registerReason;

  /// No description provided for @registerSubmit.
  ///
  /// In pl, this message translates to:
  /// **'Załóż konto'**
  String get registerSubmit;

  /// No description provided for @registerSubmitting.
  ///
  /// In pl, this message translates to:
  /// **'Zakładanie konta…'**
  String get registerSubmitting;

  /// No description provided for @registerBackToLogin.
  ///
  /// In pl, this message translates to:
  /// **'Wróć do logowania'**
  String get registerBackToLogin;

  /// No description provided for @registerHaveAccount.
  ///
  /// In pl, this message translates to:
  /// **'Masz już konto?'**
  String get registerHaveAccount;

  /// No description provided for @registerDisabled.
  ///
  /// In pl, this message translates to:
  /// **'Rejestracja jest wyłączona.'**
  String get registerDisabled;

  /// No description provided for @registerSecretOnly.
  ///
  /// In pl, this message translates to:
  /// **'Konto można założyć tylko z linku od administratora albo z zaproszenia.'**
  String get registerSecretOnly;

  /// No description provided for @registerLoadFailed.
  ///
  /// In pl, this message translates to:
  /// **'Nie udało się pobrać ustawień rejestracji.'**
  String get registerLoadFailed;

  /// No description provided for @registerRequired.
  ///
  /// In pl, this message translates to:
  /// **'Pole wymagane.'**
  String get registerRequired;

  /// No description provided for @registerUsernameInvalid.
  ///
  /// In pl, this message translates to:
  /// **'Niedozwolone znaki w nazwie użytkownika.'**
  String get registerUsernameInvalid;

  /// No description provided for @registerUsernameTaken.
  ///
  /// In pl, this message translates to:
  /// **'Ta nazwa jest zajęta.'**
  String get registerUsernameTaken;

  /// No description provided for @registerEmailInvalid.
  ///
  /// In pl, this message translates to:
  /// **'Nieprawidłowy adres e-mail.'**
  String get registerEmailInvalid;

  /// No description provided for @registerEmailTaken.
  ///
  /// In pl, this message translates to:
  /// **'Ten adres jest już używany.'**
  String get registerEmailTaken;

  /// No description provided for @registerEmailDomain.
  ///
  /// In pl, this message translates to:
  /// **'Ta domena nie jest dozwolona.'**
  String get registerEmailDomain;

  /// No description provided for @registerNameInvalid.
  ///
  /// In pl, this message translates to:
  /// **'Imię zawiera niedozwolone znaki.'**
  String get registerNameInvalid;

  /// No description provided for @registerPasswordsDontMatch.
  ///
  /// In pl, this message translates to:
  /// **'Hasła się różnią.'**
  String get registerPasswordsDontMatch;

  /// No description provided for @registerPasswordPolicy.
  ///
  /// In pl, this message translates to:
  /// **'Hasło nie spełnia zasad serwera.'**
  String get registerPasswordPolicy;

  /// No description provided for @registerSecretInvalid.
  ///
  /// In pl, this message translates to:
  /// **'Link rejestracyjny jest nieważny.'**
  String get registerSecretInvalid;

  /// No description provided for @registerCustomFieldRejected.
  ///
  /// In pl, this message translates to:
  /// **'Serwer odrzucił pola dodatkowe.'**
  String get registerCustomFieldRejected;

  /// No description provided for @registerCustomFieldRejectedField.
  ///
  /// In pl, this message translates to:
  /// **'Serwer odrzucił pole „{field}”.'**
  String registerCustomFieldRejectedField(String field);

  /// No description provided for @registerCustomFieldRejectedReason.
  ///
  /// In pl, this message translates to:
  /// **'Serwer odrzucił pola dodatkowe: {reason}'**
  String registerCustomFieldRejectedReason(String reason);

  /// No description provided for @registerDisabledNow.
  ///
  /// In pl, this message translates to:
  /// **'Rejestracja została właśnie wyłączona.'**
  String get registerDisabledNow;

  /// No description provided for @registerChooseOption.
  ///
  /// In pl, this message translates to:
  /// **'Wybierz jedną z opcji.'**
  String get registerChooseOption;

  /// No description provided for @registerTooShort.
  ///
  /// In pl, this message translates to:
  /// **'{count, plural, one{Co najmniej {count} znak.} few{Co najmniej {count} znaki.} many{Co najmniej {count} znaków.} other{Co najmniej {count} znaku.}}'**
  String registerTooShort(int count);

  /// No description provided for @registerTooLong.
  ///
  /// In pl, this message translates to:
  /// **'{count, plural, one{Najwyżej {count} znak.} few{Najwyżej {count} znaki.} many{Najwyżej {count} znaków.} other{Najwyżej {count} znaku.}}'**
  String registerTooLong(int count);

  /// No description provided for @registerDoneTitle.
  ///
  /// In pl, this message translates to:
  /// **'Konto założone'**
  String get registerDoneTitle;

  /// No description provided for @registerAwaitingApproval.
  ///
  /// In pl, this message translates to:
  /// **'Konto czeka na zatwierdzenie przez administratora. Zaloguj się, gdy zostanie zatwierdzone.'**
  String get registerAwaitingApproval;

  /// No description provided for @registerVerifyEmail.
  ///
  /// In pl, this message translates to:
  /// **'Sprawdź skrzynkę i kliknij link w wiadomości, aby potwierdzić adres e-mail. Potem się zaloguj.'**
  String get registerVerifyEmail;

  /// No description provided for @registerSignInManually.
  ///
  /// In pl, this message translates to:
  /// **'Konto zostało założone. Zaloguj się, aby kontynuować.'**
  String get registerSignInManually;

  /// No description provided for @passwordRulesTitle.
  ///
  /// In pl, this message translates to:
  /// **'Hasło musi spełniać zasady:'**
  String get passwordRulesTitle;

  /// No description provided for @passwordRuleMinLength.
  ///
  /// In pl, this message translates to:
  /// **'{count, plural, one{co najmniej {count} znak} few{co najmniej {count} znaki} many{co najmniej {count} znaków} other{co najmniej {count} znaku}}'**
  String passwordRuleMinLength(int count);

  /// No description provided for @passwordRuleMaxLength.
  ///
  /// In pl, this message translates to:
  /// **'{count, plural, one{najwyżej {count} znak} few{najwyżej {count} znaki} many{najwyżej {count} znaków} other{najwyżej {count} znaku}}'**
  String passwordRuleMaxLength(int count);

  /// No description provided for @passwordRuleRepeating.
  ///
  /// In pl, this message translates to:
  /// **'{count, plural, one{bez powtórzeń tego samego znaku z rzędu} few{najwyżej {count} takie same znaki z rzędu} many{najwyżej {count} takich samych znaków z rzędu} other{najwyżej {count} takiego samego znaku z rzędu}}'**
  String passwordRuleRepeating(int count);

  /// No description provided for @passwordRuleLowercase.
  ///
  /// In pl, this message translates to:
  /// **'mała litera'**
  String get passwordRuleLowercase;

  /// No description provided for @passwordRuleUppercase.
  ///
  /// In pl, this message translates to:
  /// **'wielka litera'**
  String get passwordRuleUppercase;

  /// No description provided for @passwordRuleNumber.
  ///
  /// In pl, this message translates to:
  /// **'cyfra'**
  String get passwordRuleNumber;

  /// No description provided for @passwordRuleSpecial.
  ///
  /// In pl, this message translates to:
  /// **'znak specjalny'**
  String get passwordRuleSpecial;

  /// No description provided for @passwordRuleMet.
  ///
  /// In pl, this message translates to:
  /// **'{rule}: spełnione'**
  String passwordRuleMet(String rule);

  /// No description provided for @passwordRuleUnmet.
  ///
  /// In pl, this message translates to:
  /// **'{rule}: niespełnione'**
  String passwordRuleUnmet(String rule);

  /// No description provided for @resetTitle.
  ///
  /// In pl, this message translates to:
  /// **'Nie pamiętasz hasła?'**
  String get resetTitle;

  /// No description provided for @resetBody.
  ///
  /// In pl, this message translates to:
  /// **'Podaj adres e-mail konta. Wyślemy na niego link do ustawienia nowego hasła.'**
  String get resetBody;

  /// No description provided for @resetSend.
  ///
  /// In pl, this message translates to:
  /// **'Wyślij link'**
  String get resetSend;

  /// No description provided for @resetSending.
  ///
  /// In pl, this message translates to:
  /// **'Wysyłanie…'**
  String get resetSending;

  /// No description provided for @resetSent.
  ///
  /// In pl, this message translates to:
  /// **'Jeśli konto z tym adresem istnieje, wysłaliśmy na nie link do zmiany hasła.'**
  String get resetSent;

  /// No description provided for @resetSendAgain.
  ///
  /// In pl, this message translates to:
  /// **'Wyślij ponownie'**
  String get resetSendAgain;

  /// No description provided for @resetUnavailable.
  ///
  /// In pl, this message translates to:
  /// **'Reset hasła jest wyłączony na tym serwerze.'**
  String get resetUnavailable;

  /// No description provided for @inviteTitle.
  ///
  /// In pl, this message translates to:
  /// **'Zaproszenie'**
  String get inviteTitle;

  /// No description provided for @inviteForeignServer.
  ///
  /// In pl, this message translates to:
  /// **'Zaproszenie prowadzi do serwera {host}, którego nie ma w aplikacji. Sprawdzić zaproszenie na tym serwerze?'**
  String inviteForeignServer(String host);

  /// No description provided for @inviteCheck.
  ///
  /// In pl, this message translates to:
  /// **'Sprawdź zaproszenie'**
  String get inviteCheck;

  /// No description provided for @inviteValidating.
  ///
  /// In pl, this message translates to:
  /// **'Sprawdzanie zaproszenia…'**
  String get inviteValidating;

  /// No description provided for @inviteValid.
  ///
  /// In pl, this message translates to:
  /// **'Zaproszenie do pokoju na serwerze {host} jest ważne.'**
  String inviteValid(String host);

  /// No description provided for @inviteSignIn.
  ///
  /// In pl, this message translates to:
  /// **'Zaloguj się i dołącz'**
  String get inviteSignIn;

  /// No description provided for @inviteRegister.
  ///
  /// In pl, this message translates to:
  /// **'Załóż konto i dołącz'**
  String get inviteRegister;

  /// No description provided for @inviteJoin.
  ///
  /// In pl, this message translates to:
  /// **'Dołącz'**
  String get inviteJoin;

  /// No description provided for @inviteJoining.
  ///
  /// In pl, this message translates to:
  /// **'Dołączanie…'**
  String get inviteJoining;

  /// No description provided for @inviteOtherAccount.
  ///
  /// In pl, this message translates to:
  /// **'Zaproszenie dotyczy serwera {host}, a bieżące konto jest na {current}. Aplikacja obsługuje jedno konto naraz: wyloguj się, aby z niego skorzystać.'**
  String inviteOtherAccount(String host, String current);

  /// No description provided for @inviteInvalid.
  ///
  /// In pl, this message translates to:
  /// **'Zaproszenie jest nieważne, wygasło albo zostało już wykorzystane.'**
  String get inviteInvalid;

  /// No description provided for @inviteBanned.
  ///
  /// In pl, this message translates to:
  /// **'Masz blokadę w tym pokoju, więc nie możesz do niego dołączyć.'**
  String get inviteBanned;

  /// No description provided for @inviteFailed.
  ///
  /// In pl, this message translates to:
  /// **'Nie udało się sprawdzić zaproszenia.'**
  String get inviteFailed;

  /// No description provided for @inviteJoinFailed.
  ///
  /// In pl, this message translates to:
  /// **'Nie udało się dołączyć do pokoju.'**
  String get inviteJoinFailed;

  /// No description provided for @linkConfirmServerTitle.
  ///
  /// In pl, this message translates to:
  /// **'Otworzyć link z innego serwera?'**
  String get linkConfirmServerTitle;

  /// No description provided for @linkConfirmServerLead.
  ///
  /// In pl, this message translates to:
  /// **'Link prowadzi do serwera, którego nie ma w aplikacji:'**
  String get linkConfirmServerLead;

  /// No description provided for @linkConfirmServerHint.
  ///
  /// In pl, this message translates to:
  /// **'Otwórz go tylko, jeśli ufasz temu serwerowi.'**
  String get linkConfirmServerHint;

  /// No description provided for @linkConfirmLoginTitle.
  ///
  /// In pl, this message translates to:
  /// **'Zalogować się z linku?'**
  String get linkConfirmLoginTitle;

  /// No description provided for @linkConfirmLoginLead.
  ///
  /// In pl, this message translates to:
  /// **'Link zaloguje cię na serwerze:'**
  String get linkConfirmLoginLead;

  /// No description provided for @linkConfirmLoginHint.
  ///
  /// In pl, this message translates to:
  /// **'Kontynuuj tylko wtedy, gdy wiesz, skąd pochodzi.'**
  String get linkConfirmLoginHint;

  /// No description provided for @linkServerKnown.
  ///
  /// In pl, this message translates to:
  /// **'Ten serwer jest już w aplikacji.'**
  String get linkServerKnown;

  /// No description provided for @linkServerUnknown.
  ///
  /// In pl, this message translates to:
  /// **'Tego serwera nie ma w aplikacji.'**
  String get linkServerUnknown;

  /// No description provided for @linkOpen.
  ///
  /// In pl, this message translates to:
  /// **'Otwórz'**
  String get linkOpen;

  /// No description provided for @linkSignIn.
  ///
  /// In pl, this message translates to:
  /// **'Zaloguj'**
  String get linkSignIn;

  /// No description provided for @linkInvalid.
  ///
  /// In pl, this message translates to:
  /// **'Nieprawidłowy link.'**
  String get linkInvalid;

  /// No description provided for @linkWaitingForLogin.
  ///
  /// In pl, this message translates to:
  /// **'Zaloguj się na {host}, aby otworzyć link.'**
  String linkWaitingForLogin(String host);

  /// No description provided for @linkRoomNotFound.
  ///
  /// In pl, this message translates to:
  /// **'Nie należysz do tego pokoju albo on nie istnieje.'**
  String get linkRoomNotFound;

  /// No description provided for @linkOpenFailed.
  ///
  /// In pl, this message translates to:
  /// **'Nie udało się otworzyć linku.'**
  String get linkOpenFailed;

  /// No description provided for @serverSupportEnding.
  ///
  /// In pl, this message translates to:
  /// **'{days, plural, =0{Wsparcie tej wersji serwera kończy się dzisiaj.} one{Wsparcie tej wersji serwera kończy się za {days} dzień.} few{Wsparcie tej wersji serwera kończy się za {days} dni.} many{Wsparcie tej wersji serwera kończy się za {days} dni.} other{Wsparcie tej wersji serwera kończy się za {days} dnia.}}'**
  String serverSupportEnding(int days);

  /// No description provided for @serverSupportEndingSoon.
  ///
  /// In pl, this message translates to:
  /// **'Wsparcie tej wersji serwera wkrótce się skończy.'**
  String get serverSupportEndingSoon;

  /// No description provided for @serverSupportUnsupported.
  ///
  /// In pl, this message translates to:
  /// **'Ta wersja serwera nie jest już wspierana. Poproś administratora o aktualizację.'**
  String get serverSupportUnsupported;

  /// No description provided for @serverSupportLearnMore.
  ///
  /// In pl, this message translates to:
  /// **'Więcej informacji'**
  String get serverSupportLearnMore;

  /// No description provided for @serverSupportDismiss.
  ///
  /// In pl, this message translates to:
  /// **'Zamknij ostrzeżenie'**
  String get serverSupportDismiss;

  /// No description provided for @firstSyncFailedTitle.
  ///
  /// In pl, this message translates to:
  /// **'Nie udało się pobrać danych konta'**
  String get firstSyncFailedTitle;

  /// No description provided for @firstSyncFailedBody.
  ///
  /// In pl, this message translates to:
  /// **'Sprawdź połączenie z serwerem {host} i spróbuj ponownie albo wyloguj się.'**
  String firstSyncFailedBody(String host);

  /// No description provided for @roomPanelTeamChannels.
  ///
  /// In pl, this message translates to:
  /// **'Kanały zespołu'**
  String get roomPanelTeamChannels;

  /// No description provided for @teamChannelsSearch.
  ///
  /// In pl, this message translates to:
  /// **'Szukaj kanałów'**
  String get teamChannelsSearch;

  /// No description provided for @teamChannelsSearchClear.
  ///
  /// In pl, this message translates to:
  /// **'Wyczyść szukanie'**
  String get teamChannelsSearchClear;

  /// No description provided for @teamChannelsFilter.
  ///
  /// In pl, this message translates to:
  /// **'Filtr kanałów'**
  String get teamChannelsFilter;

  /// No description provided for @teamChannelsAll.
  ///
  /// In pl, this message translates to:
  /// **'Wszystkie'**
  String get teamChannelsAll;

  /// No description provided for @teamChannelsAutoJoin.
  ///
  /// In pl, this message translates to:
  /// **'Automatyczne dołączanie'**
  String get teamChannelsAutoJoin;

  /// No description provided for @teamChannelsAutoJoinTag.
  ///
  /// In pl, this message translates to:
  /// **'Autodołączanie'**
  String get teamChannelsAutoJoinTag;

  /// No description provided for @teamChannelsShowing.
  ///
  /// In pl, this message translates to:
  /// **'Widoczne: {count} z {total}'**
  String teamChannelsShowing(int count, int total);

  /// No description provided for @teamChannelsEmpty.
  ///
  /// In pl, this message translates to:
  /// **'Brak kanałów w tym zespole'**
  String get teamChannelsEmpty;

  /// No description provided for @teamChannelsLoadFailed.
  ///
  /// In pl, this message translates to:
  /// **'Nie udało się wczytać kanałów zespołu'**
  String get teamChannelsLoadFailed;

  /// No description provided for @teamChannelsAddExisting.
  ///
  /// In pl, this message translates to:
  /// **'Dodaj istniejące'**
  String get teamChannelsAddExisting;

  /// No description provided for @teamChannelsCreate.
  ///
  /// In pl, this message translates to:
  /// **'Utwórz nowy'**
  String get teamChannelsCreate;

  /// No description provided for @teamChannelsActions.
  ///
  /// In pl, this message translates to:
  /// **'Akcje kanału {name}'**
  String teamChannelsActions(String name);

  /// No description provided for @teamChannelPublic.
  ///
  /// In pl, this message translates to:
  /// **'kanał publiczny'**
  String get teamChannelPublic;

  /// No description provided for @teamChannelPrivate.
  ///
  /// In pl, this message translates to:
  /// **'kanał prywatny'**
  String get teamChannelPrivate;

  /// No description provided for @teamChannelsRemove.
  ///
  /// In pl, this message translates to:
  /// **'Usuń z zespołu'**
  String get teamChannelsRemove;

  /// No description provided for @teamChannelsRemoveTitle.
  ///
  /// In pl, this message translates to:
  /// **'Usunąć kanał z zespołu?'**
  String get teamChannelsRemoveTitle;

  /// No description provided for @teamChannelsRemoveBody.
  ///
  /// In pl, this message translates to:
  /// **'Kanał {name} wróci do przestrzeni roboczej i nie zostanie usunięty.'**
  String teamChannelsRemoveBody(String name);

  /// No description provided for @teamChannelsDelete.
  ///
  /// In pl, this message translates to:
  /// **'Usuń kanał'**
  String get teamChannelsDelete;

  /// No description provided for @teamChannelsDeleteTitle.
  ///
  /// In pl, this message translates to:
  /// **'Usunąć kanał?'**
  String get teamChannelsDeleteTitle;

  /// No description provided for @teamChannelsDeleteBody.
  ///
  /// In pl, this message translates to:
  /// **'Kanał {name} i wszystkie jego wiadomości zostaną usunięte. Tego nie da się cofnąć.'**
  String teamChannelsDeleteBody(String name);

  /// No description provided for @teamChannelsRemoved.
  ///
  /// In pl, this message translates to:
  /// **'Kanał {name} usunięty z zespołu'**
  String teamChannelsRemoved(String name);

  /// No description provided for @teamChannelsDeleted.
  ///
  /// In pl, this message translates to:
  /// **'Kanał {name} został usunięty'**
  String teamChannelsDeleted(String name);

  /// No description provided for @teamChannelsAutoJoinOn.
  ///
  /// In pl, this message translates to:
  /// **'Nowi członkowie zespołu dołączą do {name} automatycznie'**
  String teamChannelsAutoJoinOn(String name);

  /// No description provided for @teamChannelsAutoJoinOff.
  ///
  /// In pl, this message translates to:
  /// **'Automatyczne dołączanie do {name} wyłączone'**
  String teamChannelsAutoJoinOff(String name);

  /// No description provided for @teamChannelsAdded.
  ///
  /// In pl, this message translates to:
  /// **'Kanały zostały dodane'**
  String get teamChannelsAdded;

  /// No description provided for @teamChannelsCreated.
  ///
  /// In pl, this message translates to:
  /// **'Kanał został utworzony w zespole'**
  String get teamChannelsCreated;

  /// No description provided for @teamAddExistingTitle.
  ///
  /// In pl, this message translates to:
  /// **'Dodaj istniejące kanały'**
  String get teamAddExistingTitle;

  /// No description provided for @teamAddExistingLabel.
  ///
  /// In pl, this message translates to:
  /// **'Kanały'**
  String get teamAddExistingLabel;

  /// No description provided for @teamAddExistingHint.
  ///
  /// In pl, this message translates to:
  /// **'Nazwa kanału, którego jesteś właścicielem'**
  String get teamAddExistingHint;

  /// No description provided for @teamAddExistingNone.
  ///
  /// In pl, this message translates to:
  /// **'Brak pasujących kanałów'**
  String get teamAddExistingNone;

  /// No description provided for @teamAddExistingAdd.
  ///
  /// In pl, this message translates to:
  /// **'Dodaj'**
  String get teamAddExistingAdd;

  /// No description provided for @teamAddExistingUnselect.
  ///
  /// In pl, this message translates to:
  /// **'Usuń {name} z wybranych'**
  String teamAddExistingUnselect(String name);

  /// No description provided for @teamErrorLastOwner.
  ///
  /// In pl, this message translates to:
  /// **'Jesteś ostatnim właścicielem zespołu. Wyznacz innego właściciela, zanim go opuścisz.'**
  String get teamErrorLastOwner;

  /// No description provided for @teamErrorLastOwnerMember.
  ///
  /// In pl, this message translates to:
  /// **'To ostatni właściciel zespołu. Najpierw wyznacz innego właściciela.'**
  String get teamErrorLastOwnerMember;

  /// No description provided for @teamErrorAlreadyInTeam.
  ///
  /// In pl, this message translates to:
  /// **'Ten kanał jest już w zespole'**
  String get teamErrorAlreadyInTeam;

  /// No description provided for @teamErrorNoOwnerChannel.
  ///
  /// In pl, this message translates to:
  /// **'Tylko właściciele mogą dodać ten kanał do zespołu'**
  String get teamErrorNoOwnerChannel;

  /// No description provided for @teamErrorNotFound.
  ///
  /// In pl, this message translates to:
  /// **'Ten zespół już nie istnieje'**
  String get teamErrorNotFound;

  /// No description provided for @teamErrorPrivate.
  ///
  /// In pl, this message translates to:
  /// **'Ten zespół jest prywatny i nie należysz do niego'**
  String get teamErrorPrivate;

  /// No description provided for @teamParentLink.
  ///
  /// In pl, this message translates to:
  /// **'Przejdź do zespołu {name}'**
  String teamParentLink(String name);

  /// No description provided for @roomInfoConvertToTeam.
  ///
  /// In pl, this message translates to:
  /// **'Zamień w zespół'**
  String get roomInfoConvertToTeam;

  /// No description provided for @roomInfoConvertToTeamBody.
  ///
  /// In pl, this message translates to:
  /// **'Zamieniasz ten kanał w zespół. Wszyscy członkowie zostaną zachowani.'**
  String get roomInfoConvertToTeamBody;

  /// No description provided for @roomInfoConvertedToTeam.
  ///
  /// In pl, this message translates to:
  /// **'Kanał zamieniony w zespół'**
  String get roomInfoConvertedToTeam;

  /// No description provided for @roomInfoMoveToTeam.
  ///
  /// In pl, this message translates to:
  /// **'Przenieś do zespołu'**
  String get roomInfoMoveToTeam;

  /// No description provided for @roomInfoConvertToChannel.
  ///
  /// In pl, this message translates to:
  /// **'Zamień w kanał'**
  String get roomInfoConvertToChannel;

  /// No description provided for @teamConfirmTitle.
  ///
  /// In pl, this message translates to:
  /// **'Potwierdzenie'**
  String get teamConfirmTitle;

  /// No description provided for @teamContinue.
  ///
  /// In pl, this message translates to:
  /// **'Dalej'**
  String get teamContinue;

  /// No description provided for @teamBack.
  ///
  /// In pl, this message translates to:
  /// **'Wstecz'**
  String get teamBack;

  /// No description provided for @teamYes.
  ///
  /// In pl, this message translates to:
  /// **'Tak'**
  String get teamYes;

  /// No description provided for @teamMoveTitle.
  ///
  /// In pl, this message translates to:
  /// **'Wybierz zespół'**
  String get teamMoveTitle;

  /// No description provided for @teamMoveDescription1.
  ///
  /// In pl, this message translates to:
  /// **'Kanał przeniesiony do zespołu trafia do kontekstu zespołu. Jego członkowie spoza zespołu zachowają dostęp do kanału, ale nie zostaną członkami zespołu.'**
  String get teamMoveDescription1;

  /// No description provided for @teamMoveDescription2.
  ///
  /// In pl, this message translates to:
  /// **'Kanałem nadal zarządzają jego właściciele.'**
  String get teamMoveDescription2;

  /// No description provided for @teamMoveDescription3.
  ///
  /// In pl, this message translates to:
  /// **'Członkowie zespołu, nawet jego właściciele, nie widzą treści kanału, jeśli do niego nie należą.'**
  String get teamMoveDescription3;

  /// No description provided for @teamMoveDescription4.
  ///
  /// In pl, this message translates to:
  /// **'Właściciel zespołu będzie mógł usuwać członków z kanału.'**
  String get teamMoveDescription4;

  /// No description provided for @teamMoveTeamLabel.
  ///
  /// In pl, this message translates to:
  /// **'Zespół'**
  String get teamMoveTeamLabel;

  /// No description provided for @teamMoveSearchHint.
  ///
  /// In pl, this message translates to:
  /// **'Nazwa zespołu'**
  String get teamMoveSearchHint;

  /// No description provided for @teamMoveNone.
  ///
  /// In pl, this message translates to:
  /// **'Brak pasujących zespołów'**
  String get teamMoveNone;

  /// No description provided for @teamMoveConfirmBody.
  ///
  /// In pl, this message translates to:
  /// **'Czy po przeczytaniu powyższych informacji przenieść kanał do zespołu {name}?'**
  String teamMoveConfirmBody(String name);

  /// No description provided for @teamMoved.
  ///
  /// In pl, this message translates to:
  /// **'Kanał przeniesiony do zespołu'**
  String get teamMoved;

  /// No description provided for @teamChannelName.
  ///
  /// In pl, this message translates to:
  /// **'Nazwa kanału'**
  String get teamChannelName;

  /// No description provided for @teamJoinedAt.
  ///
  /// In pl, this message translates to:
  /// **'Dołączono'**
  String get teamJoinedAt;

  /// No description provided for @teamMembersCount.
  ///
  /// In pl, this message translates to:
  /// **'Członkowie'**
  String get teamMembersCount;

  /// No description provided for @teamSelectAll.
  ///
  /// In pl, this message translates to:
  /// **'Zaznacz wszystkie'**
  String get teamSelectAll;

  /// No description provided for @teamChannelLastOwner.
  ///
  /// In pl, this message translates to:
  /// **'Jesteś ostatnim właścicielem tego kanału. Po opuszczeniu zespołu kanał zostanie w zespole, a ty zarządzasz nim spoza zespołu.'**
  String get teamChannelLastOwner;

  /// No description provided for @teamMemberLastOwner.
  ///
  /// In pl, this message translates to:
  /// **'Ta osoba jest ostatnim właścicielem tego kanału.'**
  String get teamMemberLastOwner;

  /// No description provided for @teamLeaveTitle.
  ///
  /// In pl, this message translates to:
  /// **'Opuść zespół'**
  String get teamLeaveTitle;

  /// No description provided for @teamLeaveChooseBody.
  ///
  /// In pl, this message translates to:
  /// **'Wybierz kanały zespołu, które chcesz opuścić.'**
  String get teamLeaveChooseBody;

  /// No description provided for @teamLeaveConfirmBody.
  ///
  /// In pl, this message translates to:
  /// **'Opuszczasz ten zespół.'**
  String get teamLeaveConfirmBody;

  /// No description provided for @teamLeave.
  ///
  /// In pl, this message translates to:
  /// **'Opuść'**
  String get teamLeave;

  /// No description provided for @teamLeft.
  ///
  /// In pl, this message translates to:
  /// **'Opuszczono zespół'**
  String get teamLeft;

  /// No description provided for @teamConvertTitle.
  ///
  /// In pl, this message translates to:
  /// **'Zamiana zespołu w kanał'**
  String get teamConvertTitle;

  /// No description provided for @teamConvertChooseBody.
  ///
  /// In pl, this message translates to:
  /// **'Zaznacz kanały zespołu, które chcesz usunąć. Niezaznaczone wrócą do przestrzeni roboczej, a publiczne pozostaną widoczne dla wszystkich.'**
  String get teamConvertChooseBody;

  /// No description provided for @teamConvertConfirmBody.
  ///
  /// In pl, this message translates to:
  /// **'Zamieniasz ten zespół w kanał.'**
  String get teamConvertConfirmBody;

  /// No description provided for @teamConvert.
  ///
  /// In pl, this message translates to:
  /// **'Zamień'**
  String get teamConvert;

  /// No description provided for @teamConverted.
  ///
  /// In pl, this message translates to:
  /// **'Zespół zamieniony w kanał'**
  String get teamConverted;

  /// No description provided for @teamDeleteChooseTitle.
  ///
  /// In pl, this message translates to:
  /// **'A co z kanałami?'**
  String get teamDeleteChooseTitle;

  /// No description provided for @teamDeleteChooseWarning.
  ///
  /// In pl, this message translates to:
  /// **'Tego nie da się cofnąć.'**
  String get teamDeleteChooseWarning;

  /// No description provided for @teamDeleteChooseBody.
  ///
  /// In pl, this message translates to:
  /// **'Po usunięciu zespołu znikną cała jego treść i ustawienia. Zaznacz kanały, które chcesz usunąć; pozostałe wrócą do przestrzeni roboczej, a publiczne pozostaną widoczne dla wszystkich.'**
  String get teamDeleteChooseBody;

  /// No description provided for @teamDeleteConfirmBody.
  ///
  /// In pl, this message translates to:
  /// **'Zespół {name} i wszystkie jego wiadomości zostaną usunięte. Tego nie da się cofnąć.'**
  String teamDeleteConfirmBody(String name);

  /// No description provided for @teamDeletedChannels.
  ///
  /// In pl, this message translates to:
  /// **'Te kanały zostaną usunięte:'**
  String get teamDeletedChannels;

  /// No description provided for @teamKeptChannels.
  ///
  /// In pl, this message translates to:
  /// **'Te kanały wrócą do przestrzeni roboczej:'**
  String get teamKeptChannels;

  /// No description provided for @teamDeleteConfirm.
  ///
  /// In pl, this message translates to:
  /// **'Tak, usuń'**
  String get teamDeleteConfirm;

  /// No description provided for @teamDeleted.
  ///
  /// In pl, this message translates to:
  /// **'Zespół został usunięty'**
  String get teamDeleted;

  /// No description provided for @teamChannelsLoading.
  ///
  /// In pl, this message translates to:
  /// **'Wczytywanie kanałów zespołu…'**
  String get teamChannelsLoading;

  /// No description provided for @memberRemoveFromTeam.
  ///
  /// In pl, this message translates to:
  /// **'Usuń z zespołu'**
  String get memberRemoveFromTeam;

  /// No description provided for @teamRemoveMemberTitle.
  ///
  /// In pl, this message translates to:
  /// **'Usuwanie członka'**
  String get teamRemoveMemberTitle;

  /// No description provided for @teamRemoveMemberChooseBody.
  ///
  /// In pl, this message translates to:
  /// **'Wybierz kanały, z których użytkownik ma zostać usunięty.'**
  String get teamRemoveMemberChooseBody;

  /// No description provided for @teamRemoveMemberConfirmBody.
  ///
  /// In pl, this message translates to:
  /// **'Usuwasz {name} z tego zespołu.'**
  String teamRemoveMemberConfirmBody(String name);

  /// No description provided for @teamRemove.
  ///
  /// In pl, this message translates to:
  /// **'Usuń'**
  String get teamRemove;

  /// No description provided for @teamMemberRemoved.
  ///
  /// In pl, this message translates to:
  /// **'Użytkownik został usunięty z zespołu'**
  String get teamMemberRemoved;

  /// No description provided for @roomInviteTitle.
  ///
  /// In pl, this message translates to:
  /// **'Zaproszenie do rozmowy'**
  String get roomInviteTitle;

  /// No description provided for @roomInviteBody.
  ///
  /// In pl, this message translates to:
  /// **'Masz zaproszenie do rozmowy od'**
  String get roomInviteBody;

  /// No description provided for @roomInviteAccept.
  ///
  /// In pl, this message translates to:
  /// **'Przyjmij'**
  String get roomInviteAccept;

  /// No description provided for @roomInviteReject.
  ///
  /// In pl, this message translates to:
  /// **'Odrzuć'**
  String get roomInviteReject;

  /// No description provided for @roomInviteRejectTitle.
  ///
  /// In pl, this message translates to:
  /// **'Odrzucić zaproszenie?'**
  String get roomInviteRejectTitle;

  /// No description provided for @roomInviteRejectDmBody.
  ///
  /// In pl, this message translates to:
  /// **'Odrzucasz zaproszenie do rozmowy z {user}. Tego nie da się cofnąć.'**
  String roomInviteRejectDmBody(String user);

  /// No description provided for @roomInviteRejectRoomBody.
  ///
  /// In pl, this message translates to:
  /// **'Odrzucasz zaproszenie od {user} do {room}. Tego nie da się cofnąć.'**
  String roomInviteRejectRoomBody(String user, String room);

  /// No description provided for @roomInviteFrom.
  ///
  /// In pl, this message translates to:
  /// **'Zaproszenie od {user}'**
  String roomInviteFrom(String user);

  /// No description provided for @roomInvited.
  ///
  /// In pl, this message translates to:
  /// **'zaproszenie'**
  String get roomInvited;

  /// No description provided for @e2eeBannerSaveTitle.
  ///
  /// In pl, this message translates to:
  /// **'Zapisz nowe hasło szyfrowania'**
  String get e2eeBannerSaveTitle;

  /// No description provided for @e2eeBannerSaveBody.
  ///
  /// In pl, this message translates to:
  /// **'Kliknij, żeby zobaczyć i zapisać nowe hasło szyfrowania.'**
  String get e2eeBannerSaveBody;

  /// No description provided for @e2eeBannerEnterTitle.
  ///
  /// In pl, this message translates to:
  /// **'Podaj hasło szyfrowania'**
  String get e2eeBannerEnterTitle;

  /// No description provided for @e2eeBannerEnterBody.
  ///
  /// In pl, this message translates to:
  /// **'Kliknij, żeby podać hasło i odczytać zaszyfrowane wiadomości.'**
  String get e2eeBannerEnterBody;

  /// No description provided for @e2eeBannerWrongBody.
  ///
  /// In pl, this message translates to:
  /// **'Hasło szyfrowania wygląda na złe. Kliknij, żeby spróbować ponownie.'**
  String get e2eeBannerWrongBody;

  /// No description provided for @e2eeBannerError.
  ///
  /// In pl, this message translates to:
  /// **'Nie udało się uruchomić szyfrowania end-to-end.'**
  String get e2eeBannerError;

  /// No description provided for @e2eeBannerMemoryOnly.
  ///
  /// In pl, this message translates to:
  /// **'Brak systemowego magazynu haseł: klucze szyfrowania są tylko w pamięci. Po ponownym uruchomieniu trzeba będzie podać hasło szyfrowania.'**
  String get e2eeBannerMemoryOnly;

  /// No description provided for @e2eeBannerDismiss.
  ///
  /// In pl, this message translates to:
  /// **'Ukryj komunikat'**
  String get e2eeBannerDismiss;

  /// No description provided for @e2eeSaveTitle.
  ///
  /// In pl, this message translates to:
  /// **'Zapisz hasło szyfrowania'**
  String get e2eeSaveTitle;

  /// No description provided for @e2eeSaveBody.
  ///
  /// In pl, this message translates to:
  /// **'Twórz bezpieczne pokoje prywatne i rozmowy z szyfrowaniem end-to-end. To hasło nie jest przechowywane na serwerze. Możesz go użyć na wszystkich swoich urządzeniach.'**
  String get e2eeSaveBody;

  /// No description provided for @e2eeSaveOnce.
  ///
  /// In pl, this message translates to:
  /// **'Zapisz je teraz w bezpiecznym miejscu: bez niego nie odczytasz zaszyfrowanych wiadomości na innych urządzeniach.'**
  String get e2eeSaveOnce;

  /// No description provided for @e2eeSavePasswordIs.
  ///
  /// In pl, this message translates to:
  /// **'Twoje hasło szyfrowania:'**
  String get e2eeSavePasswordIs;

  /// No description provided for @e2eeSaveMemoryOnly.
  ///
  /// In pl, this message translates to:
  /// **'To urządzenie nie ma systemowego magazynu haseł. Jeśli zamkniesz program przed zapisaniem hasła, przepadnie ono razem z dostępem do zaszyfrowanych wiadomości.'**
  String get e2eeSaveMemoryOnly;

  /// No description provided for @e2eeCopy.
  ///
  /// In pl, this message translates to:
  /// **'Kopiuj hasło'**
  String get e2eeCopy;

  /// No description provided for @e2eeCopied.
  ///
  /// In pl, this message translates to:
  /// **'Hasło skopiowane do schowka'**
  String get e2eeCopied;

  /// No description provided for @e2eeSaveLater.
  ///
  /// In pl, this message translates to:
  /// **'Później'**
  String get e2eeSaveLater;

  /// No description provided for @e2eeSaveLaterHint.
  ///
  /// In pl, this message translates to:
  /// **'Możesz to zrobić później z menu konta.'**
  String get e2eeSaveLaterHint;

  /// No description provided for @e2eeSaveConfirm.
  ///
  /// In pl, this message translates to:
  /// **'Hasło zapisane'**
  String get e2eeSaveConfirm;

  /// No description provided for @e2eeEnabledToast.
  ///
  /// In pl, this message translates to:
  /// **'Szyfrowanie end-to-end włączone'**
  String get e2eeEnabledToast;

  /// No description provided for @e2eeEnterTitle.
  ///
  /// In pl, this message translates to:
  /// **'Podaj hasło szyfrowania'**
  String get e2eeEnterTitle;

  /// No description provided for @e2eeEnterBody.
  ///
  /// In pl, this message translates to:
  /// **'Żeby czytać zaszyfrowane pokoje prywatne i rozmowy, podaj hasło szyfrowania. Trzeba je podać na każdym urządzeniu, bo klucz nie jest przechowywany na serwerze.'**
  String get e2eeEnterBody;

  /// No description provided for @e2eePasswordLabel.
  ///
  /// In pl, this message translates to:
  /// **'Hasło szyfrowania'**
  String get e2eePasswordLabel;

  /// No description provided for @e2eeUnlock.
  ///
  /// In pl, this message translates to:
  /// **'Odblokuj'**
  String get e2eeUnlock;

  /// No description provided for @e2eeForgotPassword.
  ///
  /// In pl, this message translates to:
  /// **'Nie pamiętasz hasła? Zresetuj je'**
  String get e2eeForgotPassword;

  /// No description provided for @e2eeWrongPassword.
  ///
  /// In pl, this message translates to:
  /// **'Złe hasło szyfrowania'**
  String get e2eeWrongPassword;

  /// No description provided for @e2eeInvalidPassword.
  ///
  /// In pl, this message translates to:
  /// **'Hasło nie może być puste ani zawierać znaków spoza alfabetu łacińskiego (np. „ą”).'**
  String get e2eeInvalidPassword;

  /// No description provided for @e2eeNetworkError.
  ///
  /// In pl, this message translates to:
  /// **'Nie udało się połączyć z serwerem. Spróbuj ponownie.'**
  String get e2eeNetworkError;

  /// No description provided for @e2eeNotAllowed.
  ///
  /// In pl, this message translates to:
  /// **'Tej operacji nie można teraz wykonać.'**
  String get e2eeNotAllowed;

  /// No description provided for @e2eeChangeTitle.
  ///
  /// In pl, this message translates to:
  /// **'Zmień hasło szyfrowania'**
  String get e2eeChangeTitle;

  /// No description provided for @e2eeChangeBody.
  ///
  /// In pl, this message translates to:
  /// **'Hasło do szyfrowania i odszyfrowywania wiadomości nie jest zapisywane na serwerze. Przechowuj je bezpiecznie, bo będzie potrzebne na innych urządzeniach.'**
  String get e2eeChangeBody;

  /// No description provided for @e2eeNewPassword.
  ///
  /// In pl, this message translates to:
  /// **'Nowe hasło szyfrowania'**
  String get e2eeNewPassword;

  /// No description provided for @e2eeConfirmPassword.
  ///
  /// In pl, this message translates to:
  /// **'Powtórz nowe hasło szyfrowania'**
  String get e2eeConfirmPassword;

  /// No description provided for @e2eePasswordsDiffer.
  ///
  /// In pl, this message translates to:
  /// **'Hasła się różnią'**
  String get e2eePasswordsDiffer;

  /// No description provided for @e2eePasswordPolicy.
  ///
  /// In pl, this message translates to:
  /// **'Hasło szyfrowania nie spełnia wymagań.'**
  String get e2eePasswordPolicy;

  /// No description provided for @e2eeComposerNotReady.
  ///
  /// In pl, this message translates to:
  /// **'Szyfrowanie tego pokoju nie jest jeszcze gotowe. Wiadomości poczekają i wyjdą zaszyfrowane, gdy przyjdzie klucz.'**
  String get e2eeComposerNotReady;

  /// No description provided for @e2eeChangeSave.
  ///
  /// In pl, this message translates to:
  /// **'Zapisz zmiany'**
  String get e2eeChangeSave;

  /// No description provided for @e2eeChangeDone.
  ///
  /// In pl, this message translates to:
  /// **'Hasło szyfrowania zostało zmienione'**
  String get e2eeChangeDone;

  /// No description provided for @e2eeResetTitle.
  ///
  /// In pl, this message translates to:
  /// **'Resetuj hasło szyfrowania'**
  String get e2eeResetTitle;

  /// No description provided for @e2eeResetBody.
  ///
  /// In pl, this message translates to:
  /// **'Reset wyloguje cię na wszystkich urządzeniach, a po ponownym zalogowaniu powstanie nowe hasło szyfrowania. Odzyskasz dostęp do szyfrowanych pokoi, w których ktoś z członków jest online, ale nie do tych, w których nikogo nie ma.'**
  String get e2eeResetBody;

  /// No description provided for @e2eeResetWarning.
  ///
  /// In pl, this message translates to:
  /// **'Wiadomości zaszyfrowane starymi kluczami mogą zostać nieczytelne na zawsze.'**
  String get e2eeResetWarning;

  /// No description provided for @e2eeResetConfirm.
  ///
  /// In pl, this message translates to:
  /// **'Resetuj'**
  String get e2eeResetConfirm;

  /// No description provided for @e2eeResetTwoFactor.
  ///
  /// In pl, this message translates to:
  /// **'Potwierdź reset.'**
  String get e2eeResetTwoFactor;

  /// No description provided for @e2eeResetAccountPassword.
  ///
  /// In pl, this message translates to:
  /// **'Hasło do konta'**
  String get e2eeResetAccountPassword;

  /// No description provided for @e2eeResetInvalidCode.
  ///
  /// In pl, this message translates to:
  /// **'Zły kod albo hasło. Spróbuj ponownie.'**
  String get e2eeResetInvalidCode;

  /// No description provided for @e2eeMenuSection.
  ///
  /// In pl, this message translates to:
  /// **'Szyfrowanie end-to-end'**
  String get e2eeMenuSection;

  /// No description provided for @e2eeMenuRetry.
  ///
  /// In pl, this message translates to:
  /// **'Uruchom szyfrowanie ponownie'**
  String get e2eeMenuRetry;

  /// No description provided for @e2eeEncrypted.
  ///
  /// In pl, this message translates to:
  /// **'Zaszyfrowany'**
  String get e2eeEncrypted;

  /// No description provided for @e2eeRoomIsEncrypted.
  ///
  /// In pl, this message translates to:
  /// **'{room} jest szyfrowany'**
  String e2eeRoomIsEncrypted(String room);

  /// No description provided for @e2eeRoomSaveToAccess.
  ///
  /// In pl, this message translates to:
  /// **'Zapisz hasło szyfrowania end-to-end, żeby uzyskać dostęp'**
  String get e2eeRoomSaveToAccess;

  /// No description provided for @e2eeRoomEnterToAccess.
  ///
  /// In pl, this message translates to:
  /// **'Podaj hasło szyfrowania end-to-end, żeby uzyskać dostęp'**
  String get e2eeRoomEnterToAccess;

  /// No description provided for @e2eeRoomCheckBack.
  ///
  /// In pl, this message translates to:
  /// **'Sprawdź później'**
  String get e2eeRoomCheckBack;

  /// No description provided for @e2eeRoomWaitingKeys.
  ///
  /// In pl, this message translates to:
  /// **'Klucze szyfrowania pokoju {room} muszą zostać zaktualizowane, żeby dać ci dostęp. Musi być wtedy online inny członek pokoju.'**
  String e2eeRoomWaitingKeys(String room);

  /// No description provided for @e2eeRoomRequestKey.
  ///
  /// In pl, this message translates to:
  /// **'Poproś ponownie o klucz'**
  String get e2eeRoomRequestKey;

  /// No description provided for @e2eeRoomKeyRequested.
  ///
  /// In pl, this message translates to:
  /// **'Poproszono członków pokoju o klucz'**
  String get e2eeRoomKeyRequested;

  /// No description provided for @e2eeEnable.
  ///
  /// In pl, this message translates to:
  /// **'Włącz szyfrowanie E2E'**
  String get e2eeEnable;

  /// No description provided for @e2eeDisable.
  ///
  /// In pl, this message translates to:
  /// **'Wyłącz szyfrowanie E2E'**
  String get e2eeDisable;

  /// No description provided for @e2eeEnableTitle.
  ///
  /// In pl, this message translates to:
  /// **'Włączyć szyfrowanie?'**
  String get e2eeEnableTitle;

  /// No description provided for @e2eeEnableBody.
  ///
  /// In pl, this message translates to:
  /// **'Szyfrowanie end-to-end chroni prywatność rozmowy: wiadomości i pliki w tym pokoju odczytają tylko jego członkowie. Wcześniejsze wiadomości zostaną bez szyfrowania.'**
  String get e2eeEnableBody;

  /// No description provided for @e2eeEnableConfirm.
  ///
  /// In pl, this message translates to:
  /// **'Włącz szyfrowanie'**
  String get e2eeEnableConfirm;

  /// No description provided for @e2eeDisableTitle.
  ///
  /// In pl, this message translates to:
  /// **'Wyłączyć szyfrowanie?'**
  String get e2eeDisableTitle;

  /// No description provided for @e2eeDisableBody.
  ///
  /// In pl, this message translates to:
  /// **'Wyłączenie szyfrowania osłabi prywatność tego pokoju: nowe wiadomości i pliki będą wysyłane bez szyfrowania i serwer zobaczy ich treść. Szyfrowanie można później włączyć ponownie.'**
  String get e2eeDisableBody;

  /// No description provided for @e2eeDisableConfirm.
  ///
  /// In pl, this message translates to:
  /// **'Wyłącz szyfrowanie'**
  String get e2eeDisableConfirm;

  /// No description provided for @e2eeEnabledForRoom.
  ///
  /// In pl, this message translates to:
  /// **'Szyfrowanie end-to-end włączone w {room}'**
  String e2eeEnabledForRoom(String room);

  /// No description provided for @e2eeDisabledForRoom.
  ///
  /// In pl, this message translates to:
  /// **'Szyfrowanie end-to-end wyłączone w {room}'**
  String e2eeDisabledForRoom(String room);

  /// No description provided for @e2eeToggleFailed.
  ///
  /// In pl, this message translates to:
  /// **'Nie udało się zmienić szyfrowania pokoju.'**
  String get e2eeToggleFailed;

  /// No description provided for @e2eeEnforced.
  ///
  /// In pl, this message translates to:
  /// **'Serwer wymaga szyfrowania pokoi prywatnych.'**
  String get e2eeEnforced;

  /// No description provided for @e2eeResetRoomKeyHint.
  ///
  /// In pl, this message translates to:
  /// **'Jeśli nikt nie ma dostępu do zaszyfrowanych treści, możesz zamiast tego zresetować klucze szyfrowania.'**
  String get e2eeResetRoomKeyHint;

  /// No description provided for @e2eeResetRoomKeyTitle.
  ///
  /// In pl, this message translates to:
  /// **'Zresetuj klucze szyfrowania'**
  String get e2eeResetRoomKeyTitle;

  /// No description provided for @e2eeResetRoomKeyDescription.
  ///
  /// In pl, this message translates to:
  /// **'Reset kluczy zostawia szyfrowanie włączone, ale dostęp do wcześniej zaszyfrowanych treści może przepaść.'**
  String get e2eeResetRoomKeyDescription;

  /// No description provided for @e2eeResetRoomKeyButton.
  ///
  /// In pl, this message translates to:
  /// **'Zresetuj klucze szyfrowania pokoju'**
  String get e2eeResetRoomKeyButton;

  /// No description provided for @e2eeResetRoomKeyModalBody.
  ///
  /// In pl, this message translates to:
  /// **'Reset kluczy zalecamy tylko wtedy, gdy żaden członek pokoju nie ma ważnego klucza, który przywróciłby dostęp do wcześniejszych treści. Wszyscy członkowie mogą stracić dostęp do wcześniej zaszyfrowanych treści. Zachowaj ostrożność.'**
  String get e2eeResetRoomKeyModalBody;

  /// No description provided for @e2eeResetRoomKeyIrreversible.
  ///
  /// In pl, this message translates to:
  /// **'Tej operacji nie można cofnąć.'**
  String get e2eeResetRoomKeyIrreversible;

  /// No description provided for @e2eeResetRoomKeyDone.
  ///
  /// In pl, this message translates to:
  /// **'Klucze szyfrowania zresetowane'**
  String get e2eeResetRoomKeyDone;

  /// No description provided for @e2eeResetRoomKeyFailed.
  ///
  /// In pl, this message translates to:
  /// **'Nie udało się zresetować kluczy szyfrowania.'**
  String get e2eeResetRoomKeyFailed;

  /// No description provided for @e2eMsgEncrypted.
  ///
  /// In pl, this message translates to:
  /// **'Zaszyfrowana end-to-end'**
  String get e2eMsgEncrypted;

  /// No description provided for @e2eMsgWaitingForKey.
  ///
  /// In pl, this message translates to:
  /// **'Czekam na klucz szyfrowania…'**
  String get e2eMsgWaitingForKey;

  /// No description provided for @e2eMsgNotReady.
  ///
  /// In pl, this message translates to:
  /// **'Szyfrowanie end-to-end nie jest gotowe'**
  String get e2eMsgNotReady;

  /// No description provided for @e2eMsgUnknownKey.
  ///
  /// In pl, this message translates to:
  /// **'Wiadomość zaszyfrowana kluczem, którego nie masz'**
  String get e2eMsgUnknownKey;

  /// No description provided for @e2eMsgCorrupted.
  ///
  /// In pl, this message translates to:
  /// **'Nie udało się odszyfrować wiadomości'**
  String get e2eMsgCorrupted;

  /// No description provided for @e2eMsgUnsupported.
  ///
  /// In pl, this message translates to:
  /// **'Nieobsługiwany sposób szyfrowania'**
  String get e2eMsgUnsupported;

  /// No description provided for @e2eBlockUnknownRoom.
  ///
  /// In pl, this message translates to:
  /// **'Wyślę po wczytaniu pokoju, zaszyfrowaną'**
  String get e2eBlockUnknownRoom;

  /// No description provided for @e2eBlockNotReady.
  ///
  /// In pl, this message translates to:
  /// **'Wyślę, gdy szyfrowanie będzie gotowe'**
  String get e2eBlockNotReady;

  /// No description provided for @e2eBlockWaitingForKey.
  ///
  /// In pl, this message translates to:
  /// **'Wyślę po otrzymaniu klucza szyfrowania pokoju'**
  String get e2eBlockWaitingForKey;

  /// No description provided for @e2eBlockFilesDisabled.
  ///
  /// In pl, this message translates to:
  /// **'Serwer nie pozwala wysyłać plików w pokojach szyfrowanych'**
  String get e2eBlockFilesDisabled;

  /// No description provided for @e2eBlockEncryptionDisabled.
  ///
  /// In pl, this message translates to:
  /// **'Pokój nie jest już szyfrowany, więc wiadomość nie poszła'**
  String get e2eBlockEncryptionDisabled;

  /// No description provided for @e2eDiscard.
  ///
  /// In pl, this message translates to:
  /// **'Odrzuć'**
  String get e2eDiscard;

  /// No description provided for @e2eSendUnencrypted.
  ///
  /// In pl, this message translates to:
  /// **'Wyślij bez szyfrowania'**
  String get e2eSendUnencrypted;

  /// No description provided for @e2eSendUnencryptedTitle.
  ///
  /// In pl, this message translates to:
  /// **'Wysłać bez szyfrowania?'**
  String get e2eSendUnencryptedTitle;

  /// No description provided for @e2eSendUnencryptedBody.
  ///
  /// In pl, this message translates to:
  /// **'Pokój przestał być szyfrowany. Wiadomości napisane w nim, gdy był szyfrowany, zostaną wysłane jawnie i serwer zobaczy ich treść.'**
  String get e2eSendUnencryptedBody;

  /// No description provided for @e2eSendUnencryptedFailed.
  ///
  /// In pl, this message translates to:
  /// **'Nie udało się wysłać wiadomości bez szyfrowania.'**
  String get e2eSendUnencryptedFailed;

  /// No description provided for @e2eEditBlocked.
  ///
  /// In pl, this message translates to:
  /// **'Nie można edytować tej wiadomości. {reason}'**
  String e2eEditBlocked(String reason);

  /// No description provided for @e2eEditUndecryptable.
  ///
  /// In pl, this message translates to:
  /// **'Nie można edytować wiadomości, której nie udało się odszyfrować'**
  String get e2eEditUndecryptable;

  /// No description provided for @e2eReasonNotReady.
  ///
  /// In pl, this message translates to:
  /// **'Szyfrowanie end-to-end nie jest gotowe.'**
  String get e2eReasonNotReady;

  /// No description provided for @e2eReasonNoKey.
  ///
  /// In pl, this message translates to:
  /// **'Brak klucza szyfrowania pokoju.'**
  String get e2eReasonNoKey;

  /// No description provided for @e2eReasonFiles.
  ///
  /// In pl, this message translates to:
  /// **'Serwer nie pozwala wysyłać plików w pokojach szyfrowanych.'**
  String get e2eReasonFiles;

  /// No description provided for @e2eReasonDisabled.
  ///
  /// In pl, this message translates to:
  /// **'Pokój nie jest już szyfrowany. Najpierw wyślij jego wiadomości bez szyfrowania.'**
  String get e2eReasonDisabled;

  /// No description provided for @e2eFileCorrupted.
  ///
  /// In pl, this message translates to:
  /// **'Plik jest uszkodzony albo został podmieniony'**
  String get e2eFileCorrupted;

  /// No description provided for @e2eFileUnavailable.
  ///
  /// In pl, this message translates to:
  /// **'Nie można odszyfrować pliku'**
  String get e2eFileUnavailable;

  /// No description provided for @e2eDiscussionFirstMessageDisabled.
  ///
  /// In pl, this message translates to:
  /// **'W tej dyskusji można wysyłać wiadomości szyfrowane end-to-end dopiero po jej utworzeniu.'**
  String get e2eDiscussionFirstMessageDisabled;

  /// No description provided for @e2eCreateEncryptedHint.
  ///
  /// In pl, this message translates to:
  /// **'Wiadomości będą szyfrowane end-to-end'**
  String get e2eCreateEncryptedHint;

  /// No description provided for @e2eCreateEnforced.
  ///
  /// In pl, this message translates to:
  /// **'Wymagane przez zasady bezpieczeństwa serwera'**
  String get e2eCreateEnforced;

  /// No description provided for @logoutE2eeUnsaved.
  ///
  /// In pl, this message translates to:
  /// **'Hasło szyfrowania nie jest zapisane. Po wylogowaniu przepadnie, a zaszyfrowane wiadomości staną się nieczytelne. Zapisz je teraz:'**
  String get logoutE2eeUnsaved;

  /// No description provided for @logoutUnsent.
  ///
  /// In pl, this message translates to:
  /// **'{count, plural, one{Jedna niewysłana wiadomość zostanie usunięta z tego urządzenia.} few{{count} niewysłane wiadomości zostaną usunięte z tego urządzenia.} many{{count} niewysłanych wiadomości zostanie usuniętych z tego urządzenia.} other{{count} niewysłanej wiadomości zostanie usunięte z tego urządzenia.}}'**
  String logoutUnsent(int count);

  /// No description provided for @logoutUploads.
  ///
  /// In pl, this message translates to:
  /// **'{count, plural, one{Jeden plik jest jeszcze wysyłany albo czeka na ponowienie i przepadnie.} few{{count} pliki są jeszcze wysyłane albo czekają na ponowienie i przepadną.} many{{count} plików jest jeszcze wysyłanych albo czeka na ponowienie i przepadnie.} other{{count} pliku jest jeszcze wysyłane i przepadnie.}}'**
  String logoutUploads(int count);

  /// No description provided for @logoutDeviceHistory.
  ///
  /// In pl, this message translates to:
  /// **'Kopia historii na tym urządzeniu też zostanie usunięta. Nie ma jej na serwerze ani na innych urządzeniach. Żeby ją zachować, najpierw zapisz ją do pliku na stronie „Historia na tym urządzeniu”.'**
  String get logoutDeviceHistory;

  /// No description provided for @logoutAnyway.
  ///
  /// In pl, this message translates to:
  /// **'Wyloguj mimo to'**
  String get logoutAnyway;

  /// No description provided for @accountsBackToAccounts.
  ///
  /// In pl, this message translates to:
  /// **'Wróć do kont'**
  String get accountsBackToAccounts;

  /// No description provided for @accountsAdd.
  ///
  /// In pl, this message translates to:
  /// **'Dodaj konto'**
  String get accountsAdd;

  /// No description provided for @accountsMentions.
  ///
  /// In pl, this message translates to:
  /// **'{count, plural, one{1 wzmianka} few{{count} wzmianki} many{{count} wzmianek} other{{count} wzmianki}}'**
  String accountsMentions(int count);

  /// No description provided for @accountsUnread.
  ///
  /// In pl, this message translates to:
  /// **'nieprzeczytane'**
  String get accountsUnread;

  /// No description provided for @accountsMuted.
  ///
  /// In pl, this message translates to:
  /// **'powiadomienia wyciszone'**
  String get accountsMuted;

  /// No description provided for @accountsOffline.
  ///
  /// In pl, this message translates to:
  /// **'brak połączenia'**
  String get accountsOffline;

  /// No description provided for @accountsExpired.
  ///
  /// In pl, this message translates to:
  /// **'sesja wygasła'**
  String get accountsExpired;

  /// No description provided for @accountsOpening.
  ///
  /// In pl, this message translates to:
  /// **'otwiera się'**
  String get accountsOpening;

  /// No description provided for @accountsSwitch.
  ///
  /// In pl, this message translates to:
  /// **'Przełącz konto, teraz {server}'**
  String accountsSwitch(String server);

  /// No description provided for @accountsMenuTitle.
  ///
  /// In pl, this message translates to:
  /// **'Konto {server}'**
  String accountsMenuTitle(String server);

  /// No description provided for @accountsMute.
  ///
  /// In pl, this message translates to:
  /// **'Wycisz powiadomienia'**
  String get accountsMute;

  /// No description provided for @accountsUnmute.
  ///
  /// In pl, this message translates to:
  /// **'Włącz powiadomienia'**
  String get accountsUnmute;

  /// No description provided for @accountsTheme.
  ///
  /// In pl, this message translates to:
  /// **'Motyw tego serwera'**
  String get accountsTheme;

  /// No description provided for @accountsThemeGlobal.
  ///
  /// In pl, this message translates to:
  /// **'Jak globalnie'**
  String get accountsThemeGlobal;

  /// No description provided for @accountsMoveUp.
  ///
  /// In pl, this message translates to:
  /// **'Przesuń wyżej'**
  String get accountsMoveUp;

  /// No description provided for @accountsMoveDown.
  ///
  /// In pl, this message translates to:
  /// **'Przesuń niżej'**
  String get accountsMoveDown;

  /// No description provided for @accountsLogout.
  ///
  /// In pl, this message translates to:
  /// **'Wyloguj z tego serwera'**
  String get accountsLogout;

  /// No description provided for @accountsExpiredNotice.
  ///
  /// In pl, this message translates to:
  /// **'Sesja na {server} wygasła.'**
  String accountsExpiredNotice(String server);

  /// No description provided for @accountsKeysResetNotice.
  ///
  /// In pl, this message translates to:
  /// **'Klucze szyfrowania na {server} zostały zresetowane, a serwer wylogował to konto.'**
  String accountsKeysResetNotice(String server);

  /// No description provided for @accountsSignInAgain.
  ///
  /// In pl, this message translates to:
  /// **'Zaloguj się'**
  String get accountsSignInAgain;

  /// No description provided for @linkAddAccount.
  ///
  /// In pl, this message translates to:
  /// **'Zaloguj się na {host}, aby otworzyć link. Konto dojdzie do listy kont, a obecne zostaną.'**
  String linkAddAccount(String host);

  /// No description provided for @roomDraft.
  ///
  /// In pl, this message translates to:
  /// **'Szkic'**
  String get roomDraft;

  /// No description provided for @roomDraftThread.
  ///
  /// In pl, this message translates to:
  /// **'Szkic w wątku'**
  String get roomDraftThread;

  /// No description provided for @roomDraftPreview.
  ///
  /// In pl, this message translates to:
  /// **'Szkic: {text}'**
  String roomDraftPreview(String text);

  /// No description provided for @localSearchTitle.
  ///
  /// In pl, this message translates to:
  /// **'Szukaj w wiadomościach'**
  String get localSearchTitle;

  /// No description provided for @localSearchRoomListEntry.
  ///
  /// In pl, this message translates to:
  /// **'Szukaj w wiadomościach: „{text}”'**
  String localSearchRoomListEntry(String text);

  /// No description provided for @localSearchPlaceholder.
  ///
  /// In pl, this message translates to:
  /// **'Szukaj we wszystkich pokojach'**
  String get localSearchPlaceholder;

  /// No description provided for @localSearchClear.
  ///
  /// In pl, this message translates to:
  /// **'Wyczyść wyszukiwanie'**
  String get localSearchClear;

  /// No description provided for @localSearchHint.
  ///
  /// In pl, this message translates to:
  /// **'Słowa w dowolnej kolejności, także ich fragmenty, a frazy w cudzysłowie. Wielkość liter i ogonki nie mają znaczenia.'**
  String get localSearchHint;

  /// No description provided for @localSearchRange.
  ///
  /// In pl, this message translates to:
  /// **'Na tym urządzeniu są wiadomości od {date}. Starszych może brakować.'**
  String localSearchRange(String date);

  /// No description provided for @localSearchRangeEmpty.
  ///
  /// In pl, this message translates to:
  /// **'Na tym urządzeniu nie ma jeszcze wiadomości do przeszukania.'**
  String get localSearchRangeEmpty;

  /// No description provided for @localSearchIndexing.
  ///
  /// In pl, this message translates to:
  /// **'Przygotowanie wyszukiwania: {count} wiadomości. Wyniki mogą być niepełne.'**
  String localSearchIndexing(int count);

  /// No description provided for @localSearchDownload.
  ///
  /// In pl, this message translates to:
  /// **'Historia na tym urządzeniu'**
  String get localSearchDownload;

  /// No description provided for @localSearchStart.
  ///
  /// In pl, this message translates to:
  /// **'Wpisz tekst albo wybierz filtr.'**
  String get localSearchStart;

  /// No description provided for @localSearchEmpty.
  ///
  /// In pl, this message translates to:
  /// **'Brak wyników na tym urządzeniu.'**
  String get localSearchEmpty;

  /// No description provided for @localSearchFailed.
  ///
  /// In pl, this message translates to:
  /// **'Nie udało się przeszukać wiadomości.'**
  String get localSearchFailed;

  /// No description provided for @localSearchUnavailable.
  ///
  /// In pl, this message translates to:
  /// **'Szukanie na tym urządzeniu jest niedostępne.'**
  String get localSearchUnavailable;

  /// No description provided for @localSearchCount.
  ///
  /// In pl, this message translates to:
  /// **'{count, plural, =0{Brak wyników} one{{count} wynik} few{{count} wyniki} many{{count} wyników} other{{count} wyniku}}'**
  String localSearchCount(int count);

  /// No description provided for @localSearchFilterPerson.
  ///
  /// In pl, this message translates to:
  /// **'Osoba: {name}'**
  String localSearchFilterPerson(String name);

  /// No description provided for @localSearchFilterPersonAny.
  ///
  /// In pl, this message translates to:
  /// **'wszyscy'**
  String get localSearchFilterPersonAny;

  /// No description provided for @localSearchFilterRoom.
  ///
  /// In pl, this message translates to:
  /// **'Pokój: {name}'**
  String localSearchFilterRoom(String name);

  /// No description provided for @localSearchFilterRoomAny.
  ///
  /// In pl, this message translates to:
  /// **'wszystkie'**
  String get localSearchFilterRoomAny;

  /// No description provided for @localSearchFilterDate.
  ///
  /// In pl, this message translates to:
  /// **'Data: {range}'**
  String localSearchFilterDate(String range);

  /// No description provided for @localSearchDateAny.
  ///
  /// In pl, this message translates to:
  /// **'dowolna'**
  String get localSearchDateAny;

  /// No description provided for @localSearchDateWeek.
  ///
  /// In pl, this message translates to:
  /// **'ostatni tydzień'**
  String get localSearchDateWeek;

  /// No description provided for @localSearchDateMonth.
  ///
  /// In pl, this message translates to:
  /// **'ostatni miesiąc'**
  String get localSearchDateMonth;

  /// No description provided for @localSearchDateYear.
  ///
  /// In pl, this message translates to:
  /// **'ostatni rok'**
  String get localSearchDateYear;

  /// No description provided for @localSearchDateOlder.
  ///
  /// In pl, this message translates to:
  /// **'starsze niż rok'**
  String get localSearchDateOlder;

  /// No description provided for @localSearchDateCustom.
  ///
  /// In pl, this message translates to:
  /// **'własny zakres…'**
  String get localSearchDateCustom;

  /// No description provided for @localSearchDateBetween.
  ///
  /// In pl, this message translates to:
  /// **'{from} – {to}'**
  String localSearchDateBetween(String from, String to);

  /// No description provided for @localSearchFilterFiles.
  ///
  /// In pl, this message translates to:
  /// **'Tylko z plikami'**
  String get localSearchFilterFiles;

  /// No description provided for @localSearchPickPerson.
  ///
  /// In pl, this message translates to:
  /// **'Wybierz osobę'**
  String get localSearchPickPerson;

  /// No description provided for @localSearchPickRoom.
  ///
  /// In pl, this message translates to:
  /// **'Wybierz pokój'**
  String get localSearchPickRoom;

  /// No description provided for @localSearchPickSearch.
  ///
  /// In pl, this message translates to:
  /// **'Szukaj'**
  String get localSearchPickSearch;

  /// No description provided for @localSearchPickEmpty.
  ///
  /// In pl, this message translates to:
  /// **'Nic nie znaleziono.'**
  String get localSearchPickEmpty;

  /// No description provided for @localSearchHitLabel.
  ///
  /// In pl, this message translates to:
  /// **'{author} w {room}, {date}: {text}'**
  String localSearchHitLabel(
    String author,
    String room,
    String date,
    String text,
  );

  /// No description provided for @localSearchFromServer.
  ///
  /// In pl, this message translates to:
  /// **'Z serwera'**
  String get localSearchFromServer;

  /// No description provided for @localSearchRoomRange.
  ///
  /// In pl, this message translates to:
  /// **'Najpierw wyniki z tego urządzenia (od {date}), potem z serwera.'**
  String localSearchRoomRange(String date);

  /// No description provided for @localSearchRoomEncrypted.
  ///
  /// In pl, this message translates to:
  /// **'Pokój jest szyfrowany, więc szukanie obejmuje tylko wiadomości na tym urządzeniu.'**
  String get localSearchRoomEncrypted;

  /// No description provided for @localSearchRoomLeft.
  ///
  /// In pl, this message translates to:
  /// **'Pokój opuszczono, więc szukanie obejmuje tylko wiadomości na tym urządzeniu.'**
  String get localSearchRoomLeft;

  /// No description provided for @localSearchOffline.
  ///
  /// In pl, this message translates to:
  /// **'Bez połączenia: wyniki tylko z tego urządzenia.'**
  String get localSearchOffline;

  /// No description provided for @localSearchServerFailed.
  ///
  /// In pl, this message translates to:
  /// **'Nie udało się przeszukać serwera.'**
  String get localSearchServerFailed;

  /// No description provided for @localSearchAllRooms.
  ///
  /// In pl, this message translates to:
  /// **'Szukaj we wszystkich pokojach'**
  String get localSearchAllRooms;

  /// No description provided for @localSearchOpsTitle.
  ///
  /// In pl, this message translates to:
  /// **'Operatory (działają też angielskie)'**
  String get localSearchOpsTitle;

  /// No description provided for @localSearchOpAuthorExample.
  ///
  /// In pl, this message translates to:
  /// **'od:anna'**
  String get localSearchOpAuthorExample;

  /// No description provided for @localSearchOpAuthor.
  ///
  /// In pl, this message translates to:
  /// **'wiadomości osoby (także from:)'**
  String get localSearchOpAuthor;

  /// No description provided for @localSearchOpRoomExample.
  ///
  /// In pl, this message translates to:
  /// **'w:general'**
  String get localSearchOpRoomExample;

  /// No description provided for @localSearchOpRoom.
  ///
  /// In pl, this message translates to:
  /// **'w pokoju (in:)'**
  String get localSearchOpRoom;

  /// No description provided for @localSearchOpHasExample.
  ///
  /// In pl, this message translates to:
  /// **'ma:plik  ma:link'**
  String get localSearchOpHasExample;

  /// No description provided for @localSearchOpHas.
  ///
  /// In pl, this message translates to:
  /// **'z plikiem albo odnośnikiem (has:file, has:link)'**
  String get localSearchOpHas;

  /// No description provided for @localSearchOpDateExample.
  ///
  /// In pl, this message translates to:
  /// **'po:1.12.2026  przed:dziś'**
  String get localSearchOpDateExample;

  /// No description provided for @localSearchOpDate.
  ///
  /// In pl, this message translates to:
  /// **'po dniu albo przed dniem (after:, before:)'**
  String get localSearchOpDate;

  /// No description provided for @localSearchOpPinnedExample.
  ///
  /// In pl, this message translates to:
  /// **'przypięte:'**
  String get localSearchOpPinnedExample;

  /// No description provided for @localSearchOpPinned.
  ///
  /// In pl, this message translates to:
  /// **'tylko przypięte (is:pinned)'**
  String get localSearchOpPinned;

  /// No description provided for @localSearchOpExcludeExample.
  ///
  /// In pl, this message translates to:
  /// **'-słowo'**
  String get localSearchOpExcludeExample;

  /// No description provided for @localSearchOpExclude.
  ///
  /// In pl, this message translates to:
  /// **'bez tego słowa albo frazy'**
  String get localSearchOpExclude;

  /// No description provided for @localSearchOpQuotedExample.
  ///
  /// In pl, this message translates to:
  /// **'od:\"Anna Nowak\"'**
  String get localSearchOpQuotedExample;

  /// No description provided for @localSearchOpQuoted.
  ///
  /// In pl, this message translates to:
  /// **'nazwy ze spacją w cudzysłowie'**
  String get localSearchOpQuoted;

  /// No description provided for @localSearchMissingPerson.
  ///
  /// In pl, this message translates to:
  /// **'Na tym urządzeniu nie ma wiadomości osoby „{name}”. Wybierz osobę z podpowiedzi albo w filtrze.'**
  String localSearchMissingPerson(String name);

  /// No description provided for @localSearchMissingRoom.
  ///
  /// In pl, this message translates to:
  /// **'Nie ma pokoju „{name}”. Wybierz pokój z podpowiedzi albo w filtrze.'**
  String localSearchMissingRoom(String name);

  /// No description provided for @localSearchSuggestions.
  ///
  /// In pl, this message translates to:
  /// **'Podpowiedzi'**
  String get localSearchSuggestions;

  /// No description provided for @localSearchDateFrom.
  ///
  /// In pl, this message translates to:
  /// **'od {date}'**
  String localSearchDateFrom(String date);

  /// No description provided for @localSearchDateUntil.
  ///
  /// In pl, this message translates to:
  /// **'do {date}'**
  String localSearchDateUntil(String date);

  /// No description provided for @deviceHistoryTitle.
  ///
  /// In pl, this message translates to:
  /// **'Historia na tym urządzeniu'**
  String get deviceHistoryTitle;

  /// No description provided for @deviceHistoryKeep.
  ///
  /// In pl, this message translates to:
  /// **'Zachowuj historię na tym urządzeniu'**
  String get deviceHistoryKeep;

  /// No description provided for @deviceHistoryKeepBody.
  ///
  /// In pl, this message translates to:
  /// **'Aplikacja sama pobiera wiadomości ze wszystkich pokoi konta, także szyfrowanych, razem z odpowiedziami w wątkach, i obejmuje pokoje dołączone później. Wiadomości, które serwer usunie po terminie, zostają tutaj, a usunięte ręcznie znikają jak dotąd. Pobieranie trwa tylko wtedy, gdy aplikacja działa, więc trzeba ją czasem uruchomić. Kopia jest tylko tutaj, nie ma jej na serwerze ani na innych urządzeniach, a wylogowanie ją usuwa.'**
  String get deviceHistoryKeepBody;

  /// No description provided for @deviceHistoryPolicy.
  ///
  /// In pl, this message translates to:
  /// **'{days, plural, one{Serwer usuwa wiadomości starsze niż {days} dzień.} few{Serwer usuwa wiadomości starsze niż {days} dni.} many{Serwer usuwa wiadomości starsze niż {days} dni.} other{Serwer usuwa wiadomości starsze niż {days} dnia.}}'**
  String deviceHistoryPolicy(int days);

  /// No description provided for @deviceHistoryNoPolicy.
  ///
  /// In pl, this message translates to:
  /// **'Serwer nie ma teraz włączonego terminu przechowywania.'**
  String get deviceHistoryNoPolicy;

  /// No description provided for @deviceHistoryDownload.
  ///
  /// In pl, this message translates to:
  /// **'Pobierz całą historię'**
  String get deviceHistoryDownload;

  /// No description provided for @deviceHistoryDownloadBody.
  ///
  /// In pl, this message translates to:
  /// **'Pobiera w tle wszystkie wiadomości dostępne na serwerze, także odpowiedzi w wątkach, a potem uzgadnia je z serwerem. Dzięki temu da się je przeszukiwać bez sieci. Niczego nie oznacza jako przeczytane.'**
  String get deviceHistoryDownloadBody;

  /// No description provided for @deviceHistoryStart.
  ///
  /// In pl, this message translates to:
  /// **'Pobierz'**
  String get deviceHistoryStart;

  /// No description provided for @deviceHistoryPause.
  ///
  /// In pl, this message translates to:
  /// **'Wstrzymaj'**
  String get deviceHistoryPause;

  /// No description provided for @deviceHistoryResume.
  ///
  /// In pl, this message translates to:
  /// **'Wznów'**
  String get deviceHistoryResume;

  /// No description provided for @deviceHistoryCancel.
  ///
  /// In pl, this message translates to:
  /// **'Przestań pobierać'**
  String get deviceHistoryCancel;

  /// No description provided for @deviceHistoryProgress.
  ///
  /// In pl, this message translates to:
  /// **'Pokoje: {done} z {total}, pobrane wiadomości: {messages}.'**
  String deviceHistoryProgress(int done, int total, String messages);

  /// No description provided for @deviceHistoryPaused.
  ///
  /// In pl, this message translates to:
  /// **'Pobieranie wstrzymane.'**
  String get deviceHistoryPaused;

  /// No description provided for @deviceHistoryWaiting.
  ///
  /// In pl, this message translates to:
  /// **'Czeka na połączenie z serwerem.'**
  String get deviceHistoryWaiting;

  /// No description provided for @deviceHistoryDone.
  ///
  /// In pl, this message translates to:
  /// **'Historia pobrana. Pobrane pokoje są uzgadniane z serwerem.'**
  String get deviceHistoryDone;

  /// No description provided for @deviceHistoryEnableTitle.
  ///
  /// In pl, this message translates to:
  /// **'Zachowywać historię na tym urządzeniu?'**
  String get deviceHistoryEnableTitle;

  /// No description provided for @deviceHistoryEnableBody.
  ///
  /// In pl, this message translates to:
  /// **'Treść wiadomości, także z pokoi szyfrowanych, będzie zapisana na tym urządzeniu w bazie bez własnego szyfrowania. Może ją odczytać każdy, kto ma dostęp do plików tego użytkownika w systemie.'**
  String get deviceHistoryEnableBody;

  /// No description provided for @deviceHistoryEnableConfirm.
  ///
  /// In pl, this message translates to:
  /// **'Włącz'**
  String get deviceHistoryEnableConfirm;

  /// No description provided for @deviceHistoryAuto.
  ///
  /// In pl, this message translates to:
  /// **'Pobieranie historii'**
  String get deviceHistoryAuto;

  /// No description provided for @deviceHistoryWorking.
  ///
  /// In pl, this message translates to:
  /// **'Trwa pobieranie.'**
  String get deviceHistoryWorking;

  /// No description provided for @deviceHistoryUpToDate.
  ///
  /// In pl, this message translates to:
  /// **'Historia aktualna, sprawdzona {date}.'**
  String deviceHistoryUpToDate(String date);

  /// No description provided for @deviceHistoryNoRooms.
  ///
  /// In pl, this message translates to:
  /// **'Konto nie ma teraz żadnych pokoi. Historia pokoi, do których dołączysz, będzie pobierana sama.'**
  String get deviceHistoryNoRooms;

  /// No description provided for @deviceHistoryAllExcluded.
  ///
  /// In pl, this message translates to:
  /// **'Wszystkie pokoje są wyłączone na liście niżej, więc historia nie jest pobierana. Historia pokoi, które tam włączysz albo do których dołączysz, będzie pobierana sama.'**
  String get deviceHistoryAllExcluded;

  /// No description provided for @deviceHistoryRooms.
  ///
  /// In pl, this message translates to:
  /// **'Pokoje'**
  String get deviceHistoryRooms;

  /// No description provided for @deviceHistoryRoomsBody.
  ///
  /// In pl, this message translates to:
  /// **'Wyłączenie pokoju zatrzymuje pobieranie jego historii. Wiadomości już pobrane zostają na urządzeniu.'**
  String get deviceHistoryRoomsBody;

  /// No description provided for @deviceHistoryRoomsSearch.
  ///
  /// In pl, this message translates to:
  /// **'Szukaj pokoju'**
  String get deviceHistoryRoomsSearch;

  /// No description provided for @deviceHistoryRoomsEmpty.
  ///
  /// In pl, this message translates to:
  /// **'Żaden pokój nie pasuje.'**
  String get deviceHistoryRoomsEmpty;

  /// No description provided for @deviceHistoryRoomsNone.
  ///
  /// In pl, this message translates to:
  /// **'Konto nie ma teraz żadnych pokoi.'**
  String get deviceHistoryRoomsNone;

  /// No description provided for @deviceHistoryRoomsMore.
  ///
  /// In pl, this message translates to:
  /// **'Pokaż więcej'**
  String get deviceHistoryRoomsMore;

  /// No description provided for @deviceHistoryRoomDone.
  ///
  /// In pl, this message translates to:
  /// **'Pobrany'**
  String get deviceHistoryRoomDone;

  /// No description provided for @deviceHistoryRoomPending.
  ///
  /// In pl, this message translates to:
  /// **'Czeka na pobranie'**
  String get deviceHistoryRoomPending;

  /// No description provided for @deviceHistoryRoomExcluded.
  ///
  /// In pl, this message translates to:
  /// **'Wyłączony, pobrane wiadomości zostają'**
  String get deviceHistoryRoomExcluded;

  /// No description provided for @roomInfoKeepHistory.
  ///
  /// In pl, this message translates to:
  /// **'Zachowuj historię tego pokoju na urządzeniu'**
  String get roomInfoKeepHistory;

  /// No description provided for @roomInfoKeepHistoryBody.
  ///
  /// In pl, this message translates to:
  /// **'Wyłączenie zatrzymuje pobieranie. Wiadomości już pobrane zostają na urządzeniu.'**
  String get roomInfoKeepHistoryBody;

  /// No description provided for @deviceHistoryStorage.
  ///
  /// In pl, this message translates to:
  /// **'Miejsce na urządzeniu'**
  String get deviceHistoryStorage;

  /// No description provided for @deviceHistoryUsage.
  ///
  /// In pl, this message translates to:
  /// **'Wiadomości: {messages}, w tym zachowanych po terminie albo z opuszczonych pokoi: {archived}. Dane konta zajmują {size}.'**
  String deviceHistoryUsage(String messages, String archived, String size);

  /// No description provided for @deviceHistoryClear.
  ///
  /// In pl, this message translates to:
  /// **'Usuń zachowane wiadomości'**
  String get deviceHistoryClear;

  /// No description provided for @deviceHistoryClearTitle.
  ///
  /// In pl, this message translates to:
  /// **'Usunąć zachowane wiadomości?'**
  String get deviceHistoryClearTitle;

  /// No description provided for @deviceHistoryClearBody.
  ///
  /// In pl, this message translates to:
  /// **'Wiadomości, których serwer już nie ma, i historia opuszczonych pokoi znikną z tego urządzenia na zawsze. Nie da się ich odzyskać.'**
  String get deviceHistoryClearBody;

  /// No description provided for @deviceHistoryClearConfirm.
  ///
  /// In pl, this message translates to:
  /// **'Usuń'**
  String get deviceHistoryClearConfirm;

  /// No description provided for @deviceHistoryFiles.
  ///
  /// In pl, this message translates to:
  /// **'Pliki na tym urządzeniu'**
  String get deviceHistoryFiles;

  /// No description provided for @deviceHistoryFilesBody.
  ///
  /// In pl, this message translates to:
  /// **'Kopie plików z wiadomości otwierają się także wtedy, gdy serwer już ich nie ma. Aplikacja pobiera je w tle, powoli i nie w sieci komórkowej. Pliki z pokoi szyfrowanych zostają na dysku zaszyfrowane.'**
  String get deviceHistoryFilesBody;

  /// No description provided for @deviceHistoryFilesMode.
  ///
  /// In pl, this message translates to:
  /// **'Kopie plików'**
  String get deviceHistoryFilesMode;

  /// No description provided for @deviceHistoryFilesOff.
  ///
  /// In pl, this message translates to:
  /// **'Wyłączone'**
  String get deviceHistoryFilesOff;

  /// No description provided for @deviceHistoryFilesImages.
  ///
  /// In pl, this message translates to:
  /// **'Tylko obrazy'**
  String get deviceHistoryFilesImages;

  /// No description provided for @deviceHistoryFilesAll.
  ///
  /// In pl, this message translates to:
  /// **'Wszystkie pliki'**
  String get deviceHistoryFilesAll;

  /// No description provided for @deviceHistoryFilesNeedsKeep.
  ///
  /// In pl, this message translates to:
  /// **'Kopie powstają, gdy zachowywanie wiadomości jest włączone.'**
  String get deviceHistoryFilesNeedsKeep;

  /// No description provided for @deviceHistoryFilesLimit.
  ///
  /// In pl, this message translates to:
  /// **'Miejsce na kopie'**
  String get deviceHistoryFilesLimit;

  /// No description provided for @deviceHistoryFilesLimitBody.
  ///
  /// In pl, this message translates to:
  /// **'Po przekroczeniu znikają kopie z najstarszych wiadomości.'**
  String get deviceHistoryFilesLimitBody;

  /// No description provided for @deviceHistoryFilesFileLimit.
  ///
  /// In pl, this message translates to:
  /// **'Największy plik'**
  String get deviceHistoryFilesFileLimit;

  /// No description provided for @deviceHistoryFilesNoLimit.
  ///
  /// In pl, this message translates to:
  /// **'Bez limitu'**
  String get deviceHistoryFilesNoLimit;

  /// No description provided for @deviceHistoryFilesUsage.
  ///
  /// In pl, this message translates to:
  /// **'{count, plural, =0{Kopii plików jeszcze nie ma.} one{{count} kopia pliku zajmuje {size}.} few{{count} kopie plików zajmują {size}.} many{{count} kopii plików zajmuje {size}.} other{{count} kopii pliku zajmuje {size}.}}'**
  String deviceHistoryFilesUsage(int count, String size);

  /// No description provided for @deviceHistoryFilesCopying.
  ///
  /// In pl, this message translates to:
  /// **'Trwa kopiowanie plików.'**
  String get deviceHistoryFilesCopying;

  /// No description provided for @deviceHistoryFilesMetered.
  ///
  /// In pl, this message translates to:
  /// **'Czeka na sieć bez limitu danych, np. Wi-Fi.'**
  String get deviceHistoryFilesMetered;

  /// No description provided for @deviceHistoryFilesClear.
  ///
  /// In pl, this message translates to:
  /// **'Usuń kopie plików'**
  String get deviceHistoryFilesClear;

  /// No description provided for @deviceHistoryFilesClearTitle.
  ///
  /// In pl, this message translates to:
  /// **'Usunąć kopie plików?'**
  String get deviceHistoryFilesClearTitle;

  /// No description provided for @deviceHistoryFilesClearBody.
  ///
  /// In pl, this message translates to:
  /// **'Kopie znikną z tego urządzenia, a kopiowanie zostanie wyłączone. Plików, których serwer już nie ma, nie da się potem otworzyć.'**
  String get deviceHistoryFilesClearBody;

  /// No description provided for @deviceHistoryFilesWeb.
  ///
  /// In pl, this message translates to:
  /// **'W przeglądarce aplikacja nie trzyma kopii plików: nie ma trwałego miejsca na pliki. Obrazy, które już się wyświetliły, mogą jeszcze zostać w pamięci przeglądarki, dopóki jej nie wyczyści.'**
  String get deviceHistoryFilesWeb;

  /// No description provided for @deviceHistoryTransfer.
  ///
  /// In pl, this message translates to:
  /// **'Przeniesienie na inne urządzenie'**
  String get deviceHistoryTransfer;

  /// No description provided for @deviceHistoryTransferBody.
  ///
  /// In pl, this message translates to:
  /// **'Zapisz historię z tego urządzenia w jednym pliku i przywróć ją na innym urządzeniu po zalogowaniu na to samo konto na tym samym serwerze. Plik jest zawsze zaszyfrowany hasłem, które ustawisz. Nie zawiera haseł konta, tokenów ani kluczy szyfrowania. Przywrócenie nie zmienia nowszych danych i nie przywraca wiadomości usuniętych ręcznie.'**
  String get deviceHistoryTransferBody;

  /// No description provided for @deviceHistoryTransferExport.
  ///
  /// In pl, this message translates to:
  /// **'Zapisz do pliku'**
  String get deviceHistoryTransferExport;

  /// No description provided for @deviceHistoryTransferRestore.
  ///
  /// In pl, this message translates to:
  /// **'Przywróć z pliku'**
  String get deviceHistoryTransferRestore;

  /// No description provided for @deviceHistoryTransferExportTitle.
  ///
  /// In pl, this message translates to:
  /// **'Zapis historii do pliku'**
  String get deviceHistoryTransferExportTitle;

  /// No description provided for @deviceHistoryTransferExportBody.
  ///
  /// In pl, this message translates to:
  /// **'Hasło chroni plik. Bez niego nie da się go odczytać, a aplikacja go nie zapamięta.'**
  String get deviceHistoryTransferExportBody;

  /// No description provided for @deviceHistoryTransferPassword.
  ///
  /// In pl, this message translates to:
  /// **'Hasło do pliku'**
  String get deviceHistoryTransferPassword;

  /// No description provided for @deviceHistoryTransferRepeat.
  ///
  /// In pl, this message translates to:
  /// **'Powtórz hasło'**
  String get deviceHistoryTransferRepeat;

  /// No description provided for @deviceHistoryTransferTooShort.
  ///
  /// In pl, this message translates to:
  /// **'Hasło musi mieć co najmniej 8 znaków.'**
  String get deviceHistoryTransferTooShort;

  /// No description provided for @deviceHistoryTransferMismatch.
  ///
  /// In pl, this message translates to:
  /// **'Hasła się różnią.'**
  String get deviceHistoryTransferMismatch;

  /// No description provided for @deviceHistoryTransferFiles.
  ///
  /// In pl, this message translates to:
  /// **'Dołącz kopie plików (z pokoi szyfrowanych otworzą się tylko z kluczem pokoju)'**
  String get deviceHistoryTransferFiles;

  /// No description provided for @deviceHistoryTransferSave.
  ///
  /// In pl, this message translates to:
  /// **'Zapisz'**
  String get deviceHistoryTransferSave;

  /// No description provided for @deviceHistoryTransferRestoreTitle.
  ///
  /// In pl, this message translates to:
  /// **'Przywracanie historii'**
  String get deviceHistoryTransferRestoreTitle;

  /// No description provided for @deviceHistoryTransferRestoreBody.
  ///
  /// In pl, this message translates to:
  /// **'Plik: {name}. Wpisz hasło ustawione przy zapisie. Aplikacja najpierw sprawdzi cały plik, a dopiero potem dopisze historię.'**
  String deviceHistoryTransferRestoreBody(String name);

  /// No description provided for @deviceHistoryTransferRestoreConfirm.
  ///
  /// In pl, this message translates to:
  /// **'Przywróć'**
  String get deviceHistoryTransferRestoreConfirm;

  /// No description provided for @deviceHistoryTransferExporting.
  ///
  /// In pl, this message translates to:
  /// **'Zapisywanie: wiadomości {count}…'**
  String deviceHistoryTransferExporting(String count);

  /// No description provided for @deviceHistoryTransferChecking.
  ///
  /// In pl, this message translates to:
  /// **'Sprawdzanie pliku: {percent}%.'**
  String deviceHistoryTransferChecking(int percent);

  /// No description provided for @deviceHistoryTransferRestoring.
  ///
  /// In pl, this message translates to:
  /// **'Przywracanie: {percent}%.'**
  String deviceHistoryTransferRestoring(int percent);

  /// No description provided for @deviceHistoryTransferExported.
  ///
  /// In pl, this message translates to:
  /// **'Zapisano plik. Wiadomości w pliku: {count}.'**
  String deviceHistoryTransferExported(String count);

  /// No description provided for @deviceHistoryTransferRestored.
  ///
  /// In pl, this message translates to:
  /// **'Przywrócono. Nowe wiadomości: {messages}, kopie plików: {files}.'**
  String deviceHistoryTransferRestored(String messages, String files);

  /// No description provided for @deviceHistoryTransferExportedLocked.
  ///
  /// In pl, this message translates to:
  /// **'Zapisano plik. Wiadomości w pliku: {count}. Pominięte kopie plików z opuszczonych pokoi szyfrowanych: {locked}. Bez klucza pokoju inne urządzenie by ich nie otworzyło.'**
  String deviceHistoryTransferExportedLocked(String count, String locked);

  /// No description provided for @deviceHistoryTransferRestoredSkipped.
  ///
  /// In pl, this message translates to:
  /// **'Przywrócono. Nowe wiadomości: {messages}, kopie plików: {files}. Pominięte kopie plików, które nie mieszczą się w limitach miejsca: {skipped}.'**
  String deviceHistoryTransferRestoredSkipped(
    String messages,
    String files,
    String skipped,
  );

  /// No description provided for @deviceHistoryTransferRestoredLocked.
  ///
  /// In pl, this message translates to:
  /// **'Pominięte kopie plików z opuszczonych pokoi szyfrowanych: {locked}. Bez klucza pokoju nie dałoby się ich otworzyć.'**
  String deviceHistoryTransferRestoredLocked(String locked);

  /// No description provided for @deviceHistoryTransferLargeTitle.
  ///
  /// In pl, this message translates to:
  /// **'Duże pliki w archiwum'**
  String get deviceHistoryTransferLargeTitle;

  /// No description provided for @deviceHistoryTransferLargeBody.
  ///
  /// In pl, this message translates to:
  /// **'Kopie plików większe niż limit jednego pliku na tym urządzeniu ({limit}): {count}, razem {size}. Przywrócić je mimo limitu? Limit miejsca na wszystkie kopie nadal obowiązuje.'**
  String deviceHistoryTransferLargeBody(
    String limit,
    String count,
    String size,
  );

  /// No description provided for @deviceHistoryTransferLargeRestore.
  ///
  /// In pl, this message translates to:
  /// **'Przywróć mimo limitu'**
  String get deviceHistoryTransferLargeRestore;

  /// No description provided for @deviceHistoryTransferLargeSkip.
  ///
  /// In pl, this message translates to:
  /// **'Pomiń duże pliki'**
  String get deviceHistoryTransferLargeSkip;

  /// No description provided for @deviceHistoryTransferNotArchive.
  ///
  /// In pl, this message translates to:
  /// **'To nie jest plik z historią. Nic nie zmieniono.'**
  String get deviceHistoryTransferNotArchive;

  /// No description provided for @deviceHistoryTransferUnsupported.
  ///
  /// In pl, this message translates to:
  /// **'Plik pochodzi z nowszej wersji aplikacji. Zaktualizuj aplikację. Nic nie zmieniono.'**
  String get deviceHistoryTransferUnsupported;

  /// No description provided for @deviceHistoryTransferWrongPassword.
  ///
  /// In pl, this message translates to:
  /// **'Złe hasło. Nic nie zmieniono.'**
  String get deviceHistoryTransferWrongPassword;

  /// No description provided for @deviceHistoryTransferCorrupted.
  ///
  /// In pl, this message translates to:
  /// **'Plik jest uszkodzony albo niepełny. Nic nie zmieniono.'**
  String get deviceHistoryTransferCorrupted;

  /// No description provided for @deviceHistoryTransferOtherAccount.
  ///
  /// In pl, this message translates to:
  /// **'To historia innego konta albo serwera. Nic nie zmieniono.'**
  String get deviceHistoryTransferOtherAccount;

  /// No description provided for @deviceHistoryTransferExportFailed.
  ///
  /// In pl, this message translates to:
  /// **'Nie udało się zapisać pliku.'**
  String get deviceHistoryTransferExportFailed;

  /// No description provided for @deviceHistoryTransferRestoreFailed.
  ///
  /// In pl, this message translates to:
  /// **'Przywracanie przerwane. Przywróć ten sam plik jeszcze raz: to, co już jest na urządzeniu, zostanie pominięte.'**
  String get deviceHistoryTransferRestoreFailed;

  /// No description provided for @deviceHistoryWeb.
  ///
  /// In pl, this message translates to:
  /// **'Przeglądarka może sama usunąć te dane, np. przy czyszczeniu danych witryn albo braku miejsca. Trwałą kopię lepiej trzymać w aplikacji na komputer albo telefon.'**
  String get deviceHistoryWeb;

  /// No description provided for @deviceHistoryFailed.
  ///
  /// In pl, this message translates to:
  /// **'Nie udało się wykonać zmiany.'**
  String get deviceHistoryFailed;

  /// No description provided for @deviceHistoryLeft.
  ///
  /// In pl, this message translates to:
  /// **'Opuszczone pokoje'**
  String get deviceHistoryLeft;

  /// No description provided for @deviceHistoryLeftBody.
  ///
  /// In pl, this message translates to:
  /// **'Historia pokoju zostaje na tym urządzeniu także po wyjściu z niego, dopóki jej nie usuniesz. Nie jest już uzgadniana z serwerem, a po powrocie do pokoju łączy się z jego historią.'**
  String get deviceHistoryLeftBody;

  /// No description provided for @deviceHistoryLeftRoom.
  ///
  /// In pl, this message translates to:
  /// **'Opuszczono {date}. Wiadomości: {count}.'**
  String deviceHistoryLeftRoom(String date, String count);

  /// No description provided for @deviceHistoryLeftRoomFromFile.
  ///
  /// In pl, this message translates to:
  /// **'Przywrócono z pliku, stan z {date}. Nie należysz teraz do tego pokoju. Wiadomości: {count}.'**
  String deviceHistoryLeftRoomFromFile(String date, String count);

  /// No description provided for @leftRoomSuffix.
  ///
  /// In pl, this message translates to:
  /// **'{name} (opuszczony)'**
  String leftRoomSuffix(String name);

  /// No description provided for @leftRoomBanner.
  ///
  /// In pl, this message translates to:
  /// **'Kopia historii na tym urządzeniu. Pokój opuszczono {date}.'**
  String leftRoomBanner(String date);

  /// No description provided for @leftRoomBannerFromFile.
  ///
  /// In pl, this message translates to:
  /// **'Kopia historii przywrócona z pliku, stan z {date}. Nie należysz teraz do tego pokoju.'**
  String leftRoomBannerFromFile(String date);

  /// No description provided for @leftRoomOpen.
  ///
  /// In pl, this message translates to:
  /// **'Otwórz'**
  String get leftRoomOpen;

  /// No description provided for @leftRoomDelete.
  ///
  /// In pl, this message translates to:
  /// **'Usuń historię'**
  String get leftRoomDelete;

  /// No description provided for @leftRoomDeleteTitle.
  ///
  /// In pl, this message translates to:
  /// **'Usunąć historię pokoju?'**
  String get leftRoomDeleteTitle;

  /// No description provided for @leftRoomDeleteBody.
  ///
  /// In pl, this message translates to:
  /// **'Wiadomości, wątki i kopie plików pokoju „{name}” znikną z tego urządzenia na zawsze. Nie da się ich odzyskać.'**
  String leftRoomDeleteBody(String name);

  /// No description provided for @leftRoomDeleteConfirm.
  ///
  /// In pl, this message translates to:
  /// **'Usuń'**
  String get leftRoomDeleteConfirm;

  /// No description provided for @leftRoomForget.
  ///
  /// In pl, this message translates to:
  /// **'Usuń też historię z tego urządzenia'**
  String get leftRoomForget;

  /// No description provided for @leftRoomKept.
  ///
  /// In pl, this message translates to:
  /// **'Historia tego pokoju zostanie na tym urządzeniu, w „Historia na tym urządzeniu”.'**
  String get leftRoomKept;

  /// No description provided for @themeCustomNew.
  ///
  /// In pl, this message translates to:
  /// **'Nowy motyw'**
  String get themeCustomNew;

  /// No description provided for @themeCustomImport.
  ///
  /// In pl, this message translates to:
  /// **'Importuj motyw…'**
  String get themeCustomImport;

  /// No description provided for @themeCustomEdit.
  ///
  /// In pl, this message translates to:
  /// **'Edytuj motyw'**
  String get themeCustomEdit;

  /// No description provided for @themeCustomCopyName.
  ///
  /// In pl, this message translates to:
  /// **'{name} (kopia)'**
  String themeCustomCopyName(String name);

  /// No description provided for @themeEditorTitle.
  ///
  /// In pl, this message translates to:
  /// **'Edytor motywu'**
  String get themeEditorTitle;

  /// No description provided for @themeEditorBack.
  ///
  /// In pl, this message translates to:
  /// **'Wróć do ustawień'**
  String get themeEditorBack;

  /// No description provided for @themeEditorName.
  ///
  /// In pl, this message translates to:
  /// **'Nazwa motywu'**
  String get themeEditorName;

  /// No description provided for @themeEditorNameInvalid.
  ///
  /// In pl, this message translates to:
  /// **'Nazwa musi mieć od 1 do {max} znaków.'**
  String themeEditorNameInvalid(int max);

  /// No description provided for @themeEditorBase.
  ///
  /// In pl, this message translates to:
  /// **'Na podstawie motywu: {name}. Kolory bez zmian biorą wartość z niego.'**
  String themeEditorBase(String name);

  /// No description provided for @themeEditorUndo.
  ///
  /// In pl, this message translates to:
  /// **'Cofnij'**
  String get themeEditorUndo;

  /// No description provided for @themeEditorRedo.
  ///
  /// In pl, this message translates to:
  /// **'Ponów'**
  String get themeEditorRedo;

  /// No description provided for @themeEditorReset.
  ///
  /// In pl, this message translates to:
  /// **'Przywróć wartość {token}'**
  String themeEditorReset(String token);

  /// No description provided for @themeEditorExport.
  ///
  /// In pl, this message translates to:
  /// **'Eksportuj…'**
  String get themeEditorExport;

  /// No description provided for @themeEditorExported.
  ///
  /// In pl, this message translates to:
  /// **'Zapisano plik motywu.'**
  String get themeEditorExported;

  /// No description provided for @themeEditorExportFailed.
  ///
  /// In pl, this message translates to:
  /// **'Nie udało się zapisać pliku.'**
  String get themeEditorExportFailed;

  /// No description provided for @themeEditorDelete.
  ///
  /// In pl, this message translates to:
  /// **'Usuń motyw'**
  String get themeEditorDelete;

  /// No description provided for @themeEditorDeleteTitle.
  ///
  /// In pl, this message translates to:
  /// **'Usunąć motyw „{name}”?'**
  String themeEditorDeleteTitle(String name);

  /// No description provided for @themeEditorDeleteBody.
  ///
  /// In pl, this message translates to:
  /// **'Motyw zniknie z tego urządzenia dla wszystkich kont. Wyeksportowany wcześniej plik zostaje.'**
  String get themeEditorDeleteBody;

  /// No description provided for @themeEditorDeleteConfirm.
  ///
  /// In pl, this message translates to:
  /// **'Usuń'**
  String get themeEditorDeleteConfirm;

  /// No description provided for @themeEditorPreview.
  ///
  /// In pl, this message translates to:
  /// **'Podgląd'**
  String get themeEditorPreview;

  /// No description provided for @themeEditorContrastTitle.
  ///
  /// In pl, this message translates to:
  /// **'Za mały kontrast po zmianach'**
  String get themeEditorContrastTitle;

  /// No description provided for @themeEditorContrastPair.
  ///
  /// In pl, this message translates to:
  /// **'{pair}: {ratio}:1, wymagane {required}:1'**
  String themeEditorContrastPair(String pair, String ratio, String required);

  /// No description provided for @themeEditorColor.
  ///
  /// In pl, this message translates to:
  /// **'{token}: {value}'**
  String themeEditorColor(String token, String value);

  /// No description provided for @themeEditorChanged.
  ///
  /// In pl, this message translates to:
  /// **'zmieniony'**
  String get themeEditorChanged;

  /// No description provided for @themeEditorPickTitle.
  ///
  /// In pl, this message translates to:
  /// **'Kolor: {token}'**
  String themeEditorPickTitle(String token);

  /// No description provided for @themeEditorHue.
  ///
  /// In pl, this message translates to:
  /// **'Odcień'**
  String get themeEditorHue;

  /// No description provided for @themeEditorSaturation.
  ///
  /// In pl, this message translates to:
  /// **'Nasycenie'**
  String get themeEditorSaturation;

  /// No description provided for @themeEditorBrightness.
  ///
  /// In pl, this message translates to:
  /// **'Jasność'**
  String get themeEditorBrightness;

  /// No description provided for @themeEditorOpacity.
  ///
  /// In pl, this message translates to:
  /// **'Krycie'**
  String get themeEditorOpacity;

  /// No description provided for @themeEditorHex.
  ///
  /// In pl, this message translates to:
  /// **'Kod koloru'**
  String get themeEditorHex;

  /// No description provided for @themeEditorHexHint.
  ///
  /// In pl, this message translates to:
  /// **'#RRGGBB albo #RRGGBBAA'**
  String get themeEditorHexHint;

  /// No description provided for @themeEditorHexInvalid.
  ///
  /// In pl, this message translates to:
  /// **'Wpisz kolor jako #RRGGBB albo #RRGGBBAA.'**
  String get themeEditorHexInvalid;

  /// No description provided for @themeEditorApply.
  ///
  /// In pl, this message translates to:
  /// **'Zastosuj'**
  String get themeEditorApply;

  /// No description provided for @themeGroupSurface.
  ///
  /// In pl, this message translates to:
  /// **'Tła'**
  String get themeGroupSurface;

  /// No description provided for @themeGroupStroke.
  ///
  /// In pl, this message translates to:
  /// **'Ramki'**
  String get themeGroupStroke;

  /// No description provided for @themeGroupFont.
  ///
  /// In pl, this message translates to:
  /// **'Tekst'**
  String get themeGroupFont;

  /// No description provided for @themeGroupStatus.
  ///
  /// In pl, this message translates to:
  /// **'Komunikaty i statusy'**
  String get themeGroupStatus;

  /// No description provided for @themeGroupBadge.
  ///
  /// In pl, this message translates to:
  /// **'Plakietki'**
  String get themeGroupBadge;

  /// No description provided for @themeGroupPresence.
  ///
  /// In pl, this message translates to:
  /// **'Obecność'**
  String get themeGroupPresence;

  /// No description provided for @themeGroupShadow.
  ///
  /// In pl, this message translates to:
  /// **'Cienie i fokus'**
  String get themeGroupShadow;

  /// No description provided for @themeGroupButton.
  ///
  /// In pl, this message translates to:
  /// **'Przyciski'**
  String get themeGroupButton;

  /// No description provided for @themeGroupNav.
  ///
  /// In pl, this message translates to:
  /// **'Nawigacja'**
  String get themeGroupNav;

  /// No description provided for @themeGroupCode.
  ///
  /// In pl, this message translates to:
  /// **'Blok kodu'**
  String get themeGroupCode;

  /// No description provided for @themeImportFailedTitle.
  ///
  /// In pl, this message translates to:
  /// **'Nie udało się zaimportować motywu'**
  String get themeImportFailedTitle;

  /// No description provided for @themeImportTooLarge.
  ///
  /// In pl, this message translates to:
  /// **'Plik jest za duży: motyw ma najwyżej {max} KB.'**
  String themeImportTooLarge(int max);

  /// No description provided for @themeImportNotJson.
  ///
  /// In pl, this message translates to:
  /// **'To nie jest plik JSON.'**
  String get themeImportNotJson;

  /// No description provided for @themeImportNotTheme.
  ///
  /// In pl, this message translates to:
  /// **'To nie jest plik motywu flutchat.'**
  String get themeImportNotTheme;

  /// No description provided for @themeImportNewer.
  ///
  /// In pl, this message translates to:
  /// **'Plik pochodzi z nowszej wersji aplikacji. Zaktualizuj aplikację, żeby go otworzyć.'**
  String get themeImportNewer;

  /// No description provided for @themeImportBadName.
  ///
  /// In pl, this message translates to:
  /// **'Motyw nie ma poprawnej nazwy (od 1 do {max} znaków).'**
  String themeImportBadName(int max);

  /// No description provided for @themeImportBadBase.
  ///
  /// In pl, this message translates to:
  /// **'Nieznany motyw bazowy „{base}”.'**
  String themeImportBadBase(String base);

  /// No description provided for @themeImportUnknownToken.
  ///
  /// In pl, this message translates to:
  /// **'Nieznany kolor „{token}”. Plik jest uszkodzony albo pochodzi z innej aplikacji.'**
  String themeImportUnknownToken(String token);

  /// No description provided for @themeImportBadColor.
  ///
  /// In pl, this message translates to:
  /// **'Zły zapis koloru „{token}”: użyj #RRGGBB albo #RRGGBBAA.'**
  String themeImportBadColor(String token);

  /// No description provided for @themeImportReadFailed.
  ///
  /// In pl, this message translates to:
  /// **'Nie udało się odczytać pliku.'**
  String get themeImportReadFailed;

  /// No description provided for @themeImported.
  ///
  /// In pl, this message translates to:
  /// **'Zaimportowano motyw „{name}”.'**
  String themeImported(String name);

  /// No description provided for @themePreviewRoom.
  ///
  /// In pl, this message translates to:
  /// **'projekt'**
  String get themePreviewRoom;

  /// No description provided for @themePreviewFirst.
  ///
  /// In pl, this message translates to:
  /// **'Cześć! Sprawdzasz nowy motyw?'**
  String get themePreviewFirst;

  /// No description provided for @themePreviewSecond.
  ///
  /// In pl, this message translates to:
  /// **'Tak, kod i odnośniki też mają swoje kolory:'**
  String get themePreviewSecond;

  /// No description provided for @themePreviewLink.
  ///
  /// In pl, this message translates to:
  /// **'dokumentacja'**
  String get themePreviewLink;

  /// No description provided for @themePreviewSend.
  ///
  /// In pl, this message translates to:
  /// **'Wyślij'**
  String get themePreviewSend;

  /// No description provided for @themePreviewMention.
  ///
  /// In pl, this message translates to:
  /// **'wzmianka'**
  String get themePreviewMention;

  /// No description provided for @appLockTitle.
  ///
  /// In pl, this message translates to:
  /// **'Aplikacja zablokowana'**
  String get appLockTitle;

  /// No description provided for @appLockEnterPin.
  ///
  /// In pl, this message translates to:
  /// **'Wpisz kod PIN, żeby odblokować.'**
  String get appLockEnterPin;

  /// No description provided for @appLockPin.
  ///
  /// In pl, this message translates to:
  /// **'Kod PIN'**
  String get appLockPin;

  /// No description provided for @appLockUnlock.
  ///
  /// In pl, this message translates to:
  /// **'Odblokuj'**
  String get appLockUnlock;

  /// No description provided for @appLockPinLength.
  ///
  /// In pl, this message translates to:
  /// **'Kod PIN ma {length} cyfr.'**
  String appLockPinLength(int length);

  /// No description provided for @appLockPinMismatch.
  ///
  /// In pl, this message translates to:
  /// **'Kody się różnią.'**
  String get appLockPinMismatch;

  /// No description provided for @appLockCurrentPin.
  ///
  /// In pl, this message translates to:
  /// **'Obecny kod PIN'**
  String get appLockCurrentPin;

  /// No description provided for @appLockNewPin.
  ///
  /// In pl, this message translates to:
  /// **'Nowy kod PIN ({length} cyfr)'**
  String appLockNewPin(int length);

  /// No description provided for @appLockRepeatPin.
  ///
  /// In pl, this message translates to:
  /// **'Powtórz kod PIN'**
  String get appLockRepeatPin;

  /// No description provided for @appLockPinHint.
  ///
  /// In pl, this message translates to:
  /// **'Kod ma {length} cyfr. Zapamiętaj go: nie da się go odzyskać, a bez niego trzeba będzie wylogować wszystkie konta.'**
  String appLockPinHint(int length);

  /// No description provided for @appLockSetPin.
  ///
  /// In pl, this message translates to:
  /// **'Ustaw kod'**
  String get appLockSetPin;

  /// No description provided for @appLockSaveFailed.
  ///
  /// In pl, this message translates to:
  /// **'Nie udało się zapisać kodu w magazynie haseł.'**
  String get appLockSaveFailed;

  /// No description provided for @appLockBadPin.
  ///
  /// In pl, this message translates to:
  /// **'Zły kod PIN.'**
  String get appLockBadPin;

  /// No description provided for @appLockWrongPin.
  ///
  /// In pl, this message translates to:
  /// **'{left, plural, one{Zły kod PIN. Jeszcze jedna próba bez przerwy.} few{Zły kod PIN. Jeszcze {left} próby bez przerwy.} other{Zły kod PIN. Jeszcze {left} prób bez przerwy.}}'**
  String appLockWrongPin(int left);

  /// No description provided for @appLockWaitSeconds.
  ///
  /// In pl, this message translates to:
  /// **'{seconds, plural, one{Za dużo błędnych prób. Kolejna za sekundę.} few{Za dużo błędnych prób. Kolejna za {seconds} sekundy.} other{Za dużo błędnych prób. Kolejna za {seconds} sekund.}}'**
  String appLockWaitSeconds(int seconds);

  /// No description provided for @appLockWaitMinutes.
  ///
  /// In pl, this message translates to:
  /// **'{minutes, plural, one{Za dużo błędnych prób. Kolejna za minutę.} few{Za dużo błędnych prób. Kolejna za {minutes} minuty.} other{Za dużo błędnych prób. Kolejna za {minutes} minut.}}'**
  String appLockWaitMinutes(int minutes);

  /// No description provided for @appLockCorrupted.
  ///
  /// In pl, this message translates to:
  /// **'Zapis blokady na tym urządzeniu jest uszkodzony, więc kodu nie da się sprawdzić.'**
  String get appLockCorrupted;

  /// No description provided for @appLockUnreadable.
  ///
  /// In pl, this message translates to:
  /// **'Nie udało się odczytać kodu z systemowego magazynu haseł. Treść zostaje zakryta. Odblokuj magazyn haseł (pęk kluczy) i spróbuj ponownie.'**
  String get appLockUnreadable;

  /// No description provided for @appLockStillUnreadable.
  ///
  /// In pl, this message translates to:
  /// **'Dalej nie da się odczytać magazynu haseł.'**
  String get appLockStillUnreadable;

  /// No description provided for @appLockCounterUnsaved.
  ///
  /// In pl, this message translates to:
  /// **'Nie udało się zapisać licznika złych prób, więc kolejna próba dopiero po przerwie.'**
  String get appLockCounterUnsaved;

  /// No description provided for @appLockForgot.
  ///
  /// In pl, this message translates to:
  /// **'Nie pamiętam kodu PIN'**
  String get appLockForgot;

  /// No description provided for @appLockForgotTitle.
  ///
  /// In pl, this message translates to:
  /// **'Nie pamiętasz kodu PIN?'**
  String get appLockForgotTitle;

  /// No description provided for @appLockForgotBody.
  ///
  /// In pl, this message translates to:
  /// **'{count, plural, =0{Kodu nie da się odzyskać. Możesz usunąć kod i dane aplikacji z tego urządzenia.} one{Kodu nie da się odzyskać. Możesz wylogować konto z tego urządzenia, a po ponownym zalogowaniu ustawić nowy kod.} few{Kodu nie da się odzyskać. Możesz wylogować wszystkie {count} konta z tego urządzenia, a po ponownym zalogowaniu ustawić nowy kod.} other{Kodu nie da się odzyskać. Możesz wylogować wszystkie {count} kont z tego urządzenia, a po ponownym zalogowaniu ustawić nowy kod.}}'**
  String appLockForgotBody(int count);

  /// No description provided for @appLockForgotHistory.
  ///
  /// In pl, this message translates to:
  /// **'Z urządzenia zniknie lokalna historia wiadomości, także wiadomości, których serwer już nie ma (zachowane archiwum), oraz kopie plików. Tego nie da się cofnąć.'**
  String get appLockForgotHistory;

  /// No description provided for @appLockForgotE2ee.
  ///
  /// In pl, this message translates to:
  /// **'Hasło szyfrowania end-to-end jednego z kont nie zostało zapisane. Bez niego po ponownym zalogowaniu nie odczytasz zaszyfrowanych wiadomości.'**
  String get appLockForgotE2ee;

  /// No description provided for @appLockForgotServer.
  ///
  /// In pl, this message translates to:
  /// **'Wiadomości na serwerze zostają.'**
  String get appLockForgotServer;

  /// No description provided for @appLockForgotConfirm.
  ///
  /// In pl, this message translates to:
  /// **'{count, plural, =0{Usuń kod} one{Wyloguj konto} other{Wyloguj wszystkie konta}}'**
  String appLockForgotConfirm(int count);

  /// No description provided for @appLockLoggingOut.
  ///
  /// In pl, this message translates to:
  /// **'Wylogowywanie…'**
  String get appLockLoggingOut;

  /// No description provided for @appLockForgotFailedTitle.
  ///
  /// In pl, this message translates to:
  /// **'Nie udało się usunąć sesji'**
  String get appLockForgotFailedTitle;

  /// No description provided for @appLockForgotFailed.
  ///
  /// In pl, this message translates to:
  /// **'Konta są wylogowane, ale zapisanej sesji nie udało się usunąć z systemowego magazynu haseł. Kod PIN zostaje, żeby po ponownym uruchomieniu konto nie wróciło bez kodu. Odblokuj magazyn haseł (pęk kluczy) i spróbuj ponownie.'**
  String get appLockForgotFailed;

  /// No description provided for @appLockRequiredTitle.
  ///
  /// In pl, this message translates to:
  /// **'Serwer wymaga blokady aplikacji'**
  String get appLockRequiredTitle;

  /// No description provided for @appLockRequiredBody.
  ///
  /// In pl, this message translates to:
  /// **'Administrator serwera wymaga, żeby aplikacja była chroniona kodem PIN. Ustaw kod, żeby kontynuować.'**
  String get appLockRequiredBody;

  /// No description provided for @appLockSection.
  ///
  /// In pl, this message translates to:
  /// **'Blokada aplikacji'**
  String get appLockSection;

  /// No description provided for @appLockToggle.
  ///
  /// In pl, this message translates to:
  /// **'Blokada kodem PIN'**
  String get appLockToggle;

  /// No description provided for @appLockProtects.
  ///
  /// In pl, this message translates to:
  /// **'Kod PIN chroni przed osobą, która weźmie to urządzenie, gdy jest odblokowane: zakrywa aplikację po starcie i po wybranym czasie, ukrywa treść powiadomień i podgląd w przełączniku aplikacji. Sam kod nie szyfruje danych: kto ma dostęp do plików albo kopii zapasowej, odczyta bez niego pobrane pliki, a historię wiadomości wtedy, gdy baza nie jest zaszyfrowana (niżej).'**
  String get appLockProtects;

  /// No description provided for @appLockUnavailable.
  ///
  /// In pl, this message translates to:
  /// **'Blokada wymaga systemowego magazynu haseł (w przeglądarce: połączenia https), który jest tu niedostępny.'**
  String get appLockUnavailable;

  /// No description provided for @appLockForcedNote.
  ///
  /// In pl, this message translates to:
  /// **'Wymagana przez serwer, nie można jej wyłączyć.'**
  String get appLockForcedNote;

  /// No description provided for @appLockEnableTitle.
  ///
  /// In pl, this message translates to:
  /// **'Ustaw kod PIN'**
  String get appLockEnableTitle;

  /// No description provided for @appLockChangePin.
  ///
  /// In pl, this message translates to:
  /// **'Zmień kod PIN'**
  String get appLockChangePin;

  /// No description provided for @appLockLockNow.
  ///
  /// In pl, this message translates to:
  /// **'Zablokuj teraz'**
  String get appLockLockNow;

  /// No description provided for @appLockShortcutHint.
  ///
  /// In pl, this message translates to:
  /// **'Skrót blokady: {shortcut}'**
  String appLockShortcutHint(String shortcut);

  /// No description provided for @appLockDisableTitle.
  ///
  /// In pl, this message translates to:
  /// **'Wyłączyć blokadę?'**
  String get appLockDisableTitle;

  /// No description provided for @appLockDisable.
  ///
  /// In pl, this message translates to:
  /// **'Wyłącz'**
  String get appLockDisable;

  /// No description provided for @appLockTimeout.
  ///
  /// In pl, this message translates to:
  /// **'Blokuj'**
  String get appLockTimeout;

  /// No description provided for @appLockTimeoutNow.
  ///
  /// In pl, this message translates to:
  /// **'Od razu po wyjściu z aplikacji'**
  String get appLockTimeoutNow;

  /// No description provided for @appLockTimeoutMinutes.
  ///
  /// In pl, this message translates to:
  /// **'{minutes, plural, one{Po minucie w tle lub bez użycia} other{Po {minutes} minutach w tle lub bez użycia}}'**
  String appLockTimeoutMinutes(int minutes);

  /// No description provided for @appLockTimeoutHours.
  ///
  /// In pl, this message translates to:
  /// **'{hours, plural, one{Po godzinie w tle lub bez użycia} other{Po {hours} godzinach w tle lub bez użycia}}'**
  String appLockTimeoutHours(int hours);

  /// No description provided for @appLockTimeoutSeconds.
  ///
  /// In pl, this message translates to:
  /// **'Po {seconds} s w tle lub bez użycia'**
  String appLockTimeoutSeconds(int seconds);

  /// No description provided for @appLockTimeoutByServer.
  ///
  /// In pl, this message translates to:
  /// **'{label} (wymóg serwera)'**
  String appLockTimeoutByServer(String label);

  /// No description provided for @appLockBiometricToggle.
  ///
  /// In pl, this message translates to:
  /// **'Odblokowanie odciskiem palca lub twarzą'**
  String get appLockBiometricToggle;

  /// No description provided for @appLockBiometricHint.
  ///
  /// In pl, this message translates to:
  /// **'Kod PIN zawsze zostaje drugą drogą. Aplikację odblokuje każdy odcisk palca i każda twarz zapisane w systemie, także dodane później.'**
  String get appLockBiometricHint;

  /// No description provided for @appLockBiometricUnavailable.
  ///
  /// In pl, this message translates to:
  /// **'Odblokowanie odciskiem palca lub twarzą wymaga czytnika i odcisku albo twarzy zapisanych w ustawieniach systemu.'**
  String get appLockBiometricUnavailable;

  /// No description provided for @appLockBiometricEnableTitle.
  ///
  /// In pl, this message translates to:
  /// **'Odblokowanie odciskiem palca lub twarzą'**
  String get appLockBiometricEnableTitle;

  /// No description provided for @appLockBiometricEnableBody.
  ///
  /// In pl, this message translates to:
  /// **'Wpisz kod PIN, a potem potwierdź odciskiem palca lub twarzą.'**
  String get appLockBiometricEnableBody;

  /// No description provided for @appLockBiometricEnable.
  ///
  /// In pl, this message translates to:
  /// **'Włącz'**
  String get appLockBiometricEnable;

  /// No description provided for @appLockBiometricReason.
  ///
  /// In pl, this message translates to:
  /// **'Odblokuj aplikację'**
  String get appLockBiometricReason;

  /// No description provided for @appLockBiometricUnlock.
  ///
  /// In pl, this message translates to:
  /// **'Odblokuj odciskiem palca lub twarzą'**
  String get appLockBiometricUnlock;

  /// No description provided for @appLockBiometricLockedOut.
  ///
  /// In pl, this message translates to:
  /// **'Za dużo prób odciskiem palca lub twarzą. Wpisz kod PIN.'**
  String get appLockBiometricLockedOut;

  /// No description provided for @appLockBiometricFailed.
  ///
  /// In pl, this message translates to:
  /// **'Nie udało się sprawdzić odcisku palca ani twarzy. Wpisz kod PIN.'**
  String get appLockBiometricFailed;

  /// No description provided for @appLockBiometricNotConfirmed.
  ///
  /// In pl, this message translates to:
  /// **'Odblokowania odciskiem palca lub twarzą nie włączono, bo nie zostało potwierdzone.'**
  String get appLockBiometricNotConfirmed;

  /// No description provided for @aboutTitle.
  ///
  /// In pl, this message translates to:
  /// **'O programie'**
  String get aboutTitle;

  /// No description provided for @aboutVersion.
  ///
  /// In pl, this message translates to:
  /// **'Wersja'**
  String get aboutVersion;

  /// No description provided for @aboutServer.
  ///
  /// In pl, this message translates to:
  /// **'Serwer'**
  String get aboutServer;

  /// No description provided for @aboutServerNone.
  ///
  /// In pl, this message translates to:
  /// **'Brak'**
  String get aboutServerNone;

  /// No description provided for @aboutServerVersion.
  ///
  /// In pl, this message translates to:
  /// **'{url}, Rocket.Chat {version}'**
  String aboutServerVersion(String url, String version);

  /// No description provided for @aboutUnofficial.
  ///
  /// In pl, this message translates to:
  /// **'Nieoficjalny klient Rocket.Chat. Projekt nie jest związany z Rocket.Chat Technologies Corp.; nazwa Rocket.Chat służy tylko do wskazania serwera, z którym program współpracuje.'**
  String get aboutUnofficial;

  /// No description provided for @aboutPackages.
  ///
  /// In pl, this message translates to:
  /// **'Licencje pakietów'**
  String get aboutPackages;

  /// No description provided for @aboutResources.
  ///
  /// In pl, this message translates to:
  /// **'Zasoby dołączone do programu'**
  String get aboutResources;

  /// No description provided for @aboutResourcesHint.
  ///
  /// In pl, this message translates to:
  /// **'Fonty, ikony, dane i kod z licencjami, których nie ma na liście pakietów.'**
  String get aboutResourcesHint;

  /// No description provided for @aboutTrademarks.
  ///
  /// In pl, this message translates to:
  /// **'DWG jest znakiem towarowym Autodesk, Inc. Program czyta pliki .dwg niezależną biblioteką cad_drawing_reader i nie jest związany z Autodesk.'**
  String get aboutTrademarks;

  /// No description provided for @aboutShowLicense.
  ///
  /// In pl, this message translates to:
  /// **'Licencja'**
  String get aboutShowLicense;

  /// No description provided for @aboutShowLicenseOf.
  ///
  /// In pl, this message translates to:
  /// **'Licencja: {name}'**
  String aboutShowLicenseOf(String name);

  /// No description provided for @shareTitle.
  ///
  /// In pl, this message translates to:
  /// **'Udostępnij'**
  String get shareTitle;

  /// No description provided for @shareAccount.
  ///
  /// In pl, this message translates to:
  /// **'Konto'**
  String get shareAccount;

  /// No description provided for @shareMessage.
  ///
  /// In pl, this message translates to:
  /// **'Wiadomość'**
  String get shareMessage;

  /// No description provided for @shareMessageHint.
  ///
  /// In pl, this message translates to:
  /// **'Treść wiadomości'**
  String get shareMessageHint;

  /// No description provided for @shareMessageOptionalHint.
  ///
  /// In pl, this message translates to:
  /// **'Wiadomość przed plikami (opcjonalnie)'**
  String get shareMessageOptionalHint;

  /// No description provided for @shareNext.
  ///
  /// In pl, this message translates to:
  /// **'Dalej'**
  String get shareNext;

  /// No description provided for @shareSent.
  ///
  /// In pl, this message translates to:
  /// **'Udostępniono.'**
  String get shareSent;

  /// No description provided for @shareFailed.
  ///
  /// In pl, this message translates to:
  /// **'Nie udało się udostępnić do: {names}.'**
  String shareFailed(String names);

  /// No description provided for @shareFiles.
  ///
  /// In pl, this message translates to:
  /// **'{count, plural, =0{Brak plików} one{1 plik} few{{count} pliki} many{{count} plików} other{{count} pliku}}'**
  String shareFiles(int count);

  /// No description provided for @shareUnnamedFile.
  ///
  /// In pl, this message translates to:
  /// **'plik bez nazwy'**
  String get shareUnnamedFile;

  /// No description provided for @shareSkippedForbidden.
  ///
  /// In pl, this message translates to:
  /// **'{name}: pominięty, bo aplikacja, która go podała, nie udostępniła go bezpiecznie.'**
  String shareSkippedForbidden(String name);

  /// No description provided for @shareSkippedTooLarge.
  ///
  /// In pl, this message translates to:
  /// **'{name}: za duży, żeby go przygotować do wysłania ({size}).'**
  String shareSkippedTooLarge(String name, String size);

  /// No description provided for @shareSkippedUnreadable.
  ///
  /// In pl, this message translates to:
  /// **'{name}: nie udało się odczytać pliku.'**
  String shareSkippedUnreadable(String name);

  /// No description provided for @shareSkippedTooMany.
  ///
  /// In pl, this message translates to:
  /// **'{count, plural, one{Pominięto 1 plik ponad limit 100 plików naraz.} few{Pominięto {count} pliki ponad limit 100 plików naraz.} many{Pominięto {count} plików ponad limit 100 plików naraz.} other{Pominięto {count} pliku ponad limit 100 plików naraz.}}'**
  String shareSkippedTooMany(int count);

  /// No description provided for @shareFilesMissing.
  ///
  /// In pl, this message translates to:
  /// **'Udostępnionych plików nie ma już na urządzeniu. Udostępnij je jeszcze raz.'**
  String get shareFilesMissing;

  /// No description provided for @shareNeedsAccount.
  ///
  /// In pl, this message translates to:
  /// **'Zaloguj się, żeby wysłać to, co udostępniono z innej aplikacji.'**
  String get shareNeedsAccount;

  /// No description provided for @dbEncSection.
  ///
  /// In pl, this message translates to:
  /// **'Szyfrowanie bazy na urządzeniu'**
  String get dbEncSection;

  /// No description provided for @dbEncToggle.
  ///
  /// In pl, this message translates to:
  /// **'Szyfruj bazę wiadomości'**
  String get dbEncToggle;

  /// No description provided for @dbEncCovers.
  ///
  /// In pl, this message translates to:
  /// **'Obejmuje wiadomości, szkice, kolejkę wysyłki i indeks szukania wszystkich kont na tym urządzeniu (klucz leży w systemowym magazynie haseł); pobrane pliki, ich kopie i pamięć podręczna obrazów nie są szyfrowane.'**
  String get dbEncCovers;

  /// No description provided for @dbEncNoSecretStore.
  ///
  /// In pl, this message translates to:
  /// **'Niedostępne: klucz musiałby leżeć w systemowym magazynie haseł (np. GNOME Keyring albo KWallet), a tu go nie ma.'**
  String get dbEncNoSecretStore;

  /// No description provided for @dbEncNoCipher.
  ///
  /// In pl, this message translates to:
  /// **'Niedostępne: nie udało się wczytać biblioteki szyfrującej bazę.'**
  String get dbEncNoCipher;

  /// No description provided for @dbEncEncrypting.
  ///
  /// In pl, this message translates to:
  /// **'Szyfrowanie bazy konta {account}: {percent}%'**
  String dbEncEncrypting(String account, int percent);

  /// No description provided for @dbEncDecrypting.
  ///
  /// In pl, this message translates to:
  /// **'Odszyfrowywanie bazy konta {account}: {percent}%'**
  String dbEncDecrypting(String account, int percent);

  /// No description provided for @dbEncWorking.
  ///
  /// In pl, this message translates to:
  /// **'W tym czasie to konto czeka z odczytem i zapisem, nic nie ginie; przerwana zmiana dokończy się po ponownym uruchomieniu.'**
  String get dbEncWorking;

  /// No description provided for @dbEncNotEncrypted.
  ///
  /// In pl, this message translates to:
  /// **'Baza konta {account} nie jest zaszyfrowana: {reason}.'**
  String dbEncNotEncrypted(String account, String reason);

  /// No description provided for @dbEncNotDecrypted.
  ///
  /// In pl, this message translates to:
  /// **'Baza konta {account} jest nadal zaszyfrowana: {reason}.'**
  String dbEncNotDecrypted(String account, String reason);

  /// No description provided for @dbEncReasonNoSpace.
  ///
  /// In pl, this message translates to:
  /// **'za mało miejsca na dysku na kopię bazy'**
  String get dbEncReasonNoSpace;

  /// No description provided for @dbEncReasonKeyStore.
  ///
  /// In pl, this message translates to:
  /// **'systemowy magazyn haseł nie zapisał klucza'**
  String get dbEncReasonKeyStore;

  /// No description provided for @dbEncReasonVerification.
  ///
  /// In pl, this message translates to:
  /// **'kopia bazy nie przeszła sprawdzenia, więc została stara baza'**
  String get dbEncReasonVerification;

  /// No description provided for @dbEncReasonBusy.
  ///
  /// In pl, this message translates to:
  /// **'baza jest zajęta, może przez drugą kopię aplikacji'**
  String get dbEncReasonBusy;

  /// No description provided for @dbEncReasonOther.
  ///
  /// In pl, this message translates to:
  /// **'nieoczekiwany błąd zapisu'**
  String get dbEncReasonOther;

  /// No description provided for @dbEncRetry.
  ///
  /// In pl, this message translates to:
  /// **'Spróbuj ponownie'**
  String get dbEncRetry;

  /// No description provided for @dbEncDisableTitle.
  ///
  /// In pl, this message translates to:
  /// **'Wyłączyć szyfrowanie bazy?'**
  String get dbEncDisableTitle;

  /// No description provided for @dbEncDisableBody.
  ///
  /// In pl, this message translates to:
  /// **'Bazy wszystkich kont zostaną zapisane na tym urządzeniu bez szyfrowania, a ich klucze usunięte z magazynu haseł.'**
  String get dbEncDisableBody;

  /// No description provided for @dbEncDisable.
  ///
  /// In pl, this message translates to:
  /// **'Wyłącz'**
  String get dbEncDisable;

  /// No description provided for @dbEncProblems.
  ///
  /// In pl, this message translates to:
  /// **'{count, plural, one{Bazy jednego konta nie da się teraz otworzyć.} few{Baz {count} kont nie da się teraz otworzyć.} many{Baz {count} kont nie da się teraz otworzyć.} other{Baz {count} konta nie da się teraz otworzyć.}}'**
  String dbEncProblems(int count);

  /// No description provided for @dbEncShowProblems.
  ///
  /// In pl, this message translates to:
  /// **'Pokaż'**
  String get dbEncShowProblems;

  /// No description provided for @dbKeyUnavailableTitle.
  ///
  /// In pl, this message translates to:
  /// **'Baza konta jest teraz niedostępna'**
  String get dbKeyUnavailableTitle;

  /// No description provided for @dbKeyUnavailableBody.
  ///
  /// In pl, this message translates to:
  /// **'Lokalna historia konta {account} jest zaszyfrowana, a systemowy magazyn haseł, w którym leży klucz, jest teraz niedostępny (np. zablokowany pęk kluczy). Nic nie zostało usunięte. Odblokuj magazyn haseł i spróbuj ponownie.'**
  String dbKeyUnavailableBody(String account);

  /// No description provided for @dbKeyLostTitle.
  ///
  /// In pl, this message translates to:
  /// **'Nie da się odczytać lokalnej historii'**
  String get dbKeyLostTitle;

  /// No description provided for @dbKeyLostBody.
  ///
  /// In pl, this message translates to:
  /// **'Klucza do zaszyfrowanej historii konta {account} nie ma w systemowym magazynie haseł albo nie pasuje (np. po wyczyszczeniu magazynu albo odtworzeniu kopii zapasowej). Lokalnej historii tego konta nie da się odczytać. Wiadomości na serwerze zostały.'**
  String dbKeyLostBody(String account);

  /// No description provided for @dbKeyRetry.
  ///
  /// In pl, this message translates to:
  /// **'Spróbuj ponownie'**
  String get dbKeyRetry;

  /// No description provided for @dbKeyStillFailing.
  ///
  /// In pl, this message translates to:
  /// **'Dalej nie da się otworzyć bazy tego konta.'**
  String get dbKeyStillFailing;

  /// No description provided for @dbKeyLater.
  ///
  /// In pl, this message translates to:
  /// **'Nie teraz'**
  String get dbKeyLater;

  /// No description provided for @dbKeyStartOver.
  ///
  /// In pl, this message translates to:
  /// **'Zacznij od nowa'**
  String get dbKeyStartOver;

  /// No description provided for @dbKeyStartOverConfirm.
  ///
  /// In pl, this message translates to:
  /// **'Z tego urządzenia zniknie nieczytelna lokalna historia konta {account}, a z nią wiadomości zachowane w archiwum, których serwer już nie ma, niewysłane wiadomości i szkice. Konto pobierze historię z serwera od nowa. Tego nie da się cofnąć.'**
  String dbKeyStartOverConfirm(String account);

  /// No description provided for @dbKeyStartOverAction.
  ///
  /// In pl, this message translates to:
  /// **'Usuń i zacznij od nowa'**
  String get dbKeyStartOverAction;

  /// No description provided for @dbKeyCancel.
  ///
  /// In pl, this message translates to:
  /// **'Anuluj'**
  String get dbKeyCancel;

  /// No description provided for @previewPdfOpening.
  ///
  /// In pl, this message translates to:
  /// **'Otwieranie dokumentu…'**
  String get previewPdfOpening;

  /// No description provided for @previewPdfFailed.
  ///
  /// In pl, this message translates to:
  /// **'Tego dokumentu PDF nie da się otworzyć: może być uszkodzony. Zapisz go albo otwórz w innej aplikacji.'**
  String get previewPdfFailed;

  /// No description provided for @previewPdfPasswordTitle.
  ///
  /// In pl, this message translates to:
  /// **'Dokument jest chroniony hasłem.'**
  String get previewPdfPasswordTitle;

  /// No description provided for @previewPdfPassword.
  ///
  /// In pl, this message translates to:
  /// **'Hasło do dokumentu'**
  String get previewPdfPassword;

  /// No description provided for @previewPdfPasswordWrong.
  ///
  /// In pl, this message translates to:
  /// **'Nieprawidłowe hasło. Spróbuj jeszcze raz.'**
  String get previewPdfPasswordWrong;

  /// No description provided for @previewPdfPasswordOpen.
  ///
  /// In pl, this message translates to:
  /// **'Otwórz'**
  String get previewPdfPasswordOpen;

  /// No description provided for @previewPdfLocked.
  ///
  /// In pl, this message translates to:
  /// **'Dokument zostaje zamknięty bez hasła.'**
  String get previewPdfLocked;

  /// No description provided for @previewPdfEnterPassword.
  ///
  /// In pl, this message translates to:
  /// **'Wpisz hasło'**
  String get previewPdfEnterPassword;

  /// No description provided for @previewPdfZoomIn.
  ///
  /// In pl, this message translates to:
  /// **'Powiększ'**
  String get previewPdfZoomIn;

  /// No description provided for @previewPdfZoomOut.
  ///
  /// In pl, this message translates to:
  /// **'Pomniejsz'**
  String get previewPdfZoomOut;

  /// No description provided for @previewPdfFitWidth.
  ///
  /// In pl, this message translates to:
  /// **'Dopasuj do szerokości'**
  String get previewPdfFitWidth;

  /// No description provided for @previewPdfZoom.
  ///
  /// In pl, this message translates to:
  /// **'{percent}%'**
  String previewPdfZoom(int percent);

  /// No description provided for @previewPdfZoomLabel.
  ///
  /// In pl, this message translates to:
  /// **'Powiększenie {percent}%'**
  String previewPdfZoomLabel(int percent);

  /// No description provided for @previewPdfPage.
  ///
  /// In pl, this message translates to:
  /// **'Numer strony'**
  String get previewPdfPage;

  /// No description provided for @previewPdfPageOf.
  ///
  /// In pl, this message translates to:
  /// **'z {count}'**
  String previewPdfPageOf(int count);

  /// No description provided for @previewPdfPageStatus.
  ///
  /// In pl, this message translates to:
  /// **'Strona {page} z {count}'**
  String previewPdfPageStatus(int page, int count);

  /// No description provided for @previewPdfOutline.
  ///
  /// In pl, this message translates to:
  /// **'Spis treści'**
  String get previewPdfOutline;

  /// No description provided for @previewPdfSearching.
  ///
  /// In pl, this message translates to:
  /// **'Szukanie…'**
  String get previewPdfSearching;

  /// No description provided for @previewPdfLinkTitle.
  ///
  /// In pl, this message translates to:
  /// **'Otworzyć link z dokumentu?'**
  String get previewPdfLinkTitle;

  /// No description provided for @previewPdfLinkBody.
  ///
  /// In pl, this message translates to:
  /// **'Link prowadzi do: {url}'**
  String previewPdfLinkBody(String url);

  /// No description provided for @previewPdfLinkOpen.
  ///
  /// In pl, this message translates to:
  /// **'Otwórz'**
  String get previewPdfLinkOpen;

  /// No description provided for @tableView.
  ///
  /// In pl, this message translates to:
  /// **'Tabela'**
  String get tableView;

  /// No description provided for @tablePreparing.
  ///
  /// In pl, this message translates to:
  /// **'Przygotowywanie tabeli…'**
  String get tablePreparing;

  /// No description provided for @tableSeparator.
  ///
  /// In pl, this message translates to:
  /// **'Separator'**
  String get tableSeparator;

  /// No description provided for @tableSeparatorValue.
  ///
  /// In pl, this message translates to:
  /// **'Separator: {name}'**
  String tableSeparatorValue(String name);

  /// No description provided for @tableSeparatorComma.
  ///
  /// In pl, this message translates to:
  /// **'przecinek'**
  String get tableSeparatorComma;

  /// No description provided for @tableSeparatorSemicolon.
  ///
  /// In pl, this message translates to:
  /// **'średnik'**
  String get tableSeparatorSemicolon;

  /// No description provided for @tableSeparatorTab.
  ///
  /// In pl, this message translates to:
  /// **'tabulator'**
  String get tableSeparatorTab;

  /// No description provided for @tableSeparatorPipe.
  ///
  /// In pl, this message translates to:
  /// **'kreska pionowa'**
  String get tableSeparatorPipe;

  /// No description provided for @tableSize.
  ///
  /// In pl, this message translates to:
  /// **'Wiersze: {rows}, kolumny: {columns}'**
  String tableSize(int rows, int columns);

  /// No description provided for @tableSheets.
  ///
  /// In pl, this message translates to:
  /// **'Arkusze'**
  String get tableSheets;

  /// No description provided for @tableSheetHidden.
  ///
  /// In pl, this message translates to:
  /// **'{name} (ukryty)'**
  String tableSheetHidden(String name);

  /// No description provided for @tableGrid.
  ///
  /// In pl, this message translates to:
  /// **'Arkusz {name}'**
  String tableGrid(String name);

  /// No description provided for @tableCell.
  ///
  /// In pl, this message translates to:
  /// **'{address}: {text}'**
  String tableCell(String address, String text);

  /// No description provided for @tableCellEmpty.
  ///
  /// In pl, this message translates to:
  /// **'{address}: pusta'**
  String tableCellEmpty(String address);

  /// No description provided for @tableRange.
  ///
  /// In pl, this message translates to:
  /// **'Zaznaczono {range}. {cell}'**
  String tableRange(String range, String cell);

  /// No description provided for @tableCopy.
  ///
  /// In pl, this message translates to:
  /// **'Kopiuj zaznaczone komórki'**
  String get tableCopy;

  /// No description provided for @tableCopied.
  ///
  /// In pl, this message translates to:
  /// **'Skopiowano zaznaczone komórki.'**
  String get tableCopied;

  /// No description provided for @tableCopyTooLarge.
  ///
  /// In pl, this message translates to:
  /// **'Zaznaczenie jest za duże, żeby je skopiować.'**
  String get tableCopyTooLarge;

  /// No description provided for @tableOpenLink.
  ///
  /// In pl, this message translates to:
  /// **'Otwórz link {url}'**
  String tableOpenLink(String url);

  /// No description provided for @tableTruncated.
  ///
  /// In pl, this message translates to:
  /// **'{count, plural, one{Arkusz jest za duży: widać tylko pierwszy wiersz.} few{Arkusz jest za duży: widać tylko pierwsze {count} wiersze.} many{Arkusz jest za duży: widać tylko pierwsze {count} wierszy.} other{Arkusz jest za duży: widać tylko pierwsze {count} wiersza.}}'**
  String tableTruncated(int count);

  /// No description provided for @tableLegacyFormat.
  ///
  /// In pl, this message translates to:
  /// **'To stary format Excela (xls), którego podgląd nie pokazuje. Zapisz plik albo otwórz go w innej aplikacji.'**
  String get tableLegacyFormat;

  /// No description provided for @tableEncrypted.
  ///
  /// In pl, this message translates to:
  /// **'Plik jest zabezpieczony hasłem, więc podgląd go nie pokaże. Zapisz go albo otwórz w innej aplikacji.'**
  String get tableEncrypted;

  /// No description provided for @tableCorrupted.
  ///
  /// In pl, this message translates to:
  /// **'Tego arkusza nie da się odczytać: plik może być uszkodzony. Zapisz go albo otwórz w innej aplikacji.'**
  String get tableCorrupted;

  /// No description provided for @tableTooLarge.
  ///
  /// In pl, this message translates to:
  /// **'Arkusz po rozpakowaniu jest za duży na podgląd. Zapisz go albo otwórz w innej aplikacji.'**
  String get tableTooLarge;

  /// No description provided for @tableEmpty.
  ///
  /// In pl, this message translates to:
  /// **'Arkusz jest pusty.'**
  String get tableEmpty;

  /// No description provided for @documentPreparing.
  ///
  /// In pl, this message translates to:
  /// **'Przygotowywanie dokumentu…'**
  String get documentPreparing;

  /// No description provided for @documentLayoutNote.
  ///
  /// In pl, this message translates to:
  /// **'Podgląd pokazuje samą treść, bez układu stron. Wierny wygląd zobaczysz po „Otwórz w innej aplikacji”.'**
  String get documentLayoutNote;

  /// No description provided for @documentLayoutNoteWeb.
  ///
  /// In pl, this message translates to:
  /// **'Podgląd pokazuje samą treść, bez układu stron. Wierny wygląd zobaczysz po zapisaniu pliku i otwarciu go w innej aplikacji.'**
  String get documentLayoutNoteWeb;

  /// No description provided for @documentCorrupted.
  ///
  /// In pl, this message translates to:
  /// **'Tego dokumentu nie da się odczytać: plik może być uszkodzony albo mieć inny format. Zapisz go albo otwórz w innej aplikacji.'**
  String get documentCorrupted;

  /// No description provided for @documentEncrypted.
  ///
  /// In pl, this message translates to:
  /// **'Dokument jest zabezpieczony hasłem, więc podgląd go nie pokaże. Zapisz go albo otwórz w innej aplikacji.'**
  String get documentEncrypted;

  /// No description provided for @documentLegacyFormat.
  ///
  /// In pl, this message translates to:
  /// **'To stary format Worda (doc), którego podgląd nie pokazuje. Zapisz plik albo otwórz go w innej aplikacji.'**
  String get documentLegacyFormat;

  /// No description provided for @documentDrm.
  ///
  /// In pl, this message translates to:
  /// **'Ta książka jest zabezpieczona przed kopiowaniem (DRM), więc podgląd jej nie pokaże. Otwórz ją w czytniku, który ma do niej dostęp.'**
  String get documentDrm;

  /// No description provided for @documentTooLarge.
  ///
  /// In pl, this message translates to:
  /// **'Dokument po rozpakowaniu jest za duży na podgląd. Zapisz go albo otwórz w innej aplikacji.'**
  String get documentTooLarge;

  /// No description provided for @documentEmpty.
  ///
  /// In pl, this message translates to:
  /// **'Dokument nie ma treści do pokazania.'**
  String get documentEmpty;

  /// No description provided for @documentNoticeTrackedDeletions.
  ///
  /// In pl, this message translates to:
  /// **'Dokument ma śledzone zmiany: wstawiony tekst jest pokazany, usunięty pominięty.'**
  String get documentNoticeTrackedDeletions;

  /// No description provided for @documentNoticeUnsupportedImages.
  ///
  /// In pl, this message translates to:
  /// **'Niektórych obrazów (np. WMF, EMF) podgląd nie pokazuje.'**
  String get documentNoticeUnsupportedImages;

  /// No description provided for @documentNoticeExternalImages.
  ///
  /// In pl, this message translates to:
  /// **'Obrazy z internetu nie są pobierane: widać tylko ich adresy.'**
  String get documentNoticeExternalImages;

  /// No description provided for @documentNoticeTruncated.
  ///
  /// In pl, this message translates to:
  /// **'Dokument jest za duży: widać tylko jego początek.'**
  String get documentNoticeTruncated;

  /// No description provided for @documentNoticeEquations.
  ///
  /// In pl, this message translates to:
  /// **'Wzory są pokazane jako zwykły tekst.'**
  String get documentNoticeEquations;

  /// No description provided for @documentNoticeMacros.
  ///
  /// In pl, this message translates to:
  /// **'Dokument zawiera makra. Podgląd ich nie uruchamia.'**
  String get documentNoticeMacros;

  /// No description provided for @documentNoticeImagesOmitted.
  ///
  /// In pl, this message translates to:
  /// **'Dokument ma za dużo obrazów: część pominięto.'**
  String get documentNoticeImagesOmitted;

  /// No description provided for @documentOutline.
  ///
  /// In pl, this message translates to:
  /// **'Spis treści'**
  String get documentOutline;

  /// No description provided for @documentZoomIn.
  ///
  /// In pl, this message translates to:
  /// **'Powiększ tekst'**
  String get documentZoomIn;

  /// No description provided for @documentZoomOut.
  ///
  /// In pl, this message translates to:
  /// **'Pomniejsz tekst'**
  String get documentZoomOut;

  /// No description provided for @documentZoom.
  ///
  /// In pl, this message translates to:
  /// **'{percent}%'**
  String documentZoom(int percent);

  /// No description provided for @documentZoomLabel.
  ///
  /// In pl, this message translates to:
  /// **'Rozmiar tekstu {percent}%'**
  String documentZoomLabel(int percent);

  /// No description provided for @documentCopied.
  ///
  /// In pl, this message translates to:
  /// **'Skopiowano cały tekst.'**
  String get documentCopied;

  /// No description provided for @documentCopyTooLarge.
  ///
  /// In pl, this message translates to:
  /// **'Tekst jest za długi, żeby skopiować go w całości.'**
  String get documentCopyTooLarge;

  /// No description provided for @documentContent.
  ///
  /// In pl, this message translates to:
  /// **'Treść dokumentu'**
  String get documentContent;

  /// No description provided for @documentNotes.
  ///
  /// In pl, this message translates to:
  /// **'Przypisy'**
  String get documentNotes;

  /// No description provided for @documentTable.
  ///
  /// In pl, this message translates to:
  /// **'Tabela: wiersze {rows}, kolumny {columns}'**
  String documentTable(int rows, int columns);

  /// No description provided for @documentImage.
  ///
  /// In pl, this message translates to:
  /// **'Obraz'**
  String get documentImage;

  /// No description provided for @documentImageExternal.
  ///
  /// In pl, this message translates to:
  /// **'Obraz z adresu {url} (nie jest pobierany)'**
  String documentImageExternal(String url);

  /// No description provided for @documentImageUnsupported.
  ///
  /// In pl, this message translates to:
  /// **'Obraz w formacie {format}, którego podgląd nie pokazuje'**
  String documentImageUnsupported(String format);

  /// No description provided for @documentImageTooLarge.
  ///
  /// In pl, this message translates to:
  /// **'Obraz jest za duży na podgląd'**
  String get documentImageTooLarge;

  /// No description provided for @documentImageMissing.
  ///
  /// In pl, this message translates to:
  /// **'Brak obrazu w pliku'**
  String get documentImageMissing;

  /// No description provided for @presentationPreparing.
  ///
  /// In pl, this message translates to:
  /// **'Przygotowywanie prezentacji…'**
  String get presentationPreparing;

  /// No description provided for @presentationLayoutNote.
  ///
  /// In pl, this message translates to:
  /// **'Podgląd pokazuje treść slajdów po kolei, bez układu, animacji i przejść. Wierny wygląd zobaczysz po „Otwórz w innej aplikacji”.'**
  String get presentationLayoutNote;

  /// No description provided for @presentationLayoutNoteWeb.
  ///
  /// In pl, this message translates to:
  /// **'Podgląd pokazuje treść slajdów po kolei, bez układu, animacji i przejść. Wierny wygląd zobaczysz po zapisaniu pliku i otwarciu go w innej aplikacji.'**
  String get presentationLayoutNoteWeb;

  /// No description provided for @presentationCorrupted.
  ///
  /// In pl, this message translates to:
  /// **'Tej prezentacji nie da się odczytać: plik może być uszkodzony albo mieć inny format. Zapisz go albo otwórz w innej aplikacji.'**
  String get presentationCorrupted;

  /// No description provided for @presentationEncrypted.
  ///
  /// In pl, this message translates to:
  /// **'Prezentacja jest zabezpieczona hasłem, więc podgląd jej nie pokaże. Zapisz ją albo otwórz w innej aplikacji.'**
  String get presentationEncrypted;

  /// No description provided for @presentationLegacyFormat.
  ///
  /// In pl, this message translates to:
  /// **'To stary format PowerPointa (ppt), którego podgląd nie pokazuje. Zapisz plik albo otwórz go w innej aplikacji.'**
  String get presentationLegacyFormat;

  /// No description provided for @presentationTooLarge.
  ///
  /// In pl, this message translates to:
  /// **'Prezentacja po rozpakowaniu jest za duża na podgląd. Zapisz ją albo otwórz w innej aplikacji.'**
  String get presentationTooLarge;

  /// No description provided for @presentationEmpty.
  ///
  /// In pl, this message translates to:
  /// **'Prezentacja nie ma slajdów.'**
  String get presentationEmpty;

  /// No description provided for @presentationNoticeTruncated.
  ///
  /// In pl, this message translates to:
  /// **'Prezentacja jest za duża: widać tylko jej początek.'**
  String get presentationNoticeTruncated;

  /// No description provided for @presentationNoticeMacros.
  ///
  /// In pl, this message translates to:
  /// **'Prezentacja zawiera makra. Podgląd ich nie uruchamia.'**
  String get presentationNoticeMacros;

  /// No description provided for @presentationContent.
  ///
  /// In pl, this message translates to:
  /// **'Treść prezentacji'**
  String get presentationContent;

  /// No description provided for @presentationOutline.
  ///
  /// In pl, this message translates to:
  /// **'Spis slajdów'**
  String get presentationOutline;

  /// No description provided for @presentationOutlineEntry.
  ///
  /// In pl, this message translates to:
  /// **'{number}. {title}'**
  String presentationOutlineEntry(int number, String title);

  /// No description provided for @presentationOutlineUntitled.
  ///
  /// In pl, this message translates to:
  /// **'Slajd {number}'**
  String presentationOutlineUntitled(int number);

  /// No description provided for @presentationPreviousSlide.
  ///
  /// In pl, this message translates to:
  /// **'Poprzedni slajd'**
  String get presentationPreviousSlide;

  /// No description provided for @presentationNextSlide.
  ///
  /// In pl, this message translates to:
  /// **'Następny slajd'**
  String get presentationNextSlide;

  /// No description provided for @presentationPosition.
  ///
  /// In pl, this message translates to:
  /// **'{number} / {total}'**
  String presentationPosition(int number, int total);

  /// No description provided for @presentationSlideOf.
  ///
  /// In pl, this message translates to:
  /// **'Slajd {number} z {total}'**
  String presentationSlideOf(int number, int total);

  /// No description provided for @presentationSlideHidden.
  ///
  /// In pl, this message translates to:
  /// **'Ukryty'**
  String get presentationSlideHidden;

  /// No description provided for @presentationSlideHiddenLabel.
  ///
  /// In pl, this message translates to:
  /// **'{label}, slajd ukryty'**
  String presentationSlideHiddenLabel(String label);

  /// No description provided for @presentationSpeakerNotes.
  ///
  /// In pl, this message translates to:
  /// **'Notatki prelegenta'**
  String get presentationSpeakerNotes;

  /// No description provided for @presentationChart.
  ///
  /// In pl, this message translates to:
  /// **'Wykres'**
  String get presentationChart;

  /// No description provided for @presentationChartTitled.
  ///
  /// In pl, this message translates to:
  /// **'Wykres: {title}'**
  String presentationChartTitled(String title);

  /// No description provided for @presentationChartNoData.
  ///
  /// In pl, this message translates to:
  /// **'Wykres „{title}”: danych wykresu nie ma w pliku, więc podgląd go nie pokazuje.'**
  String presentationChartNoData(String title);

  /// No description provided for @presentationChartNoDataUntitled.
  ///
  /// In pl, this message translates to:
  /// **'Wykres: danych wykresu nie ma w pliku, więc podgląd go nie pokazuje.'**
  String get presentationChartNoDataUntitled;

  /// No description provided for @presentationEmbedded.
  ///
  /// In pl, this message translates to:
  /// **'Obiekt osadzony „{title}”, którego podgląd nie pokazuje.'**
  String presentationEmbedded(String title);

  /// No description provided for @presentationEmbeddedUntitled.
  ///
  /// In pl, this message translates to:
  /// **'Obiekt osadzony, którego podgląd nie pokazuje.'**
  String get presentationEmbeddedUntitled;

  /// No description provided for @presentationMedia.
  ///
  /// In pl, this message translates to:
  /// **'Film albo dźwięk „{title}”: podgląd go nie odtwarza.'**
  String presentationMedia(String title);

  /// No description provided for @presentationMediaUntitled.
  ///
  /// In pl, this message translates to:
  /// **'Film albo dźwięk: podgląd go nie odtwarza.'**
  String get presentationMediaUntitled;

  /// No description provided for @archivePreparing.
  ///
  /// In pl, this message translates to:
  /// **'Czytanie spisu archiwum…'**
  String get archivePreparing;

  /// No description provided for @archiveListOnly.
  ///
  /// In pl, this message translates to:
  /// **'Podgląd pokazuje tylko spis zawartości i niczego nie wypakowuje. Plik ze środka otworzysz po „Otwórz w innej aplikacji”.'**
  String get archiveListOnly;

  /// No description provided for @archiveListOnlyWeb.
  ///
  /// In pl, this message translates to:
  /// **'Podgląd pokazuje tylko spis zawartości i niczego nie wypakowuje. Plik ze środka otworzysz po zapisaniu archiwum i otwarciu go w innej aplikacji.'**
  String get archiveListOnlyWeb;

  /// No description provided for @archiveCorrupted.
  ///
  /// In pl, this message translates to:
  /// **'Tego archiwum nie da się odczytać: plik może być uszkodzony albo mieć inny format. Zapisz go albo otwórz w innej aplikacji.'**
  String get archiveCorrupted;

  /// No description provided for @archiveMultipart.
  ///
  /// In pl, this message translates to:
  /// **'To część archiwum podzielonego na kilka plików. Spis pokaże dopiero całe archiwum otwarte w innej aplikacji.'**
  String get archiveMultipart;

  /// No description provided for @archiveEmpty.
  ///
  /// In pl, this message translates to:
  /// **'Archiwum jest puste.'**
  String get archiveEmpty;

  /// No description provided for @archiveContent.
  ///
  /// In pl, this message translates to:
  /// **'Spis zawartości archiwum'**
  String get archiveContent;

  /// No description provided for @archiveExpandAll.
  ///
  /// In pl, this message translates to:
  /// **'Rozwiń wszystkie foldery'**
  String get archiveExpandAll;

  /// No description provided for @archiveCollapseAll.
  ///
  /// In pl, this message translates to:
  /// **'Zwiń wszystkie foldery'**
  String get archiveCollapseAll;

  /// No description provided for @archiveFiles.
  ///
  /// In pl, this message translates to:
  /// **'{count, plural, one{1 plik} few{{count} pliki} many{{count} plików} other{{count} pliku}}'**
  String archiveFiles(int count);

  /// No description provided for @archiveFolders.
  ///
  /// In pl, this message translates to:
  /// **'{count, plural, one{1 folder} few{{count} foldery} many{{count} folderów} other{{count} folderu}}'**
  String archiveFolders(int count);

  /// No description provided for @archiveSummary.
  ///
  /// In pl, this message translates to:
  /// **'{files}, {folders}, razem {size}'**
  String archiveSummary(String files, String folders, String size);

  /// No description provided for @archiveNoticeTooMany.
  ///
  /// In pl, this message translates to:
  /// **'Archiwum ma więcej wpisów, niż podgląd pokazuje: widać pierwsze {limit}.'**
  String archiveNoticeTooMany(int limit);

  /// No description provided for @archiveNoticeTooManyOf.
  ///
  /// In pl, this message translates to:
  /// **'Archiwum ma {total} wpisów: widać pierwsze {limit}.'**
  String archiveNoticeTooManyOf(int total, int limit);

  /// No description provided for @archiveNoticeTruncated.
  ///
  /// In pl, this message translates to:
  /// **'Archiwum jest ucięte albo uszkodzone: spis kończy się w miejscu uszkodzenia.'**
  String get archiveNoticeTruncated;

  /// No description provided for @archiveNoticeUnpackLimit.
  ///
  /// In pl, this message translates to:
  /// **'Archiwum po rozpakowaniu jest za duże na podgląd: spis pokazuje tylko jego początek.'**
  String get archiveNoticeUnpackLimit;

  /// No description provided for @archiveNoticeEncrypted.
  ///
  /// In pl, this message translates to:
  /// **'Niektóre pliki są zaszyfrowane hasłem (oznaczone kłódką).'**
  String get archiveNoticeEncrypted;

  /// No description provided for @archiveNoticeUnsafe.
  ///
  /// In pl, this message translates to:
  /// **'Niektóre nazwy są podejrzane (np. „..”, ścieżka od korzenia dysku, znaki sterujące albo zmieniające kierunek tekstu). Są pokazane dosłownie i oznaczone.'**
  String get archiveNoticeUnsafe;

  /// No description provided for @archiveNoticeGzSize.
  ///
  /// In pl, this message translates to:
  /// **'Rozmiar zapisany w pliku gz może być za mały: po rozpakowaniu plik ma pewnie ponad 4 GB.'**
  String get archiveNoticeGzSize;

  /// No description provided for @archiveFolderLabel.
  ///
  /// In pl, this message translates to:
  /// **'folder'**
  String get archiveFolderLabel;

  /// No description provided for @archiveEncrypted.
  ///
  /// In pl, this message translates to:
  /// **'zaszyfrowany'**
  String get archiveEncrypted;

  /// No description provided for @archiveUnsafeName.
  ///
  /// In pl, this message translates to:
  /// **'podejrzana nazwa'**
  String get archiveUnsafeName;

  /// No description provided for @archiveLink.
  ///
  /// In pl, this message translates to:
  /// **'dowiązanie'**
  String get archiveLink;

  /// No description provided for @archiveSpecial.
  ///
  /// In pl, this message translates to:
  /// **'plik specjalny'**
  String get archiveSpecial;

  /// No description provided for @dialogOpenFile.
  ///
  /// In pl, this message translates to:
  /// **'Wybierz plik'**
  String get dialogOpenFile;

  /// No description provided for @dialogSaveFile.
  ///
  /// In pl, this message translates to:
  /// **'Zapisz jako'**
  String get dialogSaveFile;

  /// No description provided for @archiveLevel.
  ///
  /// In pl, this message translates to:
  /// **'poziom {level}'**
  String archiveLevel(int level);
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'pl'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'pl':
      return AppLocalizationsPl();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
