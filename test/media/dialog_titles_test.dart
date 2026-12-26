import 'dart:ui';

import 'package:flutchat/l10n/generated/app_localizations.g.dart';
import 'package:flutchat/src/media/dialog_titles.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  test('okna plików mają tytuł w języku aplikacji (Windows, Linux)', () {
    for (final platform in [TargetPlatform.windows, TargetPlatform.linux]) {
      debugDefaultTargetPlatformOverride = platform;
      DialogTitles.update(lookupAppLocalizations(const Locale('pl')));
      expect(DialogTitles.open, 'Wybierz plik');
      expect(DialogTitles.save, 'Zapisz jako');
      DialogTitles.update(lookupAppLocalizations(const Locale('en')));
      expect(DialogTitles.open, 'Choose a file');
      expect(DialogTitles.save, 'Save as');
    }
  });

  test('gdzie indziej tytuł daje system', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    DialogTitles.update(lookupAppLocalizations(const Locale('pl')));
    expect(DialogTitles.open, isNull);
    expect(DialogTitles.save, isNull);
  });
}
