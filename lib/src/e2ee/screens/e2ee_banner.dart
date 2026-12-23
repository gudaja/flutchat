import 'dart:async';

import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/e2ee/e2ee_cubit.dart';
import 'package:flutchat/src/e2ee/screens/e2ee_dialogs.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_e2ee/rc_e2ee.dart';
import 'package:rc_ui/rc_ui.dart';

/// Rodzaj banera: kolory tła i tekstu ze statusów motywu.
enum E2eeBannerKind { info, warning, danger }

/// Baner szyfrowania nad listą pokoi, jak baner `e2e` oryginału:
/// - „Zapisz nowe hasło szyfrowania” ([E2eState.savePassword]) otwiera okno z hasłem;
/// - „Podaj hasło szyfrowania” ([E2eState.enterPassword], po złym haśle z innym opisem)
///   otwiera okno hasła;
/// - błąd startu ([E2eState.error]) z „Spróbuj ponownie”;
/// - gdy szyfrowanie działa, ale klucze są tylko w pamięci (brak systemowego magazynu
///   haseł): ostrzeżenie, które można ukryć do końca działania programu.
///
/// Pozostałe stany (start, wczytywanie, serwer bez E2EE, gotowe) nie pokazują niczego.
class E2eeBanner extends StatefulWidget {
  const E2eeBanner({required this.cubit, super.key});

  /// Null: konto bez E2EE.
  final E2eeCubit? cubit;

  @override
  State<E2eeBanner> createState() => _E2eeBannerState();
}

class _E2eeBannerState extends State<E2eeBanner> {
  bool _memoryDismissed = false;

  @override
  Widget build(BuildContext context) {
    final cubit = widget.cubit;
    if (cubit == null) return const SizedBox.shrink();
    final l10n = context.l10n;
    return BlocBuilder<E2eeCubit, E2eeStatus>(
      bloc: cubit,
      builder: (context, status) => switch (status.state) {
        E2eState.savePassword => E2eeBannerBar(
          kind: E2eeBannerKind.info,
          title: l10n.e2eeBannerSaveTitle,
          body: l10n.e2eeBannerSaveBody,
          onTap: () => unawaited(showSaveE2eePasswordDialog(context, cubit)),
        ),
        E2eState.enterPassword => E2eeBannerBar(
          kind: E2eeBannerKind.danger,
          title: l10n.e2eeBannerEnterTitle,
          body: status.failure == E2eeFailure.wrongPassword
              ? l10n.e2eeBannerWrongBody
              : l10n.e2eeBannerEnterBody,
          onTap: () => unawaited(showEnterE2eePasswordDialog(context, cubit)),
        ),
        E2eState.error => E2eeBannerBar(
          kind: E2eeBannerKind.danger,
          title: l10n.e2eeBannerError,
          action: (l10n.retry, status.busy ? null : cubit.retry),
        ),
        E2eState.ready when !status.keysPersistent && !_memoryDismissed =>
          E2eeBannerBar(
            kind: E2eeBannerKind.warning,
            title: l10n.e2eeBannerMemoryOnly,
            onClose: () => setState(() => _memoryDismissed = true),
          ),
        _ => const SizedBox.shrink(),
      },
    );
  }
}

/// Pasek banera: ikona klucza, tytuł, opis i przycisk albo zamknięcie. Z [onTap] cały pasek
/// jest jednym przyciskiem (Tab, Enter, czytnik ekranu czyta tytuł i opis).
class E2eeBannerBar extends StatefulWidget {
  const E2eeBannerBar({
    required this.kind,
    required this.title,
    this.body,
    this.onTap,
    this.action,
    this.onClose,
    super.key,
  });

  final E2eeBannerKind kind;
  final String title;
  final String? body;
  final VoidCallback? onTap;

  /// Przycisk po prawej: etykieta i akcja (null: wyłączony, np. w trakcie).
  final (String, Future<void> Function()?)? action;
  final VoidCallback? onClose;

  @override
  State<E2eeBannerBar> createState() => _E2eeBannerBarState();
}

