import 'package:flutchat/l10n/generated/app_localizations.g.dart';
import 'package:flutchat/src/notifications/app_notifications.dart';
import 'package:flutchat/src/notifications/notification_texts.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('napisy powiadomień niosą kod języka (lang w przeglądarce)', () {
    final en = notificationTexts(lookupAppLocalizations(const Locale('en')));
    final pl = notificationTexts(lookupAppLocalizations(const Locale('pl')));
    expect(en.language, 'en');
    expect(pl.language, 'pl');
    expect(NotificationTexts.polish.language, 'pl');
  });
}
