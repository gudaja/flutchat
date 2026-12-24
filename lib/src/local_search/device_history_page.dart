import 'dart:async';

import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/local_search/archive_files.dart';
import 'package:flutchat/src/local_search/archive_transfer.dart';
import 'package:flutchat/src/local_search/archive_transfer_cubit.dart';
import 'package:flutchat/src/local_search/archive_transfer_section.dart';
import 'package:flutchat/src/local_search/device_files_section.dart';
import 'package:flutchat/src/local_search/device_history_cubit.dart';
import 'package:flutchat/src/local_search/device_history_rooms.dart';
import 'package:flutchat/src/local_search/left_rooms_section.dart';
import 'package:flutchat/src/preferences/preference_fields.dart';
import 'package:flutchat/src/profile/account_nav.dart';
import 'package:flutchat/src/room/content/file_card.dart';
import 'package:flutchat/src/room_info/panel_parts.dart';
import 'package:flutchat/src/rooms/room_list_cubit.dart';
import 'package:flutchat/src/session/account.dart';
import 'package:flutchat/src/session/session_cubit.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

/// Najkrótszy termin przechowywania z ustawień serwera w dniach (kanały, grupy prywatne,
/// rozmowy bezpośrednie); null, gdy serwer nie usuwa wiadomości po terminie. Pokój może
/// mieć własną politykę (`RetentionPolicy.of`).
int? retentionDays(ServerSettings settings) {
  if (!settings.flag('RetentionPolicy_Enabled')) return null;
  final days = [
    for (final kind in ['Channels', 'Groups', 'DMs'])
      if (settings.flag('RetentionPolicy_AppliesTo$kind'))
        if (settings.values['RetentionPolicy_TTL_$kind'] case final num ms
            when ms > 0)
          (ms / Duration.millisecondsPerDay).ceil(),
  ];
  return days.isEmpty ? null : days.reduce((a, b) => a < b ? a : b);
}

/// `/konto/historia`: „Historia na tym urządzeniu”. Zachowywanie historii (domyślnie
/// wyłączone): włączone samo pobiera wszystkie pokoje (ARC-07) z postępem, stanem
/// „aktualna”, wstrzymaniem i listą pokoi z wyłączeniami. Pobieranie wybranych pokoi bez
/// zachowywania (sprzed ARC-07) zostaje z „Pobierz”. Opuszczone pokoje (ARC-09), kopie
/// plików, przeniesienie historii na inne urządzenie, zajęte miejsce i usunięcie
/// zachowanych wiadomości.
class DeviceHistoryPage extends StatelessWidget {
  const DeviceHistoryPage({
    this.web = kIsWeb,
    this.picker = const PlatformArchiveFiles(),
    super.key,
  });

  /// W przeglądarce dane mogą zniknąć bez udziału aplikacji: strona o tym ostrzega.
  final bool web;

  /// Okna zapisu i wyboru pliku archiwum.
  final ArchiveFiles picker;

  @override
  Widget build(BuildContext context) {
    final account = context.select<SessionCubit, Account?>(
      (cubit) => cubit.state.account,
    );
    final archive = account?.archive;
    if (archive == null) return const SizedBox.shrink();
    final media = account!.media;
    final kept = web ? null : media.kept;
    return MultiBlocProvider(
      key: ObjectKey(account),
      providers: [
        BlocProvider(
          create: (_) => DeviceHistoryCubit(
            archive,
            rooms: account.data.rooms.watchRooms(includeHidden: true),
            kept: kept,
            activity: media.keeper?.activity,
          ),
        ),
        BlocProvider(create: (_) => LeftRoomsCubit(archive)),
        BlocProvider(
          create: (_) => ArchiveTransferCubit(
            ArchiveTransfer(
              archive: archive,
              server: account.session.baseUrl,
              userId: account.session.userId,
              kept: kept,
              keeper: kept == null ? null : media.keeper,
            ),
            picker,
          ),
        ),
      ],
      child: _HistoryView(web: web, files: kept != null, picker: picker),
    );
  }
}

class _HistoryView extends StatelessWidget {
  const _HistoryView({
    required this.web,
    required this.files,
    required this.picker,
  });

  final bool web;

