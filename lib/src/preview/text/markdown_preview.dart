import 'dart:async';

import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/media/account_media.dart';
import 'package:flutchat/src/preview/preview_formats.dart';
import 'package:flutchat/src/preview/text/text_preview.dart';
import 'package:flutchat/src/preview/text/text_work.dart';
import 'package:flutchat/src/room/content/code_highlight.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/md.dart';
import 'package:rc_ui/rc_ui.dart';

// Ikony w jednym miejscu: później może je zastąpić font ikon Rocket.Chat.
abstract final class _Icons {
  static const image = RcIcons.image;
}

/// Największy plik Markdown pokazany jako sformatowany tekst; większy tylko jako źródło.
const maxFormattedMarkdownBytes = 1 << 20;

/// Najdłuższy blok kodu dokumentu kolorowany przy rysowaniu (w wątku interfejsu), jak
/// domyślnie najdłuższa wiadomość serwera. Wiadomość ogranicza serwer, a dokument może mieć
/// wiele bloków po [maxHighlightedCode] znaków, na których niektóre gramatyki liczą się
/// w czasie kwadratowym (blok INI 18 KB to około 9 s bez odpowiedzi aplikacji). Dłuższy
/// blok zostaje zwykłym tekstem.
const maxDocumentHighlightedCode = 5000;

TextSpan _highlightDocumentCode(
  String code,
  String? language,
  RcCodeColors colors,
  TextStyle style,
) => code.length > maxDocumentHighlightedCode
    ? rcPlainCodeHighlighter(code, language, colors, style)
    : CodeHighlighting.highlight(code, language, colors, style);

/// Markdown: domyślnie sformatowany rysownikiem wiadomości, z przełącznikiem na źródło.
final class MarkdownPreviewFormat extends PreviewFormat {
  const MarkdownPreviewFormat();

  static const extensions = {'md', 'markdown', 'mdown', 'mkd', 'mkdn'};

  @override
  bool matches(String extension, String? mimeType) =>
      extensions.contains(extension) ||
      (extension.isEmpty && mimeType == 'text/markdown');

  @override
  int get maxBytes => maxTextPreviewBytes;

  @override
  bool accepts(Uint8List bytes) => binarySignature(bytes) == null;

  @override
  Widget build(BuildContext context, PreviewContent content) =>
      MarkdownPreview(content: content);
}

/// Plik Markdown: sformatowany (nagłówki, listy, zadania, cytaty, kod, tabele, linki) albo
/// źródło. HTML zostaje tekstem, obrazy z adresów pokazuje dopiero przycisk.
class MarkdownPreview extends StatefulWidget {
  const MarkdownPreview({required this.content, super.key});

  final PreviewContent content;

  @override
  State<MarkdownPreview> createState() => _MarkdownPreviewState();
}

class _MarkdownPreviewState extends State<MarkdownPreview> {
  late bool _source = widget.content.bytes.length > maxFormattedMarkdownBytes;
  List<MdBlock>? _blocks;
  bool _failed = false;

  bool get _tooLarge => widget.content.bytes.length > maxFormattedMarkdownBytes;

  @override
  void initState() {
    super.initState();
    if (!_source) unawaited(_parse());
  }

  Future<void> _parse() async {
    try {
      final blocks = await TextWork.markdown(widget.content.bytes);
      if (mounted) setState(() => _blocks = blocks);
    } on Object {
      if (mounted) setState(() => _failed = true);
    }
    unawaited(
      CodeHighlighting.load().then((_) {
        if (mounted) setState(() {});
      }, onError: (Object _) {}),
    );
  }

  void _setSource(bool source) {
    setState(() => _source = source);
    if (!source && _blocks == null && !_failed) unawaited(_parse());
  }

