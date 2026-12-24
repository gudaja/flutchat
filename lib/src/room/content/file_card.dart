import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/e2ee/screens/e2ee_media.dart';
import 'package:flutchat/src/media/account_media.dart';
import 'package:flutchat/src/preview/file_preview_page.dart';
import 'package:flutchat/src/preview/pdf/pdf_preview.dart';
import 'package:flutchat/src/preview/pdf/pdf_thumbnail.dart';
import 'package:flutchat/src/preview/preview_formats.dart';
import 'package:flutchat/src/room/content/file_download.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

// Ikony w jednym miejscu: później może je zastąpić font ikon Rocket.Chat.
abstract final class _Icons {
  static const image = RcIcons.image;
  static const audio = RcIcons.filesAudio;
  static const video = RcIcons.filesVideo;
  static const archive = RcIcons.filesZip;
  static const sheet = RcIcons.fileSheets;
  static const document = RcIcons.fileDocument;
  static const other = RcIcons.fileGeneric;

  static IconData of(String? mimeType, String name) {
    final type = mimeType?.toLowerCase() ?? '';
    final ext = name.contains('.') ? name.split('.').last.toLowerCase() : '';
    if (type.startsWith('image/')) return image;
    if (type.startsWith('audio/')) return audio;
    if (type.startsWith('video/')) return video;
    return switch (ext) {
      'zip' || 'rar' || '7z' || 'gz' || 'tar' || 'bz2' || 'xz' => archive,
      'xls' || 'xlsx' || 'ods' || 'csv' || 'tsv' => sheet,
      'pdf' || 'doc' || 'docx' || 'odt' || 'rtf' || 'epub' => document,
      'txt' || 'md' => document,
      _ => other,
    };
  }
}

/// Ikona rodzaju pliku z typu MIME albo rozszerzenia nazwy.
IconData fileTypeIcon(String? mimeType, String name) =>
    _Icons.of(mimeType, name);

/// Rozmiar pliku jak w oryginale (podstawa 1024), z liczbą w formacie języka.
String fileSizeText(String locale, int bytes) {
  const units = ['B', 'KB', 'MB', 'GB', 'TB'];
  var value = bytes.toDouble();
  var unit = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit++;
  }
  return '${NumberFormat('#,##0.#', locale).format(value)} ${units[unit]}';
}

/// Rozmiar i format pliku jednym tekstem, np. „14 B · TXT”.
String fileDetailsText(String locale, {int? size, String? format}) => [
  if (size != null && size >= 0) fileSizeText(locale, size),
  if (format != null && format.trim().isNotEmpty) format.trim().toUpperCase(),
].join(' · ');

/// Plik z wiadomości (także dźwięk i wideo, na razie bez odtwarzacza): ikona typu, nazwa,
/// rozmiar i pobieranie z postępem. Wysokość nie zmienia się w trakcie pobierania.
///
/// Plik w formacie, który umiemy pokazać (MED-12), otwiera dotknięciem (Enter, Spacja)
/// podgląd; po jego zamknięciu fokus wraca na kartę.
class FileCard extends StatefulWidget {
  const FileCard({
    required this.media,
    required this.title,
    required this.link,
    this.size,
    this.format,
    this.mimeType,
    this.secret,
    this.secretJson,
    this.onLink,
    super.key,
  });

  final AccountMedia media;
  final String title;
  final String link;
  final int? size;
  final String? format;
  final String? mimeType;

  /// Klucz pliku szyfrowanego end-to-end: pobranie zapisuje plik odszyfrowany.
  final E2eSecretLoader? secret;

  /// Źródło [secret] do zapisania we wpisie listy pobrań.
  final Json? secretJson;

  /// Linki z treści podglądu (ta sama droga co w wiadomościach).
  final void Function(String url, String? label)? onLink;

  @override
  State<FileCard> createState() => _FileCardState();
}

class _FileCardState extends State<FileCard> {
  late FileDownload _download = _create();
  final _focus = FocusNode(debugLabel: 'FileCard');

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  /// Karta dokumentu PDF pokazuje pierwszą stronę, gdy bajty są już na urządzeniu.
  bool get _isPdf =>
      previewFormatFor(widget.title, widget.mimeType) is PdfPreviewFormat;

  FileDownload _create() => FileDownload.of(
    widget.media,
    widget.link,
    fileName: widget.title,
    mimeType: widget.mimeType,
    size: widget.size,
    secret: widget.secret,
    secretJson: widget.secretJson,
  );

  @override
  void didUpdateWidget(FileCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.link != widget.link || oldWidget.media != widget.media) {
      _download = _create();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final radius = BorderRadius.circular(m.radiusMedium);
    final details = fileDetailsText(
      l10n.localeName,
      size: widget.size,
      format: widget.format,
    );
    final open = previewOpener(
      context,
      media: widget.media,
      link: widget.link,
      name: widget.title,
      size: widget.size,
      mimeType: widget.mimeType,
      secret: widget.secret,
      download: _download,
      onLink: widget.onLink,
      returnFocus: _focus,
    );
    Widget card(bool highlighted) => ConstrainedBox(
      constraints: BoxConstraints(maxWidth: m.linkPreviewWidth),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: highlighted ? c.surfaceHover : c.surfaceTint,
          borderRadius: radius,
          border: Border.all(color: c.strokeExtraLight, width: m.borderDefault),
        ),
        child: ClipRRect(
          borderRadius: radius,
          child: Stack(
            children: [
              Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_isPdf)
                    PdfThumbnail(
                      media: widget.media,
                      link: widget.link,
                      size: widget.size,
                      secret: widget.secret,
                    ),
                  Padding(
                    padding: m.linkPreviewPadding,
                    child: Row(
                      spacing: m.spacing(8),
                      children: [
                        Icon(
                          _Icons.of(widget.mimeType, widget.title),
                          size: m.filePreviewIcon,
                          color: c.fontSecondaryInfo,
                        ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                widget.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: t.p2.copyWith(color: c.fontTitlesLabels),
                              ),
                              ListenableBuilder(
                                listenable: _download,
                                builder: (context, _) => Text(
                                  downloadStatusText(l10n, _download) ??
                                      details,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: t.c1.copyWith(
                                    color:
                                        _download.phase == DownloadPhase.failed
                                        ? c.fontDanger
                                        : c.fontSecondaryInfo,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        DownloadButton(download: _download),
                      ],
                    ),
                  ),
                ],
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: DownloadProgressBar(download: _download),
              ),
            ],
          ),
        ),
      ),
    );
    if (open == null) return card(false);
    return RcTapTarget(
      onTap: open,
      focusNode: _focus,
      semanticLabel: l10n.previewOpen(widget.title),
      builder: (context, state) =>
          card(state.hovered || state.focused || state.pressed),
    );
  }
}
