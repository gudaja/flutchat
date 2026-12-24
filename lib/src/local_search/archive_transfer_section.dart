import 'dart:async';

import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/local_search/archive_files.dart';
import 'package:flutchat/src/local_search/archive_transfer.dart';
import 'package:flutchat/src/local_search/archive_transfer_cubit.dart';
import 'package:flutchat/src/room/content/file_card.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

/// Najkrótsze hasło pliku archiwum.
const archivePasswordMinLength = 8;

/// „Przeniesienie na inne urządzenie” (ARC-04): zapis historii do pliku zaszyfrowanego
/// hasłem i przywrócenie z takiego pliku, ze stanem i wynikiem ogłaszanym czytnikowi.
class ArchiveTransferSection extends StatelessWidget {
  const ArchiveTransferSection({
    required this.files,
    required this.picker,
    super.key,
  });

  /// Czy można dołączyć kopie plików.
  final bool files;
  final ArchiveFiles picker;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final state = context.watch<ArchiveTransferCubit>().state;
    final body = t.p2.copyWith(color: c.fontDefault);
    final status = _status(l10n, state);
    final failed = switch (state.outcome) {
      null || TransferOutcome.exported || TransferOutcome.restored => false,
      _ => true,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            l10n.deviceHistoryTransfer,
            style: t.h4.copyWith(color: c.fontTitlesLabels),
          ),
        ),
        SizedBox(height: m.spacing(8)),
        Text(l10n.deviceHistoryTransferBody, style: body),
        SizedBox(height: m.spacing(16)),
        Wrap(
          spacing: m.spacing(8),
          runSpacing: m.spacing(8),
          children: [
            RcButton(
              variant: RcButtonVariant.secondary,
              size: RcButtonSize.medium,
              onPressed: state.busy ? null : () => unawaited(_export(context)),
              child: Text(l10n.deviceHistoryTransferExport),
            ),
            RcButton(
              variant: RcButtonVariant.secondary,
              size: RcButtonSize.medium,
              onPressed: state.busy ? null : () => unawaited(_restore(context)),
              child: Text(l10n.deviceHistoryTransferRestore),
            ),
          ],
        ),
        if (status != null) ...[
          SizedBox(height: m.spacing(16)),
          Semantics(
            container: true,
            liveRegion: true,
            child: Text(
              status,
              style: failed ? body.copyWith(color: c.fontDanger) : body,
            ),
          ),
        ],
      ],
    );
  }

  static String? _status(AppLocalizations l10n, ArchiveTransferState state) {
    String count(int value) =>
        NumberFormat.decimalPattern(l10n.localeName).format(value);
    return switch (state.phase) {
      TransferPhase.exporting => l10n.deviceHistoryTransferExporting(
        count(state.messages),
      ),
      TransferPhase.checking => l10n.deviceHistoryTransferChecking(
        state.percent,
      ),
      TransferPhase.restoring => l10n.deviceHistoryTransferRestoring(
        state.percent,
      ),
      TransferPhase.idle => switch (state.outcome) {
        null => null,
        TransferOutcome.exported when state.locked > 0 =>
          l10n.deviceHistoryTransferExportedLocked(
            count(state.messages),
            count(state.locked),
          ),
        TransferOutcome.exported => l10n.deviceHistoryTransferExported(
          count(state.messages),
        ),
        TransferOutcome.restored => [
          if (state.skipped > 0)
            l10n.deviceHistoryTransferRestoredSkipped(
              count(state.messages),
              count(state.files),
              count(state.skipped),
            )
          else
            l10n.deviceHistoryTransferRestored(
              count(state.messages),
              count(state.files),
            ),
          if (state.locked > 0)
            l10n.deviceHistoryTransferRestoredLocked(count(state.locked)),
        ].join(' '),
        TransferOutcome.notArchive => l10n.deviceHistoryTransferNotArchive,
        TransferOutcome.unsupported => l10n.deviceHistoryTransferUnsupported,
        TransferOutcome.wrongPassword =>
          l10n.deviceHistoryTransferWrongPassword,
        TransferOutcome.corrupted => l10n.deviceHistoryTransferCorrupted,
        TransferOutcome.otherAccount => l10n.deviceHistoryTransferOtherAccount,
        TransferOutcome.exportFailed => l10n.deviceHistoryTransferExportFailed,
        TransferOutcome.restoreFailed =>
          l10n.deviceHistoryTransferRestoreFailed,
      },
    };
  }

  Future<void> _export(BuildContext context) async {
    final cubit = context.read<ArchiveTransferCubit>();
    final choice = await showRcModal<({String password, bool files})>(
      context: context,
      builder: (context) => _ExportDialog(files: files),
    );
    if (choice == null) return;
    await cubit.export(choice.password, files: choice.files);
  }

  Future<void> _restore(BuildContext context) async {
    final cubit = context.read<ArchiveTransferCubit>();
    final file = await picker.pick();
    if (file == null) return;
    try {
      if (!context.mounted) return;
      final password = await showRcModal<String>(
        context: context,
        builder: (context) => _RestoreDialog(name: file.name),
      );
      if (password == null || !context.mounted) return;
      await cubit.restore(
        file,
        password,
        onLarge: (large) async => context.mounted
            ? showRcModal<bool>(
                context: context,
                builder: (context) => _LargeFilesDialog(large: large),
              )
            : null,
      );
    } finally {
      await picker.release();
    }
  }
}

class _ExportDialog extends StatefulWidget {
  const _ExportDialog({required this.files});

  final bool files;

