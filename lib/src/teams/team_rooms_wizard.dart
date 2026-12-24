import 'dart:async';

import 'package:flutchat/src/app/failures.dart';
import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/teams/team_texts.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

/// Treść kroku potwierdzenia: wybrane kanały i pozostałe.
typedef TeamRoomsConfirmBody = Widget Function(
  BuildContext context,
  List<TeamRoom> selected,
  List<TeamRoom> rest,
);

/// Dwuetapowe okno zespołu z wyborem kanałów (kreatory `TeamsLeave`, `DeleteTeam`,
/// `ConvertToChannel` i `RemoveUsersFirstStep` oryginału).
///
/// Najpierw wczytuje kanały z [load]; gdy są, pokazuje tabelę z zaznaczaniem (kanały,
/// w których ktoś jest ostatnim właścicielem, są wyłączone z ostrzeżeniem
/// [lastOwnerWarning]; bez niego, np. przy usuwaniu kanałów, nie ma tej blokady), a potem
/// potwierdzenie. Bez kanałów od razu pyta o potwierdzenie.
/// Zwraca id zaznaczonych kanałów albo null po anulowaniu.
Future<List<String>?> showTeamRoomsWizard(
  BuildContext context, {
  required String title,
  required String chooseBody,
  required Future<List<TeamRoom>> Function() load,
  required String? lastOwnerWarning,
  required TeamRoomsConfirmBody confirmBody,
  required String confirmLabel,
  String? confirmTitle,
  String? warning,
  bool danger = true,
}) => showRcModal<List<String>>(
  context: context,
  builder: (_) => _TeamRoomsWizard(
    title: title,
    chooseBody: chooseBody,
    load: load,
    lastOwnerWarning: lastOwnerWarning,
    confirmBody: confirmBody,
    confirmLabel: confirmLabel,
    confirmTitle: confirmTitle,
    warning: warning,
    danger: danger,
  ),
);

class _TeamRoomsWizard extends StatefulWidget {
  const _TeamRoomsWizard({
    required this.title,
    required this.chooseBody,
    required this.load,
    required this.lastOwnerWarning,
    required this.confirmBody,
    required this.confirmLabel,
    required this.confirmTitle,
    required this.warning,
    required this.danger,
  });

  final String title;
  final String chooseBody;
  final Future<List<TeamRoom>> Function() load;
  final String? lastOwnerWarning;
  final TeamRoomsConfirmBody confirmBody;
  final String confirmLabel;
  final String? confirmTitle;
  final String? warning;
  final bool danger;

  @override
  State<_TeamRoomsWizard> createState() => _TeamRoomsWizardState();
}

enum _Step { loading, failed, choose, confirm }

/// Kanał wyłączony z wyboru: ktoś jest w nim ostatnim właścicielem, a kreator tego pilnuje.
bool _blocked(String? lastOwnerWarning, TeamRoom room) =>
    lastOwnerWarning != null && room.isLastOwner;

class _TeamRoomsWizardState extends State<_TeamRoomsWizard> {
  _Step _step = _Step.loading;
  Failure? _failure;
  List<TeamRoom> _rooms = const [];
  final _selected = <String>{};

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    setState(() {
      _step = _Step.loading;
      _failure = null;
    });
    try {
      final rooms = await widget.load();
      if (!mounted) return;
      setState(() {
        _rooms = rooms;
        _step = rooms.isEmpty ? _Step.confirm : _Step.choose;
      });
    } on RcException catch (error) {
      if (!mounted) return;
      setState(() {
        _failure = Failure.fromRc(error);
        _step = _Step.failed;
      });
    }
  }

  List<TeamRoom> get _selectable => [
    for (final room in _rooms)
      if (!_blocked(widget.lastOwnerWarning, room)) room,
  ];

  void _toggle(TeamRoom room, bool on) =>
      setState(() => on ? _selected.add(room.id) : _selected.remove(room.id));

  void _toggleAll(bool on) => setState(() {
    _selected.clear();
    if (on) _selected.addAll(_selectable.map((room) => room.id));
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    // Przy działaniu niszczącym fokus na „Anuluj” albo „Wstecz”, nie na potwierdzeniu.
    final danger = widget.danger;
    RcButton cancelButton({bool autofocus = false}) => RcButton(
      variant: RcButtonVariant.secondary,
      size: RcButtonSize.medium,
      autofocus: autofocus,
      onPressed: () => Navigator.pop(context),
      child: Text(l10n.cancel),
    );
    final cancel = cancelButton();
    return switch (_step) {
      _Step.loading => RcModal(
        title: widget.title,
        closeLabel: l10n.close,
        actions: [cancel],
        child: _Loading(text: l10n.teamChannelsLoading),
      ),
      _Step.failed => RcModal(
        title: widget.title,
        closeLabel: l10n.close,
        actions: [
          cancel,
          RcButton(
            size: RcButtonSize.medium,
            onPressed: () => unawaited(_load()),
            child: Text(l10n.retry),
          ),
        ],
        child: Text(teamFailureMessage(l10n, _failure!)),
      ),
      _Step.choose => RcModal(
        title: widget.title,
        closeLabel: l10n.close,
        actions: [
          cancel,
          RcButton(
            size: RcButtonSize.medium,
            autofocus: true,
            onPressed: () => setState(() => _step = _Step.confirm),
            child: Text(l10n.teamContinue),
          ),
        ],
        child: _Choose(
          warning: widget.warning,
          body: widget.chooseBody,
          rooms: _rooms,
          selected: _selected,
          selectable: _selectable.length,
          lastOwnerWarning: widget.lastOwnerWarning,
          onToggle: _toggle,
          onToggleAll: _toggleAll,
        ),
      ),
      // Klucz: przyciski kroku wyboru nie przechodzą (z fokusem) do potwierdzenia.
      _Step.confirm => RcModal(
        key: const ValueKey(_Step.confirm),
        title: widget.confirmTitle ?? widget.title,
        closeLabel: l10n.close,
        actions: [
          if (_rooms.isEmpty)
            cancelButton(autofocus: danger)
          else
            RcButton(
              variant: RcButtonVariant.secondary,
              size: RcButtonSize.medium,
              autofocus: danger,
              onPressed: () => setState(() => _step = _Step.choose),
              child: Text(l10n.teamBack),
            ),
          RcButton(
            variant: danger ? RcButtonVariant.danger : RcButtonVariant.primary,
            size: RcButtonSize.medium,
            autofocus: !danger,
            onPressed: () => Navigator.pop(context, [
              for (final room in _rooms)
                if (_selected.contains(room.id)) room.id,
            ]),
            child: Text(widget.confirmLabel),
          ),
        ],
        child: widget.confirmBody(
          context,
          [
            for (final room in _rooms)
              if (_selected.contains(room.id)) room,
          ],
          [
            for (final room in _rooms)
              if (!_selected.contains(room.id)) room,
          ],
        ),
      ),
    };
  }
}

