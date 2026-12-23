import 'dart:async';
import 'dart:math' as math;

import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/app/routes.dart';
import 'package:flutchat/src/directory/directory_search_cubit.dart';
import 'package:flutchat/src/directory/directory_texts.dart';
import 'package:flutchat/src/session/account.dart';
import 'package:flutchat/src/session/session_cubit.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

/// Otwiera okno „Nowa rozmowa” (RL-09, SRCH-02) dla zalogowanego konta, a po wyborze
/// przechodzi do pokoju. Na wąskim ekranie okno zajmuje cały ekran.
Future<void> showNewChat(BuildContext context) async {
  final account = context.read<SessionCubit>().state.account;
  if (account == null) return;
  final rid = await showRcModal<String>(
    context: context,
    builder: (_) => NewChatDialog(account: account),
  );
  if (rid != null && context.mounted) context.go(Routes.room(rid));
}

/// Szukanie osób i pokoi. Kliknięcie pokoju otwiera go, osoby się zaznacza: jedna to
/// rozmowa bezpośrednia, kilka to rozmowa grupowa. Zamyka się z identyfikatorem pokoju.
class NewChatDialog extends StatefulWidget {
  const NewChatDialog({required this.account, super.key});

  final Account account;

  @override
  State<NewChatDialog> createState() => _NewChatDialogState();
}

class _NewChatDialogState extends State<NewChatDialog> {
  // Osoby z osobnego wyszukiwania (`peopleOnly`): także te, z którymi rozmowa już jest,
  // bo do rozmowy grupowej można je dodać tak samo jak nowe.
  late final _rooms = _cubit(peopleOnly: false);
  late final _people = _cubit(peopleOnly: true);
  String? _openError;
  final _rowKeys = <String, GlobalKey>{};

  DirectorySearchCubit _cubit({required bool peopleOnly}) =>
      DirectorySearchCubit(
        account: widget.account.data,
        rest: widget.account.api,
        me: widget.account.session.me,
        peopleOnly: peopleOnly,
      );

  @override
  void dispose() {
    unawaited(_rooms.close());
    unawaited(_people.close());
    super.dispose();
  }

  void _search(String text) {
    _rooms.search(text);
    // „#” zawęża wyniki do pokoi, więc osób wtedy nie szukamy.
    _people.search(text.trim().startsWith('#') ? '' : text);
  }

  void _retry() {
    unawaited(_rooms.retry());
    unawaited(_people.retry());
  }

  void _toggle(UserRef user) {
    setState(() => _openError = null);
    _people.toggle(user);
  }

  Future<void> _start() async {
    final state = _people.state;
    setState(() => _openError = null);
    final result = await _people.openSelected();
    if (!mounted) return;
    switch (result) {
      case OpenDirectDone(:final rid):
        Navigator.of(context).pop(rid);
      case OpenDirectFailed(:final failure):
        setState(
          () => _openError = directoryOpenFailureText(
            context.l10n,
            failure,
            maxSelected: state.maxSelected,
          ),
        );
      case OpenDirectIgnored():
        break;
    }
  }

  @override
  Widget build(BuildContext context) =>
      BlocBuilder<DirectorySearchCubit, DirectorySearchState>(
        bloc: _rooms,
        builder: (context, rooms) =>
            BlocBuilder<DirectorySearchCubit, DirectorySearchState>(
              bloc: _people,
              builder: (context, people) =>
                  _build(context, _merge(rooms, people)),
            ),
      );

  /// Jeden stan z obu wyszukiwań: pokoje i kanały z pierwszego, osoby i wybór z drugiego.
  static DirectorySearchState _merge(
    DirectorySearchState rooms,
    DirectorySearchState people,
  ) {
    final statuses = {rooms.status, people.status};
    return DirectorySearchState(
      query: rooms.query,
      status: statuses.contains(DirectorySearchStatus.failed)
          ? DirectorySearchStatus.failed
          : statuses.contains(DirectorySearchStatus.searching)
          ? DirectorySearchStatus.searching
          : rooms.status,
      myRooms: rooms.myRooms,
      people: [
        for (final user in people.people)
          if (!people.isSelected(user.id)) user,
      ],
      channels: rooms.channels,
      failure: rooms.failure ?? people.failure,
      selected: people.selected,
      maxSelected: people.maxSelected,
      opening: people.opening,
      useRealName: rooms.useRealName,
    );
  }

  Widget _build(BuildContext context, DirectorySearchState state) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final gap = SizedBox(height: m.spacing(16));
    final status = directoryStatusText(l10n, state);
    final selection = directorySelectionText(l10n, state);
    final note = t.c1.copyWith(color: c.fontSecondaryInfo);

