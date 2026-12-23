import 'dart:async';

import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/room/content/content_env.dart';
import 'package:flutchat/src/room/content/message_parts.dart';
import 'package:flutchat/src/room/content/uikit_content.dart';
import 'package:flutchat/src/session/account.dart';
import 'package:flutchat/src/uikit/uikit_links.dart';
import 'package:flutchat/src/uikit/uikit_views.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

/// Znak aplikacji nad treścią okna, panelu i banera: ikona aplikacji i podpis „Od
/// aplikacji”, żeby aplikacja nie mogła udawać okna samego programu.
Widget uiKitAppMark(BuildContext context, Account account, String appId) =>
    RcUiKitAppMark(
      label: context.l10n.uiKitFromApp,
      icon: isValidUiKitAppId(appId)
          ? account.media.attachmentImage('/api/apps/$appId/icon')
          : null,
    );

/// Bloki widoku [viewId] z formularzem: wartości i błędy pól z [UiKitViewsCubit], akcje
/// z potwierdzeniem `confirm`, adresy przycisków przez [openAppLink].
class UiKitViewBlocks extends StatelessWidget {
  const UiKitViewBlocks({
    required this.account,
    required this.views,
    required this.viewId,
    this.rid,
    super.key,
  });

  final Account account;
  final UiKitViewsCubit views;
  final String viewId;

  /// Pokój panelu (`rid` w akcjach panelu bocznego).
  final String? rid;

  Future<void> _action(
    BuildContext context,
    UiKitElement element,
    Object? value,
  ) async {
    if (element.confirm case final confirm?) {
      if (!await uiKitConfirmed(context, confirm) || !context.mounted) return;
    }
    // Adres przycisku albo opcji menu otwiera klient; akcja i tak idzie do aplikacji.
    final url = switch (element) {
      UiKitButton(:final url) => url,
      UiKitOverflow(:final options) =>
        options.where((o) => o.value == value).firstOrNull?.url,
      _ => null,
    };
    if (url != null) unawaited(openAppLink(context, url.toString()));
    await views.action(viewId, element, value: value, rid: rid);
  }

  @override
  Widget build(BuildContext context) =>
      BlocBuilder<UiKitViewsCubit, UiKitViewsState>(
        bloc: views,
        buildWhen: (previous, current) =>
            previous.busy != current.busy ||
            previous.view(viewId) != current.view(viewId),
        builder: (context, state) {
          final open = state.view(viewId);
          if (open == null) return const SizedBox.shrink();
          final env = ContentEnv(
            account: account,
            useRealName: false,
            actions: MessagePartsActions(
              onReaction: (_, _) {},
              onLink: (url, label) =>
                  unawaited(openAppLink(context, url, label: label)),
              onUserMention: (_) {},
              onRoomMention: (_) {},
            ),
          );
          return RcUiKitBlocks(
            blocks: open.view.blocks,
            scope: uiKitScope(
              context,
              env,
              busy: state.busy,
              onAction: (element, value) =>
                  unawaited(_action(context, element, value)),
              valueOf: (element) => open.values[element.actionId]?.value,
              onChanged: (element, value) =>
                  views.setValue(viewId, element, value),
              onSubmit: () => unawaited(views.submit(viewId, rid: rid)),
              errors: open.errors,
            ),
          );
        },
      );
}

/// Przycisk `submit` albo `close` widoku w stylu z widoku.
RcButton uiKitViewButton(
  BuildContext context,
  UiKitButton button, {
  required VoidCallback? onPressed,
  RcButtonVariant fallback = RcButtonVariant.primary,
}) => RcButton(
  variant: switch (button.style) {
    UiKitButtonStyle.primary => RcButtonVariant.primary,
    UiKitButtonStyle.danger => RcButtonVariant.danger,
    UiKitButtonStyle.success => RcButtonVariant.success,
    UiKitButtonStyle.secondary => RcButtonVariant.secondary,
    _ => fallback,
  },
  onPressed: onPressed,
  child: Text(uiKitPlainText(context, button.text)),
);

/// Okno aplikacji (`UiKitModal`): zamknięcie krzyżykiem, Esc i tłem wysyła `viewClosed`,
/// a okno znika, gdy widok zniknie z [UiKitViewsCubit] (odpowiedź aplikacji albo
/// `notifyOnClose: false`).
class UiKitModalView extends StatelessWidget {
  const UiKitModalView({
    required this.account,
    required this.views,
    required this.viewId,
    super.key,
  });

  final Account account;
  final UiKitViewsCubit views;
  final String viewId;

