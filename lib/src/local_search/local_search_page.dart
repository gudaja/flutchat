import 'dart:async';

import 'package:flutchat/src/app/failures.dart';
import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/app/routes.dart';
import 'package:flutchat/src/local_search/left_rooms_section.dart';
import 'package:flutchat/src/local_search/message_search_cubit.dart';
import 'package:flutchat/src/local_search/search_hit_tile.dart';
import 'package:flutchat/src/local_search/search_operators.dart';
import 'package:flutchat/src/room/clock.dart';
import 'package:flutchat/src/room/left_room.dart';
import 'package:flutchat/src/room/panels/lists/message_list_panel.dart';
import 'package:flutchat/src/room/panels/room_panels.dart';
import 'package:flutchat/src/room/text/texts.dart';
import 'package:flutchat/src/room/timeline.dart';
import 'package:flutchat/src/rooms/room_list_cubit.dart';
import 'package:flutchat/src/rooms/room_list_pane.dart';
import 'package:flutchat/src/rooms/search_key.dart';
import 'package:flutchat/src/session/account.dart';
import 'package:flutchat/src/session/session_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

/// Adres wiadomości: odpowiedź w wątku spoza kanału w panelu wątku, inna na osi pokoju.
String messageLocation(Message message) {
  final thread = message.threadId;
  final location = thread != null && !message.showInChannel
      ? Routes.roomPanel(message.rid, RoomPanelIds.thread, thread)
      : Routes.room(message.rid);
  return Routes.withMessage(location, message.id);
}

/// Zakres dat na urządzeniu, np. „12 marca 2026”.
String deviceRangeDate(
  AppLocalizations l10n,
  DateTime oldest, {
  MessageDateFormats formats = const MessageDateFormats(),
  LocalTime toLocal = deviceLocalTime,
}) => messageDateText(l10n, CalendarDay.of(toLocal(oldest)), formats: formats);

/// `/szukaj`: szukanie wiadomości we wszystkich pokojach w bazie urządzenia (SRCH-06), jak
/// panel „Szukaj wiadomości” oryginału, ale dla całego konta: pole, filtry osoby, pokoju,
/// daty i plików, zakres dat na urządzeniu i wyniki z wyróżnionymi trafieniami. Wynik
/// prowadzi do wiadomości, także gdy serwer już jej nie ma.
class LocalSearchPage extends StatelessWidget {
  const LocalSearchPage({
    this.initialText,
    this.toLocal = deviceLocalTime,
    super.key,
  });

  /// Tekst z adresu ([Routes.searchParam]).
  final String? initialText;
  final LocalTime toLocal;

  @override
  Widget build(BuildContext context) {
    final account = context.select<SessionCubit, Account?>(
      (cubit) => cubit.state.account,
    );
    if (account == null) return const SizedBox.shrink();
    // Opuszczone pokoje z historią na urządzeniu (ARC-09) też są przeszukiwane.
    return BlocProvider(
      key: ObjectKey(account),
      create: (_) => LeftRoomsCubit(account.archive),
      child: _SearchView(
        account: account,
        initialText: initialText,
        toLocal: toLocal,
      ),
    );
  }
}

class _SearchView extends StatefulWidget {
  const _SearchView({
    required this.account,
    required this.initialText,
    required this.toLocal,
  });

  final Account account;
  final String? initialText;
  final LocalTime toLocal;

  @override
  State<_SearchView> createState() => _SearchViewState();
}

class _SearchViewState extends State<_SearchView> {
  late final MessageSearchCubit _cubit = context.read<MessageSearchCubit>();
  late final _text = TextEditingController(text: _cubit.state.text);
  final _focus = FocusNode(debugLabel: 'Szukaj w wiadomościach');

  void _takeFocus() {
    if (_cubit.takeFocusRequest()) _focus.requestFocus();
  }

  /// Pokoje konta i opuszczone do operatora `w:`: nazwa i imię i nazwisko (rozmowy
  /// bezpośrednie).
  List<SearchRoom> _rooms() {
    final rooms = [
      ...context.read<RoomListCubit>().state.rooms,
      for (final left in context.read<LeftRoomsCubit>().state) left.entry,
    ];
    return [
      for (final entry in rooms) ...{
        for (final real in [true, false])
          (rid: entry.rid, name: entry.title(useRealName: real)),
      },
    ];
  }

