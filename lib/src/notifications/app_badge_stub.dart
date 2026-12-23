import 'package:flutchat/src/notifications/app_badge.dart';
import 'package:flutchat/src/notifications/unread_badge.dart';

/// [BadgePresenter] dla bieżącej platformy (tu: żadnej).
BadgePresenter createBadgePresenter({String title = 'flutchat'}) =>
    const _NoBadge();

class _NoBadge implements BadgePresenter {
  const _NoBadge();

  @override
  Future<void> show(UnreadSummary unread) async {}
}
