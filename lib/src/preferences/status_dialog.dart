import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/preferences/preference_fields.dart';
import 'package:flutchat/src/preferences/status_cubit.dart';
import 'package:flutchat/src/rooms/room_list_pane.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

/// „do 14:30” dziś, „do 24.12 14:30” innego dnia.
String statusUntilLabel(
  AppLocalizations l10n,
  DateTime expiresAt, {
  required DateTime now,
}) {
  final local = expiresAt.toLocal();
  final today =
      local.year == now.year &&
      local.month == now.month &&
      local.day == now.day;
  final time = DateFormat.Hm(l10n.localeName).format(local);
  return l10n.statusUntil(
    today ? time : '${DateFormat.Md(l10n.localeName).format(local)} $time',
  );
}

/// Okno „Własny status” (`EditStatusModal`): obecność, opis i po jakim czasie go wyczyścić.
/// [presences]: obecności do wyboru, w kolejności menu.
Future<void> showStatusDialog(
  BuildContext context,
  StatusCubit status, {
  List<UserPresence> presences = const [
    UserPresence.online,
    UserPresence.away,
    UserPresence.busy,
    UserPresence.offline,
  ],
}) => showRcModal<void>(
  context: context,
  builder: (_) => BlocProvider.value(
    value: status,
    child: StatusDialog(presences: presences),
  ),
);

class StatusDialog extends StatefulWidget {
  const StatusDialog({
    this.presences = const [
      UserPresence.online,
      UserPresence.away,
      UserPresence.busy,
      UserPresence.offline,
    ],
    super.key,
  });

  final List<UserPresence> presences;

  @override
  State<StatusDialog> createState() => _StatusDialogState();
}

class _StatusDialogState extends State<StatusDialog> {
  late final StatusCubit _cubit = context.read<StatusCubit>();
  late final _text = TextEditingController(text: _cubit.state.status.text);
  late UserPresence _presence = _cubit.state.status.presence;
  StatusDuration _duration = StatusDuration.forever;
  DateTime? _customAt;
  bool _saving = false;
  bool _failed = false;

  bool get _expiryDisabled =>
      _presence == UserPresence.online && _text.text.trim().isEmpty;

  bool get _customMissing =>
      _duration == StatusDuration.custom &&
      (_customAt == null || !_customAt!.isAfter(DateTime.now()));

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _chooseDuration(StatusDuration duration) async {
    if (duration != StatusDuration.custom) {
      setState(() => _duration = duration);
      return;
    }
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      firstDate: now,
      lastDate: now.add(const Duration(days: 365)),
      initialDate: now,
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(now.add(const Duration(hours: 1))),
    );
    if (time == null || !mounted) return;
    setState(() {
      _duration = duration;
      _customAt = DateTime(
        date.year,
        date.month,
        date.day,
        time.hour,
        time.minute,
      );
    });
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _failed = false;
    });
    final duration = _expiryDisabled ? StatusDuration.forever : _duration;
    final ok = await _cubit.setOwn(
      _presence,
      text: _text.text,
      expiresAt: duration.expiresAt(DateTime.now(), at: _customAt),
    );
    if (!mounted) return;
    if (ok) {
      Navigator.pop(context);
    } else {
      setState(() {
        _saving = false;
        _failed = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final customAt = _customAt;
    final durations = [
      (StatusDuration.forever, l10n.statusDurationForever),
      (StatusDuration.minutes30, l10n.statusDuration30Minutes),
      (StatusDuration.hour1, l10n.statusDuration1Hour),
      (
        StatusDuration.custom,
        customAt == null || _duration != StatusDuration.custom
            ? l10n.statusDurationCustom
            : statusUntilLabel(l10n, customAt, now: DateTime.now()),
      ),
    ];
    return RcModal(
      title: l10n.statusDialogTitle,
      closeLabel: l10n.close,
      actions: [
        RcButton(
          variant: RcButtonVariant.secondary,
          size: RcButtonSize.medium,
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        RcButton(
          size: RcButtonSize.medium,
          onPressed: _saving || _customMissing ? null : _save,
          child: Text(l10n.statusSave),
        ),
      ],
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PreferenceSelect<UserPresence>(
            label: l10n.statusPresence,
            value: _presence,
            options: [
              for (final presence in {...widget.presences, _presence})
                (presence, presenceLabel(l10n, presence)),
            ],
            onChanged: (presence) => setState(() => _presence = presence),
          ),
          SizedBox(height: m.spacing(16)),
          RcTextField(
            controller: _text,
            label: l10n.statusText,
            placeholder: presenceLabel(l10n, _presence),
            description: l10n.statusTextHint,
            autofocus: true,
            inputFormatters: [
              LengthLimitingTextInputFormatter(statusTextMaxLength),
            ],
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) {
              if (!_saving && !_customMissing) _save();
            },
          ),
          SizedBox(height: m.spacing(16)),
          PreferenceSelect<StatusDuration>(
            label: l10n.statusClearAfter,
            description: l10n.statusClearAfterHint,
            value: _expiryDisabled ? StatusDuration.forever : _duration,
            options: durations,
            onChanged: _expiryDisabled ? null : _chooseDuration,
          ),
          if (_failed) ...[
            SizedBox(height: m.spacing(8)),
            Semantics(
              container: true,
              liveRegion: true,
              child: Text(
                l10n.statusSaveFailed,
                style: t.p2.copyWith(color: c.fontDanger),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
