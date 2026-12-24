import 'dart:async';

import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/downloads/download_log.dart';
import 'package:flutchat/src/e2ee/screens/e2ee_media.dart';
import 'package:flutchat/src/media/file_opener.dart';
import 'package:flutchat/src/preview/file_preview_page.dart';
import 'package:flutchat/src/preview/local_file.dart';
import 'package:flutchat/src/preview/preview_formats.dart';
import 'package:flutchat/src/preview/preview_load.dart';
import 'package:flutchat/src/room/content/file_card.dart';
import 'package:flutchat/src/room/content/file_download.dart';
import 'package:flutchat/src/session/session_cubit.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';
import 'package:url_launcher/url_launcher.dart';

// Ikony w jednym miejscu: później może je zastąpić font ikon Rocket.Chat.
abstract final class _Icons {
  static const downloads = RcIcons.download;
  static const cancel = RcIcons.cross;
  static const retry = RcIcons.refresh;
  static const preview = RcIcons.eye;
  static const open = RcIcons.squareArrowUpRight;
  static const folder = RcIcons.folder;
  static const more = RcIcons.kebab;
  static const close = RcIcons.cross;
  static const remove = RcIcons.cross;
  static const delete = RcIcons.trash;
}

/// Pobrania otwartych kont: konto i jego lista.
typedef AccountDownloads = ({AccountEntry entry, DownloadLog log});

List<AccountDownloads> _logsOf(SessionState state) => [
  for (final entry in state.accounts)
    if (entry.account case final account?)
      (entry: entry, log: account.downloads),
];

/// Wejście do listy pobrań: liczba wpisów i trwających.
@immutable
final class DownloadsEntry {
  const DownloadsEntry({required this.running, required this.open});

  final int running;
  final VoidCallback open;
}

/// Buduje wejście do listy pobrań wszystkich kont ([DownloadsEntry]; null, gdy lista jest
/// pusta, więc pasek wygląda jak dotąd, dopóki nic nie pobrano).
class DownloadsEntryBuilder extends StatelessWidget {
  const DownloadsEntryBuilder({required this.builder, super.key});

  final Widget Function(BuildContext context, DownloadsEntry? entry) builder;

  @override
  Widget build(BuildContext context) => BlocBuilder<SessionCubit, SessionState>(
    buildWhen: (a, b) => !listEquals(a.accounts, b.accounts),
    builder: (context, state) {
      final logs = _logsOf(state);
      return ListenableBuilder(
        listenable: Listenable.merge([for (final l in logs) l.log]),
        builder: (context, _) {
          final count = logs.fold(0, (n, l) => n + l.log.records.length);
          final running = logs.fold(0, (n, l) => n + l.log.running);
          return builder(
            context,
            count == 0
                ? null
                : DownloadsEntry(
                    running: running,
                    open: () => unawaited(showDownloads(context)),
                  ),
          );
        },
      );
    },
  );
}

/// Przycisk listy pobrań z liczbą trwających pobrań (wyróżnienie).
class DownloadsButton extends StatelessWidget {
  const DownloadsButton({required this.entry, super.key});

  final DownloadsEntry entry;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final running = entry.running;
    return RcIconButton(
      icon: _Icons.downloads,
      semanticLabel: running > 0
          ? l10n.downloadsRunning(running)
          : l10n.downloadsTitle,
      active: running > 0,
      badge: running > 0 ? RcBadge(label: '$running') : null,
      onPressed: entry.open,
    );
  }
}

/// Otwiera listę pobrań na cały ekran.
Future<void> showDownloads(BuildContext context) =>
    Navigator.of(context, rootNavigator: true).push(
      PageRouteBuilder<void>(
        pageBuilder: (_, _, _) => BlocProvider.value(
          value: context.read<SessionCubit>(),
          child: const DownloadsPage(),
        ),
        transitionDuration: Duration.zero,
        reverseTransitionDuration: Duration.zero,
      ),
    );