  /// Tekst zmieniony przez cubit (wybór w filtrze usunął operator): pole za nim.
  void _syncText(String text) {
    if (_text.text == text) return;
    _text.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }

  @override
  void initState() {
    super.initState();
    _cubit.rooms = _rooms;
    final initial = widget.initialText;
    // Nowe szukanie, a nie powrót z wiadomości do wyników: fokus w polu także na ekranie
    // dotykowym (klawiatura ekranowa od razu, jak w oryginale).
    final opened =
        _cubit.state.status == MessageSearchStatus.idle ||
        (initial != null && initial != _cubit.state.text);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final requested = _cubit.takeFocusRequest();
      if (requested || opened) _focus.requestFocus();
    });
    if (initial != null && initial != _cubit.state.text) {
      _text.text = initial;
      _cubit.setText(initial);
    } else if (_cubit.state.status != MessageSearchStatus.idle) {
      // Powrót z wiadomości: wyniki mogły się zmienić (nowe, pobrana historia).
      unawaited(_cubit.refresh());
    }
  }

  @override
  void didUpdateWidget(_SearchView old) {
    super.didUpdateWidget(old);
    final text = widget.initialText;
    if (text != null && text != old.initialText && text != _text.text) {
      _text.text = text;
      _cubit.setText(text);
    }
  }

  @override
  void dispose() {
    if (_cubit.rooms == _rooms) _cubit.rooms = null;
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _open(Message message) => context.go(messageLocation(message));

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final settings = context.select<RoomListCubit, ServerSettings>(
      (cubit) => cubit.state.settings,
    );
    final formats = MessageDateFormats.fromSettings(settings);
    final note = t.c1.copyWith(color: c.fontSecondaryInfo);
    return MultiBlocListener(
      listeners: [
        BlocListener<MessageSearchCubit, MessageSearchState>(
          listenWhen: (a, b) => a.focusRequests != b.focusRequests,
          listener: (_, _) => _takeFocus(),
        ),
        BlocListener<MessageSearchCubit, MessageSearchState>(
          listenWhen: (a, b) => a.text != b.text,
          listener: (_, state) => _syncText(state.text),
        ),
      ],
      child: RcContextualBar(
        title: l10n.localSearchTitle,
        icon: RcIcons.magnifier,
        onClose: () => context.go(Routes.rooms),
        closeLabel: l10n.close,
        child: !_cubit.available
            ? PanelNotice(text: l10n.localSearchUnavailable)
            : SearchPanelBody(
                header: [
                  // Podpowiedzi pod polem w tym samym miejscu nagłówka: bez nich układ
                  // się nie zmienia.
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      RcSearchField(
                        controller: _text,
                        focusNode: _focus,
                        label: l10n.localSearchTitle,
                        placeholder: l10n.localSearchPlaceholder,
                        clearLabel: l10n.localSearchClear,
                        autofocus: !m.isTouch,
                        onChanged: _cubit.setText,
                      ),
                      _Suggestions(
                        controller: _text,
                        account: widget.account,
                        onPicked: (text) {
                          _cubit.setText(text);
                          _focus.requestFocus();
                        },
                      ),
                    ],
                  ),
                  Text(l10n.localSearchHint, style: note),
                  _Filters(account: widget.account),
                  _Range(formats: formats, toLocal: widget.toLocal),
                ],
                results: _Results(
                  account: widget.account,
                  formats: formats,
                  toLocal: widget.toLocal,
                  onOpen: _open,
                ),
              ),
      ),
    );
  }
}

/// Pole szukania z opisami nad wynikami. W niskim oknie (duży tekst) nagłówek przewija
/// się w górnej połowie, żeby zostało miejsce na wyniki.
class SearchPanelBody extends StatelessWidget {
  const SearchPanelBody({
    required this.header,
    required this.results,
    super.key,
  });

  final List<Widget> header;
  final Widget results;

  @override
  Widget build(BuildContext context) {
    final m = RcMetrics.of(context);
    return LayoutBuilder(
      builder: (context, constraints) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: constraints.maxHeight / 2),
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                m.spacing(16),
                m.spacing(16),
                m.spacing(16),
                m.spacing(8),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: m.spacing(8),
                children: header,
              ),
            ),
          ),
          Expanded(child: results),
        ],
      ),
    );
  }
}

