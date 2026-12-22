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
  String get loginTitle => 'Zaloguj się';

  @override
  String loginServer(String server) {
    return 'Serwer: $server';
  }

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
  String get roomsTitle => 'Pokoje';

  @override
  String get roomsSearch => 'Szukaj pokoju';

  @override
  String get roomsSectionUnread => 'Nieprzeczytane';

  @override
  String get roomsSectionOther => 'Pozostałe';

  @override
  String get roomsEmpty => 'Nie należysz jeszcze do żadnego pokoju.';

  @override
  String roomsNoMatches(String query) {
    return 'Brak pokoi pasujących do „$query”.';
  }

  @override
  String get roomsLoadFailed => 'Nie udało się wczytać pokoi.';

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
  String get roomComingSoon => 'Widok rozmowy jest w przygotowaniu.';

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
  String get logout => 'Wyloguj';

  @override
  String get logoutConfirmTitle => 'Wylogować się?';

  @override
  String get logoutConfirmBody =>
      'Dane konta zostaną usunięte z tego urządzenia.';
}