  Widget _switch(BuildContext context) {
    final l10n = context.l10n;
    final m = RcMetrics.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: m.spacing(4),
      children: [
        RcButton(
          variant: _source
              ? RcButtonVariant.secondary
              : RcButtonVariant.primary,
          size: RcButtonSize.small,
          onPressed: _tooLarge ? null : () => _setSource(false),
          child: Text(l10n.previewFormatted),
        ),
        RcButton(
          variant: _source
              ? RcButtonVariant.primary
              : RcButtonVariant.secondary,
          size: RcButtonSize.small,
          onPressed: () => _setSource(true),
          child: Text(l10n.previewSource),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    if (_source) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_tooLarge)
            Padding(
              padding: EdgeInsets.all(m.spacing(8)),
              child: Text(
                l10n.previewMarkdownTooLarge,
                style: t.c1.copyWith(color: c.fontSecondaryInfo),
              ),
            ),
          Expanded(
            child: TextPreview(
              bytes: widget.content.bytes,
              language: 'markdown',
              toolbarLeading: [_switch(context)],
            ),
          ),
        ],
      );
    }
    final blocks = _blocks;
    final Widget body;
    if (_failed) {
      body = Center(
        child: Text(
          l10n.previewNotText,
          style: t.p2.copyWith(color: c.fontDefault),
        ),
      );
    } else if (blocks == null) {
      body = Center(child: RcLoadingIndicator(label: l10n.previewPreparing));
    } else {
      final options = _options(context);
      body = SelectionArea(
        child: ListView.builder(
          padding: EdgeInsets.all(m.spacing(24)),
          itemCount: blocks.length,
          itemBuilder: (context, i) => Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: m.spacing(800)),
              child: Padding(
                padding: EdgeInsets.only(bottom: m.spacing(4)),
                child: RcMessageBody(
                  key: ObjectKey(blocks[i]),
                  blocks: [blocks[i]],
                  options: options,
                  selectable: false,
                ),
              ),
            ),
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.symmetric(
            horizontal: m.spacing(8),
            vertical: m.spacing(4),
          ),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: _switch(context),
          ),
        ),
        const RcDivider(),
        Expanded(
          child: ColoredBox(color: c.surfaceLight, child: body),
        ),
      ],
    );
  }

  RcMessageBodyOptions _options(BuildContext context) {
    final l10n = context.l10n;
    final onLink = widget.content.onLink;
    final media = widget.content.media;
    return RcMessageBodyOptions(
      labels: RcMessageBodyLabels(
        copyCode: l10n.messageBodyCopyCode,
        spoiler: l10n.messageBodySpoiler,
      ),
      onLinkTap: onLink,
      codeHighlighter: CodeHighlighting.isReady
          ? _highlightDocumentCode
          : rcPlainCodeHighlighter,
      imageBuilder: (url, alt) =>
          ExternalImage(url: url, alt: alt, media: media),
    );
  }
}

/// Obraz z adresu w dokumencie: najpierw tylko adres i przycisk, bo pobranie zdradziłoby
/// właścicielowi adresu, kto i kiedy czyta plik. Adres bez http(s) (np. ścieżka względna)
/// zostaje samym tekstem.
class ExternalImage extends StatefulWidget {
  const ExternalImage({
    required this.url,
    required this.alt,
    this.media,
    super.key,
  });

  final String url;
  final String alt;
  final AccountMedia? media;

  @override
  State<ExternalImage> createState() => _ExternalImageState();
}

class _ExternalImageState extends State<ExternalImage> {
  bool _shown = false;

  Uri? get _uri {
    final uri = Uri.tryParse(widget.url);
    if (uri == null || !{'http', 'https'}.contains(uri.scheme.toLowerCase())) {
      return null;
    }
    return uri.host.isEmpty ? null : uri;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final uri = _uri;
    final media = widget.media;
    if (_shown && uri != null) {
      final provider = media?.attachmentImage(uri.toString());
      return ConstrainedBox(
        constraints: BoxConstraints(maxWidth: m.spacing(640)),
        child: provider == null
            ? Image.network(
                uri.toString(),
                semanticLabel: widget.alt,
                errorBuilder: (context, _, _) => Text(
                  l10n.contentImageFailed,
                  style: t.c1.copyWith(color: c.fontDanger),
                ),
              )
            : Image(
                image: provider,
                semanticLabel: widget.alt,
                errorBuilder: (context, _, _) => Text(
                  l10n.contentImageFailed,
                  style: t.c1.copyWith(color: c.fontDanger),
                ),
              ),
      );
    }
    return Container(
      padding: EdgeInsets.all(m.spacing(8)),
      decoration: BoxDecoration(
        color: c.surfaceTint,
        borderRadius: BorderRadius.circular(m.radiusMedium),
        border: Border.all(color: c.strokeExtraLight, width: m.borderDefault),
      ),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: m.spacing(8),
        runSpacing: m.spacing(4),
        children: [
          Icon(_Icons.image, size: m.iconSize, color: c.fontSecondaryInfo),
          Text(
            [
              if (widget.alt.isNotEmpty) widget.alt,
              l10n.previewImageAddress(widget.url),
            ].join(' · '),
            style: t.c1.copyWith(color: c.fontSecondaryInfo),
          ),
          if (uri != null)
            RcButton(
              variant: RcButtonVariant.secondary,
              size: RcButtonSize.small,
              onPressed: () => setState(() => _shown = true),
              child: Text(l10n.previewImageShow),
            ),
        ],
      ),
    );
  }
}
