import 'dart:typed_data';

import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/e2ee/screens/e2ee_texts.dart';
import 'package:flutchat/src/media/media_source.dart';
import 'package:flutchat/src/media/upload_manager.dart';
import 'package:flutchat/src/media/uploads_cubit.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

/// Rozmiar pliku dla człowieka: `512 B`, `1,5 KB`, `12 MB`.
String formatFileSize(int bytes, String locale) {
  const units = ['B', 'KB', 'MB', 'GB', 'TB'];
  var value = bytes.toDouble();
  var unit = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit++;
  }
  final number = NumberFormat(unit == 0 ? '0' : '0.#', locale).format(value);
  return '$number ${units[unit]}';
}

/// Dlaczego serwer nie przyjmie pliku [name] (teksty z zasad serwera).
String uploadRejectionText(
  AppLocalizations l10n,
  UploadRejection rejection, {
  required String name,
  required int maxFileSize,
}) => switch (rejection) {
  UploadRejection.disabled => l10n.uploadRejectedDisabled,
  UploadRejection.disabledInDirect => l10n.uploadRejectedDirect,
  UploadRejection.empty => l10n.uploadRejectedEmpty(name),
  UploadRejection.tooLarge => l10n.uploadRejectedTooLarge(
    name,
    formatFileSize(maxFileSize, l10n.localeName),
  ),
  UploadRejection.typeNotAllowed => l10n.uploadRejectedType(name),
};

/// Stan wysyłki w jednym zdaniu.
String uploadStatusText(
  AppLocalizations l10n,
  UploadTask task, {
  required int maxFileSize,
}) => switch (task.phase) {
  UploadPhase.queued => l10n.uploadQueued,
  UploadPhase.uploading when task.preparing => l10n.uploadPreparing,
  UploadPhase.uploading => l10n.uploadProgress(
    ((task.progress ?? 0) * 100).floor(),
  ),
  UploadPhase.confirming || UploadPhase.done => l10n.uploadConfirming,
  UploadPhase.uncertain => l10n.uploadUncertain,
  UploadPhase.failed when task.locationProblem => l10n.uploadLocationFailed,
  UploadPhase.failed => switch (task.error) {
    // Pokój szyfrowany bez gotowych kluczy: plik nie wyszedł, „Ponów” po starcie E2EE.
    RcE2eBlockedException(:final reason) =>
      '${l10n.uploadFailed} ${e2eBlockReasonText(l10n, reason)}',
    _ => l10n.uploadFailed,
  },
  UploadPhase.cancelled => l10n.uploadCancelled,
  UploadPhase.rejected => uploadRejectionText(
    l10n,
    task.rejection ?? UploadRejection.disabled,
    name: task.fileName,
    maxFileSize: maxFileSize,
  ),
};

/// Trwające i nieudane wysyłki pokoju nad polem wiadomości: nazwa, stan z postępem
/// i przyciski przerwij, ponów, usuń z listy. Wysłane znikają same (wiadomość jest już
/// na osi).
class UploadsBar extends StatelessWidget {
  const UploadsBar({
    required this.uploads,
    required this.maxFileSize,
    super.key,
  });

  final UploadsCubit uploads;

  /// `FileUpload_MaxFileSize` do tekstu odmowy.
  final int maxFileSize;

