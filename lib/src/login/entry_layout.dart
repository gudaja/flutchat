import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/app/widgets.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

/// Wspólny układ ekranów wejścia (wybór serwera, logowanie) jak w oryginale (zrzuty 01):
/// znak aplikacji, nagłówek i karta z formularzem na środku jasnego tła.
class EntryLayout extends StatelessWidget {
  const EntryLayout({required this.card, this.header = const [], super.key});

  /// Elementy nad kartą, pod znakiem aplikacji (np. nazwa serwera i ostrzeżenia).
  final List<Widget> header;
  final Widget card;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final gap = SizedBox(height: m.spacing(24));
    return Scaffold(
      backgroundColor: c.surfaceTint,
      body: Column(
        children: [
          const SessionNotices(),
          Expanded(
            child: SafeArea(
              child: Center(
                child: SingleChildScrollView(
                  padding: EdgeInsets.all(m.modalMarginNarrow),
                  child: ConstrainedBox(
                    // Karta tak szeroka jak okno modalne (574 w oryginale przy 1400).
                    constraints: BoxConstraints(
                      maxWidth: m.modalWidth - 2 * m.modalMarginNarrow,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const _Brand(),
                        gap,
                        for (final widget in header) ...[widget, gap],
                        // Karta unosi się nad tłem jak w oryginale (elevation-1).
                        DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(m.radiusMedium),
                            boxShadow: RcShadows.of(context).elevation1,
                          ),
                          child: card,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Znak aplikacji zamiast logo oryginału (specyfikacja §1.1).
class _Brand extends StatelessWidget {
  const _Brand();

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(RcIcons.balloonText, size: m.iconSize, color: c.fontInfo),
        SizedBox(width: m.spacing(4)),
        Flexible(
          child: Text(
            context.l10n.appTitle,
            style: t.h4.copyWith(color: c.fontInfo),
          ),
        ),
      ],
    );
  }
}

/// Rodzaj komunikatu na ekranie wejścia.
enum EntryNoticeKind { warning, error, info }

/// Komunikat nad formularzem albo w nim: ostrzeżenie w ramce koloru ostrzeżeń
/// albo błąd czerwonym tekstem. Czytnik ekranu odczytuje go od razu po pojawieniu się.
class EntryNotice extends StatelessWidget {
  const EntryNotice(this.text, {required this.kind, super.key});

  final String text;
  final EntryNoticeKind kind;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final warning = kind == EntryNoticeKind.warning;
    final (icon, iconColor, textColor) = switch (kind) {
      EntryNoticeKind.warning => (
        RcIcons.warning,
        c.statusFontOnWarning,
        c.statusFontOnWarning2,
      ),
      EntryNoticeKind.error => (
        RcIcons.errorCircle,
        c.fontDanger,
        c.fontDanger,
      ),
      EntryNoticeKind.info => (
        RcIcons.info,
        c.fontSecondaryInfo,
        c.fontSecondaryInfo,
      ),
    };
    final content = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: m.iconSize, color: iconColor),
        SizedBox(width: m.spacing(8)),
        Expanded(
          child: Text(text, style: t.p2.copyWith(color: textColor)),
        ),
      ],
    );
    return Semantics(
      liveRegion: true,
      container: true,
      child: warning
          ? Container(
              padding: EdgeInsets.all(m.spacing(16)),
              decoration: BoxDecoration(
                color: c.statusBackgroundWarning2,
                borderRadius: BorderRadius.circular(m.radiusMedium),
                border: Border.all(
                  color: c.statusFontOnWarning,
                  width: m.borderDefault,
                ),
              ),
              child: content,
            )
          : content,
    );
  }
}

/// Przyciski pod formularzem: główny na początku, pozostałe za nim; na wąskim ekranie
/// albo przy dużym tekście przechodzą do kolejnych linii.
class EntryButtons extends StatelessWidget {
  const EntryButtons({required this.children, super.key});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final m = RcMetrics.of(context);
    return Wrap(
      spacing: m.modalButtonGap,
      runSpacing: m.modalButtonGap,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: children,
    );
  }
}

/// Link tekstowy ekranów wejścia („Nie pamiętasz hasła?”, „Załóż konto”): kolor linków
/// z motywu, podkreślenie pod myszą i przy fokusie z klawiatury, Enter i Spacja go otwierają.
class EntryLink extends StatelessWidget {
  const EntryLink({
    required this.text,
    required this.onPressed,
    this.focusNode,
    super.key,
  });

  final String text;

  /// Null wyłącza link (np. w czasie logowania).
  final VoidCallback? onPressed;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    return Semantics(
      link: true,
      child: RcTapTarget(
        onTap: onPressed,
        button: false,
        focusNode: focusNode,
        builder: (context, state) {
          final highlight = state.enabled && (state.hovered || state.focused);
          return DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(m.radiusSmall),
              border: Border.all(
                // Ramka zawsze zajmuje miejsce, a widać ją tylko przy fokusie.
                color: state.focused
                    ? c.strokeHighlight
                    : c.strokeHighlight.withValues(alpha: 0),
                width: m.borderDefault,
              ),
            ),
            child: Text(
              text,
              style: t.p2m.copyWith(
                color: state.enabled ? c.fontInfo : c.fontDisabled,
                decoration: highlight ? TextDecoration.underline : null,
                decorationColor: c.fontInfo,
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Pozioma linia z tekstem pośrodku („lub”) między formularzem a innymi metodami.
class EntryDivider extends StatelessWidget {
  const EntryDivider(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    return Row(
      children: [
        const Expanded(child: RcDivider()),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: m.spacing(8)),
          child: Text(text, style: t.c1.copyWith(color: c.fontSecondaryInfo)),
        ),
        const Expanded(child: RcDivider()),
      ],
    );
  }
}

/// Wskaźnik postępu z opisem dla czytnika ekranu i tekstem obok.
class EntryProgress extends StatelessWidget {
  const EntryProgress(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    return Semantics(
      container: true,
      liveRegion: true,
      label: text,
      excludeSemantics: true,
      child: Row(
        children: [
          SizedBox.square(
            dimension: m.iconSize,
            child: RcLoadingIndicator(
              label: text,
              strokeWidth: m.borderMedium,
              color: c.fontInfo,
            ),
          ),
          SizedBox(width: m.spacing(8)),
          Expanded(
            child: Text(text, style: t.p2.copyWith(color: c.fontDefault)),
          ),
        ],
      ),
    );
  }
}
