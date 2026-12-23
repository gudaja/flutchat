import 'dart:async';

import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/local_search/device_history_cubit.dart';
import 'package:flutchat/src/media/file_keeper.dart';
import 'package:flutchat/src/preferences/preference_fields.dart';
import 'package:flutchat/src/room/content/file_card.dart';
import 'package:flutchat/src/room_info/panel_parts.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

const _mb = 1024 * 1024;
const _gb = 1024 * _mb;

/// Limity miejsca na kopie i pojedynczego pliku do wyboru; 0: bez limitu (null w ustawieniach,
/// bo menu oddaje null po zamknięciu bez wyboru).
const keptLimits = [500 * _mb, 2 * _gb, 10 * _gb, 0];
const keptFileLimits = [10 * _mb, 100 * _mb, _gb, 0];

/// „Pliki na tym urządzeniu” (ARC-03): tryb kopii, limity, zajęte miejsce i usunięcie kopii.
/// W przeglądarce ([available] fałsz) tylko wyjaśnienie, czemu kopii nie ma.
class DeviceFilesSection extends StatelessWidget {
  const DeviceFilesSection({required this.available, super.key});

  final bool available;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final body = t.p2.copyWith(color: c.fontDefault);
    final heading = Semantics(
      header: true,
      child: Text(
        l10n.deviceHistoryFiles,
        style: t.h4.copyWith(color: c.fontTitlesLabels),
      ),
    );
    if (!available) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: m.spacing(8),
        children: [
          heading,
          Text(l10n.deviceHistoryFilesWeb, style: body),
        ],
      );
    }
    final cubit = context.read<DeviceHistoryCubit>();
    final state = context.watch<DeviceHistoryCubit>().state;
    final files = state.files;
    String limit(int bytes) => bytes == 0
        ? l10n.deviceHistoryFilesNoLimit
        : fileSizeText(l10n.localeName, bytes);
    int? setting(int bytes) => bytes == 0 ? null : bytes;
    void change(KeptFilesSettings next) =>
        unawaited(cubit.setFileSettings(next));
    final status = [
      l10n.deviceHistoryFilesUsage(
        state.keptCount,
        fileSizeText(l10n.localeName, state.keptBytes),
      ),
      if (files?.mode != KeptFilesMode.off && state.enabled == true)
        switch (state.activity) {
          KeeperActivity.copying => l10n.deviceHistoryFilesCopying,
          KeeperActivity.waitingForUnmetered => l10n.deviceHistoryFilesMetered,
          KeeperActivity.idle => null,
        },
    ].nonNulls.join(' ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        heading,
        SizedBox(height: m.spacing(8)),
        Text(l10n.deviceHistoryFilesBody, style: body),
        SizedBox(height: m.spacing(16)),
        PreferenceSelect<KeptFilesMode>(
          label: l10n.deviceHistoryFilesMode,
          description: state.enabled == false
              ? l10n.deviceHistoryFilesNeedsKeep
              : null,
          value: files?.mode ?? KeptFilesMode.off,
          options: [
            (KeptFilesMode.off, l10n.deviceHistoryFilesOff),
            (KeptFilesMode.images, l10n.deviceHistoryFilesImages),
            (KeptFilesMode.all, l10n.deviceHistoryFilesAll),
          ],
          onChanged: files == null
              ? null
              : (mode) => change(files.copyWith(mode: mode)),
        ),
        SizedBox(height: m.spacing(16)),
        PreferenceSelect<int>(
          label: l10n.deviceHistoryFilesLimit,
          description: l10n.deviceHistoryFilesLimitBody,
          value: files?.maxBytes ?? 0,
          options: [for (final bytes in keptLimits) (bytes, limit(bytes))],
          onChanged: files == null
              ? null
              : (bytes) =>
                    change(files.copyWith(maxBytes: () => setting(bytes))),
        ),
        SizedBox(height: m.spacing(16)),
        PreferenceSelect<int>(
          label: l10n.deviceHistoryFilesFileLimit,
          value: files?.maxFileBytes ?? 0,
          options: [for (final bytes in keptFileLimits) (bytes, limit(bytes))],
          onChanged: files == null
              ? null
              : (bytes) =>
                    change(files.copyWith(maxFileBytes: () => setting(bytes))),
        ),
        SizedBox(height: m.spacing(16)),
        Semantics(
          container: true,
          liveRegion: true,
          child: Text(status, style: body),
        ),
        SizedBox(height: m.spacing(16)),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: RcButton(
            variant: RcButtonVariant.secondaryDanger,
            size: RcButtonSize.medium,
            onPressed: state.keptCount == 0
                ? null
                : () => unawaited(_clear(context)),
            child: Text(l10n.deviceHistoryFilesClear),
          ),
        ),
      ],
    );
  }

  Future<void> _clear(BuildContext context) async {
    final l10n = context.l10n;
    final cubit = context.read<DeviceHistoryCubit>();
    final confirmed = await confirmAction(
      context,
      title: l10n.deviceHistoryFilesClearTitle,
      body: l10n.deviceHistoryFilesClearBody,
      confirm: l10n.deviceHistoryClearConfirm,
    );
    if (confirmed) await cubit.clearKept();
  }
}
