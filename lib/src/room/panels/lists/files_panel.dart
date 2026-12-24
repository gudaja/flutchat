import 'dart:async';

import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/e2ee/screens/e2ee_media.dart';
import 'package:flutchat/src/preview/file_preview_page.dart';
import 'package:flutchat/src/room/content/content_env.dart';
import 'package:flutchat/src/room/content/file_card.dart';
import 'package:flutchat/src/room/content/file_download.dart';
import 'package:flutchat/src/room/content/image_attachment.dart';
import 'package:flutchat/src/room/content/room_gallery.dart';
import 'package:flutchat/src/room/panels/lists/message_list_panel.dart';
import 'package:flutchat/src/room/panels/room_panel.dart';
import 'package:flutchat/src/room/room_scope.dart';
import 'package:flutchat/src/room/text/texts.dart';
import 'package:flutchat/src/room_info/room_files_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

/// Treść panelu „Pliki” (`/pokoj/<rid>/pliki`).
Widget filesPanel(BuildContext context, RoomPanelArgs args) =>
    FilesPanel(args: args);

/// Pliki pokoju jak `RoomFiles` w oryginale: rodzaj, szukanie po nazwie i strony; obraz
/// i plik w znanym formacie (MED-12) otwierają się w podglądzie, każdy plik można pobrać.
class FilesPanel extends StatefulWidget {
  const FilesPanel({required this.args, super.key});

  final RoomPanelArgs args;

  @override
  State<FilesPanel> createState() => _FilesPanelState();
}

