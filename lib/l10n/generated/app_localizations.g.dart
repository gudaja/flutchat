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

  /// No description provided for @contentDownloadFailed.
  ///
  /// In pl, this message translates to:
  /// **'Nie udało się pobrać pliku.'**
  String get contentDownloadFailed;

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
