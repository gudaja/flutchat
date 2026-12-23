import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/src/components/rc_icon_button.dart';
import 'package:rc_ui/src/theme/contrast.dart';
import 'package:rc_ui/src/theme/generated/rc_colors.g.dart';
import 'package:rc_ui/src/theme/generated/rc_icons.g.dart';
import 'package:rc_ui/src/theme/rc_metrics.dart';
import 'package:rc_ui/src/theme/rc_typography.dart';

/// Znak aplikacji nad treścią okna i panelu: jej ikona i podpis (np. „Okno aplikacji”),
/// żeby okno aplikacji nie udawało okna programu.
class RcUiKitAppMark extends StatelessWidget {
  const RcUiKitAppMark({required this.label, this.icon, super.key});

  final String label;

  /// Ikona aplikacji z serwera; bez niej ogólna ikona.
  final ImageProvider? icon;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final image = icon;
    final fallback = Icon(RcIcons.cube, size: m.iconSize, color: c.fontHint);
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: m.spacing(8),
      children: [
        ExcludeSemantics(
          child: SizedBox.square(
            dimension: m.iconSize,
            child: image == null
                ? fallback
                : ClipRRect(
                    borderRadius: BorderRadius.circular(m.radiusMedium),
                    child: Image(
                      image: image,
                      fit: BoxFit.cover,
                      errorBuilder: (context, error, stack) => fallback,
                    ),
                  ),
          ),
        ),
        Flexible(
          child: Text(label, style: t.c1.copyWith(color: c.fontHint)),
        ),
      ],
    );
  }
}

/// Rodzaj banera (`variant` widoku banera).
enum RcBannerVariant {
  neutral,
  info,
  success,
  warning,
  danger;

  static RcBannerVariant fromName(String? name) => values.firstWhere(
    (v) => v.name == name,
    orElse: () => RcBannerVariant.neutral,
  );
}

/// Baner aplikacji (`Banner` fuselage w `BannerRegion`): pas na całą szerokość nad treścią
/// z ikoną, tytułem, treścią i zamknięciem.
class RcUiKitBanner extends StatelessWidget {
  const RcUiKitBanner({
    required this.child,
    required this.closeLabel,
    required this.onClose,
    this.title,
    this.mark,
    this.variant = RcBannerVariant.neutral,
    super.key,
  });

  final String? title;

  /// Znak aplikacji ([RcUiKitAppMark]) nad treścią.
  final Widget? mark;
  final Widget child;
  final RcBannerVariant variant;
  final String closeLabel;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    var (background, font) = switch (variant) {
      RcBannerVariant.neutral => (c.surfaceTint, c.fontDefault),
      RcBannerVariant.info => (c.statusBackgroundInfo, c.statusFontOnInfo),
      RcBannerVariant.success => (
        c.statusBackgroundSuccess,
        c.statusFontOnSuccess,
      ),
      RcBannerVariant.warning => (
        c.statusBackgroundWarning,
        c.statusFontOnWarning,
      ),
      RcBannerVariant.danger => (
        c.statusBackgroundDanger,
        c.statusFontOnDanger,
      ),
    };
    // Para tła i tekstu statusu bez kontrastu AA (w ciemnych paletach poniżej 2,1, success
    // w jasnej 3,81): baner zostaje na neutralnym tle, a wariant znaczy pasek w kolorze statusu.
    final readable =
        contrastRatio(font, background) >= RcContrastKind.text.threshold;
    final accent = readable ? null : font;
    if (!readable) (background, font) = (c.surfaceTint, c.fontDefault);
    final heading = title;
    return Semantics(
      container: true,
      liveRegion: true,
      explicitChildNodes: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: background,
          border: BorderDirectional(
            start: accent == null
                ? BorderSide.none
                : BorderSide(color: accent, width: m.borderExtraLarge),
            bottom: BorderSide(
              color: c.strokeExtraLight,
              width: m.borderDefault,
            ),
          ),
        ),
        child: Padding(
          padding: EdgeInsetsDirectional.fromSTEB(
            m.roomHeaderPaddingH,
            m.spacing(12),
            m.spacing(12),
            m.spacing(12),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: m.spacing(16),
            children: [
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: m.spacing(8),
                  children: [
                    ?mark,
                    if (heading != null && heading.isNotEmpty)
                      Semantics(
                        header: true,
                        child: Text(
                          heading,
                          style: t.p2b.copyWith(color: font),
                        ),
                      ),
                    DefaultTextStyle.merge(
                      style: t.p2.copyWith(color: font),
                      child: child,
                    ),
                  ],
                ),
              ),
              RcIconButton(
                icon: RcIcons.cross,
                semanticLabel: closeLabel,
                onPressed: onClose,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
