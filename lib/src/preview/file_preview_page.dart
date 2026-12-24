import 'dart:async';
import 'dart:math' as math;

import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/app/layout.dart';
import 'package:flutchat/src/e2ee/screens/e2ee_media.dart';
import 'package:flutchat/src/media/account_media.dart';
import 'package:flutchat/src/media/file_media_source.dart';
import 'package:flutchat/src/media/file_opener.dart';
import 'package:flutchat/src/media/temp_files.dart';
import 'package:flutchat/src/preview/preview_formats.dart';
import 'package:flutchat/src/preview/preview_load.dart';
import 'package:flutchat/src/room/content/file_card.dart';
import 'package:flutchat/src/room/content/file_download.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_rest/rc_rest.dart' show safeFileName;
import 'package:rc_ui/rc_ui.dart';

// Ikony w jednym miejscu: później może je zastąpić font ikon Rocket.Chat.
abstract final class _Icons {
  static const save = RcIcons.download;
  static const cancel = RcIcons.cross;
  static const open = RcIcons.squareArrowUpRight;
  static const folder = RcIcons.folder;
  static const close = RcIcons.cross;
}

/// Otwiera podgląd [file] na cały ekran, jak podgląd obrazów. [download] to wspólne pobieranie
/// tego pliku (przycisk „Zapisz”, stan zapisu); [onLink] otwiera linki z treści tą samą drogą
/// co w wiadomościach.
Future<void> showFilePreview(
  BuildContext context, {
  required PreviewFile file,
  required PreviewFormat format,
  FileDownload? download,
  void Function(String url, String? label)? onLink,
  FileOpener opener = const PlatformFileOpener(),
}) => Navigator.of(context, rootNavigator: true).push(
  PageRouteBuilder<void>(
    pageBuilder: (context, _, _) => FilePreviewPage(
      file: file,
      format: format,
      download: download,
      onLink: onLink,
      opener: opener,
    ),
    transitionDuration: Duration.zero,
    reverseTransitionDuration: Duration.zero,
  ),
);

/// Ekran podglądu pliku (MED-12): pasek z nazwą, rozmiarem, „Zapisz”, „Otwórz w innej
/// aplikacji” (nie dla programów) i zamknięciem; pod nim wczytywanie z postępem
/// i przerwaniem, błąd z „Ponów”, plik ponad limit (z drogą obejścia) albo treść formatu.
/// Esc zamyka.
class FilePreviewPage extends StatefulWidget {
  const FilePreviewPage({
    required this.file,
    required this.format,
    this.download,
    this.onLink,
    this.opener = const PlatformFileOpener(),
    super.key,
  });

  final PreviewFile file;
  final PreviewFormat format;
  final FileDownload? download;
  final void Function(String url, String? label)? onLink;
  final FileOpener opener;

  @override
  State<FilePreviewPage> createState() => _FilePreviewPageState();
}

class _FilePreviewPageState extends State<FilePreviewPage> {
  late final PreviewLoad _load = PreviewLoad(widget.file, widget.format);

  /// Ostatnie otwarcie w innej aplikacji z treści w pamięci.
  OpenOutcome? _opened;

  bool get _isProgram => isProgramFile(widget.file.name);

  @override
  void initState() {
    super.initState();
    unawaited(_load.start());
  }

  @override
  void dispose() {
    _load.dispose();
    super.dispose();
  }

