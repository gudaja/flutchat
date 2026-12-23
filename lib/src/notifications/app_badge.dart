import 'package:flutchat/src/notifications/unread_badge.dart';
import 'package:flutter/foundation.dart';

export 'package:flutchat/src/notifications/app_badge_stub.dart'
    if (dart.library.io) 'package:flutchat/src/notifications/app_badge_io.dart'
    if (dart.library.js_interop) 'package:flutchat/src/notifications/app_badge_web.dart';

/// Pokazuje licznik nieprzeczytanych tam, gdzie platforma go ma: ikona aplikacji (Android,
/// iOS), dok (macOS, Linux), nakładka na pasku zadań (Windows), tytuł karty (przeglądarka).
abstract interface class BadgePresenter {
  Future<void> show(UnreadSummary unread);
}

/// Przekazuje każdą zmianę [unread] do [presenter] (od razu też stan bieżący). Zwraca
/// funkcję, która kończy przekazywanie.
VoidCallback bindBadge(
  ValueListenable<UnreadSummary> unread,
  BadgePresenter presenter,
) {
  var last = UnreadSummary.none;
  var first = true;
  void update() {
    final value = unread.value;
    if (!first && value == last) return;
    first = false;
    last = value;
    presenter.show(value).catchError((Object error) {
      debugPrint('Licznik: ${error.runtimeType}');
    });
  }

  unread.addListener(update);
  update();
  return () => unread.removeListener(update);
}
