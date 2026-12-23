import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/media/account_media.dart';
import 'package:flutchat/src/teams/room_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

/// Wybór zespołu, do którego trafi kanał (`ChannelToTeamSelection` oryginału): opis
/// skutków i podpowiedzi `teams.autocomplete` (zespoły publiczne i moje). Zwraca główny
/// pokój wybranego zespołu (z `teamId`) albo null.
Future<RoomSuggestion?> showMoveToTeam(
  BuildContext context, {
  required RcTeamsApi api,
  required AccountMedia media,
}) => showRcModal<RoomSuggestion>(
  context: context,
  builder: (_) => _MoveToTeamDialog(api: api, media: media),
);

class _MoveToTeamDialog extends StatefulWidget {
  const _MoveToTeamDialog({required this.api, required this.media});

  final RcTeamsApi api;
  final AccountMedia media;

  @override
  State<_MoveToTeamDialog> createState() => _MoveToTeamDialogState();
}

class _MoveToTeamDialogState extends State<_MoveToTeamDialog> {
  var _selected = <RoomSuggestion>[];

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final m = RcMetrics.of(context);
    final team = _selected.firstOrNull;
    return RcModal(
      title: l10n.teamMoveTitle,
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
          onPressed: team?.teamId == null
              ? null
              : () => Navigator.pop(context, team),
          child: Text(l10n.teamContinue),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final text in [
            l10n.teamMoveDescription1,
            l10n.teamMoveDescription2,
            l10n.teamMoveDescription3,
            l10n.teamMoveDescription4,
          ]) ...[Text(text), SizedBox(height: m.spacing(8))],
          SizedBox(height: m.spacing(8)),
          RoomPicker(
            label: l10n.teamMoveTeamLabel,
            placeholder: l10n.teamMoveSearchHint,
            emptyText: l10n.teamMoveNone,
            search: widget.api.teamsAutocomplete,
            selected: _selected,
            onChanged: (rooms) => setState(() => _selected = rooms),
            media: widget.media,
            single: true,
            autofocus: true,
          ),
        ],
      ),
    );
  }
}
