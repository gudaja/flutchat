import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/preview/document/document_blocks.dart';
import 'package:flutchat/src/preview/document/document_model.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

// Ikony w jednym miejscu: później może je zastąpić font ikon Rocket.Chat.
abstract final class _Icons {
  static const chart = RcIcons.arrowRise;
  static const embedded = RcIcons.file;
  static const media = RcIcons.play;
  static const hidden = RcIcons.eyeOff;
}

/// Początek slajdu: kreska oddzielająca, „Slajd N z M” i oznaczenie ukrytego slajdu.
/// Bez tytułu ten wiersz jest nagłówkiem slajdu dla czytnika ekranu.
class SlideHeaderView extends StatelessWidget {
  const SlideHeaderView({required this.slide, required this.total, super.key});

  final DocSlide slide;
  final int total;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final label = l10n.presentationSlideOf(slide.number, total);
    final first = slide.number == 1;
    return SelectionContainer.disabled(
      child: Padding(
        padding: EdgeInsets.only(top: first ? 0 : m.spacing(24)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: m.spacing(8),
          children: [
            if (!first) const ExcludeSemantics(child: RcDivider()),
            Semantics(
              container: true,
              header: !slide.titled,
              label: slide.hidden
                  ? l10n.presentationSlideHiddenLabel(label)
                  : label,
              excludeSemantics: true,
              child: Wrap(
                spacing: m.spacing(8),
                runSpacing: m.spacing(4),
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    label,
                    style: (slide.titled ? t.c1 : t.p1b).copyWith(
                      color: slide.titled
                          ? c.fontSecondaryInfo
                          : c.fontTitlesLabels,
                    ),
                  ),
                  if (slide.hidden)
                    Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: m.spacing(6),
                        vertical: m.spacing(2),
                      ),
                      decoration: BoxDecoration(
                        color: c.surfaceTint,
                        border: Border.all(
                          color: c.strokeLight,
                          width: m.borderDefault,
                        ),
                        borderRadius: BorderRadius.circular(m.radiusSmall),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        spacing: m.spacing(4),
                        children: [
                          Icon(
                            _Icons.hidden,
                            size: m.iconSizeSmall,
                            color: c.fontSecondaryInfo,
                          ),
                          Text(
                            l10n.presentationSlideHidden,
                            style: t.c1.copyWith(color: c.fontSecondaryInfo),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Notatki prelegenta: tło i nagłówek „Notatki prelegenta” oddzielają je od slajdu.
/// Dalszy ciąg długich notatek (osobny blok) nie powtarza nagłówka.
class SpeakerNotesView extends StatelessWidget {
  const SpeakerNotesView({
    required this.notes,
    required this.context,
    required this.marks,
    super.key,
  });

  final DocSpeakerNotes notes;
  final DocBlockContext context;
  final List<DocMark> marks;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final small = t.p2.copyWith(color: c.fontDefault);
    final continued = notes.continued;
    return Padding(
      padding: EdgeInsets.only(top: continued ? 0 : m.spacing(8)),
      child: Container(
        padding: EdgeInsets.all(m.spacing(12)),
        decoration: BoxDecoration(
          color: c.surfaceTint,
          border: BorderDirectional(
            start: BorderSide(color: c.strokeMedium, width: m.borderLarge),
          ),
          borderRadius: BorderRadius.circular(m.radiusSmall),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: m.spacing(4),
          children: [
            if (!continued)
              SelectionContainer.disabled(
                // Osobny węzeł: inaczej nagłówek wchłania tekst notatek.
                child: Semantics(
                  container: true,
                  header: true,
                  child: Text(
                    l10n.presentationSpeakerNotes,
                    style: t.p2b.copyWith(color: c.fontTitlesLabels),
                  ),
                ),
              ),
            DocSelectionGroup(
              separator: '\n',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var p = 0; p < notes.blocks.length; p++)
                    DocParagraphView(
                      paragraph: notes.blocks[p],
                      base: small,
                      context: this.context,
                      marks: marks,
                      paragraphIndex: p,
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Ramka zamiast treści, której podgląd nie rysuje (wykres bez danych, obiekt
/// osadzony, film), albo podpis wykresu nad tabelą jego danych.
class DocFrameView extends StatelessWidget {
  const DocFrameView({required this.frame, super.key});

  final DocFrame frame;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final title = frame.title;
    final icon = switch (frame.kind) {
      DocFrameKind.chart => _Icons.chart,
      DocFrameKind.embedded => _Icons.embedded,
      DocFrameKind.media => _Icons.media,
    };
    if (frame.kind == DocFrameKind.chart && frame.hasData) {
      return Padding(
        padding: EdgeInsets.only(top: m.spacing(8)),
        child: Row(
          spacing: m.spacing(6),
          children: [
            ExcludeSemantics(
              child: Icon(icon, size: m.iconSizeSmall, color: c.fontDefault),
            ),
            Expanded(
              child: Text(
                title.isEmpty
                    ? l10n.presentationChart
                    : l10n.presentationChartTitled(title),
                style: t.p2b.copyWith(color: c.fontDefault),
              ),
            ),
          ],
        ),
      );
    }
    final untitled = title.trim().isEmpty;
    final text = switch (frame.kind) {
      DocFrameKind.chart =>
        untitled
            ? l10n.presentationChartNoDataUntitled
            : l10n.presentationChartNoData(title),
      DocFrameKind.embedded =>
        untitled
            ? l10n.presentationEmbeddedUntitled
            : l10n.presentationEmbedded(title),
      DocFrameKind.media =>
        untitled
            ? l10n.presentationMediaUntitled
            : l10n.presentationMedia(title),
    };
    return Padding(
      padding: EdgeInsets.symmetric(vertical: m.spacing(4)),
      child: Container(
        padding: EdgeInsets.all(m.spacing(12)),
        decoration: BoxDecoration(
          border: Border.all(color: c.strokeLight, width: m.borderDefault),
          borderRadius: BorderRadius.circular(m.radiusMedium),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: m.spacing(8),
          children: [
            ExcludeSemantics(
              child: Icon(
                icon,
                size: m.iconSizeSmall,
                color: c.fontSecondaryInfo,
              ),
            ),
            Expanded(
              child: Text(
                text,
                style: t.p2.copyWith(color: c.fontSecondaryInfo),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