    Widget person(UserRef user) {
      final selected = state.isSelected(user.id);
      final name = state.nameOf(user);
      // Obok nazwy druga postać: login przy nazwiskach, nazwisko przy loginach.
      final other = state.useRealName ? '@${user.username}' : user.name ?? '';
      // Wysokość i wcięcie jak w wierszach pokoi obok; na dotyku pole wyboru ma
      // większy obszar trafienia, który zjada część wcięcia.
      final inset = math.max(
        0.0,
        m.menuItemPaddingH - math.max(0.0, m.minTapTarget - m.checkboxSize) / 2,
      );
      return Container(
        // Zaznaczona osoba przechodzi do „Wybrano”, a odznaczona z powrotem do wyników;
        // ten sam klucz przenosi wiersz razem z fokusem klawiatury.
        key: _rowKeys.putIfAbsent(user.id, GlobalKey.new),
        constraints: BoxConstraints(minHeight: m.menuItemHeight),
        padding: EdgeInsetsDirectional.only(start: inset),
        alignment: AlignmentDirectional.centerStart,
        child: RcCheckbox(
          value: selected,
          onChanged: state.opening || (!selected && !state.canSelectMore)
              ? null
              : (_) => _toggle(user),
          label: Text.rich(
            TextSpan(
              text: name,
              children: [
                if (other.isNotEmpty && other != name)
                  TextSpan(text: ' $other', style: note),
              ],
            ),
          ),
        ),
      );
    }

    Widget room(String rid, String title, RoomType type) => RcMenuItemTile(
      item: RcMenuItem(value: rid, label: title, icon: _roomIcon(type)),
      onPressed: state.opening ? null : () => Navigator.of(context).pop(rid),
    );

    List<Widget> section(String title, List<Widget> rows) => [
      gap,
      Semantics(
        header: true,
        child: Text(title, style: t.c2.copyWith(color: c.fontHint)),
      ),
      SizedBox(height: m.spacing(4)),
      ...rows,
    ];

    return RcModal(
      title: l10n.directoryTitle,
      closeLabel: l10n.close,
      actions: [
        RcButton(
          variant: RcButtonVariant.secondary,
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        RcButton(
          onPressed: state.selected.isEmpty || state.opening ? null : _start,
          child: Text(l10n.directoryStartConversation),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.directoryHelp),
          gap,
          RcSearchField(
            label: l10n.directorySearchHint,
            placeholder: l10n.directorySearchHint,
            clearLabel: l10n.directoryClearSearch,
            autofocus: true,
            onChanged: _search,
            // Enter z wybranymi osobami od razu zakłada rozmowę.
            onSubmitted: (_) {
              if (state.selected.isNotEmpty) unawaited(_start());
            },
          ),
          if (_openError case final error?) ...[
            gap,
            Semantics(
              container: true,
              liveRegion: true,
              child: Text(error, style: t.p2.copyWith(color: c.fontDanger)),
            ),
          ],
          // Strzałki przesuwają fokus po wybranych osobach i wynikach tak jak Tab.
          Shortcuts(
            shortcuts: const {
              SingleActivator(LogicalKeyboardKey.arrowDown): NextFocusIntent(),
              SingleActivator(LogicalKeyboardKey.arrowUp):
                  PreviousFocusIntent(),
            },
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (selection != null)
                  ...section(selection, [
                    for (final user in state.selected) person(user),
                  ]),
                if (!state.canSelectMore) ...[
                  SizedBox(height: m.spacing(4)),
                  Text(directoryLimitText(l10n, state), style: note),
                ],
                if (state.myRooms.isNotEmpty)
                  ...section(l10n.directorySectionMyRooms, [
                    for (final entry in state.myRooms)
                      room(entry.rid, state.titleOf(entry), entry.type),
                  ]),
                if (state.people.isNotEmpty)
                  ...section(l10n.directorySectionPeople, [
                    for (final user in state.people) person(user),
                  ]),
                if (state.channels.isNotEmpty)
                  ...section(l10n.directorySectionChannels, [
                    for (final channel in state.channels)
                      room(
                        channel.id,
                        channel.friendlyName ?? channel.name ?? channel.id,
                        channel.type,
                      ),
                  ]),
              ],
            ),
          ),
          if (status != null) ...[
            gap,
            Semantics(
              container: true,
              liveRegion: true,
              child: Text(
                status,
                style: t.p2.copyWith(
                  color: state.status == DirectorySearchStatus.failed
                      ? c.fontDanger
                      : c.fontSecondaryInfo,
                ),
              ),
            ),
          ],
          if (state.status == DirectorySearchStatus.failed) ...[
            SizedBox(height: m.spacing(8)),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: RcButton(
                variant: RcButtonVariant.secondary,
                size: RcButtonSize.medium,
                onPressed: _retry,
                child: Text(l10n.retry),
              ),
            ),
          ],
        ],
      ),
    );
  }

  static IconData _roomIcon(RoomType type) => switch (type) {
    RoomType.direct => RcIcons.at,
    RoomType.privateGroup => RcIcons.hashtagLock,
    RoomType.omnichannel => RcIcons.livechat,
    RoomType.channel || RoomType.unknown => RcIcons.hashtag,
  };
}
