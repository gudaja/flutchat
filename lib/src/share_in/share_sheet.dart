import 'dart:async';

import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/links/server_address.dart';
import 'package:flutchat/src/media/file_media_source.dart';
import 'package:flutchat/src/media/media_source.dart';
import 'package:flutchat/src/room/composer/uploads.dart';
import 'package:flutchat/src/room_create/user_picker_cubit.dart';
import 'package:flutchat/src/room_create/user_picker_field.dart';
import 'package:flutchat/src/session/account.dart';
import 'package:flutchat/src/share_in/share_inbox.dart';
import 'package:flutchat/src/share_in/shared_content.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

/// Dokąd poszło udostępnienie.
typedef ShareOutcome = ({Account account, List<String> rids});

/// Otwiera plik z dysku jako [MediaSource]; testy podają atrapę.
typedef ShareFileOpener = Future<MediaSource> Function(
  String path, {
  String? mimeType,
});

/// Wybór plików do wysłania z opisami; domyślnie okno [showUploadDialog] z rozmowy.
typedef ShareUploadChooser = Future<List<UploadChoice>?> Function(
  BuildContext context, {
  required List<MediaSource> files,
  required FileUploadRules rules,
  required bool direct,
});

/// Okno udostępniania (SYS-05): konto (przy kilku), pokoje i osoby jak w przekazywaniu
/// wiadomości, tekst do wysłania i lista plików. Przy plikach „Dalej” otwiera podgląd
/// z opisem każdego pliku ([showUploadDialog]), a pliki idą kolejką wysyłek konta.
///
/// Zwraca, dokąd wysłano; null, gdy użytkownik zrezygnował. Przy zamknięciu okno oddaje
/// paczkę skrzynce ([ShareInbox.track]): kopie bez wysyłek znikają od razu.
Future<ShareOutcome?> showShareSheet(
  BuildContext context, {
  required SharedBatch batch,
  required List<Account> accounts,
  required Account initial,
  required ShareInbox inbox,
  ShareFileOpener openFile = fileMediaSource,
  ShareUploadChooser chooseUploads = showUploadDialog,
}) => showRcModal<ShareOutcome>(
  context: context,
  builder: (_) => ShareSheet(
    batch: batch,
    accounts: accounts,
    initial: initial,
    inbox: inbox,
    openFile: openFile,
    chooseUploads: chooseUploads,
  ),
);

/// Treść okna z [showShareSheet].
class ShareSheet extends StatefulWidget {
  const ShareSheet({
    required this.batch,
    required this.accounts,
    required this.initial,
    required this.inbox,
    this.openFile = fileMediaSource,
    this.chooseUploads = showUploadDialog,
    super.key,
  });

  final SharedBatch batch;
  final List<Account> accounts;
  final Account initial;
  final ShareInbox inbox;
  final ShareFileOpener openFile;
  final ShareUploadChooser chooseUploads;

  @override
  State<ShareSheet> createState() => _ShareSheetState();
}

class _ShareSheetState extends State<ShareSheet> {
  late Account _account = widget.initial;
  late final _text = TextEditingController(text: widget.batch.text ?? '');
  UserPickerCubit? _picker;
  List<RoomEntry> _rooms = const [];
  ServerSettings _settings = const ServerSettings({});
  bool _useRealName = false;
  bool _busy = false;
  List<String> _failed = const [];
  String? _error;

  /// Kolejne wczytanie pokoi; spóźnione (po zmianie konta) jest pomijane.
  int _loading = 0;

  @override
  void initState() {
    super.initState();
    _text.addListener(_changed);
    unawaited(_load(_account));
  }

  /// Wysyłki plików z tej paczki (także do adresatów, do których poszło przed błędem innego).
  final _uploads = <ShareUpload>[];

  /// Pokoje, do których już poszło przy poprzedniej, częściowo nieudanej próbie.
  final _sentTo = <String>[];

  /// Okno zamknął użytkownik (wysłanie, „Anuluj”, krzyżyk, wstecz, tło). Bez tego zniknęło
  /// samo: nawigacja aplikacji zastąpiła ekrany pod nim (np. tuż po wczytaniu sesji).
  bool _popped = false;

  @override
  void dispose() {
    // O kopie dba od teraz skrzynka: bez wysyłek znikają od razu, z wysyłkami po ich końcu.
    // Okno zamknięte bez decyzji użytkownika oddaje paczkę do ponownego pokazania.
    if (_popped || _uploads.isNotEmpty) {
      widget.inbox.track(widget.batch, _uploads);
    } else {
      widget.inbox.putBack(widget.batch);
    }
    _text.dispose();
    unawaited(_picker?.close());
    super.dispose();
  }

  void _changed() => setState(() {});

