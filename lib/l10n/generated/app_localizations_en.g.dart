// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.g.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'flutchat';

  @override
  String get loading => 'Loading…';

  @override
  String get retry => 'Try again';

  @override
  String get cancel => 'Cancel';

  @override
  String get close => 'Close';

  @override
  String get back => 'Back';

  @override
  String get serverTitle => 'Connect to a server';

  @override
  String get serverAddressLabel => 'Server address';

  @override
  String get serverAddressHint => 'e.g. chat.company.com';

  @override
  String get serverConnect => 'Next';

  @override
  String get serverChecking => 'Checking the server…';

  @override
  String get loginTitle => 'Sign in';

  @override
  String loginServer(String server) {
    return 'Server: $server';
  }

  @override
  String get loginChangeServer => 'Change server';

  @override
  String get loginUserLabel => 'Username or email';

  @override
  String get loginPasswordLabel => 'Password';

  @override
  String get loginShowPassword => 'Show password';

  @override
  String get loginHidePassword => 'Hide password';

  @override
  String get loginSubmit => 'Sign in';

  @override
  String get loginSessionExpired =>
      'Your session has expired. Please sign in again.';

  @override
  String get twoFactorTitle => 'Two-factor authentication';

  @override
  String get twoFactorTotp => 'Enter the code from your authenticator app.';

  @override
  String get twoFactorEmail => 'Enter the code sent to you by email.';

  @override
  String get twoFactorEmailSent =>
      'The code has been sent to your email address.';

  @override
  String get twoFactorPassword => 'Confirm with your password.';

  @override
  String get twoFactorCodeLabel => 'Code';

  @override
  String get twoFactorVerify => 'Verify';

  @override
  String get twoFactorResend => 'Send the code again';

  @override
  String get errorEmptyAddress => 'Enter the server address.';

  @override
  String get errorInvalidAddress => 'This is not a valid server address.';

  @override
  String get errorEmptyCredentials => 'Enter your username and password.';

  @override
  String get errorEmptyCode => 'Enter the code.';

  @override
  String get errorNetwork =>
      'Cannot reach the server. Check the address and your network.';

  @override
  String get errorNotAServer =>
      'There is no Rocket.Chat server at this address.';

  @override
  String get errorBadCredentials => 'Wrong username or password.';

  @override
  String get errorInvalidCode => 'Wrong code. Please try again.';

  @override
  String get errorRateLimited =>
      'Too many attempts. Please try again in a moment.';

  @override
  String errorRateLimitedSeconds(int seconds) {
    String _temp0 = intl.Intl.pluralLogic(
      seconds,
      locale: localeName,
      other: 'Too many attempts. Please try again in $seconds seconds.',
      one: 'Too many attempts. Please try again in $seconds second.',
    );
    return '$_temp0';
  }

  @override
  String get errorForbidden => 'You are not allowed to do this.';

  @override
  String get errorServer => 'The server rejected the request.';

  @override
  String errorServerCode(String code) {
    return 'The server rejected the request ($code).';
  }

  @override
  String get errorSessionOpen => 'Could not open the account on this device.';

  @override
  String get errorStorage =>
      'Could not read the saved session. Please sign in again.';

  @override
  String get sessionNotPersistent =>
      'The system password store is unavailable. The session will be forgotten when the app closes.';

  @override
  String get roomsTitle => 'Rooms';

  @override
  String get roomsSearch => 'Search rooms';

  @override
  String get roomsSectionUnread => 'Unread';

  @override
  String get roomsSectionOther => 'Other';

  @override
  String get roomsEmpty => 'You are not a member of any room yet.';

  @override
  String roomsNoMatches(String query) {
    return 'No rooms match “$query”.';
  }

  @override
  String get roomsLoadFailed => 'Could not load rooms.';

  @override
  String roomUnread(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count unread messages',
      one: '$count unread message',
    );
    return '$_temp0';
  }

  @override
  String get roomNewMessages => 'New messages';

  @override
  String get roomMention => 'You were mentioned';

  @override
  String get roomSelect => 'Select a room from the list.';

  @override
  String get roomNotFound => 'Room not found, or you are not a member.';

  @override
  String get roomComingSoon => 'The conversation view is being prepared.';

  @override
  String get settingsTitle => 'Settings';

  @override
  String get settingsTheme => 'Theme';

  @override
  String get themeSystem => 'System';

  @override
  String get themeLight => 'Light';

  @override
  String get themeDark => 'Dark';

  @override
  String get themeHighContrast => 'High contrast';

  @override
  String get themeBlack => 'Black';

  @override
  String get settingsLanguage => 'Language';

  @override
  String get languageSystem => 'System';

  @override
  String get languagePolish => 'Polski';

  @override
  String get languageEnglish => 'English';

  @override
  String get logout => 'Sign out';

  @override
  String get logoutConfirmTitle => 'Sign out?';

  @override
  String get logoutConfirmBody =>
      'The account data will be removed from this device.';
}
