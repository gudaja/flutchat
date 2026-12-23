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

  /// No description provided for @discussionCreateTitle.
  ///
  /// In pl, this message translates to:
  /// **'Utwórz dyskusję'**
  String get discussionCreateTitle;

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

  /// No description provided for @discussionName.
  ///
  /// In pl, this message translates to:
  /// **'Nazwa'**
  String get discussionName;

  /// No description provided for @discussionMembers.
  ///
  /// In pl, this message translates to:
  /// **'Członkowie'**
  String get discussionMembers;

  /// No description provided for @discussionMembersHint.
  ///
  /// In pl, this message translates to:
  /// **'Wpisz nazwę osoby'**
  String get discussionMembersHint;

  /// No description provided for @discussionMessage.
  ///
  /// In pl, this message translates to:
  /// **'Wiadomość'**
  String get discussionMessage;

  /// No description provided for @discussionMessageHint.
  ///
  /// In pl, this message translates to:
  /// **'Dyskusja zwykle zaczyna się od pytania, np. „Jak dodać zdjęcie?”'**
  String get discussionMessageHint;

  /// No description provided for @discussionFromMessage.
  ///
  /// In pl, this message translates to:
  /// **'Z wiadomości: {text}'**
  String discussionFromMessage(String text);

  /// No description provided for @discussionRemoveMember.
  ///
  /// In pl, this message translates to:
  /// **'Usuń: {name}'**
  String discussionRemoveMember(String name);

  /// No description provided for @discussionCreate.
  ///
  /// In pl, this message translates to:
  /// **'Utwórz'**
  String get discussionCreate;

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

  /// No description provided for @forwardRemove.
  ///
  /// In pl, this message translates to:
  /// **'Usuń: {name}'**
  String forwardRemove(String name);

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

  /// No description provided for @roomInfoDeleteTeamTitle.
  ///
  /// In pl, this message translates to:
  /// **'Usunąć zespół?'**
  String get roomInfoDeleteTeamTitle;

  /// No description provided for @roomInfoDeleteTeamBody.
  ///
  /// In pl, this message translates to:
  /// **'Zespół {name} i wszystkie jego wiadomości zostaną usunięte. Kanały zespołu zostaną odłączone. Tego nie da się cofnąć.'**
  String roomInfoDeleteTeamBody(String name);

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
  /// **'Kanał lub grupa nadrzędna'**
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

  /// No description provided for @logoutAnyway.
  ///
  /// In pl, this message translates to:
  /// **'Wyloguj mimo to'**
  String get logoutAnyway;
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