  Future<void> _load(Account account) async {
    final ticket = ++_loading;
    final old = _picker;
    setState(() {
      _picker = null;
      _failed = const [];
      _error = null;
    });
    unawaited(old?.close());
    List<RoomEntry> rooms;
    ServerSettings settings;
    try {
      rooms = await account.data.rooms.watchRooms().first;
      settings = await account.data.watchSettings().first;
    } on Object catch (error) {
      debugPrint('Udostępnianie, pokoje: ${error.runtimeType}');
      rooms = const [];
      settings = const ServerSettings({});
    }
    if (!mounted || ticket != _loading) return;
    setState(() {
      _rooms = rooms;
      _settings = settings;
      _useRealName = settings.useRealName;
      _picker = UserPickerCubit(
        rest: account.api,
        myId: account.session.userId,
        rooms: _matching,
      );
    });
  }

  /// Pokoje z listy konta po nazwie, bez nieprzyjętych zaproszeń (jak w przekazywaniu).
  List<Recipient> _matching(String query) {
    final text = query.trim().toLowerCase();
    return [
      for (final entry in _rooms)
        if (!entry.subscription.isInvite)
          if (entry
                  .title(useRealName: _useRealName)
                  .toLowerCase()
                  .contains(text) ||
              entry.subscription.name.toLowerCase().contains(text))
            Recipient.room(entry, useRealName: _useRealName),
    ];
  }

  void _selectAccount(Account account) {
    if (account == _account || _busy) return;
    setState(() => _account = account);
    unawaited(_load(account));
  }

  bool get _hasFiles => widget.batch.files.isNotEmpty;

  bool _canSend(List<Recipient> selected) =>
      !_busy &&
      selected.isNotEmpty &&
      (_hasFiles || _text.text.trim().isNotEmpty);

  static bool _isDirect(Recipient recipient) =>
      recipient.user != null || recipient.entry?.type == RoomType.direct;

  Future<void> _send() async {
    final picker = _picker;
    if (picker == null || !_canSend(picker.state.selected)) return;
    final account = _account;
    final recipients = picker.state.selected;
    final l10n = context.l10n;
    setState(() {
      _busy = true;
      _failed = const [];
      _error = null;
    });

    // Pliki najpierw: rezygnacja w podglądzie wraca do tego okna, nic nie wysyłając.
    List<UploadChoice>? chosen;
    if (_hasFiles) {
      final List<MediaSource> sources;
      try {
        sources = [
          for (final file in widget.batch.files)
            await widget.openFile(file.path, mimeType: file.mimeType),
        ];
      } on Object catch (error) {
        debugPrint('Udostępnianie, pliki: ${error.runtimeType}');
        if (mounted) {
          setState(() {
            _busy = false;
            _error = l10n.shareFilesMissing;
          });
        }
        return;
      }
      if (!mounted) return;
      chosen = await widget.chooseUploads(
        context,
        files: sources,
        rules: FileUploadRules.fromSettings(_settings),
        direct: recipients.any(_isDirect),
      );
      if (!mounted) return;
      if (chosen == null || chosen.isEmpty) {
        setState(() => _busy = false);
        return;
      }
    }

    final text = _text.text.trim();
    final failed = <Recipient>[];
    final rids = <String>[];
    final manager = account.media.uploads;
    for (final recipient in recipients) {
      try {
        final rid =
            recipient.rid ??
            await account.data.rooms.openDirectMessage([recipient.username!]);
        // Tekst przez kolejkę wiadomości (wysyłka bez sieci, ponawianie).
        if (text.isNotEmpty) await account.data.messages.send(rid, text);
        for (final choice in chosen ?? const <UploadChoice>[]) {
          final task = manager.add(
            rid,
            choice.source,
            description: choice.description.isEmpty ? null : choice.description,
            direct: _isDirect(recipient),
          );
          _uploads.add((manager: manager, rid: rid, taskId: task.id));
        }
        rids.add(rid);
      } on RcException catch (error) {
        debugPrint('Udostępnianie: ${error.runtimeType}');
        failed.add(recipient);
      }
    }
    if (!mounted) return;
    if (failed.isEmpty) {
      Navigator.of(context)
          .pop((account: account, rids: [..._sentTo, ...rids]));
      return;
    }
    // Udane już poszły: zostają tylko nieudani adresaci (i te same pliki).
    _sentTo.addAll(rids);
    picker.setSelected(failed);
    setState(() {
      _busy = false;
      _failed = [for (final r in failed) r.label];
    });
  }

  @override
  Widget build(BuildContext context) => PopScope<Object?>(
    onPopInvokedWithResult: (didPop, _) {
      if (didPop) _popped = true;
    },
    child: _modal(context, _picker),
  );