/// Zakres dat na urządzeniu i stan indeksu; odnośnik do pobrania historii.
class _Range extends StatelessWidget {
  const _Range({required this.formats, required this.toLocal});

  final MessageDateFormats formats;
  final LocalTime toLocal;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final (oldest, index) = context
        .select<MessageSearchCubit, (DateTime?, SearchIndexState)>(
          (cubit) => (cubit.state.oldest, cubit.state.index),
        );
    final note = t.c1.copyWith(color: c.fontSecondaryInfo);
    return Wrap(
      spacing: m.spacing(8),
      runSpacing: m.spacing(4),
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          oldest == null
              ? l10n.localSearchRangeEmpty
              : l10n.localSearchRange(
                  deviceRangeDate(
                    l10n,
                    oldest,
                    formats: formats,
                    toLocal: toLocal,
                  ),
                ),
          style: note,
        ),
        if (!index.ready)
          Text(l10n.localSearchIndexing(index.indexed), style: note),
        RcButton(
          variant: RcButtonVariant.secondary,
          size: RcButtonSize.small,
          onPressed: () => context.go(Routes.deviceHistory),
          child: Text(l10n.localSearchDownload),
        ),
      ],
    );
  }
}

String _dateLabel(AppLocalizations l10n, SearchDateRange range) =>
    switch (range) {
      SearchDateRange.any => l10n.localSearchDateAny,
      SearchDateRange.week => l10n.localSearchDateWeek,
      SearchDateRange.month => l10n.localSearchDateMonth,
      SearchDateRange.year => l10n.localSearchDateYear,
      SearchDateRange.older => l10n.localSearchDateOlder,
      SearchDateRange.custom => l10n.localSearchDateCustom,
    };

/// Etykieta filtra daty; własny zakres z datami w krótkim formacie języka.
String _filterDateLabel(BuildContext context, MessageSearchFilters filters) {
  final l10n = context.l10n;
  final days = filters.days;
  if (filters.date != SearchDateRange.custom || days == null) {
    return _dateLabel(l10n, filters.date);
  }
  final format = MaterialLocalizations.of(context).formatCompactDate;
  return l10n.localSearchDateBetween(format(days.first), format(days.last));
}

/// Wybór własnego zakresu dat (do dziś); null: okno zamknięte bez wyboru.
Future<SearchDays?> _pickDays(BuildContext context, SearchDays? current) async {
  final today = DateUtils.dateOnly(DateTime.now());
  final range = await showDateRangePicker(
    context: context,
    firstDate: DateTime(1970),
    lastDate: today,
    initialDateRange: current == null
        ? null
        : DateTimeRange(start: current.first, end: current.last),
  );
  if (range == null) return null;
  return (
    first: DateUtils.dateOnly(range.start),
    last: DateUtils.dateOnly(range.end),
  );
}

/// Dzień operatora w kalendarzu urządzenia przesunięty o [days].
DateTime _day(SearchDay day, [int days = 0]) =>
    DateTime(day.year, day.month, day.day + days);

/// Etykieta daty z operatorów `po:` i `przed:` (dni graniczne nie należą do zakresu).
String _operatorDateLabel(BuildContext context, SearchOperatorFilters ops) {
  final l10n = context.l10n;
  final format = MaterialLocalizations.of(context).formatCompactDate;
  final after = ops.after;
  final before = ops.before;
  final first = after == null ? null : format(_day(after, 1));
  final last = before == null ? null : format(_day(before, -1));
  return switch ((first, last)) {
    (final first?, final last?) => l10n.localSearchDateBetween(first, last),
    (final first?, null) => l10n.localSearchDateFrom(first),
    (null, final last?) => l10n.localSearchDateUntil(last),
    _ => l10n.localSearchDateAny,
  };
}

/// Filtry: osoba, pokój, data i pliki. Pokazują wynik połączenia wyboru z operatorami
/// w tekście (operator ma pierwszeństwo), a wybór zastępuje operator.
class _Filters extends StatelessWidget {
  const _Filters({required this.account});

