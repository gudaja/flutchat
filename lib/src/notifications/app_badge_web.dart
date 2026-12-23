import 'package:flutchat/src/notifications/app_badge.dart';
import 'package:flutchat/src/notifications/unread_badge.dart';
import 'package:flutter/services.dart';

/// [BadgePresenter] przeglądarki: licznik w tytule karty, jak w kliencie web.
BadgePresenter createBadgePresenter({String title = 'flutchat'}) =>
    TitleBadgePresenter(title);

/// Tytuł karty `(3) flutchat`. Widżet `Title` (`MaterialApp.title`) nadpisuje tytuł przy
/// każdej przebudowie, więc aplikacja powinna podawać mu ten sam tekst (`unreadTitle`).
class TitleBadgePresenter implements BadgePresenter {
  TitleBadgePresenter(this.title);

  String title;

  @override
  Future<void> show(UnreadSummary unread) =>
      SystemChrome.setApplicationSwitcherDescription(
        ApplicationSwitcherDescription(label: unreadTitle(title, unread)),
      );
}