  Widget _modal(BuildContext context, UserPickerCubit? picker) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    return RcModal(
      title: l10n.shareTitle,
      closeLabel: l10n.close,
      actions: [
        RcButton(
          variant: RcButtonVariant.secondary,
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        if (picker == null)
          RcButton(onPressed: null, child: Text(_sendLabel(l10n)))
        else
          BlocSelector<UserPickerCubit, UserPickerState, List<Recipient>>(
            bloc: picker,
            selector: (state) => state.selected,
            builder: (context, selected) => RcButton(
              onPressed: _canSend(selected) ? _send : null,
              child: Text(_sendLabel(l10n)),
            ),
          ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        spacing: m.spacing(16),
        children: [
          if (widget.accounts.length > 1) _accounts(context),
          if (picker == null)
            Center(child: RcLoadingIndicator(label: l10n.loading))
          else
            UserPickerField(
              key: ObjectKey(picker),
              cubit: picker,
              media: _account.media,
              label: l10n.forwardTo,
              placeholder: l10n.forwardToHint,
            ),
          RcTextField(
            controller: _text,
            label: l10n.shareMessage,
            placeholder: _hasFiles
                ? l10n.shareMessageOptionalHint
                : l10n.shareMessageHint,
            maxLines: 6,
            minLines: 1,
            textCapitalization: TextCapitalization.sentences,
          ),
          if (_hasFiles || widget.batch.skipped.isNotEmpty) _files(context),
          if (_failed.isNotEmpty || _error != null)
            Semantics(
              container: true,
              liveRegion: true,
              child: Text(
                _error ?? l10n.shareFailed(_failed.join(', ')),
                style: t.p2.copyWith(color: c.fontDanger),
              ),
            ),
        ],
      ),
    );
  }

  String _sendLabel(AppLocalizations l10n) =>
      _hasFiles ? l10n.shareNext : l10n.composerSend;

  Widget _accounts(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    return Semantics(
      container: true,
      label: l10n.shareAccount,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: m.fieldLabelGap,
        children: [
          ExcludeSemantics(
            child: Text(
              l10n.shareAccount,
              style: t.p2m.copyWith(color: c.fontTitlesLabels),
            ),
          ),
          Wrap(
            spacing: m.spacing(8),
            runSpacing: m.spacing(8),
            children: [
              for (final account in widget.accounts)
                Semantics(
                  selected: account == _account,
                  inMutuallyExclusiveGroup: true,
                  child: RcButton(
                    variant: account == _account
                        ? RcButtonVariant.primary
                        : RcButtonVariant.secondary,
                    size: RcButtonSize.small,
                    onPressed: () => _selectAccount(account),
                    child: Text(shareAccountLabel(account.session)),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _files(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final tooMany = widget.batch.skipped
        .where((s) => s.reason == ShareSkipReason.tooMany)
        .length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: m.spacing(4),
      children: [
        Text(
          l10n.shareFiles(widget.batch.files.length),
          style: t.p2m.copyWith(color: c.fontTitlesLabels),
        ),
        for (final file in widget.batch.files)
          Row(
            spacing: m.spacing(8),
            children: [
              Icon(
                RcIcons.attachment,
                size: m.iconSizeSmall,
                color: c.fontHint,
              ),
              Expanded(
                child: Text(
                  file.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: t.p2.copyWith(color: c.fontDefault),
                ),
              ),
              Text(
                formatFileSize(file.size, l10n.localeName),
                style: t.c1.copyWith(color: c.fontSecondaryInfo),
              ),
            ],
          ),
        for (final skipped in widget.batch.skipped)
          if (skipped.reason != ShareSkipReason.tooMany)
            Text(
              shareSkippedText(l10n, skipped),
              style: t.c1.copyWith(color: c.fontDanger),
            ),
        if (tooMany > 0)
          Text(
            l10n.shareSkippedTooMany(tooMany),
            style: t.c1.copyWith(color: c.fontDanger),
          ),
      ],
    );
  }
}

/// Konto w oknie udostępniania: login i serwer.
String shareAccountLabel(Session session) =>
    '${session.me.username} · ${serverLabel(session.baseUrl)}';

/// Dlaczego pliku nie ma wśród wysyłanych.
String shareSkippedText(AppLocalizations l10n, SkippedFile file) {
  final name = file.name ?? l10n.shareUnnamedFile;
  return switch (file.reason) {
    ShareSkipReason.forbidden => l10n.shareSkippedForbidden(name),
    ShareSkipReason.tooLarge => l10n.shareSkippedTooLarge(
      name,
      file.size == null ? '' : formatFileSize(file.size!, l10n.localeName),
    ),
    ShareSkipReason.unreadable => l10n.shareSkippedUnreadable(name),
    ShareSkipReason.tooMany => l10n.shareSkippedTooMany(1),
  };
}