/// Menedżer pobrań (SYS-09), jak w kliencie desktopowym: jedna lista trwających,
/// zakończonych i nieudanych pobrań wszystkich kont (z nazwą konta, gdy jest ich więcej),
/// z postępem, przerwaniem, ponowieniem, podglądem, otwarciem, folderem (komputery)
/// i usunięciem wpisu. Plik usuwa się osobno, po potwierdzeniu. Esc zamyka.
class DownloadsPage extends StatefulWidget {
  const DownloadsPage({
    this.opener = const PlatformFileOpener(),
    this.desktop,
    super.key,
  });

  final FileOpener opener;

  /// Czy pokazywać „Pokaż w folderze”; null: według systemu.
  final bool? desktop;

  @override
  State<DownloadsPage> createState() => _DownloadsPageState();
}

class _DownloadsPageState extends State<DownloadsPage> {
  /// Czy plik zapisanego wpisu jest na dysku (sprawdzane przy otwarciu listy i po zmianach).
  final _exists = <String, bool>{};
  final _checking = <String>{};

  bool get _desktop =>
      widget.desktop ??
      (!kIsWeb &&
          const {
            TargetPlatform.linux,
            TargetPlatform.macOS,
            TargetPlatform.windows,
          }.contains(defaultTargetPlatform));

  void _check(DownloadRecord record) {
    final saved = record.savedTo;
    if (record.state != DownloadState.done ||
        saved == null ||
        saved.scheme != 'file' ||
        _exists.containsKey('${record.id}|$saved') ||
        !_checking.add(record.id)) {
      return;
    }
    unawaited(
      LocalFiles.size(saved.toFilePath()).then((size) {
        _checking.remove(record.id);
        if (!mounted) return;
        setState(() => _exists['${record.id}|$saved'] = size != null);
      }),
    );
  }

  /// Null: nie wiadomo (inny schemat niż `file`, jeszcze sprawdzane).
  bool? _fileExists(DownloadRecord record) {
    final saved = record.savedTo;
    if (saved == null || saved.scheme != 'file') return null;
    return _exists['${record.id}|$saved'];
  }

