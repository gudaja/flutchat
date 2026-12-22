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

  /// No description provided for @loginTitle.
  ///
  /// In pl, this message translates to:
  /// **'Zaloguj się'**
  String get loginTitle;

  /// No description provided for @loginServer.
  ///
  /// In pl, this message translates to:
  /// **'Serwer: {server}'**
  String loginServer(String server);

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

  /// No description provided for @roomsTitle.
  ///
  /// In pl, this message translates to:
  /// **'Pokoje'**
  String get roomsTitle;

  /// No description provided for @roomsSearch.
  ///
  /// In pl, this message translates to:
  /// **'Szukaj pokoju'**
  String get roomsSearch;

  /// No description provided for @roomsSectionUnread.
  ///
  /// In pl, this message translates to:
  /// **'Nieprzeczytane'**
  String get roomsSectionUnread;

  /// No description provided for @roomsSectionOther.
  ///
  /// In pl, this message translates to:
  /// **'Pozostałe'**
  String get roomsSectionOther;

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

  /// No description provided for @roomComingSoon.
  ///
  /// In pl, this message translates to:
  /// **'Widok rozmowy jest w przygotowaniu.'**
  String get roomComingSoon;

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