  final Account account;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final m = RcMetrics.of(context);
    final cubit = context.read<MessageSearchCubit>();
    final state = context.select<MessageSearchCubit, MessageSearchState>(
      (cubit) => cubit.state,
    );
    final filters = state.filters;
    final ops = state.operators;
    final useRealName = context.select<RoomListCubit, bool>(
      (cubit) => cubit.state.useRealName,
    );
    final author = state.author;
    final room = state.room;
    final dates = ops.hasDates;
    return Wrap(
      spacing: m.spacing(8),
      runSpacing: m.spacing(8),
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        _FilterButton(
          label: l10n.localSearchFilterPerson(
            author?.displayName(useRealName: useRealName) ??
                ops.missingAuthor ??
                l10n.localSearchFilterPersonAny,
          ),
          active: author != null || ops.missingAuthor != null,
          onPressed: () async {
            final picked = await _pickPerson(context, account, useRealName);
            if (picked != null) unawaited(cubit.setAuthor(picked.value));
          },
        ),
        _FilterButton(
          label: l10n.localSearchFilterRoom(
            room?.name ?? ops.missingRoom ?? l10n.localSearchFilterRoomAny,
          ),
          active: room != null || ops.missingRoom != null,
          onPressed: () async {
            final picked = await _pickRoom(context, useRealName);
            if (picked != null) unawaited(cubit.setRoom(picked.value));
          },
        ),
        Builder(
          builder: (button) => _FilterButton(
            label: l10n.localSearchFilterDate(
              dates
                  ? _operatorDateLabel(button, ops)
                  : _filterDateLabel(button, filters),
            ),
            active: dates || filters.date != SearchDateRange.any,
            onPressed: () async {
              final current = dates ? SearchDateRange.custom : filters.date;
              final date = await showRcMenu<SearchDateRange>(
                context: button,
                sections: [
                  RcMenuSection(
                    items: [
                      for (final range in SearchDateRange.values)
                        RcMenuItem(
                          value: range,
                          label: l10n.localSearchFilterDate(
                            _dateLabel(l10n, range),
                          ),
                          icon: range == current ? RcIcons.check : null,
                        ),
                    ],
                  ),
                ],
              );
              if (date == SearchDateRange.custom) {
                if (!button.mounted) return;
                final days = await _pickDays(button, filters.days);
                if (days != null) {
                  unawaited(cubit.setDate(SearchDateRange.custom, days: days));
                }
              } else if (date != null) {
                unawaited(cubit.setDate(date));
              }
            },
          ),
        ),
        RcCheckbox(
          value: state.files,
          onChanged: (value) =>
              unawaited(cubit.setFiles(files: value ?? false)),
          label: Text(l10n.localSearchFilterFiles),
        ),
      ],
    );
  }
}

/// Przycisk filtra z wyborem w oknie (jak `PanelFilter`).
class _FilterButton extends StatelessWidget {
  const _FilterButton({
    required this.label,
    required this.active,
    required this.onPressed,
  });

  final String label;
  final bool active;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final m = RcMetrics.of(context);
    return RcButton(
      variant: RcButtonVariant.secondary,
      size: RcButtonSize.medium,
      onPressed: onPressed,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: m.spacing(4),
        children: [
          Flexible(child: Text(label, overflow: TextOverflow.ellipsis)),
          Icon(
            active ? RcIcons.check : RcIcons.chevronDown,
            size: m.iconSizeSmall,
          ),
        ],
      ),
    );
  }
}

/// Wybór w oknie; `value` null to „wszyscy”/„wszystkie”. Null: okno zamknięte bez wyboru.
typedef _Picked<T> = ({T? value});

Future<_Picked<UserRef>?> _pickPerson(
  BuildContext context,
  Account account,
  bool useRealName,
) {
  final l10n = context.l10n;
  final search = account.localSearch;
  return showRcModal<_Picked<UserRef>>(
    context: context,
    builder: (_) => _PickerDialog<UserRef>(
      title: l10n.localSearchPickPerson,
      anyLabel: l10n.localSearchFilterPersonAny,
      load: (text) async {
        if (search == null) return const [];
        try {
          return await search.authors(text: text);
        } on RcException {
          return const [];
        }
      },
      label: (user) => user.displayName(useRealName: useRealName),
      icon: (_) => RcIcons.user,
    ),
  );
}