class _Loading extends StatelessWidget {
  const _Loading({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final m = RcMetrics.of(context);
    return Semantics(
      container: true,
      liveRegion: true,
      label: text,
      child: Row(
        children: [
          SizedBox.square(
            dimension: m.iconSize,
            child: RcLoadingIndicator(label: context.l10n.loading),
          ),
          SizedBox(width: m.spacing(12)),
          Expanded(child: ExcludeSemantics(child: Text(text))),
        ],
      ),
    );
  }
}

class _Choose extends StatelessWidget {
  const _Choose({
    required this.warning,
    required this.body,
    required this.rooms,
    required this.selected,
    required this.selectable,
    required this.lastOwnerWarning,
    required this.onToggle,
    required this.onToggleAll,
  });

  final String? warning;
  final String body;
  final List<TeamRoom> rooms;
  final Set<String> selected;
  final int selectable;
  final String? lastOwnerWarning;
  final void Function(TeamRoom room, bool on) onToggle;
  final ValueChanged<bool> onToggleAll;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final all = selectable > 0 && selected.length == selectable;
    final dates = DateFormat.yMd(l10n.localeName);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (warning case final warning?) ...[
          Text(warning, style: t.p2b.copyWith(color: c.fontDanger)),
          SizedBox(height: m.spacing(8)),
        ],
        Text(body),
        SizedBox(height: m.spacing(16)),
        // Nagłówek tabeli: „zaznacz wszystkie” i kolumny jak w oryginale.
        Row(
          children: [
            Expanded(
              child: RcCheckbox(
                value: selected.isEmpty ? false : (all ? true : null),
                tristate: true,
                onChanged: selectable == 0 ? null : (_) => onToggleAll(!all),
                semanticLabel: l10n.teamSelectAll,
                label: ExcludeSemantics(
                  child: Text(
                    l10n.teamChannelName,
                    style: t.c2.copyWith(color: c.fontHint),
                  ),
                ),
              ),
            ),
            ExcludeSemantics(
              child: Text(
                l10n.teamJoinedAt,
                style: t.c2.copyWith(color: c.fontHint),
              ),
            ),
          ],
        ),
        const RcDivider(),
        for (final room in rooms)
          Padding(
            padding: EdgeInsets.symmetric(vertical: m.spacing(4)),
            child: Row(
              children: [
                Expanded(
                  child: RcCheckbox(
                    value: selected.contains(room.id),
                    onChanged: _blocked(lastOwnerWarning, room)
                        ? null
                        : (on) => onToggle(room, on ?? false),
                    label: Row(
                      children: [
                        Icon(
                          room.private ? RcIcons.hashLock : RcIcons.hash,
                          size: m.iconSizeSmall,
                          color: c.fontSecondaryInfo,
                        ),
                        SizedBox(width: m.spacing(4)),
                        Flexible(
                          child: Text(
                            room.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (lastOwnerWarning case final warning?
                            when room.isLastOwner) ...[
                          SizedBox(width: m.spacing(4)),
                          RcTooltip(
                            message: warning,
                            child: Semantics(
                              label: warning,
                              child: Icon(
                                RcIcons.infoCircled,
                                size: m.iconSizeSmall,
                                color: c.fontDanger,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                if (room.createdAt case final created?) ...[
                  SizedBox(width: m.spacing(8)),
                  Text(
                    dates.format(created.toLocal()),
                    style: t.c1.copyWith(color: c.fontSecondaryInfo),
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

/// Lista nazw kanałów pod nagłówkiem [heading] (krok potwierdzenia usunięcia zespołu).
class TeamRoomNames extends StatelessWidget {
  const TeamRoomNames({required this.heading, required this.rooms, super.key});

  final String heading;
  final List<TeamRoom> rooms;

  @override
  Widget build(BuildContext context) {
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    return Padding(
      padding: EdgeInsets.only(top: m.spacing(12)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(heading, style: t.p2b),
          SizedBox(height: m.spacing(4)),
          Text(rooms.map((room) => room.title).join(', ')),
        ],
      ),
    );
  }
}