  /// Wczytaną treść zapisuje do katalogu plików do otwarcia (sprzątanego przy wylogowaniu
  /// i następnym starcie, także odszyfrowane) i otwiera w aplikacji systemu.
  Future<void> _openLoaded() async {
    final bytes = _load.bytes;
    if (bytes == null || kIsWeb || _isProgram) return;
    OpenOutcome outcome;
    try {
      final path = await createOpenTarget(
        safeFileName(widget.file.name) ?? 'file',
      );
      await saveStreamToFile(Stream.value(bytes), path);
      outcome = await widget.opener.open(path, mimeType: widget.file.mimeType);
    } on Object catch (error) {
      debugPrint('Podgląd, otwarcie: ${error.runtimeType}');
      outcome = OpenOutcome.failed;
    }
    if (mounted) setState(() => _opened = outcome);
  }

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final t = RcTypography.of(context);
    // Na niskim ekranie z klawiaturą pasek z nazwą oddaje miejsce treści i szukaniu.
    final crowded = keyboardCrowded(context);
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () =>
            Navigator.of(context).maybePop(),
      },
      child: Focus(
        autofocus: true,
        // Trasa bez Material: bez stylu bazowego tekst dostałby podkreślenie zastępcze.
        child: DefaultTextStyle(
          style: t.p2.copyWith(color: c.fontDefault),
          child: ColoredBox(
            color: c.surfaceRoom,
            child: _AboveKeyboard(
              child: SafeArea(
                child: Material(
                  type: MaterialType.transparency,
                  child: ListenableBuilder(
                    listenable: Listenable.merge([_load, ?widget.download]),
                    builder: (context, _) => Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (!crowded) ...[_bar(context), const RcDivider()],
                        Expanded(child: _body(context)),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  String _details(BuildContext context) {
    final l10n = context.l10n;
    final size = widget.file.size ?? _load.total;
    final status = switch (widget.download) {
      final download? => downloadStatusText(l10n, download),
      null => null,
    };
    return [
      if (size != null && size >= 0) fileSizeText(l10n.localeName, size),
      ?status,
      if (_opened == OpenOutcome.noApp) l10n.contentFileNoApp,
      if (_opened == OpenOutcome.failed) l10n.contentFileOpenFailed,
    ].join(' · ');
  }

  Widget _bar(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final download = widget.download;
    final loaded = _load.phase == PreviewPhase.ready && _load.bytes != null;
    final mobile = download?.opener.opensFromCache ?? false;
    final buttons = <Widget>[
      if (download != null)
        if (download.phase == DownloadPhase.downloading)
          RcIconButton(
            icon: _Icons.cancel,
            semanticLabel: l10n.contentDownloadCancel,
            onPressed: download.cancel,
          )
        else
          RcIconButton(
            icon: _Icons.save,
            semanticLabel: l10n.previewSave,
            onPressed: download.available
                ? () => unawaited(download.start())
                : null,
          ),
      if (!_isProgram && !kIsWeb)
        if (loaded && !mobile)
          RcIconButton(
            icon: _Icons.open,
            semanticLabel: l10n.previewOpenElsewhere,
            onPressed: () => unawaited(_openLoaded()),
          )
        else if (download != null && download.opensHere)
          RcIconButton(
            icon: _Icons.open,
            semanticLabel: l10n.previewOpenElsewhere,
            onPressed: () => unawaited(download.openHere()),
          )
        else if (download != null && download.canOpen)
          RcIconButton(
            icon: _Icons.open,
            semanticLabel: l10n.previewOpenElsewhere,
            onPressed: () => unawaited(download.open()),
          ),
      if (download != null && download.canShowFolder)
        RcIconButton(
          icon: _Icons.folder,
          semanticLabel: l10n.contentFileShowInFolder,
          onPressed: () => unawaited(download.showInFolder()),
        ),
      RcIconButton(
        icon: _Icons.close,
        semanticLabel: l10n.close,
        onPressed: () => Navigator.of(context).maybePop(),
      ),
    ];
    final details = _details(context);
    return Padding(
      padding: m.topBarPadding,
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        runSpacing: m.spacing(4),
        children: [
          ConstrainedBox(
            constraints: BoxConstraints(minWidth: m.spacing(160)),
            child: Semantics(
              container: true,
              liveRegion: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      widget.file.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: t.p2b.copyWith(color: c.fontTitlesLabels),
                    ),
                  ),
                  if (details.isNotEmpty)
                    Text(
                      details,
                      style: t.c1.copyWith(color: c.fontSecondaryInfo),
                    ),
                ],
              ),
            ),
          ),
          Row(mainAxisSize: MainAxisSize.min, children: buttons),
        ],
      ),
    );
  }

  Widget _body(BuildContext context) {
    final l10n = context.l10n;
    switch (_load.phase) {
      case PreviewPhase.loading:
        final progress = _load.progress;
        return _State(
          text: progress == null
              ? l10n.previewLoading
              : l10n.previewLoadingProgress((progress * 100).floor()),
          progress: progress,
          action: RcButton(
            variant: RcButtonVariant.secondary,
            onPressed: _load.cancel,
            child: Text(l10n.cancel),
          ),
        );
      case PreviewPhase.cancelled:
        return _State(
          text: l10n.previewCancelled,
          action: RcButton(
            onPressed: () => unawaited(_load.start()),
            child: Text(l10n.previewRetry),
          ),
        );
      case PreviewPhase.failed:
        return _State(
          text: switch (_load.problem) {
            PreviewProblem.network => l10n.previewFailedNetwork,
            PreviewProblem.forbidden => l10n.previewFailedForbidden,
            PreviewProblem.missing => l10n.previewFailedMissing,
            PreviewProblem.corrupted => l10n.e2eFileCorrupted,
            _ => l10n.previewFailed,
          },
          danger: true,
          action: _load.problem == PreviewProblem.missing
              ? null
              : RcButton(
                  onPressed: () => unawaited(_load.start()),
                  child: Text(l10n.previewRetry),
                ),
        );
      case PreviewPhase.tooLarge:
        final size = widget.file.size ?? _load.total;
        final limit = fileSizeText(l10n.localeName, widget.format.maxBytes);
        return _State(
          text: size == null
              ? l10n.previewTooLargeUnknown(limit)
              : l10n.previewTooLarge(
                  fileSizeText(l10n.localeName, size),
                  limit,
                ),
        );
      case PreviewPhase.ready:
        if (!_load.accepted) return _State(text: l10n.previewNotText);
        return widget.format.build(
          context,
          PreviewContent(
            bytes: _load.bytes!,
            fileName: widget.file.name,
            mimeType: widget.file.mimeType,
            media: widget.file.media,
            onLink: widget.onLink,
          ),
        );
    }
  }
}

/// Stan zamiast treści: komunikat (region na żywo), pasek postępu i przycisk.
class _State extends StatelessWidget {
  const _State({
    required this.text,
    this.progress,
    this.action,
    this.danger = false,
  });

  final String text;
  final double? progress;
  final Widget? action;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final action = this.action;
    return Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.all(m.spacing(24)),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: m.spacing(480)),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: m.spacing(16),
            children: [
              Semantics(
                container: true,
                liveRegion: true,
                child: Text(
                  text,
                  textAlign: TextAlign.center,
                  style: t.p2.copyWith(
                    color: danger ? c.fontDanger : c.fontDefault,
                  ),
                ),
              ),
              if (progress case final value?)
                SizedBox(
                  height: m.borderMedium,
                  child: ColoredBox(
                    color: c.strokeExtraLight,
                    child: FractionallySizedBox(
                      alignment: AlignmentDirectional.centerStart,
                      widthFactor: value,
                      child: ColoredBox(color: c.primary.background),
                    ),
                  ),
                ),
              ?action,
            ],
          ),
        ),
      ),
    );
  }
}