  void _recheck(DownloadRecord record) {
    _exists.removeWhere((key, _) => key.startsWith('${record.id}|'));
    _check(record);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () =>
            Navigator.of(context).maybePop(),
      },
      child: Focus(
        autofocus: true,
        child: DefaultTextStyle(
          style: t.p2.copyWith(color: c.fontDefault),
          child: ColoredBox(
            color: c.surfaceRoom,
            child: SafeArea(
              child: Material(
                type: MaterialType.transparency,
                child: BlocBuilder<SessionCubit, SessionState>(
                  buildWhen: (a, b) => !listEquals(a.accounts, b.accounts),
                  builder: (context, state) {
                    final logs = _logsOf(state);
                    return ListenableBuilder(
                      listenable: Listenable.merge([
                        for (final l in logs) l.log,
                      ]),
                      builder: (context, _) {
                        final items =
                            [
                              for (final l in logs)
                                for (final record in l.log.records)
                                  (account: l, record: record),
                            ]..sort(
                              (a, b) => b.record.startedAt.compareTo(
                                a.record.startedAt,
                              ),
                            );
                        final anyFinished = items.any(
                          (i) => i.record.state.finished,
                        );
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Padding(
                              padding: m.topBarPadding,
                              child: Row(
                                spacing: m.spacing(4),
                                children: [
                                  Expanded(
                                    child: Semantics(
                                      header: true,
                                      child: Text(
                                        l10n.downloadsTitle,
                                        style: t.h4.copyWith(
                                          color: c.fontTitlesLabels,
                                        ),
                                      ),
                                    ),
                                  ),
                                  if (anyFinished)
                                    RcIconButton(
                                      icon: _Icons.delete,
                                      semanticLabel:
                                          l10n.downloadsClearFinished,
                                      onPressed: () {
                                        for (final l in logs) {
                                          l.log.clearFinished();
                                        }
                                      },
                                    ),
                                  RcIconButton(
                                    icon: _Icons.close,
                                    semanticLabel: l10n.close,
                                    onPressed: () =>
                                        Navigator.of(context).maybePop(),
                                  ),
                                ],
                              ),
                            ),
                            const RcDivider(),
                            Expanded(
                              child: items.isEmpty
                                  ? Center(
                                      child: Text(
                                        l10n.downloadsEmpty,
                                        style: t.p2.copyWith(
                                          color: c.fontSecondaryInfo,
                                        ),
                                      ),
                                    )
                                  : ListView.separated(
                                      itemCount: items.length,
                                      separatorBuilder: (_, _) =>
                                          const RcDivider(),
                                      itemBuilder: (context, i) {
                                        final item = items[i];
                                        _check(item.record);
                                        return _DownloadTile(
                                          key: ValueKey(item.record.id),
                                          record: item.record,
                                          account: item.account,
                                          accountLabel: state.multiple
                                              ? _accountLabel(
                                                  item.account.entry,
                                                )
                                              : null,
                                          exists: _fileExists(item.record),
                                          desktop: _desktop,
                                          opener: widget.opener,
                                          onChanged: () =>
                                              _recheck(item.record),
                                        );
                                      },
                                    ),
                            ),
                          ],
                        );
                      },
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

String _accountLabel(AccountEntry entry) =>
    '${entry.account?.me.value.username ?? entry.session.me.username}'
    ' · ${entry.session.baseUrl.authority}';

/// Wiersz pobrania: ikona, nazwa, konto, stan z postępem i akcje.
class _DownloadTile extends StatelessWidget {
  const _DownloadTile({
    required this.record,
    required this.account,
    required this.accountLabel,
    required this.exists,
    required this.desktop,
    required this.opener,
    required this.onChanged,
    super.key,
  });

  final DownloadRecord record;
  final AccountDownloads account;
  final String? accountLabel;

  /// Czy zapisany plik jest na dysku; null, gdy nie wiadomo.
  final bool? exists;
  final bool desktop;
  final FileOpener opener;
  final VoidCallback onChanged;

  DownloadLog get _log => account.log;

  String _status(AppLocalizations l10n) {
    final locale = l10n.localeName;
    final size = record.size;
    switch (record.state) {
      case DownloadState.running:
        final percent = size == null || size <= 0
            ? null
            : (record.received * 100 / size).floor().clamp(0, 100);
        return [
          if (percent == null)
            l10n.contentDownloading
          else
            l10n.contentDownloadProgress(percent),
          if (size != null)
            '${fileSizeText(locale, record.received)} / ${fileSizeText(locale, size)}'
          else
            fileSizeText(locale, record.received),
        ].join(' · ');
      case DownloadState.done:
        final ended = record.endedAt?.toLocal();
        return [
          if (exists == false) l10n.downloadsMissing else l10n.downloadsDone,
          if (size != null) fileSizeText(locale, size),
          if (ended != null) DateFormat.yMd(locale).add_Hm().format(ended),
        ].join(' · ');
      case DownloadState.failed:
        return record.corrupted ? l10n.e2eFileCorrupted : l10n.downloadsFailed;
      case DownloadState.cancelled:
        return l10n.downloadsCancelled;
      case DownloadState.interrupted:
        return l10n.downloadsInterrupted;
    }
  }

  bool get _problem =>
      record.state == DownloadState.failed ||
      record.state == DownloadState.interrupted ||
      (record.state == DownloadState.done && exists == false);

  /// Plik do ponowienia albo podglądu z serwera; null, gdy konto go już nie ma.
  FileDownload? _download() {
    final media = account.entry.account?.media;
    if (media == null) return null;
    return FileDownload.of(
      media,
      record.link,
      fileName: record.name,
      mimeType: record.mimeType,
      size: record.size,
      secret: secretLoaderFromJson(record.secret),
      secretJson: record.secret,
    );
  }

  Future<void> _retry() async {
    final download = _download();
    if (download == null) return;
    download.retryOf = record.id;
    await download.start(here: record.here && download.opensHere);
    onChanged();
  }

  Future<void> _preview(BuildContext context) async {
    final format = previewFormatFor(record.name, record.mimeType);
    if (format == null) return;
    final saved = record.savedTo;
    await showFilePreview(
      context,
      file: PreviewFile(
        name: record.name,
        media: account.entry.account?.media,
        link: record.link,
        size: record.size,
        mimeType: record.mimeType,
        secret: secretLoaderFromJson(record.secret),
        localPath: saved != null && saved.scheme == 'file' && exists != false
            ? saved.toFilePath()
            : null,
      ),
      format: format,
      download: _download(),
    );
  }

  Future<void> _open() async {
    final saved = record.savedTo;
    if (saved == null) return;
    if (saved.scheme == 'file') {
      await opener.open(saved.toFilePath(), mimeType: record.mimeType);
    } else {
      await launchUrl(saved);
    }
  }

  Future<void> _deleteFile(BuildContext context) async {
    final l10n = context.l10n;
    final saved = record.savedTo;
    if (saved == null || saved.scheme != 'file') return;
    final confirmed = await showRcModal<bool>(
      context: context,
      builder: (context) => RcModal(
        title: l10n.downloadsDeleteFileTitle,
        actions: [
          RcButton(
            variant: RcButtonVariant.secondary,
            autofocus: true,
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.cancel),
          ),
          RcButton(
            variant: RcButtonVariant.danger,
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.downloadsDeleteFile),
          ),
        ],
        child: Text(l10n.downloadsDeleteFileBody(record.name)),
      ),
    );
    if (confirmed != true) return;
    final path = saved.toFilePath();
    // Plik podmieniony po pobraniu (inny rozmiar, nowszy, dowiązanie) nie jest już plikiem
    // tego wpisu: zostaje, nawet gdy leży w tym samym miejscu.
    final changed = !_isDownloadedFile(await LocalFiles.stat(path));
    final deleted = !changed && await LocalFiles.delete(path);
    onChanged();
    if (!deleted && context.mounted) {
      await showRcModal<void>(
        context: context,
        builder: (context) => RcModal(
          title: l10n.downloadsDeleteFileFailed,
          actions: [
            RcButton(
              autofocus: true,
              onPressed: () => Navigator.of(context).pop(),
              child: Text(l10n.close),
            ),
          ],
          child: Text(
            changed
                ? l10n.downloadsDeleteFileChanged(record.name)
                : record.name,
          ),
        ),
      );
    }
  }

  /// Czy [stat] opisuje plik zapisany przez to pobranie: ten sam rozmiar i bez zmian po
  /// jego końcu (z zapasem na dokładność czasu w systemie plików).
  bool _isDownloadedFile(({int size, DateTime modified})? stat) {
    if (stat == null) return false;
    final expected = record.received > 0 ? record.received : record.size;
    if (expected != null && stat.size != expected) return false;
    final ended = record.endedAt;
    return ended == null ||
        !stat.modified.isAfter(ended.add(const Duration(seconds: 2)));
  }

  Future<void> _more(BuildContext button) async {
    final l10n = button.l10n;
    final saved = record.savedTo;
    final canDelete =
        record.state == DownloadState.done &&
        saved != null &&
        saved.scheme == 'file' &&
        exists == true;
    final choice = await showRcMenu<String>(
      context: button,
      semanticLabel: l10n.downloadsActions(record.name),
      sections: [
        RcMenuSection(
          items: [
            RcMenuItem(
              value: 'remove',
              label: l10n.downloadsRemoveEntry,
              icon: _Icons.remove,
            ),
            if (canDelete)
              RcMenuItem(
                value: 'delete',
                label: l10n.downloadsDeleteFile,
                icon: _Icons.delete,
                danger: true,
              ),
          ],
        ),
      ],
    );
    if (!button.mounted) return;
    switch (choice) {
      case 'remove':
        _log.remove(record.id);
      case 'delete':
        await _deleteFile(button);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final saved = record.savedTo;
    final done = record.state == DownloadState.done;
    // Nazwę mogło zmienić okno zapisu: liczy się też ta na dysku.
    final program =
        isProgramFile(record.name) ||
        isProgramFile(saved?.pathSegments.lastOrNull ?? '');
    final hasAccount = account.entry.account != null;
    final previewable =
        previewFormatFor(record.name, record.mimeType) != null &&
        (hasAccount || (done && exists == true));
    final size = record.size;
    final progress = record.state == DownloadState.running
        ? (size == null || size <= 0
              ? null
              : (record.received / size).clamp(0.0, 1.0))
        : null;
    final actions = <Widget>[
      if (record.state == DownloadState.running)
        RcIconButton(
          icon: _Icons.cancel,
          semanticLabel: l10n.contentDownloadCancel,
          onPressed: () => _log.cancel(record.id),
        ),
      // Plik przeniesiony albo usunięty poza aplikacją: można go pobrać jeszcze raz.
      if ((record.state.retryable || (done && exists == false)) && hasAccount)
        RcIconButton(
          icon: _Icons.retry,
          semanticLabel: l10n.previewRetry,
          onPressed: () => unawaited(_retry()),
        ),
      if (previewable && record.state != DownloadState.running)
        RcIconButton(
          icon: _Icons.preview,
          semanticLabel: l10n.downloadsPreview,
          onPressed: () => unawaited(_preview(context)),
        ),
      if (done &&
          saved != null &&
          !program &&
          !kIsWeb &&
          exists != false &&
          saved.hasScheme)
        RcIconButton(
          icon: _Icons.open,
          semanticLabel: l10n.contentFileOpen,
          onPressed: () => unawaited(_open()),
        ),
      if (done && desktop && saved?.scheme == 'file' && exists == true)
        RcIconButton(
          icon: _Icons.folder,
          semanticLabel: l10n.contentFileShowInFolder,
          onPressed: () => unawaited(launchUrl(saved!.resolve('.'))),
        ),
      if (record.state != DownloadState.running)
        Builder(
          builder: (button) => RcIconButton(
            icon: _Icons.more,
            semanticLabel: l10n.downloadsActions(record.name),
            onPressed: () => unawaited(_more(button)),
          ),
        ),
    ];
    return Padding(
      padding: m.messagePadding,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: m.spacing(8),
        children: [
          Icon(
            fileTypeIcon(record.mimeType, record.name),
            size: m.filePreviewIcon,
            color: c.fontSecondaryInfo,
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: m.spacing(2),
              children: [
                Text(
                  record.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: t.p2b.copyWith(color: c.fontTitlesLabels),
                ),
                if (accountLabel case final label?)
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: t.c1.copyWith(color: c.fontSecondaryInfo),
                  ),
                Semantics(
                  container: true,
                  liveRegion: true,
                  child: Text(
                    _status(l10n),
                    style: t.c1.copyWith(
                      color: _problem ? c.fontDanger : c.fontSecondaryInfo,
                    ),
                  ),
                ),
                if (record.state == DownloadState.running)
                  SizedBox(
                    width: double.infinity,
                    height: m.borderMedium,
                    child: ColoredBox(
                      color: c.strokeLight,
                      child: FractionallySizedBox(
                        alignment: AlignmentDirectional.centerStart,
                        // Bez rozmiaru pliku pasek jest pełny: widać, że coś trwa.
                        widthFactor: progress ?? 1,
                        child: ColoredBox(color: c.primary.background),
                      ),
                    ),
                  ),
                Wrap(spacing: m.spacing(4), children: actions),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