Future<_Picked<SearchRoom>?> _pickRoom(BuildContext context, bool useRealName) {
  final l10n = context.l10n;
  final rooms = context.read<RoomListCubit>().state.rooms;
  final left = context.read<LeftRoomsCubit>().state;
  final icons = {
    for (final entry in [...rooms, for (final room in left) room.entry])
      entry.rid: roomTypeIcon(entry),
  };
  final all = [
    for (final entry in rooms)
      (rid: entry.rid, name: entry.title(useRealName: useRealName)),
    for (final room in left)
      (
        rid: room.rid,
        name: leftRoomName(l10n, room.entry.title(useRealName: useRealName)),
      ),
  ]..sort((a, b) => searchKey(a.name).compareTo(searchKey(b.name)));
  return showRcModal<_Picked<SearchRoom>>(
    context: context,
    builder: (_) => _PickerDialog<SearchRoom>(
      title: l10n.localSearchPickRoom,
      anyLabel: l10n.localSearchFilterRoomAny,
      load: (text) async {
        final key = searchKey(text.trim());
        return [
          for (final room in all)
            if (searchKey(room.name).contains(key)) room,
        ];
      },
      label: (room) => room.name,
      icon: (room) => icons[room.rid] ?? RcIcons.hash,
    ),
  );
}

/// Okno wyboru z polem szukania: pierwsza pozycja to „wszystkie”, potem pasujące.
class _PickerDialog<T> extends StatefulWidget {
  const _PickerDialog({
    required this.title,
    required this.anyLabel,
    required this.load,
    required this.label,
    required this.icon,
  });

  final String title;
  final String anyLabel;
  final Future<List<T>> Function(String text) load;
  final String Function(T item) label;
  final IconData Function(T item) icon;

  @override
  State<_PickerDialog<T>> createState() => _PickerDialogState<T>();
}

class _PickerDialogState<T> extends State<_PickerDialog<T>> {
  List<T>? _items;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_load(''));
  }

  Future<void> _load(String text) async {
    final generation = ++_generation;
    final items = await widget.load(text);
    if (mounted && generation == _generation) setState(() => _items = items);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final items = _items;
    void pick(T? value) => Navigator.of(context).pop((value: value));
    return RcModal(
      title: widget.title,
      closeLabel: l10n.close,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RcSearchField(
            label: widget.title,
            placeholder: l10n.localSearchPickSearch,
            clearLabel: l10n.localSearchClear,
            autofocus: true,
            onChanged: (text) => unawaited(_load(text)),
            onSubmitted: (_) {
              if (items case [final first, ...]) pick(first);
            },
          ),
          SizedBox(height: m.spacing(8)),
          RcMenuItemTile(
            item: RcMenuItem<Object?>(
              value: null,
              label: widget.anyLabel,
              icon: RcIcons.squares,
            ),
            onPressed: () => pick(null),
          ),
          if (items == null)
            Padding(
              padding: EdgeInsets.all(m.spacing(16)),
              child: Center(
                child: RcLoadingIndicator(label: context.l10n.loading),
              ),
            )
          else if (items.isEmpty)
            Padding(
              padding: EdgeInsets.all(m.spacing(16)),
              child: Semantics(
                container: true,
                liveRegion: true,
                child: Text(
                  l10n.localSearchPickEmpty,
                  style: t.p2.copyWith(color: c.fontSecondaryInfo),
                ),
              ),
            )
          else
            for (final item in items)
              RcMenuItemTile(
                item: RcMenuItem<Object?>(
                  value: item,
                  label: widget.label(item),
                  icon: widget.icon(item),
                ),
                onPressed: () => pick(item),
              ),
        ],
      ),
    );
  }
}

/// Podpowiedzi osób i pokoi przy pisaniu operatora `od:`/`from:` albo `w:`/`in:` pod
/// kursorem: wybór wstawia pełną nazwę (ze spacją w cudzysłowie) i spację. Te same osoby
/// i pokoje co w oknach filtrów, osiągalne Tabem.
class _Suggestions extends StatefulWidget {
  const _Suggestions({
    required this.controller,
    required this.account,
    required this.onPicked,
  });

  final TextEditingController controller;
  final Account account;

  /// Nowy tekst pola po wyborze.
  final ValueChanged<String> onPicked;

  @override
  State<_Suggestions> createState() => _SuggestionsState();
}

typedef _Suggestion = ({String label, String value, IconData icon});

class _SuggestionsState extends State<_Suggestions> {
  SearchToken? _token;
  List<_Suggestion> _items = const [];
  int _generation = 0;
  String? _key;