  /// Kopie plików są możliwe (poza przeglądarką).
  final bool files;
  final ArchiveFiles picker;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final state = context.watch<DeviceHistoryCubit>().state;
    final settings = context.select<RoomListCubit, ServerSettings>(
      (cubit) => cubit.state.settings,
    );
    final days = retentionDays(settings);
    final note = t.c1.copyWith(color: c.fontHint);
    Widget heading(String text) => Semantics(
      header: true,
      child: Text(text, style: t.h4.copyWith(color: c.fontTitlesLabels)),
    );
    return AccountPageFrame(
      title: l10n.deviceHistoryTitle,
      children: [
        if (web) ...[
          DecoratedBox(
            decoration: BoxDecoration(
              color: c.statusBackgroundWarning2,
              borderRadius: BorderRadius.circular(m.radiusDefault),
            ),
            child: Padding(
              padding: EdgeInsets.all(m.spacing(12)),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: m.spacing(8),
                children: [
                  Icon(RcIcons.warning, size: m.iconSize, color: c.fontDefault),
                  Expanded(
                    child: Text(
                      l10n.deviceHistoryWeb,
                      style: t.p2.copyWith(color: c.fontDefault),
                    ),
                  ),
                ],
              ),
            ),
          ),
          SizedBox(height: m.spacing(24)),
        ],
        if (state.failed) ...[
          Semantics(
            container: true,
            liveRegion: true,
            child: Text(
              l10n.deviceHistoryFailed,
              style: t.p2.copyWith(color: c.fontDanger),
            ),
          ),
          SizedBox(height: m.spacing(16)),
        ],
        PreferenceToggle(
          label: l10n.deviceHistoryKeep,
          description: l10n.deviceHistoryKeepBody,
          value: state.enabled ?? false,
          onChanged: state.enabled == null
              ? null
              : (value) => unawaited(_setEnabled(context, enabled: value)),
        ),
        SizedBox(height: m.spacing(8)),
        Text(
          days == null
              ? l10n.deviceHistoryNoPolicy
              : l10n.deviceHistoryPolicy(days),
          style: note,
        ),
        const AccountDivider(),
        if (state.enabled ?? false) ...[
          // Automat: bez „Pobierz”, z listą pokoi.
          heading(l10n.deviceHistoryAuto),
          SizedBox(height: m.spacing(16)),
          const _Download(),
          const AccountDivider(),
          heading(l10n.deviceHistoryRooms),
          SizedBox(height: m.spacing(8)),
          const DeviceHistoryRooms(),
          const AccountDivider(),
        ] else if (state.progress.rooms.isNotEmpty) ...[
          // Pokoje pobierane bez zachowywania (wybór sprzed automatu).
          heading(l10n.deviceHistoryDownload),
          SizedBox(height: m.spacing(8)),
          Text(
            l10n.deviceHistoryDownloadBody,
            style: t.p2.copyWith(color: c.fontDefault),
          ),
          SizedBox(height: m.spacing(16)),
          const _Download(),
          const AccountDivider(),
        ],
        if (context.select<LeftRoomsCubit, bool>(
          (cubit) => cubit.state.isNotEmpty,
        )) ...[
          const LeftRoomsSection(),
          const AccountDivider(),
        ],
        if (web || files) ...[
          DeviceFilesSection(available: files),
          const AccountDivider(),
        ],
        // Przywrócone wiadomości nie zmieniają postępu pobierania, więc liczby miejsca
        // trzeba odświeżyć po przywróceniu.
        BlocListener<ArchiveTransferCubit, ArchiveTransferState>(
          listenWhen: (before, now) =>
              now.outcome == TransferOutcome.restored &&
              before.outcome != TransferOutcome.restored,
          listener: (context, _) =>
              unawaited(context.read<DeviceHistoryCubit>().loadUsage()),
          child: ArchiveTransferSection(files: files, picker: picker),
        ),
        const AccountDivider(),
        heading(l10n.deviceHistoryStorage),
        SizedBox(height: m.spacing(8)),
        if (state.usage case final usage?) ...[
          Text(
            l10n.deviceHistoryUsage(
              _count(l10n, usage.messages),
              _count(l10n, usage.archived),
              fileSizeText(l10n.localeName, usage.bytes),
            ),
            style: t.p2.copyWith(color: c.fontDefault),
          ),
          SizedBox(height: m.spacing(16)),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: RcButton(
              variant: RcButtonVariant.secondaryDanger,
              size: RcButtonSize.medium,
              onPressed: usage.archived == 0
                  ? null
                  : () => unawaited(_clear(context)),
              child: Text(l10n.deviceHistoryClear),
            ),
          ),
        ],
      ],
    );
  }

  /// Przed włączeniem: treść będzie leżeć na urządzeniu bez szyfrowania bazy.
  Future<void> _setEnabled(
    BuildContext context, {
    required bool enabled,
  }) async {
    final l10n = context.l10n;
    final cubit = context.read<DeviceHistoryCubit>();
    if (enabled &&
        !await confirmAction(
          context,
          title: l10n.deviceHistoryEnableTitle,
          body: l10n.deviceHistoryEnableBody,
          confirm: l10n.deviceHistoryEnableConfirm,
          danger: false,
        )) {
      return;
    }
    await cubit.setEnabled(enabled: enabled);
  }

  Future<void> _clear(BuildContext context) async {
    final l10n = context.l10n;
    final cubit = context.read<DeviceHistoryCubit>();
    final confirmed = await confirmAction(
      context,
      title: l10n.deviceHistoryClearTitle,
      body: l10n.deviceHistoryClearBody,
      confirm: l10n.deviceHistoryClearConfirm,
    );
    if (confirmed) await cubit.clearArchived();
  }
}

