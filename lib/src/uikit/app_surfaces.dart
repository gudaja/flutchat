import 'dart:async';

import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/app/routes.dart';
import 'package:flutchat/src/commands/command_texts.dart';
import 'package:flutchat/src/room/panels/room_panels.dart';
import 'package:flutchat/src/session/account.dart';
import 'package:flutchat/src/uikit/uikit_cubit.dart' show UiKitActionError;
import 'package:flutchat/src/uikit/uikit_links.dart';
import 'package:flutchat/src/uikit/uikit_view_widgets.dart';
import 'package:flutchat/src/uikit/uikit_views.dart';
import 'package:flutchat/src/video_conf/video_conf_cubit.dart';
import 'package:flutchat/src/video_conf/video_conf_popups.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

/// Okna, panele i banery aplikacji oraz okienka rozmów wideo konta (UIK-03, CALL-01).
///
/// Stoi pod górnym paskiem listy pokoi: pokazuje baner aplikacji, otwiera okna aplikacji,
/// panel aplikacji kieruje do otwartego pokoju, a okienka rozmów kładzie nad ekranem.
/// Bez aplikacji i dostawcy rozmów nie zajmuje miejsca.
class AppSurfaces extends StatefulWidget {
  const AppSurfaces({
    required this.account,
    required this.selectedRid,
    super.key,
  });

  final Account account;

  /// Otwarty pokój: tam trafia panel aplikacji.
  final String? selectedRid;

  @override
  State<AppSurfaces> createState() => _AppSurfacesState();
}

class _AppSurfacesState extends State<AppSurfaces> {
  final _popups = OverlayPortalController();
  final _subscriptions = <StreamSubscription<Object?>>[];

  /// Okna już położone na ekranie: id widoku i znacznik jego trasy.
  final _shown = <String, Object>{};

  UiKitViewsCubit? get _views => widget.account.uiKitViews;
  VideoConfCubit? get _calls => widget.account.videoConf;

  @override
  void initState() {
    super.initState();
    if (_views case final views?) {
      _subscriptions
        ..add(views.stream.listen(_showModals))
        ..add(views.errors.listen(_onViewError))
        ..add(views.barOpened.listen(_onBarOpened));
    }
    if (_calls case final calls?) {
      _subscriptions
        ..add(
          calls.opens.listen((url) {
            if (mounted) unawaited(openAppLink(context, url.toString()));
          }),
        )
        ..add(calls.errors.listen(_onCallError));
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _popups.show();
      });
    }
  }

  @override
  void dispose() {
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    super.dispose();
  }

  void _showModals(UiKitViewsState state) {
    final views = _views;
    if (views == null || !mounted) return;
    // Zamknięte okno zwalnia id od razu: `modal.open` może przysłać okno o tym samym id,
    // zanim trasa poprzedniego się zakończy.
    _shown.removeWhere((id, _) => state.view(id) == null);
    for (final modal in state.modals) {
      if (_shown.containsKey(modal.id)) continue;
      final shown = _shown[modal.id] = Object();
      unawaited(
        showRcModal<void>(
          context: context,
          builder: (_) => UiKitModalView(
            account: widget.account,
            views: views,
            viewId: modal.id,
          ),
        ).whenComplete(() {
          if (identical(_shown[modal.id], shown)) _shown.remove(modal.id);
        }),
      );
    }
  }

  /// Panel aplikacji otwiera się w bieżącym pokoju; bez pokoju nie ma gdzie go pokazać.
  void _onBarOpened(String viewId) {
    final rid = widget.selectedRid;
    if (rid == null || !mounted) {
      _views?.dispose(viewId);
      return;
    }
    context.go(Routes.roomPanel(rid, RoomPanelIds.app, viewId));
  }

  void _notify(String text) {
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)
        ?.showSnackBar(SnackBar(content: Text(text)));
  }

  void _onViewError(UiKitActionError error) {
    final texts = CommandTexts(context.l10n.localeName);
    _notify(
      texts.translate(switch (error) {
        UiKitActionError.timeout => CommandTextKeys.uiKitTimeout,
        UiKitActionError.failed => CommandTextKeys.somethingWentWrong,
      }),
    );
  }

  void _onCallError(VideoConfError error) {
    final l10n = context.l10n;
    _notify(switch (error) {
      VideoConfError.noProvider => l10n.uiKitCallNoProvider,
      VideoConfError.acceptCanceled => l10n.uiKitCallCanceled,
      VideoConfError.acceptTimeout => l10n.uiKitCallAcceptFailed,
      VideoConfError.failed => l10n.uiKitCallFailed,
    });
  }

  @override
  Widget build(BuildContext context) {
    final views = _views;
    final calls = _calls;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (calls != null)
          OverlayPortal(
            controller: _popups,
            overlayChildBuilder: (_) =>
                VideoConfPopups(account: widget.account, calls: calls),
            child: const SizedBox.shrink(),
          ),
        if (views != null)
          UiKitBannerRegion(account: widget.account, views: views),
      ],
    );
  }
}