  static const _limit = 6;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_update);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_update);
    super.dispose();
  }

  /// Operator osoby albo pokoju pod kursorem (zwinięte zaznaczenie).
  SearchToken? _tokenAtCaret() {
    final value = widget.controller.value;
    final caret = value.selection;
    if (!caret.isValid || !caret.isCollapsed) return null;
    final now = DateTime.now();
    final token = parseSearch(
      value.text,
      today: (year: now.year, month: now.month, day: now.day),
    ).tokenAt(caret.baseOffset);
    return switch (token?.operator) {
      SearchOperator.author || SearchOperator.room => token,
      _ => null,
    };
  }

  void _update() {
    final token = _tokenAtCaret();
    final key = token == null
        ? null
        : '${token.operator!.name}:${token.value}:${token.start}';
    if (key == _key) return;
    _key = key;
    final generation = ++_generation;
    if (token == null) {
      if (_items.isNotEmpty || _token != null) {
        setState(() {
          _token = null;
          _items = const [];
        });
      }
      return;
    }
    unawaited(_load(token, generation));
  }

  Future<void> _load(SearchToken token, int generation) async {
    final useRealName = context.read<RoomListCubit>().state.useRealName;
    final List<_Suggestion> items;
    if (token.operator == SearchOperator.author) {
      final search = widget.account.localSearch;
      List<UserRef> users;
      try {
        users = search == null
            ? const []
            : await search.authors(text: token.value, limit: _limit);
      } on RcException {
        users = const [];
      }
      items = [
        for (final user in users)
          if (user.username ?? user.name case final value?)
            (
              label: user.displayName(useRealName: useRealName),
              value: value,
              icon: RcIcons.user,
            ),
      ];
    } else {
      final key = searchKey(token.value);
      final l10n = context.l10n;
      final rooms = context.read<RoomListCubit>().state.rooms;
      final left = context.read<LeftRoomsCubit>().state;
      items = [
        for (final entry in rooms)
          if (entry.title(useRealName: useRealName) case final name
              when searchKey(name).contains(key))
            (label: name, value: name, icon: roomTypeIcon(entry)),
        for (final room in left)
          if (room.entry.title(useRealName: useRealName) case final name
              when searchKey(name).contains(key))
            (
              label: leftRoomName(l10n, name),
              value: name,
              icon: roomTypeIcon(room.entry),
            ),
      ].take(_limit).toList();
    }
    if (!mounted || generation != _generation) return;
    // Wpisana już pełna nazwa: nie ma czego podpowiadać.
    final done =
        token.complete &&
        items.length == 1 &&
        searchKey(items.single.value) == searchKey(token.value);
    setState(() {
      _token = token;
      _items = done ? const [] : items;
    });
  }

  void _pick(_Suggestion item) {
    final token = _token;
    if (token == null) return;
    final text = widget.controller.text;
    // Nazwa operatora jak wpisana (np. `from`), wartość z cudzysłowem w razie potrzeby.
    final name = token.source.substring(0, token.source.indexOf(':'));
    final inserted = '${searchOperatorText(name, item.value)} ';
    final rest = text.substring(token.end).trimLeft();
    final next = '${text.substring(0, token.start)}$inserted$rest';
    // Kursor za wstawioną nazwą: podpowiedzi znikają ([_update] widzi brak operatora).
    widget.controller.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: token.start + inserted.length),
    );
    widget.onPicked(next);
  }

  @override
  Widget build(BuildContext context) {
    if (_items.isEmpty) return const SizedBox.shrink();
    final l10n = context.l10n;
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: l10n.localSearchSuggestions,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final item in _items)
            RcMenuItemTile(
              item: RcMenuItem<Object?>(
                value: item.value,
                label: item.label,
                icon: item.icon,
              ),
              onPressed: () => _pick(item),
            ),
        ],
      ),
    );
  }
}