  @override
  State<_ExportDialog> createState() => _ExportDialogState();
}

class _ExportDialogState extends State<_ExportDialog> {
  final _password = TextEditingController();
  final _repeat = TextEditingController();
  final _repeatFocus = FocusNode();
  var _files = false;

  /// Błędy pokazywane dopiero po próbie zapisu.
  var _tried = false;

  @override
  void dispose() {
    _password.dispose();
    _repeat.dispose();
    _repeatFocus.dispose();
    super.dispose();
  }

  void _submit() {
    setState(() => _tried = true);
    if (_passwordError != null || _repeatError != null) return;
    Navigator.pop(context, (password: _password.text, files: _files));
  }

  void _recheck(String _) {
    if (_tried) setState(() {});
  }

  String? get _passwordError =>
      _tried && _password.text.length < archivePasswordMinLength
      ? context.l10n.deviceHistoryTransferTooShort
      : null;

  String? get _repeatError => _tried && _repeat.text != _password.text
      ? context.l10n.deviceHistoryTransferMismatch
      : null;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final m = RcMetrics.of(context);
    return RcModal(
      title: l10n.deviceHistoryTransferExportTitle,
      closeLabel: l10n.close,
      actions: [
        RcButton(
          variant: RcButtonVariant.secondary,
          size: RcButtonSize.medium,
          onPressed: () => Navigator.maybePop(context),
          child: Text(l10n.cancel),
        ),
        RcButton(
          size: RcButtonSize.medium,
          onPressed: _submit,
          child: Text(l10n.deviceHistoryTransferSave),
        ),
      ],
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.deviceHistoryTransferExportBody),
          SizedBox(height: m.spacing(16)),
          RcPasswordField(
            controller: _password,
            label: l10n.deviceHistoryTransferPassword,
            showLabel: l10n.loginShowPassword,
            hideLabel: l10n.loginHidePassword,
            errorText: _passwordError,
            autofocus: true,
            autofillHints: const [AutofillHints.newPassword],
            textInputAction: TextInputAction.next,
            onChanged: _recheck,
            onSubmitted: (_) => _repeatFocus.requestFocus(),
          ),
          SizedBox(height: m.spacing(16)),
          RcPasswordField(
            controller: _repeat,
            focusNode: _repeatFocus,
            label: l10n.deviceHistoryTransferRepeat,
            showLabel: l10n.loginShowPassword,
            hideLabel: l10n.loginHidePassword,
            errorText: _repeatError,
            autofillHints: const [AutofillHints.newPassword],
            textInputAction: TextInputAction.done,
            onChanged: _recheck,
            onSubmitted: (_) => _submit(),
          ),
          if (widget.files) ...[
            SizedBox(height: m.spacing(16)),
            RcCheckbox(
              value: _files,
              onChanged: (value) => setState(() => _files = value ?? false),
              label: Text(l10n.deviceHistoryTransferFiles),
            ),
          ],
        ],
      ),
    );
  }
}

class _RestoreDialog extends StatefulWidget {
  const _RestoreDialog({required this.name});

  final String name;

  @override
  State<_RestoreDialog> createState() => _RestoreDialogState();
}

class _RestoreDialogState extends State<_RestoreDialog> {
  final _password = TextEditingController();

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  void _submit() {
    if (_password.text.isEmpty) return;
    Navigator.pop(context, _password.text);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final m = RcMetrics.of(context);
    return RcModal(
      title: l10n.deviceHistoryTransferRestoreTitle,
      closeLabel: l10n.close,
      actions: [
        RcButton(
          variant: RcButtonVariant.secondary,
          size: RcButtonSize.medium,
          onPressed: () => Navigator.maybePop(context),
          child: Text(l10n.cancel),
        ),
        ListenableBuilder(
          listenable: _password,
          builder: (context, _) => RcButton(
            size: RcButtonSize.medium,
            onPressed: _password.text.isEmpty ? null : _submit,
            child: Text(l10n.deviceHistoryTransferRestoreConfirm),
          ),
        ),
      ],
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.deviceHistoryTransferRestoreBody(widget.name)),
          SizedBox(height: m.spacing(16)),
          RcPasswordField(
            controller: _password,
            label: l10n.deviceHistoryTransferPassword,
            showLabel: l10n.loginShowPassword,
            hideLabel: l10n.loginHidePassword,
            autofocus: true,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _submit(),
          ),
        ],
      ),
    );
  }
}

/// Kopie większe niż limit jednego pliku: przywrócić mimo limitu, pominąć albo zamknąć
/// (przywracanie przerwane bez zmian).
class _LargeFilesDialog extends StatelessWidget {
  const _LargeFilesDialog({required this.large});

  final LargeFiles large;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final locale = l10n.localeName;
    return RcModal(
      title: l10n.deviceHistoryTransferLargeTitle,
      closeLabel: l10n.close,
      actions: [
        RcButton(
          variant: RcButtonVariant.secondary,
          size: RcButtonSize.medium,
          onPressed: () => Navigator.pop(context, false),
          child: Text(l10n.deviceHistoryTransferLargeSkip),
        ),
        RcButton(
          size: RcButtonSize.medium,
          onPressed: () => Navigator.pop(context, true),
          child: Text(l10n.deviceHistoryTransferLargeRestore),
        ),
      ],
      child: Text(
        l10n.deviceHistoryTransferLargeBody(
          fileSizeText(locale, large.limit),
          NumberFormat.decimalPattern(locale).format(large.count),
          fileSizeText(locale, large.bytes),
        ),
      ),
    );
  }
}