class _E2eeBannerBarState extends State<E2eeBannerBar> {
  bool _collapsed = false;

  @override
  Widget build(BuildContext context) {
    final E2eeBannerBar(:kind, :title, :onTap, :action, :onClose) = widget;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final (background, font) = switch (kind) {
      E2eeBannerKind.info => (c.statusBackgroundInfo, c.statusFontOnInfo),
      E2eeBannerKind.warning => (
        c.statusBackgroundWarning,
        c.statusFontOnWarning,
      ),
      E2eeBannerKind.danger => (c.statusBackgroundDanger, c.statusFontOnDanger),
    };
    // W ciemnych motywach kolorowy tekst ginie na jasnym tle statusu (jak ogłoszenie pokoju).
    final color =
        contrastRatio(font, background) < RcContrastKind.text.threshold
        ? c.fontPureBlack
        : font;
    // Duży tekst w wąskim oknie (np. 200% przy 320 px): opis da się zwinąć, a pasek
    // przewija się w trzeciej części okna, zamiast zasłaniać listę pokoi (NAP-41).
    final media = MediaQuery.of(context);
    final compact =
        widget.body != null &&
        (media.textScaler.scale(1) >= 1.5 || media.size.width < 360);
    final text = compact && _collapsed ? null : widget.body;
    final content = Row(
      children: [
        Icon(RcIcons.key, size: m.iconSize, color: color),
        SizedBox(width: m.spacing(8)),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              // Zwinięty: tytuł w dwóch wierszach; całość czyta czytnik z etykiety.
              Text(
                title,
                maxLines: compact && _collapsed ? 2 : null,
                overflow: compact && _collapsed ? TextOverflow.ellipsis : null,
                style: t.p2b.copyWith(color: color),
              ),
              if (text != null) Text(text, style: t.c1.copyWith(color: color)),
            ],
          ),
        ),
        if (action case (final label, final run)) ...[
          SizedBox(width: m.spacing(8)),
          RcButton(
            variant: RcButtonVariant.secondary,
            size: RcButtonSize.small,
            onPressed: run == null ? null : () => unawaited(run()),
            child: Text(label),
          ),
        ],
        if (onClose case final close?) ...[
          SizedBox(width: m.spacing(8)),
          RcIconButton(
            icon: RcIcons.cross,
            size: RcIconButtonSize.small,
            semanticLabel: context.l10n.e2eeBannerDismiss,
            onPressed: close,
          ),
        ],
      ],
    );
    Widget box(bool focused) => Container(
      constraints: BoxConstraints(minHeight: m.contextPanelHeaderHeight),
      padding: EdgeInsets.symmetric(
        horizontal: m.roomHeaderPaddingH,
        vertical: m.spacing(8),
      ),
      decoration: BoxDecoration(
        color: background,
        border: focused
            ? Border.all(color: c.strokeHighlight, width: m.borderDefault)
            : null,
      ),
      child: content,
    );
    final tap = onTap;
    if (tap == null) {
      return Semantics(container: true, liveRegion: true, child: box(false));
    }
    final bar = RcTapTarget(
      onTap: tap,
      semanticLabel: [title, ?text].join('. '),
      builder: (context, state) => ExcludeSemantics(child: box(state.focused)),
    );
    if (!compact) {
      return Semantics(container: true, liveRegion: true, child: bar);
    }
    final l10n = context.l10n;
    return Semantics(
      container: true,
      liveRegion: true,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: media.size.height / 3),
        child: ColoredBox(
          color: background,
          child: SingleChildScrollView(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: bar),
                Padding(
                  padding: EdgeInsetsDirectional.only(
                    top: m.spacing(8),
                    end: m.spacing(8),
                  ),
                  child: RcIconButton(
                    icon: _collapsed ? RcIcons.chevronDown : RcIcons.chevronUp,
                    size: RcIconButtonSize.small,
                    semanticLabel: _collapsed
                        ? l10n.contentExpand
                        : l10n.contentCollapse,
                    onPressed: () => setState(() => _collapsed = !_collapsed),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