/// Ściąga operatorów w pustym stanie szukania.
class _Cheatsheet extends StatelessWidget {
  const _Cheatsheet();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final rows = [
      (l10n.localSearchOpAuthorExample, l10n.localSearchOpAuthor),
      (l10n.localSearchOpRoomExample, l10n.localSearchOpRoom),
      (l10n.localSearchOpHasExample, l10n.localSearchOpHas),
      (l10n.localSearchOpDateExample, l10n.localSearchOpDate),
      (l10n.localSearchOpPinnedExample, l10n.localSearchOpPinned),
      (l10n.localSearchOpExcludeExample, l10n.localSearchOpExclude),
      (l10n.localSearchOpQuotedExample, l10n.localSearchOpQuoted),
    ];
    final note = t.p2.copyWith(color: c.fontSecondaryInfo);
    return SingleChildScrollView(
      padding: EdgeInsets.all(m.spacing(24)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: m.spacing(8),
        children: [
          Text(l10n.localSearchStart, style: note),
          SizedBox(height: m.spacing(4)),
          Semantics(
            header: true,
            child: Text(
              l10n.localSearchOpsTitle,
              style: t.p2b.copyWith(color: c.fontTitlesLabels),
            ),
          ),
          for (final (example, meaning) in rows)
            MergeSemantics(
              child: Wrap(
                spacing: m.spacing(8),
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Directionality(
                    // rc-kierunek-ok: przykład składni zawsze od lewej, jak kod
                    textDirection: TextDirection.ltr,
                    child: Text(
                      example,
                      style: t.p2m.copyWith(color: c.fontDefault),
                    ),
                  ),
                  Text(meaning, style: note),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Lista wyników z kolejnymi stronami; liczbę wyników ogłasza czytnik ekranu.
class _Results extends StatelessWidget {
  const _Results({
    required this.account,
    required this.formats,
    required this.toLocal,
    required this.onOpen,
  });

  final Account account;
  final MessageDateFormats formats;
  final LocalTime toLocal;
  final ValueChanged<Message> onOpen;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final cubit = context.read<MessageSearchCubit>();
    final state = context.watch<MessageSearchCubit>().state;
    final list = context.watch<RoomListCubit>().state;
    final rooms = {for (final entry in list.rooms) entry.rid: entry};
    final left = {
      for (final room in context.watch<LeftRoomsCubit>().state) room.rid: room,
    };
    final Widget body = switch (state.status) {
      MessageSearchStatus.idle => const _Cheatsheet(),
      MessageSearchStatus.loading => Center(
        child: RcLoadingIndicator(label: context.l10n.loading),
      ),
      MessageSearchStatus.failed => PanelNotice(
        text: l10n.localSearchFailed,
        onRetry: cubit.refresh,
      ),
      MessageSearchStatus.ready when state.operators.missingAuthor != null =>
        PanelNotice(
          text: l10n.localSearchMissingPerson(state.operators.missingAuthor!),
        ),
      MessageSearchStatus.ready when state.operators.missingRoom != null =>
        PanelNotice(
          text: l10n.localSearchMissingRoom(state.operators.missingRoom!),
        ),
      MessageSearchStatus.ready when state.hits.isEmpty => PanelNotice(
        text: l10n.localSearchEmpty,
      ),
      MessageSearchStatus.ready => PagedList(
        itemCount: state.hits.length,
        hasMore: state.hasMore,
        loadingMore: state.loadingMore,
        failure: state.moreFailed ? const Failure(FailureKind.server) : null,
        onLoadMore: cubit.loadMore,
        itemBuilder: (context, i) {
          final hit = state.hits[i];
          final message = hit.message;
          final leftRoom = rooms.containsKey(message.rid)
              ? null
              : left[message.rid];
          final entry = rooms[message.rid] ?? leftRoom?.entry;
          final name =
              entry?.title(useRealName: list.useRealName) ?? message.rid;
          return SearchHitTile(
            key: ValueKey(message.id),
            message: message,
            highlights: hit.highlights,
            media: account.media,
            roomName: leftRoom == null ? name : leftRoomName(l10n, name),
            roomIcon: entry == null ? null : roomTypeIcon(entry),
            leftAt: leftRoom?.leftAt,
            useRealName: list.useRealName,
            formats: formats,
            toLocal: toLocal,
            onOpen: () => onOpen(message),
          );
        },
      ),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Liczba wyników dla czytnika ekranu po każdym wyszukaniu.
        if (state.status == MessageSearchStatus.ready)
          Semantics(
            container: true,
            liveRegion: true,
            label: state.hasMore
                ? null
                : l10n.localSearchCount(state.hits.length),
            child: const SizedBox.shrink(),
          ),
        Expanded(child: body),
      ],
    );
  }
}