  void _remove(BuildContext context) {
    final route = ModalRoute.of(context);
    if (route != null && route.isActive) {
      Navigator.of(context).removeRoute(route);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return BlocConsumer<UiKitViewsCubit, UiKitViewsState>(
      bloc: views,
      listenWhen: (previous, current) => current.view(viewId) == null,
      listener: (context, _) => _remove(context),
      buildWhen: (previous, current) =>
          previous.busy != current.busy ||
          !identical(previous.view(viewId)?.view, current.view(viewId)?.view),
      builder: (context, state) {
        final open = state.view(viewId);
        if (open == null) return const SizedBox.shrink();
        final view = open.view;
        final title = view.title;
        final m = RcMetrics.of(context);
        return PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) unawaited(views.closeView(viewId));
          },
          child: RcModal(
            title: title == null ? '' : uiKitPlainText(context, title),
            closeLabel: l10n.close,
            onClose: () => unawaited(views.closeView(viewId)),
            actions: [
              if (view.close case final close?)
                uiKitViewButton(
                  context,
                  close,
                  fallback: RcButtonVariant.secondary,
                  onPressed: () =>
                      unawaited(views.closeView(viewId, cleared: false)),
                ),
              if (view.submit case final submit?)
                uiKitViewButton(
                  context,
                  submit,
                  onPressed: state.busy || view.submitDisabled
                      ? null
                      : () => unawaited(views.submit(viewId)),
                ),
            ],
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: m.spacing(16),
              children: [
                uiKitAppMark(context, account, view.appId),
                UiKitViewBlocks(account: account, views: views, viewId: viewId),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Panel boczny aplikacji (`UiKitContextualBar`): wysłanie, anulowanie i zamknięcie od
/// razu zamykają panel, a aplikacja dostaje `viewSubmit` albo `viewClosed` z `rid`.
class UiKitAppPanel extends StatelessWidget {
  const UiKitAppPanel({
    required this.account,
    required this.viewId,
    required this.rid,
    required this.close,
    super.key,
  });

  final Account account;
  final String? viewId;
  final String rid;
  final VoidCallback close;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final views = account.uiKitViews;
    final id = viewId;
    if (views == null || id == null || views.state.view(id) == null) {
      // Adres panelu bez widoku (np. po ponownym uruchomieniu): nic do pokazania.
      WidgetsBinding.instance.addPostFrameCallback((_) => close());
      return const SizedBox.shrink();
    }
    return BlocConsumer<UiKitViewsCubit, UiKitViewsState>(
      bloc: views,
      listenWhen: (previous, current) =>
          previous.view(id) != null && current.view(id) == null,
      listener: (context, _) => close(),
      buildWhen: (previous, current) =>
          previous.busy != current.busy ||
          !identical(previous.view(id)?.view, current.view(id)?.view),
      builder: (context, state) {
        final open = state.view(id);
        if (open == null) return const SizedBox.shrink();
        final view = open.view;
        final title = view.title;
        final m = RcMetrics.of(context);
        void closed({required bool cleared}) {
          unawaited(views.closeView(id, cleared: cleared, rid: rid));
          close();
        }

        final submit = view.submit;
        final cancel = view.close;
        return RcContextualBar(
          title: title == null
              ? l10n.uiKitAppPanel
              : uiKitPlainText(context, title),
          icon: RcIcons.cube,
          closeLabel: l10n.close,
          onClose: () => closed(cleared: true),
          footer: submit == null && cancel == null
              ? null
              : Wrap(
                  alignment: WrapAlignment.end,
                  spacing: m.spacing(8),
                  runSpacing: m.spacing(8),
                  children: [
                    if (cancel != null)
                      uiKitViewButton(
                        context,
                        cancel,
                        fallback: RcButtonVariant.secondary,
                        onPressed: () => closed(cleared: false),
                      ),
                    if (submit != null)
                      uiKitViewButton(
                        context,
                        submit,
                        onPressed: state.busy || view.submitDisabled
                            ? null
                            : () {
                                unawaited(views.submit(id, rid: rid));
                                close();
                              },
                      ),
                  ],
                ),
          child: SingleChildScrollView(
            padding: EdgeInsets.all(m.spacing(24)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: m.spacing(16),
              children: [
                uiKitAppMark(context, account, view.appId),
                UiKitViewBlocks(
                  account: account,
                  views: views,
                  viewId: id,
                  rid: rid,
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Baner aplikacji pod górnym paskiem (`BannerRegion` web): widać pierwszy z kolejki.
/// Zamknięcie wysyła `viewClosed`; baner nie bierze fokusu.
class UiKitBannerRegion extends StatelessWidget {
  const UiKitBannerRegion({
    required this.account,
    required this.views,
    super.key,
  });

  final Account account;
  final UiKitViewsCubit views;

  @override
  Widget build(BuildContext context) =>
      BlocBuilder<UiKitViewsCubit, UiKitViewsState>(
        bloc: views,
        buildWhen: (previous, current) =>
            previous.banner?.id != current.banner?.id ||
            !identical(previous.banner?.view, current.banner?.view),
        builder: (context, state) {
          final banner = state.banner;
          if (banner == null) return const SizedBox.shrink();
          final view = banner.view;
          final title = view.title;
          return RcUiKitBanner(
            title: title == null ? null : uiKitPlainText(context, title),
            mark: uiKitAppMark(context, account, view.appId),
            variant: RcBannerVariant.fromName(view.variant),
            closeLabel: context.l10n.close,
            onClose: () => unawaited(views.closeView(banner.id)),
            child: UiKitViewBlocks(
              account: account,
              views: views,
              viewId: banner.id,
            ),
          );
        },
      );
}