/// Zostawia treść nad klawiaturą ekranową: trasa podglądu nie ma Scaffold, który by to
/// zrobił, a trafienie szukania i przyciski pod polem hasła chowałyby się pod klawiaturą.
/// Najniższa wysokość chroni paski przed przepełnieniem na bardzo niskim ekranie.
class _AboveKeyboard extends StatelessWidget {
  const _AboveKeyboard({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final least = RcMetrics.of(context).spacing(240);
    return LayoutBuilder(
      builder: (context, constraints) => Padding(
        padding: EdgeInsets.only(
          bottom: math.max(
            0,
            math.min(keyboard, constraints.maxHeight - least),
          ),
        ),
        child: child,
      ),
    );
  }
}

/// Podgląd pliku z wiadomości albo listy plików, gdy format jest znany; null: plik otwiera
/// się jak dotąd (pobranie, inna aplikacja).
VoidCallback? previewOpener(
  BuildContext context, {
  required AccountMedia media,
  required String link,
  required String name,
  int? size,
  String? mimeType,
  E2eSecretLoader? secret,
  FileDownload? download,
  void Function(String url, String? label)? onLink,
  FocusNode? returnFocus,
}) {
  final format = previewFormatFor(name, mimeType);
  if (format == null || media.urls.file(link) == null) return null;
  return () async {
    returnFocus?.requestFocus();
    await showFilePreview(
      context,
      file: PreviewFile(
        name: name,
        media: media,
        link: link,
        size: size,
        mimeType: mimeType,
        secret: secret,
      ),
      format: format,
      download: download,
      onLink: onLink,
    );
    // Fokus wraca na kartę pliku.
    if (returnFocus != null && returnFocus.context != null) {
      returnFocus.requestFocus();
    }
  };
}
