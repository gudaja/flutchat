import 'dart:async';

import 'package:flutchat/src/notifications/notification_models.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

/// Jak długo baner zostaje na ekranie, gdy nikt go nie dotyka.
const bannerDuration = Duration(seconds: 6);

/// Banery powiadomień w aplikacji (NOT-01): karta w prawym górnym rogu nad treścią, z
/// nadawcą i treścią. Dotknięcie otwiera rozmowę, krzyżyk i Esc zamykają, a po
/// [bannerDuration] baner znika sam (nie, gdy wskaźnik jest nad nim). Nowy zastępuje stary.
class NotificationBanners extends StatefulWidget {
  const NotificationBanners({
    required this.banners,
    required this.onOpen,
    required this.closeLabel,
    required this.child,
    this.avatar,
    this.popups,
    super.key,
  });

  /// Liczba otwartych menu i okien; gdy któreś jest otwarte, baner czeka ukryty.
  final ValueListenable<int>? popups;

  final Stream<InAppBanner> banners;
  final ValueChanged<InAppBanner> onOpen;
  final String closeLabel;

  /// Awatar nadawcy banera (z konta banera, `NotificationTarget.accountKey`).
  final ImageProvider? Function(InAppBanner banner, double size)? avatar;
  final Widget child;

  @override
  State<NotificationBanners> createState() => _NotificationBannersState();
}

class _NotificationBannersState extends State<NotificationBanners> {
  StreamSubscription<InAppBanner>? _subscription;
  InAppBanner? _banner;
  Timer? _timer;
  bool _hovered = false;

  @override
  void initState() {
    super.initState();
    _listen();
  }

  @override
  void didUpdateWidget(NotificationBanners old) {
    super.didUpdateWidget(old);
    if (old.banners != widget.banners) {
      unawaited(_subscription?.cancel());
      _listen();
    }
  }

  void _listen() {
    _subscription = widget.banners.listen((banner) {
      setState(() => _banner = banner);
      _arm();
    });
  }

  void _arm() {
    _timer?.cancel();
    _timer = Timer(bannerDuration, () {
      if (_hovered) return _arm();
      _dismiss();
    });
  }

  void _dismiss() {
    _timer?.cancel();
    if (mounted) setState(() => _banner = null);
  }

  void _open(InAppBanner banner) {
    _dismiss();
    widget.onOpen(banner);
  }

  @override
  void dispose() {
    _timer?.cancel();
    unawaited(_subscription?.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final banner = _banner;
    final popups = widget.popups;
    if (banner != null && popups != null) {
      return ValueListenableBuilder(
        valueListenable: popups,
        builder: (context, open, _) => _layout(open > 0 ? null : banner),
      );
    }
    return _layout(banner);
  }

  Widget _layout(InAppBanner? banner) {
    final m = RcMetrics.of(context);
    final padding = MediaQuery.paddingOf(context);
    return Stack(
      children: [
        widget.child,
        if (banner != null)
          PositionedDirectional(
            top: padding.top + m.topBarHeight + m.spacing(8),
            end: padding.right + m.spacing(16),
            start: padding.left + m.spacing(16),
            child: Align(
              alignment: AlignmentDirectional.topEnd,
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: m.menuMinWidth * 2),
                child: MouseRegion(
                  onEnter: (_) => _hovered = true,
                  onExit: (_) => _hovered = false,
                  // Baner leży nad nawigatorem, poza Scaffold: styl tekstu daje Material.
                  child: Material(
                    type: MaterialType.transparency,
                    child: _BannerCard(
                      key: ObjectKey(banner),
                      banner: banner,
                      closeLabel: widget.closeLabel,
                      avatar: widget.avatar,
                      onOpen: () => _open(banner),
                      onClose: _dismiss,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _BannerCard extends StatelessWidget {
  const _BannerCard({
    required this.banner,
    required this.closeLabel,
    required this.avatar,
    required this.onOpen,
    required this.onClose,
    super.key,
  });

  final InAppBanner banner;
  final String closeLabel;
  final ImageProvider? Function(InAppBanner banner, double size)? avatar;
  final VoidCallback onOpen;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final shadows = RcShadows.of(context);
    final sender = banner.senderUsername;
    final size = m.roomAvatarExtended;
    return Semantics(
      liveRegion: true,
      container: true,
      child: CallbackShortcuts(
        bindings: {const SingleActivator(LogicalKeyboardKey.escape): onClose},
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: c.surfaceLight,
            borderRadius: BorderRadius.circular(m.radiusMedium),
            border: Border.all(
              color: shadows.elevationBorder,
              width: m.borderDefault,
            ),
            boxShadow: shadows.elevation2,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: RcTapTarget(
                  onTap: onOpen,
                  semanticLabel: '${banner.title}: ${banner.body}',
                  excludeVisualSemantics: true,
                  builder: (context, state) => Container(
                    color: state.hovered || state.pressed
                        ? c.surfaceHover
                        : null,
                    foregroundDecoration: state.focused
                        ? BoxDecoration(
                            border: Border.all(
                              color: c.strokeHighlight,
                              width: m.borderDefault,
                            ),
                          )
                        : null,
                    padding: EdgeInsets.all(m.spacing(12)),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (sender != null) ...[
                          RcAvatar(
                            name: sender,
                            size: size,
                            image: avatar?.call(banner, size),
                          ),
                          SizedBox(width: m.spacing(8)),
                        ],
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                banner.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: t.p2b.copyWith(
                                  color: c.fontTitlesLabels,
                                ),
                              ),
                              Text(
                                banner.body,
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                                style: t.p2.copyWith(color: c.fontDefault),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Padding(
                padding: EdgeInsets.all(m.spacing(4)),
                child: RcIconButton(
                  icon: RcIcons.cross,
                  semanticLabel: closeLabel,
                  onPressed: onClose,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