class _FilesPanelState extends State<FilesPanel> {
  late final RoomFilesCubit _files = RoomFilesCubit(
    rid: widget.args.rid,
    operations: RoomScope.of(context).account.roomOperations,
  );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_files.load());
    });
  }

  @override
  void dispose() {
    unawaited(_files.close());
    super.dispose();
  }

  String _typeLabel(AppLocalizations l10n, RoomFileType type) => switch (type) {
    RoomFileType.all => l10n.messageListFilesAll,
    RoomFileType.image => l10n.messageListFilesImages,
    RoomFileType.video => l10n.messageListFilesVideos,
    RoomFileType.audio => l10n.messageListFilesAudios,
    RoomFileType.text => l10n.messageListFilesTexts,
    RoomFileType.application => l10n.messageListFilesDocuments,
  };

  void _preview(List<RoomFile> files, RoomFile file) {
    final media = RoomScope.of(context).account.media;
    final images = [
      for (final f in files)
        if (f.isImage && f.url != null) f,
    ];
    unawaited(
      showImageViewer(
        context,
        images: [for (final f in images) galleryImageOfFile(media, f)],
        index: images.indexOf(file),
        media: media,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final m = RcMetrics.of(context);
    return RcContextualBar(
      title: l10n.roomPanelFiles,
      icon: RcIcons.clip,
      onClose: widget.args.close,
      closeLabel: l10n.close,
      child: BlocBuilder<RoomFilesCubit, RoomFilesState>(
        bloc: _files,
        builder: (context, state) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.all(m.spacing(16)),
              child: Row(
                spacing: m.spacing(8),
                children: [
                  Expanded(
                    child: RcSearchField(
                      label: l10n.roomPanelFiles,
                      placeholder: l10n.messageListSearch,
                      clearLabel: l10n.messageListSearchClear,
                      onChanged: _files.setName,
                    ),
                  ),
                  PanelFilter<RoomFileType>(
                    value: state.type,
                    values: RoomFileType.values,
                    label: (type) => _typeLabel(l10n, type),
                    onChanged: (type) => unawaited(_files.setType(type)),
                  ),
                ],
              ),
            ),
            Expanded(
              child: switch (state.status) {
                PagedStatus.idle || PagedStatus.loading => Center(
                  child: RcLoadingIndicator(label: context.l10n.loading),
                ),
                PagedStatus.failed => PanelNotice(
                  text: [
                    l10n.messageListLoadFailed,
                    if (state.failure case final failure?)
                      failureMessage(l10n, failure),
                  ].join(' '),
                  onRetry: _files.load,
                ),
                PagedStatus.ready when state.files.isEmpty => PanelNotice(
                  text: l10n.messageListEmptyFiles,
                ),
                PagedStatus.ready => PagedList(
                  itemCount: state.files.length,
                  hasMore: state.hasMore,
                  loadingMore: state.loadingMore,
                  failure: state.failure,
                  onLoadMore: _files.loadMore,
                  itemBuilder: (context, i) {
                    final file = state.files[i];
                    return FileRow(
                      key: ValueKey(file.id),
                      file: file,
                      onPreview: file.isImage && file.url != null
                          ? () => _preview(state.files, file)
                          : null,
                    );
                  },
                ),
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// Plik na liście: miniatura obrazu albo ikona rodzaju, nazwa, rozmiar, autor, czas
/// i pobieranie. Dotknięcie otwiera podgląd obrazu albo pliku w znanym formacie; po
/// zamknięciu podglądu fokus wraca na wiersz.
class FileRow extends StatefulWidget {
  const FileRow({required this.file, this.onPreview, super.key});

  final RoomFile file;

  /// Podgląd obrazu; null dla innych plików (te otwierają podgląd formatu, gdy jest).
  final VoidCallback? onPreview;

  @override
  State<FileRow> createState() => _FileRowState();
}

class _FileRowState extends State<FileRow> {
  final _focus = FocusNode(debugLabel: 'FileRow');

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final file = widget.file;
    final l10n = context.l10n;
    final scope = RoomScope.of(context);
    final media = scope.account.media;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final user = file.user?.displayName(useRealName: scope.useRealName) ?? '';
    final uploaded = file.uploadedAt;
    final details = [
      fileSizeText(l10n.localeName, file.size),
      if (user.isNotEmpty) user,
      if (uploaded != null)
        roomListTimeText(
          l10n,
          uploaded,
          now: scope.clock.now(),
          toLocal: scope.toLocal,
        ),
    ].join(' · ');
    final icon = Icon(
      fileTypeIcon(file.type, file.name),
      size: m.filePreviewIcon,
      color: c.fontSecondaryInfo,
    );
    final thumb = file.isImage ? roomFileImage(media, file) : null;
    final preview = SizedBox.square(
      dimension: m.messageAvatar,
      child: thumb == null
          ? icon
          : ClipRRect(
              borderRadius: BorderRadius.circular(m.radiusSmall),
              child: Image(
                image: thumb,
                fit: BoxFit.cover,
                excludeFromSemantics: true,
                errorBuilder: (_, _, _) => icon,
              ),
            ),
    );
    final download = switch (file.url) {
      final url? => FileDownload.of(
        media,
        url,
        fileName: file.name,
        mimeType: file.type,
        size: file.size > 0 ? file.size : null,
        secret: roomFileSecretLoader(file),
        secretJson: roomFileSecretJson(file),
      ),
      null => null,
    };
    final row = Padding(
      padding: m.messagePadding,
      child: Row(
        spacing: m.messageAvatarGap,
        children: [
          preview,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: m.spacing(2),
              children: [
                Text(
                  file.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: t.p2b.copyWith(color: c.fontTitlesLabels),
                ),
                Text(
                  details,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: t.c1.copyWith(color: c.fontSecondaryInfo),
                ),
              ],
            ),
          ),
          if (download != null) DownloadButton(download: download),
        ],
      ),
    );
    final open =
        widget.onPreview ??
        switch ((file.url, download)) {
          (final url?, final download?) => previewOpener(
            context,
            media: media,
            link: url,
            name: file.name,
            size: file.size > 0 ? file.size : null,
            mimeType: file.type,
            secret: roomFileSecretLoader(file),
            download: download,
            onLink: (url, label) => ContentEnv(
              account: scope.account,
              useRealName: scope.useRealName,
              actions: scope.partsActions,
            ).openLink(url, label: label),
            returnFocus: _focus,
          ),
          _ => null,
        };
    if (open == null) {
      return MergeSemantics(child: row);
    }
    return RcTapTarget(
      onTap: open,
      focusNode: _focus,
      semanticLabel: [file.name, details].join(', '),
      builder: (context, state) => ColoredBox(
        color: state.hovered || state.focused || state.pressed
            ? c.surfaceHover
            : c.surfaceLight,
        child: row,
      ),
    );
  }
}
