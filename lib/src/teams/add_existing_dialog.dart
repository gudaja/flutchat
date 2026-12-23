import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/session/account.dart';
import 'package:flutchat/src/teams/room_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

/// Okno „Dodaj istniejące kanały” (`AddExistingModal` oryginału): podpowiedzi
/// `rooms.autocomplete.availableForTeams` (kanały i grupy, których jestem właścicielem,
/// spoza zespołów). Zwraca id wybranych pokoi albo null.
Future<List<String>?> showAddExistingChannels(
  BuildContext context, {
  required Account account,
  required RcTeamsApi api,
}) => showRcModal<List<String>>(
  context: context,
  builder: (_) => _AddExistingDialog(account: account, api: api),
);

class _AddExistingDialog extends StatefulWidget {
  const _AddExistingDialog({required this.account, required this.api});

  final Account account;
  final RcTeamsApi api;

  @override
  State<_AddExistingDialog> createState() => _AddExistingDialogState();
}

class _AddExistingDialogState extends State<_AddExistingDialog> {
  var _selected = <RoomSuggestion>[];

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return RcModal(
      title: l10n.teamAddExistingTitle,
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
          onPressed: _selected.isEmpty
              ? null
              : () => Navigator.pop(context, [
                  for (final room in _selected) room.id,
                ]),
          child: Text(l10n.teamAddExistingAdd),
        ),
      ],
      child: RoomPicker(
        label: l10n.teamAddExistingLabel,
        placeholder: l10n.teamAddExistingHint,
        emptyText: l10n.teamAddExistingNone,
        search: widget.api.roomsAvailableForTeams,
        selected: _selected,
        onChanged: (rooms) => setState(() => _selected = rooms),
        media: widget.account.media,
        autofocus: true,
      ),
    );
  }
}