String _count(AppLocalizations l10n, int value) =>
    NumberFormat.decimalPattern(l10n.localeName).format(value);

/// Pobieranie historii: postęp, stan i przyciski. Przy włączonym zachowywaniu (automat) bez
/// „Pobierz” i „Przestań pobierać”, ze stanem „aktualna” z chwilą ostatniego sprawdzenia.
class _Download extends StatelessWidget {
  const _Download();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final cubit = context.read<DeviceHistoryCubit>();
    final progress = context
        .select<DeviceHistoryCubit, ArchiveDownloadProgress>(
          (cubit) => cubit.state.progress,
        );
    final auto = context.select<DeviceHistoryCubit, bool>(
      (cubit) => cubit.state.enabled ?? false,
    );
    // Pokoje dołączone po poprzednim pobraniu: „Pobierz” je doda. Zaproszeń archiwum
    // nie pobiera (zlecenie od razu znika).
    final missing = context.select<RoomListCubit, bool>(
      (list) => list.state.rooms.any(
        (entry) =>
            !entry.subscription.isInvite &&
            !progress.rooms.containsKey(entry.rid),
      ),
    );
    final listed = context.select<RoomListCubit, bool>(
      (list) => list.state.status == RoomListStatus.ready,
    );
    final total = progress.rooms.length;
    final started = total > 0;
    // Bez żadnego pokoju (poza zaproszeniami) pasek postępu nie ma czego pokazać.
    final noRooms = auto && !started && listed && !missing;
    // Pokoje są, ale wszystkie wyłączone: bez tekstu sekcja byłaby pusta.
    final excludedAll = context.select<DeviceHistoryCubit, bool>((cubit) {
      final state = cubit.state;
      return state.rooms.isNotEmpty &&
          state.rooms.every((entry) => state.excluded.contains(entry.rid));
    });
    final allExcluded = auto && !started && excludedAll;
    final checked = progress.checkedAt;
    final status = !started
        ? null
        : progress.paused
        ? l10n.deviceHistoryPaused
        : progress.done && auto && checked != null
        ? l10n.deviceHistoryUpToDate(
            DateFormat.yMMMd(l10n.localeName)
                .add_Hm()
                .format(checked.toLocal()),
          )
        : progress.done
        ? l10n.deviceHistoryDone
        : progress.waitingForNetwork
        ? l10n.deviceHistoryWaiting
        : auto
        ? l10n.deviceHistoryWorking
        : null;
    Widget button(
      String label,
      VoidCallback onPressed, {
      RcButtonVariant variant = RcButtonVariant.secondary,
    }) => RcButton(
      variant: variant,
      size: RcButtonSize.medium,
      onPressed: onPressed,
      child: Text(label),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: m.spacing(8),
      children: [
        if (noRooms || allExcluded)
          Semantics(
            container: true,
            liveRegion: true,
            child: Text(
              allExcluded
                  ? l10n.deviceHistoryAllExcluded
                  : l10n.deviceHistoryNoRooms,
              style: t.p2.copyWith(color: c.fontDefault),
            ),
          ),
        if (started) ...[
          ExcludeSemantics(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(m.radiusSmall),
              child: LinearProgressIndicator(
                value: progress.roomsDone / total,
                minHeight: m.borderLarge,
                color: c.primary.background,
                backgroundColor: c.strokeExtraLight,
              ),
            ),
          ),
          Semantics(
            container: true,
            liveRegion: true,
            child: Text(
              [
                l10n.deviceHistoryProgress(
                  progress.roomsDone,
                  total,
                  _count(l10n, progress.messages),
                ),
                ?status,
              ].join(' '),
              style: t.p2.copyWith(color: c.fontDefault),
            ),
          ),
        ],
        Wrap(
          spacing: m.spacing(8),
          runSpacing: m.spacing(8),
          children: [
            if (!auto && (!started || (progress.done && missing)))
              button(
                l10n.deviceHistoryStart,
                () => unawaited(cubit.download()),
                variant: RcButtonVariant.primary,
              ),
            if (started && !progress.done && progress.paused)
              button(
                l10n.deviceHistoryResume,
                () => unawaited(cubit.resume()),
                variant: RcButtonVariant.primary,
              )
            else if (started && !progress.done)
              button(l10n.deviceHistoryPause, () => unawaited(cubit.pause())),
            if (started && !auto)
              button(l10n.deviceHistoryCancel, () => unawaited(cubit.cancel())),
          ],
        ),
      ],
    );
  }
}