  @override
  Widget build(BuildContext context) {
    final m = RcMetrics.of(context);
    return BlocConsumer<UploadsCubit, List<UploadTask>>(
      bloc: uploads,
      listener: (context, tasks) {
        for (final task in tasks) {
          if (task.phase == UploadPhase.done) uploads.dismiss(task.id);
        }
      },
      builder: (context, tasks) {
        final visible = [
          for (final task in tasks)
            if (task.phase != UploadPhase.done) task,
        ];
        if (visible.isEmpty) return const SizedBox.shrink();
        return Semantics(
          container: true,
          label: context.l10n.uploadsLabel,
          explicitChildNodes: true,
          child: Padding(
            padding: EdgeInsets.only(bottom: m.spacing(4)),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: m.spacing(4),
              children: [
                for (final task in visible)
                  _UploadRow(
                    key: ValueKey(task.id),
                    task: task,
                    uploads: uploads,
                    maxFileSize: maxFileSize,
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _UploadRow extends StatelessWidget {
  const _UploadRow({
    required this.task,
    required this.uploads,
    required this.maxFileSize,
    super.key,
  });

  final UploadTask task;
  final UploadsCubit uploads;
  final int maxFileSize;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final status = uploadStatusText(l10n, task, maxFileSize: maxFileSize);
    final problem =
        task.phase == UploadPhase.failed ||
        task.phase == UploadPhase.rejected ||
        task.phase == UploadPhase.uncertain;
    final progress = task.progress;
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: m.spacing(8),
        vertical: m.spacing(4),
      ),
      decoration: BoxDecoration(
        color: c.surfaceTint,
        borderRadius: BorderRadius.circular(m.radiusMedium),
        border: Border.all(color: c.strokeExtraLight, width: m.borderDefault),
      ),
      child: Row(
        spacing: m.spacing(8),
        children: [
          Icon(
            RcIcons.attachmentFile,
            size: m.iconSize,
            color: c.fontSecondaryInfo,
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              spacing: m.spacing(2),
              children: [
                Text(
                  task.fileName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: t.p2m.copyWith(color: c.fontDefault),
                ),
                Semantics(
                  container: true,
                  // Bez ogłaszania każdego procentu postępu.
                  liveRegion: task.phase != UploadPhase.uploading,
                  child: Text(
                    status,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: t.c1.copyWith(
                      color: problem ? c.fontDanger : c.fontSecondaryInfo,
                    ),
                  ),
                ),
                if (task.locationProblem)
                  Semantics(
                    label: l10n.uploadSendWithLocationNamed(task.fileName),
                    excludeSemantics: true,
                    button: true,
                    child: RcButton(
                      variant: RcButtonVariant.secondaryDanger,
                      size: RcButtonSize.small,
                      onPressed: () => uploads.sendWithLocation(task.id),
                      child: Text(l10n.uploadSendWithLocation),
                    ),
                  ),
                if (task.isActive)
                  ExcludeSemantics(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(m.radiusSmall),
                      child: LinearProgressIndicator(
                        value: progress,
                        minHeight: m.borderLarge,
                        color: c.primary.background,
                        backgroundColor: c.strokeExtraLight,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (task.canCancel)
            RcIconButton(
              icon: RcIcons.cross,
              semanticLabel: l10n.uploadCancelNamed(task.fileName),
              onPressed: () => uploads.cancel(task.id),
            ),
          // Ponowienie przygotowałoby plik tak samo; zamiast niego „Wyślij z położeniem”.
          if (task.canRetry && !task.locationProblem)
            RcIconButton(
              icon: RcIcons.reload,
              semanticLabel: l10n.uploadRetryNamed(task.fileName),
              onPressed: () => uploads.retry(task.id),
            ),
          if (!task.isActive)
            RcIconButton(
              icon: RcIcons.trash,
              semanticLabel: l10n.uploadDismissNamed(task.fileName),
              onPressed: () => uploads.dismiss(task.id),
            ),
        ],
      ),
    );
  }
}

/// Plik do wysłania z opisem z okna potwierdzenia.
typedef UploadChoice = ({MediaSource source, String description});

/// Okno przed wysłaniem plików: podgląd, nazwa i rozmiar, opis każdego pliku, usuwanie
/// pozycji. Plików, których serwer nie przyjmie, nie da się wysłać (widać powód). Zwraca
/// wybrane pliki z opisami albo null, gdy użytkownik zrezygnował.
Future<List<UploadChoice>?> showUploadDialog(
  BuildContext context, {
  required List<MediaSource> files,
  required FileUploadRules rules,
  required bool direct,
}) => showRcModal<List<UploadChoice>>(
  context: context,
  builder: (_) => UploadDialog(files: files, rules: rules, direct: direct),
);

/// Treść okna z [showUploadDialog].
class UploadDialog extends StatefulWidget {
  const UploadDialog({
    required this.files,
    required this.rules,
    required this.direct,
    super.key,
  });

  final List<MediaSource> files;
  final FileUploadRules rules;
  final bool direct;

  @override
  State<UploadDialog> createState() => _UploadDialogState();
}

class _UploadDialogState extends State<UploadDialog> {
  late final _items = [
    for (final file in widget.files)
      (
        source: file,
        description: TextEditingController(),
        rejection: widget.rules.check(
          fileName: file.name,
          size: file.length,
          mimeType: file.mimeType,
          direct: widget.direct,
        ),
        preview: _preview(file),
      ),
  ];

  @override
  void dispose() {
    for (final item in _items) {
      item.description.dispose();
    }
    super.dispose();
  }

  /// Podgląd obrazu niewielkiego pliku; null dla innych plików.
  static Future<Uint8List>? _preview(MediaSource file) {
    final type = effectiveMimeType(file.name, file.mimeType);
    // Większych plików nie czytamy do pamięci tylko po to, żeby pokazać miniaturę.
    const limit = 16 * 1024 * 1024;
    if (!type.startsWith('image/') || type.contains('svg')) return null;
    if (file.length <= 0 || file.length > limit) return null;
    return file
        .openRead()
        .fold<BytesBuilder>(
          BytesBuilder(copy: false),
          (builder, chunk) => builder..add(chunk),
        )
        .then((builder) => builder.takeBytes());
  }

  void _remove(int index) {
    final item = _items.removeAt(index);
    item.description.dispose();
    if (_items.isEmpty) {
      Navigator.of(context).pop();
    } else {
      setState(() {});
    }
  }

  void _send() => Navigator.of(context).pop([
    for (final item in _items)
      if (item.rejection == null)
        (source: item.source, description: item.description.text.trim()),
  ]);

  /// Enter w opisie wysyła jak w polu wiadomości, Shift+Enter (i Enter z innym
  /// modyfikatorem) dodaje linię. Na dotyku Enter zostaje nową linią.
  KeyEventResult _onDescriptionKey(
    KeyEvent event,
    TextEditingController description,
    bool canSend,
  ) {
    final enter =
        event.logicalKey == LogicalKeyboardKey.enter ||
        event.logicalKey == LogicalKeyboardKey.numpadEnter;
    final value = description.value;
    if (event is KeyUpEvent ||
        !enter ||
        RcMetrics.of(context).isTouch ||
        (value.composing.isValid && !value.composing.isCollapsed)) {
      return KeyEventResult.ignored;
    }
    final keys = HardwareKeyboard.instance;
    if (keys.isShiftPressed ||
        keys.isControlPressed ||
        keys.isAltPressed ||
        keys.isMetaPressed) {
      final selection = value.selection.isValid
          ? value.selection
          : TextSelection.collapsed(offset: value.text.length);
      description.value = value.replaced(selection, '\n');
    } else if (canSend) {
      _send();
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final canSend = _items.any((item) => item.rejection == null);
    final thumb = m.spacing(64);
    return RcModal(
      title: l10n.uploadDialogTitle(_items.length),
      closeLabel: l10n.close,
      actions: [
        RcButton(
          variant: RcButtonVariant.secondary,
          size: RcButtonSize.medium,
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        RcButton(
          size: RcButtonSize.medium,
          onPressed: canSend ? _send : null,
          child: Text(l10n.composerSend),
        ),
      ],
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: m.spacing(16),
        children: [
          for (final (index, item) in _items.indexed)
            Column(
              key: ObjectKey(item.source),
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: m.spacing(8),
              children: [
                Row(
                  spacing: m.spacing(12),
                  children: [
                    Container(
                      width: thumb,
                      height: thumb,
                      clipBehavior: Clip.antiAlias,
                      decoration: BoxDecoration(
                        color: c.surfaceTint,
                        borderRadius: BorderRadius.circular(m.radiusMedium),
                        border: Border.all(
                          color: c.strokeExtraLight,
                          width: m.borderDefault,
                        ),
                      ),
                      child: _Thumbnail(preview: item.preview),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: m.spacing(2),
                        children: [
                          Text(
                            item.source.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: t.p2b.copyWith(color: c.fontDefault),
                          ),
                          Text(
                            formatFileSize(item.source.length, l10n.localeName),
                            style: t.c1.copyWith(color: c.fontSecondaryInfo),
                          ),
                          if (item.rejection case final rejection?)
                            Semantics(
                              container: true,
                              liveRegion: true,
                              child: Text(
                                uploadRejectionText(
                                  l10n,
                                  rejection,
                                  name: item.source.name,
                                  maxFileSize: widget.rules.maxFileSize,
                                ),
                                style: t.c1.copyWith(color: c.fontDanger),
                              ),
                            ),
                        ],
                      ),
                    ),
                    RcIconButton(
                      icon: RcIcons.trash,
                      semanticLabel: l10n.uploadRemove(item.source.name),
                      onPressed: () => _remove(index),
                    ),
                  ],
                ),
                if (item.rejection == null)
                  Focus(
                    canRequestFocus: false,
                    skipTraversal: true,
                    onKeyEvent: (_, event) =>
                        _onDescriptionKey(event, item.description, canSend),
                    child: RcTextField(
                      controller: item.description,
                      label: l10n.uploadDescription,
                      placeholder: l10n.uploadDescriptionHint,
                      maxLines: 3,
                      minLines: 1,
                      textCapitalization: TextCapitalization.sentences,
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

class _Thumbnail extends StatelessWidget {
  const _Thumbnail({required this.preview});

  final Future<Uint8List>? preview;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final icon = Center(
      child: Icon(
        RcIcons.attachmentFile,
        size: m.iconSize,
        color: c.fontSecondaryInfo,
      ),
    );
    final future = preview;
    if (future == null) return icon;
    return FutureBuilder<Uint8List>(
      future: future,
      builder: (context, snapshot) => switch (snapshot.data) {
        final bytes? => Image.memory(
          bytes,
          fit: BoxFit.cover,
          excludeFromSemantics: true,
          errorBuilder: (_, _, _) => icon,
        ),
        null => icon,
      },
    );
  }
}
