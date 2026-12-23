import 'package:app_badge_plus/app_badge_plus.dart';
import 'package:flutchat/src/desktop/desktop_channel.dart';
import 'package:flutchat/src/notifications/app_badge.dart';
import 'package:flutchat/src/notifications/unread_badge.dart';
import 'package:flutter/foundation.dart';
import 'package:windows_taskbar/windows_taskbar.dart';

/// [BadgePresenter] dla bieżącej platformy.
BadgePresenter createBadgePresenter({
  String title = 'flutchat',
  DesktopChannel? channel,
}) => switch (defaultTargetPlatform) {
  TargetPlatform.android || TargetPlatform.iOS => MobileBadgePresenter(),
  TargetPlatform.macOS => DockBadgePresenter(channel ?? DesktopChannel()),
  TargetPlatform.linux => LauncherBadgePresenter(channel ?? DesktopChannel()),
  TargetPlatform.windows => const TaskbarBadgePresenter(),
  _ => const _NoBadge(),
};

class _NoBadge implements BadgePresenter {
  const _NoBadge();

  @override
  Future<void> show(UnreadSummary unread) async {}
}

/// Liczba na ikonie aplikacji (`app_badge_plus`). Sama kropka nie ma odpowiednika (iOS
/// pokazuje tylko liczby, launchery Androida różnie), więc wtedy licznika nie ma.
class MobileBadgePresenter implements BadgePresenter {
  bool? _supported;

  @override
  Future<void> show(UnreadSummary unread) async {
    _supported ??= await AppBadgePlus.isSupported();
    if (_supported != true) return;
    await AppBadgePlus.updateBadge(unread.count);
  }
}

/// Plakietka w doku macOS: `3`, `999+` albo `•`.
class DockBadgePresenter implements BadgePresenter {
  DockBadgePresenter(this._channel);

  final DesktopChannel _channel;

  @override
  Future<void> show(UnreadSummary unread) =>
      _channel.setBadgeLabel(unread.label);
}

/// Licznik na ikonie w doku Linuksa (Unity `LauncherEntry`); kropki ta specyfikacja nie ma.
class LauncherBadgePresenter implements BadgePresenter {
  LauncherBadgePresenter(this._channel);

  final DesktopChannel _channel;

  @override
  Future<void> show(UnreadSummary unread) => _channel.setLauncherEntry(
    count: unread.count,
    countVisible: unread.count > 0,
  );
}

/// Nakładka na przycisku paska zadań Windows: kółko z liczbą do 9, `9+` albo kropka.
class TaskbarBadgePresenter implements BadgePresenter {
  const TaskbarBadgePresenter();

  /// Plik z `assets/badge/` dla licznika; null: bez nakładki.
  @visibleForTesting
  static String? assetFor(UnreadSummary unread) => unread.isEmpty
      ? null
      : unread.count <= 0
      ? 'assets/badge/dot.ico'
      : unread.count > 9
      ? 'assets/badge/9plus.ico'
      : 'assets/badge/${unread.count}.ico';

  @override
  Future<void> show(UnreadSummary unread) async {
    final asset = assetFor(unread);
    if (asset == null) return WindowsTaskbar.resetOverlayIcon();
    await WindowsTaskbar.setOverlayIcon(
      ThumbnailToolbarAssetIcon(asset),
      tooltip: unread.label,
    );
  }
}
